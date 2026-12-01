import SwiftUI
import AVKit
import UniformTypeIdentifiers

enum StudioTheme {
    static let background=Color(red:10/255,green:10/255,blue:10/255)
    static let surface=Color(red:23/255,green:23/255,blue:23/255)
    static let lime=Color(red:180/255,green:242/255,blue:78/255)
    static let lilac=Color(red:182/255,green:153/255,blue:235/255)
    static let ink=Color(red:29/255,green:59/255,blue:0)
}
struct StudioButtonStyle:ButtonStyle {
    var primary=false
    var inverted=false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:12,weight:.semibold))
            .padding(.horizontal,16).padding(.vertical,10)
            .foregroundStyle(inverted ? StudioTheme.lime:primary ? StudioTheme.ink:Color.white)
            .background(inverted ? StudioTheme.ink:primary ? StudioTheme.lime:Color(white:0.15),in:Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.75:1):0.35)
    }
}
struct StudioCard<Content:View>:View {
    var title:String
    var accent=false
    var fillHeight=false
    @ViewBuilder var content:()->Content
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text(title).font(.system(size:12,weight:.medium)).foregroundStyle(accent ? StudioTheme.ink:Color.secondary)
            content()
        }.padding(20).frame(maxWidth:.infinity,maxHeight:fillHeight ? .infinity:nil,alignment:.topLeading)
            .background(accent ? StudioTheme.lime:StudioTheme.surface,in:RoundedRectangle(cornerRadius:26))
            .overlay(RoundedRectangle(cornerRadius:26).strokeBorder(.white.opacity(0.1),lineWidth:1))
    }
}
struct StudioView: View {
    @State private var sourceDropTargeted=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var m:StudioModel
    var body: some View {
        VStack(spacing:20) {
            HStack(spacing:12) {
                Image(nsImage:NSImage(contentsOf:Bundle.main.url(forResource:"AppIcon",withExtension:"png")!)!).resizable().scaledToFit().frame(width:40,height:40).accessibilityHidden(true)
                Text("CoCoVideo").font(.system(size:30,weight:.semibold)).tracking(-0.9)
                Text("透明视频工作台").font(.system(size:13)).foregroundStyle(.secondary).padding(.leading,8)
                Spacer()
                HStack(spacing:6) {Circle().fill(StudioTheme.lime).frame(width:6,height:6);Text("本机处理").font(.system(size:11,design:.monospaced))}
                    .padding(.horizontal,12).padding(.vertical,8).overlay(Capsule().stroke(.white.opacity(0.1)))
            }
            HStack(alignment:.top,spacing:18) {
                ScrollView {
                    VStack(spacing:12) {
                        StudioCard(title:"01 / 抠像设置") {
                    if m.gifOriginal != nil {
                        Toggle("对 GIF 进行绿幕抠像",isOn:Binding(get:{m.config.bypassKeying != true},set:{m.config.bypassKeying = !$0}))
                        Text("默认仅转换格式，保留 GIF 颜色与透明背景。需要去除绿幕时再开启。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("AI 主体保护",isOn:$m.config.enabled)
                    Button {m.settings=true} label:{Label("AI 配置",systemImage:"slider.horizontal.3")}
                    Toggle("自动采样绿幕",isOn:$m.config.autoKey)
                    ColorPicker("绿幕颜色",selection:Binding(get:{
                        Color(red:Double(m.config.key.r),green:Double(m.config.key.g),blue:Double(m.config.key.b))
                    },set:{color in
                        if let c=NSColor(color).usingColorSpace(.deviceRGB) {
                            m.config.key=RGB(r:Float(c.redComponent),g:Float(c.greenComponent),b:Float(c.blueComponent));m.config.autoKey=false
                        }
                    }),supportsOpacity:false)
                    Button {m.annotation="吸取幕色"} label:{Label("画面吸管",systemImage:"eyedropper")}.disabled(m.original==nil)
                    HStack {
                        TextField(m.config.key.hex,text:$m.hexColor).onSubmit(m.applyHex)
                        Button("应用",action:m.applyHex)
                    }
                    Toggle("校正绿幕明暗",isOn:Binding(get:{m.config.adaptiveScreen ?? true},set:{m.config.adaptiveScreen=$0}))
                    FloatControl(title:"去绿范围",value:$m.config.similarity,range:0.005...0.35)
                    FloatControl(title:"边缘过渡",value:$m.config.softness,range:0.005...0.2)

                        }
                        StudioCard(title:"02 / 透明与颜色") {
                            BottomFadeControls().environmentObject(m)
                            Divider()
                            GreenGradeControls().environmentObject(m)
                        }
                        StudioCard(title:"03 / 局部修正") {
                    Picker("操作",selection:$m.annotation) {
                        ForEach(["定位主体","保护实心","光效精修","清除区域","绿色校色区","吸取幕色"],id:\.self){Text($0)}
                    }.labelsHidden()
                    Text(m.annotation=="吸取幕色" ? "点击原片中的纯背景取色。自动关闭自动采样；避开机身、烟雾和光束。" : m.annotation=="定位主体" ? "拖到主体出现的画面，点击机身实心部分。定位仅用于主体保护，抠像范围由绿色时间轴独立控制。" :
                         "在原片上拖动矩形。区域固定于画面，不随主体移动；后画的区域优先。")
                        .font(.caption).foregroundStyle(.secondary)
                    if let time=m.config.seedTime, m.annotation=="定位主体" {
                        Text(String(format:"已定位 %.2f 秒",time)).font(.caption).foregroundStyle(StudioTheme.lime)
                        Button("回到定位帧"){m.position=time;m.updateOriginal()}
                    }
                    HStack {
                        Button("撤销区域"){if !m.config.zones.isEmpty {m.config.zones.removeLast()}}
                            .disabled(m.config.zones.isEmpty)
                        Button("重置",action:m.resetAnnotations)
                    }
                    Text("透明壳、烟雾和光效：用“光效精修”排除实心保护；误保留背景：用“清除区域”。")
                        .font(.caption).foregroundStyle(.secondary)

                        }
                    }
                    .padding(.trailing,20)
                    .background(QuietScrollAppearance())
                }.frame(width:320).disabled(m.busy)
                VStack(spacing:12) {
                    HStack(spacing:12) {
                        StudioCard(title:"原片 / SOURCE") {
                            HStack {
                                Text(m.gifOriginal?.lastPathComponent ?? m.source?.lastPathComponent ?? "导入视频开始处理").font(.system(size:13,weight:.medium)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button {m.showPlayer=true} label:{Image(systemName:"play.fill")}.disabled(m.source==nil || m.busy).help("播放原片")
                            }
                            AnnotationCanvas().environmentObject(m)
                            Text(m.source == nil ? "支持 GIF、MOV、MP4 等文件":"可拖入新视频替换 · 点击定位主体 · 拖动框选修正区域").font(.system(size:11)).foregroundStyle(.secondary)
                        }
                        .overlay {
                            if sourceDropTargeted && !m.busy {
                                RoundedRectangle(cornerRadius:26).fill(StudioTheme.lime.opacity(0.12))
                                    .overlay(RoundedRectangle(cornerRadius:26).strokeBorder(StudioTheme.lime,lineWidth:2))
                                    .overlay {
                                        Label("松开鼠标，导入视频",systemImage:"arrow.down.doc.fill")
                                            .font(.system(size:16,weight:.semibold))
                                            .foregroundStyle(StudioTheme.lime).padding(18)
                                            .background(StudioTheme.background.opacity(0.95),in:RoundedRectangle(cornerRadius:14))
                                    }.allowsHitTesting(false)
                            }
                        }
                        .animation(.easeOut(duration:0.15),value:sourceDropTargeted)
                        .onDrop(of:[.fileURL],isTargeted:$sourceDropTargeted,perform:importDrop)
                        StudioCard(title:m.showMask ? "透明通道 / ALPHA":"换底预览 / PREVIEW") {
                            HStack {
                                Text(m.preview == nil ? "原片遮罩参考 · 点击分析当前帧":m.stale ? "参数已更新 · 请重新分析":m.previewEngine+" 预览已就绪")
                                    .font(.system(size:13,weight:.medium)).foregroundStyle(m.stale ? StudioTheme.lilac:StudioTheme.lime)
                                Spacer()
                            }
                            ZStack {
                                PreviewBackground(kind:m.showMask ? "黑色":m.background)
                                if let image=m.showMask ? m.mask:m.preview {
                                    FadePreview(image:image,interaction:m.fadeInteraction).environmentObject(m)
                                } else if let original=m.original, !m.showMask {
                                    FadePreview(image:original,interaction:m.fadeInteraction).environmentObject(m)
                                } else {
                                    VStack(spacing:12) {
                                        Image(systemName:"square.on.square.dashed").font(.system(size:32,weight:.light)).foregroundStyle(StudioTheme.lime)
                                        Text("让画面，轻盈一点").font(.system(size:18,weight:.medium))
                                        Text("导入素材后，点击“分析预览”").font(.system(size:12)).foregroundStyle(.secondary)
                                    }
                                }
                            }.clipShape(RoundedRectangle(cornerRadius:16))
                            HStack {
                                Picker("底色",selection:$m.background){ForEach(["棋盘","白色","黑色","蓝灰","洋红","深蓝"],id:\.self){Text($0)}}.labelsHidden().frame(maxWidth:120)
                                Spacer()
                                Toggle("Alpha",isOn:$m.showMask)
                            }.font(.system(size:11))
                        }
                        .background(alignment:.top) {
                            // The card paints over the lower edge of the cat; its position follows the card.
                            HeaderVideo(paused:reduceMotion || m.busy)
                                .frame(width:160,height:90)
                                .offset(y:-73)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }.frame(maxHeight:.infinity)
                    VStack(spacing:12) {
                        StudioCard(title:"时间轴 / TIMELINE") {
                            HStack(alignment:.firstTextBaseline) {
                                Text(String(format:"%05.2f",m.position)).font(.system(size:32,weight:.semibold,design:.monospaced))
                                Text("/ "+String(format:"%.2f s",m.source == nil ? 0:m.duration)).font(.system(size:12,design:.monospaced)).foregroundStyle(.secondary)
                                Spacer()
                                if m.busy {Button("取消",action:m.cancel)}
                                else {if m.config.bottomFadeEnabled == true {FadeAngleControl(interaction:m.fadeInteraction).environmentObject(m)};Toggle("遮罩",isOn:Binding(get:{m.config.bottomFadeEnabled ?? false},set:{m.config.bottomFadeEnabled=$0})).toggleStyle(.checkbox).fixedSize();Button("时间轴管理"){m.timelineSettings=true}.disabled(m.source==nil);Button("分析预览",action:m.renderPreview).buttonStyle(StudioButtonStyle(primary:true)).disabled(m.source==nil)}
                            }
                            VideoTimelineStrip().environmentObject(m)
                            HStack(alignment:.firstTextBaseline,spacing:8) {
                                Text("导出片段").font(.system(size:15,weight:.medium)).foregroundStyle(.secondary)
                                Text(String(format:"%.2f–%.2f 秒",m.config.exportStart ?? 0,m.config.exportEnd ?? m.duration))
                                    .font(.system(size:20,weight:.semibold,design:.monospaced))
                                Text(String(format:"· 共 %.2f 秒",m.selectedDuration))
                                    .font(.system(size:18,weight:.semibold)).monospacedDigit().foregroundStyle(StudioTheme.lime)
                            }
                            if m.busy {ProgressView(value:m.progress)}
                            if !m.message.isEmpty {Text(m.message).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(3).frame(maxWidth:.infinity,alignment:.leading)}
                            if let result=m.result {Button("查看导出文件"){NSWorkspace.shared.activateFileViewerSelecting([result])}}
                        }
                        ExportBar().environmentObject(m)
                    }.fixedSize(horizontal:false,vertical:true)
                }
            }
        }.padding(24).background(StudioTheme.background).preferredColorScheme(.dark)
            .tint(StudioTheme.lime).font(.system(size:13))
            .buttonStyle(StudioButtonStyle()).toggleStyle(.switch).controlSize(.small)
        .overlay {
            if m.exporting && m.busy {
                ExportFocusOverlay(progress:m.progress,message:m.message,cancel:m.cancel)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration:0.25),value:m.exporting && m.busy)
        .onChange(of:m.config){old,new in
            if m.result != nil && !m.busy {
                m.result=nil
                m.message="参数已更改，请重新导出；已保存的视频不会随预览调整而改变"
            }
            var before=old, after=new
            before.bottomFadeEnabled=nil; before.bottomFadeStart=nil; before.bottomFadeEnd=nil; before.bottomFadeAngle=nil
            after.bottomFadeEnabled=nil; after.bottomFadeStart=nil; after.bottomFadeEnd=nil; after.bottomFadeAngle=nil
            before.exportCodec=nil; before.exportFPS=nil; before.exportAlphaMode=nil
            after.exportCodec=nil; after.exportFPS=nil; after.exportAlphaMode=nil
            if before != after {m.stale=true}
            m.schedulePersist()
        }
        .onChange(of:m.position){m.invalidateFramePreview()}
        .sheet(isPresented:$m.corridorSettings){CorridorSettings().environmentObject(m)}
        .sheet(isPresented:$m.timelineSettings){TimelineEditor().environmentObject(m)}
        .sheet(isPresented:$m.settings){AISettings().environmentObject(m)}
        .sheet(isPresented:$m.showPlayer){
            VStack {VideoPlayer(player:m.player);Button("关闭"){m.player.pause();m.showPlayer=false}}
                .padding().frame(width:680,height:650)
        }
        .sheet(item:$m.recovery) { plan in
            VStack(alignment:.leading,spacing:18) {
                Text("建议调整后继续").font(.title2.bold())
                Text("AI 未能识别视频中的主体。建议仅在本次处理中关闭 AI 主体识别，改用颜色抠像，保留已有手动保护区、光效处理、渐隐和导出设置。")
                Text("颜色与幕布相近的产品部分可能被误抠除；如需优先保护这些部分，请在当前画面补充保护区后重试。此方案不会修改默认 AI 设置。").foregroundStyle(.secondary)
                HStack {
                    Button("返回调整主体") {m.recovery=nil;m.position=0;m.annotation="定位主体";m.updateOriginal()}
                    Spacer()
                    Button(plan.mode == "export" ? "同意调整并继续导出":"同意调整并重新预览") {m.acceptRecovery()}.buttonStyle(.borderedProminent)
                }
            }.padding(28).frame(width:540)
        }
        .alert("处理提示",isPresented:Binding(get:{m.error != nil},set:{if !$0 {m.error=nil}})) {
            Button("确定"){m.error=nil}
        } message:{Text(m.error ?? "")}
        .onDrop(of:[.fileURL],isTargeted:nil,perform:importDrop)
    }
    private func importDrop(_ providers:[NSItemProvider])->Bool {
        guard !m.busy,let first=providers.first(where:{$0.canLoadObject(ofClass:URL.self)}) else {return false}
        sourceDropTargeted=false
        _ = first.loadObject(ofClass:URL.self) {url,_ in
            Task { @MainActor in
                guard !m.busy,let url,url.isFileURL else {return}
                let type=(try? url.resourceValues(forKeys:[.contentTypeKey]))?.contentType ?? UTType(filenameExtension:url.pathExtension)
                guard type?.conforms(to:.movie) == true || type?.conforms(to:.video) == true || type?.conforms(to:.gif) == true else {
                    m.error="请拖入 GIF 动图或视频文件，例如 MOV、MP4。";return
                }
                m.load(url)
            }
        }
        return true
    }
}
struct FloatControl:View {
    var title:String
    @Binding var value:Float
    var range:ClosedRange<Float>
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {Text(title);Spacer();Text(String(format:"%.2f",value)).font(.system(size:11,design:.monospaced)).foregroundStyle(StudioTheme.lime)}
            Slider(value:$value,in:range)
        }
    }
}
struct AISettings:View {
    @EnvironmentObject var m:StudioModel
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {Text("AI 配置").font(.title2.bold());Spacer();Button("完成"){dismiss()}}
            Label("Apple Vision · 本机前景识别",systemImage:"desktopcomputer").font(.headline)
            Text("无需 API 密钥，不上传素材。首次处理会实际调用系统模型；若模型不可用或主体丢失，会显示错误并停止处理。")
                .font(.callout).foregroundStyle(.secondary)
            Toggle("启用 AI 主体保护",isOn:$m.config.enabled)
            FloatControl(title:"机身保护强度",value:$m.config.protection,range:0...1)
            Stepper("保护边缘内缩：\(m.config.erosion) 像素",value:$m.config.erosion,in:0...20)
            FloatControl(title:"光效去绿与颜色恢复",value:$m.config.recovery,range:0...1)
            Text("保护强度 1 会保持 AI 实心保护区的原始颜色和不透明度。内缩仅收紧保护遮罩，不裁掉光效。颜色恢复用于减轻半透明区域的绿幕混色，过高时可能产生偏色。")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("主体关联：逐帧识别后按遮罩重叠关联。快速运动、遮挡、镜头切换可能丢失；请分段处理并查看 Alpha。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("恢复默认参数"){
                    let zones=m.config.zones,x=m.config.seedX,y=m.config.seedY,time=m.config.seedTime,start=m.config.clipStart,bypass=m.config.bypassKeying
                    m.config=AIConfig();m.config.zones=zones;m.config.seedX=x;m.config.seedY=y;m.config.seedTime=time;m.config.clipStart=start;m.config.bypassKeying=bypass
                }
                Spacer()
                Button("运行当前帧验证"){dismiss();m.renderPreview()}.disabled(m.source==nil || m.busy)
            }
        }.padding(28).frame(width:490).background(StudioTheme.surface).preferredColorScheme(.dark).tint(StudioTheme.lime).disabled(m.busy)
    }
}
struct PreviewBackground:View {
    var kind:String
    var body:some View {
        GeometryReader {geo in
            if kind=="棋盘" {
                Canvas {ctx,size in
                    for y in stride(from:0.0,to:size.height,by:18) {
                        for x in stride(from:0.0,to:size.width,by:18) {
                            let dark=(Int(x/18)+Int(y/18))%2==0
                            ctx.fill(Path(CGRect(x:x,y:y,width:18,height:18)),with:.color(dark ? Color(white:0.22):Color(white:0.32)))
                        }
                    }
                }
            } else {
                (kind=="白色" ? Color.white:kind=="洋红" ? Color(red:0.6,green:0.05,blue:0.4):kind=="深蓝" ? Color(red:0.04,green:0.08,blue:0.24):kind=="蓝灰" ? Color(red:0.54,green:0.62,blue:0.68):Color.black)
            }
        }
    }
}
struct AnnotationCanvas:View {
    @EnvironmentObject var m:StudioModel
    @State var drag: CGRect?
    func color(_ kind:String)->Color {kind=="protect" ? .green:kind=="effect" ? .cyan:kind=="grade" ? .purple:.red}
    var body:some View {
        GeometryReader {geo in
            if let image=m.original {
                let scale=min(geo.size.width/image.size.width,geo.size.height/image.size.height)
                let size=CGSize(width:image.size.width*scale,height:image.size.height*scale)
                ZStack(alignment:.topLeading) {
                    Image(nsImage:image).resizable().frame(width:size.width,height:size.height)
                    ForEach(m.config.zones){z in
                        Rectangle().fill(color(z.kind).opacity(0.15))
                            .overlay(Rectangle().stroke(color(z.kind),lineWidth:2))
                            .frame(width:z.width*size.width,height:z.height*size.height)
                            .offset(x:z.x*size.width,y:z.y*size.height)
                    }
                    if let x=m.config.seedX,let y=m.config.seedY,abs(m.position-(m.config.seedTime ?? 0))<0.001 {
                        Image(systemName:"scope").font(.title2.bold()).foregroundStyle(StudioTheme.lime)
                            .position(x:x*size.width,y:y*size.height)
                    }
                    if let drag {Rectangle().stroke(StudioTheme.lime,style:StrokeStyle(lineWidth:2,dash:[4]))
                        .frame(width:drag.width,height:drag.height).offset(x:drag.minX,y:drag.minY)}
                }
                .frame(width:size.width,height:size.height).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{value in
                    guard !m.busy,m.annotation != "定位主体",m.annotation != "吸取幕色" else {return}
                    drag=rect(value,size)
                }.onEnded{value in
                    defer {drag=nil}
                    guard !m.busy else {return}
                    if m.annotation=="吸取幕色" {
                        m.sampleScreen(x:value.location.x/size.width,y:value.location.y/size.height)
                    } else if m.annotation=="定位主体" {
                        guard !m.isScrubbing, let ready=m.originalReadyTime, abs(ready-m.position)<0.001,m.position<m.duration-0.001 else {m.message="请等待当前帧加载完成后再定位";return}
                        m.config.seedX=min(1,max(0,value.location.x/size.width))
                        m.config.seedY=min(1,max(0,value.location.y/size.height))
                        m.config.seedTime=m.position
                        m.message=String(format:"已在 %.2f 秒定位主体 · 抠像、遮罩和导出范围均保持不变",m.position)
                    } else {
                        let r=rect(value,size)
                        guard r.width>3,r.height>3 else {return}
                        let kind=m.annotation=="保护实心" ? "protect":m.annotation=="光效精修" ? "effect":m.annotation=="绿色校色区" ? "grade":"erase"
                        m.config.zones.append(Zone(x:r.minX/size.width,y:r.minY/size.height,width:r.width/size.width,height:r.height/size.height,kind:kind))
                    }
                })
                .position(x:geo.size.width/2,y:geo.size.height/2)
            } else {
                VStack(spacing:12) {
                    Image(systemName:"arrow.down.doc").font(.system(size:32,weight:.light)).foregroundStyle(StudioTheme.lime)
                    Text("拖入视频或 GIF 到此处导入").font(.system(size:17,weight:.medium))
                    Button("点击选择视频或 GIF",action:m.choose).buttonStyle(.plain).font(.caption).foregroundStyle(StudioTheme.lime).disabled(m.busy)
                }
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.background(Color.black.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius:12))
    }
    func rect(_ value:DragGesture.Value,_ size:CGSize)->CGRect {
        let x1=min(size.width,max(0,value.startLocation.x)),y1=min(size.height,max(0,value.startLocation.y))
        let x2=min(size.width,max(0,value.location.x)),y2=min(size.height,max(0,value.location.y))
        return CGRect(x:min(x1,x2),y:min(y1,y2),width:abs(x1-x2),height:abs(y1-y2))
    }
}


struct GreenGradeControls:View {
    @EnvironmentObject var m:StudioModel
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Toggle("绿色去饱和",isOn:Binding(get:{m.config.greenGradeEnabled ?? false},set:{m.config.greenGradeEnabled=$0}))
            if m.config.greenGradeEnabled == true {
                FloatControl(title:"去饱和强度",value:Binding(get:{m.config.greenGradeAmount ?? 0.65},set:{m.config.greenGradeAmount=$0}),range:0...1)
                FloatControl(title:"绿色范围（度）",value:Binding(get:{m.config.greenGradeRange ?? 45},set:{m.config.greenGradeRange=$0}),range:10...90)
                Picker("处理区域",selection:Binding(get:{m.config.greenGradeScope ?? "all"},set:{m.config.greenGradeScope=$0})) {
                    Text("全部可见像素").tag("all")
                    Text("仅半透明像素").tag("translucent")
                    Text("仅光效精修区").tag("effects")
                    Text("仅绿色校色区").tag("regions")
                }
                Button("选中绿色置灰"){m.config.greenGradeAmount=1}
                Text("0 保留原色，1 将范围内的绿色置灰；不改变透明度和轮廓。扩大绿色范围会包含更多黄绿、青绿色。")
                    .font(.caption).foregroundStyle(.secondary)
                Text("“全部可见像素”也会处理产品原本的绿色。要限制范围，可选“仅绿色校色区”，用“绿色校色区”在原片框选透明外壳；校色框不改变原有抠像。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// Transient angle changes are observed only by the control and fade preview.
@MainActor final class FadeInteraction:ObservableObject {
    @Published var angle:Double?
}
struct FadeAngleControl:View {
    @EnvironmentObject var m:StudioModel
    @ObservedObject var interaction:FadeInteraction
    @State private var editing=false
    private func commit() {
        if let angle=interaction.angle {m.config.bottomFadeAngle=angle}
        interaction.angle=nil
    }
    var body:some View {
        HStack(spacing:6) {
            Text("角度").foregroundStyle(.secondary)
            Slider(value:Binding(get:{interaction.angle ?? m.config.bottomFadeAngle ?? 0},set:{value in
                if editing {interaction.angle=value} else {m.config.bottomFadeAngle=value}
            }),in:-180...180,onEditingChanged:{active in
                editing=active
                if !active {commit()}
            }).frame(width:110).accessibilityLabel("蒙版角度")
            Text(String(format:"%.0f°",interaction.angle ?? m.config.bottomFadeAngle ?? 0))
                .monospacedDigit().frame(width:40,alignment:.trailing).foregroundStyle(StudioTheme.lime)
            Button {interaction.angle=nil;m.config.bottomFadeAngle=0} label:{Image(systemName:"arrow.counterclockwise")}
                .buttonStyle(.plain).help("重置蒙版角度")
        }.font(.system(size:11)).fixedSize().padding(.trailing,10)
            .transaction {$0.animation=nil}
            .onDisappear {commit()}
    }
}

struct BottomFadeControls:View {
    @EnvironmentObject var m:StudioModel
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Toggle("底部渐隐",isOn:Binding(get:{m.config.bottomFadeEnabled ?? false},set:{m.config.bottomFadeEnabled=$0}))
            if m.config.bottomFadeEnabled == true {
                Text("拖动预览中的两条范围线调整渐隐，旋转角度可改变渐隐方向；预览与导出同步。")
                    .font(.caption).foregroundStyle(.secondary)
                Text(String(format:"开始 %.0f%% · 透明 %.0f%%",(m.config.bottomFadeStart ?? 0.7)*100,(m.config.bottomFadeEnd ?? 1)*100))
                    .font(.caption).monospacedDigit()
                Button("重置渐隐范围"){m.config.bottomFadeStart=0.7;m.config.bottomFadeEnd=1}
                if m.preview == nil {Text("无需分析即可在原片参考上拖动遮罩。").font(.caption).foregroundStyle(.secondary)}
            }
        }
    }
}

struct FadePreview:View {
    @EnvironmentObject var m:StudioModel
    var image:NSImage
    @ObservedObject var interaction:FadeInteraction
    @State private var draft: AIConfig?
    @State private var activeHandle: Bool?
    @State private var hoveredHandle: Bool?
    @State private var initialValue=0.0
    private var displayedConfig: AIConfig {
        var config=draft ?? m.config
        if let angle=interaction.angle {config.bottomFadeAngle=angle}
        return config
    }
    // Native gradient compositing avoids allocating/uploading a bitmap on every mouse event.
    func fadeMask(size:CGSize)->some View {
        let config=displayedConfig
        let endpoints=BottomFade.gradientEndpoints(angle:config.bottomFadeAngle ?? 0,aspect:size.width/size.height)
        let stops=BottomFade.gradientSamples(config:config,time:m.position).map {
            Gradient.Stop(color:Color.white.opacity(Double($0.alpha)),location:$0.position)
        }
        return LinearGradient(stops:stops,startPoint:UnitPoint(x:endpoints.0.x,y:endpoints.0.y),endPoint:UnitPoint(x:endpoints.1.x,y:endpoints.1.y))
    }
    var body:some View {
        GeometryReader {geo in
            let scale=min(geo.size.width/image.size.width,geo.size.height/image.size.height)
            let size=CGSize(width:image.size.width*scale,height:image.size.height*scale)
            ZStack(alignment:.topLeading) {
                // Black behind the mask makes faded Alpha pixels display as black.
                if m.showMask {Color.black}
                Image(nsImage:image).resizable()
                    .mask(fadeMask(size:size))
                if m.config.bottomFadeEnabled == true {
                    handle(start:true,size:size)
                    handle(start:false,size:size)
                }
            }.frame(width:size.width,height:size.height).clipped()
                .transaction {$0.animation=nil}
                .coordinateSpace(name:"fadeImage")
                .position(x:geo.size.width/2,y:geo.size.height/2)
        }
    }
    func handle(start:Bool,size:CGSize)->some View {
        let value=start ? (displayedConfig.bottomFadeStart ?? 0.7):(displayedConfig.bottomFadeEnd ?? 1)
        let highlighted=activeHandle==start || hoveredHandle==start
        let projection=BottomFade.Projection(angle:displayedConfig.bottomFadeAngle ?? 0,aspect:size.width/size.height)
        let (a,b)=projection.segment(value:value,width:size.width,height:size.height)
        let line=Path {p in p.move(to:a);p.addLine(to:b)}
        let center=CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2)
        let labelCenter=CGPoint(x:min(max(65,center.x),max(65,size.width-65)),y:min(max(16,center.y),size.height-16))
        var hitArea=line.strokedPath(StrokeStyle(lineWidth:44,lineCap:.round))
        hitArea.addRect(CGRect(x:labelCenter.x-65,y:labelCenter.y-16,width:130,height:32))
        return ZStack(alignment:.topLeading) {
            line.stroke(highlighted ? Color.white:StudioTheme.lime,lineWidth:highlighted ? 2:1)
            Text((start ? "开始渐隐":"完全透明") + String(format:"  %.0f%%",value*100))
                .font(.caption.bold()).monospacedDigit().padding(.horizontal,9).padding(.vertical,5)
                .background(highlighted ? StudioTheme.lime:Color.black.opacity(0.8))
                .foregroundStyle(highlighted ? Color.black:Color.white).cornerRadius(6)
                .position(labelCenter)
                .allowsHitTesting(false)
        }.frame(width:size.width,height:size.height)
            .contentShape(hitArea)
            .onHover {inside in hoveredHandle=inside ? start:nil}
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("fadeImage"))
                .onChanged {v in
                    guard !m.busy, size.height>0 else {return}
                    if activeHandle == nil {
                        draft=m.config;initialValue=value;activeHandle=start
                    }
                    let y=min(1,max(0,initialValue+projection.dx*v.translation.width/size.width+projection.dy*v.translation.height/size.height))
                    var next=draft ?? m.config
                    if start {next.bottomFadeStart=min(y,(next.bottomFadeEnd ?? 1)-0.001)}
                    else {next.bottomFadeEnd=max(y,(next.bottomFadeStart ?? 0.7)+0.001)}
                    draft=next
                }
                .onEnded {_ in
                    if let draft {
                        var next=m.config
                        next.bottomFadeStart=draft.bottomFadeStart
                        next.bottomFadeEnd=draft.bottomFadeEnd
                        m.config=next
                    }
                    draft=nil;activeHandle=nil
                })
            .transaction {$0.animation=nil}
            .accessibilityLabel(start ? "开始渐隐":"完全透明")
            .accessibilityValue(String(format:"%.0f%%",value*100))

    }
}

// Keep the parameter scrollbar in its own gutter, without a painted track.
private final class QuietScroller:NSScroller {
    override class var isCompatibleWithOverlayScrollers:Bool {true}
    override func drawKnobSlot(in slotRect:NSRect,highlight flag:Bool) {}
    override func drawKnob() {
        let rect=self.rect(for:.knob).insetBy(dx:4,dy:2)
        guard rect.width>0,rect.height>0 else {return}
        NSColor.white.withAlphaComponent(0.32).setFill()
        NSBezierPath(roundedRect:rect,xRadius:rect.width/2,yRadius:rect.width/2).fill()
    }
}
private struct QuietScrollAppearance:NSViewRepresentable {
    final class Probe:NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.configure() }
        }
        func configure() {
            guard let scroll=enclosingScrollView else {return}
            scroll.borderType = .noBorder
            scroll.drawsBackground=false
            scroll.scrollerStyle = .overlay
            if !(scroll.verticalScroller is QuietScroller) {
                let scroller=QuietScroller()
                scroller.scrollerStyle = .overlay
                scroll.verticalScroller=scroller
            }
        }
    }
    func makeNSView(context:Context)->Probe {Probe()}
    func updateNSView(_ view:Probe,context:Context) {
        DispatchQueue.main.async {view.configure()}
    }
}


struct CorridorSettings:View {
    @EnvironmentObject var m:StudioModel
    @Environment(\.dismiss) var dismiss
    var body:some View {
        ScrollView {
        VStack(alignment:.leading,spacing:18) {
            HStack {Label("CorridorKey",systemImage:"sparkles").font(.title2.bold());Spacer();Button("完成"){dismiss()}}
            CorridorInstallView(installer:m.corridorInstaller) {url in
                m.corridorRoot=url.path
                UserDefaults.standard.set(url.path,forKey:"CorridorRuntime.v1")
            }
            Divider()
            Text("独立 AI 绿幕抠像").font(.headline)
            Text("在本机运行 CorridorKey 模型，同时预测前景颜色与透明度。使用已验证的 1024 内部尺寸，导出恢复原分辨率；速度较慢，透明材质可能仍有残绿，请先预览。")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Circle().fill(m.corridorReady ? StudioTheme.lime:StudioTheme.lilac).frame(width:8,height:8)
                Text(m.corridorReady ? "已找到本机环境与模型":"尚未配置本机环境")
                Spacer();Button("选择环境目录",action:m.chooseCorridorRuntime).disabled(m.corridorInstaller.running)
            }
            Text(m.corridorRoot.isEmpty ? "选择包含 .venv 和 checkpoints 的 CorridorKey MLX 目录。":m.corridorRoot)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).textSelection(.enabled).lineLimit(3)
            Divider()
            Text("沿用：绿色去饱和、手动保护/清除区域、底部渐隐、导出编码与 25/30 帧。手动区域固定在画面上。").fixedSize(horizontal:false,vertical:true)
            Text("本入口不使用 Vision 自动主体追踪、幕色吸管、传统抠色阈值或光效参考重建。光效精修区域仅用于绿色校色范围。仅支持绿幕；请通过 Alpha 检查产品完整性。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Text((m.config.exportCodec == "hevc" ? "HEVC 透明":"ProRes 4444")+" · \(m.config.exportFPS ?? 30) 帧/秒")
                    .font(.caption).foregroundStyle(StudioTheme.lime)
                Spacer()
                Button("预览当前帧"){dismiss();m.corridorPreview()}.disabled(m.source==nil || !m.corridorReady)
                Button("CorridorKey开源模型导出"){dismiss();m.corridorExport()}
                    .buttonStyle(StudioButtonStyle(primary:true)).disabled(m.source==nil || !m.corridorReady)
            }
        }.padding(28)
        }.frame(width:680,height:min(820,(NSScreen.main?.visibleFrame.height ?? 900)-100)).background(StudioTheme.surface).preferredColorScheme(.dark)
            .tint(StudioTheme.lime).buttonStyle(StudioButtonStyle()).disabled(m.busy)
    }
}


struct ExportBar:View {
    @EnvironmentObject var m:StudioModel
    private var title:some View {
        VStack(alignment:.leading,spacing:4) {
            Text("导出").font(.system(size:14,weight:.semibold))
            Text("MOV · Alpha").font(.system(size:10,design:.monospaced))
        }.fixedSize().help("保留原分辨率与透明通道；HEVC 需使用支持透明通道的软件导入。")
    }
    private var controls:some View {
        HStack(spacing:12) {
            VStack(alignment:.leading,spacing:4) {
                Text("编码").font(.caption)
                Picker("编码",selection:Binding(get:{m.config.exportCodec ?? "prores"},set:{m.config.exportCodec=$0})) {
                    Text("ProRes 4444").tag("prores")
                    Text("HEVC · 透明").tag("hevc")
                }.labelsHidden().frame(width:130)
            }
            VStack(alignment:.leading,spacing:4) {
                Text("帧率").font(.caption)
                Picker("帧率",selection:Binding(get:{m.config.exportFPS ?? 30},set:{m.config.exportFPS=$0})) {
                    Text("25 帧/秒").tag(25)
                    Text("30 帧/秒").tag(30)
                }.labelsHidden().frame(width:100)
            }
            VStack(alignment:.leading,spacing:4) {
                Text("透明合成").font(.caption)
                Picker("透明合成",selection:Binding(get:{m.config.exportAlphaMode ?? "premultiplied"},set:{m.config.exportAlphaMode=$0})) {
                    Text("剪映兼容").tag("premultiplied")
                    Text("标准直通").tag("straight")
                }.labelsHidden().frame(width:110)
            }.help("剪映兼容：预乘颜色，修复渐隐变成硬裁切。其他软件如出现暗边，可改用标准直通。剪映建议使用 ProRes 4444。")
        }
    }
    private var estimate:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text("预计文件大小").font(.caption)
                Menu("采样估算") {
                    Button("CoCoVideo 模型"){m.estimateBySampling(corridor:false)}
                    Button("CorridorKey 模型"){m.estimateBySampling(corridor:true)}
                }.menuStyle(.borderlessButton).fixedSize().disabled(m.busy || m.source==nil)
            }
            Text(m.exportSizeLabel).font(.system(size:11,weight:.medium,design:.monospaced))
        }.fixedSize().help("默认显示经验范围。点击采样估算，用所选模型实际编码前、中、后三个短片段，再推算大小；修改设置后需重新采样。复杂度变化大的视频仍可能有较大误差。")
    }
    private var actions:some View {
        HStack(spacing:10) {
            Button("CoCoVideo模型导出",action:m.export)
                .buttonStyle(StudioButtonStyle(primary:true,inverted:true)).fixedSize().disabled(m.source==nil)
                .overlay(alignment:.topTrailing) {
                    RecommendedBadge().offset(x:5,y:-10).allowsHitTesting(false)
                }
                .accessibilityHint("推荐的导出方式")
            Button("CorridorKey开源模型导出"){m.corridorSettings=true}
                .buttonStyle(StudioButtonStyle(primary:true,inverted:true)).fixedSize()
                .help("打开 CorridorKey 面板，预览当前帧或导出全片")
        }
    }
    var body:some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:16) {title;controls;estimate;Spacer(minLength:0);actions}
            VStack(spacing:12) {
                HStack(spacing:16) {title;controls;Spacer(minLength:0);estimate}
                HStack {Spacer(minLength:0);actions}
            }
        }.padding(.horizontal,20).padding(.vertical,14)
            .frame(maxWidth:.infinity)
            .background(StudioTheme.lime,in:RoundedRectangle(cornerRadius:22))
            .foregroundStyle(StudioTheme.ink).tint(StudioTheme.ink)
            .environment(\.colorScheme,.light).disabled(m.busy)
    }
}


/// Covers only the window content: native alerts and sheets remain above the dimmer.
struct ExportFocusOverlay:View {
    let progress:Double
    let message:String
    let cancel:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow=false
    private var fraction:Double {min(1,max(0,progress))}
    var body:some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
                .contentShape(Rectangle()).onTapGesture {}
            VStack(spacing:22) {
                HStack {
                    Text("正在导出").font(.system(size:17,weight:.medium))
                    Spacer()
                    Text(String(format:"%.0f%%",fraction*100)).monospacedDigit()
                        .font(.system(size:24,weight:.semibold,design:.monospaced))
                }.foregroundStyle(.white.opacity(0.8))
                GeometryReader { geometry in
                    ZStack(alignment:.leading) {
                        Capsule().fill(.white.opacity(0.09))
                        Capsule().fill(StudioTheme.lime)
                            .frame(width:max(0,geometry.size.width*fraction))
                            .shadow(color:StudioTheme.lime.opacity(glow ? 0.8:0.45),radius:glow ? 18:10)
                            .shadow(color:StudioTheme.lime.opacity(0.8),radius:4)
                    }
                }.frame(height:8)
                    .animation(.easeOut(duration:0.2),value:fraction)
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel("导出进度")
                    .accessibilityValue(String(format:"%.0f%%",fraction*100))
                Text(message).font(.system(size:12)).foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center).lineLimit(3)
                Button("取消导出",action:cancel).buttonStyle(.plain)
                    .font(.system(size:12)).foregroundStyle(.white.opacity(0.55))
                    .padding(10)
            }.frame(width:440).padding(32)
        }
        .onAppear {
            guard !reduceMotion else {return}
            withAnimation(.easeInOut(duration:1.6).repeatForever(autoreverses:true)){glow=true}
        }
    }
}


struct CorridorInstallView:View {
    @ObservedObject var installer:CorridorInstaller
    var completion:(URL)->Void
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("环境与模型安装").font(.headline)
                Spacer()
                Button("重新检测"){installer.check()}.disabled(installer.running)
            }
            Label(installer.compatibility.summary,systemImage:installer.compatibility.supported ? "checkmark.circle":"exclamationmark.triangle")
                .font(.caption).foregroundStyle(installer.compatibility.supported ? StudioTheme.lime:StudioTheme.lilac)
            Text("自动下载 Python、依赖与约 399 MB 模型，安装在当前用户目录；无需 Homebrew 或管理员密码。首次推理检测可能需要几分钟。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Link("CorridorKey 许可",destination:URL(string:"https://github.com/nikopueringer/CorridorKey/blob/main/LICENSE")!)
                Link("MLX 源码与权重",destination:URL(string:"https://github.com/nikopueringer/corridorkey-mlx")!)
                Button("分发许可说明") {
                    if let url=Bundle.main.url(forResource:"CorridorKey-Licensing",withExtension:"md") {NSWorkspace.shared.open(url)}
                }
            }.font(.caption)
            Text("免费不等于可任意重新打包分发；上游限制竞争产品再分发，商业集成需书面授权。MLX 仓库未发现独立许可证，分发权限仍需作者确认。")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("已阅读上游许可与分发限制",isOn:$installer.accepted).toggleStyle(.checkbox).disabled(installer.running)
            HStack {
                if installer.running {
                    ProgressView(value:installer.progress).frame(width:130)
                    Button("取消安装"){installer.cancel()}
                } else {
                    Button("下载模型并自动安装"){installer.install(completion:completion)}
                        .disabled(!installer.accepted || !installer.compatibility.supported)
                }
                Button("查看日志"){NSWorkspace.shared.open(installer.logURL)}
                    .disabled(!FileManager.default.fileExists(atPath:installer.logURL.path))
            }
            Text(installer.status).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.onAppear{installer.check()}
    }
}


private struct RecommendedBadge:View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var shining=false
    var body:some View {
        Text("推荐").font(.system(size:10,weight:.bold))
            .foregroundStyle(.white)
            .padding(.horizontal,7).padding(.vertical,3)
            .background(
                shining && enabled && !reduceMotion
                    ? Color(red:0.98,green:0.40,blue:0.20)
                    : Color(red:0.94,green:0.34,blue:0.16),
                in:Capsule())
            .overlay(Capsule().strokeBorder(Color(red:1,green:0.88,blue:0.82),lineWidth:1))
            .onAppear {
                guard !reduceMotion else {return}
                withAnimation(.easeInOut(duration:1.6).repeatForever(autoreverses:true)){shining=true}
            }
            .accessibilityHidden(true)
    }
}
