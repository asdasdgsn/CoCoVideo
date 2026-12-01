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
  for aspect in [0.5,1.0,2.0] {
   for angle in [0.0,45,90,-90,180] {
    let projection=BottomFade.Projection(angle:angle,aspect:aspect)
    precondition(abs(projection.position(x:0.5,y:0.5)-0.5)<1e-9)
    for value in [0.0,0.2,0.8,1.0] {
     let (a,b)=projection.segment(value:value,width:aspect*100,height:100)
     for point in [a,b] {
      precondition(abs(projection.position(x:point.x/(aspect*100),y:point.y/100)-value)<1e-7)
     }
    }
    if angle==90 {precondition(abs(projection.position(x:0,y:0.7)-1)<1e-9)}
    if angle == -90 {precondition(abs(projection.position(x:1,y:0.7)-1)<1e-9)}
    if angle==180 {precondition(abs(projection.position(x:0.3,y:0)-1)<1e-9)}
   }
  }
  for aspect in [0.5,1.0,2.0] {
   for angle in [-180.0,-90,-45,0,45,90,180] {
    let endpoints=BottomFade.gradientEndpoints(angle:angle,aspect:aspect)
    let projection=BottomFade.Projection(angle:angle,aspect:aspect)
    precondition(abs(projection.position(x:endpoints.0.x,y:endpoints.0.y))<1e-8)
    precondition(abs(projection.position(x:endpoints.1.x,y:endpoints.1.y)-1)<1e-8)
   }
  }
  for range in [(0.0,1.0),(0.4,0.401),(0.2,0.8)] {
   c.bottomFadeStart=range.0;c.bottomFadeEnd=range.1
   let stops=BottomFade.gradientSamples(config:c,time:0)
   for i in 0...1000 {
    let position=Double(i)/1000
    let hi=stops.firstIndex(where:{$0.position>=position}) ?? (stops.count-1)
    let lo=max(0,hi-1),a=stops[lo],b=stops[hi]
    let t=Float((position-a.position)/max(1e-12,b.position-a.position))
    let interpolated=a.alpha+(b.alpha-a.alpha)*t
    precondition(abs(interpolated-BottomFade.factor(position:position,config:c))<0.00025)
   }
  }
  c.bottomFadeAngle=181
  do {try c.validate();fatalError("invalid angle accepted")} catch {}
  c.bottomFadeAngle=Double.nan
  do {try c.validate();fatalError("NaN angle accepted")} catch {}
  c.bottomFadeAngle=45
  let decoded=try JSONDecoder().decode(AIConfig.self,from:JSONEncoder().encode(c))
  precondition(decoded.bottomFadeAngle==45)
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
