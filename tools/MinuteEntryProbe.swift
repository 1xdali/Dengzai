import AppKit
import SwiftUI

@main struct MinuteEntryProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        var minutes = 30
        let host = NSHostingView(rootView: MinuteEntry(title:"工作",value:Binding(get:{minutes},set:{minutes=$0}),range:1...240,accent:.mint).padding(10).frame(width:180,height:60))
        let panel = DengzaiPanel(contentRect:NSRect(x:-2000,y:-2000,width:180,height:60),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false; panel.contentView=host; panel.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded()
        func field(_ view:NSView)->NSTextField? {
            if let field=view as? NSTextField, field.isEditable {return field}
            return view.subviews.lazy.compactMap{field($0)}.first
        }
        guard let input=field(host) else {fatalError("Missing editable minute input")}
        func enter(_ text:String) {
            precondition(panel.makeFirstResponder(input))
            guard let editor=input.currentEditor() as? NSTextView else {fatalError("Missing native field editor")}
            editor.selectAll(nil); editor.insertText(text,replacementRange:editor.selectedRange())
            RunLoop.main.run(until:Date().addingTimeInterval(0.03))
            panel.makeFirstResponder(nil)
            RunLoop.main.run(until:Date().addingTimeInterval(0.05))
        }
        enter("29");precondition(minutes==29,"Typed minutes commit on focus loss")
        enter("");precondition(minutes==29,"Empty input restores current setting")
        enter("999");precondition(minutes==29,"Out-of-range input cannot change setting")
        enter("30");precondition(minutes==30)
        panel.orderOut(nil)
        print("PASS: native minute entry 30→29→30; empty and invalid edits preserve setting")
    }
}
