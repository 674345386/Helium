import SwiftUI
import AVFoundation
import AppKit

// A muted study of each look, separate from live audio so all four are comparable.
final class StudyLayer:NSView {
    private var looper:AVPlayerLooper?
    private var player:AVQueuePlayer?
    private let video=AVPlayerLayer()
    private var showing = -1
    override init(frame:NSRect){
        super.init(frame:frame);wantsLayer=true
        video.videoGravity = .resizeAspectFill
        video.masksToBounds=true;layer?.masksToBounds=true
        layer?.addSublayer(video)
    }
    required init?(coder:NSCoder){fatalError()}
    override func layout(){
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true);video.frame=bounds;CATransaction.commit()
    }
    func play(_ n:Int,_ speed:Float){
        if showing != n {
            stop();showing=n
            guard let url=Bundle.main.url(forResource:"Loop"+String(n),withExtension:"mp4") else{return}
            let p=AVQueuePlayer()
            p.isMuted=true;p.volume=0;p.automaticallyWaitsToMinimizeStalling=false
            player=p;looper=AVPlayerLooper(player:p,templateItem:AVPlayerItem(url:url))
            video.player=p;video.frame=bounds
        }
        if player?.rate != speed {player?.playImmediately(atRate:speed)}
    }
    func stop(){
        player?.pause();looper?.disableLooping()
        player?.removeAllItems();video.player=nil;looper=nil;player=nil;showing = -1
    }
}
struct MotionPreview:NSViewRepresentable{
    let look:Int
    let speed:Double
    func makeNSView(context:Context)->StudyLayer{StudyLayer(frame:.zero)}
    func updateNSView(_ v:StudyLayer,context:Context){
        v.play(look,Float((0.3+1.62*speed)/1.337))
    }
    static func dismantleNSView(_ v:StudyLayer,coordinator:()){v.stop()}
}
