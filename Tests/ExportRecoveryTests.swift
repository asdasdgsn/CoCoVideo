import Foundation
@main struct Tests {
 static func main() {
  var config=AIConfig();config.zones=[Zone(x:0.2,y:0.2,width:0.3,height:0.3,kind:"protect")];config.bottomFadeEnabled=true
  let source=URL(fileURLWithPath:"/tmp/input.mov"),dest=URL(fileURLWithPath:"/tmp/output.mov")
  let recovery=ExportRecovery.suggested(detail:"AI 未找到主体。",corridor:false,source:source,destination:dest,mode:"export",config:config)!
  assert(!recovery.config.enabled && recovery.config.zones==config.zones && recovery.config.bottomFadeEnabled==true)
  assert(recovery.destination==dest && recovery.source==source && recovery.mode=="export")
  assert(config.enabled)
  assert(ExportRecovery.suggested(detail:"AI 未找到主体",corridor:false,source:source,destination:dest,mode:"export",config:recovery.config)==nil)
  assert(ExportRecovery.suggested(detail:"AI 未找到主体",corridor:true,source:source,destination:dest,mode:"export",config:config)==nil)
  assert(ExportRecovery.suggested(detail:"磁盘已满",corridor:false,source:source,destination:dest,mode:"export",config:config)==nil)
  print("Export recovery tests passed")
 }
}
