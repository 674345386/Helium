package local.cppeng.helium;

/** World units are painting heights. The wall is z=0, the observer looks down -Z. */
final class FrameModel {
    static final float W=1.44f;
    static final float[] WALL={516.58f,246.54f,823.24f,243.75f,824.53f,468.09f,519.42f,473.11f};
    static final float EYE=3.45f;
    final float[] front=new float[8], back=new float[8], slot=new float[8], disc=new float[8],
        cast=new float[8], discCast=new float[8], depth=new float[4];
    final float[] inverse=new float[9];
    private final double a,b,c,d,e,f,g,h;
    private double x,y,z,ux,uy,uz,vx,vy,vz,nx,ny,nz,lightX,lightY;
    float lift,depart,open,size,shine;
    FrameModel(){
        // Exact projective transform from the physical rectangular frame to the projector.
        float[] r=WALL;
        double ax=r[2]-r[4],ay=r[3]-r[5],bx=r[6]-r[4],by=r[7]-r[5];
        double dx=r[0]-r[2]+r[4]-r[6],dy=r[1]-r[3]+r[5]-r[7],det=ax*by-bx*ay;
        g=(dx*by-dy*bx)/det; h=(ax*dy-ay*dx)/det;
        c=r[0];f=r[1];a=r[2]*(1+g)-c;b=r[6]*(1+h)-c;d=r[3]*(1+g)-f;e=r[7]*(1+h)-f;
        double[] adj={e-f*h,f*g-d,d*h-e*g,c*h-b,a-c*g,b*g-a*h,b*f-c*e,c*d-a*f,a*e-b*d};
        for(int i=0;i<9;i++)inverse[i]=(float)(adj[i]/adj[8]);
    }
    void map(float[] dst,int j,double u,double v){
        double w=g*u+h*v+1;
        dst[j]=(float)((a*u+b*v+c)/w);
        dst[j+1]=(float)((d*u+e*v+f)/w);
    }
    static float ease(float t,float begin,float end){
        float k=Math.max(0,Math.min(1,(t-begin)/(end-begin)));
        return k*k*k*(10+k*(-15+6*k));
    }
    void pose(float t,float flow,float impact){
        lift=ease(t,3.6f,7.5f);
        depart=ease(t,4.35f,9.05f);
        open=ease(t,7.5f,10.9f);
        double turn=Math.sin(Math.PI*lift),breath=Math.sin(flow*.76);
        // The near edge lifts first, then the sleeve travels on an arc to the left wall.
        x=-.204-.916*depart+.047*turn+.018*depart*Math.cos(flow*.53);
        y=-.016-.092*depart-.152*Math.sin(Math.PI*depart)+.020*depart*breath;
        z=.01+lift*(1.19+.045*breath+.042*impact)+.21*turn;
        size=.816f+.099f*depart+.012f*lift*impact;
        double yaw=.64*turn+depart*(.108+.086*Math.sin(flow*.42));
        double pitch=-.21*turn+depart*(-.089+.052*Math.cos(flow*.68));
        double roll=-.112*Math.sin(Math.PI*depart)+depart*(-.054+.032*Math.sin(flow*.5));
        double cy=Math.cos(yaw),sy=Math.sin(yaw),cp=Math.cos(pitch),sp=Math.sin(pitch),cr=Math.cos(roll),sr=Math.sin(roll);
        ux=cr*cy;uy=sr*cy;uz=sy;
        vx=-cr*sy*sp-sr*cp;vy=-sr*sy*sp+cr*cp;vz=cy*sp;
        nx=uy*vz-uz*vy;ny=uz*vx-ux*vz;nz=ux*vy-uy*vx;
        lightX=.39+.25*Math.cos(flow*.38);lightY=-1.52-.17*impact;
        shine=(float)(.5+.5*Math.sin(flow*.82+3.4*yaw));
        quad(front,cast,0,1,.045*lift,true);
        quad(back,null,0,1,-.045*lift,false);
        quad(slot,null,0,1,.014*lift,false);
        quad(disc,discCast,.534*open,.964,0,false);
    }
    private void quad(float[] dst,float[] shadow,double offset,double diameter,double thickness,boolean recordZ){
        for(int j=0;j<4;j++){
            double s=size*(offset+((j==0||j==3)?-.5:.5)*diameter);
            double t=size*((j<2)?-.5:.5)*diameter;
            double X=x+s*ux+t*vx+thickness*nx,Y=y+s*uy+t*vy+thickness*ny,Z=z+s*uz+t*vz+thickness*nz;
            if(recordZ)depth[j]=(float)Z;
            double k=EYE/(EYE-Z);
            map(dst,2*j,.5+X*k/W,.5+Y*k);
            if(shadow!=null){
                // Trace a ray from the moving key light through each corner onto the wall.
                double ray=Z/(7-Z);
                map(shadow,2*j,.5+(X+(X-lightX)*ray)/W,.5+Y+(Y-lightY)*ray);
            }
        }
    }
}
