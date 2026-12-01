import Foundation

/// Estimate an effect's foreground hue from its dense interior, separately for each user-marked region.
/// This is used only in effect regions, never in the protected body.
struct EffectReference {
    private let step=32
    private let cols:Int
    private let rows:Int
    private var fields:[UUID:[RGB]]=[:]
    init(rgba:[UInt8],width:Int,height:Int,zones:[Zone],config:AIConfig,screen:ScreenField?) {
        cols=max(1,(width+31)/32);rows=max(1,(height+31)/32)
        for zone in zones where zone.kind=="effect" {
            var sums=Array(repeating:RGB(r:0,g:0,b:0),count:cols*rows)
            var weights=[Float](repeating:0,count:cols*rows)
            let x0=max(0,Int(zone.x*Double(width))),x1=min(width,Int((zone.x+zone.width)*Double(width)))
            let y0=max(0,Int(zone.y*Double(height))),y1=min(height,Int((zone.y+zone.height)*Double(height)))
            for y in stride(from:y0,to:y1,by:4) {for x in stride(from:x0,to:x1,by:4) {
                guard zones.last(where:{$0.kind != "grade" && $0.contains(Double(x)/Double(width),Double(y)/Double(height))})?.id == zone.id else {continue}
                let i=(y*width+x)*4,p=RGB(r:Float(rgba[i])/255,g:Float(rgba[i+1])/255,b:Float(rgba[i+2])/255)
                var c=config;if let screen {c.key=screen.color(x:x,y:y)}
                let result=Matte.pixel(p,mask:0,correction:"effect",config:c)
                guard result.a>0.85,max(result.rgb.r,max(result.rgb.g,result.rgb.b))>0.6 else {continue}
                let tile=(y/32)*cols+x/32,w=pow(result.a,8)
                sums[tile].r += result.rgb.r*w;sums[tile].g += result.rgb.g*w;sums[tile].b += result.rgb.b*w;weights[tile] += w
            }}
            let valid=weights.indices.filter{weights[$0]>1}
            guard !valid.isEmpty else {continue}
            var colors=sums
            for i in valid {colors[i]=RGB(r:sums[i].r/weights[i],g:sums[i].g/weights[i],b:sums[i].b/weights[i])}
            for i in weights.indices where weights[i]<=1 {
                let x=i%cols,y=i/cols
                let j=valid.min {
                    let ax=$0%cols-x,ay=$0/cols-y,bx=$1%cols-x,by=$1/cols-y
                    return ax*ax+ay*ay < bx*bx+by*by
                }!
                colors[i]=colors[j]
            }
            fields[zone.id]=colors
        }
    }
    func color(x:Int,y:Int,zone:UUID?)->RGB? {
        guard let zone,let colors=fields[zone] else {return nil}
        let gx=max(0,min(Float(cols-1),Float(x)/Float(step)-0.5))
        let gy=max(0,min(Float(rows-1),Float(y)/Float(step)-0.5))
        let x0=Int(gx),y0=Int(gy),x1=min(cols-1,x0+1),y1=min(rows-1,y0+1)
        func blend(_ a:RGB,_ b:RGB,_ t:Float)->RGB {RGB(r:a.r+(b.r-a.r)*t,g:a.g+(b.g-a.g)*t,b:a.b+(b.b-a.b)*t)}
        return blend(blend(colors[y0*cols+x0],colors[y0*cols+x1],gx-Float(x0)),
                     blend(colors[y1*cols+x0],colors[y1*cols+x1],gx-Float(x0)),gy-Float(y0))
    }
}
