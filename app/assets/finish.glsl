void main(){
    vec2 p=pos();
    mediump vec3 rgb=texture(field,uv).rgb;
    if(transition.x<.999){
        vec2 at=.5+(uv-.5)*(1.-.06*transition.x);
        rgb=mix(texture(past,at).rgb,rgb,transition.x);
    }
    if(layoutId==0 && abs(p.x)<.301 && abs(p.y)<.054) {
        float a=texture(mark,vec2(uv.x,1.-uv.y)).g;
        rgb=mix(rgb,vec3(1.),clamp((a-.001)*1.012,0.,1.));
    }
    outColor=vec4(rgb,1.);
}
