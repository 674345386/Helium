import AVFoundation
import SwiftUI
import AppKit

private let coral=Color(red:1,green:0.37,blue:0.31)
private let jade=Color(red:0.69,green:0.96,blue:0.84)
struct StudioPanel:View {
    @ObservedObject var studio=Studio.shared
    @ObservedObject var room=Room.current
    let back:()->Void
    @State private var sync=false
    private var recording:Bool{studio.state == .rolling}
    private var clock:String{
        let n=Int(studio.elapsed*10)
        return String(format:"%02d:%02d.%d",n/600,n/10%60,n%10)
    }
    private var format:String{
        let (w,h)=studio.crop.fit(studio.size.0,studio.size.1)
        return "\(w) × \(h)"
    }
    private var header:some View{
        HStack(spacing:8){
            Button {studio.close();back()}label:{Label("光息",systemImage:"chevron.left")}
                .buttonStyle(.plain).disabled(studio.busy)
            Rectangle().fill(.white.opacity(0.17)).frame(width:1,height:12)
            Text("STUDIO").font(.system(size:12,weight:.bold)).tracking(2.5)
            Spacer()
            if room.active {
                Label("极米已连接",systemImage:"videoprojector").foregroundStyle(jade)
            }else{
                Button(room.busy ? "连接中…":"连接极米"){room.connect()}.disabled(room.busy||studio.busy)
            }
        }.font(.system(size:12,weight:.medium)).padding(.horizontal,20).frame(height:43)
    }
    private var monitor:some View{
        ZStack{
            Color.black
            if let session=studio.session {
                FinderView(session:session)
                    .frame(width:min(512,288*studio.crop.ratio),height:min(288,512/studio.crop.ratio))
                    .clipped()
            }else{
                Image(nsImage:gallery[room.look].image).resizable().scaledToFill().blur(radius:14).opacity(0.34)
                VStack(spacing:12){
                    Image(systemName:studio.device?.isContinuityCamera==true ? "iphone.gen3":"camera")
                        .font(.system(size:29,weight:.light)).foregroundStyle(jade)
                    Text(studio.opening ? "正在连接相机":(studio.device?.localizedName ?? "选择摄像头"))
                        .font(.system(size:18,weight:.medium))
                    Text("将 iPhone 固定好，后置镜头朝向投影，保持锁屏")
                        .font(.system(size:12)).foregroundStyle(pearl.opacity(0.74))
                    Button{if studio.opening{studio.close()}else{studio.preview()}} label:{
                        Text(studio.opening ? "取消连接":"打开取景").font(.system(size:13,weight:.semibold))
                            .foregroundStyle(graphite).padding(.horizontal,22).frame(height:34).background(jade,in:Capsule())
                    }.buttonStyle(.plain).padding(.top,4)
                }
            }
            VStack{
                HStack{
                    HStack(spacing:6){
                        Circle().fill(recording ? coral:studio.ready ? jade:.gray).frame(width:7,height:7)
                        Text(studio.label)
                    }.padding(.horizontal,10).frame(height:23).background(.black.opacity(0.52),in:Capsule())
                    Spacer()
                    if studio.busy {
                        Text(clock).monospacedDigit().padding(.horizontal,9).frame(height:23)
                            .background(recording ? coral.opacity(0.92):Color.black.opacity(0.52),in:Capsule())
                    }
                }
                Spacer()
                if studio.ready {
                    HStack{
                        Text(format).monospacedDigit()
                        Spacer()
                        Image(systemName:"mic.slash.fill")
                        Text("仅 Mac 声音")
                    }.shadow(radius:3)
                }
            }.font(.system(size:11,weight:.medium)).padding(15).allowsHitTesting(false)
        }.frame(width:512,height:288).clipped()
    }
    private var camera:some View{
        HStack(spacing:12){
            Image(systemName:"video").frame(width:18).foregroundStyle(jade)
            if studio.ready {
                Text(studio.device?.localizedName ?? "相机").lineLimit(1)
                Spacer()
                Button("关闭取景"){studio.close()}.disabled(studio.busy)
            }else{
                Picker("相机",selection:$studio.selected){
                    if studio.cameras.isEmpty{Text("尚未找到相机").tag("")}
                    ForEach(studio.cameras,id:\.uniqueID){ cam in
                        Text(cam.localizedName+(cam.isContinuityCamera ? " · iPhone":"")).tag(cam.uniqueID)
                    }
                }.labelsHidden().disabled(studio.opening)
                Button{studio.refresh()}label:{Image(systemName:"arrow.clockwise")}.disabled(studio.opening).help("重新查找摄像头")
            }
        }.frame(height:23)
    }
    private var framing:some View{
        HStack(spacing:10){
            Text("画幅")
            Picker("画幅",selection:$studio.crop){
                ForEach(Framing.allCases,id:\.self){r in Text(r.rawValue).tag(r)}
            }.pickerStyle(.segmented).labelsHidden().help("取景和成片均为居中裁切")
            Text("时长").padding(.leading,4)
            Picker("时长",selection:$studio.limit){
                Text("不限").tag(0)
                ForEach([15,30,45,60],id:\.self){n in Text("\(n) 秒").tag(n)}
            }.labelsHidden().frame(width:80)
        }.disabled(studio.busy)
    }
    private var sound:some View {
        HStack(spacing:10){
            Image(systemName:"waveform").foregroundStyle(jade).frame(width:18)
            Text("Mac 系统声音")
            GeometryReader{r in
                Capsule().fill(.white.opacity(0.12))
                let amp=studio.busy ? Double(studio.level):(room.bars.max() ?? 0)
                Capsule().fill(jade).frame(width:r.size.width*sqrt(max(0,amp))).animation(.linear(duration:0.1),value:amp)
            }.frame(height:4)
            Button {sync.toggle()}label:{
                Image(systemName:"slider.horizontal.3")
                Text(studio.shift==0 ? "同步微调":String(format:"%+.0f ms",studio.shift))
            }.buttonStyle(.plain).disabled(studio.busy).popover(isPresented:$sync){
                VStack(alignment:.leading,spacing:12){
                    Text("音乐延时").font(.headline)
                    Text("先试拍几秒。若声音比画面早，向右调。").font(.caption)
                    Slider(value:$studio.shift,in:-500...500,step:10)
                    HStack{
                        Text(String(format:"%+.0f 毫秒",studio.shift)).monospacedDigit()
                        Spacer();Button("归零"){studio.shift=0}
                    }
                }.padding(16).frame(width:272)
            }
        }
    }
    private var transport:some View{
        HStack(spacing:14){
            Toggle("开录重播越框",isOn:$studio.replay).toggleStyle(.checkbox)
                .disabled(studio.busy || !room.active).help("极米连接后，在录到第一帧时播放越框开场")
            Spacer()
            Button{if studio.busy{studio.requestStop()}else{studio.begin()}}label:{
                HStack(spacing:8){
                    if studio.state == .saving{ProgressView().controlSize(.small)}
                    else if recording{RoundedRectangle(cornerRadius:2).frame(width:12,height:12)}
                    else{Circle().fill(studio.busy ? pearl:coral).frame(width:13,height:13)}
                    Text(recordButton).font(.system(size:14,weight:.semibold))
                }.frame(width:196,height:40).foregroundStyle(studio.busy ? Color.white:graphite)
                    .background(studio.busy ? coral:pearl,in:Capsule()).contentShape(Capsule())
            }.buttonStyle(.plain).disabled((!studio.busy && !studio.ready) || studio.state == .saving)
                .opacity(studio.ready || studio.busy ? 1:0.42)
        }
    }
    private var recordButton:String{
        switch studio.state{
        case .idle:return "开始录制"
        case .preparing,.waiting:return "取消录制"
        case .rolling:return "停止并保存"
        case .saving:return "保存中…"
        }
    }
    var body:some View{
        VStack(spacing:0){
            header;monitor
            VStack(spacing:13){
                camera;framing
                Divider().opacity(0.42)
                sound
                HStack{
                    Text(studio.message.isEmpty ? (studio.state == .waiting ? "播放音乐后自动开拍，等待上限 15 秒":"会录下 Mac 混音，建议打开勿扰模式。"):studio.message)
                        .fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    if studio.denied{
                        Button("相机权限"){if let u=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"){NSWorkspace.shared.open(u)}}
                    }
                }.font(.system(size:11)).foregroundStyle(.secondary)
                if let error=room.error,!room.active{Text(error).font(.caption).foregroundStyle(blush)}
                transport
                HStack(spacing:16){
                    Button{studio.reveal()}label:{Label("影片 / Helium",systemImage:"folder")}
                    Spacer()
                    if let latest=studio.latest {
                        Button {NSWorkspace.shared.open(latest)} label:{Label("播放上次拍摄",systemImage:"play.circle")}
                    }
                }.font(.system(size:11)).buttonStyle(.plain).foregroundStyle(pearl.opacity(0.8)).disabled(studio.busy)
            }.font(.system(size:12,weight:.medium)).padding(.horizontal,21).padding(.vertical,16)
        }.frame(width:512).foregroundStyle(pearl).background(graphite).preferredColorScheme(.dark)
            .onAppear{studio.refresh()}
    }
}

private final class Monitor:NSView {
    let camera=AVCaptureVideoPreviewLayer()
    override init(frame:NSRect){
        super.init(frame:frame)
        wantsLayer=true;layer?.masksToBounds=true
        camera.videoGravity = .resizeAspectFill
        layer?.addSublayer(camera)
    }
    required init?(coder:NSCoder){fatalError()}
    override func layout(){
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true)
        camera.frame=bounds;CATransaction.commit()
    }
}
private struct FinderView:NSViewRepresentable {
    let session:AVCaptureSession
    func makeNSView(context:Context)->Monitor{
        let view=Monitor(frame:.zero)
        view.camera.session=session
        if let c=view.camera.connection,c.isVideoMirroringSupported{
            c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=false
        }
        return view
    }
    func updateNSView(_ view:Monitor,context:Context){}
    static func dismantleNSView(_ v:Monitor,coordinator:()){v.camera.session=nil}
}
