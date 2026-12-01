import AppKit
enum ImageSampler {
    static func sample(_ image:CGImage,x:Double,y:Double,radius:Int=2) throws -> RGB {
        guard x.isFinite,y.isFinite else {throw NSError(domain:"取色",code:1)}
        let w=image.width,h=image.height
        var bytes=[UInt8](repeating:0,count:w*h*4)
        guard let context=CGContext(data:&bytes,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                    space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else {throw NSError(domain:"取色",code:2)}
        context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        let px=min(w-1,max(0,Int(x*Double(w)))),py=min(h-1,max(0,Int(y*Double(h))))
        let r=max(0,min(8,radius))
        var red=[Float](),green=[Float](),blue=[Float]()
        for iy in max(0,py-r)...min(h-1,py+r) {
            for ix in max(0,px-r)...min(w-1,px+r) {
                let i=(iy*w+ix)*4
                red.append(Float(bytes[i])/255);green.append(Float(bytes[i+1])/255);blue.append(Float(bytes[i+2])/255)
            }
        }
        return RGB(r:red.sorted()[red.count/2],g:green.sorted()[green.count/2],b:blue.sorted()[blue.count/2])
    }
}
extension RGB {
    static func fromHex(_ text:String)->RGB? {
        let string=text.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:"#",with:"")
        guard string.count==6,let value=UInt32(string,radix:16) else {return nil}
        return RGB(r:Float((value>>16)&255)/255,g:Float((value>>8)&255)/255,b:Float(value&255)/255)
    }
    var hex:String {String(format:"#%02X%02X%02X",Int(Matte.clamp(r)*255),Int(Matte.clamp(g)*255),Int(Matte.clamp(b)*255))}
}
