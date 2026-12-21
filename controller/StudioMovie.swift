import AVFoundation
import CoreImage
import AudioToolbox
import Foundation

enum Framing:String, CaseIterable {
    case wide="16:9", tall="9:16", square="1:1", cinema="2.39:1"
    var ratio:Double {
        switch self {case .wide:return 16/9;case .tall:return 9/16;case .square:return 1;case .cinema:return 2.39}
    }
    func fit(_ w:Int,_ h:Int)->(Int,Int) {
        // Center crop, with even sizes for 4:2:0. Never upsample a phone preview.
        let y=min(Double(h),Double(w)/ratio)
        return (min(w,Int((y*ratio).rounded())) & ~1,Int(y.rounded()) & ~1)
    }
}
struct StudioError:LocalizedError {
    let message:String
    init(_ s:String){message=s}
    var errorDescription:String?{message}
}
func studioClock()->Double {CMClockGetTime(CMClockGetHostTimeClock()).seconds}

// Owned, interleaved stereo. Core Audio's input pointers expire when its callback returns.
struct MusicBlock {
    var time:Double
    let rate:Double
    var samples:[Float]
    var frames:Int{samples.count/2}
    var end:Double{time+Double(frames)/rate}
    var peak:Float {samples.reduce(Float(0)){max($0,abs($1))}}
    init(time:Double,rate:Double,samples:[Float]){
        self.time=time;self.rate=rate;self.samples=samples
    }
    init?(_ input:UnsafePointer<AudioBufferList>,_ stamp:AudioTimeStamp,_ hz:Double){
        let buffers=UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:input))
        guard let a=buffers.first, let l=a.mData?.assumingMemoryBound(to:Float.self) else{return nil}
        let stride=max(1,Int(a.mNumberChannels)),n=Int(a.mDataByteSize)/(stride*4)
        guard n>0,hz>0 else{return nil}
        let r=buffers.count>1 && buffers[1].mDataByteSize>=4*n ? buffers[1].mData?.assumingMemoryBound(to:Float.self):nil
        var data=[Float](repeating:0,count:n*2)
        for i in 0..<n{
            data[2*i]=l[stride*i]
            data[2*i+1]=stride>1 ? l[stride*i+1]:(r?[i] ?? l[i])
        }
        let host=CMClockMakeHostTimeFromSystemUnits(stamp.mHostTime).seconds
        let now=studioClock()
        let valid=stamp.mFlags.contains(.hostTimeValid) && abs(host-now)<3
        self.init(time:valid ? host:now-Double(n)/hz,rate:hz,samples:data)
    }
    func buffer(format:CMAudioFormatDescription,origin:Double,skip:Int) throws -> CMSampleBuffer {
        let count=frames-skip,bytes=count*8
        var block:CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator:nil,memoryBlock:nil,blockLength:bytes,
            blockAllocator:nil,customBlockSource:nil,offsetToData:0,dataLength:bytes,flags:0,blockBufferOut:&block)==noErr,
            let block else{throw StudioError("无法分配音乐缓冲区")}
        let result=samples.withUnsafeBytes{ ptr in
            CMBlockBufferReplaceDataBytes(with:ptr.baseAddress!.advanced(by:skip*8),blockBuffer:block,
                                           offsetIntoDestination:0,dataLength:bytes)
        }
        let start=CMTime(value:max(0,Int64(((time-origin)*rate).rounded())+Int64(skip)),timescale:Int32(rate))
        var sample:CMSampleBuffer?
        guard result==noErr,CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator:nil,dataBuffer:block,
            formatDescription:format,sampleCount:count,presentationTimeStamp:start,packetDescriptions:nil,
            sampleBufferOut:&sample)==noErr,let sample else{throw StudioError("无法建立音乐时间轴")}
        return sample
    }
}

// All entry points run on the same serial queue as the camera's video data output.
// Use capture times instead of callback times. Audio may arrive before the corresponding
// wireless video. Hold it until that part of the picture has actually reached the writer.
final class StudioMovie {
    let destination:URL
    let framing:Framing
    let delay:Double
    let context:CIContext
    private var movie:AVAssetWriter?,video:AVAssetWriterInput?,music:AVAssetWriterInput?
    private var adapter:AVAssetWriterInputPixelBufferAdaptor?
    private var format:CMAudioFormatDescription?
    private var pending=[MusicBlock]()
    private var firstMusic:Double?,origin:Double=0,rate:Double=0
    private var width=0,height=0,lastVideo = -1.0,audioEnd=0.0
    private(set) var frames=0,dropped=0,heard=false
    var duration:Double{max(0,lastVideo)}
    var recording:Bool{frames>0}
    var musicGap:Double{duration-audioEnd}
    var signalReady:Bool{firstMusic != nil}
    init(_ output:URL,framing:Framing,delayMS:Double,context:CIContext){
        destination=output;self.framing=framing;delay=delayMS/1000;self.context=context
    }
    func audio(_ chunk:MusicBlock)throws{
        if firstMusic==nil {
            guard chunk.peak>0.00015 else{return}
            firstMusic=chunk.time+delay;rate=chunk.rate
        }
        guard abs(rate-chunk.rate)<0.5 else{throw StudioError("系统音频采样率已变，请重新录制")}
        var b=chunk;b.time+=delay
        pending.append(b)
        if movie==nil {
            while let head=pending.first,b.time-head.time>3{pending.removeFirst()}
        }else{
            try flush()
            if let head=pending.first,b.time-head.time>3{throw StudioError("相机或音轨停顿过久")}
        }
    }
    private func configure(_ w:Int,_ h:Int)throws{
        (width,height)=framing.fit(w,h)
        guard width>0,height>0 else{throw StudioError("相机画幅不可用")}
        let av=try AVAssetWriter(outputURL:destination,fileType:.mov)
        let picture=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264, AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:max(3_000_000,min(42_000_000,width*height*7)),
                                              AVVideoMaxKeyFrameIntervalKey:60, AVVideoAllowFrameReorderingKey:false]])
        picture.expectsMediaDataInRealTime=true
        picture.mediaTimeScale=60000
        let pixels=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:picture,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Any]])
        var spec=AudioStreamBasicDescription(mSampleRate:rate,mFormatID:kAudioFormatLinearPCM,
            mFormatFlags:kAudioFormatFlagsNativeFloatPacked,mBytesPerPacket:8,mFramesPerPacket:1,
            mBytesPerFrame:8,mChannelsPerFrame:2,mBitsPerChannel:32,mReserved:0)
        guard CMAudioFormatDescriptionCreate(allocator:nil,asbd:&spec,layoutSize:0,layout:nil,
            magicCookieSize:0,magicCookie:nil,extensions:nil,formatDescriptionOut:&format)==noErr,let format
            else{throw StudioError("无法创建立体声音轨")}
        let sound=AVAssetWriterInput(mediaType:.audio,outputSettings:[
            AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:rate==44100 ? 44100:48000,
            AVNumberOfChannelsKey:2,AVEncoderBitRateKey:256000],sourceFormatHint:format)
        sound.expectsMediaDataInRealTime=true
        guard av.canAdd(picture),av.canAdd(sound) else{throw StudioError("系统无法编码这组画面和音乐")}
        av.add(picture);av.add(sound);av.movieFragmentInterval=CMTime(seconds:3,preferredTimescale:600)
        guard av.startWriting() else{throw av.error ?? StudioError("无法写入影片")}
        av.startSession(atSourceTime:.zero)
        movie=av;video=picture;music=sound;adapter=pixels
    }
    private func flush()throws{
        guard let track=music,let format,let movie,recording else{return}
        while let b=pending.first,b.time<origin+lastVideo+1/30 {
            if b.end<=origin+audioEnd {pending.removeFirst();continue}
            guard track.isReadyForMoreMediaData else{
                if let error=movie.error{throw error}
                return
            }
            let skip=max(0,Int(((origin+audioEnd-b.time)*rate).rounded()))
            if skip<b.frames {
                let packet=try b.buffer(format:format,origin:origin,skip:skip)
                guard track.append(packet) else{throw movie.error ?? StudioError("写入音乐失败")}
                audioEnd=packet.presentationTimeStamp.seconds+Double(b.frames-skip)/rate
                if !heard{heard=b.samples.dropFirst(2*skip).contains{abs($0)>0.00015}}
            }
            pending.removeFirst()
        }
    }
    func image(_ pixels:CVPixelBuffer,time:Double)throws{
        guard let firstMusic,time>=firstMusic,time.isFinite else{return}
        if movie==nil {try configure(CVPixelBufferGetWidth(pixels),CVPixelBufferGetHeight(pixels))}
        if frames==0{origin=time}
        let elapsed=time-origin
        guard let movie,let video,let adapter,elapsed>lastVideo else{return}
        if let error=movie.error{throw error}
        guard video.isReadyForMoreMediaData,let pool=adapter.pixelBufferPool else{dropped+=1;return}
        var out:CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&out)==kCVReturnSuccess,let out else{dropped+=1;return}
        let input=CIImage(cvPixelBuffer:pixels)
        let scale=max(CGFloat(width)/input.extent.width,CGFloat(height)/input.extent.height)
        let scaled=input.transformed(by:CGAffineTransform(scaleX:scale,y:scale))
        let frame=scaled.transformed(by:CGAffineTransform(translationX:CGFloat(width)/2-scaled.extent.midX,
                                                         y:CGFloat(height)/2-scaled.extent.midY))
        context.render(frame,to:out,bounds:CGRect(x:0,y:0,width:width,height:height),colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
        guard adapter.append(out,withPresentationTime:CMTime(seconds:elapsed,preferredTimescale:60000))
            else{throw movie.error ?? StudioError("视频帧写入失败")}
        frames+=1;lastVideo=elapsed
        try flush()
    }
    func abandon(){
        if movie?.status == .writing{movie?.cancelWriting()}
    }
    func finish(_ response:@escaping(Result<URL,Error>)->Void){
        guard let movie,let video,let music,frames>2 else{
            self.movie?.cancelWriting();response(.failure(StudioError("没有录到有效画面和音乐")));return
        }
        do{try flush()}catch{movie.cancelWriting();response(.failure(error));return}
        guard heard,audioEnd>0 else{
            movie.cancelWriting();response(.failure(StudioError("没有录到系统声音，请播放音乐并检查系统音频权限")));return
        }
        if let error=movie.error{response(.failure(error));return}
        movie.endSession(atSourceTime:CMTime(seconds:min(audioEnd,lastVideo+1/30),preferredTimescale:60000))
        video.markAsFinished();music.markAsFinished()
        let url=destination
        movie.finishWriting{
            if movie.status == .completed {response(.success(url))}
            else{response(.failure(movie.error ?? StudioError("影片未能完成保存")))}
        }
    }
}
