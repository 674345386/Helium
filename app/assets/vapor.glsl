// A cool shadow, a band of rose light and a moving warm face.
// Periods are independent so that no two successive breaths are identical.
vec3 gas(vec2 p, vec3 e){
    float t=phase.w;
    float age=phase.x;
    float side=smoothstep(-.24,.24,p.x);
    float wind=sin(.155*t+5.2*p.x);
    float trail=e.z+.013*sin(e.x*9.+age*.28)+.014*wind;
    vec2 q=vec2(p.x*(.95+.075*e.y),p.y*.82);
    q.x+=p.y*p.y*(side-.5)*.95;
    q.y+=.29*e.z+.05*sin(4.*p.x-.159*t);
    q*=.63;
    vec2 v=vec2(.005*t,.015*t);
    vec2 f0=texture(flow,q*.54+v*.61).rg-.5;
    vec2 f1=texture(flow,mat2(.77,.64,-.64,.77)*q+v*.78+.128*f0).gb-.5;
    vec2 warp=q+f0*.174+f1*.083;
    vec3 vol=texture(flow,warp*1.06+v*.96).rgb-.5;
    vec3 sub=texture(flow,warp*1.74+vol.rg*.051+v*1.31).rgb-.5;
    float drift=.068*f0.x+.051*f1.y+.047*vol.g+.020*sub.x;
    float z=trail+drift+.019*vol.x;
    float banks=bell(z-.085,.155)+.31*bell(z-.21,.18);
    float gate=smoothstep(-.065,.028,e.z)*(1.-smoothstep(.21,.48,e.z));
    float nearSide=.52+.48*smoothstep(.25,.94,abs(e.x));
    float crown=.64+.36*sin(t*.162+e.x*4.1-e.y*4.2+1.6*f0.x);
    float envelope=gate*banks*nearSide*(.5+.5*crown);
    // Multiple folded sheets, with a denser rim next to grazing incidence.
    float sheet=z-.089+.123*vol.y+.052*sub.z+.073*f1.x;
    float silks=bell(sheet,.046)*.21+bell(sheet,.010)*.22+bell(sheet+.012,.004)*.07;
    float strand=z-.152-.18*vol.x-.075*sub.y+.105*f0.x;
    float veil=bell(strand,.068)*.135+bell(strand,.016)*.165+bell(strand-.016,.005)*.065;
    float plume=smoothstep(-.30,.48,vol.z*.65+sub.x*.29+f1.x*.65+f0.y*.60);
    float filigree=bell(.48*vol.x+sub.y*.36+.34*f0.y,.048);
    float volume=envelope*(.14*plume+silks*(.48+plume)+veil*(.4+plume)+.065*filigree*plume);
    float haze=.065*bell(z,.172)*(.6+plume)*smoothstep(-.09,.045,e.z);
    return vec3(volume,haze,vol.y);
}
void main(){
    vec2 p=pos();
    vec3 e=shape(p);
    float t=phase.x, inhale=phase.z, d=e.z;
    float south=smoothstep(-.22,1.04,e.y);
    float foot=south*south;
    float warm=.5+.5*sin(.119*t+1.48*p.x-1.7*p.y+.29*sin(t*.21)+.48*sound.y);
    float indigo=smoothstep(-.73,.98,sin(t*.088-1.38+2.29*p.x+1.56*p.y+.35*sound.y));
    float horizon=clamp(.5+p.y,0.,1.);
    mediump vec3 bg=mix(vec3(.083,.004,.034),vec3(.307,.013,.180),horizon);
    bg+=vec3(.032,-.002,-.023)*warm;
    bg=mix(bg,mix(vec3(.059,.014,.11),vec3(.21,.052,.321),horizon),.92*indigo);
    bg*=1.045-.30*p.x*p.x;
    mediump vec3 red=mix(vec3(.99,.25,.532),vec3(1.,.422,.331),warm*.82);
    mediump vec3 tint=mix(red,vec3(.52,.343,1.),indigo*.91);
    mediump vec3 rim=mix(vec3(1.,.53,.813),vec3(1.,.736,.60),warm*.84);
    rim=mix(rim,vec3(.737,.584,1.),indigo);
    vec3 mist=gas(p,e);
    float gain=.90+.19*inhale+.14*sound.x+.09*sound.w;
    float glint=pow(max(0.,dot(e.xy,vec2(cos(.223*t),sin(.223*t)))),10.);
    float spindrift=mist.x*(.83+.37*inhale+.42*sound.y+.23*sound.z)+mist.y;
    mediump vec3 smoke=mix(tint,rim,.43+.55*mist.z);
    mediump vec3 rgb=bg+smoke*spindrift*.70;
    // Outer penumbra and refracted illumination inside the lower bowl.
    float pool=bell(d-.014*foot,.094+.115*foot);
    float air=bell(d,.036+.087*foot);
    float bloom=bell(d,.0145+.066*foot);
    rgb+=tint*pool*(.075+.087*foot+.055*glint)*gain;
    rgb+=rim*air*(.082+.218*foot)*gain;
    rgb+=rim*bloom*(.256+.041*foot+.046*sound.z)*gain;
    float bed=bell(p.x,.422)*bell(p.y-.485,.133);
    rgb+=rim*.070*bed*gain;
    // Smooth roll-off for the brightest regions on a projected wall.
    mediump vec3 excess=max(rgb-.76,vec3(0.));
    rgb=min(rgb,vec3(.76))+.24*(1.-exp(-excess/.24));
    float f=smoothstep(-.174,1.05,e.y);
    float scatter=f*f;
    float width=.0053+.00050*phase.z+.00038*sound.x+.048*scatter;
    float corona=bell(e.z,width*1.67)*(.39-.135*f);
    float energy=1.-smoothstep(.00,1.,f)*.81;
    float feather=.28+.72*f;
    float sheen=.90+.049*phase.z+.066*sound.w;
    float fog=corona+bell(d,width)*feather*energy*sheen;
    float spine=(1.-feather)*energy*sheen;
    outColor=vec4(albumLight(mix(rgb,vec3(1.,.987,1.),fog),pos()),min(1.,spine/max(.001,1.-fog))*(layoutId==0?1.:(layoutId==5?0.:.22)));
}
