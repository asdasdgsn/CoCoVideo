import Foundation

/// A smooth background plate estimated only from unprotected, screen-colored pixels.
/// It changes the subtraction color, never erodes the product or its light effects.
struct ScreenField {
    private let step=48
    private var cols:Int
    private var rows:Int
    private var colors:[RGB]
    init(rgba:[UInt8],width:Int,height:Int,mask:[UInt8],key:RGB,zones:[Zone] = []) {
        cols=max(1,(width+47)/48);rows=max(1,(height+47)/48)
        colors=Array(repeating:key,count:cols*rows)
        var candidates=[[RGB]](repeating:[],count:cols*rows)
        let channels=[key.r,key.g,key.b]
        let dominant=channels.indices.max(by:{channels[$0]<channels[$1]})!
        let others=channels.indices.filter{$0 != dominant}
        let kd=max(0.08,channels[dominant])
        for y in stride(from:0,to:height,by:3) {
            for x in stride(from:0,to:width,by:3) {
                let index=y*width+x
                guard mask[index]<26 else {continue}
                // Explicit effect/subject corrections are never observations of the screen.
                if let zone=zones.last(where:{$0.kind != "grade" && $0.contains(Double(x)/Double(width),Double(y)/Double(height))}),
                   zone.kind=="effect" || zone.kind=="protect" {continue}
                let i=index*4,p=[Float(rgba[i])/255,Float(rgba[i+1])/255,Float(rgba[i+2])/255]
                let d=p[dominant]
                guard d>0.12,d-max(p[others[0]],p[others[1]])>0.06,
                      abs(p[others[0]]/d-channels[others[0]]/kd)<0.18,
                      abs(p[others[1]]/d-channels[others[1]]/kd)<0.18 else {continue}
                candidates[(y/48)*cols+x/48].append(RGB(r:p[0],g:p[1],b:p[2]))
            }
        }
        var valid=[Int]()
        for i in candidates.indices where candidates[i].count>=12 {
            let samples=candidates[i],mid=samples.count/2
            colors[i]=RGB(r:samples.map{$0.r}.sorted()[mid],g:samples.map{$0.g}.sorted()[mid],b:samples.map{$0.b}.sorted()[mid])
            valid.append(i)
        }
        guard !valid.isEmpty else {return}
        // Fill masked tiles from nearby real background observations, not from the foreground.
        for i in candidates.indices where candidates[i].count<12 {
            let x=i%cols,y=i/cols
            let nearest=valid.sorted {
                let ax=$0%cols-x,ay=$0/cols-y,bx=$1%cols-x,by=$1/cols-y
                return ax*ax+ay*ay < bx*bx+by*by
            }.prefix(4)
            var r:Float=0,g:Float=0,b:Float=0,total:Float=0
            for j in nearest {
                let dx=j%cols-x,dy=j/cols-y,weight=1/Float(max(1,dx*dx+dy*dy))
                r += colors[j].r*weight;g += colors[j].g*weight;b += colors[j].b*weight;total += weight
            }
            colors[i]=RGB(r:r/total,g:g/total,b:b/total)
        }
    }
    func color(x:Int,y:Int)->RGB {
        let gx=max(0,min(Float(cols-1),Float(x)/Float(step)-0.5))
        let gy=max(0,min(Float(rows-1),Float(y)/Float(step)-0.5))
        let x0=Int(gx),y0=Int(gy),x1=min(cols-1,x0+1),y1=min(rows-1,y0+1)
        let tx=gx-Float(x0),ty=gy-Float(y0)
        func blend(_ a:RGB,_ b:RGB,_ t:Float)->RGB {
            RGB(r:a.r+(b.r-a.r)*t,g:a.g+(b.g-a.g)*t,b:a.b+(b.b-a.b)*t)
        }
        return blend(blend(colors[y0*cols+x0],colors[y0*cols+x1],tx),
                     blend(colors[y1*cols+x0],colors[y1*cols+x1],tx),ty)
    }
}
