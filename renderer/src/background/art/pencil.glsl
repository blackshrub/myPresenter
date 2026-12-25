// A page of a sketchbook: strokes that miss each other by a hair, guide lines left standing, shade in loose hatching. Pencil, chalk or a drawing on blue paper
float chalk,plan;
vec2 shake(vec2 u,float n,float t){ vec2 a=u*3.1+n*17.3,b=u*12.+n*5.1; return ((vec2(vn(a+t*.11),vn(a+vec2(31.,9.-t*.09)))-.5)*.024+(vec2(vn(b),vn(b+19.))-.5)*.0060)*(1.-.85*plan); } // every pass over a line wanders by itself, and slowly changes
float line(float d,float w,float px){ return ss(w+px*.8,w*.45-px*.3,abs(d)); }
vec2 sketch(vec2 u,int n,float z,float px,float t,vec2 ld){ // ink, and how much of the page the figure covers
  if(max(abs(u.x),abs(u.y))>.53) return vec2(0.); vec3 s0=Sn(u,n,2.); if(max(s0.x,-min(s0.y,s0.z))<-.045) return vec2(0.); float ink=0.,W=.0019*(1.+.8*chalk),body=0.; float id0=float(n)*3.;
  for(int k=0;k<3;k++){ float f=float(k); vec2 v=clamp(u+shake(u,f+id0,t),-.49,.49); vec3 s=Sn(v,n,0.); if(k==0) body=ss(-px,px,s.x*z);
    float press=.58+.42*ss(.22,.70,vn(u*8.+f*7.7+id0)); press*=k==0?1.:.70; if(plan>.5&&k>0) press=0.; float l=max(line(s.x*z,W*1.25,px),line(s.y*z,W,px)); if(k<2) l=max(l,line(s.z*z,W*.62,px)*.62); ink=max(ink,l*press); }
  vec2 e=vec2(.014,0.),c=clamp(u,-.475,.475); vec2 G=vec2(Sn(c+e.xy,n,2.).x-Sn(c-e.xy,n,2.).x,Sn(c+e.yx,n,2.).x-Sn(c-e.yx,n,2.).x)/(2.*e.x); float in_=Sn(c,n,1.).x,li=clamp(.40-.66*dot(G,ld)*ss(.075,0.,in_),0.,1.);
  vec2 h=plan>.5?vec2(.7071):vec2(.56,.83); float a=dot(u,vec2(-h.y,h.x))*z,b=dot(u,h)*z; float F=plan>.5?78.:92.,v=a*F+(vn(u*4.+id0)-.5)*1.5*(1.-plan),id=floor(v+.5),run=b*9.+h2(vec2(id,id0))*9.; float br=ss(.0,.16,abs(fract(run)-.5)*2.-.10-.25*h2(vec2(floor(run),id)));
  float edge=ss(-.012*h2(vec2(id,4.)),.004,in_); ink=max(ink,stripe(v,.05+.25*li,F*px)*mix(br,1.,plan)*edge*ss(.12,.42,li)*.85); return vec2(ink,max(body,0.)); }
vec2 turned(vec2 q,float a){ float c=cos(a),s=sin(a); return vec2(c*q.x+s*q.y,c*q.y-s*q.x); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y,px=1./uRes.y,t=uT*MOTION; vec2 p=(uv-.5)*vec2(as,1.),pc=fc*1080./uRes.y; chalk=uP[7]>.5&&uP[7]<1.5?1.:0.; plan=uP[7]>1.5?1.:0.;
  float z=.46+.60*J,la=DIRX*1.1+.35*sin(t*.17); vec2 ld=normalize(vec2(sin(la),.9)),c0=vec2(D5*.52,RAISE*.42),q=p-c0,u=q/z; float dk=near_words(uv,.32),side=D5<-.2?-1.:D5>.2?1.:0.;
  // paper, a wiped board, or blue paper with its grid
  float tooth=vn(pc*.46)*.55+vn(pc*.95)*.45,fib=vn(vec2(pc.x*.05,pc.y*.55)); float wipe=chalk>.5?fbm(p*vec2(1.3,2.7)+mat2(.8,.6,-.6,.8)*p*2.+uSeed):0.; vec3 g=uA*(.84+.24*fib+.18*tooth)*(.80+.45*exp(-dot(p-vec2(DIRX*.5,.3),p-vec2(DIRX*.5,.3))*1.1)); g=mix(g,uA*(.72+.35*wipe)+uB*.050*ss(.42,.85,wipe),chalk);
  float ink=0.,grid=0.,sweep=exp(-pow(dot(p,vec2(.94,.34))-(fract(t*.022+.35)*3.6-1.8),2.)*4.); if(plan>.5){ vec2 a=abs(fract(p*24.+.5)-.5)/24.,b=abs(fract(p*4.8+.5)-.5)/4.8; grid=max(ss(px*1.2,px*.2,min(a.x,a.y))*.16,ss(px*1.7,px*.5,min(b.x,b.y))*.34); g=uA*(.90+.12*tooth); }
  // guide lines: axes, a circle and a box that the figure was measured with
  float rr=length(q),far_=ss(z*1.02,z*.30,rr); vec2 k=q+(vec2(vn(p.yx*3.+2.),vn(p*3.+8.))-.5)*.008*(1.-plan); float G0=max(line(k.x,.0008,px)*far_,line(k.y+z*.02,.0008,px)*far_); G0=max(G0,line(length(k)-z*.505,.0008,px)*(.45+.55*ss(.3,.7,vn(vec2(atan(q.x,q.y)*2.,3.))))); G0=max(G0,line(k.x*.7071+k.y*.7071,.0007,px)*far_*.7); if(plan>.5){ vec2 b=abs(abs(q)-vec2(z*.505)); G0=max(G0,line(abs(q.y+z*.60),.0008,px)*step(abs(q.x),z*.505)); G0=max(G0,line(b.x,.0010,px)*step(abs(q.y+z*.57),z*.055)); G0=max(G0,line(abs(q.x)-abs(q.y+z*.60)*2.6-z*.505+abs(q.y+z*.60)*5.2,.0010,px)*step(abs(q.y+z*.60),.010)); }
  ink=max(ink,G0*.42);
  vec2 S0=sketch(u,0,z,px,t,ld); float cov=S0.y; ink=max(ink*(1.-.65*S0.y),S0.x);
  // shade on the page beside the figure, away from the light
  if(plan<.5&&max(abs(u.x),abs(u.y))<1.){ vec2 h=vec2(.56,.83); float a=dot(q,vec2(-h.y,h.x)),b=dot(q,h),v=a*70.+(vn(p*3.)-.5)*1.7,id=floor(v+.5),w=wide(clamp(u+ld*.10,-1.45,1.45))*z; float m=ss(-.125-.05*h2(vec2(id,2.)),-.02,w)*(1.-S0.y)*ss(.0,.10,vn(vec2(id*.7,b*5.))-.22); ink=max(ink,stripe(v,.13,70.*px)*m*.52); }
  if(uCells[1].xy!=uCells[0].xy) for(int i=1;i<4;i++){ // small studies of the companions beside it
    float f=float(i); vec2 c=side==0.?(i==1?vec2(-.665,.205):i==2?vec2(.665,.225):vec2(.650,-.255)):(i==1?vec2(-side*.40,.315):i==2?vec2(-side*.700,.150):vec2(-side*.56,-.290)); float zz=(i==2?.335:.29)*(.86+.28*J); vec2 l=turned(p-c,(h1(f)-.5)*.42+.012*sin(t*.3+f*2.)); if(max(abs(l.x),abs(l.y))>zz*.56) continue; vec2 s=sketch(l/zz,i,zz,px,t,ld); ink=max(ink*(1.-.8*s.y),max(s.x*.86,line(length(l)-zz*.53,.0007,px)*.22)); cov=max(cov,s.y*.7); }
  // the tip catches on the tooth of the paper
  float bite=mix(ss(ink*1.35-1.05,ink*1.35-.35,tooth),1.,0.); ink*=mix(mix(.55+.60*(1.-bite),.36+.90*(1.-bite),chalk),1.,plan); 
  float dust=chalk>.5?.10*ss(.03,0.,abs(wide(clamp(u,-1.45,1.45))*z))*(.4+.9*tooth):0.; vec3 pen=mix(uB,uC,mix(.84,.92,chalk))*(.62+.66*K)*(.90+.34*sweep); g=mix(g,g*.86+uB*.022,cov*.55); vec3 c=mix(g,pen,dust*(1.-dk)); c=mix(c,(uB*.5+uC*.10)*(.88+.55*sweep),grid*(1.-.6*dk)); c=mix(c,mix(pen,uB*.26,.88*dk),clamp(ink,0.,1.)); c*=ss(1.6,.45,length(p*vec2(.60,.85))); o=finish(c,fc); }
