#define GL_SILENCE_DEPRECATION
#include <OpenGL/OpenGL.h>
#include <OpenGL/gl3.h>
#include <vector>
#include <string>
#include <fstream>
#include <cmath>
#include <cstdlib>
#include <iostream>
using namespace std;
string load(const string& p) {ifstream in(p,ios::binary); if (!in.good()) {cerr<<p<<" missing\n";exit(1);}return string(istreambuf_iterator<char>(in),{});}
GLuint shader(GLenum stage,string src) {
 GLuint h=glCreateShader(stage);const char* p=src.c_str();
 glShaderSource(h,1,&p,0);glCompileShader(h);int ok;
 glGetShaderiv(h,GL_COMPILE_STATUS,&ok);
 if(!ok){char log[4096];glGetShaderInfoLog(h,4096,0,log);cerr<<log<<"\n";exit(2);}
 return h;
}
GLuint program(string p){
 auto v=shader(GL_VERTEX_SHADER,"#version 410 core\nout vec2 uv;void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(2.*uv-1.,0.,1.);}");
 string src=load("app/assets/common.glsl")+load("app/assets/"+p+".glsl");
 src=string("#version 410 core\n#define mediump\n#define highp\n#define lowp\n")+src.substr(src.find("in vec2 uv;"));
 auto f=shader(GL_FRAGMENT_SHADER,src);
 auto pr=glCreateProgram();glAttachShader(pr,v);glAttachShader(pr,f);glLinkProgram(pr);int ok;
 glGetProgramiv(pr,GL_LINK_STATUS,&ok);if(!ok){char log[4096];glGetProgramInfoLog(pr,4096,0,log);cerr<<log;exit(3);}
 glUseProgram(pr);
 int i=0;for(string name:{"flow","mark","field","past"})glUniform1i(glGetUniformLocation(pr,name.c_str()),i++);
 return pr;
}
GLuint tex(int slot,int w,int h,string s=""){
 GLuint t;glActiveTexture(GL_TEXTURE0+slot);glGenTextures(1,&t);glBindTexture(GL_TEXTURE_2D,t);
 glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
 glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,slot==0?GL_REPEAT:GL_CLAMP_TO_EDGE);glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,slot==0?GL_REPEAT:GL_CLAMP_TO_EDGE);
 glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_RGBA,GL_UNSIGNED_BYTE,s.empty()?nullptr:s.data());return t;
}
int main(int argc,char** argv){
 CGLPixelFormatAttribute fmt[]={kCGLPFAOpenGLProfile,(CGLPixelFormatAttribute)0x4100,kCGLPFAAccelerated,(CGLPixelFormatAttribute)0};
 CGLPixelFormatObj pix;GLint n;CGLContextObj ctx;
 if(CGLChoosePixelFormat(fmt,&pix,&n)||!n||CGLCreateContext(pix,0,&ctx)||CGLSetCurrentContext(ctx))return 1;
 GLuint vao,fbo;glGenVertexArrays(1,&vao);glBindVertexArray(vao);
 const int w=960,h=540,fw=960,fh=fw*9/16;
 tex(0,512,512,load("app/assets/flow.rgba"));tex(1,1300,731,load("stage/source.rgba"));auto field=tex(2,fw,fh);
 tex(3,fw,fh);auto out=tex(4,w,h);
 glGenFramebuffers(1,&fbo);glBindFramebuffer(GL_FRAMEBUFFER,fbo);glDisable(GL_DITHER);
 float t=0,slide=3.7,energy=.44,tail=.5,vel=.0,attack=.0,sustain=.52,air=.4;
 auto mainProgram=program(argv[1]),displayProgram=program("finish");
 vector<unsigned char> buf(w*h*4);
 for(int frame=0;frame<420;frame++){
    t=frame/30.;
    double beat=fmod(t,.62);
    attack=.78*exp(-6.3*beat)*(1-exp(-42*beat));
    sustain=.47+.19*sin(t*3.21)+.09*cos(4.2*t);
    air=.34+.23*pow(.5+.5*sin(14.6*t),3.);
    energy=.23+.56*exp(-4.*beat)+.10*sin(6.*t);
    for(int j=0;j<4;j++){
        vel+=(130.*(min(1.,energy*.72+attack*1.5)-tail)-15.5*vel)/120.;
        tail+=vel/120.;
    }
    slide+=(1.18+.58*tail+.22*sustain+.17*cos(t*.9))/30.;
    auto draw=[&](GLuint pr,GLuint tex,int w,int h) {
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,tex,0);glViewport(0,0,w,h);glUseProgram(pr);
        glUniform4f(glGetUniformLocation(pr,"phase"),t,1,.5-.5*cos(.838*t),t);
        glUniform4f(glGetUniformLocation(pr,"motion"),slide,tail,sustain,.84);
        glUniform4f(glGetUniformLocation(pr,"sound"),energy,sustain,air,attack);
        glUniform4f(glGetUniformLocation(pr,"transition"),1,0,0,0);
        glDrawArrays(GL_TRIANGLES,0,3);
    };
    draw(mainProgram,field,fw,fh);draw(displayProgram,out,w,h);
    glReadPixels(0,0,w,h,GL_RGBA,GL_UNSIGNED_BYTE,buf.data());
    if(glGetError())return 3;
    fwrite(buf.data(),1,buf.size(),stdout);
 }
}
