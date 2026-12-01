import AppKit
import AVFoundation

/// One in-flight decode; intermediate pointer positions are replaced, never queued.
@MainActor final class ScrubDecoder {
    private var generator:AVAssetImageGenerator?
    private var task:Task<Void,Never>?
    private var pending:Double?
    private var epoch=0
    private var start=0.0
    private var length=0.0
    private let cache=NSCache<NSNumber,NSImage>()
    private var deliver:((NSImage)->Void)?
    private(set) var decodedCount=0
    private(set) var cacheHits=0
    init() {cache.totalCostLimit=48*1024*1024;cache.countLimit=120}
    func configure(url:URL,start:Double,duration:Double,deliver:@escaping(NSImage)->Void) {
        reset();self.start=start;length=duration;self.deliver=deliver
        let gen=AVAssetImageGenerator(asset:AVURLAsset(url:url))
        gen.appliesPreferredTrackTransform=true
        gen.maximumSize=CGSize(width:640,height:640)
        gen.requestedTimeToleranceBefore=CMTime(seconds:1.0/60,preferredTimescale:60000)
        gen.requestedTimeToleranceAfter=CMTime(seconds:1.0/60,preferredTimescale:60000)
        generator=gen
    }
    func request(_ time:Double) {
        let t=min(max(0,length-0.001),max(0,time)),key=NSNumber(value:Int((t*30).rounded()))
        if let image=cache.object(forKey:key) {
            cacheHits += 1;pending=nil;epoch += 1;deliver?(image)
            return
        }
        pending=t
        guard task == nil,let gen=generator else {return}
        task=Task { [weak self] in
            guard let self else {return}
            while !Task.isCancelled,let time=self.pending {
                self.pending=nil
                let version=self.epoch
                do {
                    let result=try await gen.image(at:CMTime(seconds:self.start+time,preferredTimescale:60000))
                    guard !Task.isCancelled else {break}
                    let image=NSImage(cgImage:result.image,size:.zero)
                    self.decodedCount += 1
                    self.cache.setObject(image,forKey:NSNumber(value:Int((time*30).rounded())),cost:result.image.bytesPerRow*result.image.height)
                    // Deliver completed frames while newer requests coalesce; never starve
                    // continuous dragging, or flash an older decode after a cache hit.
                    if self.epoch==version {self.deliver?(image)}
                } catch {if Task.isCancelled {break}}
            }
            // A stopped session owns no new task; don't erase the next session's task.
            if !Task.isCancelled {self.task=nil}
        }
    }
    func stop() {
        epoch += 1;pending=nil;task?.cancel();task=nil;generator?.cancelAllCGImageGeneration()
    }
    func reset() {
        stop();generator=nil;cache.removeAllObjects();deliver=nil;decodedCount=0;cacheHits=0
    }
}
