import AppKit
import ApplicationServices

// A request-scoped process. Never uses keystrokes, clipboard, screen coordinates or a foreground fallback.
@main struct DispatchWorker {
    static func value(_ element:AXUIElement,_ key:String)->CFTypeRef? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,key as CFString,&result) == .success else {return nil}
        return result
    }
    static func string(_ element:AXUIElement,_ key:String)->String { value(element,key) as? String ?? "" }
    static func children(_ element:AXUIElement)->[AXUIElement] { value(element,kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    static func enabled(_ element:AXUIElement)->Bool { (value(element,kAXEnabledAttribute) as? Bool) != false }
    static func hint(_ element:AXUIElement)->[String] {
        [kAXTitleAttribute,kAXDescriptionAttribute,kAXHelpAttribute,kAXIdentifierAttribute,"AXDOMIdentifier","AXPlaceholderValue"].map {string(element,$0)}.filter {!$0.isEmpty}
    }
    static func tree(_ root:AXUIElement)->[AXUIElement] {
        var queue=[root],result:[AXUIElement]=[],index=0
        while index<queue.count && index<4000 {
            let node=queue[index];index += 1;result.append(node)
            queue.append(contentsOf:children(node).prefix(max(0,4000-queue.count)))
        }
        return result
    }
    static func run(_ request:AgentDispatchRequest)->AgentDispatchReply {
        if request.action == "status" { return .init(message:"",trusted:AXIsProcessTrusted()) }
        if request.action == "permission" {
            let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
            let granted=AXIsProcessTrustedWithOptions(options)
            return .init(message:granted ? "辅助功能权限已就绪。" : "请在系统设置 → 隐私与安全性 → 辅助功能中允许此插件，再重试。",trusted:granted)
        }
        guard AXIsProcessTrusted() else { return .init(message:"需要辅助功能授权。请先在设置 → 随手投递中开启。") }
        guard let app=NSRunningApplication(processIdentifier:request.pid),app.bundleIdentifier == request.target.bundleID else {return .init(message:"目标 App 已退出，请重新识别。")}
        let application=AXUIElementCreateApplication(request.pid)
        AXUIElementSetMessagingTimeout(application,0.35)
        var enhanced=false
        /// Must run once a window exists: set during launch, ChatGPT ignores it (2026-11).
        func focusedWindow()->AXUIElement? {
            guard let window=value(application,kAXFocusedWindowAttribute).map({$0 as! AXUIElement}) else {return nil}
            if !enhanced {enhanced=exposeWebContent(application)}
            return window
        }
        // Leave the app as found: the flag keeps Chromium's accessibility work running.
        defer {if enhanced {AXUIElementSetAttributeValue(application,"AXEnhancedUserInterface" as CFString,kCFBooleanFalse)}}
        _=focusedWindow()
        if request.action == "wait" {
            // A freshly launched app: wait until its composer exists before a link navigates it.
            let deadline=Date().addingTimeInterval(30)
            while Date()<deadline {
                if let focusedWindow=focusedWindow(),
                   tree(focusedWindow).contains(where:{string($0,kAXRoleAttribute) == kAXTextAreaRole && enabled($0)}) {
                    Thread.sleep(forTimeInterval:0.8)
                    return .init(message:"",submitted:true)
                }
                Thread.sleep(forTimeInterval:0.2)
            }
            return .init(message:"目标 App 启动后没有出现输入框，未投递；请确认已登录。")
        }
        var windows=value(application,kAXWindowsAttribute) as? [AXUIElement] ?? []
        // A just-launched app may still be restoring its windows.
        if request.action == "send" && !request.focused {
            for _ in 0..<50 where !windows.contains(where:{string($0,kAXTitleAttribute) == request.target.windowTitle}) {
                Thread.sleep(forTimeInterval:0.2)
                windows=value(application,kAXWindowsAttribute) as? [AXUIElement] ?? []
            }
        }
        if !enhanced && !windows.isEmpty {enhanced=exposeWebContent(application)}
        let titles=windows.map {string($0,kAXTitleAttribute)}.filter {!$0.isEmpty}
        let matching=windows.filter {string($0,kAXTitleAttribute) == request.target.windowTitle && !request.target.windowTitle.isEmpty}
        if request.action == "inspect" {
            if enhanced {Thread.sleep(forTimeInterval:2)}
            let focusedWindow=request.target.windowTitle.isEmpty ? focusedWindow() : nil
            let nodes=matching.count == 1 ? tree(matching[0]) : focusedWindow.map(tree) ?? []
            let controls=nodes.filter { [kAXTextAreaRole,kAXTextFieldRole,kAXButtonRole].contains(string($0,kAXRoleAttribute)) }.map { string($0,kAXRoleAttribute)+" · "+hint($0).joined(separator:" / ") }
            return .init(message:titles.isEmpty ? "没有可读取的窗口。请先手动打开并登录目标 App。" : !nodes.isEmpty ? "已读取控件标签；未读取聊天正文、未发送消息。" : "选择一个窗口标题，再识别输入框与发送按钮。",windows:titles,controls:Array(controls.prefix(50)))
        }
        guard request.action == "send",!request.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,request.text.utf8.count<=32768 else {return .init(message:"内容为空或过长（最多 32 KB）。")}
        func buttons(_ list:[AXUIElement])->[AXUIElement] {
            let all=list.filter {string($0,kAXRoleAttribute) == kAXButtonRole && Set(hint($0)).isDisjoint(with:AgentDispatchSubmitLabels.stop)}
            func matching(_ labels:Set<String>)->[AXUIElement] {all.filter {!Set(hint($0)).isDisjoint(with:labels)}}
            // A stale custom label (e.g. after an app update) falls back to the common labels instead of silently not sending.
            if !request.target.sendTitle.isEmpty {
                let custom=matching([request.target.sendTitle])
                if !custom.isEmpty {return custom}
            }
            return matching(AgentDispatchSubmitLabels.accepted(bundleID:request.target.bundleID))
        }
        func findInputs(_ nodes:[AXUIElement])->[AXUIElement] {
            nodes.filter { node in
                let role=string(node,kAXRoleAttribute)
                return enabled(node) && (role == kAXTextAreaRole || (!request.target.inputHint.isEmpty && role == kAXTextFieldRole)) && (request.target.inputHint.isEmpty || hint(node).contains(request.target.inputHint))
            }
        }
        let window:AXUIElement,input:AXUIElement
        if request.focused {
            // A deep link has just opened or launched the conversation; wait for it to settle.
            // Cold launches took up to 13 s before the prefilled text appeared (Grok Bot, 2026-11).
            var found:(AXUIElement,AXUIElement)?,candidate:(AXUIElement,AXUIElement,String)?
            let deadline=Date().addingTimeInterval(30)
            while Date()<deadline {
                if let focusedWindow=focusedWindow() {
                    let inputs=findInputs(tree(focusedWindow))
                    if inputs.count == 1 {
                        let current=normalized(inputs[0]),title=string(focusedWindow,kAXTitleAttribute)
                        if request.prefilled {
                            if same(current,request.text) {found=(focusedWindow,inputs[0]);break}
                        } else if current.isEmpty {
                            // The link may still be navigating; only fill a composer that stayed the same across polls.
                            if let previous=candidate,CFEqual(previous.1,inputs[0]),previous.2 == title {found=(focusedWindow,inputs[0]);break}
                            candidate=(focusedWindow,inputs[0],title)
                            Thread.sleep(forTimeInterval:0.6)
                            continue
                        }
                    }
                }
                candidate=nil
                Thread.sleep(forTimeInterval:0.2)
            }
            guard let found else {return .init(message:request.prefilled ? "没有在目标 App 中看到预填内容，未发送；请到 App 核对草稿。" : "无法唯一定位空的输入框，未发送。")}
            (window,input)=found
        } else {
            guard matching.count == 1 else {return .init(message:"窗口标题不匹配或存在重名窗口。请重新识别目标，未发送。")}
            window=matching[0]
            var inputs=findInputs(tree(window))
            for _ in 0..<25 where inputs.isEmpty {
                Thread.sleep(forTimeInterval:0.2)
                inputs=findInputs(tree(window))
            }
            guard inputs.count == 1 else {return .init(message:"无法唯一定位输入框，请配置精确的输入框标签，未发送。")}
            input=inputs[0]
            guard normalized(input).isEmpty else {return .init(message:"目标输入框已有草稿或无法读取，未覆盖、未发送。")}
        }
        guard !tree(window).contains(where:{string($0,kAXRoleAttribute) == kAXSheetRole}) else {return .init(message:"目标窗口有弹窗，请先处理弹窗，未发送。")}
        let title=string(window,kAXTitleAttribute)
        // Refuse to alter the input unless the send control already has an unambiguous identity.
        if !request.prefilled {
            var writable:DarwinBoolean=false
            guard AXUIElementIsAttributeSettable(input,kAXValueAttribute as CFString,&writable) == .success,writable.boolValue else {return .init(message:"此 App 不允许后台填写输入框，暂不支持。")}
            guard buttons(tree(window)).count <= 1 else {return .init(message:"发送按钮不唯一，请配置准确标签，未填写。")}
            guard AXUIElementSetAttributeValue(input,kAXValueAttribute as CFString,request.text as CFString) == .success else {return .init(message:"填写失败，请检查目标 App；原文保留。")}
            Thread.sleep(forTimeInterval:0.25)
        }
        // A send control may only appear once the composer has text.
        var send:[AXUIElement]=[]
        for _ in 0..<30 {
            send=buttons(tree(window))
            if send.count == 1 && enabled(send[0]) {break}
            Thread.sleep(forTimeInterval:0.15)
        }
        guard same(normalized(input),request.text) else {return .init(message:"无法确认输入内容，未点击发送；请到目标 App 核对草稿。")}
        guard string(window,kAXTitleAttribute) == title else {return .init(message:"目标对话已变化，未点击发送；请检查目标草稿。")}
        guard send.count == 1,enabled(send[0]) else {return .init(message:"暂未找到唯一可用的发送或补充入口，未点击；文字已留在目标草稿中。")}
        // Recheck the current composer and modal state immediately before the one allowed press.
        let current=tree(window),currentInputs=findInputs(current)
        guard !current.contains(where:{string($0,kAXRoleAttribute) == kAXSheetRole}),
              currentInputs.count == 1,CFEqual(currentInputs[0],input),same(normalized(input),request.text),
              buttons(current).count == 1,CFEqual(buttons(current)[0],send[0]),enabled(send[0]) else {
            return .init(message:"发送前输入框或控件已变化，未点击；请检查目标草稿。")
        }
        // After this point a failed/late response must never cause an automatic retry.
        let status=AXUIElementPerformAction(send[0],kAXPressAction as CFString)
        guard status == .success else {return .init(message:"已尝试点击发送，结果不明确。请到目标 App 核对，勿直接重发。",uncertain:true)}
        // Input clearance is observable submission evidence, not proof of server receipt.
        for _ in 0..<15 {
            Thread.sleep(forTimeInterval:0.1)
            if normalized(input).isEmpty {return .init(message:"已提交到 App（输入框已清空）；可到原 App 查看。",submitted:true)}
        }
        return .init(message:"已点击发送，未能确认提交结果。请到目标 App 核对后再操作。",uncertain:true)
    }
    /// Chromium only exposes web content once an assistive client asks. Claude responds to AXManualAccessibility;
    /// ChatGPT and Grok Bot only to AXEnhancedUserInterface, which delays the tree again each time it is re-set.
    static func exposeWebContent(_ application:AXUIElement)->Bool {
        AXUIElementSetAttributeValue(application,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        guard (value(application,"AXEnhancedUserInterface") as? Bool) != true else {return false}
        AXUIElementSetAttributeValue(application,"AXEnhancedUserInterface" as CFString,kCFBooleanTrue)
        Thread.sleep(forTimeInterval:0.3)
        return true
    }
    /// Composers whose placeholder is reported as the value without a placeholder attribute.
    static let placeholders:Set<String>=["发消息或按住空格说话..."]
    /// Some apps convert full-width punctuation when prefilling, so compare compatibility-normalized text.
    static func same(_ a:String,_ b:String)->Bool {
        func fold(_ s:String)->String {s.replacingOccurrences(of:"\r\n",with:"\n").precomposedStringWithCompatibilityMapping.trimmingCharacters(in:.whitespacesAndNewlines)}
        return fold(a) == fold(b)
    }
    /// Web-based composers report their placeholder or a lone newline as the value when empty.
    static func normalized(_ input:AXUIElement)->String {
        let text=string(input,kAXValueAttribute).replacingOccurrences(of:"\r\n",with:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
        return hint(input).contains(text) || placeholders.contains(text) ? "" : text
    }
    static func main() {
        guard let line=readLine(),line.utf8.count<=65536,let data=line.data(using:.utf8),let request=try? JSONDecoder().decode(AgentDispatchRequest.self,from:data) else {return}
        let reply=run(request)
        if let data=try? JSONEncoder().encode(reply) {FileHandle.standardOutput.write(data+Data([10]))}
    }
}
