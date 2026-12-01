import SwiftUI
import AVKit
import UniformTypeIdentifiers

@main struct GreenStudio: App {
    @StateObject private var model=StudioModel()
    init() {
        // Supply the padded bundle icon directly so a stale Dock cache cannot
        // restore the previous full-bleed artwork while the app is running.
        if let url=Bundle.main.url(forResource:"AppIcon-Dock-v086",withExtension:"icns"),let icon=NSImage(contentsOf:url) {
            NSApplication.shared.applicationIconImage=icon
        }
    }
    private func showAbout() {
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
        let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
        let author=NSAttributedString(string:"关于作者",attributes:[
            .link:URL(string:"https://phiba.jdad.online/index.html")!,
            .font:NSFont.systemFont(ofSize:13),
            .foregroundColor:NSColor.linkColor
        ])
        NSApplication.shared.orderFrontStandardAboutPanel(options:[
            .applicationName:"CoCoVideo",
            .applicationVersion:version,
            .version:build,
            .credits:author
        ])
        NSApplication.shared.activate(ignoringOtherApps:true)
    }
    var body: some Scene {
        WindowGroup("CoCoVideo") {
            StudioView().environmentObject(model).frame(minWidth:1140,minHeight:780)
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in model.shutdown() }
        }
        .commands {
            CommandGroup(replacing:.appInfo) {
                Button("关于 CoCoVideo") { showAbout() }
                Button("关于作者") { NSWorkspace.shared.open(URL(string:"https://phiba.jdad.online/index.html")!) }
            }
        }
        Settings { AISettings().environmentObject(model) }
    }
}

@MainActor final class StudioModel: ObservableObject {
    @Published var source:URL?
    @Published var original:NSImage?
    @Published var timelineFrames:[NSImage?]=[]
    var thumbnailTask:Task<Void,Never>?
    func loadTimelineFrames(_ url:URL,start:Double,length:Double) {
        thumbnailTask?.cancel();timelineFrames=Array(repeating:nil,count:12)
        let token=generation
        thumbnailTask=Task {
            let generator=AVAssetImageGenerator(asset:AVURLAsset(url:url))
            generator.appliesPreferredTrackTransform=true
            generator.maximumSize=CGSize(width:180,height:120)
            generator.requestedTimeToleranceBefore=CMTime(seconds:0.1,preferredTimescale:600)
            generator.requestedTimeToleranceAfter=CMTime(seconds:0.1,preferredTimescale:600)
            for i in 0..<12 {
                guard !Task.isCancelled,token==generation else {generator.cancelAllCGImageGeneration();return}
                let time=start+length*(Double(i)+0.5)/12
                if let frame=try? await generator.image(at:CMTime(seconds:time,preferredTimescale:60000)) {
                    guard !Task.isCancelled,token==generation else {return}
                    timelineFrames[i]=NSImage(cgImage:frame.image,size:.zero)
                }
            }
        }
    }
    @Published var preview:NSImage?
    @Published var mask:NSImage?
    let fadeInteraction=FadeInteraction()
    @Published var config=AIConfig()
    @Published var position=0.0
    @Published var duration=1.0
    @Published var gifOriginal:URL?
    private var gifCache:URL?
    @Published var videoWidth=0.0
    @Published var videoHeight=0.0
    @Published var audioEstimateRate=0.0
    @Published var audioSourceRate=0.0
    var selectedDuration:Double {max(0,min(duration,config.exportEnd ?? duration)-(config.exportStart ?? 0))}
    @Published var sampledSize:String?
    var sampledConfig:AIConfig?
    var sampledSource:URL?
    var exportSizeLabel:String {
        if sampledConfig==config,sampledSource==source,let sampledSize {return sampledSize}
        guard source != nil,let estimate=ExportSize.estimate(width:videoWidth,height:videoHeight,seconds:selectedDuration,fps:config.exportFPS ?? 30,codec:config.exportCodec ?? "prores",audioBitsPerSecond:config.exportCodec == "hevc" ? audioSourceRate:audioEstimateRate) else {return "导入视频后预估"}
        return estimate.label
    }
    @Published var exporting=false
    @Published var busy=false
    @Published var progress=0.0
    @Published var message=""
    @Published var error:String?
    @Published var recovery:ExportRecovery?
    @Published var result:URL?
    @Published var background="棋盘"
    @Published var showMask=false
    @Published var stale=true
    @Published var annotation="定位主体"
    @Published var hexColor=""
    @Published var settings=false
    @Published var timelineSettings=false
    @Published var showPlayer=false
    @Published var corridorSettings=false
    @Published var previewEngine="Vision"
    let corridorInstaller=CorridorInstaller()
    @Published var corridorRoot=UserDefaults.standard.string(forKey:"CorridorRuntime.v1") ?? ""
    var corridorURL:URL {URL(fileURLWithPath:corridorRoot,isDirectory:true)}
    var corridorReady:Bool {
        guard !corridorRoot.isEmpty else {return false}
        let fm=FileManager.default
        return fm.isExecutableFile(atPath:corridorURL.appendingPathComponent(".venv/bin/python").path) &&
          ["corridorkey-parallel.safetensors","corridorkey_mlx.safetensors"].contains {fm.fileExists(atPath:corridorURL.appendingPathComponent("checkpoints/"+$0).path)}
    }
    func chooseCorridorRuntime() {
        guard !corridorInstaller.running else {return}
        let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true
        panel.message="选择包含 .venv 与 checkpoints 的 CorridorKey MLX 目录"
        if panel.runModal() == .OK,let url=panel.url {
            corridorRoot=url.path;UserDefaults.standard.set(corridorRoot,forKey:"CorridorRuntime.v1")
        }
    }
    func corridorPreview() {start(mode:"preview",destination:nil,corridor:true)}
    func corridorExport() {exportVideo(corridor:true)}
    let player=AVPlayer()
    var active:Process?
    var saveOperation:Task<Void,Error>?
    var cancelled=false
    var generation=0
    var frameGeneration=0
    var originalTask:Task<Void,Never>?
    var originalGenerator:AVAssetImageGenerator?
    var persistTask:Task<Void,Never>?
    let scrubDecoder=ScrubDecoder()
    var scrubTick:Task<Void,Never>?
    var pendingScrubTime:Double?
    var originalReadyTime: Double?
    var isScrubbing=false
    func invalidateFramePreview() {
        if preview != nil {preview=nil}
        if mask != nil {mask=nil}
        if !stale {stale=true}
    }
    func scrub(to time:Double) {
        guard !busy else {return}
        if !isScrubbing {
            isScrubbing=true
            originalTask?.cancel();originalGenerator?.cancelAllCGImageGeneration()
            frameGeneration += 1
            invalidateFramePreview()
        }
        pendingScrubTime=min(max(0,duration-0.001),max(0,time))
        guard scrubTick == nil else {return}
        applyScrubPosition()
        scrubTick=Task {
            while !Task.isCancelled {
                try? await Task.sleep(for:.milliseconds(33))
                guard !Task.isCancelled else {break}
                guard pendingScrubTime != nil else {scrubTick=nil;return}
                applyScrubPosition()
            }
        }
    }
    func applyScrubPosition() {
        guard let time=pendingScrubTime else {return}
        pendingScrubTime=nil
        if position != time {position=time}
        scrubDecoder.request(time)
    }
    func schedulePersist() {
        persistTask?.cancel()
        persistTask=Task {
            try? await Task.sleep(for:.milliseconds(250))
            guard !Task.isCancelled else {return}
            persist()
        }
    }
    var sourceStart=0.0
    var currentJob:URL?
    var ffmpeg:URL {Bundle.main.resourceURL!.appendingPathComponent("ffmpeg")}
    var worker:URL {Bundle.main.resourceURL!.appendingPathComponent("AIWorker")}
    init() {
        defer {if config.exportFPS == nil {config.exportFPS=30}}
        if let data=UserDefaults.standard.data(forKey:"AIConfig.v2"),
           let saved=try? JSONDecoder().decode(AIConfig.self,from:data),
           (try? saved.validate()) != nil {config=saved}
    }
    func persist() {
        var saved=config; saved.zones=[]; saved.seedX=nil; saved.seedY=nil; saved.seedTime=nil; saved.bypassKeying=nil
        saved.clipStart=nil;saved.clipEnd=nil;saved.exportStart=nil;saved.exportEnd=nil;saved.fadeTimeStart=nil;saved.fadeTimeEnd=nil
        if let data=try? JSONEncoder().encode(saved) {UserDefaults.standard.set(data,forKey:"AIConfig.v2")}
    }
    func choose() {
        let panel=NSOpenPanel(); panel.allowedContentTypes=[.movie,.gif]
        if panel.runModal() == .OK,let url=panel.url {load(url)}
    }
    func load(_ url:URL, gifOriginal:URL?=nil, importCache:URL?=nil) {
        guard !busy else {return}
        if url.pathExtension.lowercased()=="gif" {importGIF(url);return}
        if let gifCache, gifCache != importCache {try? FileManager.default.removeItem(at:gifCache)}
        self.gifCache=importCache;self.gifOriginal=gifOriginal
        config.bypassKeying=gifOriginal != nil
        scrubTick?.cancel();scrubTick=nil;pendingScrubTime=nil;isScrubbing=false;scrubDecoder.reset()
        thumbnailTask?.cancel();originalTask?.cancel();originalGenerator?.cancelAllCGImageGeneration();timelineFrames=[]
        generation += 1; let token=generation
        recovery=nil; source=nil; preview=nil; mask=nil; original=nil; result=nil; error=nil; position=0
        config.zones=[]; config.seedX=nil; config.seedY=nil;config.seedTime=nil
        config.clipStart=nil;config.clipEnd=nil;config.exportStart=nil;config.exportEnd=nil;config.fadeTimeStart=nil;config.fadeTimeEnd=nil
        videoWidth=0;videoHeight=0;audioEstimateRate=0;audioSourceRate=0
        message="正在读取视频…"
        Task {
            do {
                let asset=AVURLAsset(url:url)
                guard let track=try await asset.loadTracks(withMediaType:.video).first else {throw appError("文件没有视频轨道")}
                let segments=try await track.load(.segments)
                let range=try await track.load(.timeRange)
                let start=segments.filter{!$0.isEmpty}.map{$0.timeMapping.target.start}.min() ?? range.start
                let length=CMTimeSubtract(range.end,start).seconds
                guard length.isFinite && length>0 else {throw appError("视频时长无效")}
                let size=try await track.load(.naturalSize)
                let transform=try await track.load(.preferredTransform)
                let bounds=CGRect(origin:.zero,size:size).applying(transform)
                var audioRate=0.0,originalAudioRate=0.0
                for audio in (try? await asset.loadTracks(withMediaType:.audio)) ?? [] {
                    // Original engine exports PCM for ProRes; CorridorKey passes audio through.
                    let rate=Double((try? await audio.load(.estimatedDataRate)) ?? 0)
                    var pcmRate=1_536_000.0
                    if let descriptions=try? await audio.load(.formatDescriptions) {
                        for format in descriptions {
                            if let asbd=CMAudioFormatDescriptionGetStreamBasicDescription(format) {
                                pcmRate=max(pcmRate,asbd.pointee.mSampleRate*Double(asbd.pointee.mChannelsPerFrame)*16)
                            }
                        }
                    }
                    audioRate += max(rate,pcmRate);originalAudioRate += max(0,rate)
                }
                guard token==generation else {return}
                videoWidth=abs(bounds.width);videoHeight=abs(bounds.height);audioEstimateRate=audioRate;audioSourceRate=originalAudioRate
                duration=length;config.clipStart=0;config.clipEnd=length;config.exportStart=0;config.exportEnd=length;config.fadeTimeStart=0;config.fadeTimeEnd=length; sourceStart=start.seconds; source=url
                player.replaceCurrentItem(with:AVPlayerItem(url:url))
                message=gifOriginal != nil ? "GIF 已导入（一轮动画）· 默认保留颜色与透明度，可直接导出 MOV":"已导入 · 拖到主体出现的画面，再点击产品实心部分定位"
                scrubDecoder.configure(url:url,start:start.seconds,duration:length) { [weak self] image in
                    guard let self,self.isScrubbing else {return}
                    self.original=image
                }
                loadTimelineFrames(url,start:start.seconds,length:length)
                updateOriginal()
            } catch {if token==generation {self.error=error.localizedDescription; message="视频导入失败"}}
        }
    }
    private func importGIF(_ url:URL) {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("CoCoVideoGIF-"+UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let output=directory.appendingPathComponent(url.deletingPathExtension().lastPathComponent+".mov")
            let logURL=directory.appendingPathComponent("import.log")
            FileManager.default.createFile(atPath:logURL.path,contents:nil)
            let log=try FileHandle(forWritingTo:logURL)
            let process=Process()
            process.executableURL=Bundle.main.url(forResource:"ffmpeg",withExtension:nil)
            process.arguments=GIFImport.arguments(source:url,output:output)
            process.standardOutput=FileHandle.nullDevice;process.standardError=log
            busy=true;exporting=false;cancelled=false;progress=0;active=process;currentJob=directory
            message="正在导入 GIF 动画，保留透明背景…"
            process.terminationHandler={ [weak self] completed in
                try? log.close()
                Task { @MainActor in
                    guard let self else {try? FileManager.default.removeItem(at:directory);return}
                    self.active=nil;self.busy=false;self.currentJob=nil
                    if self.cancelled || completed.terminationStatus != 0 {
                        let detail=(try? String(contentsOf:logURL,encoding:.utf8)) ?? ""
                        try? FileManager.default.removeItem(at:directory)
                        self.message=self.cancelled ? "已取消 GIF 导入":"GIF 导入失败"
                        if !self.cancelled {self.error="无法读取 GIF 动画。"+String(detail.suffix(1200))}
                        return
                    }
                    self.load(output,gifOriginal:url,importCache:directory)
                }
            }
            do {try process.run()} catch {
                try? log.close();active=nil;busy=false;currentJob=nil;throw error
            }
        } catch {
            try? FileManager.default.removeItem(at:directory)
            self.error=error.localizedDescription;message="GIF 导入失败"
        }
    }
    func updateOriginal(coarse:Bool=false) {
        guard let source else {return}
        scrubTick?.cancel();scrubTick=nil
        if let time=pendingScrubTime {position=time;pendingScrubTime=nil}
        isScrubbing=false;scrubDecoder.stop();originalReadyTime=nil
        originalTask?.cancel();originalGenerator?.cancelAllCGImageGeneration()
        stale=true; frameGeneration += 1
        let token=frameGeneration, loadToken=generation, time=sourceStart+position
        let generator=AVAssetImageGenerator(asset:AVURLAsset(url:source))
        generator.appliesPreferredTrackTransform=true
        generator.maximumSize=CGSize(width:coarse ? 800:1400,height:coarse ? 800:1400)
        let tolerance=coarse ? CMTime(seconds:0.12,preferredTimescale:600):CMTime.zero
        generator.requestedTimeToleranceBefore=tolerance
        generator.requestedTimeToleranceAfter=tolerance
        originalGenerator=generator
        originalTask=Task {
            do {
                let frame=try await generator.image(at:CMTime(seconds:time,preferredTimescale:60000))
                guard !Task.isCancelled,token==frameGeneration && loadToken==generation else {return}
                original=NSImage(cgImage:frame.image,size:.zero)
                originalReadyTime=time-sourceStart
            } catch {if !Task.isCancelled,token==frameGeneration {self.error=error.localizedDescription}}
        }
    }
    func sampleScreen(x:Double,y:Double) {
        guard !busy,let image=original?.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return}
        do {
            config.key=try ImageSampler.sample(image,x:x,y:y)
            config.autoKey=false;hexColor=config.key.hex
            message="已采集幕色 "+config.key.hex+" · 5×5 像素中值 · 请重新分析预览"
        } catch {self.error="无法读取视频像素"}
    }
    func applyHex() {
        guard let color=RGB.fromHex(hexColor) else {error="请输入六位颜色值，例如 #208C40";return}
        config.key=color;config.autoKey=false;hexColor=color.hex
    }
    func renderPreview() { start(mode:"preview",destination:nil) }
    func export() {exportVideo(corridor:false)}
    func exportVideo(corridor:Bool) {
        guard let source,!busy,!corridorInstaller.running else {return}
        let panel=NSSavePanel(); panel.allowedContentTypes=[.quickTimeMovie]
        panel.nameFieldStringValue=source.deletingPathExtension().lastPathComponent+(corridor ? "_CorridorKey":"")+(config.bottomFadeEnabled == true ? "_渐隐透明.mov":"_AI透明.mov")
        guard panel.runModal() == .OK,let destination=panel.url else {return}
        guard destination.resolvingSymlinksInPath().standardizedFileURL != source.resolvingSymlinksInPath().standardizedFileURL
        else {error="请使用与原片不同的文件名"; return}
        start(mode:"export",destination:destination,corridor:corridor)
    }
    func acceptRecovery() {
        guard let plan=recovery,!busy,source==plan.source else {recovery=nil;return}
        recovery=nil
        start(mode:plan.mode,destination:plan.destination,override:plan.config)
    }
    func start(mode:String,destination:URL?,corridor:Bool=false,override:AIConfig?=nil) {
        guard let source,!busy,!corridorInstaller.running else {return}
        do {
            try (override ?? config).validate()
            if corridor && !corridorReady {throw appError("CorridorKey 环境未就绪。请在独立面板中选择已配置的 MLX 目录；需要 .venv/bin/python 和 checkpoints 模型文件。") }
            let job=FileManager.default.temporaryDirectory.appendingPathComponent("GreenStudioAI-"+UUID().uuidString)
            try FileManager.default.createDirectory(at:job,withIntermediateDirectories:true)
            currentJob=job
            let configURL=job.appendingPathComponent("config.json")
            let requestedConfig=override ?? config
            var workerConfig=requestedConfig
            // Keep an unfaded preview so dragging never repeats AI analysis or compounds alpha.
            if mode=="preview" {workerConfig.bottomFadeEnabled=false}
            try JSONEncoder().encode(workerConfig).write(to:configURL)
            let output=job.appendingPathComponent(mode=="preview" ? "frame.png":"result.mov")
            let logURL=job.appendingPathComponent("error.log")
            FileManager.default.createFile(atPath:logURL.path,contents:nil)
            let log=try FileHandle(forWritingTo:logURL)
            let process=Process(); process.executableURL=worker
            process.arguments=[mode,source.path,configURL.path,output.path,String(position),ffmpeg.path]
            if corridor {
                process.executableURL=corridorURL.appendingPathComponent(".venv/bin/python")
                process.currentDirectoryURL=corridorURL
                process.arguments=[Bundle.main.resourceURL!.appendingPathComponent("CorridorBridge.py").path,mode,source.path,configURL.path,output.path,String(sourceStart+position),ffmpeg.path,Bundle.main.resourceURL!.appendingPathComponent("CorridorEncoder").path,corridorURL.path]
                var env=ProcessInfo.processInfo.environment;env["PYTHONUNBUFFERED"]="1";process.environment=env
            }
            let pipe=Pipe(); process.standardOutput=pipe; process.standardError=log
            let total=mode=="preview" ? max(0.04,position):max(0.04,min(duration,requestedConfig.exportEnd ?? duration)-(requestedConfig.exportStart ?? 0))
            let parser=ProgressLines()
            pipe.fileHandleForReading.readabilityHandler={handle in
                let data=handle.availableData
                guard !data.isEmpty else {handle.readabilityHandler=nil;return}
                for value in parser.feed(data) {
                    Task {@MainActor in if self.currentJob == job && self.busy {self.progress=min(0.99,value/1_000_000/total)}}
                }
            }
            let exportFormat=(workerConfig.exportCodec == "hevc" ? "HEVC 透明":"ProRes 4444")+" / \(workerConfig.exportFPS ?? 30) 帧"
            let exportFade=workerConfig.bottomFadeEnabled == true
                ? String(format:" · 已应用底部渐隐 %.0f%%–%.0f%%",(workerConfig.bottomFadeStart ?? 0.7)*100,(workerConfig.bottomFadeEnd ?? 1)*100):""
            exporting = mode == "export"
            busy=true; cancelled=false; progress=0; error=nil; active=process
            message=corridor ? "CorridorKey 正在本机运行模型 · 1024 精细处理，请稍候…":(mode=="preview" ? "正在分析当前帧，不处理其他帧…":(workerConfig.enabled ? "AI 正逐帧识别主体并导出…":"正在按已同意的方案进行颜色抠像并导出…"))
            process.terminationHandler={proc in
                pipe.fileHandleForReading.readabilityHandler=nil
                try? log.close()
                let detail=(try? String(contentsOf:logURL,encoding:.utf8)) ?? ""
                Task {@MainActor in
                    defer {try? FileManager.default.removeItem(at:job); self.currentJob=nil; self.busy=false; self.exporting=false; self.saveOperation=nil}
                    self.active=nil
                    if self.cancelled {self.message="已取消，未保存不完整视频";return}
                    guard proc.terminationStatus==0 else {
                        if let plan=ExportRecovery.suggested(detail:detail,corridor:corridor,source:source,destination:destination,mode:mode,config:requestedConfig) {
                            self.recovery=plan
                            self.message="AI 未找到主体 · 等待选择修复方案"
                            return
                        }
                        self.error=detail.isEmpty ? "处理失败（\(proc.terminationStatus)）":String(detail.suffix(3500))
                        self.message="处理失败，未使用颜色抠像替代 AI";return
                    }
                    do {
                        if mode=="preview" {
                            guard let image=NSImage(contentsOf:output),
                                  let alpha=NSImage(contentsOf:output.appendingPathExtension("mask.png"))
                            else {throw appError("无法读取预览结果")}
                            self.preview=image;self.mask=alpha;self.stale=false;self.previewEngine=corridor ? "CorridorKey":"Vision";self.progress=1
                            self.message=(corridor ? "CorridorKey":"Vision")+" 预览已更新 · 请切换黑白底与 Alpha 检查边缘、机身和光效"
                        } else if let destination {
                            self.message="编码完成，正在保存文件…"
                            let save=Task.detached(priority:.userInitiated) {
                                try MovieSave.copyAtomically(from:output,to:destination)
                            }
                            self.saveOperation=save
                            try await save.value
                            self.result=destination; self.progress=1
                            self.message=(corridor ? "CorridorKey":(requestedConfig.enabled ? "Vision":"颜色抠像"))+" 导出完成 · "+exportFormat+exportFade
                        }
                    } catch {
                        if error is CancellationError {self.message="已取消保存"}
                        else {self.error=error.localizedDescription;self.message="保存失败"}
                    }
                }
            }
            do {try process.run()} catch {
                pipe.fileHandleForReading.readabilityHandler=nil;try? log.close()
                active=nil;busy=false;exporting=false;throw error
            }
        } catch {
            if let currentJob {try? FileManager.default.removeItem(at:currentJob)}
            currentJob=nil;self.error=error.localizedDescription
        }
    }
    func cancel() {cancelled=true;active?.terminate();saveOperation?.cancel();message="正在取消…"}
    func shutdown() {
        if corridorInstaller.running {corridorInstaller.cancel()}
        scrubTick?.cancel();scrubDecoder.reset()
        persistTask?.cancel();persist()
        originalTask?.cancel();originalGenerator?.cancelAllCGImageGeneration()
        thumbnailTask?.cancel()
        if let gifCache {try? FileManager.default.removeItem(at:gifCache)}
        active?.terminate()
        saveOperation?.cancel()
        if let currentJob {try? FileManager.default.removeItem(at:currentJob)}
    }
    func resetAnnotations() {config.zones=[];config.seedX=nil;config.seedY=nil;config.seedTime=nil}
}
func appError(_ text:String)->NSError {NSError(domain:"绿幕工坊",code:1,userInfo:[NSLocalizedDescriptionKey:text])}


final class ProgressLines: @unchecked Sendable {
    private let lock=NSLock()
    private var buffered=""
    func feed(_ data:Data)->[Double] {
        lock.lock();defer{lock.unlock()}
        buffered += String(decoding:data,as:UTF8.self)
        var values=[Double]()
        while let end=buffered.firstIndex(of:"\n") {
            let line=String(buffered[..<end]);buffered.removeSubrange(...end)
            if line.hasPrefix("out_time_us="),let value=Double(line.dropFirst(12)) {values.append(value)}
        }
        return values
    }
}


extension StudioModel {
    func estimateBySampling(corridor:Bool) {
        guard let source,!busy,!corridorInstaller.running else {return}
        if corridor && !corridorReady {error="请先配置 CorridorKey 模型环境";return}
        let snapshot=config, runtime=corridorURL, resource=Bundle.main.resourceURL!
        let seconds=selectedDuration, fps=config.exportFPS ?? 30
        let ranges=ExportSize.sampleRanges(start:config.exportStart ?? 0,end:min(duration,config.exportEnd ?? duration),fps:fps)
        busy=true;cancelled=false;progress=0
        Task { @MainActor in
            let job=FileManager.default.temporaryDirectory.appendingPathComponent("CoCoSize-"+UUID().uuidString)
            defer {try? FileManager.default.removeItem(at:job);self.active=nil;self.busy=false}
            do {
                try FileManager.default.createDirectory(at:job,withIntermediateDirectories:true)
                var sizes=[Double](),lengths=[Double]()
                for (index,range) in ranges.enumerated() {
                    if self.cancelled {throw CancellationError()}
                    self.message="正在采样估算 \(index+1)/\(ranges.count) · 使用实际抠像与编码设置"
                    var c=snapshot;c.exportStart=range.0;c.exportEnd=range.1
                    let cfg=job.appendingPathComponent("config.json"),out=job.appendingPathComponent("sample-\(index).mov"),logURL=job.appendingPathComponent("log.txt")
                    try JSONEncoder().encode(c).write(to:cfg)
                    FileManager.default.createFile(atPath:logURL.path,contents:nil)
                    let log=try FileHandle(forWritingTo:logURL)
                    let process=Process()
                    process.executableURL=self.worker
                    process.arguments=["export",source.path,cfg.path,out.path,"0",self.ffmpeg.path]
                    if corridor {
                        process.executableURL=runtime.appendingPathComponent(".venv/bin/python")
                        process.currentDirectoryURL=runtime
                        process.arguments=[resource.appendingPathComponent("CorridorBridge.py").path,"export",source.path,cfg.path,out.path,"0",self.ffmpeg.path,resource.appendingPathComponent("CorridorEncoder").path,runtime.path]
                    }
                    process.standardOutput=FileHandle.nullDevice;process.standardError=log
                    self.active=process
                    let status:Int32 = try await withCheckedThrowingContinuation { continuation in
                        process.terminationHandler={p in continuation.resume(returning:p.terminationStatus)}
                        do {try process.run()} catch {continuation.resume(throwing:error)}
                    }
                    try? log.close()
                    if self.cancelled {throw CancellationError()}
                    guard status==0 else {throw appError("采样未完成："+((try? String(contentsOf:logURL,encoding:.utf8)) ?? "编码失败").suffix(600))}
                    let attrs=try FileManager.default.attributesOfItem(atPath:out.path)
                    sizes.append((attrs[.size] as! NSNumber).doubleValue)
                    let asset=AVURLAsset(url:out)
                    lengths.append(try await asset.load(.duration).seconds)
                    self.progress=Double(index+1)/Double(ranges.count)
                }
                guard let estimate=ExportSize.sampled(bytes:sizes,durations:lengths,seconds:Double(Timeline.frameCount(seconds:seconds,fps:fps))/Double(fps)) else {throw appError("采样数据无效")}
                self.sampledConfig=snapshot;self.sampledSource=source
                self.sampledSize=(corridor ? "CorridorKey · ":"CoCoVideo · ")+estimate.label
                self.message="采样估算完成 · 已计入透明通道和音频；未采样画面的复杂度仍可能影响大小"
            } catch {
                self.message=self.cancelled ? "已取消采样估算":"采样估算失败"
                if !self.cancelled {self.error=error.localizedDescription}
            }
        }
    }
}
