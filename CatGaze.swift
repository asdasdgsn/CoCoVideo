import Foundation
import CoreImage

// Keep the source eye outlines and golden iris color; independently position centered pupils.
// Replacing the baked-in left-facing pupils allows symmetric 360-degree gaze.
final class CatGaze {
    private let lock=NSLock()
    private var offset=CGPoint.zero
    func set(_ value:CGPoint) {lock.lock();offset=value;lock.unlock()}
    func get()->CGPoint {lock.lock();defer{lock.unlock()};return offset}
    static let kernel=CIKernel(source:"""
        kernel vec4 gaze(sampler frame, vec2 direction, vec2 dimensions) {
            vec4 original=sample(frame,samplerCoord(frame));
            vec2 uv=destCoord()*vec2(854.0,480.0)/dimensions;
            vec2 left=(uv-vec2(195.0,146.0))/vec2(30.0,37.0);
            vec2 right=(uv-vec2(353.0,133.0))/vec2(40.0,39.0);
            bool first=length(left)<length(right);
            vec2 q=first ? left:right;
            float radius=length(q);
            if (radius>=1.0) return original;
            vec2 center=first ? vec2(195.0,146.0):vec2(353.0,133.0);
            vec2 size=first ? vec2(30.0,37.0):vec2(40.0,39.0);
            // Sample only the golden iris on the right, replacing the baked-in left-looking pupil.
            vec2 irisPoint=center+size*vec2(0.65,clamp(q.y*0.5,-0.35,0.35));
            vec4 iris=sample(frame,samplerTransform(frame,irisPoint*dimensions/vec2(854.0,480.0)));
            vec3 gold=iris.rgb*(1.0-0.18*pow(radius,3.0));
            vec2 pupilCenter=direction*vec2(0.38,0.31);
            vec2 pupil=(q-pupilCenter)/vec2(0.53,0.68);
            float pupilMask=1.0-smoothstep(0.94,1.03,length(pupil));
            vec3 dark=vec3(0.018,0.017,0.014)+0.018*max(0.0,pupil.y);
            vec3 rgb=mix(gold,dark,pupilMask);
            float highlight=1.0-smoothstep(0.07,0.12,length(q-pupilCenter-vec2(-0.13,0.23)));
            rgb=mix(rgb,vec3(0.98,0.98,0.94),highlight*pupilMask);
            float edge=1.0-smoothstep(0.94,1.0,radius);
            return vec4(mix(original.rgb,rgb*original.a,edge),original.a);
        }
        """)
    func render(_ image:CIImage)->CIImage {
        let point=get()
        guard let kernel=Self.kernel else {return image}
        return kernel.apply(extent:image.extent,roiCallback:{_,_ in image.extent},
                            arguments:[image,CIVector(x:point.x,y:point.y),CIVector(x:image.extent.width,y:image.extent.height)]) ?? image
    }
    static func target(mouse:CGPoint,eyes:CGPoint)->CGPoint {
        let dx=mouse.x-eyes.x,dy=mouse.y-eyes.y
        let distance=hypot(dx,dy)
        guard distance.isFinite,distance>0.001 else {return .zero}
        let strength=1-exp(-distance/110)
        return CGPoint(x:dx/distance*strength,y:dy/distance*strength)
    }
    static func eased(_ current:CGPoint,toward target:CGPoint)->CGPoint {
        CGPoint(x:current.x+(target.x-current.x)*0.22,y:current.y+(target.y-current.y)*0.22)
    }
}
