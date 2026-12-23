// Leaded glass wall: hand-cut pieces around a symbol, daylight wandering behind it
vec4 cut(vec2 p){ // running glass pieces: x id, y distance to lead, z second id
  vec2 g=floor(p),f=fract(p); float a=8.,b=8.; vec2 id=vec2(0.),m; for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){vec2 n=vec2(i,j),q=n+.14+.72*h22(g+n)-f; float d=dot(q,q); if(d<a){a=d;id=g+n;m=q;}}
  for(int j=-2;j<=2;j++)for(int i=-2;i<=2;i++){ int e=abs(i)+abs(j); if(e>2||e<1) continue; vec2 n=vec2(float(i),float(j))+id-g,q=n+.14+.72*h22(g+n)-f; b=min(b,dot(.5*(m+q),normalize(q-m)));} return vec4(h2(id+uSeed),b,h2(id*1.7+3.1),0); }
float window_shape(vec2 p,float k){ float lx=abs(p.x-k*.560),mi=1.-abs(k),hw=mix(.212,.262,mi),top=mix(.350,.462,mi),R=hw*1.62,ay=top-sqrt(R*R-(R-hw)*(R-hw)); vec2 q=vec2(lx,p.y-ay); return max(q.y>0.?length(q+vec2(R-hw,0.))-R:q.x-hw,-(p.y+.475)); } // distance to one window
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y;
  float k=0.,d,win,ld,id,zone=0.,inS=0.,vz=0.,lx=p.x; vec2 sc; vec3 s; float rose=step(.5,uP[7]);
  if(rose>.5){ // one great round window: symbol, twelve petals, twelve roundels, a beaded rim
    float z=.40*(.72+.56*J),ri=z*.60; sc=p; s=Sn(sc/z,0,0.)*z; inS=ss(px,-px,-s.x)*step(max(abs(sc.x),abs(sc.y)),z*.498); float r=length(p),an=atan(p.x,p.y),N=12.,A=2.*PI/N; float si=floor(an/A+.5),la=an-si*A; si=mod(si,N); vec2 e=vec2(sin(la),cos(la))*r; float y0=ri+.040,yc=.415;
    float dp=e.y<yc?max(abs(e.x)-(e.y*.2679-.0085),y0-e.y):length(e-vec2(0.,yc))-(yc*.2679-.0085); float s2=floor(an/A)+.5,lb=an-s2*A; s2=mod(s2,N); vec2 e2=vec2(sin(lb),cos(lb))*r; float dr=length(e2-vec2(0.,.553))-.058; float dm=r-ri,db=max(ri+.012-r,r-ri-.028),df=max(.628-r,r-.664); d=min(min(dp,dr),min(dm,min(db,df)));
    vec4 v; if(d==dm){ float seg=an/(2.*PI)*24.; ld=min(min(fract(seg),1.-fract(seg))*r*2.*PI/24.,-dm); id=h1(floor(seg)*3.); zone=2.; if(inS>.5){ ld=min(min(s.y,abs(s.x)),s.z+.0022); id=h2(floor((sc/z+.5)*5.)); zone=3.; } else ld=min(ld,abs(s.x)+step(z*.498,max(abs(sc.x),abs(sc.y)))); }
    else if(d==db||d==df){ float m=d==db?36.:96.; float seg=an/(2.*PI)*m; ld=min(min(fract(seg),1.-fract(seg))*r*2.*PI/m,-d); id=h1(floor(seg)*2.3+m); zone=1.; }
    else if(d==dr){ float a3=atan(e2.x,e2.y-.553),rr=length(e2-vec2(0.,.553)); float seg=a3/(2.*PI)*6.; ld=rr<.024?.024-rr:min(rr-.024,min(fract(seg),1.-fract(seg))*rr*2.*PI/6.); ld=min(ld,-d); id=rr<.024?.8:h1(floor(seg)+s2*7.); zone=rr<.024?1.:2.; }
    else { v=cut(vec2(e.x,e.y)*vec2(17.,14.)+si*13.+.22*vec2(sin(e.y*60.),sin(e.x*70.))); vec2 ie=vec2(e.x,e.y-(yc-.05)); float ro=length(ie)-.036; ld=v.y/15.; id=v.x*.8+.25*mod(si,2.)-.1; vz=v.z; if(ro<0.){ ld=-ro; id=.75; zone=1.; } else ld=min(ld,ro); ld=min(ld,-d);  }
    win=ss(px,-px,d);
  } else { // three pointed windows, bars crossing in their heads
    float w=.560; k=clamp(floor(p.x/w+.5),-1.,1.); lx=p.x-k*w; float mi=1.-abs(k); float hw=mix(.212,.262,mi),top=mix(.350,.462,mi),R=hw*1.62,ay=top-sqrt(R*R-(R-hw)*(R-hw)); vec2 q=vec2(abs(lx),p.y-ay); d=q.y>0.?length(q+vec2(R-hw,0.))-R:q.x-hw; d=max(d,-(p.y+.475)); win=ss(px,-px,d);
    if(win>0.){ float bar=1.; for(int i=0;i<2;i++){ float m=(float(i)*2.-1.)*hw/3.; vec2 l=vec2(lx,p.y-ay); bar=min(bar,l.y<0.?abs(lx-m):min(abs(length(l-vec2(m-R,0.))-R),abs(length(l-vec2(m+R,0.))-R))); } 
    float ry=length(vec2(lx,p.y-ay-(top-ay)*.60)),rq=hw*.235; float yb=min(abs(p.y+.335),abs(p.y+.205)); bar=min(bar,yb); if(ry<rq+.004){ float a4=atan(lx,p.y-ay-(top-ay)*.60); bar=min(abs(ry-rq),abs(ry-rq*(.52+.26*abs(cos(a4*2.))))+.001); }
    float z=mix(.33,.43,mi)*(.75+.5*J); sc=vec2(lx,p.y-mix(-.045,.005,mi)-RAISE*.3); s=Sn(sc/z,(k==0.?0:k<0.||rose>.5?1:2),0.)*z; inS=ss(px,-px,-s.x)*step(max(abs(sc.x),abs(sc.y)),z*.498); float rr=length(sc),r1=z*.535,r2=z*.605,an=atan(sc.x,sc.y);
    float seg=an/(2.*PI)*24.; float fan=min(fract(seg),1.-fract(seg))*rr*2.*PI/24.;
    if(rr<r2){ bar=1.; zone=1.; id=h1(floor(seg)+k*7.); ld=min(min(abs(rr-r1),abs(rr-r2)),fan); if(rr<r1){ zone=2.; id=h1(floor(seg)*3.+k*5.); ld=min(fan,abs(rr-r1)); if(inS>.5){ ld=min(min(s.y,abs(s.x)),s.z+.0022); id=.5; zone=3.; } else ld=min(ld,abs(s.x)+step(z*.498,max(abs(sc.x),abs(sc.y)))); } } else { vec4 v=cut(vec2(lx,p.y)*vec2(16.5,12.5)+k*17.+.30*vec2(sin(p.y*47.+k),sin(lx*53.))); id=v.x; vz=v.z; ld=min(v.y/14.5,abs(rr-r2)); }
    ld=min(ld,max(bar-.0036,0.)); } }
  // daylight: strong from above, wandering
  float sky=fb3(p*1.4+vec2(t*.09,t*.04)); vec2 L=vec2(DIRX*.55+.30*sin(t*.22),.30+.12*cos(t*.17)); float day=(.34+.50*ss(-.5,.45,p.y)+1.35*K*exp(-dot(p-L,p-L)*2.4))*(.55+.9*sky);
  vec3 c=vec3(0.); if(win>0.){
  float str=vn(vec2(p.x*46.+vn(p*9.)*5.,p.y*7.+id*40.)),bub=vn(p*170.+id*90.); float mat=.78+.30*str+.10*bub+.30*(id-.5);
  // glass as old windows have it: ruby, cobalt, green, amber and violet, led by the chosen colour
  float va=.10+.90*D5,iq=fract(id*7.31+vz*3.7),il=fract(id*13.7+vz*1.9); vec3 rub=vec3(.62,.035,.045),cob=vec3(.035,.13,.62),grn=vec3(.03,.33,.17),amb=vec3(.95,.46,.06),vio=vec3(.27,.07,.46); vec3 lead_=uB/max(max(uB.r,uB.g),max(uB.b,.05))*.72; lead_*=mix(vec3(1.),lead_,.55);
  vec3 ot=iq<.22?rub:iq<.48?cob:iq<.64?grn:iq<.86?amb:vio; ot=mix(lead_,ot,min(va*1.25,1.)); vec3 g=il<mix(.86,.40,va)?lead_*(.62+.75*fract(id*3.3)):ot; if(fract(id*5.1+vz)>.93) g=mix(uC,g,.25);
  if(zone>.5&&zone<1.5) g=mod(floor(id*97.),2.)<.5?mix(uC,amb,.35)*.85:mix(lead_,rub,.45*va); if(zone>1.5&&zone<2.5) g=mix(uA*2.6+uB*.04,cob*.30,.45*va)*(.6+.7*id);
  if(zone>2.5){ vec4 cl=uCells[(k==0.?0:k<0.||rose>.5?1:2)]; float zz=rose>.5?.40*(.72+.56*J):mix(.33,.43,1.-abs(k))*(.75+.5*J); vec3 nd=textureLod(uArt,(cl.xy+clamp(vec2(sc.x/zz+.5,.5-sc.y/zz),.004,.996))/cl.zw,0.).rgb; nd=pow(nd,vec3(2.2)); g=min(min(nd.r,nd.g),nd.b)>.90?mix(uC,vec3(1.),.12)*1.25:nd*1.25; }
  float gel=zone>2.5?near_words(uv-sc/vec2(as,1.),.26):near_words(uv,.26),wh=min(g.r,min(g.g,g.b)); g*=mix(vec3(1.),lead_*1.15,gel*ss(.15,.6,wh)); // behind the words the glass is thicker: a figure darkens as one piece
  c=g*mat*day*1.9; c+=g*g*day*day*.8; c*=exp(-1.25*gel); c*=.50+.50*ss(0.,.013,ld); // paint gathers at the leads
  float lw=zone>2.5?.0019:.0025; float le=ss(lw-px,lw+px,ld); c*=mix(.012,1.,le); }
  if(win<1.){
  float sd=exp(-max(d,0.)*13.); if(rose<.5&&d>0.) sd=min(1.,exp(-max(window_shape(p,-1.),0.)*13.)+exp(-max(window_shape(p,0.),0.)*13.)+exp(-max(window_shape(p,1.),0.)*13.)); float spill=sd; // light from all windows meets between them
  vec3 wall=uA*(.035+.05*fbm(p*7.))*(.3+day*spill)+mix(uB,uC,.25)*spill*spill*day*(.060-.035*rose); float jamb=ss(mix(.022,.007,rose),.0,d)*ss(-.002,.003,d); wall*=1.+2.2*jamb;
  c=mix(wall,c,win); }

  vec2 b=p-vec2(L.x*1.3,1.02); float ba=atan(b.x,-b.y); float beam=ss(.40,.95,vn(vec2(ba*13.,t*.16)))*exp(-length(b)*.95)*ss(1.75,.6,length(b)); c+=mix(uB,uC,.4)*beam*.13*K; 
  o=finish(c,fc); }
