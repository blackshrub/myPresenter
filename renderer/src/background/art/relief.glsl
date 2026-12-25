// Shape out of nothing but parallel lines: they climb over the symbol, and grow thick on the side of the light
float rise_(vec2 u){ float a=max(abs(u.x),abs(u.y))<.49?Sn(u,0,2.).x:-.06; return ss(-.014,.048,a); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y,px=1./uRes.y,t=uT*MOTION; vec2 p=(uv-.5)*vec2(as,1.); float kind=uP[7],z=.52+.62*J; vec2 c0=vec2(D5*.55,RAISE*.42),q=p-c0,u=q/z; float dk=near_words(uv,.34);
  float N=78.,A=.030; vec2 e=vec2(.0045,0.); vec2 w1=p*vec2(1.25,1.9)+vec2(t*.035,uSeed); vec3 n0=vnd(w1),n1_=vnd(w1*2.1+vec2(3.-t*.05,1.7)); // a cloth in slow air, with its slope
  float cloth=n0.x*.085+n1_.x*.026; vec2 dc=n0.yz*vec2(1.25,1.9)*.085+n1_.yz*vec2(1.25,1.9)*2.1*.026;
  float h=rise_(u); vec2 dh=vec2(rise_(u+e.xy)-rise_(u-e.xy),rise_(u+e.yx)-rise_(u-e.yx))/(2.*e.x*z)*A; vec2 G=dh+dc; float H=cloth+A*h;
  float v,g; vec2 along; if(kind<.5){ v=(p.y-H)*N; along=vec2(-G.x,1.-G.y); } else if(kind<1.5){ float r=length(q)+1e-4; v=(r-H-t*.0015)*N; along=q/r-G; } else { vec2 d=normalize(vec2(.62,1.)); v=(dot(p,d)-H)*N; along=d-G; } g=length(along)*N*px;
  float la=DIRX*1.15+.55*sin(t*.19); vec2 ld=normalize(vec2(sin(la),.85)); float li=dot(G,-ld); // slopes that face the light
  float in_=ss(-.004,.012,max(abs(u.x),abs(u.y))<.49?Sn(u,0,0.).x:-1.); vec3 s=max(abs(u.x),abs(u.y))<.49?Sn(u,0,0.):vec3(-1.,1.,1.); float groove=ss(.0052,.0016,s.y*z)*in_+.55*ss(.0036,.0010,s.z*z)*in_;
  float sweep=exp(-pow(dot(p,normalize(vec2(1.,.35)))-(fract(t*.018)*3.4-1.7),2.)*5.); float w=.058+.27*clamp(li*1.10+.16,0.,1.)+in_*.125+.06*sweep; w*=1.-.82*groove; w=clamp(w*(1.-.42*dk),.03,.44);
  float l=stripe(v,w,g); float tone=clamp(.10+.85*clamp(li*1.1+.12,0.,1.)+.55*in_+.30*sweep,0.,1.); vec3 pen=mix(uB*.72,uC,tone)*(.42+.72*K); pen=mix(pen,uB*(.13+.42*in_),.88*dk);
  vec3 bg=uA*(.70+.34*exp(-dot(q,q)*2.4))+uB*.035*sweep; bg*=1.-.25*in_; vec3 c=mix(bg,pen,l); c*=ss(1.55,.40,length(p*vec2(.60,.85))); o=finish(c,fc); }
