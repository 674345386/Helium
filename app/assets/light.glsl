void main(){
    vec2 p=pos();
    mediump vec4 src=texture(field,uv);
    mediump vec3 rgb=src.rgb;
    if(src.a>.001){
        float dist=abs(length(p/axes)-phase.y)*.414/phase.y;
        float f=smoothstep(-.069,.41,p.y);
        float core=1.-smoothstep(.0022+.002*f*f,.0074+.015*f*f,dist);
        rgb=mix(rgb,vec3(1.,.987,1.),core*src.a);
    }
    mediump float grain=texture(flow,gl_FragCoord.xy/512.).a-.5;
    rgb+=grain*.008;
    if(transition.x<.999)rgb=mix(texture(past,.5+(uv-.5)*(1.-.06*transition.x)).rgb,rgb,transition.x);
    if(layoutId==0 && abs(p.x)<.301 && abs(p.y)<.054) {
        float ink=texture(mark,vec2(uv.x,1.-uv.y)).g;
        ink=clamp((ink-.001)*1.012,0.,1.);
        rgb=mix(rgb,vec3(1.),ink);
    }
    outColor=vec4(rgb,1.);
}
