import Foundation
import AppKit
import zlib
import ScreenCaptureKit
import Vision

struct Line {
    let when:Double
    let end:Double
    let text:String
    let beats:[(Double,Double,Int,Int)]
    func highlight(_ seconds:Double)->Double {
        guard !beats.isEmpty else{return 1}
        let t=seconds-when
        var pos=0.0
        for (start,dur,idx,len) in beats {
            if start>t{break}
            pos=Double(idx)+Double(len)*min(1,(t-start)/max(0.01,dur))
        }
        return min(1,pos/Double(max(text.utf16.count,1)))
    }
}
struct Record {
    let id:String, title:String, artist:String, album:String, art:String, tint:String
    let duration:Double, saved:Double
    var lyrics:[Line]=[]
    var image:Data?
    var colors:[Int]=[]
    var artAttempt=0.0
}
enum Soda {
    static let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SodaMusic")
    static let queue=root.appendingPathComponent("LunaStorage/QueueCache")
    static let cache=root.appendingPathComponent("LunaCacheV2/entries.db")
    static func unzip(_ data:Data)->Data? {
        guard data.starts(with:[76,85,78,65,31,139]),data.count<8_388_608 else{return nil}
        var stream=z_stream()
        guard inflateInit2_(&stream,31,ZLIB_VERSION,Int32(MemoryLayout<z_stream>.size))==Z_OK else{return nil}
        defer{inflateEnd(&stream)}
        return data.withUnsafeBytes{ input -> Data? in
            stream.next_in=UnsafeMutablePointer(mutating:input.bindMemory(to:UInt8.self).baseAddress!.advanced(by:4))
            stream.avail_in=UInt32(input.count-4)
            var out=Data()
            var part=[UInt8](repeating:0,count:65536)
            while out.count<16_777_216 {
                let rc=part.withUnsafeMutableBufferPointer{b -> Int32 in
                    stream.next_out=b.baseAddress;stream.avail_out=UInt32(b.count)
                    return inflate(&stream,Z_NO_FLUSH)
                }
                out.append(contentsOf:part.prefix(65536-Int(stream.avail_out)))
                if rc==Z_STREAM_END{return out}
                if rc != Z_OK{return nil}
            }
            return nil
        }
    }
    static func current()->Record?{
        typealias Obj=[String:Any]
        guard let b=try? Data(contentsOf:queue),let raw=unzip(b),
            let lists=try? JSONSerialization.jsonObject(with:raw) as? [String:Obj] else{return nil}
        for list in lists.values.sorted(by:{($0["savedAt"] as? Double ?? 0)>($1["savedAt"] as? Double ?? 0)}){
            guard let key=list["lastPlayedKey"] as? String,
              let a=(list["playables"] as? [Obj])?.first(where:{$0["key"] as? String==key}),
              let id=a["id"] as? String,let title=a["name"] as? String,
              let duration=a["duration"] as? Double,duration>0 else{continue}
            let artists=(a["artists"] as? [Obj] ?? []).compactMap{$0["name"] as? String}.joined(separator:" · ")
            let album=a["album"] as? Obj
            let cover=(a["cover_url"] as? Obj) ?? (album?["url_cover"] as? Obj)
            let tint=(a["colors"] as? Obj)?["background_color"] as? Obj
            return Record(id:id,title:title,artist:artists,album:album?["name"] as? String ?? "",art:cover?["uri"] as? String ?? "",tint:tint?["rgb"] as? String ?? "AB6386",duration:duration/1000,saved:(list["savedAt"] as? Double ?? 0)/1000)
        }
        return nil
    }
    // Match a literal trackId value immediately after the local mediaDetail schema.
    // Read only its lyrics.content string, with explicit MessagePack bounds.
    static func words(_ id:String)->[Line]{
        guard (8...28).contains(id.utf8.count),id.allSatisfy({$0.isNumber}),
              let size=(try? cache.resourceValues(forKeys:[.fileSizeKey]))?.fileSize, size<192*1024*1024,
              let bytes=try? Data(contentsOf:cache) else{return []}
        let selector=Data("mediaDetail".utf8)+Data([0xa0+UInt8(id.utf8.count)])+Data(id.utf8)
        let label=Data([0xa7])+Data("content".utf8)+Data([0xb3])+Data("hide_request_lyrics".utf8)
        func string(_ index:inout Int,_ limit:Int)->Range<Int>?{
            guard index<limit else{return nil}
            let tag=bytes[index];index+=1
            var n=0
            if tag>=0xa0 && tag<=0xbf{n=Int(tag&31)}
            else if (0xd9...0xdb).contains(tag){
                let count=1<<Int(tag-0xd9)
                guard index+count<=limit else{return nil}
                for _ in 0..<count {n=n*256+Int(bytes[index]);index+=1}
            }else{return nil}
            guard n<512_000,index+n<=limit else{return nil}
            defer{index+=n}
            return index..<(index+n)
        }
        var last=bytes.count
        while let hit=bytes.range(of:selector,options:.backwards,in:0..<last){
            last=hit.lowerBound
            let start=hit.upperBound
            let ceiling=min(bytes.count,start+512_000)
            let end=bytes.range(of:Data("resourceId".utf8),in:start..<ceiling)?.lowerBound ?? ceiling
            guard let found=bytes.range(of:label,in:start..<end) else{continue}
            let keys=Int(bytes[found.lowerBound-1])-0x90
            guard keys>=2 && keys<=14 else{continue}
            var index=found.upperBound
            for _ in 2..<keys{if string(&index,end)==nil {index=end;break}}
            guard let range=string(&index,end),let krc=String(data:bytes.subdata(in:range),encoding:.utf8) else{continue}
            let parsed=parse(krc)
            if !parsed.isEmpty{return parsed}
        }
        return []
    }
    private static let tokens=try! NSRegularExpression(pattern:#"<(\d+),(\d+),[^>]*>([^<]*)"#)
    static func parse(_ text:String)->[Line]{
        var lines=[Line]()
        for s in text.components(separatedBy:.newlines){
            guard s.hasPrefix("["),let close=s.firstIndex(of:"]") else{continue}
            let header=String(s[s.index(after:s.startIndex)..<close])
            let fields=header.split(separator:",")
            let rest=String(s[s.index(after:close)...])
            var words="", time=0.0,length=8.0
            var beats=[(Double,Double,Int,Int)]()
            if fields.count==2,let ms=Double(fields[0]),let len=Double(fields[1]){
                time=ms/1000;length=len/1000
                let src=rest as NSString
                for token in tokens.matches(in:rest,range:NSRange(location:0,length:src.length)){
                    let piece=src.substring(with:token.range(at:3))
                    let start=(Double(src.substring(with:token.range(at:1))) ?? 0)/1000
                    let dur=(Double(src.substring(with:token.range(at:2))) ?? 0)/1000
                    beats.append((start,dur,words.utf16.count,piece.utf16.count));words+=piece
                }
                if beats.isEmpty{words=rest}
            }else{
                let a=header.split(separator:":")
                guard a.count==2,let m=Double(a[0]),let sec=Double(a[1]) else{continue}
                time=m*60+sec;words=rest
            }
            guard !words.trimmingCharacters(in:.whitespaces).isEmpty,words.count<350,time>=0,time.isFinite else{continue}
            lines.append(Line(when:time,end:time+length,text:words.trimmingCharacters(in:.whitespaces),beats:beats))
        }
        return lines.sorted{$0.when<$1.when}
    }
    static func cover(_ uri:String) async -> Data?{
        guard uri.count<180,uri.hasPrefix("tos-"),!uri.contains(".."),uri.range(of:#"^[\w/-]+$"#,options:.regularExpression) != nil else{return nil}
        let cfg=URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies=false;cfg.timeoutIntervalForRequest=6;cfg.timeoutIntervalForResource=9
        let client=URLSession(configuration:cfg)
        defer{client.finishTasksAndInvalidate()}
        for host in ["p3-luna","p6-luna"]{
            guard let url=URL(string:"https://"+host+".douyinpic.com/img/"+uri+"~tplv-b829550vbb-resize:480:480.jpeg"),
                let (data,response)=try? await client.data(from:url),
                (response as? HTTPURLResponse)?.statusCode==200,data.count<800_000,
                let src=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(src)>0 else{continue}
            return data
        }
        return nil
    }
    static func swatches(_ data:Data?,_ tint:String)->[Int]{
        var colors=[Int]()
        let fallback=Int(tint,radix:16) ?? 0xB66396
        if let data,let src=CGImageSourceCreateWithData(data as CFData,nil),let img=CGImageSourceCreateImageAtIndex(src,0,nil){
            var pixels=[UInt8](repeating:0,count:32*32*4)
            pixels.withUnsafeMutableBytes { b in
                guard let ctx=CGContext(data:b.baseAddress,width:32,height:32,bitsPerComponent:8,bytesPerRow:128,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return}
                ctx.interpolationQuality = .medium;ctx.draw(img,in:CGRect(x:0,y:0,width:32,height:32))
            }
            var votes=[Int:Double]()
            for i in stride(from:0,to:pixels.count,by:4){
                let r=Int(pixels[i]),g=Int(pixels[i+1]),b=Int(pixels[i+2])
                let hi=max(r,g,b),lo=min(r,g,b)
                if hi<42 || lo>226{continue}
                let bin=((r/32*32+16)<<16) | ((g/32*32+16)<<8) | (b/32*32+16)
                votes[bin,default:0]+=0.2+pow(Double(hi-lo)/60,1.6)
            }
            func delta(_ a:Int,_ b:Int)->Int{[0,8,16].reduce(0){v,i in v+abs(((a>>i)&255)-((b>>i)&255))}}
            if let first=votes.max(by:{$0.value<$1.value})?.key {
                colors.append(first)
                let top=votes[first] ?? 0
                func score(_ key:Int)->Double{
                    let dist=Double(delta(key,first))
                    return sqrt(votes[key] ?? 0)*pow(dist,1.62)
                }
                let pool=votes.keys.filter{delta($0,first)>115 && (votes[$0] ?? 0)>top*0.026}
                if let accent=pool.max(by:{score($0)<score($1)}) {colors.append(accent)}
            }
        }
        if colors.isEmpty {colors=[fallback]}
        if colors.count==1 {colors.append(fallback)}
        return colors
    }
}
