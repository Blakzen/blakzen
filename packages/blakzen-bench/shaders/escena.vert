#version 450
// 1.600 toros en rejilla (cada uno, 64 × 24 cuadros), sin búferes: todo sale del número de vértice
layout(location=0) out vec3 vN; layout(location=1) out vec3 vP; layout(location=2) flat out uint vI;
const float TAU=6.28318530718;
void main(){
  int q=gl_VertexIndex/6, c=gl_VertexIndex%6;
  ivec2 o=ivec2(c==1||c==2||c==4?1:0, c==2||c==4||c==5?1:0);
  vec2 a=vec2(q%64+o.x, q/64+o.y)*TAU/vec2(64.,24.);
  vec3 n=vec3(cos(a.x)*cos(a.y), sin(a.x)*cos(a.y), sin(a.y));
  vec3 p=vec3(cos(a.x),sin(a.x),0.)*.62+n*.26;
  float r=float(gl_InstanceIndex)*.37; mat2 m=mat2(cos(r),sin(r),-sin(r),cos(r));
  p.yz=m*p.yz; n.yz=m*n.yz; p.xz=m*p.xz; n.xz=m*n.xz;
  int layer=gl_InstanceIndex/400; ivec2 g=ivec2(gl_InstanceIndex%25,(gl_InstanceIndex%400)/25);
  p+=vec3((vec2(g)-vec2(12.,7.5))*vec2(1.25,1.25), -float(3-layer)*2.2);
  vN=n; vP=p; vI=uint(gl_InstanceIndex);
  float z=-(p.z-12.); gl_Position=vec4(p.x*1.15*.5625, p.y*1.15, (z-1.)*(40./39.), z);
}
