import Foundation
import Combine
import CryptoKit

struct PluginListing:Codable,Identifiable,Sendable {
    let id:String
    let name:String
    let summary:String
    let version:String
    let url:URL
    let sha256:String
    var replaces:[PluginRevision]? = nil
}
struct PluginRevision:Codable,Sendable {
    let version:String
    let sha256:String
}
struct PluginPackage:Codable,Sendable {
    let id:String
    let version:String
    let api:Int
    let executable:Data
}
enum PluginFiles {
    static let limit=20*1024*1024
    /// Catalog entries come from Plugins/Features/*/plugin.json; the id doubles as an install directory name, so it must stay a plain path component.
    static func isValidID(_ id:String)->Bool {
        id.range(of:"^[a-z][a-z0-9-]{1,31}$",options:.regularExpression) != nil
    }
    static func digest(_ data:Data)->String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
    static func validate(_ data:Data,listing:PluginListing)throws->PluginPackage {
        guard data.count <= limit,digest(data)==listing.sha256 else { throw NoteError(message:"插件校验失败，未安装。") }
        let package=try JSONDecoder().decode(PluginPackage.self,from:data)
        guard package.id==listing.id,package.version==listing.version,package.api==1,!package.executable.isEmpty else { throw NoteError(message:"插件与灯仔版本不兼容。") }
        return package
    }
    static func verifiedWorker(listing:PluginListing,root:URL)throws->URL {
        try verifiedWorker(id:listing.id,revision:PluginRevision(version:listing.version,sha256:listing.sha256),root:root)
    }
    private static func verifiedWorker(id:String,revision:PluginRevision,root:URL)throws->URL {
        let listing=PluginListing(id:id,name:"",summary:"",version:revision.version,url:root,sha256:revision.sha256)
        let directory=root.appendingPathComponent(listing.id,isDirectory:true)
        let archive=directory.appendingPathComponent("package.dzplugin")
        let package=try validate(readPackage(archive),listing:listing)
        let worker=directory.appendingPathComponent("worker")
        let attributes=try worker.resourceValues(forKeys:[.isSymbolicLinkKey,.fileSizeKey])
        guard attributes.isSymbolicLink != true,attributes.fileSize==package.executable.count,
              try Data(contentsOf:worker)==package.executable else { throw NoteError(message:"插件文件已改变，请重新安装。") }
        return worker
    }
    static func readPackage(_ file:URL)throws->Data {
        guard (try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=limit else { throw NoteError(message:"插件包过大。") }
        return try Data(contentsOf:file)
    }
    static func writePackage(_ data:Data,listing:PluginListing,root:URL)throws {
        let package=try validate(data,listing:listing)
        let staging=root.appendingPathComponent("stage-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:staging) }
        try data.write(to:staging.appendingPathComponent("package.dzplugin"),options:.atomic)
        let worker=staging.appendingPathComponent("worker")
        try package.executable.write(to:worker,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:worker.path)
        let target=root.appendingPathComponent(listing.id,isDirectory:true)
        if FileManager.default.fileExists(atPath:target.path) { _=try FileManager.default.replaceItemAt(target,withItemAt:staging) }
        else { try FileManager.default.moveItem(at:staging,to:target) }
    }
    static func upgradeInstalled(_ listing:PluginListing,root:URL,bundledPackages:URL?)throws->Bool {
        guard let bundledPackages,let revisions=listing.replaces, !revisions.isEmpty,
              revisions.contains(where:{ (try? verifiedWorker(id:listing.id,revision:$0,root:root)) != nil }) else { return false }
        let file=bundledPackages.appendingPathComponent("\(listing.id)-\(listing.version).dzplugin")
        try writePackage(readPackage(file),listing:listing,root:root)
        return true
    }
}
@MainActor final class PluginManager:ObservableObject {
    static let shared=PluginManager()
    @Published private(set) var installed=Set<String>()
    @Published private(set) var busy=Set<String>()
    @Published var runtime:[String:String]=[:]
    @Published private(set) var messages:[String:String]=[:]
    private var changedDuringScan=Set<String>()
    var beforeUninstall:((String) async throws->Void)?
    let catalog:[PluginListing]
    let root:URL
    init(root:URL?=nil,catalog:[PluginListing]?=nil,bundledPackages:URL?=Bundle.main.resourceURL?.appendingPathComponent("Plugins")) {
        self.root=root ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DengzaiPlugins",isDirectory:true)
        self.catalog=(catalog ?? Bundle.main.url(forResource:"PluginCatalog",withExtension:"json").flatMap { try? Data(contentsOf:$0) }.flatMap { try? JSONDecoder().decode([PluginListing].self,from:$0) } ?? [])
            .filter { PluginFiles.isValidID($0.id) && $0.sha256.count==64 }
        let listings=self.catalog,directory=self.root
        let reserved=Set(listings.filter { $0.replaces?.isEmpty == false }.map(\.id))
        busy=reserved
        Task { [weak self] in
            let (valid,failures)=await Task.detached(priority:.utility) {
                var valid=Set<String>(), failures=[String:String]()
                for entry in listings {
                    if (try? PluginFiles.verifiedWorker(listing:entry,root:directory)) != nil {
                        valid.insert(entry.id)
                    } else {
                        do { if try PluginFiles.upgradeInstalled(entry,root:directory,bundledPackages:bundledPackages) { valid.insert(entry.id) } }
                        catch { failures[entry.id]="插件更新失败，原安装保留：\(error.localizedDescription)" }
                    }
                }
                return (valid,failures)
            }.value
            guard let self else { return }
            for (id,message) in failures { self.messages[id]=message }
            self.installed.formUnion(valid.subtracting(self.changedDuringScan))
            self.busy.subtract(reserved)
            self.changedDuringScan.removeAll()
        }
    }
    func install(_ listing:PluginListing) async {
        guard catalog.contains(where:{$0.id==listing.id && $0.sha256==listing.sha256}),!busy.contains(listing.id) else { return }
        busy.insert(listing.id);messages[listing.id]=nil
        defer { busy.remove(listing.id) }
        do {
            let root=self.root
            try await Task.detached(priority:.utility) {
                let data:Data
                let bundled = Bundle.main.url(forResource: "\(listing.id)-\(listing.version)", withExtension: "dzplugin", subdirectory: "Plugins")
                    ?? Bundle.main.resourceURL?.appendingPathComponent("Plugins/\(listing.id)-\(listing.version).dzplugin")
                if let bundled, FileManager.default.fileExists(atPath: bundled.path) {
                    guard (try bundled.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=PluginFiles.limit else { throw NoteError(message:"插件包过大。") }
                    data = try Data(contentsOf: bundled)
                } else if listing.url.scheme == "dengzai-bundled" {
                    throw NoteError(message:"未找到插件安装包。")
                } else if listing.url.isFileURL {
                    if FileManager.default.fileExists(atPath: listing.url.path) {
                        guard (try listing.url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=PluginFiles.limit else { throw NoteError(message:"插件包过大。") }
                        data=try Data(contentsOf:listing.url)
                    } else if let alt = Bundle.main.url(forResource: listing.id, withExtension: "dzplugin", subdirectory: "Plugins"), FileManager.default.fileExists(atPath: alt.path) {
                        guard (try alt.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=PluginFiles.limit else { throw NoteError(message:"插件包过大。") }
                        data = try Data(contentsOf: alt)
                    } else {
                        throw NoteError(message:"未找到插件安装包。")
                    }
                } else {
                    guard listing.url.scheme=="https" else { throw NoteError(message:"插件下载地址必须使用 HTTPS。") }
                    let (file,response)=try await URLSession.shared.download(for:URLRequest(url:listing.url,timeoutInterval:60))
                    defer { try? FileManager.default.removeItem(at:file) }
                    guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url?.scheme=="https",
                          (try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=PluginFiles.limit else { throw NoteError(message:"下载失败或插件包过大。") }
                    data=try Data(contentsOf:file)
                }
                try PluginFiles.writePackage(data,listing:listing,root:root)
            }.value
            changedDuringScan.insert(listing.id)
            installed.insert(listing.id);messages[listing.id]="已安装，功能已回到原位置。"
        } catch { messages[listing.id]=error.localizedDescription }
    }
    func uninstall(_ id:String) async {
        guard installed.contains(id),!busy.contains(id),catalog.contains(where:{$0.id==id}) else { return }
        busy.insert(id);defer { busy.remove(id) }
        do {
            if id == "exchange" { ExchangePluginRunner.stop() }
            try await beforeUninstall?(id)
            let location=root.appendingPathComponent(id,isDirectory:true)
            try await Task.detached(priority:.utility) { try FileManager.default.removeItem(at:location) }.value
            changedDuringScan.insert(id)
            installed.remove(id);runtime[id]=nil;messages[id]="已卸载，历史缓存保留。"
        } catch { messages[id]=error.localizedDescription }
    }
    func exchangeLocation() throws->(PluginListing,URL) {
        guard installed.contains("exchange"),let listing=catalog.first(where:{$0.id=="exchange"}) else { throw NoteError(message:"请先安装汇率插件。") }
        return (listing,root)
    }
}
