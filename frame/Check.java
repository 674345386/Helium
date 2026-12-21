package local.cppeng.helium;
public class Check {
    public static void main(String[] args) {
        FrameModel m=new FrameModel();
        float[] inv=m.inverse;
        double inset=1,cornerError=0,side=0,margin=720;
        for(int i=0;i<4;i++){
            float[] point=new float[2];
            m.map(point,0,i==0||i==3?0:1,i<2?0:1);
            cornerError=Math.max(cornerError,Math.hypot(point[0]-FrameModel.WALL[i*2],point[1]-FrameModel.WALL[i*2+1]));
        }
        for(int i=0;i<=1200;i++) {
            float t=i/30f;
            m.pose(t,t*2.2f,(float)(.6+.7*Math.sin(t*6)));
            for(float[] quad:new float[][]{m.front,m.back,m.disc})for(int j=0;j<8;j+=2){
                double x=quad[j],y=quad[j+1],w=inv[2]*x+inv[5]*y+inv[8];
                double u=(inv[0]*x+inv[3]*y+inv[6])/w,v=(inv[1]*x+inv[4]*y+inv[7])/w;
                if(t<=3.6)inset=Math.min(inset,Math.min(Math.min(u,v),Math.min(1-u,1-v)));
                margin=Math.min(margin,Math.min(Math.min(x,1280-x),Math.min(y,535-y)));
                if(t>11 && quad!=m.disc && x>=516)throw new AssertionError("sleeve overlaps painting");
                if(t>4.5 && m.depth[j/2]<0)throw new AssertionError("pierced wall");
            }
            side=Math.max(side,Math.hypot(m.back[2]-m.front[2],m.back[3]-m.front[3]));
            if(i%60==0 && t<=12) System.out.printf("t=%.1f front=%s%n",t,java.util.Arrays.toString(m.front));
        }
        System.out.printf("corner error=%.4f px, intro inset=%.2f%%, max spine=%.1f px, margin to display/lyrics=%.1f px%n",cornerError,100*inset,side,margin);
        if(!(inset>.045 && margin>0 && cornerError<.01 && side>10))throw new AssertionError();
    }
}
