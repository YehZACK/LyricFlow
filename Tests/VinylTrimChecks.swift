import Foundation
#if canImport(UIKit)
import UIKit
#endif

@main enum VinylTrimChecks {
    typealias Pixel = [UInt8]
    static let paper: Pixel = [255, 255, 255, 255]
    static let ink: Pixel = [0, 0, 0, 255]
    static let clear: Pixel = [0, 0, 0, 10]
    static let solid: Pixel = [33, 65, 120, 255]

    static func raster(_ w: Int, _ h: Int, _ pixel: (Int, Int) -> Pixel) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(w * h * 4)
        for y in 0..<h {
            for x in 0..<w { bytes.append(contentsOf: pixel(x,y)) }
        }
        return bytes
    }

    static func pattern(_ x: Int, _ y: Int) -> Pixel {
        [UInt8((x * 19 + y * 7) % 210), UInt8((x * 11 + y * 29) % 213), 94, 255]
    }

    @discardableResult static func check(_ name: String, _ width: Int, _ height: Int,
                                        _ expected: CGRect, _ pixel: (Int, Int) -> Pixel) -> CGRect {
        let bytes = raster(width, height, pixel)
        let actual = VinylTrim.contentBounds(bytes, width: width, height: height)
        precondition(actual == expected, "\(name) expected \(expected), got \(String(describing: actual))")
        let square = VinylTrim.square(in: actual!, imageSize: CGSize(width: width, height: height), portrait: false)
        precondition(actual!.contains(square) && square.width == square.height)
        print("PASS \(name)")
        return actual!
    }

    static func main() {
        let full = CGRect(x: 0, y: 0, width: 100, height: 100)
        check("white frame",100,100,CGRect(x: 9, y: 7, width: 82, height: 86)) { x,y in
            (9..<91).contains(x) && (7..<93).contains(y) ? solid : paper
        }
        check("asymmetric near-white frame",100,100,CGRect(x: 6, y: 12, width: 86, height: 80)) { x,y in
            (6..<92).contains(x) && (12..<92).contains(y) ? pattern(x,y) : [242,248,255,255]
        }
        check("black letterbox",160,120,CGRect(x: 0,y: 20,width: 160,height: 80)) { x,y in
            (20..<100).contains(y) ? pattern(x,y) : ink
        }
        check("transparent padding alpha 10",100,100,CGRect(x: 10,y: 11,width: 80,height: 78)) { x,y in
            (10..<90).contains(x) && (11..<89).contains(y) ? pattern(x,y) : clear
        }
        let portrait = check("portrait with white margins",120,180,CGRect(x: 15,y: 10,width: 90,height: 160)) { x,y in
            (15..<105).contains(x) && (10..<170).contains(y) ? pattern(x,y) : paper
        }
        let size = CGSize(width:120, height:180)
        let crop = VinylTrim.square(in: portrait, imageSize:size, portrait:true)
        precondition(crop.width == 90 && crop.minY < 45 && crop.minY >= 10)
        let face = CGRect(x:0.1,y:0.04,width:0.24,height:0.16)
        let onEdge = VinylTrim.square(in:portrait,imageSize:size,portrait:true,faces:face)
        precondition(onEdge.minY == 10 && portrait.contains(onEdge))
        check("solid edge bars 94 percent, delta 18",100,100,CGRect(x:0,y:8,width:100,height:92)) { x,y in
            if y >= 8 { return pattern(x,y) }
            if x < 6 { return ink }
            return y == 0 ? [38, 80, 100, 255] : [56, 62, 118, 255]
        }
        check("93 percent is not a bar",100,100,full) { x,y in
            y == 0 && x >= 7 ? solid : pattern(x,y)
        }
        check("full bleed",100,100,full,pattern)
        check("full bleed smooth gradient",100,100,full) { _,y in
            [UInt8(y * 2), 120, 89, 255]
        }
        check("stacked transparent and white mats",100,100,CGRect(x:9,y:9,width:82,height:82)) { x,y in
            let edge = min(x, y, 99-x, 99-y)
            if edge < 4 { return clear }
            return edge < 9 ? paper : pattern(x,y)
        }
        check("all white",100,100,full) { _,_ in paper }
        check("all transparent",100,100,full) { _,_ in clear }
        check("flat colour",100,100,full) { _,_ in solid }
        check("minimal artwork below 30 percent",100,100,full) { x,y in
            (25..<75).contains(x) && (21..<79).contains(y) ? solid : paper
        }
        check("exactly 30 percent",100,100,CGRect(x:25,y:20,width:50,height:60)) { x,y in
            (25..<75).contains(x) && (20..<80).contains(y) ? solid : paper
        }
        check("different bars on all sides",100,100,CGRect(x:10,y:15,width:80,height:70)) { x,y in
            guard (10..<90).contains(x) else { return ink }
            return (15..<85).contains(y) ? pattern(x,y) : paper
        }
        let round = raster(200,200) { x,y in
            hypot(Double(x) - 99.5, Double(y) - 99.5) <= 72 ? solid : paper
        }
        let bounds = VinylTrim.contentBounds(round,width:200,height:200)!
        let disc = VinylTrim.square(in:bounds,imageSize:CGSize(width:200,height:200),portrait:true)
        precondition((140...144).contains(disc.width))
        for degree in 0..<360 {
            let angle = Double(degree) * .pi / 180
            let x = Int(disc.midX + cos(angle) * disc.width / 2.08)
            let y = Int(disc.midY + sin(angle) * disc.height / 2.08)
            precondition(round[(y*200+x)*4] == solid[0])
        }
        precondition(VinylTrim.contentBounds([],width:1,height:1) == nil)
        precondition(VinylTrim.contentBounds([],width:Int.max,height:2) == nil)
        print("PASS circular matte, 360 rotating rim samples, invalid inputs")
        #if canImport(UIKit)
        let bytes = raster(120,100) { x,y in
            (12..<92).contains(x) && (7..<87).contains(y) ? solid : paper
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let cg = CGImage(width:120,height:100,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:480,
                         space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:info,provider:provider,decode:nil,
                         shouldInterpolate:false,intent:.defaultIntent)!
        let original = UIImage(cgImage:cg)
        let result = VinylArtwork.cover(original)
        precondition(result.cgImage?.width == 80 && result.cgImage?.height == 80)
        precondition(result === VinylArtwork.cover(original))
        let rgba = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = CGContext(data:nil,width:80,height:80,bitsPerComponent:8,bytesPerRow:320,
                            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:rgba)!
        ctx.draw(result.cgImage!, in: CGRect(x:0,y:0,width:80,height:80))
        let pixels = ctx.data!.assumingMemoryBound(to:UInt8.self)
        for i in 0..<(80 * 80) { precondition(pixels[i * 4] == solid[0]) }
        print("PASS CoreGraphics crop orientation and image cache")
        #endif
    }
}
