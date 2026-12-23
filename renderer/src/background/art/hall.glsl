// A row of arches with daylight at the end; the figure of light stands there, above the words. Arches come closer very slowly, the light runs towards you over the stone floor
float arch(vec2 q){ return q.y>0.?.30-length(q):.30-abs(q.x); } // inside > 0, open towards the floor
vec3 floor_light(vec2 q,float s,vec3 L,float br,float far_dist,float gy){ // the floor at scale s: slabs that come along with the arches, and a path of light from the far end
  vec2 g=vec2(q.x/s*5.,gy); vec2 id=vec2(floor(g.x+.5*mod(floor(g.y),2.)),floor(g.y)),f=vec2(fract(g.x+.5*mod(floor(g.y),2.)),fract(g.y)); float e=min(min(f.x,1.-f.x)*.9,min(f.y,1.-f.y)*1.4),nat=ss(.0,.06+.012/s,e); float n=vn(id*3.7+1.)*.5+.5*fb3(g*vec2(1.,1.6));
  float x=q.x/s,x1=x/(.085+.06*n),x2=x/.24,jl=exp(-x1*x1)+.42*exp(-x2*x2); vec3 c=mix(uA,uB,.16)*(.10+.13*n)*mix(.55,1.,nat); return c+L*jl*(.55+.75*n)*mix(.45,1.,nat)*(.07+.62*K)*br*exp(-far_dist*1.05); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y; vec2 v0=vec2(DIRX*.05*sin(t*.11),.19); vec2 q=p-v0; float rest_of=exp(-2.3*near_words(uv,.34)),tip_end=exp(-2.3*near_words(uv,.13)); // lights near the words burn low
  float ph=fract(t*.035); const int N=8; const float R=1.33,S0=.56; vec3 c=vec3(0.); float T=1.; float sway=.012*sin(t*.2),sf=-q.y/.40;
  vec3 L=mix(uB,uC,.55); float br=.92+.08*sin(t*.37);
  for(int i=0;i<N;i++){ float f=float(N-1-i)+ph-1.; float s=S0*pow(R,f); float mf=ss(-px,px,-q.y-.40*s)*(i==N-1?ss(0.,1.,ph):1.); if(mf>0.){ c+=T*mf*floor_light(q,max(sf,.2),L,br*rest_of,max(sf-S0,0.)*1.25,(log(max(sf,.2)/S0)/log(R)-t*.035)*3.); T*=1.-mf; if(T<.004) break; }
    float dep=f/float(N-2); vec2 u=q/s; u.x+=sway*(1.-dep); float d=arch(u)*s; if(d>px) continue; float hole=ss(-px,px,d); float T0=T;
    float lit=exp(-max(-d,0.)*mix(9.,2.4,dep)/(.4+K)); float side=ss(.0,.05*s,-d); float wall=mix(.55,.030,pow(clamp(dep,0.,1.),.55)); float tex=.90+.16*fb3((u+float(i))*vec2(5.,9.));
    vec3 w=mix(mix(uB,uC,.25),uA*1.1,ss(.0,.75,dep))*wall*(.25+1.3*lit*rest_of)*tex; w+=L*(1.-side)*(.75-.50*dep)*(.35+.9*K)*exp(-max(-d,0.)*46.)*(.6+.4*ss(-.3,.3,u.x*sign(DIRX+.01)))*rest_of;
    w*=mix(.45,1.,ss(0.,.16*s,q.y+.40*s)); float fd=ss(1.,1.5,f/float(N-1)); w*=1.-.7*fd; hole=mix(1.,hole,i==N-1?ss(0.,1.,ph):1.); c+=T*(1.-hole)*w; T*=hole; if(T<.004) break; }
  // the end: daylight and figure
  if(T>.004){ float z=.225+.095*J; vec2 u=(q-vec2(0.,.030))/z; float g=wide(u)*z; vec3 ls=max(abs(u.x),abs(u.y))<.49?S(u)*z:vec3(-1.,1.,1.); vec3 e=mix(uB*.62,L,.35+.35*exp(-dot(q,q)*20.))*(.22+.62*K)*br; e+=mix(uB,uC,.6)*.34*exp(-max(-g,0.)*24.)*(.4+K); vec3 fi=uC*(1.15+1.3*K)*(1.-.72*ss(.0030,.0008,min(ls.y,ls.z))); e=mix(e,fi,ss(-px,px,g)); c+=T*e*tip_end; }
  c+=L*.10*K*exp(-dot(q,q)*5.)*rest_of;
  c*=ss(1.4,.35,length(p*vec2(.6,.8))); o=finish(c,fc); }
