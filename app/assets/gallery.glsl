// Projector pixels -> physical painting UV. The same homography drives the 3D sleeve.
uniform mat3 paintingUV;
uniform float departure;
float strokeD(vec2 p,vec2 a,vec2 b){
    vec2 v=b-a;
    return length(p-a-v*sat(dot(p-a,v)/dot(v,v)));
}
float signedBox(vec2 p,vec2 b){
    vec2 q=abs(p)-b;
    return length(max(q,0.))+min(max(q.x,q.y),0.);
}
vec3 architecture(vec2 p,vec3 key,vec3 accent,float t,float energy){
    // Geometry sampled from the wall picture, including the legs that cross in front of the door.
    vec2 w=p-vec2(.36,.47);
    float arch=length(vec2(w.x,max(0.,abs(w.y)-.101)*.68))-.050;
    float slit=signedBox(p-vec2(.171,.423),vec2(.066,.28));
    float pillar=min(strokeD(p,vec2(.674,.002),vec2(.677,.761)),strokeD(p,vec2(.73,.112),vec2(.738,.74)));
    pillar=min(pillar,strokeD(p,vec2(.73,.112),vec2(.89,.338)));
    pillar=min(pillar,strokeD(p,vec2(.764,.004),vec2(.939,.302)));
    float seat=min(strokeD(p,vec2(.448,.824),vec2(.531,.63)),strokeD(p,vec2(.522,.843),vec2(.613,.648)));
    seat=min(seat,strokeD(p,vec2(.53,.628),vec2(.581,.809)));
    seat=min(seat,strokeD(p,vec2(.613,.648),vec2(.636,.798)));
    seat=min(seat,strokeD(p,vec2(.533,.628),vec2(.613,.648)));
    seat=min(seat,strokeD(p,vec2(.532,.624),vec2(.578,.531)));
    seat=min(seat,strokeD(p,vec2(.578,.531),vec2(.641,.549)));
    seat=min(seat,strokeD(p,vec2(.641,.549),vec2(.613,.648)));
    float floorLine=min(strokeD(p,vec2(.0,.777),vec2(.36,.695)),strokeD(p,vec2(.36,.695),vec2(.68,.761)));
    float scan=bell(p.x+.29*p.y-.58-.53*sin(.73*t),.138);
    vec3 white=vec3(1.,.89,.72);
    float door=1.-smoothstep(-.014,.006,min(arch,slit));
    float rays=smoothstep(.61,.73,p.y)*bell(w.x-.39*(p.y-.68),.055+.52*max(0.,p.y-.64));
    float heat=.38+.32*sin(5.*p.y-1.41*t)+.25*energy;
    vec3 hall=mix(key,accent,.5+.5*sin(7.*p.y-t))*door*(.22+heat*.29);
    hall+=mix(key,white,.44)*(rays*(.16+.19*energy)+profile(arch,.007)*(.57+.43*heat));
    hall+=accent*profile(slit,.005)*(.22+.43*scan);
    hall+=mix(key,white,.55)*profile(floorLine,.004)*(.13+.61*scan);
    hall+=mix(accent,white,.69)*profile(seat,.005)*(.28+.84*scan+.22*energy);
    hall+=mix(white,key,.51)*profile(pillar,.006)*(.46+.69*heat+.53*scan);
    return hall;
}
vec3 gallery(vec3 source,vec2 p){
    vec3 hit=paintingUV*vec3((p*vec2(.5625,1.)+.5)*vec2(1280.,720.),1.);
    vec2 art=hit.xy/hit.z;
    vec2 q=(art-.5)*vec2(1.44,1.);
    float d=signedBox(q,vec2(.72,.5));
    float t=motion.x,energy=sat(motion.y*.8+motion.z*.46);
    float s=.5+.5*sin(.44*t+2.5*q.x-2.*q.y);
    vec3 key=mix(recordA,vec3(.99,.67,.33),.4);
    vec3 accent=mix(recordB,vec3(.18,.76,1.),.5);
    vec3 tint=mix(key,accent,s);
    if(d<-.027)return architecture(art,key,accent,t,energy)*(.54+.46*departure)+.025*tint;
    // The painting blocks the rear light. Two folds of colored mist peel away from the outer lip.
    vec3 clouds=curl(.86*q,t*.54);
    float tide=.5+.5*sin(3.6*q.x+4.6*q.y-1.2*t+clouds.z);
    float f=max(0.,d);
    float width=.101+.065*energy+.083*tide;
    float beam=profile(f,width)*(.32+.7*tide+.26*energy);
    float haze=profile(f+.18*clouds.y,.31+.16*energy)*(.41+.56*clouds.r);
    float fold=abs(d-.058-.121*tide-.055*energy-.12*clouds.z);
    float caustic=profile(fold,.017+.02*tide)*(.09+.32*tide);
    float edge=profile(d-.018,.022);
    float core=profile(d-.013,.008);
    vec3 aura=tint*(haze+beam)+mix(tint,vec3(.92,.8,.67),.28)*caustic;
    aura+=mix(tint,vec3(1.,.97,.85),.57)*(edge*.55+core*.58);
    float under=1.-.72*smoothstep(.19,.324,p.y);
    float title=1.-.79*smoothstep(.28,.48,p.x)*(1.-smoothstep(.09,.25,abs(p.y+.02)));
    vec3 base=source*mix(.18,.63,smoothstep(.06,.63,d))+.05*tint;
    vec3 color=base*under*title+tone(aura)*smoothstep(-.027,.012,d);
    return color;
}
