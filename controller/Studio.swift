import AVFoundation
import AppKit
import SwiftUI

final class Studio:ObservableObject {
    static let shared=Studio()
    enum State {case idle,preparing,waiting,rolling,saving}
    @Published var state:State = .idle
    @Published var cameras=[AVCaptureDevice]()
    @Published var selected=""
    @Published var opening=false
    @Published var session:AVCaptureSession?
    @Published var size=(0,0)
    @Published var elapsed=0.0
    @Published var level:Float=0
    @Published var message=""
    @Published var denied=false
    @Published var latest:URL?
    @Published var crop=Framing(rawValue:UserDefaults.standard.string(forKey:"studio.crop") ?? "") ?? .wide
    @Published var shift=UserDefaults.standard.double(forKey:"studio.offset")
    @Published var replay=UserDefaults.standard.object(forKey:"studio.replay") as? Bool ?? true
    @Published var limit=0
    private var activity:NSObjectProtocol?
    private var engine:StudioCapture?
    private var generation=0
    private var isExiting=false
    var folder:URL{FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Helium",isDirectory:true)}
    var busy:Bool{state != .idle}
    var ready:Bool{session != nil}
    var device:AVCaptureDevice?{cameras.first{$0.uniqueID==selected}}
    var label:String{
        switch state{
        case .idle:return ready ? "取景中":(opening ? "正在连接相机":"未开启相机")
        case .preparing:return "正在接入 Mac 声音"
        case .waiting:return "等音乐响起"
        case .rolling:return "录制中"
        case .saving:return "正在保存"
        }
    }
    private init(){
        if let url=UserDefaults.standard.url(forKey:"studio.latest"),FileManager.default.fileExists(atPath:url.path){latest=url}
    }
    func refresh(){
        guard !ready && !opening && !busy else{return}
        denied=false
        let list=AVCaptureDevice.DiscoverySession(deviceTypes:[.continuityCamera,.builtInWideAngleCamera,.external],
                                                 mediaType:.video,position:.unspecified).devices
        cameras=list.sorted{($0.isContinuityCamera ? 0:1)<($1.isContinuityCamera ? 0:1)}
        report("studio devices "+String(cameras.count)+" · continuity "+String(cameras.filter{$0.isContinuityCamera}.count))
        let last=UserDefaults.standard.string(forKey:"studio.camera") ?? ""
        selected=cameras.first{$0.uniqueID==last}?.uniqueID ?? cameras.first?.uniqueID ?? ""
    }
    func preview(){
        guard !ready && !busy && !opening else{return}
        generation+=1
        let token=generation
        opening=true;message="";denied=false
        let wanted=device?.uniqueID
        AVCaptureDevice.requestAccess(for:.video){granted in
            DispatchQueue.main.async{
                guard token==self.generation else{return}
                self.opening=false
                guard granted else{
                    self.denied=true;self.message="需要允许「光息」使用相机";return
                }
                self.refresh()
                if let wanted{self.selected=wanted}
                guard let camera=self.device else{
                    self.message="没有找到所选相机。请锁定 iPhone，靠近 Mac 后刷新。";return
                }
                let next=StudioCapture()
                self.engine=next;self.opening=true
                next.event={ [weak self,weak next] event in
                    guard let self,let next,self.engine===next else{return}
                    self.on(event,next)
                }
                next.connect(camera)
            }
        }
    }
    func close(){
        guard !busy else{return}
        generation+=1
        opening=false;session=nil
        engine?.shutdown();engine=nil;size=(0,0)
    }
    func begin(){
        guard ready,let engine,!busy else{return}
        do{
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let f=DateFormatter();f.dateFormat="yyyyMMdd-HHmmss"
            let name="Helium-"+f.string(from:Date())+"-"+UUID().uuidString.prefix(4)+".mov"
            let file=folder.appendingPathComponent(String(name))
            guard StudioCapture.space(file)>600_000_000 else{throw StudioError("可用空间不足 600 MB，请先腾出空间")}
            state = .preparing;message="";level=0;elapsed=0
            let prefs=UserDefaults.standard
            prefs.set(crop.rawValue,forKey:"studio.crop")
            prefs.set(shift,forKey:"studio.offset")
            prefs.set(replay,forKey:"studio.replay")
            activity=ProcessInfo.processInfo.beginActivity(options:[.userInitiated,.idleSystemSleepDisabled],reason:"光息拍摄")
            engine.begin(TakeSettings(url:file,crop:crop,shift:shift,limit:limit))
        }catch{message=error.localizedDescription}
    }
    func requestStop(){
        guard busy,state != .saving else{return}
        state = .saving
        engine?.stop()
    }
    func shouldQuit()->NSApplication.TerminateReply{
        guard busy else{close();return .terminateNow}
        isExiting=true;requestStop()
        return .terminateLater
    }
    private func on(_ event:CaptureEvent,_ input:StudioCapture){
        switch event{
        case let .ready(w,h):
            size=(w,h);session=input.session;opening=false
            UserDefaults.standard.set(selected,forKey:"studio.camera")
            report("studio preview ready \(w)x\(h)")
        case let .lost(info):
            session=nil;opening=false;message=info
            input.shutdown()
            if !busy{engine=nil}
        case .listening:
            if state == .preparing{state = .waiting}
        case .started:
            guard state != .saving else{return}
            state = .rolling;report("studio recording")
            if replay && Room.current.active {
                SongDeck.shared.setMode(5)
                if SongDeck.shared.picture==nil{message="已请求越框，等待汽水音乐封面"}
            }
        case let .stats(sec,peak):
            elapsed=sec;level=max(level*0.48,min(1,peak))
        case .saving:state = .saving
        case let .finished(url,note):
            if let activity{ProcessInfo.processInfo.endActivity(activity);self.activity=nil}
            state = .idle;level=0
            if let url{
                latest=url;UserDefaults.standard.set(url,forKey:"studio.latest")
                message=note.isEmpty ? "已保存到「影片 / Helium」":"已保存 · "+note
                report("studio movie saved")
            }else{message=note}
            if !ready{engine=nil}
            if isExiting {close();NSApp.reply(toApplicationShouldTerminate:true)}
        }
    }
    func reveal(){
        do{
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            if let latest,FileManager.default.fileExists(atPath:latest.path){
                NSWorkspace.shared.activateFileViewerSelecting([latest])
            }else{NSWorkspace.shared.open(folder)}
        }catch{message=error.localizedDescription}
    }
}
