#version 450
layout(location=0) in vec3 vN; layout(location=1) in vec3 vP; layout(location=2) flat in uint vI;
layout(location=0) out vec4 o;
float h(vec3 p){ p=fract(p*.3183099+.1); p*=17.; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
float ns(vec3 x){ vec3 i=floor(x),f=fract(x); f=f*f*(3.-2.*f);
  return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
             mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
void main(){
  vec3 n=normalize(vN), v=normalize(vec3(0,0,12)-vP); float t=0.,a=.5; vec3 q=vP*4.;
  for(int i=0;i<4;i++){ t+=a*ns(q); q*=2.03; a*=.5; }
  vec3 base=mix(vec3(.05,.35,.28),vec3(.5,.96,.8),t)*(.6+.4*fract(float(vI)*.618)), c=base*.04;
  for(int i=0;i<16;i++){ float k=float(i)*2.399963; vec3 L=vec3(cos(k)*sqrt(float(i))*3.,sin(k)*sqrt(float(i))*2.2,4.)-vP;
    float d2=dot(L,L); L*=inversesqrt(d2); vec3 H=normalize(L+v);
    c+=(base*max(dot(n,L),0.)+vec3(.4)*pow(max(dot(n,H),0.),48.))*6./(d2+4.); }
  o=vec4(c/(1.+c),1.);
}
