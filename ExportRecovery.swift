import Foundation

struct ExportRecovery: Identifiable {
    let id=UUID()
    let source:URL
    let destination:URL?
    let mode:String
    let config:AIConfig
    static func suggested(detail:String,corridor:Bool,source:URL,destination:URL?,mode:String,config:AIConfig)->ExportRecovery? {
        guard !corridor,config.enabled,detail.contains("AI 未找到主体") else {return nil}
        var adjusted=config;adjusted.enabled=false
        return ExportRecovery(source:source,destination:destination,mode:mode,config:adjusted)
    }
}
