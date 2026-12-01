import SwiftUI
import AppKit
@main struct FadeGradientRenderTests {
 @MainActor static func main() {
  let w=240,h=120
  for angle in [0.0,45,90,-90,180] {
   var config=AIConfig();config.bottomFadeEnabled=true;config.bottomFadeStart=0.2;config.bottomFadeEnd=0.8;config.bottomFadeAngle=angle
   let endpoints=BottomFade.gradientEndpoints(angle:angle,aspect:Double(w)/Double(h))
   let stops=BottomFade.gradientSamples(config:config,time:0).map {Gradient.Stop(color:Color.white.opacity(Double($0.alpha)),location:$0.position)}
   let gradient=LinearGradient(stops:stops,startPoint:UnitPoint(x:endpoints.0.x,y:endpoints.0.y),endPoint:UnitPoint(x:endpoints.1.x,y:endpoints.1.y)).frame(width:CGFloat(w),height:CGFloat(h))
   let renderer=ImageRenderer(content:gradient);renderer.scale=1
   guard let image=renderer.cgImage else {fatalError("render failed")}
   let bitmap=NSBitmapImageRep(cgImage:image)
   let projection=BottomFade.Projection(angle:angle,aspect:Double(w)/Double(h))
   var error=0.0
   for y in 1..<(h-1) {for x in 1..<(w-1) {
    let expected=Double(BottomFade.factor(position:projection.position(x:(Double(x)+0.5)/Double(w),y:(Double(y)+0.5)/Double(h)),config:config))
    error=max(error,abs(bitmap.colorAt(x:x,y:y)!.alphaComponent-expected))
   }}
   precondition(error<0.015,"preview alpha mismatch at \(angle): \(error)")
   print("PASS rendered gradient angle \(angle), max alpha error \(error)")
  }
 }
}
