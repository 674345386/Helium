import AppKit
func report(_ s:String){print(s)}
@main struct ClockCheck {
 static func main() async{
    _=NSApplication.shared
    let deck=SongDeck.shared
    var n=0
    deck.begin{data,cover in
        n+=1
        if n%10==0 || cover != nil {
            print(deck.sync,Int(deck.seconds),deck.line.count,cover?.count ?? 0)
        }
    }
    try? await Task.sleep(nanoseconds:6_000_000_000)
    deck.stop()
 }
}
