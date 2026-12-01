import Foundation
import AppKit
@main struct ScrubDecoderTests {
 @MainActor static func main() async throws {
  let url=URL(fileURLWithPath:CommandLine.arguments[1])
  let decoder=ScrubDecoder();var deliveries=0
  decoder.configure(url:url,start:0,duration:6){_ in deliveries += 1}
  let began=Date()
  for i in 0..<60 {
   decoder.request(Double(i)*0.08)
   try await Task.sleep(for:.milliseconds(33))
  }
  let during=deliveries
  try await Task.sleep(for:.milliseconds(300))
  precondition(during>=15,"dragging starved: \(during) deliveries")
  decoder.request(2)
  try await Task.sleep(for:.milliseconds(250))
  let count=decoder.decodedCount
  for _ in 0..<100 {decoder.request(2)}
  precondition(decoder.cacheHits>=100 && decoder.decodedCount==count,"cache missed")
  for i in 0..<1000 {decoder.request(Double(i%180)/30)}
  try await Task.sleep(for:.milliseconds(300))
  precondition(decoder.decodedCount-count<=2,"pointer events queued redundant decoding")
  decoder.request(5.89);decoder.stop()
  let stopped=deliveries
  try await Task.sleep(for:.milliseconds(250))
  precondition(deliveries==stopped,"stopped decoder published late result")
  decoder.reset()
  print("PASS continuous drag: \(during) deliveries / 60 requests in ~2 seconds; cache hits; latest-only burst; stop isolation. Total \(Date().timeIntervalSince(began))s")
 }
}
