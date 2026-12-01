import Foundation
@main struct Tests {
 @MainActor static func main() async throws {
  let gb:UInt64=1024*1024*1024
  assert(!CorridorCompatibility.evaluate(arm:false,major:15,metal:true,memory:16*gb,free:10*gb).supported)
  assert(!CorridorCompatibility.evaluate(arm:true,major:13,metal:true,memory:16*gb,free:10*gb).supported)
  assert(!CorridorCompatibility.evaluate(arm:true,major:15,metal:false,memory:16*gb,free:10*gb).supported)
  assert(!CorridorCompatibility.evaluate(arm:true,major:15,metal:true,memory:4*gb,free:10*gb).supported)
  assert(!CorridorCompatibility.evaluate(arm:true,major:15,metal:true,memory:16*gb,free:gb).supported)
  assert(CorridorCompatibility.evaluate(arm:true,major:14,metal:true,memory:8*gb,free:6*gb).supported)
  let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try Data("hello".utf8).write(to:file);defer{try? FileManager.default.removeItem(at:file)}
  let hash=try CorridorInstaller.digest(file)
  assert(hash=="2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
  print("PASS compatibility gates and SHA-256")
  if CommandLine.arguments.count>1 {
   let installer=CorridorInstaller(base:URL(fileURLWithPath:CommandLine.arguments[1]),resources:URL(fileURLWithPath:CommandLine.arguments[2]))
   var completed=false;installer.accepted=true
   installer.install {_ in completed=true}
   let cancelTest=CommandLine.arguments.count>3 && CommandLine.arguments[3]=="--cancel"
   if cancelTest {Task {@MainActor in try? await Task.sleep(nanoseconds:200_000_000);installer.cancel()}}
   var last=""
   while installer.running {
    if last != installer.status {last=installer.status;print(last);fflush(stdout)}
    try await Task.sleep(nanoseconds:300_000_000)
   }
   print(installer.status);fflush(stdout)
   if cancelTest {assert(!completed && installer.status.hasPrefix("已取消"));print("PASS cancellation");return}
   guard completed else {throw NSError(domain:"Installer smoke test",code:1)}
  }
 }
}
