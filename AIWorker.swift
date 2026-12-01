import Foundation
import AVFoundation
import Vision
import CoreImage
import AppKit

func fail(_ text: String) -> NSError {
    NSError(domain:"绿幕 AI",code:1,userInfo:[NSLocalizedDescriptionKey:text])
}
func report(_ text: String) { print(text); fflush(stdout) }

final class SubjectMask {
    let context: CIContext
    var previous: [UInt8]?
    var previousWidth = 0
    init(context: CIContext) { self.context=context }
    func infer(_ image: CGImage, config: AIConfig, allowEmpty: Bool = false) throws -> CIImage {
        let handler=VNImageRequestHandler(cgImage:image,options:[:])
        let request=VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let observation=request.results?.first, !observation.allInstances.isEmpty else {
            if allowEmpty {
                return CIImage(color:CIColor(red:0,green:0,blue:0,alpha:1)).cropped(to:CGRect(x:0,y:0,width:image.width,height:image.height))
            }
            throw fail("AI 未找到主体。请调整主体定位、补充保护区域，或关闭 AI 使用手动抠像。")
        }
        let labels=observation.instanceMask
        CVPixelBufferLockBaseAddress(labels,.readOnly)
        let w=CVPixelBufferGetWidth(labels), h=CVPixelBufferGetHeight(labels)
        let stride=CVPixelBufferGetBytesPerRow(labels)
        let base=CVPixelBufferGetBaseAddress(labels)!.assumingMemoryBound(to:UInt8.self)
        var values=[UInt8](repeating:0,count:w*h)
        for y in 0..<h { for x in 0..<w { values[y*w+x]=base[y*stride+x] } }
        CVPixelBufferUnlockBaseAddress(labels,.readOnly)
        var selected=0
        if let previous, previous.count == values.count, previousWidth == w {
            var intersections=[Int:Int](), areas=[Int:Int]()
            let oldArea=previous.reduce(0){$0+Int($1)}
            for i in values.indices {
                let label=Int(values[i])
                if label>0 { areas[label,default:0] += 1; if previous[i]>0 {intersections[label,default:0] += 1} }
            }
            var best=0.0
            for label in observation.allInstances {
                let intersection=intersections[label,default:0]
                let score=Double(intersection)/Double(max(1,oldArea+areas[label,default:0]-intersection))
                if score>best {best=score; selected=label}
            }
            guard best>0.03 else {throw fail("AI 主体关联丢失，已停止处理以避免保护错误对象。请检查镜头切换或重新定位。")}
        } else if let sx=config.seedX, let sy=config.seedY {
            let x=min(w-1,max(0,Int(sx*Double(w)))), y=min(h-1,max(0,Int(sy*Double(h))))
            selected=Int(values[y*w+x])
            guard selected>0 else {throw fail("定位点不在 AI 识别的主体内。请回到定位帧，在产品实心区域重新点击。")}
        } else {
            var counts=[Int:Int]()
            for label in values where label>0 {counts[Int(label),default:0] += 1}
            selected=counts.max(by:{$0.value<$1.value})?.key ?? 0
        }
        guard selected>0 else {throw fail("没有可用的主体遮罩。")}
        previous=values.map{$0==UInt8(selected) ? 1:0}; previousWidth=w
        let mask=try observation.generateScaledMaskForImage(forInstances:IndexSet(integer:selected),from:handler)
        return CIImage(cvPixelBuffer:mask)
    }
}

final class Pipeline {
    let config: AIConfig
    let context=CIContext(options:[.cacheIntermediates:false])
    lazy var subject=SubjectMask(context:context)
    let colorSpace=CGColorSpace(name:CGColorSpace.sRGB)!
    var lastMask: CGImage?
    var sampledKey: RGB?
    var allowEmptySubject=false
    init(config: AIConfig) {self.config=config}
    func passthrough(_ image:CIImage) throws -> CGImage {
        let extent=image.extent.integral,w=Int(extent.width),h=Int(extent.height)
        var rgba=[UInt8](repeating:0,count:w*h*4)
        context.render(image.unpremultiplyingAlpha(),toBitmap:&rgba,rowBytes:w*4,bounds:extent,format:.RGBA8,colorSpace:colorSpace)
        guard let provider=CGDataProvider(data:Data(rgba) as CFData),
              let result=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:colorSpace,
                bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
        else {throw fail("无法读取原画面")}
        let alpha=stride(from:3,to:rgba.count,by:4).map{rgba[$0]}
        lastMask=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGBitmapInfo(rawValue:0),provider:CGDataProvider(data:Data(alpha) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
        return result
    }
    func process(_ image:CIImage) throws -> CGImage {
        let extent=image.extent.integral
        let w=Int(extent.width),h=Int(extent.height)
        guard w>0,h>0, let original=context.createCGImage(image,from:extent) else {throw fail("无法解码视频帧")}
        var rgba=[UInt8](repeating:0,count:w*h*4)
        // CGContext gives top-left row order for the CGImage raster, matching UI annotations.
        guard let cg=CGContext(data:&rgba,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                               space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {throw fail("无法创建帧缓存")}
        cg.draw(original,in:CGRect(x:0,y:0,width:w,height:h))
        // Restore straight colors before keying an already transparent source.
        for i in stride(from:0,to:rgba.count,by:4) where rgba[i+3]>0 && rgba[i+3]<255 {
            for channel in 0..<3 {rgba[i+channel]=UInt8(min(255,Int(rgba[i+channel])*255/Int(rgba[i+3])))}
        }
        var activeConfig=config
        if config.autoKey {
            if sampledKey == nil {
                var samples=[RGB]()
                for y in stride(from:0,to:h,by:8) {
                    for x in stride(from:0,to:w,by:8) where x<w/10 || x>w*9/10 || y<h/10 || y>h*9/10 {
                        let i=(y*w+x)*4
                        samples.append(RGB(r:Float(rgba[i])/255,g:Float(rgba[i+1])/255,b:Float(rgba[i+2])/255))
                    }
                }
                guard let key=Matte.estimateKey(samples) else {throw fail("画面边缘没有足够绿幕可供采样。请关闭自动采样并手动选择绿幕颜色。")}
                sampledKey=key
            }
            activeConfig.key=sampledKey!
        }
        var maskBytes=[UInt8](repeating:0,count:w*h)
        var edgeBytes=[UInt8](repeating:0,count:w*h)
        if config.enabled {
            let maskImage=try subject.infer(original,config:config,allowEmpty:allowEmptySubject)
            let core=config.erosion>0 ? maskImage.applyingFilter("CIMorphologyMinimum",parameters:[kCIInputRadiusKey:config.erosion]):maskImage
            func raster(_ image:CIImage,_ bytes:inout [UInt8]) throws {
                guard let cg=context.createCGImage(image,from:extent,format:.L8,colorSpace:CGColorSpaceCreateDeviceGray()),
                      let ctx=CGContext(data:&bytes,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,
                                        space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue)
                else {throw fail("无法读取 AI 遮罩")}
                ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))
            }
            try raster(core,&maskBytes)
            try raster(maskImage,&edgeBytes)
        }
        let screenField=(config.adaptiveScreen ?? true) ? ScreenField(rgba:rgba,width:w,height:h,mask:edgeBytes,key:activeConfig.key,zones:config.zones):nil
        let effects=EffectReference(rgba:rgba,width:w,height:h,zones:config.zones,config:activeConfig,screen:screenField)
        let fadeProjection=BottomFade.Projection(angle:config.bottomFadeAngle ?? 0,aspect:Double(w)/Double(h))
        var displayMask=[UInt8](repeating:0,count:w*h)
        for y in 0..<h {
            for x in 0..<w {
                let index=y*w+x, i=index*4
                let zone=config.zones.last(where:{$0.kind != "grade" && $0.contains((Double(x)+0.5)/Double(w),(Double(y)+0.5)/Double(h))})
                let correction=zone?.kind
                let p=RGB(r:Float(rgba[i])/255,g:Float(rgba[i+1])/255,b:Float(rgba[i+2])/255)
                var pixelConfig=activeConfig
                if let screenField {pixelConfig.key=screenField.color(x:x,y:y)}
                let keyed=Matte.pixel(p,mask:Float(maskBytes[index])/255,edgeMask:Float(edgeBytes[index])/255,correction:correction,config:pixelConfig,foreground:effects.color(x:x,y:y,zone:zone?.id))
                let inGradeRegion=config.zones.contains{$0.kind=="grade" && $0.contains((Double(x)+0.5)/Double(w),(Double(y)+0.5)/Double(h))}
                let graded=GreenGrade.apply(keyed,correction:correction,config:config,inGradeRegion:inGradeRegion)
                let result=MattePixel(rgb:graded.rgb,a:graded.a*BottomFade.factor(position:fadeProjection.position(x:(Double(x)+0.5)/Double(w),y:(Double(y)+0.5)/Double(h)),config:config))
                // Store straight RGBA in CGImage; CoreImage handles premultiplication when rendering.
                rgba[i]=UInt8(Matte.clamp(result.rgb.r)*255)
                rgba[i+1]=UInt8(Matte.clamp(result.rgb.g)*255)
                rgba[i+2]=UInt8(Matte.clamp(result.rgb.b)*255)
                rgba[i+3]=UInt8(Matte.clamp(result.a)*Float(rgba[i+3]))
                displayMask[index]=rgba[i+3]
            }
        }
        let data=Data(rgba) as CFData
        guard let provider=CGDataProvider(data:data),
              let result=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                                 space:colorSpace,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),
                                 provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
        else {throw fail("无法生成透明帧")}
        if let maskProvider=CGDataProvider(data:Data(displayMask) as CFData) {
            lastMask=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:8,bytesPerRow:w,
                             space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGBitmapInfo(rawValue:0),
                             provider:maskProvider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
        }
        return result
    }
}

func png(_ image:CGImage,_ url:URL) throws {
    let rep=NSBitmapImageRep(cgImage:image)
    guard let data=rep.representation(using:.png,properties:[:]) else {throw fail("PNG 编码失败")}
    try data.write(to:url)
}

@main struct Worker {
    static func main() async {
        do {try await run()} catch {
            FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
            exit(1)
        }
    }
    static func run() async throws {
        let cancellation=WorkerCancellation()
        defer {withExtendedLifetime(cancellation) {}}
        let args=CommandLine.arguments
        guard args.count>=6 else {throw fail("Usage: AIWorker preview|export source config.json output seconds [ffmpeg]")}
        let mode=args[1], source=URL(fileURLWithPath:args[2]), configURL=URL(fileURLWithPath:args[3])
        let output=URL(fileURLWithPath:args[4]), seconds=Double(args[5]) ?? 0
        guard ["preview","export"].contains(mode), seconds.isFinite && seconds>=0 else {throw fail("处理参数无效")}
        let config=try JSONDecoder().decode(AIConfig.self,from:Data(contentsOf:configURL))
        try config.validate()
        let asset=AVURLAsset(url:source)
        guard let track=try await asset.loadTracks(withMediaType:.video).first else {throw fail("没有视频轨道")}
        let duration=try await asset.load(.duration).seconds
        let transform=try await track.load(.preferredTransform)
        let trackRange=try await track.load(.timeRange)
        let segments=try await track.load(.segments)
        let mediaStart=segments.filter{!$0.isEmpty}.map{$0.timeMapping.target.start}.min() ?? trackRange.start
        if mode == "preview" {
            let generator=AVAssetImageGenerator(asset:asset)
            generator.appliesPreferredTrackTransform=true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let offset=min(seconds,max(0,CMTimeSubtract(trackRange.end,mediaStart).seconds-0.001))
            let frame=try await generator.image(at:CMTimeAdd(mediaStart,CMTime(seconds:offset,preferredTimescale:60000)))
            var singleConfig=config;singleConfig.bottomFadeEnabled=false
            // Independent previews must never apply coordinates from a different frame.
            if abs(offset-(config.seedTime ?? 0))>0.001 {singleConfig.seedX=nil;singleConfig.seedY=nil}
            let single=Pipeline(config:singleConfig)
            single.allowEmptySubject=config.seedX != nil && offset < (config.seedTime ?? 0)
            let image=CIImage(cgImage:frame.image)
            let result=try Timeline.shouldKey(at:offset,config:config) ? single.process(image):single.passthrough(image)
            try png(result,output)
            if let mask=single.lastMask {try png(mask,output.appendingPathExtension("mask.png"))}
            report("frames=1");report("progress=end");return
        }
        let selected=try Timeline.range(config:config,duration:CMTimeSubtract(trackRange.end,mediaStart).seconds)
        let clipOrigin=CMTimeAdd(mediaStart,CMTime(value:Int64(((mode == "export" ? selected.start:0)*60000).rounded()),timescale:60000))
        let clipEnd=mode == "export" ? CMTimeAdd(mediaStart,CMTime(value:Int64((selected.end*60000).rounded()),timescale:60000)):trackRange.end
        let reader=try AVAssetReader(asset:asset)
        // Decode the original timeline; initialize tracking only at the selected reference frame.
        reader.timeRange=CMTimeRange(start:mediaStart,end:clipEnd)
        let frames=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        frames.alwaysCopiesSampleData=false
        reader.add(frames)
        guard reader.startReading() else {throw reader.error ?? fail("无法读取视频")}
        defer {reader.cancelReading()}
        var analysisConfig=config;analysisConfig.bottomFadeEnabled=false
        let pipeline=Pipeline(config:analysisConfig)
        let seedTime=config.seedTime ?? 0
        let seeded=config.bypassKeying != true && config.enabled && config.seedX != nil && config.seedY != nil && selected.end > (config.clipStart ?? 0) && selected.start < (config.clipEnd ?? Double.greatestFiniteMagnitude)
        if seeded && seedTime < selected.end {
            let generator=AVAssetImageGenerator(asset:asset)
            generator.appliesPreferredTrackTransform=true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let reference=try await generator.image(at:CMTimeAdd(mediaStart,CMTime(seconds:seedTime,preferredTimescale:60000)))
            _ = try pipeline.subject.infer(reference.image,config:analysisConfig)
        }
        let videoURL=output.deletingLastPathComponent().appendingPathComponent("video-"+UUID().uuidString+".mov")
        defer {try? FileManager.default.removeItem(at:videoURL)}
        var writer:AVAssetWriter?
        var input:AVAssetWriterInput?
        var adaptor:AVAssetWriterInputPixelBufferAdaptor?
        var count=0
        var origin:CMTime?
        var lastTime=CMTime.zero
        var lastResult:CGImage?
        func appendFrame(_ result:CGImage,at timestamp:CMTime) throws {
                    if writer == nil {
                        let w=try AVAssetWriter(outputURL:videoURL,fileType:.mov)
                        let i=AVAssetWriterInput(mediaType:.video,outputSettings:[
                            AVVideoCodecKey:(config.exportCodec == "hevc" ? AVVideoCodecType.hevcWithAlpha:AVVideoCodecType.proRes4444),
                            AVVideoWidthKey:result.width,AVVideoHeightKey:result.height,
                            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:kCVImageBufferTransferFunction_sRGB,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]])
                        i.expectsMediaDataInRealTime=false
                        let a=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:i,sourcePixelBufferAttributes:[
                            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
                            kCVPixelBufferWidthKey as String:result.width,kCVPixelBufferHeightKey as String:result.height,
                            kCVPixelBufferIOSurfacePropertiesKey as String:[:]])
                        guard w.canAdd(i) else {throw fail("系统不支持所选透明视频编码，请选择 ProRes 4444")}
                        w.add(i)
                        guard w.startWriting() else {throw w.error ?? fail("无法开始编码")}
                        w.startSession(atSourceTime:.zero)
                        writer=w; input=i; adaptor=a
                    }
                    guard let writer,let input,let adaptor,let pool=adaptor.pixelBufferPool else {throw fail("编码缓存不可用")}
                    while !input.isReadyForMoreMediaData {
                        if writer.status == .failed {throw writer.error ?? fail("编码失败")}
                        Thread.sleep(forTimeInterval:0.005)
                    }
                    var target:CVPixelBuffer?
                    guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&target)==kCVReturnSuccess, let target else {throw fail("内存不足")}
                    guard let data=result.dataProvider?.data,let bytes=CFDataGetBytePtr(data) else {throw fail("透明帧数据缺失")}
                    CVPixelBufferLockBaseAddress(target,[])
                    let dest=CVPixelBufferGetBaseAddress(target)!.assumingMemoryBound(to:UInt8.self)
                    let stride=CVPixelBufferGetBytesPerRow(target)
                    let fadeProjection=BottomFade.Projection(angle:config.bottomFadeAngle ?? 0,aspect:Double(result.width)/Double(result.height))
                    for y in 0..<result.height {
                        for x in 0..<result.width {
                            let src=y*result.bytesPerRow+x*4, dst=y*stride+x*4
                            let alpha=UInt8(Float(bytes[src+3])*BottomFade.factor(position:fadeProjection.position(x:(Double(x)+0.5)/Double(result.width),y:(Double(y)+0.5)/Double(result.height)),config:config,time:selected.start+timestamp.seconds))
                            let scale:Float=(config.exportAlphaMode ?? "premultiplied")=="premultiplied" ? Float(alpha)/255:1
                            // Bake the associated RGB expected by the tested Jianying import path.
                            dest[dst]=UInt8((Float(bytes[src+2])*scale).rounded())
                            dest[dst+1]=UInt8((Float(bytes[src+1])*scale).rounded())
                            dest[dst+2]=UInt8((Float(bytes[src])*scale).rounded());dest[dst+3]=alpha
                        }
                    }
                    CVPixelBufferUnlockBaseAddress(target,[])
                    CVBufferSetAttachment(target,kCVImageBufferCGColorSpaceKey,pipeline.colorSpace,.shouldPropagate)
                    CVBufferSetAttachment(target,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,.shouldPropagate)
                    CVBufferSetAttachment(target,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_sRGB,.shouldPropagate)
                    CVBufferSetAttachment(target,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,.shouldPropagate)
                    CVBufferSetAttachment(target,kCVImageBufferAlphaChannelModeKey,kCVImageBufferAlphaChannelMode_StraightAlpha,.shouldPropagate)
                    guard adaptor.append(target,withPresentationTime:timestamp) else {throw writer.error ?? fail("写入帧失败")}
        }
        var pending:CGImage?
        var outputIndex:Int64=0
        func appendUntil(_ end:CMTime) throws {
            guard let fps=config.exportFPS,let pending else {return}
            while outputIndex < Timeline.frameCount(seconds:selected.end-selected.start,fps:fps) && CMTime(value:outputIndex,timescale:Int32(fps)) < end {
                try appendFrame(pending,at:CMTime(value:outputIndex,timescale:Int32(fps)))
                outputIndex += 1
            }
        }
        while let sample=frames.copyNextSampleBuffer() {
            try autoreleasepool {
                guard let buffer=CMSampleBufferGetImageBuffer(sample) else {throw fail("视频帧缺失")}
                let raw=CIImage(cvPixelBuffer:buffer).transformed(by:transform)
                let image=raw.transformed(by:CGAffineTransform(translationX:-raw.extent.minX,y:-raw.extent.minY))
                let pts=CMSampleBufferGetPresentationTimeStamp(sample)
                if origin == nil {origin=clipOrigin}
                let relative=CMTimeSubtract(pts,origin!)
                let sourceTime=CMTimeSubtract(pts,mediaStart).seconds
                if seeded && sourceTime >= seedTime && sourceTime < (config.clipStart ?? 0),
                   let trackingFrame=pipeline.context.createCGImage(image,from:image.extent) {
                    _ = try pipeline.subject.infer(trackingFrame,config:analysisConfig)
                }
                let result:CGImage
                if Timeline.shouldKey(at:sourceTime,config:config) {
                    if seeded && sourceTime < seedTime {
                        // An independent earlier frame cannot use coordinates from a later reference.
                        // Do not mutate the reference pipeline's tracking history.
                        var automatic=analysisConfig
                        automatic.seedX=nil;automatic.seedY=nil;automatic.seedTime=nil
                        let earlier=Pipeline(config:automatic)
                        earlier.allowEmptySubject=true
                        result=try earlier.process(image)
                    } else {result=try pipeline.process(image)}
                } else {result=try pipeline.passthrough(image)}
                lastResult=result; count += 1; lastTime=relative
                report("out_time_us=\(Int64(max(0,relative.seconds)*1_000_000))")
                if mode == "export" && relative < .zero {pending=result}
                if mode == "export" && relative >= .zero {
                    if config.exportFPS != nil {
                        try appendUntil(relative)
                        pending=result
                    } else {try appendFrame(result,at:relative)}
                }
            }
            if mode == "preview" && lastTime.seconds>=min(seconds,max(0,duration-0.04)) {break}
        }
        if reader.status == .failed {throw reader.error ?? fail("视频读取中断")}
        guard count>0,let lastResult else {throw fail("视频没有可处理的帧")}
        if mode == "preview" {
            try png(lastResult,output)
            if let mask=pipeline.lastMask {try png(mask,output.appendingPathExtension("mask.png"))}
        } else {
            let sourceEnd=CMTimeSubtract(clipEnd,clipOrigin)
            try appendUntil(sourceEnd)
            guard let writer,let input else {throw fail("编码器未启动")}
            input.markAsFinished()
            let end=config.exportFPS.map{CMTime(value:outputIndex,timescale:Int32($0))} ?? sourceEnd
            writer.endSession(atSourceTime:end)
            await writer.finishWriting()
            guard writer.status == .completed else {throw writer.error ?? fail("编码未完成")}
            if config.exportCodec == "hevc" {
                // Native passthrough preserves HEVC auxiliary-alpha sample descriptions.
                let composition=AVMutableComposition()
                let encoded=AVURLAsset(url:videoURL)
                guard let video=try await encoded.loadTracks(withMediaType:.video).first,
                      let target=composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)
                else {throw fail("无法封装 HEVC 透明视频")}
                try target.insertTimeRange(CMTimeRange(start:.zero,duration:end),of:video,at:.zero)
                let start=origin ?? .zero
                let wanted=CMTimeRange(start:start,duration:end)
                for audio in try await asset.loadTracks(withMediaType:.audio) {
                    let range=CMTimeRangeGetIntersection(try await audio.load(.timeRange),otherRange:wanted)
                    if range.duration.seconds>0,
                       let dest=composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid) {
                        try dest.insertTimeRange(range,of:audio,at:CMTimeSubtract(range.start,start))
                    }
                }
                guard let mux=AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetPassthrough) else {throw fail("无法创建 HEVC 透明封装器")}
                mux.outputURL=output; mux.outputFileType = .mov
                mux.timeRange=CMTimeRange(start:.zero,duration:end)
                await mux.export()
                guard mux.status == .completed else {throw mux.error ?? fail("HEVC 透明封装失败")}
            } else {
            guard args.count>=7 else {throw fail("缺少音频封装程序")}
            let process=Process()
            process.executableURL=URL(fileURLWithPath:args[6])
            process.arguments=["-hide_banner","-loglevel","error","-copyts","-i",videoURL.path,
                               "-itsoffset",String(-(origin?.seconds ?? 0)),"-i",source.path,
                               "-map","0:v:0","-map","1:a?","-c:v","copy","-c:a","pcm_s16le",
                               "-af","atrim=start=0","-t",String(end.seconds),"-avoid_negative_ts","disabled","-y",output.path]
            process.standardOutput=FileHandle.nullDevice
            process.standardError=FileHandle.standardError
            try cancellation.launch(process); process.waitUntilExit()
            guard process.terminationStatus==0 else {throw fail("音频封装失败")}
            }
        }
        report("frames=\(count)")
        report("progress=end")
    }
}


// Dispatch-source signal handling keeps Process operations out of an async signal handler.
final class WorkerCancellation: @unchecked Sendable {
    private let lock=NSLock()
    private var child:Process?
    private var source:DispatchSourceSignal?
    init() {
        signal(SIGTERM,SIG_IGN)
        let source=DispatchSource.makeSignalSource(signal:SIGTERM,queue:DispatchQueue.global())
        source.setEventHandler { [weak self] in
            guard let self else {exit(130)}
            self.lock.lock()
            if let process=self.child,process.isRunning {
                process.terminate()
                self.lock.unlock()
                for _ in 0..<40 {
                    if !process.isRunning {break}
                    Thread.sleep(forTimeInterval:0.05)
                }
                if process.isRunning {kill(process.processIdentifier,SIGKILL)}
                process.waitUntilExit()
            } else {self.lock.unlock()}
            exit(130)
        }
        self.source=source;source.resume()
    }
    func launch(_ process:Process) throws {
        lock.lock();defer{lock.unlock()}
        // FFmpeg installs its own SIGTERM handler on startup.
        child=process
        try process.run()
    }
}
