import Foundation
@main struct SaveTests {
    nonisolated static func waitForGate(_ gate:DispatchSemaphore) {gate.wait()}
    static func main() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let source=root.appendingPathComponent("source"),dest=root.appendingPathComponent("dest")
        let original=Data("original".utf8),replacement=Data(repeating:42,count:100000)
        try replacement.write(to:source);try original.write(to:dest)
        let gate=DispatchSemaphore(value:0)
        let task=Task.detached {Self.waitForGate(gate);try MovieSave.copyAtomically(from:source,to:dest)}
        task.cancel();gate.signal()
        do {try await task.value;fatalError("cancelled save must not succeed")}
        catch is CancellationError {}
        let afterCancel=try Data(contentsOf:dest);precondition(afterCancel==original)
        let sourceData=try Data(contentsOf:source);precondition(sourceData==replacement)
        try MovieSave.copyAtomically(from:source,to:dest)
        let afterSave=try Data(contentsOf:dest);precondition(afterSave==replacement)
        let names=try FileManager.default.contentsOfDirectory(atPath:root.path)
        precondition(!names.contains(where:{$0.hasPrefix(".greenstudio-")}))
        print("PASS: cancelled save preserves destination, atomic replacement, staging cleanup")
    }
}
