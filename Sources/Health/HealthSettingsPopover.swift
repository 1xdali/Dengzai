import AppKit
import SwiftUI

extension View {
    func healthSettingsPopover<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        background(HealthSettingsPopover(isPresented: isPresented, content: content))
    }
}

private struct HealthSettingsPopover<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let content: () -> Content

    func makeNSView(context: Context) -> NSView { NSView() }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func updateNSView(_ anchor: NSView, context: Context) {
        context.coordinator.update(anchor: anchor, presentation: $isPresented, content: content)
    }

    static func dismantleNSView(_ anchor: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject, NSPopoverDelegate {
        private var popover: NSPopover?
        private var presentation: Binding<Bool>?
        private var pendingShow: Task<Void, Never>?

        func update(anchor: NSView, presentation: Binding<Bool>, content: () -> Content) {
            self.presentation = presentation
            pendingShow?.cancel()
            pendingShow = nil

            guard presentation.wrappedValue else {
                popover?.close()
                return
            }

            if let popover, let host = popover.contentViewController as? NSHostingController<Content> {
                host.rootView = content()
            } else {
                let host = NSHostingController(rootView: content())
                host.sizingOptions = [.preferredContentSize]
                let popover = NSPopover()
                popover.behavior = .transient
                popover.animates = false
                popover.contentViewController = host
                popover.delegate = self
                self.popover = popover
            }

            guard let popover, !popover.isShown else { return }
            pendingShow = Task { @MainActor [weak anchor, weak popover] in
                guard !Task.isCancelled, presentation.wrappedValue,
                      let anchor, anchor.window != nil, let popover else { return }
                popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
            }
        }

        func popoverDidClose(_ notification: Notification) {
            if let presentation, presentation.wrappedValue {
                presentation.wrappedValue = false
            }
        }

        func stop() {
            pendingShow?.cancel()
            pendingShow = nil
            popover?.delegate = nil
            popover?.close()
            popover = nil
            presentation = nil
        }
    }
}
