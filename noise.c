#include <math.h>
#include <stdio.h>
#include <stdint.h>
#define SIDE 512
static uint32_t seed=3467513;
static double rnd(void){seed^=seed<<13; seed^=seed>>17; seed^=seed<<5; return seed/(double)UINT32_MAX;}
static double mix(double a,double b,double f){ return a+(b-a)*f*f*f*(f*(f*6-15)+10); }
static double grid[SIDE][SIDE], vals[SIDE][SIDE];
static unsigned char bytes[SIDE][SIDE][4];
#define EACH for(int i=0;i<SIDE;i++)for(int j=0;j<SIDE;j++)
int main(void) {
 for (int c=0;c<4;c++){
   EACH vals[i][j]=0;
   double amp=1;
   for(int n=8;n<=256;n*=2){
     for(int i=0;i<n;i++)for(int j=0;j<n;j++)grid[i][j]=rnd()-.5;
     double dx=rnd(),dy=rnd();
     EACH {
        double x=(double)i*n/SIDE+dx,y=(double)j*n/SIDE+dy;
        int k=(int)x,l=(int)y,m=(k+1)%n,p=(l+1)%n;
        double u=x-k,v=y-l;k%=n;l%=n;
        vals[i][j]+=amp*mix(mix(grid[k][l],grid[k][p],v),mix(grid[m][l],grid[m][p],v),u);
     }
     amp*=c==2?.575:.445;
   }
   double avg=0,s=0; EACH {avg+=vals[i][j];s+=vals[i][j]*vals[i][j];}
   avg/=SIDE*SIDE;s=sqrt(s/(SIDE*SIDE)-avg*avg);
   EACH {double v=c==3?rnd()*255:(vals[i][j]-avg)*45/s+128;bytes[i][j][c]=(unsigned char)fmax(0,fmin(255,v));}
 }
 fwrite(bytes,1,sizeof bytes,stdout);
}
