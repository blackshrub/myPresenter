// The sky in long pen strokes that flow around the stars, the sun or nothing but the wind
float t_; float breeze(vec2 p){ return p.y+.050*sin(p.x*2.6+t_*.05+uSeed)+.022*sin(p.x*6.1-t_*.08+p.y*4.)+.055*(vn(p*vec2(2.1,3.4)+uSeed+t_*.012)-.5); }
void swirl(inout float f,vec2 p,vec2 c,float R,float s,inout float glow){ vec2 d=p-c; float r2=dot(d,d),e=s*exp(-r2/(R*R)); if(r2>R*R*9.) return; glow+=exp(-r2/(R*R*.55)); f=mix(f+e,breeze(c)+e,ss(R*1.45,R*.35,sqrt(r2))); } // the wind stands still in the middle, so the rings close around it
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y,px=1./uRes.y,t=uT*MOTION,kind=uP[7]; vec2 p=(uv-.5)*vec2(as,1.); float dk=near_words(uv,.32),glow=0.,b=.04*sin(t*.07),size=.72+.56*J; t_=t;
  float f=breeze(p); vec2 sun=vec2(DIRX*.80,.205); float core=0.;
  if(kind<.5){ for(int i=0;i<7;i++){ float n=float(i); vec2 r=h22(vec2(n+1.,uSeed)); vec2 c=vec2((n+.5)/7.*as-as*.5+(r.x-.5)*.14,.215+.21*fract(n*.618+.3)+.05*r.y); float R=(.050+.034*r.x)*size; if(i==(DIRX<0.?1:5)){ R=.125*size; c.y=.285; } swirl(f,p,c,R,R*(1.75+b)*(mod(n,2.)<.5?1.:-1.),glow); float d=length(p-c); core=max(core,ss(R*.17+px,R*.17-px,d)*(.85+.15*sin(t*.9+n*3.))); } }
  else if(kind<1.5){ for(int i=0;i<6;i++){ float n=float(i); vec2 r=h22(vec2(n+4.,uSeed)); float sd=mod(n,2.)<.5?-1.:1.; vec2 c=vec2(sd*(.40+.42*r.x)+.03*sin(t*.06+n),(n-2.5)*.165+.05*r.y); swirl(f,p,c,(.115+.075*r.y)*size,(.235+.10*r.x+b*.3)*size*(mod(floor(n*.5),2.)<.5?1.:-1.),glow); } glow*=.55; }
  else { float d=length(p-sun),R=.115*size; core=ss(R+px,R-px,d); swirl(f,p,sun,.27*size,(.46+b*.3)*size,glow); glow=exp(-max(d-R,0.)*3.4)*1.2; }
  float N=62.,v=f*N,g=length(vec2(dFdx(v),dFdy(v)))+1e-5,id=floor(v+.5);
  float a=dot(p,vec2(1.,.75))*7.5-t*.16+h2(vec2(id,3.))*17.,dash=ss(.26,.46,vn(vec2(a,id*2.71)))*(.55+.45*vn(vec2(a*2.7,id))); float L=clamp(glow,0.,1.2),W=(.00150+.0023*vn(vec2(a*.6,id*1.9))+.0017*L)*(.72+.5*K)*(1.-.45*dk),w=min(W/px*g,.40);
  float ink=stripe(v,w,g)*dash; float tone=clamp(.28+.62*L+.22*(vn(p*3.+9.)-.4),0.,1.); vec3 bg=uA*(.78+.30*fb3(p*1.7+uSeed))+uB*L*(.05+.10*K); vec3 pen=mix(uB*.78,uC,tone)*(.45+.66*K);
  if(kind<.5||kind>1.5){ for(int n=0;n<2;n++){ float m=float(n),h=-.335-.075*m+.034*sin(p.x*(2.3+m)+uSeed+m*2.)+.014*sin(p.x*5.7+m*4.),d=h-p.y; if(d<0.) continue; float vv=(d+.02*sin(p.x*6.+m*3.+d*20.))*66.,i2=floor(vv+.5); ink=max(stripe(vv,.10+.13*vn(vec2(p.x*7.,i2*1.3+m)),66.*px*1.2),stroke(d,.0019,px)); bg=uA*(.58-.12*m); pen=mix(uB*.80,uC,.30+.18*m)*(.42+.55*K); core=0.; } }
  if(core>0.){ float rr=kind>1.5?stripe(length(p-sun)*95.,.32,95.*px):1.; pen=mix(pen,uC*(.75+.6*K),core); ink=mix(ink,rr,core); }
  vec3 c=mix(bg,mix(pen,uB*.20,.90*dk),ink); c*=ss(1.7,.45,length(p*vec2(.58,.82))); o=finish(c,fc); }
