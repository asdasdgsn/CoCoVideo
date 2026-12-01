import SwiftUI
import AVFoundation

// A transparent native video layer avoids the black backing and controls of AVPlayerView.
struct HeaderVideo: NSViewRepresentable {
    var paused: Bool
    final class Coordinator {
        let player=AVQueuePlayer()
        let gaze=CatGaze()
        var looper: AVPlayerLooper?
        init() {
            player.isMuted=true
            player.preventsDisplaySleepDuringVideoPlayback=false
            guard let url=Bundle.main.url(forResource:"HeaderCat",withExtension:"mov") else {return}
            let asset=AVURLAsset(url:url)
            let item=AVPlayerItem(asset:asset)
            let gaze=self.gaze
            item.videoComposition=AVVideoComposition(asset:asset,applyingCIFiltersWithHandler:{request in
                request.finish(with:gaze.render(request.sourceImage),context:nil)
            })
            looper=AVPlayerLooper(player:player,templateItem:item)
        }
    }
    func makeCoordinator()->Coordinator {Coordinator()}
    func makeNSView(context:Context)->HeaderVideoSurface {
        let view=HeaderVideoSurface()
        view.videoLayer.player=context.coordinator.player
        view.gaze=context.coordinator.gaze
        return view
    }
    func updateNSView(_ view:HeaderVideoSurface,context:Context) {
        view.trackingEnabled = !paused
        if paused {context.coordinator.player.pause()}
        else if context.coordinator.player.rate==0 {context.coordinator.player.play()}
    }
    static func dismantleNSView(_ view:HeaderVideoSurface,coordinator:Coordinator) {
        view.stopTracking()
        coordinator.player.pause()
        coordinator.looper?.disableLooping()
        coordinator.player.removeAllItems()
        view.videoLayer.player=nil
    }
}
final class HeaderVideoSurface:NSView {
    let videoLayer=AVPlayerLayer()
    var gaze:CatGaze?
    var trackingEnabled=true
    private var timer:Timer?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopTracking()
        guard window != nil else {return}
        let timer=Timer(timeInterval:1.0/60,repeats:true){[weak self] _ in self?.updateGaze()}
        self.timer=timer
        RunLoop.main.add(timer,forMode:.common)
    }
    func stopTracking() {timer?.invalidate();timer=nil;gaze?.set(.zero)}
    private func updateGaze() {
        guard let gaze else {return}
        var target=CGPoint.zero
        if trackingEnabled,let window,window.isVisible,!window.isMiniaturized {
            // Both points use AppKit's global screen coordinates, including other monitors.
            let eyes=convert(CGPoint(x:bounds.width*274/854,y:bounds.height*140/480),to:nil)
            let screenEyes=window.convertToScreen(CGRect(origin:eyes,size:.zero)).origin
            target=CatGaze.target(mouse:NSEvent.mouseLocation,eyes:screenEyes)
        }
        gaze.set(CatGaze.eased(gaze.get(),toward:target))
    }
    override init(frame:CGRect) {
        super.init(frame:frame)
        wantsLayer=true
        layer?.backgroundColor=NSColor.clear.cgColor
        videoLayer.backgroundColor=NSColor.clear.cgColor
        videoLayer.isOpaque=false
        videoLayer.videoGravity = .resizeAspect
        layer?.addSublayer(videoLayer)
    }
    required init?(coder:NSCoder) {fatalError("init(coder:) has not been implemented")}
    override var isOpaque:Bool {false}
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame=bounds
        CATransaction.commit()
    }
}
