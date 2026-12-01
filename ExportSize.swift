import Foundation

enum ExportSize {
    struct Estimate:Equatable {
        let lower:Double
        let upper:Double
        var label:String {
            let unit=upper>=1_000_000_000 ? "GB":"MB"
            let scale=unit=="GB" ? 1_000_000_000.0:1_000_000.0
            return String(format:"约 %.1f–%.1f %@",lower/scale,upper/scale,unit)
        }
    }
    // Planning range, not a codec guarantee. Alpha complexity and both engines'
    // encoder decisions can produce results outside the range. No inference is run.
    static func estimate(width:Double,height:Double,seconds:Double,fps:Int,codec:String,audioBitsPerSecond:Double)->Estimate? {
        guard [width,height,seconds,audioBitsPerSecond].allSatisfy({$0.isFinite}),width>0,height>0,seconds>0,audioBitsPerSecond>=0,[25,30].contains(fps),["prores","hevc"].contains(codec) else {return nil}
        let frames=ceil(seconds*Double(fps)-1e-7),pixels=width*height*frames
        let bitsPerPixel=codec=="hevc" ? (0.15,1.5):(3.0,8.0)
        let audio=audioBitsPerSecond*(frames/Double(fps))/8
        let lower=(pixels*bitsPerPixel.0/8+audio+32768)*1.03
        let upper=(pixels*bitsPerPixel.1/8+audio+32768)*1.03
        guard lower.isFinite,upper.isFinite else {return nil}
        return Estimate(lower:lower,upper:upper)
    }
}

extension ExportSize {
    // Actual encoded samples include alpha, codec overhead and audio.
    static func sampled(bytes:[Double],durations:[Double],seconds:Double)->Estimate? {
        guard !bytes.isEmpty,bytes.count==durations.count,seconds.isFinite,seconds>0,
              zip(bytes,durations).allSatisfy({$0.isFinite && $0>0 && $1.isFinite && $1>0}) else {return nil}
        let rates=zip(bytes,durations).map{$0/$1}
        let mean=bytes.reduce(0,+)/durations.reduce(0,+)
        // Report observed variability, with a minimum allowance for unsampled frames.
        let spread=max(0.1,(rates.max()!-rates.min()!)/(2*mean))
        return Estimate(lower:mean*seconds*max(0.1,1-spread),upper:mean*seconds*(1+spread))
    }
    static func sampleRanges(start:Double,end:Double,fps:Int)->[(Double,Double)] {
        let span=end-start
        guard span>0,[25,30].contains(fps) else {return []}
        if span<=1.2 {return [(start,end)]}
        let length=Double(max(1,Int(Double(fps)*0.4)))/Double(fps)
        return [0.0,0.5,1.0].map{ let s=start+(span-length)*$0;return (s,s+length) }
    }
}
