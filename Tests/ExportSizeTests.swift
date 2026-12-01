import Foundation
@main struct Tests {
 static func main() {
  let base=ExportSize.estimate(width:1920,height:1080,seconds:10,fps:30,codec:"prores",audioBitsPerSecond:0)!
  let twice=ExportSize.estimate(width:1920,height:1080,seconds:20,fps:30,codec:"prores",audioBitsPerSecond:0)!
  assert(abs(twice.upper/base.upper-2)<0.001)
  let slow=ExportSize.estimate(width:1920,height:1080,seconds:10,fps:25,codec:"prores",audioBitsPerSecond:0)!
  assert(slow.upper<base.upper)
  let hevc=ExportSize.estimate(width:1920,height:1080,seconds:10,fps:30,codec:"hevc",audioBitsPerSecond:0)!
  assert(hevc.upper<base.lower)
  let audio=ExportSize.estimate(width:1920,height:1080,seconds:10,fps:30,codec:"hevc",audioBitsPerSecond:1536000)!
  assert(audio.lower>hevc.lower)
  assert(ExportSize.estimate(width:0,height:1080,seconds:10,fps:30,codec:"hevc",audioBitsPerSecond:0)==nil)
  assert(ExportSize.estimate(width:1920,height:1080,seconds:.nan,fps:30,codec:"hevc",audioBitsPerSecond:0)==nil)
  let measured=ExportSize.sampled(bytes:[1000000,1000000,1000000],durations:[0.4,0.4,0.4],seconds:4)!
  assert(abs(measured.lower-9000000)<1)
  assert(abs(measured.upper-11000000)<1)
  assert(ExportSize.sampled(bytes:[1],durations:[0],seconds:4)==nil)
  assert(ExportSize.sampleRanges(start:2,end:2.8,fps:25).count==1)
  let ranges=ExportSize.sampleRanges(start:2,end:6,fps:30)
  assert(ranges.count==3 && ranges.first!.0==2 && ranges.last!.1==6)
  print("PASS export size and measured sampling, duration scaling and invalid input")
 }
}
