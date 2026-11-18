import AppKit
import SwiftUI

/// Native menu items contain only a title and a raster image with an explicit point size.
struct MarketAssetPicker:NSViewRepresentable {
    @Binding var selection:MarketAsset
    func makeCoordinator()->Coordinator { Coordinator(selection:$selection) }
    func makeNSView(context:Context)->NSPopUpButton {
        let button=NSPopUpButton(frame:.zero,pullsDown:false)
        button.controlSize = .regular
        button.font = .systemFont(ofSize:13)
        button.setAccessibilityLabel("交易对")
        let menu=NSMenu()
        for (index,asset) in MarketAsset.allCases.enumerated() {
            let item=NSMenuItem(title:asset.symbol,action:nil,keyEquivalent:"")
            item.tag=index;item.image=Self.images[asset]
            menu.addItem(item)
        }
        button.menu=menu;button.target=context.coordinator;button.action=#selector(Coordinator.choose(_:))
        return button
    }
    func updateNSView(_ button:NSPopUpButton,context:Context) {
        context.coordinator.selection=$selection
        button.selectItem(at:MarketAsset.allCases.firstIndex(of:selection) ?? 0)
    }
    @MainActor final class Coordinator:NSObject {
        var selection:Binding<MarketAsset>
        init(selection:Binding<MarketAsset>) { self.selection=selection }
        @objc func choose(_ sender:NSPopUpButton) {
            guard MarketAsset.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
            selection.wrappedValue=MarketAsset.allCases[sender.indexOfSelectedItem]
        }
    }
    @MainActor private static let images:[MarketAsset:NSImage] = {
        var images:[MarketAsset:NSImage]=[:]
        for asset in MarketAsset.allCases {
            let renderer=ImageRenderer(content:MarketAssetIcon(asset:asset,size:16).frame(width:16,height:16))
            renderer.scale=2
            if let cgImage=renderer.cgImage {
                images[asset]=NSImage(cgImage:cgImage,size:NSSize(width:16,height:16))
            }
        }
        return images
    }()
}
