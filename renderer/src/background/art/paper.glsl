// Five sheets of cut paper going down to a bright ground, a pale figure lying on it. Behind words the same sheets are cut from darker card
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y; vec2 c0=vec2(D5*.52,RAISE*.42); float z=.46+.50*J; const int N=5; 
  float la=(DIRX*.9)+.30*sin(t*.21); vec2 ld=normalize(vec2(sin(la)*1.1,.85)); vec2 q=p-c0,u0=q/z; float w0=far(u0)*z; vec2 e=vec2(.03,0.); vec2 G=vec2(far(u0+e.xy)-far(u0-e.xy),far(u0+e.yx)-far(u0-e.yx))/(2.*e.x); vec2 gn=G/max(length(G),.25);
  float fib=.93+.08*fb3(fc*.045)+.05*vn(fc*.7); float beam=.62+.50*K*exp(-dot(q-ld*.25,q-ld*.25)*2.2)+.10*sin(t*.4);
  float gel=near_words(uv,.42); vec3 card_sheet=mix(vec3(1.),uB/max(max(uB.r,uB.g),max(uB.b,.05)),.55*gel);
  // ground: glows from the middle
  vec3 lant=mix(uB,uC,.30)*(.55+1.5*K*exp(-dot(q,q)*9.))*beam*exp(-2.5*gel); 
  // figure: its shadow, then the pale sheet with creased lines
  vec3 s=S(u0)*z; float in_=max(abs(u0.x),abs(u0.y))<.49?1.:0.; float sh=ss(-.016,.010,Sn(clamp(u0+ld*.030/z*vec2(1.,1.),-.49,.49),0,1.).x*z); lant*=1.-.62*sh;
  vec2 e2=vec2(.006,0.); float bv=dot(vec2(Sn((q+e2.xy)/z,0,1.).x-Sn((q-e2.xy)/z,0,1.).x,Sn((q+e2.yx)/z,0,1.).x-Sn((q-e2.yx)/z,0,1.).x)*z/(2.*e2.x),ld); float rim=ss(.012,.0,s.x); vec3 fig=mix(uC,vec3(1.),.25)*(.92-.10*(q.y/z)-.55*rim*bv)*fib*beam*1.25; float ln=ss(.0034,.0012,min(s.y+step(s.x,.004),s.z)); fig*=card_sheet*exp(-1.95*gel); fig=mix(fig,uB*.75*exp(-3.4*gel),ln*.75); vec3 c=mix(lant,fig,in_*ss(-px,px,s.x));
  float T=1.; vec3 o_=vec3(0.); float sd=1.; float wa=fb3(p*1.5+3.)-.5,wb=fb3(p*1.5+17.)-.5;
  for(int i=N-1;i>=0;i--){ if(T<.01) break; float f=float(i)/float(N-1); float grow=.055+.60*pow(f,1.22)*(.72+.45*J); vec2 dr=vec2(sin(t*.31+f*2.4),cos(t*.24+f*1.9))*.011*(f+.2); float wob=(wa*cos(f*7.)+wb*sin(f*7.))*.10*(.25+f);
    float d=w0-dot(G,dr)+grow+wob,d2=w0+dot(G,ld)*(.020+.022*f)-dot(G,dr)+grow+wob; float hole=ss(-px,px,d);
    if(hole<.999){ vec3 pc=f<.26?mix(uB,uC,.10)*.80:f<.51?uB*.52:f<.76?mix(uB*.30,uA,.45):f<.99?uA*.62:uA*.26; pc*=exp(-1.7*gel*(1.-.5*f))*fib*(.70+.55*beam*exp(-dot(q,q)*(1.2+f))); float r_=ss(.0065,.0,-d); pc+=mix(uB,uC,.6)*r_*exp(-1.3*gel)*(.06+.55*max(-dot(gn,ld),0.))*(1.-.55*f); o_+=T*(1.-hole)*pc*sd; T*=hole; }
    sd*=mix(.20,1.,ss(-.014-.030*f,.022+.034*f,d2)); }
  c=o_+T*c*sd; c*=ss(1.5,.35,length(p*vec2(.6,.85))); o=finish(c,fc); }
