import Foundation

struct AgentDispatchTarget: Codable, Identifiable, Equatable, Sendable {
    var id=UUID().uuidString
    var name:String
    var bundleID:String
    var enabled=true
    var windowTitle=""
    var inputHint=""
    /// Empty means the worker accepts one of the common send labels.
    var sendTitle=""
    /// "new", a deep link or a bare conversation ID; empty keeps the fixed-window mode.
    var conversation=""
    init(name:String,bundleID:String,conversation:String="") {self.name=name;self.bundleID=bundleID;self.conversation=conversation}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        id=try c.decode(String.self,forKey:.id);name=try c.decode(String.self,forKey:.name);bundleID=try c.decode(String.self,forKey:.bundleID)
        enabled=try c.decodeIfPresent(Bool.self,forKey:.enabled) ?? true
        windowTitle=try c.decodeIfPresent(String.self,forKey:.windowTitle) ?? ""
        inputHint=try c.decodeIfPresent(String.self,forKey:.inputHint) ?? ""
        sendTitle=try c.decodeIfPresent(String.self,forKey:.sendTitle) ?? ""
        conversation=try c.decodeIfPresent(String.self,forKey:.conversation) ?? ""
    }
}
struct AgentDispatchRequest:Codable,Sendable {
    var action:String
    var pid:Int32
    var target:AgentDispatchTarget
    var text=""
    /// Use the app's focused window after a deep link instead of matching a window title.
    var focused=false
    /// The deep link already placed the text in the composer; only verify and press send.
    var prefilled=false
}
struct AgentDispatchReply:Codable,Sendable {
    var message:String
    var windows:[String]=[]
    var controls:[String]=[]
    var submitted=false
    var uncertain=false
    /// Only answered by status/permission; optional so replies from older workers still decode.
    var trusted:Bool?=nil
}

/// Deep links verified against the installed apps (2026-11): ChatGPT, Grok Bot and Claude's new chat accept prefilled text;
/// Alma, Claude conversations and Doubao only navigate, and the worker fills the composer.
enum AgentDispatchRoute {
    enum Kind:Equatable {case chatGPT,claude,grok,alma,doubao,generic}
    static func kind(_ bundleID:String)->Kind {
        switch bundleID {
        case "com.openai.codex":return .chatGPT
        case "com.anthropic.claudefordesktop":return .claude
        case "com.bot.pc.doubao":return .doubao
        case "com.anysphere.sand":return .grok
        case "com.yetone.alma":return .alma
        default:return .generic
        }
    }
    static func supportsNewChat(_ bundleID:String)->Bool {[.chatGPT,.claude,.alma,.doubao].contains(kind(bundleID))}
    static let grokPrefillLimit=1000
    static let prefillLimit=4000
    /// Strict encoding: URLSearchParams in the target apps decodes "+" as a space.
    static func encode(_ text:String)->String {
        text.addingPercentEncoding(withAllowedCharacters:CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
    }
    private static func identifier(_ value:String,after prefixes:[String])->String? {
        var rest=value
        if let prefix=prefixes.first(where:{value.lowercased().hasPrefix($0)}) {rest=String(value.dropFirst(prefix.count))}
        else if value.contains("://") {return nil}
        rest=String(rest.prefix {$0 != "?" && $0 != "&" && $0 != "#" && $0 != "/"})
        return rest.range(of:"^[A-Za-z0-9_-]{1,128}$",options:.regularExpression) == nil ? nil : rest
    }
    /// Canonical link without text, or nil when the value cannot be understood for this app.
    static func link(bundleID:String,conversation raw:String)->String? {
        let value=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty else {return nil}
        let new=value == "new"
        switch kind(bundleID) {
        case .chatGPT:
            if new {return "codex://threads/new"}
            return identifier(value,after:["codex://threads/"]).map {"codex://threads/"+$0}
        case .claude:
            if new {return "claude://claude.ai/new"}
            return identifier(value,after:["https://claude.ai/chat/","claude://claude.ai/chat/","claude.ai/chat/"]).map {"claude://claude.ai/chat/"+$0}
        case .doubao:
            let page=new ? "https://www.doubao.com/chat/" : identifier(value,after:["https://www.doubao.com/chat/","https://doubao.com/chat/","www.doubao.com/chat/","doubao.com/chat/"]).map {"https://www.doubao.com/chat/"+$0}
            return page.map {"doubaoapp://doubaoapp/open-url?url="+encode($0)}
        case .grok:
            guard !new else {return nil}
            if let range=value.range(of:"[?&]id=",options:.regularExpression) {return identifier(String(value[range.upperBound...]),after:[]).map {"grokbot://app/v1/agent?id="+$0}}
            return identifier(value,after:["grokbot://app/v1/agent/"]).map {"grokbot://app/v1/agent?id="+$0}
        case .alma:
            if new {return "alma://thread/new"}
            return identifier(value,after:["alma://thread/"]).map {"alma://thread/"+$0}
        case .generic:
            guard !new,let url=URL(string:value),let scheme=url.scheme,!["http","https","file"].contains(scheme.lowercased()) else {return nil}
            return value
        }
    }
    /// The URL to open for one dispatch, and whether it already carries the text.
    static func url(bundleID:String,conversation:String,text:String)->(url:URL,prefilled:Bool)? {
        guard let link=link(bundleID:bundleID,conversation:conversation) else {return nil}
        var result=link,prefilled=false
        switch kind(bundleID) {
        case .chatGPT where text.count<=prefillLimit:
            result=link+"?prompt="+encode(text);prefilled=true
        case .claude where link == "claude://claude.ai/new" && text.count<=prefillLimit:
            result=link+"?q="+encode(text);prefilled=true
        case .grok where text.count<=grokPrefillLimit:
            result=link.replacingOccurrences(of:"grokbot://app/v1/agent?",with:"grokbot://app/v1/prompt?")+"&text="+encode(text);prefilled=true
        default:break
        }
        return URL(string:result).map {($0,prefilled)}
    }
}

/// Send-like actions only. A running task's Stop control must never be treated as submission.
enum AgentDispatchSubmitLabels {
    static let standard:Set<String>=["发送","发送消息","Send","Send message","Send Message","Submit","flow-end-msg-send","Queue message","Queue Message","加入队列","添加到队列"]
    static let followUp:Set<String>=["引导","排队","引导提示","将提示加入队列","Steer","Queue"]
    static let stop:Set<String>=["停止","停止生成","停止响应","Stop","Stop generating","Stop response"]
    static func accepted(bundleID:String)->Set<String> {
        bundleID == "com.openai.codex" ? standard.union(followUp) : standard
    }
}
