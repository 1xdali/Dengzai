import AppKit
let size = 1024
let image = NSImage(contentsOfFile: "Resources/AppIcon-source.jpg")!
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for pixels in [16, 32, 128, 256, 512] {
 for scale in [1, 2] {
  let n = pixels * scale
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  image.draw(in: NSRect(x: 0, y: 0, width: n, height: n)); NSGraphicsContext.restoreGraphicsState()
  let name = "icon_\(pixels)x\(pixels)" + (scale == 2 ? "@2x" : "") + ".png"
  try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
 }
}
