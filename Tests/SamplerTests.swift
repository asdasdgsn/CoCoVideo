import AppKit
@main struct SamplerTests {
 static func main() throws {
  let bytes:[UInt8]=[255,0,0,255, 0,255,0,255, 0,0,255,255, 255,255,255,255]
  let image=CGImage(width:2,height:2,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:8,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:CGDataProvider(data:Data(bytes) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
  let top=try ImageSampler.sample(image,x:0,y:0,radius:0)
  let bottom=try ImageSampler.sample(image,x:0,y:1,radius:0)
  precondition(top.r>0.99 && top.b<0.01,"top-left must sample red")
  precondition(bottom.b>0.99 && bottom.r<0.01,"bottom-left must sample blue")
  precondition(RGB.fromHex("#208C40")==RGB(r:32/255,g:140/255,b:64/255))
  precondition(RGB.fromHex("GG0000")==nil)
  print("PASS: native image sampler orientation, boundaries and hex input")
 }
}
