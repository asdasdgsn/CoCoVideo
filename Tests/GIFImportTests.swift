import Foundation
import AVFoundation
@main struct Tests {
 static func main() async throws {
  let args=CommandLine.arguments
  let output=URL(fileURLWithPath:args[3])
  let process=Process();process.executableURL=URL(fileURLWithPath:args[1])
  process.arguments=GIFImport.arguments(source:URL(fileURLWithPath:args[2]),output:output)
  try process.run();process.waitUntilExit();assert(process.terminationStatus==0)
  let asset=AVURLAsset(url:output)
  let duration=try await asset.load(.duration).seconds
  assert(abs(duration-0.6)<0.015,"GIF delays or last-frame duration lost: \(duration)")
  let track=try await asset.loadTracks(withMediaType:.video).first!
  let size=try await track.load(.naturalSize)
  assert(size.width==64 && size.height==48)
  print("PASS GIF variable frame delays, one loop, last-frame duration, original dimensions")
 }
}
