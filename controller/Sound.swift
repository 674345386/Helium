import Foundation
import CoreAudio
import AudioToolbox
import os

// The projection sender only receives a 32-bit meter value. Studio owns its own local tap.
final class Pulse {
    private let meter = OSAllocatedUnfairLock(initialState: UInt32(0))
    private var dc=0.0,lo=0.0,bass=0.0,mid=0.0,body=0.0
    private var lows=0.0,mids=0.0,highs=0.0
    private var count=0,clock=0.0
    private var slow=0.0,fast=0.0,hit=0.0,ref=0.095,hold=0.0
    private var d=0.0,b=0.0,m=0.0,window=0
    init(rate:Double) {
        func coeff(_ f:Double)->Double {1-exp(-2*Double.pi*f/rate)}
        d=coeff(24); b=coeff(186); m=coeff(2500); window=max(32,Int(rate*0.010))
    }
    func packet()->UInt32 { meter.withLock { $0 } }
    func accept(_ ptr:UnsafePointer<AudioBufferList>){
        let list=UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:ptr))
        guard let a=list.first,let p=a.mData?.assumingMemoryBound(to:Float.self) else{return}
        let stride=max(1,Int(a.mNumberChannels)), frames=Int(a.mDataByteSize)/(stride*4)
        let q=list.count>1 && list[1].mDataByteSize>=frames*4 ? list[1].mData?.assumingMemoryBound(to:Float.self) : nil
        for i in 0..<frames {
            let j=i*stride
            let x=p[j],y=stride>1 ? p[j+1] : (q?[i] ?? x)
            add(Double((x+y)*0.5))
        }
    }
    func add(_ x:Double) {
        guard x.isFinite else{return}
        dc+=d*(x-dc);let centered=x-dc
        lo+=b*(centered-lo);bass+=b*(lo-bass)
        mid+=m*(centered-mid);body+=m*(mid-body)
        let vocal=body-bass, treble=centered-mid
        lows+=bass*bass;mids+=vocal*vocal;highs+=treble*treble
        count+=1
        guard count>=window else{return}
        let n=Double(count)
        let a=sqrt(lows/n),v=sqrt(mids/n),h=sqrt(highs/n)
        count=0;lows=0;mids=0;highs=0
        let rms=max(a,max(v*0.82,h*1.85))
        ref=max(0.006,max(ref*0.99932,rms))
        let gate=min(1,max(0,(rms-0.00018)*1600))
        let scale=gate/ref
        fast+=(a-fast)*0.55;slow+=(a-slow)*0.045
        let onset=(fast-slow)*scale
        hold-=0.01;hit *= 0.942
        if onset>0.092 && hold<=0 {
            hit=max(hit,min(1,(onset-0.053)*2.4));hold=0.16
        }
        func byte(_ x:Double)->UInt32 {UInt32(min(1,max(0,x))*255+0.5)}
        let val=(byte(a*scale*1.04)<<24) | (byte(v*scale*0.96)<<16) | (byte(h*scale*2.64)<<8) | byte(hit*gate)
        _=meter.withLockIfAvailable{$0=val}
    }
}

enum SoundIssue:LocalisedFailure {
    case setup(OSStatus)
    var message:String { switch self {case .setup(let e): return "未接入系统音频（\(e)），请在隐私设置中允许录制系统音频。"} }
}
protocol LocalisedFailure:LocalizedError { var message:String { get } }
extension LocalisedFailure {var errorDescription:String? {message}}

final class SystemSound {
    private var tap=AudioObjectID(0), device=AudioObjectID(0)
    private var proc:AudioDeviceIOProcID?
    private var dsp:Pulse?
    func packet()->UInt32 { dsp?.packet() ?? 0 }
    func start(onInput:((UnsafePointer<AudioBufferList>,AudioTimeStamp,Double)->Void)?=nil) throws {
        stop()
        func check(_ s:OSStatus) throws {if s != noErr {throw SoundIssue.setup(s)}}
        let desc=CATapDescription(stereoGlobalTapButExcludeProcesses:[])
        desc.name="Helium · 音乐律动"
        desc.uuid=UUID()
        desc.isPrivate=true
        desc.muteBehavior = .unmuted
        do{
            try check(AudioHardwareCreateProcessTap(desc,&tap))
            var a=AudioObjectPropertyAddress(mSelector:kAudioTapPropertyFormat,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
            var fmt=AudioStreamBasicDescription(), length=UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            try check(AudioObjectGetPropertyData(tap,&a,0,nil,&length,&fmt))
            guard fmt.mSampleRate>0,fmt.mBitsPerChannel==32,fmt.mFormatFlags & kAudioFormatFlagIsFloat != 0 else{throw SoundIssue.setup(-50)}
            let sub:[String:Any]=[kAudioSubTapUIDKey:desc.uuid.uuidString,kAudioSubTapDriftCompensationKey:true]
            let aggregate:[String:Any]=[
                kAudioAggregateDeviceNameKey:"Helium · Audio",
                kAudioAggregateDeviceUIDKey:"local.cppeng.helium."+UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey:true,
                kAudioAggregateDeviceTapAutoStartKey:true,
                kAudioAggregateDeviceTapListKey:[sub]
            ]
            try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary,&device))
            let analyzer=Pulse(rate:fmt.mSampleRate)
            dsp=analyzer
            let hz=fmt.mSampleRate
            try check(AudioDeviceCreateIOProcIDWithBlock(&proc,device,nil){ _,data,time,_,_ in
                if let onInput {onInput(data,time.pointee,hz)}
                else {analyzer.accept(data)}
            })
            try check(AudioDeviceStart(device,proc))
        }catch {stop();throw error}
    }
    func stop(){
        if let p=proc {AudioDeviceStop(device,p);AudioDeviceDestroyIOProcID(device,p)}
        proc=nil
        if device != 0 {AudioHardwareDestroyAggregateDevice(device);device=0}
        if tap != 0 {AudioHardwareDestroyProcessTap(tap);tap=0}
        dsp=nil
    }
    deinit{stop()}
}
