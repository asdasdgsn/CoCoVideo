import Foundation
import AVFoundation
@main struct Inspect {
 static func main() async throws {
  let asset=AVURLAsset(url:URL(fileURLWithPath:CommandLine.arguments[1]))
  let track=try await asset.loadTracks(withMediaType:.video)[0]
  let rate=try await track.load(.nominalFrameRate)
  let size=try await track.load(.naturalSize)
  let reader=try AVAssetReader(asset:asset)
  let out=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
  reader.add(out);reader.startReading()
  var count=0;var alphas=[Int]();var pts=[Double]()
  while let sample=out.copyNextSampleBuffer() {
   pts.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
   if count==0,let pb=CMSampleBufferGetImageBuffer(sample) {
    CVPixelBufferLockBaseAddress(pb,.readOnly)
    let w=CVPixelBufferGetWidth(pb),h=CVPixelBufferGetHeight(pb),stride=CVPixelBufferGetBytesPerRow(pb)
    let p=CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to:UInt8.self)
    for y in [h/4,h/2,h*3/4] {alphas.append(Int(p[y*stride+w/2*4+3]))}
    if CommandLine.arguments.count>2 {
     var alpha=[UInt8](repeating:0,count:w*h)
     for y in 0..<h {for x in 0..<w {alpha[y*w+x]=p[y*stride+x*4+3]}}
     try Data(alpha).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
    }
    CVPixelBufferUnlockBaseAddress(pb,.readOnly)
   }
   count += 1
  }
  if reader.status == .failed {throw reader.error!}
  let audio=try await asset.loadTracks(withMediaType:.audio).count
  let result:[String:Any]=["rate":rate,"size":[size.width,size.height],"count":count,"alpha":alphas,"pts":pts,"audio":audio]
  print(String(data:try JSONSerialization.data(withJSONObject:result),encoding:.utf8)!)
 }
}
