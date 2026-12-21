"""Run only when Helium has the foreground and the regular controller is disconnected."""
from concurrent.futures import ThreadPoolExecutor
import subprocess as sp,sys,os,time,math,select,socket,struct,statistics,collections
from pathlib import Path
os.chdir(Path(__file__).parent)
if not os.environ.get('HELIUM_DEVICE'):
    sys.exit('Set HELIUM_DEVICE to the paired projector serial from adb devices')
prefix=[os.getenv('HELIUM_ADB', 'adb'), '-s', os.environ['HELIUM_DEVICE']]
def adb(*args):return sp.check_output(prefix+list(args),timeout=9)
def check():
    assert b'local.cppeng.helium' in adb('shell','dumpsys window windows |grep mCurrentFocus'), 'Helium not in foreground'
def fps():
    s=adb('shell','dumpsys SurfaceFlinger --latency "SurfaceView - local.cppeng.helium/local.cppeng.helium.Helium#0"')
    v=[int(x.split()[1]) for x in s.splitlines() if len(x.split())==3 and 0<int(x.split()[1])<9e18]
    v=v[-55:]
    return round((len(v)-1)*1e9/(v[-1]-v[0]),2) if len(v)>20 else 0
def capture(i):
    check()
    raw=adb('exec-out','screencap','-p')
    data=raw[raw.index(b'\x89PNG'):]
    name='stage/wall%d.jpg'%i
    sp.run(['ffmpeg','-v','error','-y','-i','pipe:','-vf','scale=1280:720','-frames:v','1','-q:v','2',name],input=data,check=True)
    px=sp.check_output(['ffmpeg','-v','error','-i',name,'-vf','scale=320:180','-f','rawvideo','-pix_fmt','rgb24','-'])
    logo=0; white=0
    for j in range(0,len(px),3):
        if min(px[j:j+3])>205:
            white+=1
            if 108<=j//3%320<212 and 82<=j//3//320<98:logo+=1
    return (logo,round(white/576,2))
def verify(seq):
    check()
    assert b'helium.light.v2' not in adb('forward','--list'), 'Helium already controlled'
    port=adb('forward','tcp:0','localabstract:helium.light.v2').strip().decode()
    try:
        with socket.create_connection(('127.0.0.1',int(port)),timeout=3) as sock:
            assert sock.recv(1)==b'H'
            for i in seq:
                name='classic prism silk bloom orbit'.split()[i]
                t0=time.monotonic()
                responses=[]
                while (t:=time.monotonic()-t0)<4.1:
                    beat=math.exp(-6.0*(t%.72))
                    # No sound is played. A level sweep tests the same receiver as the live tap.
                    sock.sendall(bytes([int(175*beat),int(99+66*math.sin(t*2.1)),int(68*beat),int(154*beat),72,i,158,50]))
                    if select.select([sock],[],[],.033)[0]:
                        msg=sock.recv(10)
                        if not msg:raise RuntimeError('Disconnected')
                        responses+=list(msg)
                rate=fps()
                assert responses[-3:]==[65+i]*3,(name,responses)
                if os.getenv('TIMINGS'):
                    print(name,'ack',responses[-1]-65,'fps',rate,flush=True);continue
                with ThreadPoolExecutor(1) as pool:
                    frame=pool.submit(capture,i)
                    while not frame.done():
                        sock.sendall(bytes([92,64,31,0,72,i,158,50]))
                        if select.select([sock],[],[],.066)[0]:
                            if not sock.recv(12):raise RuntimeError('Link interrupted during readback')
                    text,white=frame.result()
                print(name,'ack',responses[-1]-65,'fps',rate,'logoPixels',text,'white%',white,flush=True)
                assert text>80 and white<16
    finally:
        adb('forward','--remove','tcp:'+port)
if __name__=='__main__':verify([int(x) for x in sys.argv[1:]] or [1,2,3,4,0])
