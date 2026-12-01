import AppKit
import ImageIO
let assets=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let source=assets.appendingPathComponent("AppIcon.png")
guard let input=CGImageSourceCreateWithURL(source as CFURL,nil),let original=CGImageSourceCreateImageAtIndex(input,0,nil) else {fatalError("Cannot read icon")}
let iconset=assets.appendingPathComponent("AppIcon.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:iconset,withIntermediateDirectories:true)
func render(_ pixels:Int,_ url:URL) throws {
 let space=CGColorSpace(name:CGColorSpace.sRGB)!
 let context=CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:pixels*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 context.clear(CGRect(x:0,y:0,width:pixels,height:pixels))
 context.interpolationQuality = .high
 // Optical correction: 76.2% artwork with symmetric transparent padding.
 let inset=Double(pixels)*122/1024,side=Double(pixels)*780/1024
 context.draw(original,in:CGRect(x:inset,y:inset,width:side,height:side))
 let image=context.makeImage()!
 let rep=NSBitmapImageRep(cgImage:image)
 try rep.representation(using:.png,properties:[:])!.write(to:url)
}
for size in [16,32,128,256,512] {
 try render(size,iconset.appendingPathComponent("icon_\(size)x\(size).png"))
 try render(size*2,iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try render(1024,assets.appendingPathComponent("DockIcon.png"))
