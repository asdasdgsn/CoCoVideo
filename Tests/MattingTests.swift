import Foundation
@main struct Tests {
 static func main() {
  let bg = RGB(r: 0.1, g: 0.8, b: 0.2)
  var c = AIConfig(); c.key = bg; c.similarity = 0.03; c.softness = 0.02
  let green = Matte.pixel(bg, mask: 0, correction: nil, config: c)
  precondition(green.a == 0, "background must be transparent")
  let body = Matte.pixel(bg, mask: 1, correction: nil, config: c)
  precondition(body.a == 1 && body.rgb == bg, "protected green body must preserve original color")
  let smoke = Matte.pixel(RGB(r:0.55,g:0.9,b:0.6), mask: 1, correction: "effect", config:c)
  precondition(abs(smoke.a-0.5)<0.03 && smoke.rgb.r > 0.95, "half-white smoke must retain fractional alpha and recover white")
  let removed = Matte.pixel(RGB(r:1,g:0,b:0), mask:1, correction:"erase",config:c)
  precondition(removed.a == 0, "erase takes precedence over AI")
  let manual = Matte.pixel(bg, mask:0, correction:"protect",config:c)
  precondition(manual.a == 1 && manual.rgb == bg, "manual protect must work on matching green")
  c.enabled = false
  precondition(Matte.pixel(bg,mask:1,correction:nil,config:c).a == 0,"disabled AI must not force opacity")
  let samples=Array(repeating:bg,count:50)+Array(repeating:RGB(r:1,g:0,b:0),count:20)
  precondition(Matte.estimateKey(samples) == bg, "screen sampling must ignore non-green objects")
  precondition(Matte.estimateKey(Array(repeating:RGB(r:1,g:0,b:0),count:30)) == nil, "no green samples must not invent a screen")
  let smokeSamples=Array(repeating:RGB(r:0.55,g:0.9,b:0.6),count:70)+Array(repeating:bg,count:50)
  precondition(Matte.estimateKey(smokeSamples) == bg, "smoke at frame edge must not replace screen sample")
  c.enabled=true
  let contour=Matte.pixel(bg,mask:0,edgeMask:0.8,correction:nil,config:c)
  precondition(contour.a>0.7, "same-green contour must survive eroded core")
  let transparent=Matte.pixel(bg,mask:1,edgeMask:1,correction:"effect",config:c)
  precondition(transparent.a==0, "transparent override must bypass both AI masks")
  precondition(Matte.pixel(bg,mask:0,edgeMask:0.2,correction:nil,config:c).a==0, "low-confidence AI haze must not restore transparent screen")
  c.similarity=0.05;c.softness=0.06
  let dim=Matte.pixel(RGB(r:0.16,g:0.72,b:0.24),mask:0,correction:"effect",config:c)
  precondition(abs(dim.rgb.r-0.4)<0.03 && abs(dim.rgb.g-0.4)<0.03 && abs(dim.rgb.b-0.4)<0.03, "feathered gray smoke must not become a bright colored halo")
  precondition(abs(dim.a-0.2)<0.03, "effect correction must retain the original faint glow coverage")
  let warm=Matte.pixel(RGB(r:0.235,g:0.77,b:0.185),mask:1,correction:"effect",config:c,foreground:RGB(r:1,g:0.6,b:0.1))
  precondition(abs(warm.a-0.15)<0.015 && abs(warm.rgb.g-0.6)<0.03 && warm.rgb.r>0.97, "warm glow must unmix using its own foreground color")
  var actual=AIConfig(); actual.enabled=false; actual.autoKey=false
  actual.key=RGB(r:0.0352941,g:0.572549,b:0.282353)
  actual.similarity=0.1641211;actual.softness=0.08391871
  for color in [RGB(r:26/255,g:62/255,b:98/255),RGB(r:0.2,g:0.2,b:0.2),RGB(r:0.8,g:0.3,b:0.1)] {
   let result=Matte.pixel(color,mask:0,correction:nil,config:actual)
   precondition(result.a==1 && result.rgb==color,"non-screen blue, neutral and warm pixels must remain opaque and unchanged")
  }
  print("PASS: matte invariants and non-screen regression")
 }
}
