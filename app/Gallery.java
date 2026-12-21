package local.cppeng.helium;
import android.graphics.*;
import android.text.*;

/** Physical frame, sleeve, vinyl and the wall behind them, in back-to-front order. */
final class Gallery {
    final FrameModel model=new FrameModel();
    volatile float beat,flow,reveal;
    private final Paint pen=new Paint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG|Paint.DITHER_FLAG);
    private final Path path=new Path(),edge=new Path(),streak=new Path();
    private final PathMeasure trace=new PathMeasure();
    private final Matrix transform=new Matrix();
    private final float[] square={0,0,1,0,1,1,0,1},head=new float[2],face=new float[8];
    private final RectF rect=new RectF(0,0,1,1);
    private final int warm=0xffffead1;
    private float contour;
    private final ColorMatrixColorFilter[] paper=new ColorMatrixColorFilter[25];
    private final SweepGradient reflection=new SweepGradient(.5f,.5f,
        new int[]{0,0x151a9bff,0x88d1f8ff,0x27efffff,0,0,0x44ffb17e,0x89ffe8bf,0x20f9c997,0},
        new float[]{0,.066f,.133f,.155f,.229f,.685f,.775f,.803f,.846f,1});
    Gallery(){
        // Recover chroma over the physical print, easing back to the unfiltered art on the wall.
        for(int i=0;i<paper.length;i++){
            float opacity=1f-i/24f;
            ColorMatrix matrix=new ColorMatrix();
            matrix.setSaturation(1+.64f*opacity);
            float gain=1+.42f*opacity;
            ColorMatrix exposure=new ColorMatrix();exposure.setScale(gain,gain,gain,1);
            matrix.postConcat(exposure);
            paper[i]=new ColorMatrixColorFilter(matrix);
        }
        poly(edge,FrameModel.WALL);
        trace.setPath(edge,true);
        contour=trace.getLength();
    }
    private static void poly(Path p,float[] v){
        p.rewind();p.moveTo(v[0],v[1]);p.lineTo(v[2],v[3]);p.lineTo(v[4],v[5]);p.lineTo(v[6],v[7]);p.close();
    }
    private int alpha(int color,float a){return (color&0xffffff)|(Math.min(255,Math.max(0,(int)(255*a)))<<24);}
    private void stroke(Canvas c,Path shape,int col,float w){
        pen.setColor(col);pen.setStyle(Paint.Style.STROKE);pen.setStrokeWidth(w);
        pen.setStrokeJoin(Paint.Join.ROUND);pen.setStrokeCap(Paint.Cap.ROUND);
        c.drawPath(shape,pen);pen.setStyle(Paint.Style.FILL);
    }
    private void streak(Canvas c,float distance,int col,float k){
        float tip=distance%contour;
        for(int j=0;j<3;j++){
            float from=tip-(3-j)*55;
            streak.rewind();
            if(from<0)trace.getSegment(from+contour,contour,streak,true);
            trace.getSegment(Math.max(0,from),tip,streak,true);
            stroke(c,streak,alpha(col,.14f+.22f*j),6.5f-2.4f*j);
        }
        trace.getPosTan(tip,head,null);
        pen.setColor(alpha(warm,.105f));c.drawCircle(head[0],head[1],8+k*4,pen);
        pen.setColor(alpha(warm,.93f));c.drawCircle(head[0],head[1],2.0f+.9f*k,pen);
    }
    private void wall(Canvas c,float t,float k){
        stroke(c,edge,0x8cfff3da,1.55f);
        streak(c,t*102,warm,k);
        streak(c,t*102+contour*.5f,0xffabebff,k);
        // A few motes follow the warm air above the two upper corners.
        for(int i=0;i<38;i++){
            float life=(t*(.071f+.009f*(i%7))+i*.618034f)%1;
            float x=(i%2==0?514:825)+49*(float)Math.sin(i*7.3+life*2)+life*24;
            float y=245-life*(87+(i%6)*15);
            pen.setColor(alpha(i%3==0?0xffb5edff:warm,(.36f+.24f*k)*4*life*(1-life)));
            c.drawCircle(x,y,.52f+.41f*(i%4),pen);
        }
    }
    private boolean unit(Canvas c,float[] dest){
        if(!transform.setPolyToPoly(square,0,dest,0,4))return false;
        c.concat(transform);return true;
    }
    private void shadow(Canvas c){
        poly(path,model.cast);
        float spread=4+model.lift*44;
        pen.setStrokeJoin(Paint.Join.ROUND);
        pen.setStyle(Paint.Style.FILL_AND_STROKE);
        for(int i=6;i>0;i--){
            pen.setStrokeWidth(i*spread/4f);
            pen.setColor(alpha(0x02030a,.14f-.015f*i));c.drawPath(path,pen);
        }
        pen.setStyle(Paint.Style.FILL);
        if(model.open>.02f){
            c.save();
            if(unit(c,model.discCast))for(int i=5;i>=0;i--){
                pen.setColor(alpha(0x05030c,.095f*model.open));c.drawCircle(.5f,.5f,.5f+.028f*i,pen);
            }
            c.restore();
        }
    }
    private void panel(Canvas c,float[] near,float[] far,int i,int j,int color){
        face[0]=near[i];face[1]=near[i+1];face[2]=near[j];face[3]=near[j+1];
        face[4]=far[j];face[5]=far[j+1];face[6]=far[i];face[7]=far[i+1];
        poly(path,face);pen.setColor(color);c.drawPath(path,pen);
        stroke(c,path,0x83fff4df,1.1f);
    }
    private void vinyl(Canvas c,Now v){
        c.save();
        if(unit(c,model.disc)){
            pen.setColor(Color.WHITE);c.drawBitmap(v.disc,null,rect,pen);
            c.save();c.rotate(-12+model.shine*24,.5f,.5f);
            pen.setShader(reflection);c.drawCircle(.5f,.5f,.491f,pen);pen.setShader(null);
            pen.setStyle(Paint.Style.STROKE);pen.setStrokeWidth(.0028f);
            pen.setColor(0x36e6f4ff);
            for(int i=0;i<7;i++)c.drawArc(.065f+.028f*i,.065f+.028f*i,.935f-.028f*i,.935f-.028f*i,-104,44,false,pen);
            c.restore();
            pen.setStrokeWidth(.006f);
            pen.setColor(0xcbe8ddc7);c.drawCircle(.5f,.5f,.497f,pen);
            pen.setColor(alpha(v.secondary,.62f));pen.setStrokeWidth(.013f);
            c.drawCircle(.5f,.5f,.203f,pen);pen.setStyle(Paint.Style.FILL);
            // Label rotates independently of specular highlights on the grooves.
            c.save();c.rotate(v.angle*1.8f,.5f,.5f);
            path.rewind();path.addCircle(.5f,.5f,.19f,Path.Direction.CW);c.clipPath(path);
            pen.setColor(Color.WHITE);c.drawBitmap(v.cover,null,new RectF(.31f,.31f,.69f,.69f),pen);c.restore();
            pen.setColor(0xf3060711);c.drawCircle(.5f,.5f,.026f,pen);
            pen.setColor(0xcaffebc9);c.drawCircle(.496f,.497f,.009f,pen);
            float lip=.5f+(.50f-.534f*model.open)/.964f;
            pen.setShader(new LinearGradient(lip,0,lip+.097f,0,0xb0000000,0,Shader.TileMode.CLAMP));
            path.rewind();path.addCircle(.5f,.5f,.49f,Path.Direction.CW);c.clipPath(path);
            c.drawRect(rect,pen);pen.setShader(null);
        }
        c.restore();
    }
    private void sleeve(Canvas c,Now v){
        shadow(c);
        FrameModel m=model;
        if(m.lift>0){
            poly(path,m.back);pen.setColor(0xff151623);c.drawPath(path,pen);
            panel(c,m.front,m.back,0,2,0xffe0cbae);
            panel(c,m.front,m.back,6,4,0xff423a42);
            panel(c,m.front,m.back,0,6,0xffaf9464);
            panel(c,m.front,m.back,2,4,0xff1d171f);
            if(m.open>.002f)vinyl(c,v);
            panel(c,m.front,m.slot,2,4,0xffb69b80);
        }
        c.save();
        if(unit(c,m.front)){
            pen.setColor(Color.WHITE);
            pen.setColorFilter(paper[Math.round(m.depart*24)]);
            c.drawBitmap(v.cover,null,rect,pen);pen.setColorFilter(null);
            // A narrow moving reflection on laminated paper, strongest when turning.
            float glint=m.shine*1.68f-.34f;
            pen.setShader(new LinearGradient(glint-.233f,0,glint+.12f,.117f,
                new int[]{0x00fff7ea,alpha(0xfff1dd,.042f+.116f*m.lift),0x00fff7ea},
                new float[]{0,.79f,1},Shader.TileMode.CLAMP));
            c.drawRect(rect,pen);pen.setShader(null);
        }
        c.restore();
        poly(path,m.front);
        stroke(c,path,0xeaffebce,2.85f-1.3f*m.depart);
        pen.setColor(alpha(warm,.58f+.4f*m.shine));pen.setStrokeWidth(2.1f);
        c.drawLine(m.front[0],m.front[1],m.front[2],m.front[3],pen);
    }
    void draw(Canvas c,Now v,long now,float fade,float rise){
        float time=v.cover==null?0:Math.max(0,now-Math.max(v.artTime,v.trackChange))*.001f;
        float t=flow,k=Math.max(0,beat);
        model.pose(time,t,k);reveal=model.depart;
        wall(c,t,k);
        if(v.cover!=null)sleeve(c,v);
        float hint=v.cover==null?1:FrameModel.ease(time,.65f,2.1f);
        if(hint>0){
            float base=888+14*(1-hint);
            float ratio=v.clamp(v.pos/Math.max(1,v.duration));
            v.type(35,alpha(v.white,hint),true);
            float full=v.p.measureText(v.title);
            if(full<=348)v.text(c,v.title,base,328,35,alpha(v.white,hint),true,false,318);
            else {
                v.p.setTextSize(Math.max(21,Math.min(30,35*573/full)));
                StaticLayout name=StaticLayout.Builder.obtain(v.title,0,v.title.length(),v.p,318)
                    .setIncludePad(false).setMaxLines(3).setEllipsize(TextUtils.TruncateAt.END)
                    .setBreakStrategy(Layout.BREAK_STRATEGY_BALANCED).build();
                c.save();c.translate(base,338-name.getHeight());name.draw(c);c.restore();
            }
            v.text(c,v.artist,base+1,369,21,alpha(v.white,.76f*hint),false,false,308);
            pen.setColor(alpha(warm,.24f*hint));pen.setStrokeWidth(1.4f);
            c.drawLine(base+2,402,base+226,402,pen);
            pen.setColor(alpha(warm,.87f*hint));c.drawLine(base+2,402,base+2+224*ratio,402,pen);
            c.drawCircle(base+2+224*ratio,402,2.3f+.85f*k,pen);
        }
        if(!v.line.isEmpty())v.lyrics(c,v.line,666,589+rise*.36f,918,34,true,v.lit,fade,2);
        else if(!v.hasLines&&!v.album.equals(v.title))v.text(c,v.album,666,598,24,0xacfff2dd,false,true,820);
    }
}
