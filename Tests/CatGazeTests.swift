import AppKit
import CoreImage
@main struct Tests {
 static func main() throws {
  guard let image=CIImage(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])) else {fatalError("Missing fixture")}
  guard CatGaze.kernel != nil else {fatalError("Gaze kernel did not compile")}
  let gaze=CatGaze(),context=CIContext(),w=Int(image.extent.width),h=Int(image.extent.height)
  func pixels(_ frame:CIImage)->[UInt8] {
   var bytes=[UInt8](repeating:0,count:w*h*4)
   context.render(frame,toBitmap:&bytes,rowBytes:w*4,bounds:frame.extent,format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!)
   return bytes
  }
  let rest=pixels(gaze.render(image))

  gaze.set(CGPoint(x:1,y:-1))
  let moved=pixels(gaze.render(image));var changed=0
  for y in 0..<h {for x in 0..<w {
   let i=(y*w+x)*4
   let nearEyes=(160...395).contains(x) && (290...390).contains(y)
   if !nearEyes {assert(Array(rest[i..<i+4])==Array(moved[i..<i+4]),"Pixels outside eyes changed")}
   if rest[i] != moved[i] {changed += 1}
   assert(rest[i+3]==moved[i+3],"Alpha changed")
  }}
  assert(changed>50,"Eye movement was not rendered")
  // Each cardinal direction must move the dark pupil centroid across the eye center.
  func centroid(_ direction:CGPoint)->CGPoint {
   gaze.set(direction);let bytes=pixels(gaze.render(image));var sx=0.0,sy=0.0,n=0.0
   for y in 310..<357 {for x in 173..<218 {
    let i=(y*w+x)*4
    if bytes[i]<60 && bytes[i+1]<60 {sx+=Double(x);sy+=Double(y);n+=1}
   }}
   assert(n>20);return CGPoint(x:sx/n,y:sy/n)
  }
  let l=centroid(CGPoint(x:-1,y:0)),r=centroid(CGPoint(x:1,y:0))
  let u=centroid(CGPoint(x:0,y:1)),d=centroid(CGPoint(x:0,y:-1))
  assert(r.x-l.x>12,"Pupil cannot look both left and right")
  assert(d.y-u.y>10,"Pupil cannot look both up and down")
  for direction in [CGPoint(x:-1,y:0),CGPoint(x:1,y:0),CGPoint(x:0,y:1),CGPoint(x:0,y:-1)] {
   gaze.set(direction)
   let cg=context.createCGImage(gaze.render(image),from:image.extent)!
   try NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/coco-gaze-\(Int(direction.x))-\(Int(direction.y)).png"))
  }
  var point=CGPoint(x:1,y:-1)
  for _ in 0..<60 {point=CatGaze.eased(point,toward:.zero)}
  assert(abs(point.x)<0.00001 && abs(point.y)<0.00001)
  let center=CGPoint(x:100,y:100)
  let farLeft=CatGaze.target(mouse:CGPoint(x:-3000,y:100),eyes:center)
  let farRight=CatGaze.target(mouse:CGPoint(x:3000,y:100),eyes:center)
  let farAbove=CatGaze.target(mouse:CGPoint(x:100,y:3000),eyes:center)
  let diagonal=CatGaze.target(mouse:CGPoint(x:1100,y:2100),eyes:center)
  assert(farLeft.x < -0.99 && farRight.x > 0.99 && farAbove.y > 0.99)
  assert(abs(diagonal.y/diagonal.x-2)<0.001)
  assert(hypot(diagonal.x,diagonal.y)<=1)
  assert(CatGaze.target(mouse:center,eyes:center) == .zero)
  print("PASS gaze shader, eye displacement, unchanged surrounding pixels/alpha, and smooth return")
 }
}
