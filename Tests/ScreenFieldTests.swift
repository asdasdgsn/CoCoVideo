import Foundation
@main struct ScreenFieldTests {
 static func main() {
  let w=256,h=128,key=RGB(r:0.1,g:0.6,b:0.22)
  var pixels=[UInt8](repeating:255,count:w*h*4),mask=[UInt8](repeating:0,count:w*h)
  for y in 0..<h {for x in 0..<w {
   let t=Float(x)/Float(w-1),i=(y*w+x)*4
   pixels[i]=UInt8((0.08+0.04*t)*255);pixels[i+1]=UInt8((0.5+0.2*t)*255);pixels[i+2]=UInt8((0.2+0.04*t)*255)
  }}
  // Bright effect excluded from background estimation.
  for y in 40..<80 {for x in 100..<140 {let i=(y*w+x)*4;pixels[i]=255;pixels[i+1]=220;pixels[i+2]=100;mask[y*w+x]=255}}
  let field=ScreenField(rgba:pixels,width:w,height:h,mask:mask,key:key)
  precondition(abs(field.color(x:40,y:30).g-0.531)<0.025)
  precondition(abs(field.color(x:210,y:90).g-0.665)<0.025)
  precondition(field.color(x:120,y:60).r<0.15,"light must not contaminate screen plate")
  let fallback=ScreenField(rgba:pixels,width:w,height:h,mask:Array(repeating:255,count:w*h),key:key)
  precondition(fallback.color(x:120,y:60)==key)
  let effectZone=Zone(x:0,y:0,width:1,height:1,kind:"effect")
  let excluded=ScreenField(rgba:pixels,width:w,height:h,mask:Array(repeating:0,count:w*h),key:key,zones:[effectZone])
  precondition(excluded.color(x:40,y:30)==key, "marked faint light must not be sampled as screen")
  print("PASS: varying screen field, explicit effect exclusion, no-sample fallback")
 }
}
