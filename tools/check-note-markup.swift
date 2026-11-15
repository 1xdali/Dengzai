import Foundation
struct NoteError: Error { let message: String }
struct Draft { var id = "x"; var title = ""; var body = ""; var link = ""; var created = Date() }
enum Notebook { static let dataSource = "ds" }
enum MediaFiles { static func validateSize(_ n: Int) throws {} }

@main enum Check {
    static func main() throws {
        let body = "# 标题\r\n- [ ] 待办\r\n- [x] 完成\r\n- 项\r\n1. 一\r\n> 引\r\n**" + String(repeating: "👨‍👩‍👧", count: 900) + "** [a](rel/path) [b](https://x.com)\r\n```\r\ncode \"q\"\r\n```"
        let blocks = NoteMarkup.parse(body)
        print(blocks.map { "\($0)".prefix(40) })
        let kids = try NoteMarkup.children(blocks)
        for k in kids {
            let t = k["type"] as! String
            let rt = (k[t] as! [String: Any])["rich_text"] as? [[String: Any]] ?? []
            for r in rt { let c = (r["text"] as! [String: Any])["content"] as! String; precondition(c.utf16.count <= 2000); precondition(c.unicodeScalars.first != "\u{200D}" && c.unicodeScalars.last != "\u{200D}") }
            print(t, rt.count, rt.map { ($0["text"] as! [String: Any])["link"] != nil })
        }
        precondition(kids.contains { $0["type"] as? String == "to_do" && ($0["to_do"] as! [String: Any])["checked"] as? Bool == true })
        let many = String(repeating: "**a** ", count: 120)
        print("split blocks:", try NoteMarkup.children(NoteMarkup.parse(many)).count)
        let html = AppleNotesClient.renderHTML(title: "T\"<&", body: body, link: "")
        print(AppleNotesClient.escapeAppleScript(html).prefix(400))
        print("OK")
    }
}
