import AppKit
import SwiftUI

struct CardBodyEditor: NSViewRepresentable {
    @Binding var text: String
    let editable: Bool
    let font: NSFont
    let ink: NSColor

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        if let editor = scroll.documentView as? NSTextView {
            editor.drawsBackground = false
            editor.isRichText = false
            editor.importsGraphics = false
            editor.allowsUndo = true
            editor.textContainerInset = NSSize(width: 0, height: 2)
            editor.textContainer?.lineFragmentPadding = 0
            editor.delegate = context.coordinator
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let editor = scroll.documentView as? NSTextView else { return }
        editor.isEditable = editable
        editor.setAccessibilityLabel(L("卡片正文"))
        if editor.font != font { editor.font = font }
        if editor.textColor != ink { editor.textColor = ink }
        if editor.insertionPointColor != ink { editor.insertionPointColor = ink }
        if !editor.hasMarkedText(), editor.string != text {
            editor.string = text
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView, !editor.hasMarkedText() else { return }
            text.wrappedValue = editor.string
        }
    }
}
