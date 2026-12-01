import Foundation
@main struct Tests {
 static func main() throws {
  assert(Timeline.frameCount(seconds:1.913-1.013,fps:30)==27)
  assert(Timeline.frameCount(seconds:0.91,fps:30)==28)
  var c=AIConfig();c.bottomFadeEnabled=true;c.fadeTimed=true;c.fadeTimeStart=2;c.fadeTimeEnd=6;c.fadeInDuration=1;c.fadeOutDuration=1
  assert(Timeline.fadeStrength(at:1,config:c)==0)
  assert(Timeline.fadeStrength(at:2,config:c)==0)
  assert(abs(Timeline.fadeStrength(at:2.5,config:c)-0.5)<0.0001)
  assert(Timeline.fadeStrength(at:4,config:c)==1)
  assert(abs(Timeline.fadeStrength(at:5.5,config:c)-0.5)<0.0001)
  assert(Timeline.fadeStrength(at:6,config:c)==0)
  assert(BottomFade.factor(y:1,config:c,time:1)==1)
  assert(BottomFade.factor(y:1,config:c,time:4)==0)
  c.fadeInDuration=10;c.fadeOutDuration=10
  assert(Timeline.fadeStrength(at:4,config:c)==1)
  c.fadeTimed=false;assert(Timeline.fadeStrength(at:0,config:c)==1)
  c.clipStart=2;c.clipEnd=5
  assert(!Timeline.shouldKey(at:1,config:c) && Timeline.shouldKey(at:2,config:c) && !Timeline.shouldKey(at:5,config:c))
  let full=try Timeline.range(config:c,duration:6);assert(full.start==0 && full.end==6)
  c.exportStart=2;c.exportEnd=5;let r=try Timeline.range(config:c,duration:6);assert(r.start==2 && r.end==5)
  c.exportEnd=9;let capped=try Timeline.range(config:c,duration:6);assert(capped.end==6)
  c.exportStart=7;do {_ = try Timeline.range(config:c,duration:6);fatalError("empty range accepted")} catch {}
  var seeded=AIConfig();seeded.seedX=0.5;seeded.seedY=0.5;seeded.seedTime=2;seeded.clipStart=2
  try seeded.validate()
  let decoded=try JSONDecoder().decode(AIConfig.self,from:JSONEncoder().encode(seeded))
  assert(decoded.seedTime==2 && decoded.seedX==0.5)
  assert(!Timeline.shouldKey(at:1,config:decoded))
  let seedRange=try Timeline.range(config:decoded,duration:6);assert(seedRange.start==0)
  seeded.clipStart=0;seeded.clipEnd=5;seeded.seedTime=3
  try seeded.validate()
  assert(Timeline.shouldKey(at:1,config:seeded))
  assert(Timeline.shouldKey(at:4,config:seeded))
  assert(!Timeline.shouldKey(at:5,config:seeded))
  seeded.seedTime = -1
  do {try seeded.validate();fatalError("negative seed time accepted")} catch {}
  print("PASS timeline boundaries, fades, overlapping ramps, legacy, clip bounds")
 }
}
