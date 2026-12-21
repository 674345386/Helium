import SwiftUI
import AppKit

let blush=Color(red:1,green:0.80,blue:0.88)
let lilac=Color(red:0.79,green:0.68,blue:1)
let pearl=Color(red:0.99,green:0.96,blue:0.98)
let graphite=Color(red:0.060,green:0.041,blue:0.070)
private let launch=CommandLine.arguments.contains("--join")
private let diagnostics=CommandLine.arguments.contains("--status")

func report(_ line:String){
    if diagnostics {FileHandle.standardOutput.write(Data((line+"\n").utf8))}
}

final class Room:ObservableObject {
    static let current=Room()
    private let audio=SystemSound()
    private var link:ProjectionLink?
    private var ticker:DispatchSourceTimer?
    private var soundOn=false
    private var gain=1.12
    private var queuedLook=2, echo = -1, lastMode = -1
    private var speed=0.64
    @Published var look=2
    @Published var landed = -1
    @Published var glide=0.64
    private init(){
        let prefs=UserDefaults.standard
        let saved=prefs.object(forKey:"look") as? Int ?? 2
        queuedLook=(0...4).contains(saved) ? saved : 2
        look=queuedLook
        speed=max(0.02,min(1,prefs.object(forKey:"glide") as? Double ?? 0.64))
        glide=speed
        gain=max(0.10,min(1.6,prefs.object(forKey:"impact") as? Double ?? 1.12))
        strength=gain
    }
    func choose(_ i:Int){
        guard (0...4).contains(i) else{return}
        look=i
        UserDefaults.standard.set(i,forKey:"look")
        q.async{self.queuedLook=i}
    }
    func setGlide(_ v:Double){
        glide=v;UserDefaults.standard.set(v,forKey:"glide")
        q.async {self.speed=v}
    }
    private var ticks=0,seen=false,wasLive=false
    @Published var ip=UserDefaults.standard.string(forKey:"helium.projector") ?? ""
    @Published var error:String?
    @Published var active=false
    @Published var busy=false
    @Published var music=false
    @Published var signal=false
    @Published var bars:[Double]=[0,0,0]
    @Published var strength=1.12
    private let q=DispatchQueue(label:"local.cppeng.helium.audio",qos:.userInitiated)
    func connect(show:Bool=true){
        guard !busy && !active else{return}
        let target=ip.trimmingCharacters(in:.whitespacesAndNewlines)
        guard ProjectorDiscovery.isLocal(target) else{
            error="请填写投影仪的局域网 IP。";return
        }
        let prefs=UserDefaults.standard
        let pinned=target==prefs.string(forKey:"helium.projector") ? prefs.string(forKey:"helium.renderer") : nil
        busy=true;error=nil
        q.async {
            do{
                let device=ProjectorDiscovery.resolve(target,pinned:pinned)
                if device.ip != target {report("projector address updated \(target) -> \(device.ip)")}
                let new=ProjectionLink(device.ip)
                try new.open(show:show)
                self.link=new
                self.ticks=0;self.seen=false;self.echo = -1; self.lastMode = -1
                let timer=DispatchSource.makeTimerSource(queue:self.q)
                timer.schedule(deadline:.now(),repeating:.milliseconds(33),leeway:.milliseconds(3))
                timer.setEventHandler{[weak self] in self?.step()}
                self.ticker=timer;timer.resume()
                report("projector connected")
                DispatchQueue.main.async {
                    self.active=true;self.busy=false
                    self.ip=device.ip
                    prefs.set(device.ip,forKey:"helium.projector")
                    prefs.set(device.id,forKey:"helium.renderer")
                    self.toggleAudio()
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.75){
                        guard self.active else{return}
                        SongDeck.shared.begin{ [weak self, weak new] meta,art in
                            guard let self else{return}
                            self.q.async { [weak new] in
                                guard let current=new,current===self.link else{return}
                                if !current.metadata(meta,art){
                                    self.shutdown(exit:false)
                                    self.raise("投影连接中断，请重新投射。")
                                }
                            }
                        }
                    }
                }
            }catch{self.raise(error.localizedDescription)}
        }
    }
    private func raise(_ message:String){
        report(message)
        DispatchQueue.main.async {self.error=message;self.busy=false}
    }
    func toggleAudio(){
        guard !busy && active else{return}
        error=nil;busy=true
        let start = !music
        // Keep sending zeros even while macOS presents its system-audio consent dialog.
        DispatchQueue.global(qos:.userInitiated).async {
            do{
                if start {try self.audio.start()}
                self.q.async {
                    guard self.link != nil else{ self.audio.stop();return }
                    self.soundOn=start
                    if !start{self.audio.stop()}
                    report(start ? "CoreAudio tap running":"audio off")
                    DispatchQueue.main.async {
                        self.music=start;self.busy=false;self.signal=false
                        if !start{self.bars=[0,0,0]}
                    }
                }
            }catch{self.raise(error.localizedDescription)}
        }
    }
    func setStrength(_ v:Double){
        strength=v;UserDefaults.standard.set(v,forKey:"impact");q.async {self.gain=v}
    }
    private func step(){
        guard let l=link else{return}
        let packet:UInt32 = soundOn ? audio.packet():0
        var v=UInt32(0)
        for b in [24,16,8,0]{
            let a=Double((packet>>b)&255)
            v |= UInt32(min(255,a*gain))<<b
        }
        guard l.send(v,scene:queuedLook,glide:speed) else {
            shutdown(exit:false)
            raise("连接已断开，点「重新投射」即可恢复。")
            return
        }
        if lastMode != l.layout {
            lastMode=l.layout; report("display confirmed "+String(lastMode))
        }
        if echo != l.displayed {
            let delivered=l.displayed
            echo=delivered
            report("look confirmed "+String(delivered))
            DispatchQueue.main.async{ self.landed=delivered }
        }
        ticks+=1
        if packet>0 {seen=true}
        if ticks%150==0 {
            if ticks<=1800 || wasLive != seen {report(seen ? "acknowledged · signal present":"acknowledged · silent")}
            wasLive=seen;seen=false
        }
        if ticks%3==0 {
            let bands=[24,16,8].map{Double((v>>$0)&255)/255.0}
            DispatchQueue.main.async {
                self.bars=bands
                self.signal=bands.contains{$0>0.01}
            }
        }
    }
    func end(){
        busy=true;error=nil;q.async {self.shutdown(exit:true)}
    }
    private func shutdown(exit:Bool){
        ticker?.cancel();ticker=nil
        if soundOn{audio.stop()}
        soundOn=false
        link?.closeLink(exit:exit);link=nil
        DispatchQueue.main.async {
            SongDeck.shared.stop();self.active=false;self.busy=false;self.music=false;self.landed = -1
            self.signal=false;self.bars=[0,0,0]
        }
    }
    func quit(){q.sync {shutdown(exit:false)}}
}

struct Look {
    let id:Int
    let name:String
    let title:String
    let sub:String
    let accent:Color
    let image:NSImage
    init(_ id:Int, _ name:String, _ title:String, _ sub:String, _ accent:Color){
        self.id=id; self.name=name; self.title=title; self.sub=sub; self.accent=accent
        image=Bundle.main.url(forResource:"Look"+String(id),withExtension:"jpg").flatMap { NSImage(contentsOf:$0) } ?? NSImage()
    }
}
let gallery=[
    Look(0,"原版","HALO","静谧呼吸，细雾沿着环缘扩散",blush),
    Look(1,"流璃","PRISM","透明的光膜扭转、折射与回弹",Color(red:0.72,green:1,blue:0.83)),
    Look(2,"绸光","SILK","两束光纤交错滑行，风停后仍有余势",Color(red:0.58,green:0.92,blue:1)),
    Look(3,"绯绽","BLOOM","三层光瓣向外舒展，内外圈反向旋转",Color(red:1,green:0.68,blue:0.54)),
    Look(4,"引力","ORBIT","三颗光核加速绕行，掠过暗星背面",Color(red:1,green:0.86,blue:0.54))
]
struct Control:View {
    @ObservedObject var room=Room.current
    @State private var studio=CommandLine.arguments.contains("--studio")
    @State private var settings=false
    @State private var didStart=false
    @State private var hovered = -1
    var look:Look {gallery[room.look]}
    var state:String{
        if room.busy{return room.active ? "正在连接系统音频":"正在连接极米"}
        if !room.active{return "未连接"}
        if room.look != room.landed{return "切换中"}
        if !room.music{return "自然律动"}
        return room.signal ? "随乐律动":"等待 Mac 播放音乐"
    }
    private var hero:some View {
        ZStack {
            Image(nsImage:look.image).resizable().scaledToFill().frame(width:512,height:288).clipped()
                .id(look.id).transition(.opacity)
            if look.id != 0 {
                MotionPreview(look:look.id,speed:room.glide)
                    .frame(width:512,height:288).allowsHitTesting(false)
            }
            LinearGradient(stops:[.init(color:.black.opacity(0.64),location:0),.init(color:.clear,location:0.24),.init(color:.clear,location:0.65),.init(color:graphite,location:1)],startPoint:.top,endPoint:.bottom)
            VStack(alignment:.leading,spacing:0){
                HStack{
                    Circle().fill(room.active ? look.accent:Color.gray).frame(width:6,height:6)
                    Text(state).font(.system(size:12,weight:.medium)).monospacedDigit()
                    if look.id != 0{
                        Text("／  背景预览").font(.system(size:11)).foregroundStyle(.white.opacity(0.64))
                            .help("Mac 显示模拟节拍示例，墙面实时响应系统声音。")
                    }
                    Spacer()
                    Button {studio=true}label:{
                        Label("拍摄 Studio",systemImage:"video.fill")
                            .font(.system(size:11,weight:.semibold)).foregroundStyle(graphite)
                            .padding(.horizontal,10).frame(height:25).background(look.accent,in:Capsule())
                    }.buttonStyle(.plain).help("iPhone 取景和 Mac 音乐内录").padding(.trailing,4)
                    Button {settings.toggle()} label:{
                        Label("极米 · H3S",systemImage:"videoprojector").font(.system(size:11,weight:.medium))
                    }.buttonStyle(.plain).popover(isPresented:$settings){
                        VStack(alignment:.leading,spacing:10){
                            Text("极米投影仪").font(.headline)
                            TextField("局域网 IP",text:$room.ip).textFieldStyle(.roundedBorder).disabled(room.active || room.busy)
                            Text("上排切换排版，下排切换光效。仅在黑胶、沉浸歌词、液态专辑和越框模式下读取汽水音乐播放条的时间。关闭窗口停止同步，极米回到光效。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }.padding().frame(width:232)
                    }
                }
                Spacer()
                HStack(alignment:.center){
                    HStack(alignment:.firstTextBaseline,spacing:9) {
                        Text(look.name).font(.system(size:24,weight:.medium))
                        Text(look.title).tracking(2.2).font(.system(size:11,weight:.semibold)).foregroundStyle(look.accent)
                    }
                    Spacer()
                    Button {room.choose(0)} label:{
                        Label("原版  0",systemImage:"circle").font(.system(size:11,weight:.medium))
                            .padding(.horizontal,11).padding(.vertical,6)
                            .background(look.id==0 ? blush.opacity(0.22):Color.white.opacity(0.095),in:Capsule())
                    }.buttonStyle(.plain).keyboardShortcut("0",modifiers:[])
                }
                Text(look.sub).font(.system(size:12)).foregroundStyle(pearl.opacity(0.72)).padding(.top,5)
            }.padding(.horizontal,22).padding(.top,16).padding(.bottom,10)
        }.frame(width:512,height:288)
            .animation(.easeInOut(duration:0.42),value:room.look)
    }
    func card(_ id:Int)->some View{
        let selected=id==room.look
        let item=gallery[id]
        return Button {room.choose(id)} label:{
            VStack(alignment:.leading,spacing:8){
                Image(nsImage:item.image).resizable().aspectRatio(16.0/9.0,contentMode:.fit)
                    .clipShape(RoundedRectangle(cornerRadius:9,style:.continuous))
                    .overlay(RoundedRectangle(cornerRadius:9,style:.continuous).strokeBorder(selected ? item.accent:Color.white.opacity(hovered==id ? 0.55:0.13),lineWidth:selected ? 2:1))
                    .opacity(hovered==id || selected ? 1:0.77)
                HStack(spacing:7) {
                    Text(String(id)).monospacedDigit().font(.system(size:10,weight:.semibold))
                        .frame(width:16,height:16).background(.white.opacity(0.075),in:RoundedRectangle(cornerRadius:4))
                    Text(item.name).font(.system(size:12,weight:.medium))
                    Spacer(minLength:0)
                    if selected {Image(systemName:"checkmark").font(.system(size:10,weight:.bold))}
                }.foregroundStyle(selected ? item.accent : pearl.opacity(0.73)).padding(.horizontal,2)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).keyboardShortcut(KeyEquivalent(Character(String(id))),modifiers:[])
            .onHover{inside in hovered=inside ? id : -1}.help(item.sub)
    }
    private var bands:some View {
        HStack(spacing:16){
            ForEach(0..<3,id:\.self){i in
                HStack(spacing:9){
                    Text(["低频","中频","高频"][i]).font(.system(size:10)).foregroundStyle(.secondary)
                    GeometryReader{box in
                        Capsule().fill(.white.opacity(0.09)).overlay(alignment:.leading){
                            Capsule().fill(look.accent)
                                .frame(width:box.size.width*room.bars[i])
                                .animation(.easeOut(duration:0.12),value:room.bars[i])
                        }
                    }.frame(height:3)
                }
            }
        }
    }
    func slider(_ title:String,_ label:String, _ binding:Binding<Double>, _ range:ClosedRange<Double>)->some View{
        HStack(spacing:16){
            Text(title).font(.system(size:12,weight:.medium))
            Slider(value:binding,in:range).controlSize(.small).tint(look.accent)
            Text(label).monospacedDigit().font(.system(size:11)).frame(width:40,alignment:.trailing).foregroundStyle(look.accent)
        }
    }
    var actions:some View{
        HStack(spacing:10){
            Button { if room.active{room.toggleAudio()}else{room.connect()} }label:{
                HStack(spacing:8){
                    Image(systemName:room.music ? "wind":"waveform")
                    Text(room.active ? (room.music ? "切换到自然律动":"跟随 Mac 音乐"):(room.error == nil ? "投射并跟随 Mac 音乐":"重新投射"))
                }.frame(maxWidth:.infinity,minHeight:38).font(.system(size:13,weight:.semibold))
                .foregroundStyle(graphite).background(LinearGradient(colors:[look.accent,pearl],startPoint:.leading,endPoint:.trailing),in:Capsule()).contentShape(Capsule())
            }.buttonStyle(.plain)
            if room.active {
                Button{room.end()}label:{
                    Text("结束投射").font(.system(size:12)).frame(width:106,height:38)
                        .background(.white.opacity(0.08),in:Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }.disabled(room.busy)
    }
    private var projection:some View {
        VStack(spacing:0) {
            hero
            VStack(spacing:12){
                RecordStrip(active:room.active,tint:look.accent)
                HStack(spacing:9){ForEach(1..<5,id:\.self){card($0)}}
                Divider().opacity(0.44)
                bands
                slider("律动强度",String(format:"%.0f%%",room.strength*100),Binding(get:{room.strength},set:room.setStrength),0.1...1.6)
                if look.id != 0 {
                    slider("滑行速度",String(format:"%.2f×",0.3+1.62*room.glide),Binding(get:{room.glide},set:room.setGlide),0.02...1)
                }
                if let error=room.error{Text(error).foregroundStyle(blush).font(.caption).fixedSize(horizontal:false,vertical:true)}
                actions
            }.padding(.horizontal,22).padding(.top,7).padding(.bottom,21)
        }.frame(width:512).background(graphite).foregroundStyle(pearl).preferredColorScheme(.dark)
    }
    var body:some View {
        VStack(spacing:0){
            if studio{StudioPanel{studio=false}}else{projection}
        }
        .onAppear{
            guard !didStart else{return};didStart=true
            NSApp.activate(ignoringOtherApps:true)
            if launch {room.connect(show:false)}
        }
    }
}
final class Delegate:NSObject,NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ application:NSApplication)->Bool {true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {Studio.shared.shouldQuit()}
    func applicationWillTerminate(_ notification:Notification){Room.current.quit()}
}
@main struct LightApp:App{
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body:some Scene{
        Window("Helium · 光息",id:"light"){Control()}.windowResizability(.contentSize)
    }
}
