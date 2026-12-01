import Foundation
@main struct GreenGradeTests {
 static func main() throws {
  var c=AIConfig()
  let p=MattePixel(rgb:RGB(r:0.1,g:0.7,b:0.2),a:0.35)
  precondition(GreenGrade.apply(p,correction:nil,config:c).rgb==p.rgb,"off means unchanged")
  c.greenGradeEnabled=true;c.greenGradeAmount=1;c.greenGradeRange=45;c.greenGradeScope="all"
  let gray=GreenGrade.apply(p,correction:nil,config:c)
  precondition(abs(gray.rgb.r-gray.rgb.g)<0.0001 && abs(gray.rgb.g-gray.rgb.b)<0.0001,"full amount produces neutral gray")
  precondition(gray.a==p.a,"must never change alpha")
  let luma:Float=0.2126*0.1+0.7152*0.7+0.0722*0.2
  precondition(abs(gray.rgb.r-luma)<0.0001,"preserve brightness")
  c.greenGradeAmount=0.5
  let half=GreenGrade.apply(p,correction:nil,config:c)
  precondition(abs(half.rgb.g-(p.rgb.g+luma)/2)<0.0001)
  for rgb in [RGB(r:1,g:0.3,b:0),RGB(r:0,g:0,b:1),RGB(r:0.4,g:0.4,b:0.4)] {
   precondition(GreenGrade.apply(MattePixel(rgb:rgb,a:1),correction:nil,config:c).rgb==rgb,"non-green colors must survive")
  }
  c.greenGradeScope="translucent"
  precondition(GreenGrade.apply(MattePixel(rgb:p.rgb,a:1),correction:nil,config:c).rgb==p.rgb)
  c.greenGradeScope="effects"
  precondition(GreenGrade.apply(p,correction:nil,config:c).rgb==p.rgb)
  precondition(GreenGrade.apply(p,correction:"effect",config:c).rgb != p.rgb)
  c.greenGradeScope="regions"
  precondition(GreenGrade.apply(p,correction:nil,config:c).rgb==p.rgb)
  let region=GreenGrade.apply(p,correction:nil,config:c,inGradeRegion:true)
  precondition(region.rgb != p.rgb && region.a==p.a)
  c.greenGradeRange=Float.nan
  do {try c.validate();fatalError("invalid range accepted")} catch {}
  print("PASS: green desaturation, neutral gray, brightness/alpha preservation, range and scope")
 }
}
