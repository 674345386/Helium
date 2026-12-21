import AVFoundation
import CoreImage
import Foundation

struct TakeSettings {
    let url:URL, crop:Framing, shift:Double, limit:Int
}
enum CaptureEvent {
    case ready(Int,Int)
    case lost(String)
    case listening
    case started
    case stats(Double,Float)
    case saving
    case finished(URL?,String)
}

// Session start/stop may block while the phone or macOS answers a permission request.
// Never run those operations on the main thread or on the video delegate queue.
final class StudioCapture:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let session=AVCaptureSession()
    var event:((CaptureEvent)->Void)?
    private let setup=DispatchQueue(label:"local.cppeng.studio.camera",qos:.userInitiated)
    private let render=DispatchQueue(label:"local.cppeng.studio.writer",qos:.userInitiated)
    private let audioQ=DispatchQueue(label:"local.cppeng.studio.music",qos:.userInitiated)
    private let source=SystemSound()
    private let video=AVCaptureVideoDataOutput()
    private lazy var context=CIContext(options:[.cacheIntermediates:false])
    private let gate=DispatchSemaphore(value:64)
    private var watchdog:DispatchSourceTimer?
    private var movie:StudioMovie?
    private var current:TakeSettings?
    private var connected=false,closed=false
    private var lastPicture=0.0,connectedAt=0.0,listenTime=0.0,lastSpace=0.0
    private var peak:Float=0
    private func send(_ e:CaptureEvent){DispatchQueue.main.async{self.event?(e)}}
    func connect(_ camera:AVCaptureDevice){
        setup.async {
            do{
                let input=try AVCaptureDeviceInput(device:camera)
                guard self.session.canAddInput(input) else{throw StudioError("这台相机暂时无法使用")}
                self.session.addInput(input)
                if self.session.canSetSessionPreset(.hd1920x1080){self.session.sessionPreset = .hd1920x1080}
                else if self.session.canSetSessionPreset(.high){self.session.sessionPreset = .high}
                guard self.session.canAddOutput(self.video) else{throw StudioError("相机无法输出视频")}
                self.session.addOutput(self.video)
                self.video.alwaysDiscardsLateVideoFrames=true
                let choices=self.video.availableVideoPixelFormatTypes
                if let kind=[kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,kCVPixelFormatType_32BGRA].first(where:{choices.contains($0)}) {
                    self.video.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kind]
                }
                if let c=self.video.connection(with:.video), c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=false
                }
                self.video.setSampleBufferDelegate(self,queue:self.render)
                self.render.async {
                    guard !self.closed else{return}
                    self.connectedAt=studioClock()
                    let timer=DispatchSource.makeTimerSource(queue:self.render)
                    timer.schedule(deadline:.now()+0.25,repeating:.milliseconds(125))
                    timer.setEventHandler{[weak self] in self?.poll()}
                    self.watchdog=timer;timer.resume()
                }
                self.session.startRunning()
                if !self.session.isRunning{throw StudioError("相机启动失败，请检查手机连接或相机占用情况")}
            }catch{self.send(.lost(error.localizedDescription))}
        }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection){
        guard !closed,let buffer=CMSampleBufferGetImageBuffer(sampleBuffer) else{return}
        let now=studioClock()
        lastPicture=now
        if !connected {
            connected=true;send(.ready(CVPixelBufferGetWidth(buffer),CVPixelBufferGetHeight(buffer)))
        }
        guard let movie else{return}
        let pts=CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let clock=CMClockGetHostTimeClock()
        let time=CMSyncConvertTime(pts,from:session.synchronizationClock ?? clock,to:clock).seconds
        let start = !movie.recording
        do{
            try movie.image(buffer,time:time.isFinite && abs(time-now)<4 ? time:now)
            if start && movie.recording{send(.started)}
            if let current,current.limit>0,movie.duration+1/30>=Double(current.limit){end("")}
        }catch{end(error.localizedDescription)}
    }
    static func space(_ url:URL)->Int64{
        let attrs=try? FileManager.default.attributesOfFileSystem(forPath:url.deletingLastPathComponent().path)
        return (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? Int64.max
    }
    func begin(_ s:TakeSettings){
        render.async {
            guard self.connected,!self.closed,self.movie==nil else{
                self.send(.finished(nil,"相机未就绪，请重新连接"));return
            }
            self.current=s
            self.peak=0;self.lastSpace=0;self.listenTime=0
            self.movie=StudioMovie(s.url,framing:s.crop,delayMS:s.shift,context:self.context)
            self.audioQ.async{
                do{
                    let gate=self.gate
                    try self.source.start{[weak self] data,stamp,hz in
                        guard let self,gate.wait(timeout:.now()) == .success else{return}
                        guard let part=MusicBlock(data,stamp,hz) else{gate.signal();return}
                        self.render.async{
                            defer{gate.signal()}
                            guard self.current?.url==s.url,let movie=self.movie else{return}
                            self.peak=max(self.peak,part.peak)
                            do{try movie.audio(part)}catch{self.end(error.localizedDescription)}
                        }
                    }
                    self.render.async{
                        guard self.current?.url==s.url else{return}
                        self.listenTime=studioClock()
                        if self.movie?.recording==false{self.send(.listening)}
                    }
                }catch{
                    self.render.async{if self.current?.url==s.url{self.end(error.localizedDescription)}}
                }
            }
        }
    }
    private func poll(){
        guard !closed else{return}
        let now=studioClock()
        if connected ? now-lastPicture>3.5 : now-connectedAt>18 {
            let msg=connected ? "相机连接中断":"未收到画面，请锁定 iPhone，靠近 Mac 后重试"
            if movie != nil{end(msg)}
            send(.lost(msg));shutdown();return
        }
        guard let movie,let s=current else{return}
        if !movie.recording && listenTime>0 && now-listenTime>15{
            end(movie.signalReady ? "相机时间异常，请重新打开取景":"未检测到音乐，请检查系统音频权限及播放状态");return
        }
        if now-lastSpace>1.5 {
            lastSpace=now
            if Self.space(s.url)<400_000_000 {end("磁盘空间偏低，已提前停止");return}
        }
        if movie.recording && movie.musicGap>1.5{end("系统音频中断，已提前停止");return}
        send(.stats(movie.duration,peak));peak=0
    }
    func stop(){render.async{self.end("")}}
    private func end(_ note:String){
        guard let m=movie else{return}
        movie=nil;current=nil
        audioQ.async{self.source.stop()}
        guard m.recording else{
            m.abandon()
            send(.finished(nil,note.isEmpty ? "已取消，未保存影片":note));return
        }
        send(.saving)
        m.finish{result in
            switch result{
            case .success(let url):self.send(.finished(url,note))
            case .failure(let error):self.send(.finished(nil,error.localizedDescription))
            }
        }
    }
    func shutdown(){
        render.async{
            guard !self.closed else{return}
            self.closed=true
            self.watchdog?.cancel();self.watchdog=nil
            self.end("")
            self.setup.async {
                self.video.setSampleBufferDelegate(nil,queue:nil)
                self.session.stopRunning()
                for input in self.session.inputs{self.session.removeInput(input)}
            }
        }
    }
}
