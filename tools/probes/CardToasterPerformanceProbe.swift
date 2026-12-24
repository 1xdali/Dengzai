import AppKit
import ApplicationServices
import SwiftUI

@main struct CardToasterPerformanceProbe {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("card-performance-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CardNoteStore(directory: root)
        let side = 4_000
        let sourceSize = CGSize(width: side, height: side)
        let colors = [NSColor.systemBlue, .systemOrange, .systemTeal]
        let photos: [NSImage] = colors.map { color in
            let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(color.cgColor)
            context.fill(CGRect(origin: .zero, size: sourceSize))
            return NSImage(cgImage: context.makeImage()!, size: sourceSize)
        }
        let text = String(repeating: "心流、止盈位、担心回撤后重新找机会。\n", count: 40)
        let start = ProcessInfo.processInfo.systemUptime
        #if CARD_BASELINE
        let card = try store.createCard(text: text, images: photos)
        #else
        let card = try await store.createCard(text: text, images: photos)
        #endif
        print(String(format: "Saving three 4000×4000 photos and card record: %.1f ms elapsed", (ProcessInfo.processInfo.systemUptime - start) * 1000))

        let reloaded = CardNoteStore(directory: root)
        func bitmapBytes(_ images: [NSImage]) -> Int {
            images.compactMap { $0.cgImage(forProposedRect: nil, context: nil, hints: nil) }
                .reduce(0) { $0 + $1.bytesPerRow * $1.height }
        }
        let decodeStart = ProcessInfo.processInfo.systemUptime
        #if CARD_BASELINE
        let previews = reloaded.images(for: card)
        let bytes = bitmapBytes(previews)
        #else
        let previews = await reloaded.previewImages(for: card)
        let bytes = bitmapBytes(previews)
        #endif
        print(String(format: "Cold preview load: %.1f ms elapsed; decoded bitmap storage: %.2f MiB", (ProcessInfo.processInfo.systemUptime - decodeStart) * 1000, Double(bytes) / 1_048_576))
        precondition(previews.count == 3)

        #if !CARD_BASELINE
        let draftURL = store.originalURL(for: card.imageFilenames[0])
        let draftData = try Data(contentsOf: draftURL)
        let draftStart = ProcessInfo.processInfo.systemUptime
        let draftPhotos = await Task.detached(priority: .userInitiated) {
            [.file(draftURL), .data(draftData), .image(photos[2])].compactMap(CardDraftPhoto.prepare)
        }.value
        precondition(draftPhotos.count == 3)
        for photo in draftPhotos {
            precondition(photo.preview.size == CGSize(width: 512, height: 512))
            let original = photo.original.cgImage(forProposedRect: nil, context: nil, hints: nil)
            precondition(original?.width == 1600 && original?.height == 1600)
        }
        let draftBytes = bitmapBytes(draftPhotos.map(\.preview))
        let originalBytes = bitmapBytes(draftPhotos.map(\.original))
        print(String(format: "Draft photos (file, clipboard data, dropped image): %.1f ms elapsed; %.2f MiB previews, %.2f MiB save bitmaps",
                     (ProcessInfo.processInfo.systemUptime - draftStart) * 1000,
                     Double(draftBytes) / 1_048_576, Double(originalBytes) / 1_048_576))
        let preferences = PreferencesController(
            store: NoteStore(directory: root.appendingPathComponent("notes"), readToken: { "" }),
            model: ClockModel(), market: nil, frameAutosaveName: nil
        )
        let probeArea = CGRect(x: 0, y: 0, width: 456, height: 640)
        let layout = ToasterLayout(ToasterPlacement(anchor: CGPoint(x: probeArea.midX, y: 0), area: probeArea, expanded: true))
        let host = NSHostingView(rootView: CardToasterView(store: store, layout: layout, onClose: {},
                                                          onOpenSettings: { preferences.show(page: .card, level: .floating) }))
        host.sizingOptions = []
        let window = CardToasterPanel(contentRect: NSRect(x: 120, y: 75, width: 456, height: 640),
                                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.contentView = host
        defer { window.orderOut(nil) }
        let originalFrame = window.frame
        func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
        func value(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((value(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func labels() -> [String] {
            (nodes(window) + nodes(host)).flatMap { node in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(node, $0) as? String } }
        }
        func button(_ label: String) -> NSObject {
            guard let node = (nodes(window) + nodes(host)).first(where: { node in
                value(node, "accessibilityRole") as? String == "AXButton" &&
                    ["accessibilityTitle", "accessibilityLabel"].contains { value(node, $0) as? String == L(label) }
            }) else { fatalError("Missing \(label): \(labels())") }
            return node
        }
        func press(_ label: String) {
            let node = button(label)
            let selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(node.method(for: selector), to: Press.self)(node, selector))
        }
        func bodyEditor(in view: NSView) -> NSTextView? {
            if let editor = view as? NSTextView, editor.accessibilityLabel() == L("卡片正文") { return editor }
            return view.subviews.lazy.compactMap { bodyEditor(in: $0) }.first
        }
        func dragLever(distance: CGFloat) {
            let start = NSPoint(x: 376, y: 154)
            let points = (0...8).map { NSPoint(x: start.x, y: start.y - distance * CGFloat($0) / 8) }
            for (index, point) in points.enumerated() {
                let type: NSEvent.EventType = index == 0 ? .leftMouseDown : index == 8 ? .leftMouseUp : .leftMouseDragged
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: index, clickCount: 1, pressure: 1)!
                window.sendEvent(event)
            }
        }
        func measureMotion(_ name: String, duration: UInt64, action: () -> Void) async {
            let interval = 0.008
            let started = ProcessInfo.processInfo.systemUptime
            var previous = started
            var samples: [(elapsed: Double, interval: Double)] = []
            let timer = Timer(timeInterval: interval, repeats: true) { _ in
                let now = ProcessInfo.processInfo.systemUptime
                samples.append(((now - started) * 1000, (now - previous) * 1000))
                previous = now
            }
            RunLoop.main.add(timer, forMode: .common)
            action()
            let dispatchTime = (ProcessInfo.processInfo.systemUptime - started) * 1000
            await wait(duration)
            timer.invalidate()
            let sorted = samples.sorted { $0.interval < $1.interval }
            guard let longest = sorted.last else { fatalError("Missing main-run-loop samples") }
            let p95 = sorted[Int(Double(sorted.count - 1) * 0.95)].interval
            print(String(format: "%@: input dispatch %.1f ms, main-run-loop p95 %.1f ms, max %.1f ms at +%.1f ms, %d intervals > 16.7 ms",
                         name, dispatchTime, p95, longest.interval, longest.elapsed, sorted.filter { $0.interval > 16.7 }.count))
        }
        func checkPaperBounds(_ cardLabel: String?) {
            let isLong = cardLabel == "SPECIMEN // \(card.formattedSerial)"
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                fatalError("Unable to capture card window")
            }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            func alpha(x: CGFloat, y: CGFloat) -> CGFloat {
                let pixelX = Int(x / host.bounds.width * CGFloat(bitmap.pixelsWide))
                let pixelY = Int((1 - y / host.bounds.height) * CGFloat(bitmap.pixelsHigh))
                return bitmap.colorAt(x: pixelX, y: pixelY)?.alphaComponent ?? 0
            }
            let nearSlot = alpha(x: 207, y: 230)
            let aboveShortCard = alpha(x: 207, y: 460)
            let nearSlotMismatch = cardLabel == nil ? nearSlot > 0.05 : nearSlot < 0.95
            if nearSlotMismatch || (isLong ? aboveShortCard < 0.95 : aboveShortCard > 0.05) {
                try? bitmap.representation(using: .png, properties: [:])?.write(
                    to: URL(fileURLWithPath: ".build/card-toaster-layout-failure.png"))
                fatalError("Unexpected paper bounds for \(cardLabel ?? "idle"), alpha near slot \(nearSlot), above short card \(aboveShortCard)")
            }
        }
        await measureMotion("Window open", duration: 400) { window.makeKeyAndOrderFront(nil) }
        let longCardLabel = "SPECIMEN // \(card.formattedSerial)"
        precondition(!labels().contains(longCardLabel), "The prepared card must stay hidden while idle")
        await measureMotion("First pop after opening", duration: 750) { dragLever(distance: 49) }
        precondition(labels().contains(longCardLabel))
        checkPaperBounds(longCardLabel)
        press("收起当前卡片")
        await wait(450)
        precondition(!labels().contains(longCardLabel))
        checkPaperBounds(nil)
        press("写一张新小卡")
        await wait(500)
        let textView = bodyEditor(in: host)!
        precondition(window.makeFirstResponder(textView))
        let startOfText = NSRange(location: 0, length: 0)
        let emptyCaret = textView.firstRect(forCharacterRange: startOfText, actualRange: nil)
        precondition(emptyCaret.height > 0 && textView.selectedRange() == startOfText)
        textView.insertText("写下此刻的想法… 情绪词与交易词会自动高亮", replacementRange: startOfText)
        await wait(100)
        let filledCaret = textView.firstRect(forCharacterRange: startOfText, actualRange: nil)
        precondition(hypot(emptyCaret.minX - filledCaret.minX, emptyCaret.minY - filledCaret.minY) < 1,
                     "First-line insertion point moved after typing: \(emptyCaret) → \(filledCaret)")
        let wholeText = NSRange(location: 0, length: textView.string.utf16.count)
        textView.insertText("", replacementRange: wholeText)
        await wait(100)
        precondition(textView.string.isEmpty && window.firstResponder === textView)
        let longDraft = (1...30).map { "Draft line \($0)" }.joined(separator: "\n")
        textView.insertText(longDraft, replacementRange: startOfText)
        await wait(100)
        let bodyScroll = textView.enclosingScrollView!
        precondition(textView.frame.height > bodyScroll.contentSize.height, "Long drafts must overflow the editor viewport")
        textView.scrollRangeToVisible(NSRange(location: longDraft.utf16.count, length: 0))
        precondition(bodyScroll.contentView.bounds.minY > 0)
        textView.scrollRangeToVisible(startOfText)
        precondition(bodyScroll.contentView.bounds.minY == 0)
        textView.insertText("", replacementRange: NSRange(location: 0, length: longDraft.utf16.count))
        await wait(100)
        func sendKey(_ keyCode: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                         isARepeat: false, keyCode: keyCode)!
            app.sendEvent(event)
        }
        let firstLine = "原生窗口写卡验收"
        let secondLine = "再写一行"
        let composedText = firstLine + "\n" + secondLine
        textView.insertText(firstLine, replacementRange: startOfText)
        sendKey(36, "\r", modifiers: .shift)
        await wait(100)
        precondition(textView.string == firstLine + "\n" && window.firstResponder === textView,
                     "Shift + Return must insert a newline and keep focus. Text: \(textView.string.debugDescription)")
        textView.insertText(secondLine, replacementRange: textView.selectedRange())
        sendKey(1, "s", modifiers: .command)
        await wait(500)
        precondition(store.cards.count == 1 && window.firstResponder === textView,
                     "Command + S must leave the unsaved draft open")
        press("保存")
        await wait(700)
        precondition(store.cards.count == 2 && store.cards.first?.text == composedText)
        let savedCard = store.cards.first!
        let savedLabel = "SPECIMEN // \(savedCard.formattedSerial)"
        precondition(labels().contains(savedLabel), "Saving a new card must reveal that card")

        press("编辑这张小卡")
        await wait(550)
        let savedEditor = bodyEditor(in: host)!
        let editedText = composedText + "\n保存后预览同一张卡"
        savedEditor.insertText(editedText, replacementRange: NSRange(location: 0, length: savedEditor.string.utf16.count))
        await wait(100)
        press("保存")
        await wait(750)
        precondition(store.cards.count == 2 && store.cards.first(where: { $0.id == savedCard.id })?.text == editedText)
        precondition(labels().contains(savedLabel) && labels().contains("保存后预览同一张卡"),
                     "Saving edits must reveal the updated card and its new text")
        press("收起当前卡片")
        await wait(450)
        await measureMotion("Short drag", duration: 550) { dragLever(distance: 10) }
        precondition(!labels().contains(where: { $0.contains("SPECIMEN // NO.") }), "Short drag must not pop: \(labels())")
        await measureMotion("Pop after composing", duration: 750) { dragLever(distance: 49) }
        guard let firstCard = labels().first(where: { $0.hasPrefix("SPECIMEN // NO.") }) else {
            fatalError("Drag failed to reveal a card: \(labels())")
        }
        checkPaperBounds(firstCard)
        await measureMotion("Switch", duration: 750) { dragLever(distance: 49) }
        let switchedLabels = labels()
        guard let switchedCard = switchedLabels.first(where: { $0.hasPrefix("SPECIMEN // NO.") && $0 != firstCard }) else {
            fatalError("Switch failed to reveal the next card: \(switchedLabels)")
        }
        checkPaperBounds(switchedCard)
        precondition(switchedLabels.contains("03 IMG") || firstCard == "SPECIMEN // \(card.formattedSerial)",
                     "Missing prepared photos after switching: \(switchedLabels)")
        await measureMotion("Retract", duration: 450) { press("收起当前卡片") }
        precondition(!labels().contains(where: { $0.contains("SPECIMEN // NO.") }))
        precondition(window.frame == originalFrame)
        dragLever(distance: 49)
        await wait(600)
        let cardBeforeSettings = labels().first { $0.hasPrefix("SPECIMEN // NO.") }
        precondition(cardBeforeSettings != nil)
        press("设置")
        await wait(250)
        precondition(preferences.isVisible && preferences.selectedPage == .card)
        precondition(window.isVisible && labels().contains { $0 == cardBeforeSettings })
        precondition(app.windows.contains { $0.isVisible && $0.title == L("灯仔设置") && $0.level == window.level })
        preferences.dismiss()
        let export = try await store.ensureExportFile(for: card)
        let firstExport = try export.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        _ = try await store.ensureExportFile(for: card)
        let reusedExport = try URL(fileURLWithPath: export.path).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        precondition(firstExport == reusedExport)
        print("PASS: native compose, stable caret, Shift + Return, Command + S leaves draft open, multiline save, lever drags, short and long card paper bounds, switching, retract, card settings and cached HD export")

        if cardBeforeSettings != longCardLabel {
            dragLever(distance: 49)
            await wait(600)
        }
        precondition(labels().contains(longCardLabel))
        let originalURLs = card.imageFilenames.map(store.originalURL)
        let damaged = Data("unreadable attachment".utf8)
        try damaged.write(to: originalURLs[0], options: .atomic)
        let attachmentsBeforeEdit = try originalURLs.map { try Data(contentsOf: $0) }
        let indexURL = store.directory.appendingPathComponent("index.json")
        let indexBeforeEdit = try Data(contentsOf: indexURL)
        press("编辑这张小卡")
        await wait(550)
        precondition(labels().contains(CardNoteError.unreadableAttachments.localizedDescription), "\(labels())")
        let editor = bodyEditor(in: host)!
        precondition(window.makeFirstResponder(editor))
        editor.insertText("Changed text", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        await wait(100)
        precondition(value(button("保存"), "isAccessibilityEnabled") as? Bool == false)
        let indexAfterEdit = try Data(contentsOf: indexURL)
        let afterBytes = try originalURLs.map { try Data(contentsOf: $0) }
        precondition(indexAfterEdit == indexBeforeEdit && afterBytes == attachmentsBeforeEdit)
        print("PASS: editing a card with an unreadable attachment displays the error, disables Save and preserves the index and original files")
        #endif
    }
}
