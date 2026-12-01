import Foundation

enum MovieSave {
    static func copyAtomically(from source:URL,to destination:URL) throws {
        let staging=destination.deletingLastPathComponent().appendingPathComponent(".greenstudio-"+UUID().uuidString+".mov")
        defer {try? FileManager.default.removeItem(at:staging)}
        guard FileManager.default.createFile(atPath:staging.path,contents:nil) else {
            throw NSError(domain:"保存",code:1,userInfo:[NSLocalizedDescriptionKey:"无法创建目标文件，请检查磁盘空间和目录权限。"])
        }
        let input=try FileHandle(forReadingFrom:source)
        let output=try FileHandle(forWritingTo:staging)
        defer {try? input.close();try? output.close()}
        while true {
            try Task.checkCancellation()
            guard let chunk=try input.read(upToCount:4*1024*1024),!chunk.isEmpty else {break}
            try output.write(contentsOf:chunk)
        }
        try output.synchronize()
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath:destination.path) {
            _ = try FileManager.default.replaceItemAt(destination,withItemAt:staging)
        } else {try FileManager.default.moveItem(at:staging,to:destination)}
    }
}
