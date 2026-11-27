import AppKit
import SwiftUI

private enum AgentDispatchRunner {
    static func run(_ request:AgentDispatchRequest,worker:URL) async throws->AgentDispatchReply {
        try await Task.detached(priority:.userInitiated) {
            let process=Process(),input=Pipe(),output=Pipe()
            process.executableURL=worker;process.standardInput=input;process.standardOutput=output;process.standardError=FileHandle.nullDevice
            try process.run()
            let timeout=DispatchWorkItem {if process.isRunning {process.terminate()}}
            DispatchQueue.global().asyncAfter(deadline:.now()+50,execute:timeout)
            defer {timeout.cancel()}
            try input.fileHandleForWriting.write(contentsOf:JSONEncoder().encode(request)+Data([10]))
            try input.fileHandleForWriting.close()
            let data=output.fileHandleForReading.readDataToEndOfFile();process.waitUntilExit()
            guard process.terminationStatus == 0,data.count<131072 else {throw NoteError(message:L("插件未正常返回。若正在投递，请先到目标 App 核对。"))}
            return try JSONDecoder().decode(AgentDispatchReply.self,from:data)
        }.value
    }
}

/// Common AI apps recognised without manual picking. Names back up bundle IDs because store, beta and regional builds differ.
private enum AgentDiscovery {
    static let known:[(name:String,ids:[String],prefixes:[String])]=[
        ("ChatGPT",["com.openai.codex","com.openai.chat"],["ChatGPT"]),
        ("Claude",["com.anthropic.claudefordesktop"],["Claude"]),
        ("Grok",["com.anysphere.sand"],["Grok"]),
        ("Alma",["com.yetone.alma"],["Alma"]),
        ("豆包",["com.bot.pc.doubao"],["豆包","Doubao"]),
        ("Llama",["com.electron.ollama"],["Llama","Ollama","Meta AI"]),
    ]
    static func rank(_ target:AgentDispatchTarget)->Int {
        known.firstIndex {$0.ids.contains(target.bundleID)} ?? known.firstIndex {$0.name == target.name} ?? known.count
    }
    /// Known agents in a fixed order; apps the user added keep their own order after them.
    static func ordered(_ targets:[AgentDispatchTarget])->[AgentDispatchTarget] {
        targets.enumerated().sorted {(rank($0.element),$0.offset)<(rank($1.element),$1.offset)}.map(\.element)
    }
    static func scan()->[AgentDispatchTarget] {
        let manager=FileManager.default
        var found:[AgentDispatchTarget]=[]
        for folder in [URL(fileURLWithPath:"/Applications"),manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] {
            for url in (try? manager.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? [] where url.pathExtension == "app" {
                let name=url.deletingPathExtension().lastPathComponent
                // Same-brand browsers and coding tools are not chat windows.
                guard !["浏览器","Browser","Helper","Code"].contains(where:{name.contains($0)}),
                      let id=Bundle(url:url)?.bundleIdentifier,!found.contains(where:{$0.bundleID == id}),
                      let agent=known.first(where:{$0.ids.contains(id) || $0.prefixes.contains(where:{name.hasPrefix($0)})}) else {continue}
                found.append(.init(name:agent.name,bundleID:id,conversation:AgentDispatchRoute.supportsNewChat(id) ? "new" : ""))
            }
        }
        return ordered(found)
    }
}

@MainActor final class AgentDispatchStore:ObservableObject {
    static let shared=AgentDispatchStore()
    private let defaults: UserDefaults
    private let plugins: PluginManager
    @Published var targets:[AgentDispatchTarget] {didSet {persist()}}
    @Published var draft:String {didSet {defaults.set(draft,forKey:"Dengzai.Dispatch.Draft")}}
    @Published var preferred:String {didSet {defaults.set(preferred,forKey:"Dengzai.Dispatch.Preferred")}}
    @Published var theme:DispatchTheme {didSet {defaults.set(theme.rawValue,forKey:"Dengzai.Dispatch.Theme")}}
    /// Target expanded in settings; the panel sets it when an unconfigured icon is clicked.
    @Published var editing:String?
    @Published private(set) var busy=false
    @Published private(set) var sending:String?
    @Published private(set) var submitted=false
    @Published private(set) var message=""
    @Published private(set) var inspected:String?
    @Published private(set) var windows:[String]=[]
    @Published private(set) var controls:[String]=[]
    @Published private(set) var trusted:Bool?
    @Published private(set) var pending:String? {didSet {defaults.set(pending,forKey:"Dengzai.Dispatch.Pending")}}
    private var prompted=false
    private var icons:[String:NSImage]=[:]
    private var dismissed:Set<String> {
        get {Set(defaults.stringArray(forKey:"Dengzai.Dispatch.Dismissed") ?? [])}
        set {defaults.set(Array(newValue).sorted(),forKey:"Dengzai.Dispatch.Dismissed")}
    }
    init(defaults: UserDefaults = .standard, plugins: PluginManager? = nil, discoversApps: Bool = true) {
        self.defaults=defaults;self.plugins=plugins ?? .shared
        targets=AgentDiscovery.ordered((defaults.data(forKey:"Dengzai.Dispatch.Targets").flatMap {try? JSONDecoder().decode([AgentDispatchTarget].self,from:$0)} ?? []).map {
            // Targets saved before conversation links: unconfigured ones start as new chats, and the old fixed "发送" label becomes automatic.
            var target=$0
            if target.sendTitle == "发送" {target.sendTitle=""}
            guard target.windowTitle.isEmpty && target.conversation.isEmpty else {return target}
            if AgentDispatchRoute.supportsNewChat(target.bundleID) {target.conversation="new"}
            return target
        })
        draft=defaults.string(forKey:"Dengzai.Dispatch.Draft") ?? ""
        preferred=defaults.string(forKey:"Dengzai.Dispatch.Preferred") ?? ""
        theme=defaults.string(forKey:"Dengzai.Dispatch.Theme").flatMap(DispatchTheme.init(rawValue:)) ?? .typewriter
        pending=defaults.string(forKey:"Dengzai.Dispatch.Pending")
        // didSet does not run during init, so save the migrated targets explicitly.
        persist()
        if discoversApps {discover()}
    }
    private func persist() {if let data=try? JSONEncoder().encode(targets) {defaults.set(data,forKey:"Dengzai.Dispatch.Targets")}}
    var enabled:[AgentDispatchTarget] {targets.filter(\.enabled)}
    func isReady(_ target:AgentDispatchTarget)->Bool {
        target.conversation.isEmpty ? !target.windowTitle.isEmpty : AgentDispatchRoute.link(bundleID:target.bundleID,conversation:target.conversation) != nil
    }
    var defaultTarget:AgentDispatchTarget? {
        let ready=enabled.filter(isReady)
        return ready.first {$0.id == preferred} ?? ready.first
    }
    func discover() {
        Task {
            let found=await Task.detached(priority:.utility) {AgentDiscovery.scan()}.value
            let skipped=dismissed
            let fresh=found.filter {app in !skipped.contains(app.bundleID) && !targets.contains {$0.bundleID == app.bundleID}}
            if !fresh.isEmpty {targets=AgentDiscovery.ordered(targets+fresh)}
        }
    }
    func addApp() {
        let picker=NSOpenPanel();picker.canChooseDirectories=false;picker.allowedContentTypes=[.application];picker.directoryURL=URL(fileURLWithPath:"/Applications");picker.prompt=L("添加目标")
        guard picker.runModal() == .OK,let url=picker.url,let bundle=Bundle(url:url),let id=bundle.bundleIdentifier else {return}
        dismissed.remove(id)
        if let existing=targets.first(where:{$0.bundleID == id}) {editing=existing.id;return}
        let target=AgentDispatchTarget(name:FileManager.default.displayName(atPath:url.path).replacingOccurrences(of:".app",with:""),bundleID:id)
        targets.append(target);editing=target.id
    }
    func remove(_ target:AgentDispatchTarget) {
        dismissed.insert(target.bundleID)
        if editing == target.id {editing=nil}
        if inspected == target.id {inspected=nil;windows=[];controls=[]}
        targets.removeAll {$0.id == target.id}
    }
    func acknowledge() {pending=nil;message=L("已解除重发保护。")}
    func clearMessage() {if !busy {message="";submitted=false}}
    /// Used by the panel: unconfigured targets open settings instead of failing.
    func dispatch(_ target:AgentDispatchTarget) {
        guard isReady(target) else {
            editing=target.id
            AgentDispatchWindow.shared.hide()
            (NSApp.delegate as? AppDelegate)?.showDispatchSettings()
            return
        }
        guard !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {message=L("先写下要投递的内容。");submitted=false;return}
        perform("send",target:target)
    }
    private func worker() async throws->URL {
        guard let listing=plugins.installedListing("agent-dispatch") else {throw NoteError(message:L("找不到插件，请重新安装。"))}
        let root=plugins.root
        let worker=try await Task.detached {try PluginFiles.verifiedWorker(listing:listing,root:root)}.value
        guard plugins.installedListing("agent-dispatch")?.sha256 == listing.sha256 else { throw NoteError(message:L("插件正在更新，请稍后重试。")) }
        return worker
    }
    /// Accessibility trust belongs to the worker process, so only the worker can answer.
    func refreshTrust() async {
        guard plugins.installed.contains("agent-dispatch"),let worker=try? await worker(),
              let reply=try? await AgentDispatchRunner.run(.init(action:"status",pid:0,target:.init(name:"",bundleID:"")),worker:worker) else {return}
        if trusted != reply.trusted {trusted=reply.trusted}
    }
    /// macOS cannot revoke trust programmatically, and only prompts once per binary; later requests go to System Settings.
    func setTrusted(_ on:Bool) {
        guard on,!prompted else {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            return
        }
        prompted=true
        Task {
            guard let worker=try? await worker(),
                  let reply=try? await AgentDispatchRunner.run(.init(action:"permission",pid:0,target:.init(name:"",bundleID:"")),worker:worker) else {return}
            trusted=reply.trusted
        }
    }
    func perform(_ action:String,target:AgentDispatchTarget) {
        guard !busy,plugins.installed.contains("agent-dispatch") else {return}
        if action == "send" {
            guard pending == nil,!draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {return}
            sending=target.id
        } else {inspected=target.id}
        busy=true;submitted=false;message=action == "send" ? LF("正在投递给 %@…", target.name) : L("正在识别…");windows=[];controls=[]
        let text=draft
        Task {
            defer {busy=false;sending=nil}
            do {
                let worker=try await worker()
                let pid:Int32
                var route:(url:URL,prefilled:Bool)?
                if action == "send" && !target.conversation.isEmpty {
                    guard let found=AgentDispatchRoute.url(bundleID:target.bundleID,conversation:target.conversation,text:text) else {throw NoteError(message:L("对话链接无法识别，请到设置中检查。"))}
                    guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:target.bundleID) else {throw NoteError(message:L("未找到目标 App，请重新选择。"))}
                    let configuration=NSWorkspace.OpenConfiguration();configuration.activates=true
                    // A cold app may drop the link's prefilled text (ChatGPT, 2026-11) or show its start page before the link navigates; start it first.
                    if NSRunningApplication.runningApplications(withBundleIdentifier:target.bundleID).isEmpty {
                        message=LF("正在启动 %@…", target.name)
                        let launched=try await NSWorkspace.shared.openApplication(at:url,configuration:configuration)
                        let ready=try await AgentDispatchRunner.run(.init(action:"wait",pid:launched.processIdentifier,target:target),worker:worker)
                        guard ready.submitted else {throw NoteError(message:ready.message)}
                        message=LF("正在投递给 %@…", target.name)
                    }
                    // Open with the target app explicitly; another app may also claim the scheme.
                    pid=try await NSWorkspace.shared.open([found.url],withApplicationAt:url,configuration:configuration).processIdentifier
                    route=found
                }
                else if let app=NSRunningApplication.runningApplications(withBundleIdentifier:target.bundleID).first {pid=app.processIdentifier}
                else {
                    guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:target.bundleID) else {throw NoteError(message:L("未找到目标 App，请重新选择。"))}
                    let configuration=NSWorkspace.OpenConfiguration();configuration.activates=false
                    let app=try await NSWorkspace.shared.openApplication(at:url,configuration:configuration)
                    pid=app.processIdentifier
                }
                // Only the send action can submit. Persist the guard immediately before handing it to the worker.
                if action == "send" {pending=target.name}
                let result=try await AgentDispatchRunner.run(.init(action:action,pid:pid,target:target,text:action == "send" ? text : "",focused:route != nil,prefilled:route?.prefilled == true),worker:worker)
                message=result.message;windows=result.windows;controls=result.controls
                if action == "send" {
                    if result.submitted {
                        if draft == text {draft=""}
                        preferred=target.id;pending=nil;submitted=true;message=LF("已投递给 %@", target.name)
                        AgentDispatchWindow.shared.submitted()
                    }
                    else if !result.uncertain {pending=nil}
                }
            } catch {message=error.localizedDescription}
        }
    }
    func icon(_ target:AgentDispatchTarget)->NSImage {
        if let icon=icons[target.bundleID] {return icon}
        let icon=NSWorkspace.shared.urlForApplication(withBundleIdentifier:target.bundleID).map {NSWorkspace.shared.icon(forFile:$0.path)} ?? NSImage(systemSymbolName:"bubble.left.and.bubble.right",accessibilityDescription:target.name)!
        icons[target.bundleID]=icon;return icon
    }
}

private final class DispatchPanel:NSPanel {
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {false}
}

/// Raycast-like input: borderless; Dengzai is active while it shows and hands focus back when it hides.
/// Defaults to the lower part of the screen, grows upward, and remembers where it was dragged.
@MainActor final class AgentDispatchWindow:NSObject,NSWindowDelegate {
    static let shared=AgentDispatchWindow()
    /// Transparent margin keeps the card shadow inside the window.
    static let margin:CGFloat=56
    static let width:CGFloat=DispatchStyle.cardWidth+margin*2
    private static let originKey="Dengzai.Dispatch.Origin"
    private static let originMarginKey="Dengzai.Dispatch.OriginMargin"
    private static let snapDistance:CGFloat=12
    private var panel:DispatchPanel?
    private var guide:NSWindow?
    private var monitor:Any?
    private var height:CGFloat=DispatchStyle.inlineHeight+DispatchStyle.statusHeight+DispatchStyle.statusGap+margin*2
    /// The app that was in front before the panel took focus; Esc or clicking away hands focus back to it.
    private var previous:NSRunningApplication?
    var isVisible:Bool {panel?.isVisible == true}
    func toggle() {isVisible ? hide() : show()}
    func show() {
        guard PluginManager.shared.installed.contains("agent-dispatch") else {return}
        AgentDispatchStore.shared.clearMessage()
        let panel=self.panel ?? make()
        panel.title=L("随手投递 · 灯仔")
        if !panel.isVisible {
            panel.setFrame(NSRect(origin:savedOrigin() ?? defaultOrigin(on:mouseScreen()),size:NSSize(width:Self.width,height:height)),display:false)
            panel.alphaValue=0
        }
        // Dengzai becomes the active app so ⌘1–⌘9 and other shortcuts never reach the app underneath.
        if let front=NSWorkspace.shared.frontmostApplication,front.processIdentifier != ProcessInfo.processInfo.processIdentifier {previous=front}
        NSApp.activate(ignoringOtherApps:true)
        shownAt=Date()
        panel.orderFrontRegardless();panel.makeKey()
        NSAnimationContext.runAnimationGroup {$0.duration=0.14;panel.animator().alphaValue=1}
        if let editor=Self.textView(in:panel.contentView) {panel.makeFirstResponder(editor)}
        if monitor == nil {
            monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) {[weak self] event in
                let consumed=MainActor.assumeIsolated {self?.handle(event) ?? false}
                return consumed ? nil : event
            }
        }
    }
    func hide() {
        if let monitor {NSEvent.removeMonitor(monitor);self.monitor=nil}
        guide?.orderOut(nil)
        let wasVisible=panel?.isVisible == true
        panel?.orderOut(nil)
        // A dispatch activates its target instead; only return focus when Dengzai still holds it.
        if wasVisible,NSApp.isActive,let previous,!previous.isTerminated {previous.activate()}
        previous=nil
    }
    func submitted() {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.9) {
            MainActor.assumeIsolated {if AgentDispatchStore.shared.draft.isEmpty && AgentDispatchStore.shared.submitted {self.hide()}}
        }
    }
    private var shownAt=Date.distantPast
    func windowDidResignKey(_ notification:Notification) {
        // While Dengzai is still activating, its other windows can briefly take key; keep the panel instead of closing.
        if Date().timeIntervalSince(shownAt)<0.6 {
            DispatchQueue.main.async {MainActor.assumeIsolated {if let panel=self.panel,panel.isVisible {panel.makeKey()}}}
            return
        }
        hide()
    }
    private func make()->DispatchPanel {
        let panel=DispatchPanel(contentRect:NSRect(x:0,y:0,width:Self.width,height:height),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.title=L("随手投递 · 灯仔")
        panel.isFloatingPanel=true;panel.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+2)
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        // The card draws its own shadow; a window shadow would outline the transparent margin.
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false;panel.hidesOnDeactivate=false
        // Dragging is handled by the card itself so it can show the guide and snap.
        panel.isMovableByWindowBackground=false;panel.isReleasedWhenClosed=false;panel.delegate=self
        let host=NSHostingView(rootView:AgentDispatchComposer {[weak self] height in self?.fit(height)})
        host.sizingOptions=[];host.frame=NSRect(x:0,y:0,width:Self.width,height:height);host.autoresizingMask=[.width,.height]
        panel.contentView=host
        self.panel=panel;return panel
    }
    /// Keeps the bottom edge fixed so the field grows upward, but never past the top of the screen.
    private func fit(_ value:CGFloat) {
        let value=value.rounded()
        guard value>0,abs(height-value)>0.5 else {return}
        height=value
        guard let panel else {return}
        var frame=panel.frame;frame.size.height=value
        if let visible=(panel.screen ?? mouseScreen()).map(\.visibleFrame),frame.maxY>visible.maxY+Self.margin {frame.origin.y=visible.maxY+Self.margin-value}
        panel.setFrame(frame,display:true)
    }
    private func mouseScreen()->NSScreen? {NSScreen.screens.first {NSMouseInRect(NSEvent.mouseLocation,$0.frame,false)} ?? NSScreen.main}
    /// Mirrors Raycast's spot, but in the lower part of the screen, centred horizontally.
    private func defaultOrigin(on screen:NSScreen?)->NSPoint {
        guard let visible=screen?.visibleFrame else {return .zero}
        return NSPoint(x:(visible.midX-Self.width/2).rounded(),y:(visible.minY+max(72,visible.height*0.16)-Self.margin).rounded())
    }
    private func savedOrigin()->NSPoint? {
        guard let values=UserDefaults.standard.array(forKey:Self.originKey) as? [Double],values.count == 2 else {return nil}
        // Older saved positions used a 24pt margin; preserve the visible card position.
        let savedMargin=(UserDefaults.standard.object(forKey:Self.originMarginKey) as? NSNumber)?.doubleValue ?? 24
        let delta=CGFloat(savedMargin)-Self.margin
        let origin=NSPoint(x:values[0]+delta,y:values[1]+delta)
        let card=NSRect(x:origin.x+Self.margin,y:origin.y+Self.margin,width:DispatchStyle.cardWidth,height:DispatchStyle.inlineHeight)
        // A display that was unplugged or rearranged falls back to the default spot.
        return NSScreen.screens.contains {$0.visibleFrame.insetBy(dx:-1,dy:-1).contains(card)} ? origin : nil
    }
    /// Raycast-style move: two vertical guides mark the default left and right edges and one horizontal guide its bottom edge.
    /// Each axis snaps on its own, so the panel can sit anywhere and still line up with the default column or row.
    func drag(from event:NSEvent) {
        guard let panel else {return}
        let start=NSEvent.mouseLocation,origin=panel.frame.origin
        var snapX=false,snapY=false,screen=panel.screen ?? mouseScreen()
        showGuides(on:screen)
        while let next=panel.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]),next.type == .leftMouseDragged {
            let mouse=NSEvent.mouseLocation
            var target=NSPoint(x:origin.x+mouse.x-start.x,y:origin.y+mouse.y-start.y)
            if let current=NSScreen.screens.first(where:{NSMouseInRect(mouse,$0.frame,false)}),current != screen {screen=current;showGuides(on:current)}
            let home=defaultOrigin(on:screen)
            snapX=abs(target.x-home.x)<Self.snapDistance
            snapY=abs(target.y-home.y)<Self.snapDistance
            if snapX {target.x=home.x}
            if snapY {target.y=home.y}
            if DispatchGuideState.shared.snapX != snapX {DispatchGuideState.shared.snapX=snapX}
            if DispatchGuideState.shared.snapY != snapY {DispatchGuideState.shared.snapY=snapY}
            panel.setFrameOrigin(target)
        }
        guide?.orderOut(nil)
        DispatchGuideState.shared.snapX=false;DispatchGuideState.shared.snapY=false
        guard panel.frame.origin != origin else {return}
        if snapX && snapY {UserDefaults.standard.removeObject(forKey:Self.originKey)}
        else {
            UserDefaults.standard.set([Double(panel.frame.origin.x),Double(panel.frame.origin.y)],forKey:Self.originKey)
            UserDefaults.standard.set(Double(Self.margin),forKey:Self.originMarginKey)
        }
    }
    private func showGuides(on screen:NSScreen?) {
        guard let panel,let screen else {return}
        let home=defaultOrigin(on:screen),frame=screen.frame
        let state=DispatchGuideState.shared
        state.left=home.x+Self.margin-frame.minX
        state.right=state.left+DispatchStyle.cardWidth
        state.bottom=frame.maxY-(home.y+Self.margin)
        let guide=self.guide ?? {
            let window=NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.isOpaque=false;window.backgroundColor = .clear;window.hasShadow=false;window.ignoresMouseEvents=true;window.isReleasedWhenClosed=false
            window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
            window.contentView=NSHostingView(rootView:DispatchGuide())
            self.guide=window;return window
        }()
        guide.level=panel.level
        guide.setFrame(frame,display:true)
        guide.order(.below,relativeTo:panel.windowNumber)
    }
    private func handle(_ event:NSEvent)->Bool {
        guard let panel,event.window === panel else {return false}
        // Return and Esc belong to the input method while it is composing.
        if let editor=panel.firstResponder as? NSTextView,editor.hasMarkedText() {return false}
        let store=AgentDispatchStore.shared,flags=event.modifierFlags.intersection([.shift,.option,.command,.control])
        if event.keyCode == 53 {hide();return true}
        if flags == .command,let digit=event.charactersIgnoringModifiers.flatMap({Int($0)}),(1...9).contains(digit) {
            if digit <= store.enabled.count {store.dispatch(store.enabled[digit-1])}
            return true
        }
        if (event.keyCode == 36 || event.keyCode == 76) && flags.isEmpty {
            if let target=store.defaultTarget {store.dispatch(target)} else if let first=store.enabled.first {store.dispatch(first)}
            return true
        }
        return false
    }
    private static func textView(in view:NSView?)->NSTextView? {
        guard let view else {return nil}
        if let text=view as? NSTextView {return text}
        for child in view.subviews {if let found=textView(in:child) {return found}}
        return nil
    }
}

@MainActor private final class DispatchGuideState:ObservableObject {
    static let shared=DispatchGuideState()
    @Published var snapX=false
    @Published var snapY=false
    /// Guide positions in the guide window's top-left coordinates.
    @Published var left:CGFloat=0
    @Published var right:CGFloat=0
    @Published var bottom:CGFloat=0
}
private struct DispatchGuide:View {
    @ObservedObject private var state=DispatchGuideState.shared
    var body:some View {
        GeometryReader {proxy in
            ZStack(alignment:.topLeading) {
                line(from:CGPoint(x:state.left,y:0),to:CGPoint(x:state.left,y:proxy.size.height),on:state.snapX)
                line(from:CGPoint(x:state.right,y:0),to:CGPoint(x:state.right,y:proxy.size.height),on:state.snapX)
                line(from:CGPoint(x:0,y:state.bottom),to:CGPoint(x:proxy.size.width,y:state.bottom),on:state.snapY)
            }
        }
        .animation(.easeOut(duration:0.12),value:state.snapX)
        .animation(.easeOut(duration:0.12),value:state.snapY)
    }
    private func line(from:CGPoint,to:CGPoint,on:Bool)->some View {
        let path=Path {$0.move(to:from);$0.addLine(to:to)}
        // A dark halo under the light dashes keeps each guide visible on light and dark wallpapers.
        return ZStack {
            path.stroke(Color.black.opacity(on ? 0.35 : 0.22),style:StrokeStyle(lineWidth:3,dash:[6,5]))
            path.stroke(on ? DispatchStyle.ribbon : Color.white.opacity(0.75),style:StrokeStyle(lineWidth:on ? 1.5 : 1,dash:[6,5]))
        }
    }
}
/// Panel looks chosen in settings. Both have fixed palettes and share one layout, so switching never moves the panel.
enum DispatchTheme:String,CaseIterable {
    /// Cream paper on a dark enamel body, round keycaps with chrome rims.
    case typewriter
    /// The earlier plain card: opaque window colour, system font, flat icons.
    case classic
    var title:String {self == .typewriter ? L("打字机") : L("经典")}
}

private enum DispatchStyle {
    static let ribbon=Color(hex:0xC23B2A)
    static let purple=Color(hex:0x8A5CF5)
    static func accent(_ theme:DispatchTheme)->Color {theme == .typewriter ? ribbon : purple}
    static let typewriterInk=NSColor(srgbRed:0.17,green:0.14,blue:0.12,alpha:1)
    static func ink(_ theme:DispatchTheme)->NSColor {theme == .typewriter ? typewriterInk : .labelColor}
    static let paperTop=Color(hex:0xF6EFDF),paperBottom=Color(hex:0xEDE3CC)
    static let bodyTop=Color(hex:0x4A443E),bodyBottom=Color(hex:0x1F1C1A)
    static let engraving=Color(hex:0xB3A898)
    static let typewriterFont=NSFont(name:"American Typewriter",size:16) ?? .monospacedSystemFont(ofSize:15,weight:.regular)
    static func font(_ theme:DispatchTheme)->NSFont {theme == .typewriter ? typewriterFont : .systemFont(ofSize:16)}
    static func labelFont(_ theme:DispatchTheme)->Font {theme == .typewriter ? .custom("American Typewriter",size:11.5) : .system(size:11.5)}
    /// Fixed line height: Chinese falls back to PingFang, which is taller than the Latin face.
    static let lineHeight:CGFloat=24
    static let paragraph:NSParagraphStyle={
        let style=NSMutableParagraphStyle();style.minimumLineHeight=lineHeight;style.maximumLineHeight=lineHeight;return style
    }()
    static func attributes(_ theme:DispatchTheme)->[NSAttributedString.Key:Any] {
        [.font:font(theme),.foregroundColor:ink(theme),.paragraphStyle:paragraph,.baselineOffset:theme == .typewriter ? 2 : 3]
    }
    static let maxLines:CGFloat=8
    static let cardWidth:CGFloat=680
    static let inlineHeight:CGFloat=62
    static let radius:CGFloat=20
    static let inset:CGFloat=8
    static let paperPad:CGFloat=14
    static let paperRadius:CGFloat=12
    static let key:CGFloat=38
    static let keyGap:CGFloat=7
    static let keysTrailing:CGFloat=12
    static let statusHeight:CGFloat=30
    static let statusGap:CGFloat=8
    static func keysWidth(_ count:Int)->CGFloat {CGFloat(count)*key+CGFloat(max(0,count-1))*keyGap}
    /// Text height laid out exactly like the editor (no padding, same attributes), so the window can be sized without feedback loops.
    static func textHeight(_ text:String,width:CGFloat,theme:DispatchTheme)->CGFloat {
        guard !text.isEmpty,width>0 else {return lineHeight}
        let storage=NSTextStorage(string:text,attributes:attributes(theme))
        let manager=NSLayoutManager(),container=NSTextContainer(size:NSSize(width:width,height:.greatestFiniteMagnitude))
        container.lineFragmentPadding=0
        manager.addTextContainer(container);storage.addLayoutManager(manager)
        manager.ensureLayout(for:container)
        var height=manager.usedRect(for:container).height
        if text.hasSuffix("\n") {height=max(height,manager.extraLineFragmentRect.maxY)}
        return max(lineHeight,ceil(height))
    }
}

/// Classic card: opaque window colour so text stays readable over any wallpaper.
private struct DispatchSurface<S:InsettableShape>:View {
    let shape:S
    var body:some View {
        shape.fill(Color(nsColor:.windowBackgroundColor))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.1),lineWidth:0.5))
            .shadow(color:.black.opacity(0.22),radius:16,y:6)
    }
}
private struct DispatchChassis<S:InsettableShape>:View {
    let theme:DispatchTheme
    let shape:S
    var body:some View {
        if theme == .typewriter {DispatchBody(shape:shape)} else {DispatchSurface(shape:shape)}
    }
}

/// Enamel typewriter body: lit from above, with a bevelled edge and a soft drop shadow.
private struct DispatchBody<S:InsettableShape>:View {
    let shape:S
    var body:some View {
        shape.fill(LinearGradient(colors:[DispatchStyle.bodyTop,DispatchStyle.bodyBottom],startPoint:.top,endPoint:.bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors:[Color.white.opacity(0.28),Color.white.opacity(0.04),Color.black.opacity(0.4)],startPoint:.top,endPoint:.bottom),lineWidth:1))
            .overlay(shape.inset(by:-0.5).strokeBorder(Color.black.opacity(0.55),lineWidth:0.5))
            .shadow(color:.black.opacity(0.35),radius:16,y:8)
    }
}

/// Cream sheet with grain, darkened under the top edge where it leaves the platen.
private struct DispatchPaper:View {
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:DispatchStyle.paperRadius,style:.continuous)
        ZStack {
            shape.fill(LinearGradient(colors:[DispatchStyle.paperTop,DispatchStyle.paperBottom],startPoint:.top,endPoint:.bottom))
            PaperGrainView(key:.init(material:.grain,amount:0.55,hue:2,dark:false)).blendMode(.multiply).opacity(0.55).clipShape(shape)
            LinearGradient(colors:[Color.black.opacity(0.16),.clear],startPoint:.top,endPoint:.init(x:0.5,y:0.18)).clipShape(shape)
        }
        .overlay(shape.strokeBorder(Color.black.opacity(0.45),lineWidth:1))
    }
}

/// Empty card areas start a window drag, so the panel can be moved without a title bar.
private struct DispatchDragArea:NSViewRepresentable {
    final class Area:NSView {
        override func mouseDown(with event:NSEvent) {AgentDispatchWindow.shared.drag(from:event)}
        override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
        override func resetCursorRects() {addCursorRect(bounds,cursor:.openHand)}
    }
    func makeNSView(context:Context)->Area {Area()}
    func updateNSView(_ view:Area,context:Context) {}
}

/// Plain-text editor; its height is decided by the composer, so it only scrolls past the line limit.
private struct DispatchTextView:NSViewRepresentable {
    @Binding var text:String
    let theme:DispatchTheme
    final class Coordinator:NSObject,NSTextViewDelegate {
        var theme:DispatchTheme?
        var parent:DispatchTextView
        init(_ parent:DispatchTextView) {self.parent=parent}
        func textDidChange(_ notification:Notification) {
            guard let view=notification.object as? NSTextView else {return}
            parent.text=view.string
            view.scrollRangeToVisible(view.selectedRange())
        }
    }
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeNSView(context:Context)->NSScrollView {
        let scroll=NSScrollView()
        scroll.drawsBackground=false;scroll.hasVerticalScroller=false;scroll.hasHorizontalScroller=false;scroll.borderType = .noBorder
        let view=NSTextView(frame:.zero)
        view.isRichText=false;view.importsGraphics=false;view.allowsUndo=true;view.drawsBackground=false
        view.defaultParagraphStyle=DispatchStyle.paragraph
        view.textContainerInset = .zero;view.textContainer?.lineFragmentPadding=0
        view.isVerticallyResizable=true;view.isHorizontallyResizable=false;view.autoresizingMask=[.width]
        view.textContainer?.widthTracksTextView=true
        view.isAutomaticQuoteSubstitutionEnabled=false;view.isAutomaticDashSubstitutionEnabled=false;view.isAutomaticTextReplacementEnabled=false
        view.setAccessibilityLabel(L("要投递的内容"))
        view.delegate=context.coordinator
        apply(to:view,context:context)
        scroll.documentView=view
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {
        context.coordinator.parent=self
        guard let view=scroll.documentView as? NSTextView else {return}
        view.setAccessibilityLabel(L("要投递的内容"))
        if context.coordinator.theme != theme {apply(to:view,context:context)}
        else if view.string != text && !view.hasMarkedText() {set(text,in:view)}
    }
    private func apply(to view:NSTextView,context:Context) {
        context.coordinator.theme=theme
        view.font=DispatchStyle.font(theme);view.textColor=DispatchStyle.ink(theme)
        view.insertionPointColor=NSColor(DispatchStyle.accent(theme))
        view.selectedTextAttributes=[.backgroundColor:theme == .typewriter ? NSColor(srgbRed:0.76,green:0.23,blue:0.16,alpha:0.22) : NSColor.selectedTextBackgroundColor]
        set(text,in:view)
    }
    /// Replacing the string programmatically would otherwise drop the fixed line height.
    private func set(_ text:String,in view:NSTextView) {
        let range=view.selectedRange()
        view.textStorage?.setAttributedString(NSAttributedString(string:text,attributes:DispatchStyle.attributes(theme)))
        view.typingAttributes=DispatchStyle.attributes(theme)
        if NSMaxRange(range)<=(text as NSString).length {view.setSelectedRange(range)}
    }
}

struct AgentDispatchComposer:View {
    var onHeight:(CGFloat)->Void = {_ in}
    @ObservedObject private var store=AgentDispatchStore.shared
    @ObservedObject private var languageStore=AppLanguageStore.shared
    private typealias S=DispatchStyle
    private var theme:DispatchTheme {store.theme}
    private var shown:[AgentDispatchTarget] {Array(store.enabled.prefix(7))}
    private var inlinePaperWidth:CGFloat {S.cardWidth-S.inset-12-S.keysWidth(shown.count)-S.keysTrailing}
    private var stackedPaperWidth:CGFloat {S.cardWidth-S.inset*2}
    private var inlineWidth:CGFloat {inlinePaperWidth-S.paperPad*2}
    private var stackedWidth:CGFloat {stackedPaperWidth-S.paperPad*2}
    /// One line that fits beside the keys stays on one row; anything longer moves the keys below the paper.
    /// Deciding from the inline width alone avoids flipping back and forth as the text width changes.
    private var stacked:Bool {
        store.draft.contains("\n") || S.textHeight(store.draft,width:inlineWidth,theme:theme)>S.lineHeight+1
    }
    private var visibleTextHeight:CGFloat {min(S.textHeight(store.draft,width:stackedWidth,theme:theme),S.lineHeight*S.maxLines)}
    private var paperHeight:CGFloat {stacked ? 12+visibleTextHeight+12 : S.inlineHeight-S.inset*2}
    private var footerHeight:CGFloat {8+S.key+12}
    private var cardHeight:CGFloat {stacked ? S.inset+paperHeight+footerHeight : S.inlineHeight}
    private var totalHeight:CGFloat {
        AgentDispatchWindow.margin*2+cardHeight+S.statusHeight+S.statusGap
    }
    var body:some View {
        let _ = languageStore.effective
        let stacked=stacked
        VStack(alignment:.leading,spacing:S.statusGap) {
            // Reserve the notification lane even when idle. Status updates must never resize
            // the NSPanel or animate the editor's position while its target app takes focus.
            ZStack(alignment:.bottomLeading) {
                if let status {statusView(status)}
            }
            .frame(width:S.cardWidth,height:S.statusHeight,alignment:.bottomLeading)
            // One view tree for both layouts: swapping branches would recreate the editor and drop the caret.
            ZStack(alignment:.topLeading) {
                DispatchPaper().opacity(theme == .typewriter ? 1 : 0)
                    .frame(width:stacked ? stackedPaperWidth : inlinePaperWidth,height:paperHeight)
                    .offset(x:S.inset,y:S.inset)
                editor
                    .frame(width:stacked ? stackedWidth : inlineWidth,height:stacked ? visibleTextHeight : S.lineHeight)
                    .offset(x:S.inset+S.paperPad,y:S.inset+(stacked ? 12 : (paperHeight-S.lineHeight)/2))
            }
            .frame(width:S.cardWidth,height:cardHeight,alignment:.topLeading)
            .overlay(alignment:.bottomLeading) {
                if stacked {
                    hint.font(S.labelFont(theme)).foregroundStyle(theme == .typewriter ? AnyShapeStyle(S.engraving) : AnyShapeStyle(.tertiary)).lineLimit(1).allowsHitTesting(false)
                        .shadow(color:.black.opacity(theme == .typewriter ? 0.6 : 0),radius:0,y:-0.5)
                        .frame(height:S.key).padding(.leading,S.inset+6).padding(.bottom,12)
                        .transition(.opacity)
                }
            }
            .overlay(alignment:.bottomTrailing) {
                keys.padding(.trailing,S.keysTrailing).padding(.bottom,stacked ? 12 : (S.inlineHeight-S.key)/2)
            }
            .background(DispatchDragArea().clipShape(RoundedRectangle(cornerRadius:cardRadius,style:.continuous)))
            .background(DispatchChassis(theme:theme,shape:RoundedRectangle(cornerRadius:cardRadius,style:.continuous)))
        }
        .padding(AgentDispatchWindow.margin)
        .frame(width:AgentDispatchWindow.width,height:totalHeight,alignment:.bottom)
        .onAppear {onHeight(totalHeight)}
        .onChange(of:totalHeight) {onHeight($0)}
    }
    /// The classic card is a capsule on one line, like before; the typewriter body keeps its corners.
    private var cardRadius:CGFloat {theme == .classic && !stacked ? S.inlineHeight/2 : S.radius}
    private var keys:some View {
        HStack(spacing:S.keyGap) {
            ForEach(Array(shown.enumerated()),id:\.element.id) {index,target in
                DispatchTargetButton(name:target.name,icon:store.icon(target),ready:store.isReady(target),preferred:store.defaultTarget?.id == target.id,sending:store.sending == target.id,index:index,theme:theme) {store.dispatch(target)}
            }
        }
    }
    /// The ↩ glyph sits high in American Typewriter and PingFang, so key names use symbols aligned to the text baseline.
    private func key(_ name:String)->Text {Text(Image(systemName:name)).font(.system(size:11,weight:.medium)).baselineOffset(-0.5)}
    private var hint:Text {
        let shift=key("shift")+key("return")+Text(" "+L("换行"))
        guard let target=store.defaultTarget else {return shift}
        return key("return")+Text(" "+LF("交给 %@  ·  ⌘1–⌘%d 选择  ·  ", target.name, min(9,shown.count)))+shift
    }
    private var placeholder:Text {
        guard let target=store.defaultTarget else {return Text(L("写下一句话，交给 AI…"))}
        return Text(L("写下一句话，"))+Text(Image(systemName:"return")).font(.system(size:14,weight:.regular)).baselineOffset(-1)+Text(" "+LF("交给 %@", target.name))
    }
    private var editor:some View {
        DispatchTextView(text:$store.draft,theme:theme)
            .overlay(alignment:.topLeading) {
                if store.draft.isEmpty {
                    placeholder.font(Font(S.font(theme))).foregroundStyle(theme == .typewriter ? AnyShapeStyle(Color(nsColor:S.typewriterInk).opacity(0.38)) : AnyShapeStyle(.tertiary)).lineLimit(1)
                        .frame(height:S.lineHeight,alignment:.center).allowsHitTesting(false)
                }
            }
    }
    private func statusView(_ status:String)->some View {
        let typewriter=theme == .typewriter,link=typewriter ? DispatchStyle.paperTop : DispatchStyle.purple
        return HStack(spacing:7) {
            if store.busy {ProgressView().controlSize(.mini).colorScheme(typewriter ? .dark : .light)}
            else if store.submitted {Image(systemName:"checkmark.circle.fill").foregroundStyle(Color(hex:0x7BC47F))}
            Text(status).lineLimit(1).truncationMode(.tail)
            if store.pending != nil && !store.busy {
                Button(L("已核对")) {store.acknowledge()}.buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(link).underline(typewriter).accessibilityHint(L("确认已到目标 App 检查过上一条消息"))
            } else if store.defaultTarget == nil && !store.busy {
                Button(L("去设置")) {AgentDispatchWindow.shared.hide();(NSApp.delegate as? AppDelegate)?.showDispatchSettings()}.buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(link).underline(typewriter)
            }
        }
        .font(typewriter ? S.labelFont(theme) : .system(size:12.5)).foregroundStyle(typewriter ? AnyShapeStyle(S.engraving) : AnyShapeStyle(.secondary))
        .padding(.horizontal,14).frame(height:S.statusHeight)
        .background(DispatchChassis(theme:theme,shape:Capsule()))
        .padding(.leading,10)
        .frame(maxWidth:S.cardWidth,alignment:.leading)
    }
    /// Shown only when there is something to say; idle state is just the typewriter.
    private var status:String? {
        if !store.message.isEmpty {return store.message}
        if let pending=store.pending {return LF("上次投递给「%@」结果不明确，请先到 App 核对", pending)}
        if store.enabled.isEmpty {return L("还没有投递目标")}
        if store.defaultTarget == nil {return L("目标 App 还需配置")}
        return nil
    }
}

/// Round typewriter key: chrome rim, black face, and a stem shadow that shortens when pressed.
private struct DispatchKeyStyle:ButtonStyle {
    let hover:Bool
    let typewriter:Bool
    @ViewBuilder func makeBody(configuration:Configuration)->some View {
        if typewriter {key(configuration)} else {configuration.label.opacity(configuration.isPressed ? 0.7 : 1)}
    }
    private func key(_ configuration:Configuration)->some View {
        let pressed=configuration.isPressed,depth:CGFloat=pressed ? 0.5 : 3
        let size=DispatchStyle.key
        return ZStack {
            Circle().fill(Color.black.opacity(0.55)).frame(width:size,height:size).offset(y:3).blur(radius:1.2)
            ZStack {
                Circle().fill(LinearGradient(colors:[Color(hex:0x5A554F),Color(hex:0x171514)],startPoint:.top,endPoint:.bottom)).offset(y:depth)
                Circle().fill(LinearGradient(colors:[Color(hex:0xF2F2F0),Color(hex:0x9C9A96),Color(hex:0xD9D8D4)],startPoint:.top,endPoint:.bottom))
                Circle().fill(LinearGradient(colors:[Color(hex:0x3A3633),Color(hex:0x0F0E0D)],startPoint:.top,endPoint:.bottom)).padding(3)
                Circle().fill(LinearGradient(colors:[Color.white.opacity(hover ? 0.24 : 0.16),.clear],startPoint:.top,endPoint:.center)).padding(4)
                configuration.label
            }
            .frame(width:size,height:size)
            .offset(y:pressed ? depth-0.5 : -0.5)
        }
        .frame(width:size,height:size+3)
        .animation(.easeOut(duration:0.06),value:pressed)
    }
}

private struct DispatchTargetButton:View {
    let name:String
    let icon:NSImage
    let ready:Bool
    let preferred:Bool
    let sending:Bool
    let index:Int
    let theme:DispatchTheme
    let action:()->Void
    @State private var hover=false
    var body:some View {
        let typewriter=theme == .typewriter
        Button(action:action) {
            ZStack {
                if !typewriter {Circle().fill(Color.primary.opacity(hover ? 0.08 : 0))}
                Image(nsImage:icon).resizable().interpolation(.high).frame(width:typewriter ? 22 : 26,height:typewriter ? 22 : 26)
                    .saturation(ready ? 1 : 0).opacity(ready ? 1 : 0.45)
                    .scaleEffect(!typewriter && hover && ready ? 1.08 : 1)
                if sending {ProgressView().controlSize(.small).colorScheme(typewriter ? .dark : .light)}
            }
            .frame(width:DispatchStyle.key,height:DispatchStyle.key)
            .contentShape(Circle())
        }
        .buttonStyle(DispatchKeyStyle(hover:hover,typewriter:typewriter))
        // Typewriter: a lamp in the body under the key, like a ribbon indicator. Classic: a plain dot.
        .overlay(alignment:.bottom) {
            Circle().fill(DispatchStyle.accent(theme)).frame(width:4,height:4).shadow(color:DispatchStyle.ribbon.opacity(typewriter ? 0.9 : 0),radius:2.5)
                .offset(y:typewriter ? 7 : 3).opacity(preferred ? 1 : 0)
        }
        .onHover {value in withAnimation(.easeOut(duration:0.12)) {hover=value}}
        .accessibilityHint(helpText)
        .accessibilityLabel(ready ? LF("投递给 %@", name) : LF("配置 %@", name))
    }
    private var helpText:String {
        guard ready else {return LF("到设置中配置 %@", name)}
        return index<9 ? LF("投递给 %@  ⌘%d", name, index+1) : LF("投递给 %@", name)
    }
}

struct AgentDispatchSettings:View {
    let palette:ThemePalette
    @ObservedObject private var store=AgentDispatchStore.shared
    @ObservedObject private var plugins=PluginManager.shared
    @ObservedObject private var languageStore=AppLanguageStore.shared
    @State private var modes:[String:Mode]=[:]
    @State private var advanced:Set<String>=[]
    private var installed:Bool {plugins.installed.contains("agent-dispatch")}
    var body:some View {
        let _ = languageStore.effective
        ScrollView {
            VStack(alignment:.leading,spacing:SettingsMetrics.sectionGap) {
                SettingsCard {
                    SettingsIdentityRow(title:L("随手投递"),subtitle:installed ? L("按快捷键唤出输入框，点右侧图标交给 AI App") : L("请先到「插件」安装随手投递")) {PluginArtwork(id:"agent-dispatch",size:40)} accessory:{
                        if plugins.catalog.first(where:{$0.id == "agent-dispatch"})?.isExperimental ?? true { PluginLabBadge() }
                    }
                }
                if installed {
                    SettingsCard {
                        AppShortcutControl(palette:palette,store:.dispatch,title:L("唤起快捷键"),detail:"")
                        SettingsToggleRow(title:store.trusted == true ? L("已开启辅助功能授权") : L("未开启辅助功能授权"),value:Binding(get:{store.trusted == true},set:{store.setTrusted($0)}))
                        HStack(spacing:12) {
                            Text(L("输入框外观")).font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
                            Spacer(minLength:12)
                            Picker(L("输入框外观"),selection:$store.theme) {
                                ForEach(DispatchTheme.allCases,id:\.self) {Text($0.title).tag($0)}
                            }.labelsHidden().pickerStyle(.segmented).fixedSize()
                        }.frame(minHeight:SettingsMetrics.rowHeight)
                    }
                    SettingsSection(title:L("投递目标"),footer:L("已自动识别常见 AI App。只在识别或投递时读取目标 App 的控件；不模拟键盘、不使用剪贴板、不记录消息。"),palette:palette) {
                        ForEach($store.targets) {$target in
                            row($target)
                            if store.editing == target.id {configuration($target)}
                        }
                        Button {store.addApp()} label: {
                            Label(L("添加 App…"),systemImage:"plus").font(SettingsMetrics.body).frame(maxWidth:.infinity,minHeight:SettingsMetrics.rowHeight,alignment:.leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(Color(hex:0x0A72F5))
                    }
                }
            }
            .padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
            .frame(maxWidth:.infinity,alignment:.leading)
        }
        .task(id:installed) {
            guard installed else {return}
            while !Task.isCancelled {
                await store.refreshTrust()
                try? await Task.sleep(nanoseconds:store.trusted == true ? 8_000_000_000 : 1_500_000_000)
            }
        }
    }
    private enum Mode:Hashable {case new,conversation,window}
    private func mode(_ target:AgentDispatchTarget)->Mode {
        if let chosen=modes[target.id] {return chosen}
        if target.conversation == "new" {return .new}
        if !target.conversation.isEmpty || target.windowTitle.isEmpty {return .conversation}
        return .window
    }
    private func summary(_ target:AgentDispatchTarget)->(String,Bool) {
        switch mode(target) {
        case .new:return (L("每次投递到新聊天"),false)
        case .conversation:return store.isReady(target) ? (L("指定对话"),false) : (L("待填写对话链接"),true)
        case .window:return target.windowTitle.isEmpty ? (L("待选择窗口"),true) : (LF("窗口：%@", target.windowTitle),false)
        }
    }
    private func row(_ target:Binding<AgentDispatchTarget>)->some View {
        let value=target.wrappedValue,open=store.editing == value.id,(detail,warning)=summary(value)
        return HStack(spacing:12) {
            Image(nsImage:store.icon(value)).resizable().interpolation(.high).frame(width:28,height:28)
            VStack(alignment:.leading,spacing:2) {
                Text(value.name).font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
                Text(detail).font(SettingsMetrics.caption).foregroundStyle(warning ? Color(hex:0xC45A00) : SettingsMetrics.muted).lineLimit(1)
            }
            Spacer(minLength:12)
            Toggle(L("启用"),isOn:target.enabled).labelsHidden().toggleStyle(.switch).fixedSize().accessibilityLabel(LF("启用 %@", value.name))
            Image(systemName:"chevron.right").font(.system(size:11,weight:.semibold)).foregroundStyle(SettingsMetrics.muted.opacity(0.7))
                .rotationEffect(.degrees(open ? 90 : 0)).frame(width:14)
        }
        .frame(minHeight:36).contentShape(Rectangle())
        .onTapGesture {withAnimation(.easeOut(duration:0.16)) {store.editing=open ? nil : value.id}}
        .accessibilityAddTraits(.isButton).accessibilityHint(open ? L("收起配置") : L("展开配置"))
    }
    private func placeholder(_ bundleID:String)->String {
        switch AgentDispatchRoute.kind(bundleID) {
        case .chatGPT:return L("codex://threads/… 或对话 ID")
        case .grok:return L("Bot ID，例如 2f2fad96-…")
        case .claude:return L("https://claude.ai/chat/… 或对话 ID")
        case .alma:return L("alma://thread/… 或对话 ID")
        case .doubao:return L("doubao.com/chat/… 或对话 ID，如 6631536386")
        case .generic:return L("App 的对话链接，例如 app://…")
        }
    }
    private func configuration(_ target:Binding<AgentDispatchTarget>)->some View {
        let value=target.wrappedValue,inspected=store.inspected == value.id,current=mode(value)
        let modeBinding=Binding<Mode>(get:{current},set:{chosen in
            modes[value.id]=chosen
            switch chosen {
            case .new:target.wrappedValue.conversation="new"
            case .conversation:if target.wrappedValue.conversation == "new" {target.wrappedValue.conversation=""}
            case .window:target.wrappedValue.conversation=""
            }
        })
        let link=Binding<String>(get:{value.conversation == "new" ? "" : value.conversation},set:{target.wrappedValue.conversation=$0.trimmingCharacters(in:.whitespacesAndNewlines)})
        let showAdvanced=advanced.contains(value.id)
        return VStack(alignment:.leading,spacing:9) {
            field(L("名称"),text:target.name,prompt:L("名称"))
            HStack(spacing:12) {
                Text(L("投递到")).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).frame(width:80,alignment:.leading)
                Picker(L("投递到"),selection:modeBinding) {
                    if AgentDispatchRoute.supportsNewChat(value.bundleID) {Text(L("新聊天")).tag(Mode.new)}
                    Text(L("指定对话")).tag(Mode.conversation)
                    Text(L("固定窗口")).tag(Mode.window)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer(minLength:0)
            }
            switch current {
            case .new:
                note(L("每次打开一个新聊天，填好文字后自动发送。投递时会切到该 App。"))
            case .conversation:
                field(L("对话链接"),text:link,prompt:placeholder(value.bundleID))
                if !value.conversation.isEmpty && !store.isReady(value) {note(L("无法识别这个链接，请检查是否复制完整。"),warning:true)}
                else {note(L("在该 App 里复制对话链接（或对话 ID）粘贴到这里。投递时会打开这段对话并切到该 App。"))}
            case .window:
                field(L("窗口标题"),text:target.windowTitle,prompt:L("点下方「识别窗口」后选择"))
                note(L("适合没有对话链接的 App：先在该 App 打开要投递的聊天，再点「识别窗口」，从列出的标题中选一个。标题变化后（例如换了聊天）不会投递。"))
                HStack(spacing:8) {
                    Button(L("识别窗口")) {store.perform("inspect",target:value)}.buttonStyle(SettingsActionStyle()).disabled(store.busy)
                    if store.busy && inspected {ProgressView().controlSize(.small)}
                }.padding(.leading,92)
                if inspected && !store.windows.isEmpty {
                    chips(Array(Set(store.windows)).sorted(),selected:value.windowTitle) {target.wrappedValue.windowTitle=$0}
                }
            }
            Button {
                withAnimation(.easeOut(duration:0.16)) {if showAdvanced {advanced.remove(value.id)} else {advanced.insert(value.id)}}
            } label: {
                HStack(spacing:6) {
                    Image(systemName:"chevron.right").font(.system(size:9,weight:.bold)).rotationEffect(.degrees(showAdvanced ? 90 : 0))
                    Text(L("输入框与发送按钮"))
                    Text(value.inputHint.isEmpty && value.sendTitle.isEmpty ? L("自动识别") : L("已自定义")).foregroundStyle(SettingsMetrics.muted)
                }.font(SettingsMetrics.caption).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(SettingsMetrics.ink).padding(.leading,92)
            if showAdvanced {
                note(L("一般不用填。灯仔会自动找到目标 App 的输入框和「发送」按钮。只有投递时提示找不到输入框或发送按钮，才需要在这里指定：先在该 App 打开聊天界面，点「识别控件」，再点选下面列出的名称。"))
                field(L("输入框"),text:target.inputHint,prompt:L("自动"))
                field(L("发送按钮"),text:target.sendTitle,prompt:L("自动"))
                HStack(spacing:8) {
                    Button(L("识别控件")) {store.perform("inspect",target:value)}.buttonStyle(SettingsActionStyle()).disabled(store.busy)
                    if !value.inputHint.isEmpty || !value.sendTitle.isEmpty {
                        Button(L("恢复自动")) {target.wrappedValue.inputHint="";target.wrappedValue.sendTitle=""}.buttonStyle(SettingsActionStyle())
                    }
                    if store.busy && inspected {ProgressView().controlSize(.small)}
                }.padding(.leading,92)
                if inspected && !store.busy {
                    let found=controls(store.controls)
                    if !found.inputs.isEmpty {
                        label(L("点选输入框"))
                        chips(found.inputs,selected:value.inputHint) {target.wrappedValue.inputHint=$0}
                    }
                    if !found.buttons.isEmpty {
                        label(L("点选发送按钮"))
                        chips(found.buttons,selected:value.sendTitle) {target.wrappedValue.sendTitle=$0}
                    }
                }
            }
            if inspected && !store.message.isEmpty && !store.busy {note(store.message)}
            HStack {
                Spacer()
                Button(L("移除")) {DispatchQueue.main.async {store.remove(value)}}.buttonStyle(SettingsActionStyle(role:.destructive))
            }
        }.padding(.vertical,4).padding(.leading,40)
    }
    /// Worker lines look like "AXButton · 发送消息 / base-ui-_r_1h5_"; the first readable name is what the worker matches.
    private func controls(_ lines:[String])->(inputs:[String],buttons:[String]) {
        var inputs:[String]=[],buttons:[String]=[]
        for line in lines {
            let parts=line.components(separatedBy:" · ")
            guard parts.count>1,let name=parts.dropFirst().joined(separator:" · ").components(separatedBy:" / ").first?.trimmingCharacters(in:.whitespaces),!name.isEmpty else {continue}
            if parts[0] == "AXButton" {if !buttons.contains(name) {buttons.append(name)}}
            else if !inputs.contains(name) {inputs.append(name)}
        }
        return (inputs,buttons)
    }
    private func label(_ text:String)->some View {
        Text(text).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.leading,92)
    }
    private func chips(_ items:[String],selected:String,choose:@escaping (String)->Void)->some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:6) {
                ForEach(items,id:\.self) {item in
                    Button(item) {choose(item)}.buttonStyle(.plain).font(SettingsMetrics.caption).lineLimit(1)
                        .padding(.horizontal,10).frame(height:24)
                        .background(selected == item ? Color(hex:0x0A72F5).opacity(0.14) : Color.white,in:Capsule())
                        .overlay(Capsule().stroke(Color.black.opacity(0.08),lineWidth:0.5))
                }
            }.padding(.leading,92)
        }
    }
    private func note(_ text:String,warning:Bool=false)->some View {
        Text(text).font(SettingsMetrics.caption).foregroundStyle(warning ? Color(hex:0xC45A00) : SettingsMetrics.muted).padding(.leading,92).fixedSize(horizontal:false,vertical:true)
    }
    private func field(_ title:String,text:Binding<String>,prompt:String)->some View {
        HStack(spacing:12) {
            Text(title).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).frame(width:80,alignment:.leading)
            TextField(prompt,text:text).textFieldStyle(.roundedBorder).font(SettingsMetrics.caption).frame(maxWidth:300)
            Spacer(minLength:0)
        }
    }
}

extension AgentDispatchWindow {
    func preparePluginRemoval() throws {
        guard !AgentDispatchStore.shared.busy else {
            throw NoteError(message: L("投递正在进行，请完成后再更新或卸载插件。"))
        }
        hide()
    }
}
