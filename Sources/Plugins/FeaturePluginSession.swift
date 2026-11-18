import Foundation

/// Long-running engines live outside the host. Commands and snapshots are newline-delimited JSON.
@MainActor final class FeaturePluginSession {
    private var process:Process?
    private var input:FileHandle?
    private var output:FileHandle?
    private var generation=UUID()
    private let reader=DispatchQueue(label:"dengzai.plugin.read",qos:.utility)
    private var stopping=false
    private var starting=false
    private var pending:[FeatureCommand]=[]
    private let manager:PluginManager
    init(manager:PluginManager? = nil) { self.manager=manager ?? .shared }
    var onError:((String)->Void)?
    var canStart: Bool { process == nil && !stopping && !starting }
    func start<State:Decodable & Sendable>(id:String,as type:State.Type,onState:@escaping (State)->Void) {
        guard canStart,let listing=manager.catalog.first(where:{$0.id==id}),manager.installed.contains(id) else { return }
        starting=true
        let token=UUID();generation=token
        let root=manager.root
        Task { [weak self] in
            do {
                let worker=try await Task.detached(priority:.utility) { try PluginFiles.verifiedWorker(listing:listing,root:root) }.value
                guard let self,self.generation==token,!self.stopping else { return }
                guard self.manager.installed.contains(id) else { self.starting=false;self.pending=[];return }
                let process=Process(),stdin=Pipe(),stdout=Pipe()
                process.executableURL=worker;process.standardInput=stdin;process.standardOutput=stdout;process.standardError=FileHandle.nullDevice
                try process.run()
                self.starting=false;self.process=process;self.input=stdin.fileHandleForWriting;self.output=stdout.fileHandleForReading
                let queued=self.pending;self.pending=[];queued.forEach { self.send($0) }
                self.reader.async { [weak self] in
                    var buffer=Data()
                    while true {
                        let chunk=stdout.fileHandleForReading.availableData
                        if chunk.isEmpty { break }
                        buffer.append(chunk)
                        guard buffer.count<=64*1024*1024 else { process.terminate();break }
                        while let newline=buffer.firstIndex(of:10) {
                            let data=Data(buffer[..<newline]);buffer.removeSubrange(...newline)
                            guard let state=try? JSONDecoder().decode(type,from:data) else { continue }
                            DispatchQueue.main.async { [weak self] in guard let self,self.generation==token,!self.stopping else { return };onState(state) }
                        }
                    }
                    DispatchQueue.main.async { [weak self] in
                        guard let self,self.generation==token,!self.stopping else { return }
                        self.process=nil;self.input=nil;self.output=nil
                        self.onError?("插件进程已停止。")
                    }
                }
            } catch {
                guard let self,self.generation==token else { return }
                self.starting=false;self.pending=[];self.onError?(error.localizedDescription)
            }
        }
    }
    func send(_ command:FeatureCommand) {
        guard !stopping else { return }
        guard let input else { if starting { pending.append(command) };return }
        guard let data=try? JSONEncoder().encode(command) else { return }
        do { try input.write(contentsOf:data+Data([10])) } catch { onError?("插件暂时无法接收操作。") }
    }
    func stop() async throws {
        generation=UUID();starting=false;pending=[]
        guard let process else { return }
        send(FeatureCommand(action:"stop"));stopping=true
        try? input?.close();input=nil
        let ended=await Task.detached(priority:.utility) {
            let deadline=Date().addingTimeInterval(4)
            while process.isRunning && Date()<deadline { try? await Task.sleep(nanoseconds:20_000_000) }
            return !process.isRunning
        }.value
        stopping=false
        guard ended else {
            process.terminationHandler = { [weak self] finished in
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.process === finished else { return }
                    self.process=nil;self.output=nil
                    self.onError?("插件进程已停止。")
                }
            }
            throw NoteError(message:"插件正在保存，请稍后重试；未删除插件或历史数据。")
        }
        self.process=nil;output=nil
    }
}
