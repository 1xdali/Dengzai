import AppKit
import SwiftUI

/// Bounded, reusable native-size images; display scales with nearest-neighbour sampling.
enum SouvenirRasterCache {
    private static let cache:NSCache<NSString,ImageBox> = {
        let cache=NSCache<NSString,ImageBox>();cache.totalCostLimit=4*1024*1024;cache.countLimit=240;return cache
    }()
    private final class ImageBox:NSObject { let image:CGImage;init(_ image:CGImage){self.image=image} }
    static func raster(_ pixels:[UInt32],width:Int,height:Int,transparentZero:Bool=false)->CGImage? {
        var bytes=[UInt8]();bytes.reserveCapacity(width*height*4)
        for rgb in pixels { bytes += [UInt8((rgb>>16)&255),UInt8((rgb>>8)&255),UInt8(rgb&255),transparentZero && rgb == 0 ? 0 : 255] }
        guard let provider=CGDataProvider(data:Data(bytes) as CFData) else { return nil }
        return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
    }
    static func scene(_ city:String)->CGImage? {
        cached("scene-"+city) { guard let scene=SouvenirScene.cities[city] else { return nil };return raster(scene.pixels,width:72,height:54) }
    }
    static func emblem(_ city:String)->CGImage? {
        cached("emblem-"+city) { raster(SouvenirEmblem.pixels(city:city),width:40,height:32,transparentZero:true) }
    }
    private static func cached(_ key:String,make:()->CGImage?)->CGImage? {
        if let box=cache.object(forKey:key as NSString) { return box.image }
        guard let image=make() else { return nil }
        cache.setObject(ImageBox(image),forKey:key as NSString,cost:image.bytesPerRow*image.height);return image
    }
}

/// Detailed two-tone LCD objects. City-specific silhouettes replace repeated 7×5 glyphs.
enum SouvenirEmblem {
    static func pixels(city:String)->[UInt32] {
        var canvas=SouvenirScene()
        let dark:UInt32=0x284735,ink:UInt32=0x46664b,light:UInt32=0x8ba77d
        func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:UInt32=0x46664b){canvas.box(x,y,w,h,c)}
        func line(_ x:Int,_ y:Int,_ xx:Int,_ yy:Int,_ c:UInt32=0x284735){canvas.line(x,y,xx,yy,c)}
        func circle(_ x:Int,_ y:Int,_ r:Int,_ c:UInt32=0x46664b){canvas.circle(x,y,r,c)}
        func poly(_ p:[(Int,Int)],_ c:UInt32=0x46664b){canvas.polygon(p,c)}
        let kind=FlightSouvenir.entries[city]?.kind ?? .gem
        // Some objects previously borrowed a vaguely similar generic icon.
        switch city {
        case "MUC","TSN":
            for x in [14,24] { circle(x,16,7);circle(x,16,4,0) }
            line(10,12,29,23,light);line(29,12,10,23,dark);box(15,23,10,3)
        case "BOS":
            box(18,10,5,15,dark);for y in stride(from:12,to:25,by:3){line(14,y,26,y)}
            circle(12,8,4);circle(28,8,4);line(14,11,18,17);line(25,11,22,17)
            for y in [16,20,24]{line(18,y,11,y+3);line(22,y,29,y+3)}
            poly([(18,25),(15,28),(24,28),(22,25)],dark)
        case "ARN","LIM":
            box(11,13,17,10);box(25,5,5,12);box(28,5,6,5);box(12,22,3,6,dark);box(24,22,3,6,dark)
            line(11,14,7,10);circle(29,7,1,dark);box(25,3,2,3);box(28,3,2,3)
            for x in stride(from:13,to:26,by:4){box(x,15,2,3,light)}
        case "BNE","OKA":
            circle(12,10,6);circle(28,10,6);circle(20,16,10);circle(20,18,3,dark)
            box(14,13,2,2,dark);box(25,13,2,2,dark);poly([(14,24),(12,29),(28,29),(26,24)],ink)
        case "JNZ":
            for y in [10,17,24]{line(5,y-2,34,y+3,dark);for x in [12,20,28]{box(x,y-3,5,5);box(x+1,y-2,2,1,light)}}
        case "XMN":
            poly([(10,6),(23,5),(29,9),(29,20),(10,20)],dark)
            box(9,20,23,5,light);for x in stride(from:11,to:30,by:3){box(x,20,1,5,dark)}
            for x in stride(from:12,to:27,by:4){box(x,20,2,3,dark)};box(11,25,2,4,dark);box(28,25,2,4,dark)
        case "SGN","MEL":
            box(12,15,17,11);box(14,17,13,7,light);box(28,18,5,5);box(29,19,3,3,0)
            box(10,27,24,2,dark);box(14,7,13,7,dark);box(12,13,17,2);line(20,3,20,7)
        case "PER":
            poly([(9,20),(14,17),(25,19),(29,24),(16,26)],dark);line(25,20,27,8);circle(28,7,3,dark)
            box(30,7,4,1,light);line(7,28,32,28,light)
        case "CJU":
            box(12,9,17,5,dark);box(15,4,11,6);box(14,14,13,15)
            box(16,16,3,2,dark);box(23,16,3,2,dark);box(20,17,2,6,dark);line(17,25,24,25,dark)
            box(10,28,22,2,dark);box(16,11,10,1,light)
        default:
            switch kind {
            case .boat:
                line(20,4,20,23);poly([(18,5),(8,20),(18,20)],ink);poly([(22,8),(30,20),(22,20)],light)
                poly([(6,23),(34,23),(29,28),(11,28)],dark);line(5,30,13,30,light);line(21,30,34,30,light)
            case .gate:
                poly([(7,11),(13,7),(27,7),(33,11)],dark);box(10,12,20,14);box(8,25,24,3,dark)
                for x in [13,19,25]{box(x,16,3,10,dark)};line(9,13,31,13,light);box(18,3,4,4)
            case .panda:
                circle(12,8,5,dark);circle(28,8,5,dark);circle(20,16,11,light)
                circle(15,15,4,dark);circle(25,15,4,dark);box(14,14,2,2,light);box(24,14,2,2,light)
                box(18,21,4,2,dark);line(20,23,20,25);line(17,25,23,25)
            case .mountain:
                poly([(3,28),(17,5),(35,28)],dark);poly([(17,5),(10,17),(16,15),(21,18)],light)
                poly([(19,28),(28,14),(38,28)],ink);line(3,30,36,30,light)
            case .tower:
                let twin=city=="KUL"
                for x in twin ? [13,25] : [20] {
                    line(x,3,x,26);box(x-2,9,5,17);box(x-5,15,11,3,dark);box(x-4,23,9,4,dark)
                    for y in [11,20]{box(x-1,y,2,2,light)}
                }
                box(8,28,25,2,dark)
            case .teacup,.cup:
                box(10,14,19,11);box(13,16,13,7,light);box(29,16,5,6);box(30,17,3,3,0)
                line(8,28,33,28);for x in [15,21,26]{line(x,10,x-1,7);line(x-1,7,x+1,4,light)}
            case .bowl:
                poly([(7,15),(33,15),(29,25),(12,25)],ink);box(14,26,12,2,dark)
                line(8,15,32,15,dark);line(14,9,29,5,dark);line(14,12,31,8,dark)
                for x in [12,18,24]{line(x,17,x+2,22,light)}
            case .lantern:
                box(15,5,11,3,dark);poly([(12,9),(28,9),(32,14),(30,23),(10,23),(8,14)],ink)
                for x in [14,20,26]{line(x,10,x,22,light)};box(15,24,11,2,dark);line(20,27,20,31)
            case .fan:
                poly([(4,12),(10,5),(29,5),(36,12),(20,26)],ink)
                for x in stride(from:7,to:35,by:5){line(20,26,x,9,light)};line(20,26,20,30,dark)
            case .scroll:
                box(10,6,21,21,light);box(8,5,4,24,dark);box(29,5,4,24,dark)
                for y in [11,16,21]{line(15,y,25,y,ink)};box(14,27,12,2)
            case .bell:
                circle(20,14,8);box(12,14,17,9);box(8,24,25,3,dark);box(18,4,5,3,dark);circle(20,29,2)
                line(15,13,15,21,light)
            case .bridge:
                box(5,24,30,3,dark);for x in [10,29]{box(x,7,3,21,dark)}
                for x in 6...34{let d=min(abs(x-11),abs(x-30));box(x,10+d/2,1,1);if x%3==0{line(x,11+d/2,x,23,light)}}
            case .music:
                line(17,6,17,24);line(29,4,29,22);line(17,6,29,4);line(17,9,29,7)
                circle(13,25,4);circle(25,23,4);box(12,24,2,2,light)
            case .flower,.leaf:
                line(20,12,20,29);poly([(20,24),(10,19),(11,25),(20,27)],ink)
                if kind == .flower {for p in [(14,9),(25,9),(13,17),(27,17),(20,5)]{circle(p.0,p.1,5)};circle(20,13,4,light)}
                else {poly([(20,23),(10,16),(14,7),(29,4),(29,17)],ink);line(16,19,26,8,light)}
            case .palm:
                box(19,13,3,17,dark);for p in [(7,10),(11,4),(29,4),(34,11)]{line(20,12,p.0,p.1);line(21,12,p.0,p.1+3,light)};box(12,30,18,1)
            case .gem:
                poly([(12,7),(28,7),(35,14),(20,29),(5,14)],ink);line(5,14,35,14,dark);line(12,7,20,29,light);line(28,7,20,29,light)
            case .windmill:
                poly([(16,12),(24,12),(27,29),(13,29)],ink);line(7,4,32,24,dark);line(32,4,7,24,dark)
                for p in [(7,4),(29,4),(7,22),(29,22)]{box(p.0,p.1,5,3,light)};box(18,23,4,6,dark)
            case .pyramid:
                poly([(3,28),(20,5),(37,28)],ink);poly([(20,5),(20,28),(37,28)],dark)
                for y in [19,24]{line(14,y,29,y,light)}
            case .balloon:
                circle(20,12,10);for x in [15,20,25]{line(x,5,x,20,light)};line(13,20,18,26);line(27,20,22,26);box(17,26,7,4,dark)
            case .clock:
                circle(20,16,12,dark);circle(20,16,10,light);line(20,16,20,9);line(20,16,26,18)
                for p in [(20,7),(29,16),(20,25),(11,16)]{box(p.0,p.1,1,1,dark)};box(17,2,7,2)
            case .train:
                box(10,5,21,21);box(12,8,7,7,light);box(22,8,7,7,light);line(11,18,30,18,light)
                circle(15,28,3,dark);circle(27,28,3,dark);box(15,3,10,2,dark);box(13,21,3,2,light);box(26,21,3,2,light)
            case .snow:
                for p in [(20,3),(7,7),(33,7),(6,25),(34,25),(20,30)]{line(20,16,p.0,p.1);circle(p.0,p.1,2,light)};circle(20,16,3,dark)
            case .shell:
                poly([(5,13),(10,6),(20,3),(30,6),(35,13),(25,28),(15,28)],ink)
                for x in stride(from:9,to:34,by:5){line(20,27,x,10,light)};box(15,28,11,2,dark)
            case .film:
                box(6,6,29,22,dark);box(12,10,17,14,light);for y in [8,14,20,25]{box(8,y,2,2,light);box(31,y,2,2,light)}
            case .flame:
                poly([(19,2),(24,12),(29,7),(33,23),(27,29),(13,29),(8,22),(14,11),(14,19)],ink)
                poly([(20,15),(26,25),(22,29),(16,27)],light)
            case .aurora:
                for x in 5...35 {let y=6+Int(4*sin(Double(x)/5));line(x,y,x,y+8,x%3==0 ? dark : light)}
                poly([(3,30),(11,22),(18,29),(28,21),(38,30)],dark)
            }
        }
        // Unique woven edging identifies each city even when the souvenir category repeats.
        let hash=city.utf8.reduce(UInt64(1469598103934665603)){($0 ^ UInt64($1)) &* 1099511628211}
        for i in 0..<8 {if hash & (1<<i) != 0 {box(2,4+i*3,1,2,light);box(37,4+i*3,1,2,light)}}
        return (0..<32).flatMap { y in Array(canvas.pixels[(y*72)..<(y*72+40)]) }
    }
}
struct SouvenirEmblemView:View {
    let cityID:String
    var body:some View {
        GeometryReader { geometry in
            if let image=SouvenirRasterCache.emblem(cityID) {
                let unit=max(1,floor(min(geometry.size.width/40,geometry.size.height/32)))
                Image(decorative:image,scale:1).resizable().interpolation(.none)
                    .frame(width:40*unit,height:32*unit).frame(width:geometry.size.width,height:geometry.size.height)
            }
        }.accessibilityHidden(true)
    }
}
