import AppKit
import ImageIO

// Export generated artwork through one production mask and size convention.
// Only the opaque tile's centerline bounds are used; stray alpha outside it is discarded.
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let source=root.appendingPathComponent("Resources/AppIcons/source")
let output=root.appendingPathComponent("Resources/AppIcons")
let names=["classic","peek","pixel","vinyl","face","retro","blueprint","venom"]
let requested=Array(CommandLine.arguments.dropFirst())
guard requested.allSatisfy(names.contains) else { fatalError("Unknown icon: \(requested.filter { !names.contains($0) })") }
for name in requested.isEmpty ? names : requested {
    let url=source.appendingPathComponent(name+".png")
    guard let image=NSImage(contentsOf:url),let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else { fatalError("Missing artwork: \(name)") }
    let w=cg.width,h=cg.height
    if name == "venom" {
        let size = 512
        guard let context=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,
                                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
            fatalError("Could not allocate bitmap: \(name)")
        }
        context.interpolationQuality = .high
        context.setShadow(offset: CGSize(width: 0, height: -7), blur: 12,
                          color: CGColor(gray: 0, alpha: 0.24))
        context.draw(cg,in:CGRect(x:0,y:0,width:size,height:size))
        let target=output.appendingPathComponent(name+".png")
        try NSBitmapImageRep(cgImage:context.makeImage()!).representation(using:.png,properties:[:])!.write(to:target)
        print("\(name): \(w)×\(h) → \(size)px, original framing with a soft shadow")
        continue
    }
    var pixels=[UInt8](repeating:0,count:w*h*4)
    let bounds:CGRect=pixels.withUnsafeMutableBytes { bytes in
        let context=CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))
        func opaque(_ x:Int,_ y:Int)->Bool { bytes[(y*w+x)*4+3] > 250 }
        let xs=(0..<w).filter { opaque($0,h/2) }
        let ys=(0..<h).filter { opaque(w/2,$0) }
        guard let x0=xs.first,let x1=xs.last,let y0=ys.first,let y1=ys.last else { fatalError("No opaque tile: \(name)") }
        return CGRect(x:x0,y:y0,width:x1-x0+1,height:y1-y0+1)
    }
    // AppKit draws in bottom-left coordinates, matching the bitmap context above.
    for size in name == "classic" ? [512,1024] : [512] {
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        NSGraphicsContext.current?.imageInterpolation=name == "pixel" ? .none : .high
        let side=CGFloat(size),tile=CGRect(x:side/16,y:side/16,width:side*0.875,height:side*0.875)
        NSBezierPath(roundedRect:tile,xRadius:tile.width*0.22,yRadius:tile.height*0.22).addClip()
        image.draw(in:tile,from:bounds,operation:.copy,fraction:1)
        NSGraphicsContext.restoreGraphicsState()
        let target=size == 1024 ? root.appendingPathComponent(".build/AppIcon-classic-1024.png") : output.appendingPathComponent(name+".png")
        try rep.representation(using:.png,properties:[:])!.write(to:target)
    }
    print("\(name): source tile \(bounds) → 512px, transparent exterior")
}
