// Petals are offset shells. A radial twist turns expansion into opening.
vec3 petals(float r,float a,float size,float lobes,float turns,float drift,vec3 cold,vec3 warm,float seed) {
    float t=motion.x;
    float z=(r-size);
    float curv=9.*z*z+.48*sin(4.2*z+t*.51+seed);
    float q=(a+z*turns+curv)*lobes+drift;
    float lip=.5+.5*cos(q);
    float fluted=sin(q+.41*sin(q));
    float fan=sqrt(.024+lip);
    float y=z-(.097+.023*sin(.93*t+seed))*fan-.019*fluted-.014*sin(3.*a+seed+.71*t);
    float pitch=.52+.47*cos(3.*a-.60*t+seed+fan*1.25);
    float fold=bell(y+.039,.064);
    float vein=profile(fluted-.6,.083)*fold;
    float ribs=.5+.5*sin(6.*q+8.*sin(q)+32.*z);
    float tip=profile(y,.0048);
    float silk=profile(y+.018,.021);
    float edge=profile(y-.022-.016*fluted,.0021);
    float base=bell(y+.038,.115);
    vec3 dye=mix(cold,warm,sat(.65*pitch+.42*fan+.13*sin(q)));
    vec3 col=dye*(.17*base+.64*fold*(.61+.19*ribs+.52*fluted)+.24*vein);
    col+=(.67*dye+.26*warm)*silk;
    col+=mix(dye,vec3(1.,.89,.72),.43)*(tip*(.67+.72*pitch)+.31*edge);
    return col*(.59+.5*lip+.25*sound.z);
}
void main(){
    vec2 p=pos();
    vec2 q=p*vec2(.742,1.);
    float t=motion.x, hit=motion.y;
    float a=atan(q.y,q.x+.000001);
    float r=length(q);
    float open=.53+.43*sin(t*1.13+.5*sin(t*.45));
    float swing=.56*sin(.59*t)+.19*hit;
    float e=.031*hit+.021*sound.x;
    float hue=.45+.43*cos(.37*t-.85+2.*a);
    vec3 ember=mix(vec3(1.,.036,.225),vec3(.99,.26,.018),hue);
    vec3 gold=mix(vec3(1.,.47,.037),vec3(1.,.87,.26),hue);
    vec3 claret=mix(vec3(.25,.008,.42),vec3(.84,.008,.43),1.-hue);
    vec3 lilac=mix(vec3(.15,.12,1.),vec3(1.,.052,.59),hue);
    vec3 n=curl(q*1.2,t*.51);
    float rim=r+.023*n.x;
    vec3 background=vec3(.038,.004,.032)+claret*(.064+.38*bell(rim-.4,.17)*(.56+n.g));
    float turn=swing+1.71;
    vec3 outer=petals(rim,a,.298+e+.037*open,11.,-turn*.6,.89*t,lilac,claret,.73);
    vec3 mid=petals(r+.006*n.z,a,.243+.041*open+e,8.,turn,-1.75*t,claret,ember,3.);
    vec3 inner=petals(r,a,.173+.044*open+e,7.,turn+.58,-1.75*t-.96*open,ember,gold,1.);
    float halo=profile(r-.19-e+.028*sin(a*7.-t*1.67),.057);
    vec3 centerLight=ember*.29*halo;
    float shield=smoothstep(.124,.219,r-.014*open);
    vec3 c=inner*.97+mid*.74+outer*.62+centerLight;
    c*=.78+.33*sound.y;
    outColor=vec4(albumLight(tone(background+c*shield*(.04+.96*smoothstep(.198,.304,length(p*vec2(.68,1.28))))),pos()),1.);
}
