import SwiftUI

struct TimelineEditor:View {
    @EnvironmentObject var m:StudioModel
    @Environment(\.dismiss) var dismiss
    var span:Double {max(0.001,m.duration)}
    func value(_ key:WritableKeyPath<AIConfig,Double?>,_ fallback:Double)->Binding<Double> {
        Binding(get:{m.config[keyPath:key] ?? fallback},set:{v in
            guard v.isFinite else {return}
            let v=max(0,min(span,v)),gap=min(0.04,span/2)
            if key == \.exportStart {m.config.exportStart=min(v,(m.config.exportEnd ?? span)-gap)}
            else if key == \.exportEnd {m.config.exportEnd=max(v,(m.config.exportStart ?? 0)+gap)}
            else if key == \.clipStart {m.config.clipStart=min(v,(m.config.clipEnd ?? span)-gap)}
            else if key == \.clipEnd {m.config.clipEnd=max(v,(m.config.clipStart ?? 0)+gap)}
            else if key == \.fadeTimeStart {m.config.fadeTimeStart=min(v,(m.config.fadeTimeEnd ?? span)-gap)}
            else if key == \.fadeTimeEnd {m.config.fadeTimeEnd=max(v,(m.config.fadeTimeStart ?? 0)+gap)}
            else {m.config[keyPath:key]=v}
        })
    }
    func seconds(_ title:String,_ binding:Binding<Double>)->some View {
        HStack(spacing:6) {
            Text(title).foregroundStyle(.secondary)
            TextField(title,value:binding,format:.number.precision(.fractionLength(2))).textFieldStyle(.roundedBorder).frame(width:80)
            Text("秒").foregroundStyle(.secondary)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {Text("时间轴管理").font(.title2.bold());Spacer();Button("完成"){dismiss()}}
            Text("绿色：控制抠像生成区域　紫色：控制遮罩生成区域　蓝色：控制视频导出范围").foregroundStyle(.secondary)
            HStack(spacing:24) {
                VStack(alignment:.leading,spacing:16) {
                    Text("绿色：控制抠像生成区域").font(.headline)
                    TimeRangeTrack(start:value(\.clipStart,0),end:value(\.clipEnd,span),duration:span,position:m.position,color:StudioTheme.lime)
                    HStack {seconds("开始",value(\.clipStart,0));seconds("结束",value(\.clipEnd,span))}
                    HStack {
                        Button("当前时间设为开始"){value(\.clipStart,0).wrappedValue=m.position}
                        Button("当前时间设为结束"){value(\.clipEnd,span).wrappedValue=m.position}
                        Button("整段"){m.config.clipStart=0;m.config.clipEnd=span}
                    }
                    Divider()
                    Text("蓝色：控制视频导出范围").font(.headline)
                    TimeRangeTrack(start:value(\.exportStart,0),end:value(\.exportEnd,span),duration:span,position:m.position,color:.blue)
                    HStack {seconds("开始",value(\.exportStart,0));seconds("结束",value(\.exportEnd,span));Button("完整原片"){m.config.exportStart=0;m.config.exportEnd=span}}
                    Divider()
                    Text("紫色：控制遮罩生成区域").font(.headline)
                    Toggle("启用底部渐隐蒙版",isOn:Binding(get:{m.config.bottomFadeEnabled ?? false},set:{m.config.bottomFadeEnabled=$0}))
                    Toggle("自定义蒙版出现时间",isOn:Binding(get:{m.config.fadeTimed ?? false},set:{m.config.fadeTimed=$0}))
                        .disabled(m.config.bottomFadeEnabled != true)
                    VStack(alignment:.leading,spacing:14) {
                        TimeRangeTrack(start:value(\.fadeTimeStart,0),end:value(\.fadeTimeEnd,span),duration:span,position:m.position,color:.purple)
                        HStack {seconds("出现",value(\.fadeTimeStart,0));seconds("退出",value(\.fadeTimeEnd,span))}
                        HStack {seconds("渐入时长",value(\.fadeInDuration,0.5));seconds("渐出时长",value(\.fadeOutDuration,0.5))}
                        Text("出现时蒙版从无到有，退出时恢复无遮挡状态。过渡时长超过区间时，自动按比例缩短。").font(.caption).foregroundStyle(.secondary)
                    }.disabled(m.config.bottomFadeEnabled != true || m.config.fadeTimed != true)
                }.frame(maxWidth:.infinity)
                VStack(spacing:10) {
                    if let image=m.preview ?? m.original {
                        FadePreview(image:image,interaction:m.fadeInteraction).environmentObject(m).frame(width:210,height:240)
                        Text(m.preview == nil ? "原片参考 · 未生成抠图":"当前帧抠图 · 蒙版预览").font(.caption).foregroundStyle(.secondary)
                    } else {Text("导入素材即可调整遮罩").foregroundStyle(.secondary).frame(width:210,height:240)}
                    Text(String(format:"蒙版强度 %.0f%%",(m.config.bottomFadeEnabled == true ? Timeline.fadeStrength(at:m.position,config:m.config):0)*100)).monospacedDigit()
                }
            }
            Divider()
            HStack {
                Text(String(format:"原片时间 %.2f / %.2f 秒",m.position,span)).monospacedDigit()
                Spacer()
                Button("分析当前帧"){dismiss();m.renderPreview()}.disabled(m.busy)
            }
            VideoTimelineStrip().environmentObject(m)
            Text(m.busy ? m.message:"点击或拖动缩略图检查蒙版渐入、渐出；分析当前帧可更新视频画面。").font(.caption).foregroundStyle(.secondary)
        }.padding(26).frame(width:830).background(StudioTheme.background).preferredColorScheme(.dark)
            .disabled(m.busy).tint(StudioTheme.lime)
    }
}

struct TimeRangeTrack:View {
    @Binding var start:Double
    @Binding var end:Double
    let duration:Double
    let position:Double
    let color:Color
    var body:some View {
        GeometryReader { geo in
            let width=max(1,geo.size.width-16)
            ZStack(alignment:.leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(height:10)
                Capsule().fill(color.opacity(0.6)).frame(width:max(1,(end-start)/duration*width),height:10).offset(x:8+start/duration*width)
                Rectangle().fill(.white).frame(width:2,height:28).offset(x:8+min(1,max(0,position/duration))*width)
                handle(isStart:true,width:width)
                handle(isStart:false,width:width)
            }.frame(height:32).coordinateSpace(name:"rangeTrack")
        }.frame(height:32)
    }
    func handle(isStart:Bool,width:Double)->some View {
        RoundedRectangle(cornerRadius:4).fill(color).frame(width:16,height:30)
            .overlay(Image(systemName:isStart ? "chevron.compact.right":"chevron.compact.left").foregroundStyle(.black))
            .offset(x:(isStart ? start:end)/duration*width)
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("rangeTrack"))
                .onChanged {g in
                    let t=min(duration,max(0,(g.location.x-8)/width*duration))
                    if isStart {start=t} else {end=t}
                })
            .accessibilityLabel(isStart ? "范围开始":"范围结束")
            .accessibilityValue(String(format:"%.2f 秒",isStart ? start:end))
    }
}


/// Original-video thumbnails are shared by the main timeline and its editor.
struct VideoTimelineStrip:View {
    @EnvironmentObject var m:StudioModel
    var duration:Double {max(0.001,m.duration)}
    var maskEnabled:Bool {m.config.bottomFadeEnabled == true}
    func seek(_ x:Double,_ width:Double) {
        m.scrub(to:x/max(1,width)*duration)
    }
    var body:some View {
        VStack(spacing:5) {
            GeometryReader { geo in
                let width=max(1,geo.size.width-16)
                let start=min(duration,max(0,m.config.clipStart ?? 0))/duration*width
                let end=min(duration,max(0,m.config.clipEnd ?? duration))/duration*width
                ZStack(alignment:.leading) {
                    HStack(spacing:1) {
                        ForEach(0..<12,id:\.self) { i in
                            Group {
                                if i<m.timelineFrames.count,let frame=m.timelineFrames[i] {
                                    Image(nsImage:frame).resizable().scaledToFill()
                                } else {Rectangle().fill(Color.white.opacity(0.07)).overlay(Image(systemName:"film").foregroundStyle(.secondary))}
                            }.frame(width:max(1,(width-11)/12),height:80).clipped()
                        }
                    }.frame(width:width,height:80).clipped().offset(x:8)
                    Rectangle().fill(.black.opacity(0.55)).frame(width:start,height:maskEnabled ? 38:80).offset(x:8,y:maskEnabled ? -21:0)
                    Rectangle().fill(.black.opacity(0.55)).frame(width:max(0,width-end),height:maskEnabled ? 38:80).offset(x:8+end,y:maskEnabled ? -21:0)
                    Rectangle().strokeBorder(StudioTheme.lime,lineWidth:2).frame(width:max(1,end-start),height:maskEnabled ? 38:80).offset(x:8+start,y:maskEnabled ? -21:0)
                    if maskEnabled {
                    let a=min(duration,max(0,m.config.fadeTimeStart ?? 0))/duration*width
                    let b=min(duration,max(0,m.config.fadeTimeEnd ?? duration))/duration*width
                    Rectangle().fill(.black.opacity(0.55)).frame(width:a,height:38).offset(x:8,y:21)
                    Rectangle().fill(.black.opacity(0.55)).frame(width:max(0,width-b),height:38).offset(x:8+b,y:21)
                    Rectangle().strokeBorder(Color.purple,lineWidth:2).frame(width:max(1,b-a),height:38).offset(x:8+a,y:21)
                    Rectangle().fill(.black.opacity(0.8)).frame(width:width,height:4).offset(x:8)
                    }
                    Rectangle().fill(.white).frame(width:2,height:88).offset(x:8+min(duration,max(0,m.position))/duration*width)
                }.frame(height:88).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged {seek(Double($0.location.x)-8,width)}.onEnded {_ in m.updateOriginal()})
                    .overlay(alignment:.leading) {
                        ZStack(alignment:.leading) {
                            trimHandle(start:true,width:width,mask:false)
                            trimHandle(start:false,width:width,mask:false)
                            if maskEnabled {
                            trimHandle(start:true,width:width,mask:true)
                            trimHandle(start:false,width:width,mask:true)
                            }
                        }
                    }
                    .coordinateSpace(name:"videoFilmstrip")
            }.frame(height:88)
            TimeRangeTrack(start:exportBinding(start:true),end:exportBinding(start:false),duration:duration,position:m.position,color:.blue)
                .accessibilityLabel("蓝色导出范围")
            HStack {
                Text("0:00")
                Spacer()
                HStack(spacing:16) {
                    Text("绿色：控制抠像生成区域").foregroundStyle(StudioTheme.lime)
                    Text("紫色：控制遮罩生成区域" + (maskEnabled ? "":"（已关闭）")).foregroundStyle(StudioTheme.lilac)
                    Text("蓝色：控制视频导出范围").foregroundStyle(Color.blue)
                }.lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                Text(String(format:"%.2f 秒",m.source == nil ? 0:m.duration))
            }.font(.system(size:10,design:.monospaced)).foregroundStyle(.secondary)
        }.disabled(m.busy || m.source == nil)
            .accessibilityLabel("视频缩略图时间轴")
    }
    func exportBinding(start:Bool)->Binding<Double> {
        Binding(get:{start ? (m.config.exportStart ?? 0):(m.config.exportEnd ?? duration)},set:{value in
            let t=min(duration,max(0,value)),gap=min(0.04,duration/2)
            if start {m.config.exportStart=min(t,(m.config.exportEnd ?? duration)-gap)}
            else {m.config.exportEnd=max(t,(m.config.exportStart ?? 0)+gap)}
        })
    }
    func trimHandle(start:Bool,width:Double,mask:Bool)->some View {
        let lower=mask ? (m.config.fadeTimeStart ?? 0):(m.config.clipStart ?? 0)
        let upper=mask ? (m.config.fadeTimeEnd ?? duration):(m.config.clipEnd ?? duration)
        let time=start ? lower:upper
        return RoundedRectangle(cornerRadius:3).fill(mask ? Color.purple:StudioTheme.lime).frame(width:12,height:maskEnabled ? 38:80)
            .overlay(Rectangle().fill(.black.opacity(0.6)).frame(width:2,height:18))
            .offset(x:2+min(duration,max(0,time))/duration*width,y:maskEnabled ? (mask ? 21:-21):0)
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("videoFilmstrip")).onChanged {g in
                let t=min(duration,max(0,(Double(g.location.x)-8)/width*duration)),gap=min(0.04,duration/2)
                if mask {
                    m.config.bottomFadeEnabled=true;m.config.fadeTimed=true
                    if start {m.config.fadeTimeStart=min(t,upper-gap)}
                    else {m.config.fadeTimeEnd=max(t,lower+gap)}
                } else {
                    if start {m.config.clipStart=min(t,upper-gap)}
                    else {m.config.clipEnd=max(t,lower+gap)}
                }
                let selected=mask ? (start ? m.config.fadeTimeStart:m.config.fadeTimeEnd):(start ? m.config.clipStart:m.config.clipEnd)
                m.scrub(to:selected ?? 0)
            }.onEnded {_ in m.updateOriginal()})
            .accessibilityLabel((mask ? "遮罩":"抠像")+(start ? "起点":"终点"))
    }
}
