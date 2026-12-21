import Foundation
import Darwin

struct LinkFailure:LocalisedFailure {
    var message:String
    init(_ s:String){message=s}
}

// The H3S advertises the same MediaRenderer UUID across DHCP lease changes.
enum ProjectorDiscovery {
    static func isLocal(_ ip:String) -> Bool {
        let p=ip.split(separator:".").compactMap{UInt8($0)}
        guard p.count==4, p.map({String($0)}).joined(separator:".")==ip else{return false}
        return p[0]==10 || (p[0]==192 && p[1]==168) || (p[0]==172 && (16...31).contains(p[1]))
    }

    static func resolve(_ target:String, pinned:String?) -> (ip:String,id:String?) {
        let fallback=(target,pinned)
        let socketFD=Darwin.socket(AF_INET,SOCK_DGRAM,0)
        guard socketFD>=0 else{return fallback}
        defer{Darwin.close(socketFD)}
        var dst=sockaddr_in()
        dst.sin_len=UInt8(MemoryLayout<sockaddr_in>.size)
        dst.sin_family=sa_family_t(AF_INET)
        dst.sin_port=UInt16(1900).bigEndian
        dst.sin_addr.s_addr=inet_addr("239.255.255.250")
        let service="urn:schemas-upnp-org:device:MediaRenderer:1"
        let query=Data("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\nST: \(service)\r\n\r\n".utf8)
        let sent=withUnsafePointer(to:&dst){ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1){addr in
                query.withUnsafeBytes{sendto(socketFD,$0.baseAddress,$0.count,0,addr,socklen_t(MemoryLayout<sockaddr_in>.size))}
            }
        }
        guard sent==query.count else{return fallback}
        let end=ProcessInfo.processInfo.systemUptime+1.35
        var item=pollfd(fd:socketFD,events:Int16(POLLIN),revents:0)
        var buffer=[UInt8](repeating:0,count:4096)
        while ProcessInfo.processInfo.systemUptime<end {
            let ms=max(1,Int32((end-ProcessInfo.processInfo.systemUptime)*1000))
            guard poll(&item,1,ms)>0 else{break}
            var peer=sockaddr_in(), len=socklen_t(MemoryLayout<sockaddr_in>.size)
            let n=withUnsafeMutablePointer(to:&peer){p in
                p.withMemoryRebound(to:sockaddr.self,capacity:1){recvfrom(socketFD,&buffer,4096,MSG_DONTWAIT,$0,&len)}
            }
            guard n>0 else{break}
            let ip=String(cString:inet_ntoa(peer.sin_addr))
            let reply=String(decoding:buffer.prefix(n),as:UTF8.self).lowercased()
            guard isLocal(ip),reply.hasPrefix("http/1.1 200"),
                  let usn=reply.split(whereSeparator:{$0.isNewline}).first(where:{$0.hasPrefix("usn:")}) else{continue}
            let fields=usn.dropFirst(4).trimmingCharacters(in:.whitespaces).components(separatedBy:"::")
            guard fields.count==2,fields[1]==service.lowercased(),fields[0].hasPrefix("uuid:"),
                  pinned.map({$0==fields[0]}) ?? (ip==target) else{continue}
            // Only use the packet source, never fetch a URL supplied by a responder.
            return (ip,fields[0])
        }
        return fallback
    }
}

final class ProjectionLink {
    // Finder-launched apps do not inherit a shell's PATH.
    static let tool: URL? = {
        let files = FileManager.default
        let override = ProcessInfo.processInfo.environment["HELIUM_ADB"]
        let sdk = files.homeDirectoryForCurrentUser.appendingPathComponent("Library/Android/sdk/platform-tools/adb").path
        let paths = override.map { [$0] } ?? [sdk, "/opt/homebrew/bin/adb", "/usr/local/bin/adb"]
        return paths.first(where: { $0.hasPrefix("/") && files.isExecutableFile(atPath: $0) })
            .map { URL(fileURLWithPath: $0) }
    }()
    var host:String
    private var port=""
    private var fd:Int32 = -1
    private var lastAck=0.0
    init(_ target:String) {
        host=target+":5555"
    }
    func adb(_ args:[String],connect:Bool=false,deadline:Double=16) throws -> String {
        let proc=Process(),out=Pipe()
        guard let tool = Self.tool else {
            throw LinkFailure("请先安装 Android SDK Platform-Tools，或用 HELIUM_ADB 指定 adb 的绝对路径。")
        }
        proc.executableURL=tool
        proc.arguments=connect ? args : ["-s",host]+args
        proc.standardInput=FileHandle.nullDevice; proc.standardOutput=out
        proc.standardError=FileHandle.nullDevice
        try proc.run()
        let timer=DispatchWorkItem {if proc.isRunning{proc.terminate()}}
        DispatchQueue.global().asyncAfter(deadline:.now()+deadline,execute:timer)
        defer{timer.cancel()}
        let data=out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus==0 else{throw LinkFailure("无法连接 \(host)，请检查极米的 IP 和网络调试。")}
        return String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
    }
    func open(show:Bool) throws {
        if (try? adb(["get-state"])) != "device" {_=try adb(["connect",host],connect:true)}
        guard try adb(["shell","getprop ro.product.model"]).contains("XGIMI") else{throw LinkFailure("未找到极米投影仪")}
        guard try adb(["shell","pm path local.cppeng.helium"]).contains("package:") else{throw LinkFailure("请先安装极米端的 Helium 应用")}
        if show {
            let reply=try adb(["shell","am start -W -n local.cppeng.helium/.Helium"],deadline:15)
            guard reply.contains("Status: ok") || reply.contains("Activity not started") else {throw LinkFailure("光息未打开，请再试一次。")}
        }
        let local=try adb(["forward","tcp:0","localabstract:helium.light.v2"])
        guard let p=UInt16(local),p>0 else{throw LinkFailure("无法建立本机节奏连接")}
        port=local
        for _ in 0..<12 {
            fd=Darwin.socket(AF_INET,SOCK_STREAM,0)
            guard fd>=0 else{break}
            var yes:Int32=1
            setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,socklen_t(MemoryLayout.size(ofValue:yes)))
            var wait=timeval(tv_sec:0,tv_usec:480000)
            setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&wait,socklen_t(MemoryLayout.size(ofValue:wait)))
            setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&wait,socklen_t(MemoryLayout.size(ofValue:wait)))
            var address=sockaddr_in()
            address.sin_len=UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family=sa_family_t(AF_INET)
            address.sin_port=p.bigEndian
            address.sin_addr.s_addr=inet_addr("127.0.0.1")
            let ok=withUnsafePointer(to:&address){ ptr in ptr.withMemoryRebound(to:sockaddr.self,capacity:1){Darwin.connect(fd,$0,socklen_t(MemoryLayout<sockaddr_in>.size))}}
            var byte:UInt8=0
            if ok==0 && recv(fd,&byte,1,0)==1 && byte==72 {
                lastAck=ProcessInfo.processInfo.systemUptime
                return
            }
            Darwin.close(fd);fd = -1
            Thread.sleep(forTimeInterval:0.19)
        }
        closeLink()
        throw LinkFailure("请在极米上打开光息，再连接。")
    }
    private(set) var displayed:Int = -1
    private(set) var layout:Int = -1
    private func frame(_ type:UInt32,_ payload:Data)->Bool{
        guard !payload.isEmpty,payload.count<800000,fd>=0 else{return false}
        var head=((UInt64(payload.count)<<32)|UInt64(type)).bigEndian
        var packet=withUnsafeBytes(of:&head){Data($0)}
        packet.append(payload)
        return packet.withUnsafeBytes { buffer in
            guard let start=buffer.baseAddress else{return false}
            var written=0
            while written<buffer.count{
                let result=Darwin.send(fd,start.advanced(by:written),buffer.count-written,0)
                if result<=0{return false}
                written+=result
            }
            return true
        }
    }
    func metadata(_ info:Data,_ cover:Data?) -> Bool {
        guard frame(0x4d455441,info) else{return false}
        if let cover {return frame(0x4a504547,cover)}
        return true
    }
    func send(_ packet:UInt32,scene:Int,glide:Double)->Bool {
        guard fd>=0 else{return false}
        let pick=UInt64(scene&255)<<16
        let speed=UInt64((glide*255).rounded())<<8
        let control=UInt64(0x48000032) | pick | speed
        var data=((UInt64(packet)<<32)|control).bigEndian
        var ack:UInt8=0
        let now=ProcessInfo.processInfo.systemUptime
        let n=recv(fd,&ack,1,MSG_DONTWAIT)
        if n==1 && (65...94).contains(ack) {lastAck=now;displayed=(Int(ack)-65)%5;layout=(Int(ack)-65)/5}
        guard n != 0,now-lastAck<2.2 else{return false}
        return Darwin.send(fd,&data,8,MSG_DONTWAIT)==8
    }
    func closeLink(exit:Bool=false){
        if fd>=0 {Darwin.close(fd);fd = -1}
        if !port.isEmpty {
            _=try? adb(["forward","--remove","tcp:"+port],deadline:2)
            port=""
        }
        if exit {
            _=try? adb(["shell","if dumpsys window windows | grep mCurrentFocus | grep -qF local.cppeng.helium; then input keyevent 4; fi"],deadline:2)
        }
    }
    deinit{closeLink()}
}
