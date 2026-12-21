import Foundation
import AppKit
import ScreenCaptureKit
import Vision

private actor Playhead {
    private var window:SCWindow?
    private var windowRead=0.0
    private var record:Record?
    private var cacheUpdated = -1.0
    private var lastWords=0.0
    private let pattern=try! NSRegularExpression(pattern:#"([0-9]{1,3})\s*[:：]\s*([0-5][0-9])"#)
    func metadata()->Record? {
        guard let song=Soda.current() else{return nil}
        let now=ProcessInfo.processInfo.systemUptime
        let modified=(try? Soda.cache.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        if record?.id != song.id || (record?.lyrics.isEmpty==true && modified != cacheUpdated && now-lastWords>3){
            var next=song
            next.lyrics=Soda.words(next.id);cacheUpdated=modified;lastWords=now
            next.colors=Soda.swatches(nil,song.tint)
            record=next
        }
        return record
    }
    func clear(){window=nil;record=nil}
    func read(_ duration:Double)async->(Double,Double)? {
        do{
            let now=ProcessInfo.processInfo.systemUptime
            if window == nil || now-windowRead>7 {
                let share=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
                let windows=share.windows.filter{$0.owningApplication?.bundleIdentifier=="com.soda.music" && $0.frame.width>550 && $0.frame.height>350 && $0.windowLayer==0}
                window=windows.max(by:{$0.frame.width<$1.frame.width})
                windowRead=now
            }
            guard let win=window else{return nil}
            let filter=SCContentFilter(desktopIndependentWindow:win)
            let c=SCStreamConfiguration()
            c.showsCursor=false;c.ignoreShadowsSingleWindow=true
            let width=min(620,win.frame.width*0.58)
            c.sourceRect=CGRect(x:0,y:win.frame.height-96,width:width,height:96)
            c.width=Int(width*1.75);c.height=168
            if #available(macOS 15.0,*){c.captureResolution = .best}
            let frame=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:c)
            let clock=ProcessInfo.processInfo.systemUptime
            let request=VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages=["en-US","zh-Hans"]
            request.usesLanguageCorrection=false
            try VNImageRequestHandler(cgImage:frame).perform([request])
            for obs in request.results ?? []{
                for guess in obs.topCandidates(2) {
                    let line=guess.string as NSString
                    let times=pattern.matches(in:guess.string,range:NSRange(location:0,length:line.length)).map{ match in
                        60*(Double(line.substring(with:match.range(at:1))) ?? 0)+(Double(line.substring(with:match.range(at:2))) ?? 0)
                    }
                    guard times.count==2,abs(times[1]-duration)<1.7,times[0]<=times[1] else{continue}
                    return (times[0],clock)
                }
            }
        }catch{window=nil}
        return nil
    }
}

final class SongDeck:ObservableObject{
    static let shared=SongDeck()
    private let source=Playhead()
    @Published private(set) var mode:Int
    @Published private(set) var song:Record?
    @Published private(set) var picture:NSImage?
    @Published private(set) var seconds=0.0
    @Published private(set) var sync="等待汽水音乐"
    @Published private(set) var line=""
    @Published private(set) var clockGranted=false
    @Published var offset=0.0
    private var running=false, polling:Task<Void,Never>?, download:Task<Void,Never>?
    private var timer:Timer?
    private var anchor=0.0,stamp=0.0,lastChange=0.0,lastSample=0.0,lastValue = -1.0,lastSend=0.0
    private var paused=false
    private var didRequest=false
    private var replay=0
    private var lastImageSent=""
    private var lastRead=0.0, retryArt=0.0
    private var sink:((Data,Data?)->Void)?
    private init(){
        let prefs=UserDefaults.standard
        if CommandLine.arguments.contains("--gallery"){prefs.set(5,forKey:"deckMode")}
        mode=min(5,max(0,prefs.object(forKey:"deckMode") as? Int ?? 3))
    }
    func begin(_ sink:@escaping(Data,Data?)->Void){
        self.sink=sink;running=true
        lastImageSent="";lastRead=0
        if mode != 0{start()}else{emit()}
    }
    func stop(){
        running=false;timer?.invalidate();timer=nil;polling?.cancel();polling=nil
        download?.cancel();download=nil;lastImageSent=""
        song=nil;picture=nil;line="";lastValue = -1;lastSample=0
        Task{await source.clear()}
        sync="等待汽水音乐"
    }
    func setMode(_ m:Int){
        guard (0...5).contains(m) else{return}
        if m==5 && mode==5 {replay &+= 1;emit();return}
        mode=m;UserDefaults.standard.set(m,forKey:"deckMode")
        if !running{return}
        if m==0 {
            stop();running=true;emit()
        }else{
            if timer==nil{start()}
            if m != 4{authorize()}
            lastRead=0;lastImageSent="";emit()
        }
    }
    func authorize(){
        clockGranted=CGPreflightScreenCaptureAccess()
        if !clockGranted && !didRequest{
            didRequest=true
            DispatchQueue.global(qos:.userInitiated).async{
                let yes=CGRequestScreenCaptureAccess()
                DispatchQueue.main.async{self.clockGranted=yes}
            }
        }
    }
    private func start(){
        if mode != 4 {authorize()}
        timer?.invalidate()
        let beat=Timer(timeInterval:0.10,repeats:true){[weak self] _ in self?.tick()}
        RunLoop.main.add(beat,forMode:.common);timer=beat;tick()
    }
    private func tick(){
        guard running,mode != 0 else{return}
        let now=ProcessInfo.processInfo.systemUptime
        if polling == nil && now-lastRead > (mode==4 ? 1.2:0.64) {
            lastRead=now
            if mode != 4 && !clockGranted{clockGranted=CGPreflightScreenCaptureAccess()}
            polling=Task{ @MainActor [weak self] in
                guard let self else{return}
                let exists = !NSRunningApplication.runningApplications(withBundleIdentifier:"com.soda.music").isEmpty
                let rec=exists ? await self.source.metadata():nil
                if Task.isCancelled{return}
                guard let rec else{
                    self.song=nil;self.picture=nil;self.lastImageSent=""
                    self.sync="等待汽水音乐";self.line="";self.polling=nil;self.emit();return
                }
                if rec.id != self.song?.id || self.song?.lyrics.count != rec.lyrics.count {
                    self.receive(rec)
                }else if self.song?.image == nil && self.download==nil && now>self.retryArt{
                    self.fetch(rec)
                }
                if self.mode != 4 && self.clockGranted,let (v,t)=await self.source.read(rec.duration),!Task.isCancelled{
                    self.updateClock(v,t)
                }
                if !Task.isCancelled{self.polling=nil}
            }
        }
        if let s=song{
            let exact=lastSample>0 && now-lastSample<4
            let drift=paused ? 0 : max(0,now-stamp)
            let label = mode==4 ? "封面配色" : (exact ? (paused ? "时间停驻":"窗口同步") : (clockGranted ? "估算进度":"待授权 · 估算进度"))
            if sync != label{sync=label;report("clock "+label)}
            seconds=min(s.duration,max(0,anchor+drift+offset))
        }
        emit()
    }
    private func updateClock(_ value:Double,_ now:Double){
        let diff=value-lastValue
        let predicted=anchor+max(0,now-stamp)
        if lastValue<0 || abs(value+0.40-predicted)>1.65 || (paused && diff != 0){
            anchor=value+0.32;stamp=now
        }else if diff != 0{
            anchor=predicted*0.32+(value+0.30)*0.68;stamp=now
        }
        if diff != 0 {lastChange=now;paused=false}
        else if now-lastChange>1.50 {paused=true;anchor=value+0.32;stamp=now}
        lastValue=value;lastSample=now
    }
    private func receive(_ s:Record){
        download?.cancel();download=nil;picture=nil
        let now=ProcessInfo.processInfo.systemUptime
        anchor=min(s.duration,max(0,Date().timeIntervalSince1970-s.saved))
        stamp=now;lastValue = -1;lastSample=0;paused=false;offset=0
        lastImageSent="";song=s
        fetch(s)
        report("queue ready · timed lines "+String(s.lyrics.count))
    }
    private func fetch(_ s:Record){
        retryArt=ProcessInfo.processInfo.systemUptime+40
        download=Task{ @MainActor [weak self] in
            let jpeg=await Soda.cover(s.art)
            guard !Task.isCancelled,let self,var record=self.song,s.id==record.id else{return}
            self.download=nil
            guard let data=jpeg else{report("artwork unavailable");return}
            record.colors=Soda.swatches(data,s.tint)
            record.image=data;self.picture=NSImage(data:data);self.song=record
            report("album art ready")
        }
    }
    private func emit(){
        guard running else{return}
        var params:[String:Any]=["mode":0]
        var photo:Data?
        if let s=song,mode != 0 {
            let list=s.lyrics
            let sec=seconds
            let ix=list.lastIndex(where:{$0.when<=sec}) ?? -1
            let active=ix>=0 && sec<list[ix].end+1.3
            let cur=active ? list[ix].text:""
            if cur != line {line=cur}
            let prev=active && ix>0 ? list[ix-1].text:""
            let next=ix+1<list.count && list[ix+1].when-sec<14 ? list[ix+1].text:""
            params=["mode":mode,"id":s.id,"colors":s.colors,"length":s.duration,"paused":paused]
            if mode != 4 {
                if mode==5 { params["replay"]=replay }
                params["title"]=s.title;params["artist"]=s.artist;params["album"]=s.album
                params["sec"]=sec;params["prev"]=prev;params["next"]=next;params["line"]=cur
                params["hasLines"] = !list.isEmpty
                params["lit"]=active ? list[ix].highlight(sec):0
                params["synced"]=lastSample>0 && ProcessInfo.processInfo.systemUptime-lastSample<4
                if s.id != lastImageSent,let art=s.image {photo=art;lastImageSent=s.id}
            }
        }
        if let meta=try? JSONSerialization.data(withJSONObject:params){sink?(meta,photo)}
    }
}
