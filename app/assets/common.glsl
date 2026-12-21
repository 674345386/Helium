#version 300 es
precision highp float;
in vec2 uv;
layout (location=0) out vec4 outColor;
uniform vec4 phase; // elapsed, radius, inhale, advected time
uniform vec4 sound; // low, mid, air, attack
uniform sampler2D flow, mark, field;
const vec2 axes=vec2(.450,.384);
float sq(float x){return x*x;}
float bell(float d,float w){return exp2(-1.442695*sq(d/w));}
vec2 pos(){return (uv-.5)*vec2(1.77777778,-1.);}
vec3 shape(vec2 p){
    vec2 c=p/(axes*phase.y);
    float r=length(c);
    return vec3(c/max(.0001,r),(r-1.)*.414);
}
uniform vec4 motion; // glide, impulse with rebound, delayed amplitude, user's travel setting
uniform vec4 transition;
uniform sampler2D past;
const float pi=3.14159265359;
const float tau=6.28318530718;
mat2 rot(float a){float s=sin(a),c=cos(a);return mat2(c,s,-s,c);}
float sat(float a){return clamp(a,0.,1.);}
float profile(float d,float w){return 1./(1.+sq(d/w));}
vec3 spectrum(float h){
    vec3 c=.52+.48*cos(tau*(vec3(h)+vec3(0.,.68,.32)));
    return c*(.58+.58*c);
}
vec3 tone(vec3 c){return 1.-exp2(-1.55*max(c,vec3(0.)));}
float clearTitle(vec2 p){
    vec2 z=max(abs(p)-vec2(.272,.015),vec2(0.));
    return smoothstep(.025,.147,length(z));
}
vec3 curl(vec2 p,float t){
    vec2 r=texture(flow,p*.37+vec2(-.017,.021)*t).xy-.5;
    vec2 q=texture(flow,rot(1.3)*p*.53+.16*r+vec2(.023,.015)*t).gb-.5;
    return texture(flow,p*.76+r*.14+q*.08+vec2(-.033,.019)*t).rgb-.5;
}
uniform vec3 recordA,recordB;
uniform int layoutId;
vec3 gallery(vec3 source,vec2 p);
vec3 albumLight(vec3 rgb,vec2 p){
    if(layoutId==0)return rgb;
    float hue=clamp(.44+.27*sin(.37*phase.x+3.5*p.x)+.34*p.y+.37*(rgb.r-rgb.b),0.,1.);
    vec3 hueColor=mix(recordA,recordB,hue);
    float v=max(rgb.r,max(rgb.g,rgb.b));
    vec3 themed=mix(rgb,hueColor*(.74*v+.255)+vec3(.33*v*v),.56);
    if(layoutId==5)return gallery(mix(rgb,themed,.54),p);
    if(layoutId==4)return themed;
    if(layoutId==1){
        float shade=smoothstep(-.52,.35,p.x);
        return themed*mix(.88,.21,shade)+hueColor*.037;
    }
    if(layoutId==2){
        float edge=smoothstep(.14,.66,length(p*vec2(.74,1.22)));
        return themed*(.14+.45*edge)+hueColor*.054;
    }
    float floorFade=1.-smoothstep(.045,.32,p.y)*.77;
    return themed*floorFade;
}
