import Foundation

struct RGB: Codable, Equatable {
    var r: Float
    var g: Float
    var b: Float
}
struct Zone: Codable, Identifiable, Equatable {
    var id = UUID()
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var kind: String
    func contains(_ px: Double, _ py: Double) -> Bool {
        px >= x && px <= x + width && py >= y && py <= y + height
    }
}
struct AIConfig: Codable, Equatable {
    var bypassKeying: Bool?
    var exportStart: Double?
    var exportEnd: Double?
    var clipStart: Double?
    var clipEnd: Double?
    var fadeTimed: Bool?
    var fadeTimeStart: Double?
    var fadeTimeEnd: Double?
    var fadeInDuration: Double?
    var fadeOutDuration: Double?
    var exportCodec: String?
    var exportFPS: Int?
    var exportAlphaMode: String?
    var bottomFadeEnabled: Bool?
    var bottomFadeStart: Double?
    var bottomFadeEnd: Double?
    var bottomFadeAngle: Double?
    var enabled = true
    var autoKey = true
    var adaptiveScreen: Bool?
    var greenGradeEnabled: Bool?
    var greenGradeAmount: Float?
    var greenGradeRange: Float?
    var greenGradeScope: String?
    var key = RGB(r: 0.16, g: 0.56, b: 0.28)
    var similarity: Float = 0.10
    var softness: Float = 0.06
    var protection: Float = 1
    var erosion = 3
    var recovery: Float = 1
    var seedX: Double?
    var seedY: Double?
    var seedTime: Double?
    var zones: [Zone] = []
    func validate() throws {
        let times=[seedTime,exportStart,exportEnd,clipStart,clipEnd,fadeTimeStart,fadeTimeEnd,fadeInDuration,fadeOutDuration].compactMap{$0}
        guard times.allSatisfy({$0.isFinite && $0>=0}),
              exportEnd == nil || exportEnd! > (exportStart ?? 0),
              clipEnd == nil || clipEnd! > (clipStart ?? 0),
              fadeTimeEnd == nil || fadeTimeEnd! > (fadeTimeStart ?? 0)
        else {throw NSError(domain:"时间轴",code:1,userInfo:[NSLocalizedDescriptionKey:"时间范围无效，结束时间必须晚于开始时间"])}
        guard ["prores","hevc"].contains(exportCodec ?? "prores"), exportFPS == nil || [25,30].contains(exportFPS!) else {throw NSError(domain:"配置",code:4,userInfo:[NSLocalizedDescriptionKey:"导出编码或帧率无效"])}
        guard ["premultiplied","straight"].contains(exportAlphaMode ?? "premultiplied") else {throw NSError(domain:"配置",code:5,userInfo:[NSLocalizedDescriptionKey:"透明合成模式无效"])}
        let start=bottomFadeStart ?? 0.7, end=bottomFadeEnd ?? 1
        guard (bottomFadeAngle ?? 0).isFinite, (-180...180).contains(bottomFadeAngle ?? 0), start.isFinite, end.isFinite, start >= 0, end <= 1, end-start >= 0.001 else {
            throw NSError(domain:"配置",code:3,userInfo:[NSLocalizedDescriptionKey:"渐隐范围无效。"])
        }
        guard (greenGradeAmount ?? 0.65).isFinite, (0...1).contains(greenGradeAmount ?? 0.65),
              (greenGradeRange ?? 45).isFinite, (10...90).contains(greenGradeRange ?? 45),
              ["all","translucent","effects","regions"].contains(greenGradeScope ?? "all")
        else {throw NSError(domain:"配置",code:2,userInfo:[NSLocalizedDescriptionKey:"绿色去饱和参数无效。"])}
        let values = [key.r, key.g, key.b, similarity, softness, protection, recovery]
        guard values.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
              softness > 0, erosion >= 0 && erosion <= 20,
              (seedX == nil) == (seedY == nil),
              [seedX, seedY].compactMap({$0}).allSatisfy({$0.isFinite && $0 >= 0 && $0 <= 1}),
              zones.allSatisfy({ z in
                  [z.x,z.y,z.width,z.height].allSatisfy({$0.isFinite && $0 >= 0 && $0 <= 1}) &&
                  z.x + z.width <= 1.00001 && z.y + z.height <= 1.00001 &&
                  ["protect","effect","erase","grade"].contains(z.kind)
              }) else { throw NSError(domain:"配置",code:1,userInfo:[NSLocalizedDescriptionKey:"抠像配置无效。"]) }
    }
}
struct MattePixel {
    var rgb: RGB
    var a: Float
}
enum Matte {
    static func estimateKey(_ samples:[RGB])->RGB? {
        let green=samples.filter{$0.g-max($0.r,$0.b)>0.08 && $0.g>0.15}
        guard green.count>=16 else {return nil}
        let excess=green.map{$0.g-max($0.r,$0.b)}.sorted()
        let cutoff=excess[green.count*3/4]*0.9
        let screen=green.filter{$0.g-max($0.r,$0.b)>=cutoff}
        let middle=screen.count/2
        return RGB(r:screen.map{$0.r}.sorted()[middle],g:screen.map{$0.g}.sorted()[middle],b:screen.map{$0.b}.sorted()[middle])
    }
    static func clamp(_ v: Float) -> Float { min(1, max(0, v)) }
    static func smooth(_ lo: Float, _ hi: Float, _ value: Float) -> Float {
        let t = clamp((value-lo)/max(0.0001,hi-lo))
        return t*t*(3-2*t)
    }
    static func pixel(_ p: RGB, mask: Float, edgeMask: Float = 0, correction: String?, config c: AIConfig, foreground: RGB? = nil) -> MattePixel {
        if correction == "erase" { return MattePixel(rgb:RGB(r:0,g:0,b:0),a:0) }
        let protected: Float = correction == "protect" ? 1 :
            (correction == "effect" || !c.enabled ? 0 : smooth(0.85,0.98,mask)*c.protection)
        if protected >= 0.999 { return MattePixel(rgb:p,a:1) }
        // A distance to a dark screen also includes unrelated dark blue/gray pixels.
        // Require screen chroma before automatic removal. Explicit effect regions
        // still use foreground reconstruction for colored smoke and light.
        let keyChannels=[c.key.r,c.key.g,c.key.b]
        let sourceChannels=[p.r,p.g,p.b]
        let dominant=keyChannels.indices.max(by:{keyChannels[$0]<keyChannels[$1]})!
        let others=keyChannels.indices.filter{$0 != dominant}
        let keyChroma=keyChannels[dominant]-max(keyChannels[others[0]],keyChannels[others[1]])
        let sourceChroma=sourceChannels[dominant]-max(sourceChannels[others[0]],sourceChannels[others[1]])
        let screenWeight:Float = correction == "effect" || keyChroma < 0.04 ? 1 : smooth(0,0.025,sourceChroma)
        if screenWeight == 0 { return MattePixel(rgb:p,a:1) }
        let dr=p.r-c.key.r, dg=p.g-c.key.g, db=p.b-c.key.b
        let distance = sqrt((dr*dr+dg*dg+db*db)/3)
        let chroma = smooth(c.similarity, c.similarity+c.softness,distance)
        let bgExcess = max(0.04,c.key.g-max(c.key.r,c.key.b))
        let excess = max(0,p.g-max(p.r,p.b))
        var effectAlpha = clamp(1-excess/bgExcess)
        if correction == "effect",let foreground {
            let fr=foreground.r-c.key.r,fg=foreground.g-c.key.g,fb=foreground.b-c.key.b
            let norm=fr*fr+fg*fg+fb*fb
            if norm>0.001 {
                effectAlpha=clamp((dr*fr+dg*fg+db*fb)/norm)
                // A feasible alpha avoids clipping reconstructed RGB at sharp warm/cool edges.
                func bound(_ value:Float,_ bg:Float)->Float {
                    value>=bg ? (value-bg)/max(0.001,1-bg):(bg-value)/max(0.001,bg)
                }
                effectAlpha=max(effectAlpha,max(bound(p.r,c.key.r),max(bound(p.g,c.key.g),bound(p.b,c.key.b))))
            }
        }
        // Chroma rejects screen noise; green-excess recovers mixed smoke/light coverage.
        let screenConfidence = correction == "effect" ? smooth(0.002,0.012,distance):chroma
        let keyedAlpha = screenConfidence*((1-c.recovery)+c.recovery*effectAlpha)
        let a0 = 1-screenWeight*(1-keyedAlpha)
        let contour:Float = c.enabled && correction != "effect" ? smooth(0.4,0.95,edgeMask)*c.protection : 0
        let a = max(protected, max(contour,a0))
        if a < 0.008 { return MattePixel(rgb:RGB(r:0,g:0,b:0),a:0) }
        let unmix = c.recovery*(1-protected)*screenWeight
        // Feathering controls coverage, not the divisor used to recover foreground color.
        // Dividing by the feathered alpha amplifies screen noise into bright/magenta rims.
        let colorAlpha = max(a, effectAlpha)
        func channel(_ value:Float,_ bg:Float)->Float {
            let restored=clamp((value-(1-colorAlpha)*bg)/max(0.008,colorAlpha))
            return value*(1-unmix)+restored*unmix
        }
        return MattePixel(rgb:RGB(r:channel(p.r,c.key.r),g:channel(p.g,c.key.g),b:channel(p.b,c.key.b)),a:a)
    }
}


/// Post-key color grading: independent of background estimation, AI masks and alpha.
enum GreenGrade {
    static func apply(_ pixel:MattePixel,correction:String?,config c:AIConfig,inGradeRegion:Bool = false)->MattePixel {
        guard c.greenGradeEnabled == true,pixel.a>0 else {return pixel}
        let scope=c.greenGradeScope ?? "all"
        if scope=="regions" && !inGradeRegion {return pixel}
        if scope=="effects" && correction != "effect" {return pixel}
        if scope=="translucent" && pixel.a>=0.999 {return pixel}
        let p=pixel.rgb,hi=max(p.r,max(p.g,p.b)),lo=min(p.r,min(p.g,p.b)),delta=hi-lo
        guard delta>0.00001 else {return pixel}
        var hue:Float
        if hi==p.r {hue=60*((p.g-p.b)/delta).truncatingRemainder(dividingBy:6)}
        else if hi==p.g {hue=60*((p.b-p.r)/delta+2)}
        else {hue=60*((p.r-p.g)/delta+4)}
        if hue<0 {hue += 360}
        let distance=min(abs(hue-120),360-abs(hue-120))
        let width=c.greenGradeRange ?? 45
        let selection=1-Matte.smooth(width,width+15,distance)
        let amount=selection*(c.greenGradeAmount ?? 0.65)
        guard amount>0 else {return pixel}
        let gray=0.2126*p.r+0.7152*p.g+0.0722*p.b
        return MattePixel(rgb:RGB(r:p.r+(gray-p.r)*amount,g:p.g+(gray-p.g)*amount,b:p.b+(gray-p.b)*amount),a:pixel.a)
    }
}

/// Aspect-correct, clockwise rotation of a linear fade; zero preserves legacy vertical fades.
enum BottomFade {
    static func gradientEndpoints(angle:Double,aspect:Double)->(CGPoint,CGPoint) {
        let radians=angle * .pi / 180,nx = -sin(radians),ny=cos(radians)
        let radius=(abs(nx)*aspect+abs(ny))/2
        return (CGPoint(x:0.5-nx*radius/aspect,y:0.5-ny*radius),CGPoint(x:0.5+nx*radius/aspect,y:0.5+ny*radius))
    }
    static func gradientSamples(config:AIConfig,time:Double)->[(position:Double,alpha:Float)] {
        let start=config.bottomFadeStart ?? 0.7,end=config.bottomFadeEnd ?? 1
        var positions=[0.0]
        positions += (0...64).map {start+(end-start)*Double($0)/64}
        positions.append(1)
        return positions.map {($0,factor(position:$0,config:config,time:time))}
    }

    struct Projection {
        let dx:Double
        let dy:Double
        init(angle:Double,aspect:Double) {
            let radians=angle * .pi / 180
            let nx = -sin(radians), ny=cos(radians)
            let extent=max(0.000001,abs(nx)*aspect+abs(ny))
            dx=nx*aspect/extent;dy=ny/extent
        }
        func position(x:Double,y:Double)->Double {0.5+dx*(x-0.5)+dy*(y-0.5)}
        // Intersection of the range line with the actual video rectangle.
        func segment(value:Double,width:Double,height:Double)->(CGPoint,CGPoint) {
            var points:[CGPoint]=[]
            func append(_ x:Double,_ y:Double) {
                if x >= -1e-8 && x <= 1+1e-8 && y >= -1e-8 && y <= 1+1e-8 {
                    let p=CGPoint(x:min(1,max(0,x))*width,y:min(1,max(0,y))*height)
                    if !points.contains(where:{hypot($0.x-p.x,$0.y-p.y)<0.0001}) {points.append(p)}
                }
            }
            if abs(dy)>1e-8 {for x in [0.0,1.0] {append(x,0.5+(value-0.5-dx*(x-0.5))/dy)}}
            if abs(dx)>1e-8 {for y in [0.0,1.0] {append(0.5+(value-0.5-dy*(y-0.5))/dx,y)}}
            let fallback=CGPoint(x:width/2,y:height/2)
            return (points.first ?? fallback,points.last ?? fallback)
        }
    }
    static func factor(y:Double,config:AIConfig,time:Double=0)->Float {
        factor(position:y,config:config,time:time)
    }
    static func factor(position:Double,config:AIConfig,time:Double=0)->Float {
        guard config.bottomFadeEnabled == true else {return 1}
        let start=config.bottomFadeStart ?? 0.7, end=config.bottomFadeEnd ?? 1
        let t=min(1,max(0,(position-start)/max(0.001,end-start)))
        return 1-Float(t*t*(3-2*t))*Timeline.fadeStrength(at:time,config:config)
    }
    static func apply(_ pixel:MattePixel,y:Double,config:AIConfig)->MattePixel {
        MattePixel(rgb:pixel.rgb,a:pixel.a*factor(y:y,config:config))
    }
}

/// All times are seconds relative to the first video frame, not the exported clip.
enum Timeline {
    static func shouldKey(at time:Double,config:AIConfig)->Bool {
        config.bypassKeying != true && time >= (config.clipStart ?? 0) && time < (config.clipEnd ?? .greatestFiniteMagnitude)
    }
    static func frameCount(seconds:Double,fps:Int)->Int64 {Int64(max(1,ceil(seconds*Double(fps)-1e-7)))}
    static func range(config:AIConfig,duration:Double)throws->(start:Double,end:Double) {
        try config.validate()
        let start=config.exportStart ?? 0,end=min(duration,config.exportEnd ?? duration)
        guard duration.isFinite,start<end else {throw NSError(domain:"时间轴",code:2,userInfo:[NSLocalizedDescriptionKey:"导出范围不在视频时长内"])}
        return (start,end)
    }
    static func fadeStrength(at time:Double,config:AIConfig)->Float {
        guard config.fadeTimed == true else {return 1}
        let start=config.fadeTimeStart ?? 0,end=config.fadeTimeEnd ?? Double.greatestFiniteMagnitude
        guard time>=start,time<end else {return 0}
        var fadeIn=config.fadeInDuration ?? 0.5,fadeOut=config.fadeOutDuration ?? 0.5
        let span=end-start,total=fadeIn+fadeOut
        if total>span {let scale=span/total;fadeIn *= scale;fadeOut *= scale}
        func smooth(_ x:Double)->Double {let t=min(1,max(0,x));return t*t*(3-2*t)}
        let entering=fadeIn>0 ? smooth((time-start)/fadeIn):1
        let leaving=fadeOut>0 ? smooth((end-time)/fadeOut):1
        return Float(min(entering,leaving))
    }
}
