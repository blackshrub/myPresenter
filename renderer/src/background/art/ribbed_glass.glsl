// A figure of light behind fluted glass: every rib bends it, the colours part a little at the edges
vec3 blk(vec2 p,float t){ float z=.54+.24*J; vec2 u=(p-vec2(D5*.4,RAISE*.42))/z; float g=wide(u)*z; float dk=words_band(p/vec2(uRes.x/uRes.y,1.)+.5,.26),ny=1.-.90*dk; // the lights behind the glass burn low in one band across the whole pane
  vec2 a=vec2(.55*sin(t*.11),.26*cos(t*.16)),b=vec2(-.62*cos(t*.09+1.),-.24*sin(t*.13)); vec3 c=uA*(.35+.25*(p.y+.5))+uB*.045*dk; c+=(uB*.55*exp(-dot(p-a,p-a)*4.)+mix(uA*1.6,uB,.35)*.75*exp(-dot(p-b,p-b)*3.)+mix(uB,uC,.45)*(.30+1.2*K)*exp(-max(-g,0.)*13.)*.55)*ny;
  float ln=0.; if(max(abs(u.x),abs(u.y))<.49){ vec3 s=S(u); ln=ss(.012,.005,s.y)*ss(.004,.018,s.x); } vec3 f=uC*(.75+1.5*K)*(1.-.72*ln); return mix(c,mix(f,uB*2.,dk)*exp(-dk*2.6),ss(-.010,.012,g)); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION; float n=19.; vec2 g=p,ax=vec2(1.,0.); if(uP[7]>.5){ g=vec2(p.x*.80+p.y*.60,-p.x*.60+p.y*.80); ax=vec2(.80,.60); }
  vec2 c0=vec2(D5*.4,RAISE*.42); float x=(g.x-(uP[7]>.5?c0.x*.80+c0.y*.60:c0.x))*n+.5,id=floor(x),f=fract(x)-.5; float lens=f*(1.+6.4*f*f)*1.25,w=1./n; float dr=.16*sin(t*.12+id*.21)*w; float dk=words_band(uv,.26),ny=1.-.72*dk;
  vec3 c=vec3(blk(p+ax*(-lens*w*.17+dr),t).x,blk(p+ax*(-lens*w*.22+dr),t).y,blk(p+ax*(-lens*w*.27+dr),t).z);
  float e=ss(.40,.5,abs(f)); c*=1.-.50*e; float la=DIRX*.35+.10*sin(t*.2),h1_=(f-la)*13.,h2_=(f+.44)*26.; c+=mix(uB,uC,.6)*exp(-h1_*h1_)*.11*(.3+K)*(.6+.4*sin(id*1.3+t*.3))*ny; c+=uC*.05*exp(-h2_*h2_)*ny; c*=.93+.10*vn(vec2(id*3.,p.y*2.));
  c*=ss(1.5,.35,length(p*vec2(.58,.8))); o=finish(c,fc); }
