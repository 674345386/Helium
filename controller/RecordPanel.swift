import SwiftUI
import AppKit

struct RecordStrip:View{
    @ObservedObject var deck=SongDeck.shared
    let active:Bool
    let tint:Color
    @State var adjust=false
    var body:some View{
        VStack(spacing:9){
            HStack(spacing:3){
                ForEach(0..<6,id:\.self){i in
                    Button{deck.setMode(i)} label:{
                        Text(["光息","黑胶","沉浸歌词","液态专辑","纯光影",deck.mode==5 ? "越框 ↻":"越框"][i])
                            .font(.system(size:12,weight:deck.mode==i ? .semibold:.medium))
                            .frame(maxWidth:.infinity,minHeight:27)
                            .foregroundStyle(deck.mode==i ? graphite:pearl.opacity(0.78))
                            .background(deck.mode==i ? tint:.clear,in:Capsule())
                            .contentShape(Capsule())
                    }.buttonStyle(.plain)
                        .help(["原有字标与实时光效","唱片旋转，右侧同步歌词","放大当前歌词","封面悬浮，歌词置底","隐藏文字，跟随封面配色","贴合实体画框，封套滑出后展开黑胶。再点一次重播开场"][i])
                }
            }.padding(3).background(.white.opacity(0.07),in:Capsule())
            if deck.mode != 0 && active {
                HStack(spacing:9){
                    if let cover=deck.picture {
                        Image(nsImage:cover).resizable().scaledToFill().frame(width:34,height:34).clipShape(RoundedRectangle(cornerRadius:5))
                    }else{Image(systemName:"music.note").frame(width:34,height:34)}
                    VStack(alignment:.leading,spacing:3){
                        Text(deck.song.map{$0.title+"  ·  "+$0.artist} ?? "等待汽水音乐").font(.system(size:12,weight:.medium)).lineLimit(1)
                        Text(deck.mode==4 ? "投影只显示光效":(deck.line.isEmpty ? ((deck.song?.lyrics.isEmpty ?? false) ? "当前曲目没有可用的同步歌词":"等待下一句"):deck.line))
                            .font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    if deck.mode != 4 {
                        Button{adjust.toggle()}label:{
                            VStack(alignment:.trailing,spacing:3){
                                HStack(spacing:4){
                                    Text(String(format:"%02d:%02d",Int(deck.seconds)/60,Int(deck.seconds)%60))
                                    Image(systemName:"slider.horizontal.3")
                                }.monospacedDigit()
                                Text(deck.sync).foregroundStyle(deck.clockGranted ? tint:Color.orange)
                            }.font(.system(size:10.5))
                        }.buttonStyle(.plain).popover(isPresented:$adjust){
                            VStack(alignment:.leading,spacing:13){
                                HStack{
                                    Text("歌词偏移").font(.headline)
                                    Spacer()
                                    Text(String(format:"%+.1f 秒",deck.offset)).monospacedDigit()
                                }
                                Slider(value:$deck.offset,in:-5...5,step:0.1)
                                Text("向右调会提前显示歌词。换歌时自动归零。").font(.caption).foregroundStyle(.secondary)
                                if !deck.clockGranted{
                                    Text("允许屏幕录制后，仅识别汽水音乐播放条的时间。没有授权时使用估算进度。").font(.caption).fixedSize(horizontal:false,vertical:true)
                                    Button("打开屏幕录制权限"){if let u=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"){NSWorkspace.shared.open(u)}}
                                }
                                Button("恢复默认"){deck.offset=0}
                            }.frame(width:248).padding(16)
                        }
                    }else{
                        HStack(spacing:4){
                            ForEach(Array((deck.song?.colors ?? []).enumerated()),id:\.offset){_,v in
                                Circle().fill(Color(red:Double(v>>16)/255,green:Double(v>>8&255)/255,blue:Double(v&255)/255)).frame(width:15,height:15)
                            }
                        }
                    }
                }
            }
        }
    }
}
