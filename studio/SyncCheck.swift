import AVFoundation
import CoreImage

@main struct SyncCheck {
    static func main()throws{
        let output=URL(fileURLWithPath:CommandLine.arguments[1])
        let ctx=CIContext()
        let take=StudioMovie(output,framing:.tall,delayMS:0,context:ctx)
        let start=46321.875
        func pixels(_ bright:Bool)->CVPixelBuffer{
            var src:CVPixelBuffer?
            CVPixelBufferCreate(nil,1280,720,kCVPixelFormatType_32BGRA,
                [kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Any]] as CFDictionary,&src)
            let color=CIColor(red:bright ? 0.9:0.07,green:bright ? 0.73:0.06,blue:0.13)
            ctx.render(CIImage(color:color),to:src!)
            return src!
        }
        let dark=pixels(false),bright=pixels(true)
        // PCM is delivered 160 ms before the matching camera frame.
        var frame=0
        for tick in 0..<220 {
            var pcm=[Float]()
            for j in 0..<480 {
                let sample=Float(0.18*sin(Double(tick*480+j)*2*Double.pi*(tick<100 ? 440:880)/48000))
                pcm.append(sample);pcm.append(sample)
            }
            try take.audio(MusicBlock(time:start+Double(tick)/100,rate:48000,samples:pcm))
            if frame<60 && (tick-16)*30>=frame*100 {
                try take.image(frame<30 ? dark:bright,time:start+Double(frame)/30)
                frame+=1
                Thread.sleep(forTimeInterval:0.011)
            }
        }
        let done=DispatchSemaphore(value:0)
        take.finish{result in
            switch result{
            case .success:print("frames",take.frames,"dropped",take.dropped,"audio lead ms",-take.musicGap*1000)
            case .failure(let error):fatalError(error.localizedDescription)
            }
            done.signal()
        }
        precondition(done.wait(timeout:.now()+8) == .success)
    }
}
