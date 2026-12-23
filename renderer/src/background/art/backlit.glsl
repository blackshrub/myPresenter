// A dark plaster wall; the symbol stands off it with its light hidden behind. uP[7]: the light itself falls on a curtain
float H(vec2 p){ mat2 m=mat2(.8,.6,-.6,.8); return fb3(m*p*vec2(4.,5.))+vn(m*p*19.+4.)*.10+vn(m*m*p*61.)*.035; }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y;
  float z=.66+.60*J; vec2 q=p-vec2(D5*.52,RAISE*.42); vec3 c; float br=(.90+.10*sin(t*.9)*sin(t*.37+1.))*(1.-.88*near_words(uv,.44)); // the hidden light burns low behind the words
  if(uP[7]<.5){
    float w=wide(q/z)*z; vec2 e=vec2(.02,0.); vec2 G=vec2(far(q/z+e.xy)-far(q/z-e.xy),far(q/z+e.yx)-far(q/z-e.yx)); vec2 dir=-G/max(length(G),1e-3); // away from the symbol
    vec3 s=S(q/z)*z; float box=max(abs(q.x),abs(q.y))/z; float body=box<.496?ss(-px,px,s.x):0.; float ou=max(-w,0.);
    float sa=DIRX*.9+.55*sin(t*.42); vec2 sd=vec2(sin(sa),cos(sa)); float side=1.+.34*dot(dir,sd);
    float hz=fb3(p*1.9+vec2(t*.10,-t*.06)); float hl=(exp(-ou*36.)*1.7+exp(-ou*10.)*.50*(.7+.6*hz)+exp(-ou*3.0)*.13*(.5+hz))*side*br;
    float h=H(p),rel=(H(p+dir*.006)-h)/.006; float tex=clamp(1.-rel*.040*ss(.0,.05,ou),.45,1.6)*(.90+.20*h); // the light grazes the plaster
    float T=hl*(.45+1.75*K); c=uA*(.035+.06*h)*ss(1.25,.25,length(p*vec2(.62,.95)))*1.2; c+=mix(uB,uC,ss(.10,1.5,T))*T*tex;
    // the front stays dark metal: a thin worn edge, engraved lines, a trace of the room
    float brs=vn(vec2(q.x*7.,q.y*230.))*.5+vn(vec2(q.x*160.,q.y*9.))*.5; float ed=ss(.0070*z,.0,s.x); vec2 e2=vec2(.004,0.); vec2 nn=vec2(Sn((q+e2.xy)/z,0,1.).x-Sn((q-e2.xy)/z,0,1.).x,Sn((q+e2.yx)/z,0,1.).x-Sn((q-e2.yx)/z,0,1.).x); nn/=max(length(nn),1e-4);
    float bev=ed*(.18+.82*max(dot(-nn,normalize(vec2(sd.x,.8))),0.)); float line=ss(.0030,.0008,min(s.y+step(s.x,.006)*.1,s.z)); vec3 fr=uA*(.10+.11*brs)+uB*.035*(.4+.8*brs)*(.5+q.y/z)+mix(uB,uC,.35)*(bev*.60+line*.13)*(.45+K); c=mix(c,fr,body);
  } else {
    // cloth: soft pleats, wider and narrower, breathing a little
    float s1=p.x+.018*sin(t*.5+p.x*3.+p.y*1.3)+.03*fb3(vec2(p.x*2.1,p.y*.55-t*.012)); float ph=s1*44.+3.2*vn(vec2(s1*5.,1.)); float fo=cos(ph),sh=.5+.5*fo; sh=mix(sh,.5+.5*cos(ph*.5+1.3),.30); float de=-sin(ph);
    vec2 u=q; u.x+=de*.0028; u.y+=fo*.0035; float w=wide(u/z)*z; float b=.010+.010*sh; float lit=ss(-b,b*.9,w); float ou=max(-w,0.);
    float weave=.90+.13*vn(vec2(fc.x*.75,fc.y*.16))+.09*vn(vec2(fc.x*.2,fc.y*.9)); float slope=.62+.55*de*(DIRX<0.?-1.:1.)*min(abs(DIRX)*2.,1.); float cl=(.16+.95*sh*sh)*(.55+.55*slope)*weave;
    vec3 s=S(clamp(u/z,-.49,.49))*z; float line=ss(.0034,.0012,min(s.y,s.z))*step(max(abs(u.x),abs(u.y))/z,.488); lit*=1.-.55*line;
    float T=(lit*1.9+exp(-ou*13.)*.30+exp(-ou*3.4)*.09)*(.45+1.5*K)*br*(.86+.28*fb3(p*2.+t*.10)); c=uA*(.05+.55*cl)*.75; c+=mix(uB,uC,ss(.10,1.6,T*cl*1.2))*T*cl*1.35; c*=mix(1.,.55,ss(.15,.62,-p.y));
  }
  c*=ss(1.45,.35,length(p*vec2(.6,.9))); o=finish(c,fc); }
