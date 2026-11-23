import AppKit

final class ControlFloatingPanel: NSPanel {
    var cancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) {
        if let cancel { cancel() } else { super.cancelOperation(sender) }
    }

    override func sendEvent(_ event: NSEvent) {
        if let cancel, handlesCollapseKey(event) {
            cancel()
        } else {
            super.sendEvent(event)
        }
    }
}

final class CollapsibleWindow: NSWindow {
    var collapse: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if let collapse, handlesCollapseKey(event) {
            collapse()
        } else {
            super.sendEvent(event)
        }
    }
}

extension NSWindow {
    fileprivate func handlesCollapseKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.keyCode == 53,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              attachedSheet == nil, isKeyWindow else { return false }
        // The input method uses Esc to cancel marked text.
        return (firstResponder as? NSTextInputClient)?.hasMarkedText() != true
    }
}
