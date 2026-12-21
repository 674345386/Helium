package local.cppeng.helium;

import android.app.Activity;
import android.os.Bundle;
import android.view.*;
import android.widget.FrameLayout;
import org.json.JSONObject;
import android.opengl.*;
import android.graphics.*;
import android.net.LocalSocket;
import android.net.LocalServerSocket;
import android.util.Log;
import java.io.*;
import java.nio.*;
import java.util.concurrent.atomic.AtomicInteger;
import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;
import static android.opengl.GLES30.*;

public final class Helium extends Activity implements GLSurfaceView.Renderer, Choreographer.FrameCallback {
    private GLSurfaceView screen;
    private Now nowPlaying;
    private float[] tints={.6f,.3f,.5f,.4f,.45f,.75f};
    private void approach(int i,int rgb,double dt){
        float factor=(float)(1-Math.exp(-dt/.99));
        for(int j=0;j<3;j++){
            float target=((rgb>>(16-8*j))&255)/255f;
            tints[i+j]+=(target-tints[i+j])*factor;
        }
    }
    private String socketName="helium.light.v2";
    private volatile LocalServerSocket server;
    private volatile LocalSocket receiver;
    private volatile int signal;
    private volatile long lastPacket;
    private final AtomicInteger version=new AtomicInteger();
    private long lastVsync;
    private int flow,mark,light,w,h;
    private int fw=640,fh=360, finish;
    private int[] programs=new int[5];
    private int[] widths={512,496,448,464,432};
    private int[] scenes=new int[2],fbos=new int[2];
    private int current=0, slot=0;
    private volatile int requested=1, shown=1, speed=170;
    private float blend=1;
    private boolean first=true;
    private double rate=1.,slide=0.,momentum=0.,speedOfHit=0.,lastPulse=0.,tail=0.,sustain=.32;

    private long nanos=0;
    private double time=0, travel=0;
    private final float[] music=new float[4];
    private long statTime; private int frames; private float peak;
    private void hideUI(){
        getWindow().getDecorView().setSystemUiVisibility(5894);
    }
    public void onCreate(Bundle b){
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        screen=new GLSurfaceView(this);
        screen.setEGLContextClientVersion(3);
        screen.getHolder().setFixedSize(1280,720);
        screen.setEGLConfigChooser(8,8,8,8,0,0);
        screen.setPreserveEGLContextOnPause(true);
        screen.setRenderer(this);
        screen.setRenderMode(GLSurfaceView.RENDERMODE_WHEN_DIRTY);
        FrameLayout root=new FrameLayout(this);
        root.addView(screen,new FrameLayout.LayoutParams(-1,-1));
        nowPlaying=new Now(this);
        root.addView(nowPlaying,new FrameLayout.LayoutParams(-1,-1));
        setContentView(root);
        hideUI();
    }
    public void onWindowFocusChanged(boolean focus){super.onWindowFocusChanged(focus); if(focus) hideUI();}
    public void onResume(){
        super.onResume();screen.onResume();hideUI();
        Choreographer.getInstance().postFrameCallback(this);
        final int id=version.incrementAndGet();
        new Thread(()->listen(id),"HeliumSpectrum").start();
    }
    public void onPause(){
        version.incrementAndGet();
        Choreographer.getInstance().removeFrameCallback(this);
        try{if(receiver!=null)receiver.close();}catch(Exception ignored){}
        try{if(server!=null)server.close();}catch(Exception ignored){}
        lastPacket=0;nowPlaying.reset();
        screen.onPause();super.onPause();
    }
    public void doFrame(long n){
        if(n-lastVsync>26500000){screen.requestRender();lastVsync=n;}
        Choreographer.getInstance().postFrameCallback(this);
    }
    private void listen(int id){
        while(version.get()==id){
            try {
                LocalServerSocket s=new LocalServerSocket(socketName);
                server=s;
                try {
                    while(version.get()==id){
                        LocalSocket c=s.accept();
                        receiver=c;
                        try {
                            int uid=c.getPeerCredentials().getUid();
                            if(uid!=2000 && uid!=0)continue;
                            c.setSoTimeout(3500);
                            DataInputStream input=new DataInputStream(c.getInputStream());
                            OutputStream ack=c.getOutputStream();
                            ack.write(72);
                            int count=0;
                            while(version.get()==id){
                                int packet=input.readInt();
                                int control=input.readInt();
                                if(control==0x4d455441 || control==0x4a504547){
                                    if(packet<1 || packet>800000)break;
                                    byte[] data=new byte[packet];input.readFully(data);
                                    if(control==0x4d455441){
                                        if(packet>16000)break;
                                        try{
                                            JSONObject o=new JSONObject(new String(data,"UTF-8"));
                                            runOnUiThread(()->{if(id==version.get())nowPlaying.update(o);});
                                        }catch(Exception ignored){}
                                    }else{
                                        BitmapFactory.Options opts=new BitmapFactory.Options();
                                        opts.inJustDecodeBounds=true;
                                        BitmapFactory.decodeByteArray(data,0,data.length,opts);
                                        if(opts.outWidth<=1024 && opts.outHeight<=1024 && opts.outWidth>0 && opts.outHeight>0){
                                            Bitmap art=BitmapFactory.decodeByteArray(data,0,data.length);
                                            if(art!=null){Bitmap wash=nowPlaying.prepare(art);runOnUiThread(()->{if(id==version.get())nowPlaying.album(art,wash);});}
                                        }
                                    }
                                    continue;
                                }
                                if((control&0xff0000ff)!=0x48000032)break;
                                int scene=(control>>16)&255;
                                if(scene<5)requested=scene;
                                speed=(control>>8)&255;
                                signal=packet;lastPacket=System.nanoTime();
                                if(++count%8==1)ack.write(65+shown+5*nowPlaying.mode);
                            }
                        } catch(IOException done){} finally{c.close();runOnUiThread(()->{if(id==version.get())nowPlaying.reset();});}
                    }
                } finally {s.close();}
            } catch (IOException e){
                if(version.get()==id)try{Thread.sleep(350);}catch(Exception ignored){}
            }
        }
    }
    private byte[] asset(String path){
        try(InputStream input=getAssets().open(path)){
            ByteArrayOutputStream result=new ByteArrayOutputStream();
            byte[] buf=new byte[32768];int n;
            while((n=input.read(buf))>0)result.write(buf,0,n);
            return result.toByteArray();
        }catch(IOException e){throw new RuntimeException(e);}
    }
    private int shader(int type,String code){
        int s=glCreateShader(type);glShaderSource(s,code);glCompileShader(s);
        int[] ok=new int[1];glGetShaderiv(s,GL_COMPILE_STATUS,ok,0);
        if(ok[0]==0)throw new RuntimeException(glGetShaderInfoLog(s));
        return s;
    }
    private int program(String path){
        int vs=shader(GL_VERTEX_SHADER,"#version 300 es\nout vec2 uv;void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(2.*uv-1.,0.,1.);}");
        int fs=shader(GL_FRAGMENT_SHADER,new String(asset("common.glsl"))+new String(asset("gallery.glsl"))+new String(asset(path)));
        int p=glCreateProgram();glAttachShader(p,vs);glAttachShader(p,fs);glLinkProgram(p);
        int[] ok=new int[1];glGetProgramiv(p,GL_LINK_STATUS,ok,0);
        if(ok[0]==0)throw new RuntimeException(glGetProgramInfoLog(p));
        glDeleteShader(vs);glDeleteShader(fs);glUseProgram(p);
        glUniform1i(glGetUniformLocation(p,"flow"),0);
        glUniform1i(glGetUniformLocation(p,"mark"),1);
        glUniform1i(glGetUniformLocation(p,"field"),2);
        glUniform1i(glGetUniformLocation(p,"past"),3);
        return p;
    }
    private int texture(int unit,boolean repeat){
        int[] t=new int[1];glGenTextures(1,t,0);glActiveTexture(GL_TEXTURE0+unit);
        glBindTexture(GL_TEXTURE_2D,t[0]);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,repeat?GL_REPEAT:GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,repeat?GL_REPEAT:GL_CLAMP_TO_EDGE);
        return t[0];
    }
    public void onSurfaceCreated(GL10 ignored,EGLConfig config){
        glDisable(GL_DEPTH_TEST);glDisable(GL_BLEND);glDisable(GL_DITHER);
        programs[0]=program("vapor.glsl"); light=program("light.glsl");
        finish=program("finish.glsl");
        programs[1]=program("prism.glsl");
        programs[2]=program("silk.glsl");
        programs[3]=program("bloom.glsl");
        programs[4]=program("orbit.glsl");
        first=true;
        flow=texture(0,true);
        byte[] raw=asset("flow.rgba");ByteBuffer b=ByteBuffer.allocateDirect(raw.length);
        b.put(raw);b.position(0);
        glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,512,512,0,GL_RGBA,GL_UNSIGNED_BYTE,b);
        mark=texture(1,false);
        byte[] png=asset("source.png");Bitmap pic=BitmapFactory.decodeByteArray(png,0,png.length);
        GLUtils.texImage2D(GL_TEXTURE_2D,0,pic,0);pic.recycle();
        glGenFramebuffers(2,fbos,0);
        for(int i=0;i<2;i++){
            scenes[i]=texture(2+i,false);
            glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,640,360,0,GL_RGBA,GL_UNSIGNED_BYTE,null);
            glBindFramebuffer(GL_FRAMEBUFFER,fbos[i]);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,scenes[i],0);
            if(glCheckFramebufferStatus(GL_FRAMEBUFFER)!=GL_FRAMEBUFFER_COMPLETE)throw new RuntimeException("FBO");
        }
        glBindFramebuffer(GL_FRAMEBUFFER,0);
    }
    private void select(int next){
        current=next;
        slot=1-slot;
        fw=widths[current];fh=fw*9/16;
        glActiveTexture(GL_TEXTURE3);glBindTexture(GL_TEXTURE_2D,scenes[1-slot]);
        glActiveTexture(GL_TEXTURE2);glBindTexture(GL_TEXTURE_2D,scenes[slot]);
        glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,fw,fh,0,GL_RGBA,GL_UNSIGNED_BYTE,null);
        blend=first?1f:0f;first=false;
    }
    public void onSurfaceChanged(GL10 gl,int width,int height){w=width;h=height;}
    private void render(int p,int target,int width,int height,float inhale,float size){
        glBindFramebuffer(GL_FRAMEBUFFER,target);glViewport(0,0,width,height);glUseProgram(p);
        glUniform4f(glGetUniformLocation(p,"phase"),(float)time,size,inhale,(float)travel);
        glUniform4fv(glGetUniformLocation(p,"sound"),1,music,0);
        glUniform4f(glGetUniformLocation(p,"motion"),(float)slide,(float)momentum,(float)sustain,(float)rate);
        glUniform4f(glGetUniformLocation(p,"transition"),blend*blend*(3f-2f*blend),0,0,0);
        glUniform1i(glGetUniformLocation(p,"layoutId"),nowPlaying.mode);
        if(target!=0){
            if(nowPlaying.mode==5){
                glUniformMatrix3fv(glGetUniformLocation(p,"paintingUV"),1,false,nowPlaying.gallery.model.inverse,0);
                glUniform1f(glGetUniformLocation(p,"departure"),nowPlaying.gallery.reveal);
            }
            glUniform3fv(glGetUniformLocation(p,"recordA"),1,tints,0);
            glUniform3fv(glGetUniformLocation(p,"recordB"),1,tints,3);
        }
        glDrawArrays(GL_TRIANGLES,0,3);
    }
    public void onDrawFrame(GL10 gl){
        long n=System.nanoTime();
        double dt=Math.min(.085,(n-nanos)*1e-9);nanos=n;
        int a=n-lastPacket<400000000L? signal:0;
        for(int i=0;i<4;i++){
            float dest=((a>>>(24-i*8))&255)/255f;
            double tau=i==3?(dest>music[i]?.056:.26):(dest>music[i]?.095:.39);
            music[i]+=(dest-music[i])*(float)(1.-Math.exp(-dt/tau));
        }
        approach(0,nowPlaying.primary,dt);approach(3,nowPlaying.secondary,dt);
        time+=dt;
        float inhale=(float)(.5-.5*Math.cos(time*.838+.19*Math.sin(time*.403)));
        travel+=dt*(.81+.31*inhale+.43*music[1]+.16*music[2]);
        float size=.979f+.041f*inhale+.022f*music[0]+.012f*music[3];
        if(first || (blend>=1 && requested!=current))select(requested);
        blend=Math.min(1f,blend+(float)(dt/.60));
        // The beat increases velocity; a damped spring and a separate long tail keep gliding after it.
        int subdivisions=(int)Math.ceil(dt/.013);
        double hdt=dt/Math.max(1,subdivisions);
        double energy=Math.min(1.,music[0]*.76+music[3]*1.65);
        tail=Math.max(energy,tail*Math.exp(-dt/.48));
        double onset=Math.max(0.,music[3]-lastPulse);
        lastPulse=music[3];
        speedOfHit+=onset*9.;
        for(int i=0;i<subdivisions;i++){
            speedOfHit+=hdt*(130.*(energy-momentum)-15.5*speedOfHit);
            momentum+=hdt*speedOfHit;
        }
        momentum=Math.max(-.12,Math.min(1.32,momentum));
        sustain+=(music[1]*.78+music[2]*.36-sustain)*(1.-Math.exp(-dt/.37));
        double goal=(.3+1.62*speed/255.)*(.81+.21*inhale+.46*sustain+.61*tail+.18*music[2]);
        rate+=(goal-rate)*(1.-Math.exp(-dt/.31));
        slide+=dt*rate;
        nowPlaying.gallery.flow=(float)slide;
        nowPlaying.gallery.beat=(float)momentum;
        render(programs[current],fbos[slot],fw,fh,inhale,size);
        render(current==0?light:finish,0,w,h,inhale,size);
        if(blend>=1f)shown=current;
        frames++;peak=Math.max(peak,Math.max(music[0],Math.max(music[1],music[2])));
        if(n-statTime>5000000000L){
            if(statTime!=0)Log.i("HeliumLight","fps="+(frames*1e9/(n-statTime))+" peak="+peak+" gl="+glGetError());
            frames=0;peak=0;statTime=n;
        }
    }
}
