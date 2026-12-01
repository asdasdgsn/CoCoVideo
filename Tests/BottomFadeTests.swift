import Foundation
@main struct BottomFadeTests {
 static func main() throws {
  var c=AIConfig()
  let p=MattePixel(rgb:RGB(r:0.8,g:0.3,b:0.1),a:0.4)
  precondition(BottomFade.apply(p,y:1,config:c).a==p.a)
  c.bottomFadeEnabled=true;c.bottomFadeStart=0.2;c.bottomFadeEnd=0.8
  try c.validate()
  precondition(BottomFade.apply(p,y:0.1,config:c).a==p.a)
  precondition(abs(BottomFade.apply(p,y:0.5,config:c).a-0.2)<0.00001)
  precondition(BottomFade.apply(p,y:0.9,config:c).a==0)
  var previous:Float=1
  for i in 0...100 {
   let result=BottomFade.apply(p,y:Double(i)/100,config:c)
   precondition(result.rgb==p.rgb && result.a<=previous && result.a>=0)
   previous=result.a
  }
  c.bottomFadeEnd=0.1
  do {try c.validate();fatalError("crossed handles accepted")} catch {}
  c.bottomFadeEnd=1;c.bottomFadeStart=Double.nan
  do {try c.validate();fatalError("NaN accepted")} catch {}
  let data=try JSONEncoder().encode(AIConfig())
  let old=try JSONDecoder().decode(AIConfig.self,from:data)
  precondition(old.bottomFadeEnabled==nil)
  print("PASS: bottom fade direction, alpha multiplication, unchanged RGB, bounds, disabled and legacy config")
 }
}
