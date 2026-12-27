#version 450
// marcha de rayos con sombras: mucho cálculo por píxel y ramas distintas en cada uno
layout(location=0) out vec4 o;
float m(vec3 p){ vec3 q=mod(p+2.,4.)-2.; float s=length(q)-1.1; vec3 b=abs(q)-vec3(.85);
  float c=length(max(b,0.))+min(max(b.x,max(b.y,b.z)),0.); return min(max(c,-(length(q)-1.05)), max(s,.5-abs(q.y))); }
void main(){
  vec2 u=(gl_FragCoord.xy*2.-vec2(2560.,1440.))/1440.; vec3 ro=vec3(1.9,1.7,0.),rd=normalize(vec3(u,1.6)); float t=0.,d; int i;
  for(i=0;i<128;i++){ d=m(ro+rd*t); if(d<.001||t>60.) break; t+=d*.8; }
  vec3 c=vec3(.03,.04,.06);
  if(t<60.){ vec3 p=ro+rd*t; vec2 e=vec2(.002,0); vec3 n=normalize(vec3(m(p+e.xyy)-m(p-e.xyy),m(p+e.yxy)-m(p-e.yxy),m(p+e.yyx)-m(p-e.yyx)));
    vec3 l=normalize(vec3(.6,.8,-.5)); float s=1.,k=.03; for(int j=0;j<48;j++){ float h=m(p+l*k); s=min(s,10.*h/k); k+=clamp(h,.02,.3); if(s<.005||k>8.) break; }
    float ao=0.; for(int j=1;j<=5;j++) ao+=(float(j)*.12-m(p+n*float(j)*.12))/float(1<<j);
    c=mix(vec3(.49,.96,.78)*(max(dot(n,l),0.)*clamp(s,0.,1.)+.25*clamp(1.-ao*2.,0.,1.)),c,1.-exp(-.004*t*t)); }
  o=vec4(sqrt(clamp(c,0.,1.)),1.);
}
