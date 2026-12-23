#undef main
#undef gl_FragCoord
void main(){
  uP=float[10](kSet[0].x,kSet[0].y,kSet[0].z,kSet[0].w,kSet[1].x,kSet[1].y,kSet[1].z,kSet[1].w,kSet[2].x,kSet[2].y);
  kAt=vec4(gl_FragCoord.x,uRes.y-gl_FragCoord.y,gl_FragCoord.zw); work(); }
