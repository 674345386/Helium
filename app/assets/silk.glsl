// Airborne filaments, folded over an asymmetric travelling wave.
vec3 silk(vec2 p,float t,float id,vec3 dye,vec3 light,float fold){
    float x=p.x,y=p.y,span=.56+.16*motion.z;
    float shift=.30*sin(x*2.7-t*.64+id)+.12*cos(x*6.+t*.68-1.3*id);
    float offset=.23+.066*sin(2.8*x+t*.62+id);
    float crest=offset+.22*shift+.15*sin(4.5*x-t*.9+id+x*shift)*(1.-exp(-4.6*x*x));
    crest-=.45*x*x+.087*x*sin(.84*t+id)+.047*motion.y*cos(3.7*x+.75*id);
    float twist=sin(4.6*x+1.7*shift-.73*t+id);
    float w=.041+.101*twist*twist+.024*sound.y;
    float d=y-crest+.038*sin(7.7*x+t*.86+id+1.9*twist);
    float z=(d+.014*fold)/w;
    float face=bell(z,.92);
    float rim=profile(z-.81,.056);
    float line=profile(z+.71,.082);
    float sweep=sin(x*5.6-t*1.48+id+.94*twist);
    float fil=(z+.36*twist+.087*fold)*32.+2.1*sin(3.*z+.71*t+3.2*x)+shift*15.;
    float strand=.52+.48*cos(fil);
    float threads=mix(.16,strand*strand,smoothstep(.078,.154,w));
    float edge=profile(z-.6*twist,.17);
    float caustic=profile(z+.5*sin(z*2.+x*3.+t*.71),.48);
    vec3 pigment=mix(dye,light,sat(.47+.37*sweep+.43*z));
    float plume=bell(d+.11*fold,.19)*(.83+fold);
    vec3 fabric=pigment*(.33*plume+face*(.23+.42*threads+.47*caustic)+.56*edge+.68*line+.8*rim);
    fabric+=mix(vec3(.86,.96,1.),light,.41)*(rim*.8+line*.53+edge*.5)*(.82+.54*sweep);
    float wake=profile(d+.085+.071*cos(5.3*x-1.07*t+id)+.05*shift,.0025);
    fabric+=light*wake*(.28+.24*sound.z);
    return fabric*(.88+.22*span+.31*motion.y);
}
void main(){
    float t=motion.x;
    vec2 p=pos();
    p=rot(.157*sin(t*.36)-.129)*p;
    vec3 n=curl(p*.81,t*.88);
    p.y+=.07*sin(2.1*p.x+.54*t)+.016*n.x;
    p.x+=.172*sin(4.6*p.y+.47*t)+.085*sin(8.6*p.y-.72*t)*abs(p.x);
    float sea=.5+.5*sin(.41*t-2.2*p.x+3.2*p.y);
    vec3 aqua=mix(vec3(.006,.094,.96),vec3(.006,.78,.98),sea);
    vec3 mint=mix(vec3(.065,.95,.73),vec3(.41,1.,.37),sea);
    vec3 plum=mix(vec3(.23,.046,.96),vec3(.97,.025,.47),sea);
    vec3 sunset=mix(vec3(1.,.41,.085),vec3(.92,.35,.92),.48+.52*cos(.48*t+p.x*3.1));
    vec3 sky=vec3(.004,.008,.052)+(.032+.21*max(n.y,0.))*mix(aqua,plum,.55-.46*p.x);
    vec3 upper=silk(vec2(-p.x,-p.y),t,1.8,aqua,mint,n.g);
    vec3 lower=silk(p,t,4.9,plum,sunset,n.r);
    float outlet=1.-smoothstep(.38,.96,abs(p.x));
    float veil=.5+.5*sin(3.6*p.x-.57*t);
    vec3 gleam=mix(aqua,plum,veil)*(.062+.15*n.z)*bell(p.y-.12*sin(.5*t-4.*p.x),.22);
    vec3 rgb=sky+(lower+upper+gleam)*(.042+.958*smoothstep(.156,.426,length(pos()*vec2(.667,1.72))))*(.78+.26*outlet);
    outColor=vec4(albumLight(tone(rgb),pos()),1.);
}
