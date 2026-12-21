package local.cppeng.helium;
import android.content.Context;
import android.graphics.*;
import android.os.SystemClock;
import android.text.*;
import android.view.View;
import org.json.*;

final class Now extends View {
    volatile int mode=0,primary=0x975199,secondary=0x5d6eb8;
    String uid="",title="",artist="",album="",line="",prev="",next="",oldLine="";
    final Gallery gallery=new Gallery();
    int replay;
    Bitmap cover,disc,painting;
    float pos,duration,lit,angle,bob;
    boolean paused,hasLines;
    long timestamp,change,trackChange,artTime,drawTime;
    TextPaint p=new TextPaint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG);
    Paint g=new Paint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG);
    Typeface regular=Typeface.create("sans-serif",0), heavy=Typeface.create("sans-serif-medium",0);
    final int white=0xfffcfaf9;
    public Now(Context c){super(c);setWillNotDraw(false);}
    // Bake a feathered perimeter once per cover; the moving light behind it stays fully live.
    private Bitmap paintEdge(Bitmap original) {
        final int n=544;
        Bitmap dst=Bitmap.createBitmap(n,n,Bitmap.Config.ARGB_8888);
        Canvas c=new Canvas(dst);
        Paint edge=new Paint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG);
        for(int i=0;i<4;i++){
            int side=new int[]{12,25,58,128}[i];
            Bitmap wash=Bitmap.createScaledBitmap(original,side,side,true);
            float pad=new float[]{0,19,32,44}[i];
            edge.setAlpha(new int[]{85,70,94,105}[i]);
            c.drawBitmap(wash,null,new RectF(pad,pad,n-pad,n-pad),edge);
        }
        edge.setAlpha(255);
        c.drawBitmap(original,null,new RectF(57,57,n-57,n-57),edge);
        int[] data=new int[n*n];dst.getPixels(data,0,n,0,0,n,n);
        for(int y=0;y<n;y++)for(int x=0;x<n;x++){
            float u=Math.abs(x-271.5f),v=Math.abs(y-271.5f);
            float dx=Math.max(0,u-153),dy=Math.max(0,v-153);
            float r=(float)Math.sqrt(dx*dx+dy*dy)+Math.min(0,Math.max(u-153,v-153));
            float f=clamp((117-r)/85f);f=f*f*(3-2*f);
            int idx=y*n+x,px=data[idx];
            if(f<1f)data[idx]=alpha(px,f*(px>>>24)/255f);
        }
        dst.setPixels(data,0,n,0,0,n,n);
        return dst;
    }
    void album(Bitmap art,Bitmap wash){cover=art;painting=wash;artTime=SystemClock.uptimeMillis();invalidate();}
    Bitmap prepare(Bitmap art){return paintEdge(art);}
    void update(JSONObject o){
        int m=o.optInt("mode");
        if(m<0 || m>5)m=0;
        int take=o.optInt("replay");
        if(m==5 && (mode!=5 || replay!=take))trackChange=SystemClock.uptimeMillis();
        replay=take;
        String id=o.optString("id","");
        if(!id.equals(uid)){
            cover=null;painting=null;uid=id;angle=0;trackChange=SystemClock.uptimeMillis();oldLine="";line="";
        }
        if(m==4){cover=null;painting=null;}
        if(mode!=m){trackChange=SystemClock.uptimeMillis();oldLine="";line="";}
        JSONArray palette=o.optJSONArray("colors");
        if(palette!=null && palette.length()==2){primary=palette.optInt(0);secondary=palette.optInt(1);}
        title=o.optString("title");artist=o.optString("artist");album=o.optString("album");
        String now=o.optString("line");
        if(!now.equals(line)){oldLine=line;line=now;change=SystemClock.uptimeMillis();}
        prev=o.optString("prev");next=o.optString("next");
        hasLines=o.optBoolean("hasLines");
        pos=(float)o.optDouble("sec",0);duration=(float)o.optDouble("length",0);
        lit=(float)o.optDouble("lit",0);paused=o.optBoolean("paused");
        timestamp=SystemClock.uptimeMillis();mode=m;
        if((mode==1||mode==5) && disc==null)disc=makeDisc();
        invalidate();
    }
    void reset(){update(new JSONObject());}
    private Bitmap makeDisc(){
        Bitmap d=Bitmap.createBitmap(880,880,Bitmap.Config.ARGB_8888);
        Canvas c=new Canvas(d); Paint pen=new Paint(Paint.ANTI_ALIAS_FLAG);
        pen.setShader(new SweepGradient(440,440,new int[]{0xff0d0c12,0xff16151b,0xff55525c,0xff16151c,0xff08080e,0xff171822,0xff535260,0xff100f15,0xff0d0c12},new float[]{0,.11f,.19f,.25f,.42f,.58f,.69f,.749f,1}));
        c.drawCircle(440,440,437,pen);pen.setShader(null);pen.setStyle(Paint.Style.STROKE);
        for(int j=175;j<430;j+=3){
            pen.setStrokeWidth(j%39==19?4:1.1f);
            pen.setColor(0x9406050b);c.drawCircle(440,440,j,pen);
            pen.setColor(0x2acbc5ce);pen.setStrokeWidth(.85f);c.drawCircle(440,440,j+1,pen);
        }
        pen.setColor(0x99727480);pen.setStrokeWidth(2);c.drawCircle(440,440,436,pen);
        pen.setColor(0xff101018);pen.setStrokeWidth(9);c.drawCircle(440,440,172,pen);
        return d;
    }
    int alpha(int color,float a){return (color&0xffffff)|(Math.min(255,Math.max(0,(int)(255*a)))<<24);}
    void type(float size,int color,boolean thick){
        p.setTextSize(size);p.setColor(color);p.setTypeface(thick?heavy:regular);
        p.setTextAlign(Paint.Align.LEFT);p.setLetterSpacing(0);
        p.setShadowLayer(7,0,2,0x60000000);
    }
    void text(Canvas c,String s,float x,float y,float size,int color,boolean thick,boolean center,float maxWidth){
        if(s==null || s.length()==0)return;
        type(size,color,thick);
        if(center)p.setTextAlign(Paint.Align.CENTER);
        if(p.measureText(s)>maxWidth)p.setTextSize(Math.max(size*.76f,size*maxWidth/p.measureText(s)));
        c.drawText(TextUtils.ellipsize(s,p,maxWidth,TextUtils.TruncateAt.END).toString(),x,y,p);
    }
    void caption(Canvas c,String s,float x,float y,int color){
        type(12,color,true);p.setLetterSpacing(.19f);c.drawText(s,x,y,p);p.setLetterSpacing(0);
    }
    float clamp(float n){return Math.max(0,Math.min(1,n));}
    void lyrics(Canvas c,String s,float x,float y,float width,float size,boolean center,float light,float opacity,int limit){
        if(s.length()==0)return;
        type(size,alpha(white,opacity),true);
        float measured=p.measureText(s);
        if(measured>width*limit*.84f)p.setTextSize(Math.max(size*.56f,size*width*limit*.84f/measured));
        StaticLayout l=StaticLayout.Builder.obtain(s,0,s.length(),p,(int)width)
            .setAlignment(center?Layout.Alignment.ALIGN_CENTER:Layout.Alignment.ALIGN_NORMAL)
            .setIncludePad(false).setLineSpacing(1,1.06f).setMaxLines(limit).setEllipsize(TextUtils.TruncateAt.END).build();
        c.save();c.translate(center?x-width/2:x,y-l.getHeight()/2f);
        p.setColor(alpha(white,opacity*(light>=.999f?1f:.53f)));
        l.draw(c);
        if(light<.999f && light>0){
            float position=light*s.length();
            int idx=Math.min(s.length()-1,(int)position);
            int row=l.getLineForOffset(idx);
            float left=l.getPrimaryHorizontal(idx);
            float right=idx+1<l.getLineEnd(row)?l.getPrimaryHorizontal(idx+1):l.getLineRight(row);
            float extent=left+(right-left)*(position-idx);
            p.setColor(alpha(Color.WHITE,opacity));
            p.clearShadowLayer();
            if(row>0){c.save();c.clipRect(0,0,width,l.getLineTop(row));l.draw(c);c.restore();}
            c.save();c.clipRect(0,l.getLineTop(row),extent,l.getLineBottom(row));l.draw(c);c.restore();
        }
        c.restore();
    }
    void photo(Canvas c,float cx,float cy,float size,float corner,boolean turning){
        float half=size*.5f;
        c.save();c.translate(cx,cy);
        if(turning)c.rotate(angle);
        RectF square=new RectF(-half,-half,half,half);
        Path mask=new Path();mask.addRoundRect(square,corner,corner,Path.Direction.CW);
        c.clipPath(mask);
        g.setShader(new LinearGradient(-half,-half,half,half,0xff000000|primary,0xff000000|secondary,Shader.TileMode.CLAMP));
        c.drawRect(square,g);g.setShader(null);
        if(cover!=null){
            g.setAlpha((int)(255*clamp((SystemClock.uptimeMillis()-artTime)/620f)));
            c.drawBitmap(cover,null,square,g);g.setAlpha(255);
        }else text(c,"♪",0,size*.14f,size*.38f,white,true,true,size);
        c.restore();
    }
    void progress(Canvas c,float x,float y,float width) {
        g.setColor(0x42ffffff);c.drawRoundRect(x,y,x+width,y+2.5f,2,2,g);
        g.setColor(0xc8ffffff);c.drawRoundRect(x,y,x+width*clamp(pos/Math.max(1,duration)),y+2.5f,2,2,g);
    }
    void vinyl(Canvas c,float fade,float rise){
        final float x=324,y=355,r=253;
        g.setColor(0x56040810);c.drawCircle(x+5,y+14,r+3,g);
        g.setColor(0xff121219);c.drawBitmap(disc,null,new RectF(x-r,y-r,x+r,y+r),g);
        photo(c,x,y,188,94,true);
        g.setColor(0x79303335);c.drawCircle(x,y,12,g);
        g.setColor(0xff121016);c.drawCircle(x,y,7,g);
        g.setColor(0x92ffffff);c.drawCircle(x-1,y-1,3,g);
        g.setStyle(Paint.Style.STROKE);g.setStrokeWidth(3);g.setColor(0xc7eee3d9);
        c.drawArc(x-r-8,y-r-8,x+r+8,y+r+8,-90,360*clamp(pos/Math.max(1,duration)),false,g);
        g.setStyle(Paint.Style.FILL);
        caption(c,"SIDE  A     /     STEREO",642,126,0xaaffffff);
        text(c,title,640,195,48,white,true,false,564);
        text(c,artist,642,239,25,0xe5ffffff,false,false,552);
        if(!hasLines){
            text(c,album,642,391,29,0xceffffff,false,false,553);
        }else{
            text(c,prev,642,324-rise*.32f,21,0x88ffffff,false,false,554);
            lyrics(c,line,642,413+rise,554,35,false,lit,fade,3);
            text(c,next,642,514+rise*.39f,21,0x91ffffff,false,false,554);
        }
        progress(c,642,580,552);
        text(c,album,642,616,16,0x99ffffff,false,false,552);
    }
    void immersive(Canvas c,float fade,float rise){
        photo(c,92,79,58,6,false);
        text(c,title,139,75,21,white,true,false,830);
        text(c,artist,139,100,16,0xbaffffff,false,false,830);
        progress(c,64,663,1152);
        if(!hasLines){
            text(c,title,640,358,65,white,true,true,1050);
            text(c,artist,640,424,29,0xafffffff,false,true,1000);
            return;
        }
        text(c,prev,640,211-rise*.5f,28,0x86ffffff,false,true,1024);
        lyrics(c,line,640,356+rise,1060,60,true,lit,fade,3);
        text(c,next,640,533+rise*.55f,29,0x96ffffff,false,true,1024);
        if(line.isEmpty()){
            for(int i=-1;i<=1;i++){
                g.setColor(alpha(white,.53f+.37f*(float)Math.cos(bob*2-i)));
                c.drawCircle(640+24*i,350,4,g);
            }
        }
    }
    void fluid(Canvas c,float fade,float rise) {
        float cy=250+6*(float)Math.sin(bob*.88);
        float scale=358+5*(float)Math.cos(bob*.67);
        float half=scale*.5f;
        g.setShader(new RadialGradient(640,cy,357,new int[]{alpha(primary,.8f),alpha(primary,.32f),alpha(primary,0)},new float[]{0,.53f,1},Shader.TileMode.CLAMP));
        c.drawCircle(640,cy,357,g);g.setShader(null);
        if(painting!=null){
            g.setAlpha((int)(255*clamp((SystemClock.uptimeMillis()-artTime)/680f)));
            float s=half*1.265f;
            c.drawBitmap(painting,null,new RectF(640-s,cy-s,640+s,cy+s),g);g.setAlpha(255);
        }else photo(c,640,cy,scale,45,false);
        text(c,title,640,502,38,white,true,true,940);
        text(c,artist,640,539,21,0xceffffff,false,true,900);
        if(!line.isEmpty())lyrics(c,line,640,615+rise*.55f,1000,33,true,lit,fade,2);
        else if(!album.equals(title) && !hasLines)text(c,album,640,617,21,0x95ffffff,false,true,950);
        else for(int j=-1;j<=1;j++){g.setColor(alpha(white,.46f+.34f*(float)Math.cos(bob*2-j)));c.drawCircle(640+18*j,612,3,g);}
        progress(c,498,684,284);
    }
    @Override protected void onDraw(Canvas c){
        super.onDraw(c);
        if(mode==0||mode==4)return;
        long now=SystemClock.uptimeMillis();
        float dt=Math.min(90,now-drawTime)*.001f;drawTime=now;
        if(!paused){angle=(angle+dt*18f)%360;bob+=dt;}
        float u=clamp((now-change)/345f);
        float ease=1-(1-u)*(1-u)*(1-u);
        float rise=28*(1-ease);
        float fade=.44f+.56f*ease;
        c.save();
        c.scale(getWidth()/1280f,getHeight()/720f);
        if(mode==1)vinyl(c,fade,rise);
        if(mode==2)immersive(c,fade,rise);
        if(mode==3)fluid(c,fade,rise);
        if(mode==5)gallery.draw(c,this,now,fade,rise);
        c.restore();
        if(mode==5 && now-timestamp<1800)postInvalidateDelayed(33);
        else if((mode==1||mode==3||u<1) && now-timestamp<1800)postInvalidateDelayed(mode==1 ? 38:61);
    }
}
