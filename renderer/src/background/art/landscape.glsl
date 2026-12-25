// A landscape drawn with a pen: every slope, wave and beam is a line, light ink on a dark ground, with the symbol small in it
#define LINE .0017
vec2 mountains(vec2 p,float id,float base,float amp,float cell,float px,float lit){ // ink, and 1 where this range covers what is behind
  float x=p.x/cell+id*7.31,i=floor(x),first=9.,n=0.,d=0.; vec2 r=vec2(0.); if(p.y>base+amp+.04) return vec2(0.);
  for(int k=-2;k<=2;k++){ float m=i+float(k); vec2 q=h22(vec2(m,id)); float o2=h2(vec2(m+3.,id+5.)),c=(m+.25+.5*q.x-id*7.31)*cell,dx=abs(p.x-c),e=base+amp*(.50+.50*q.y)-dx*(.80+.42*o2)-p.y; if(o2>first||e<-.03) continue; // which mountain stands in front here
    if(e<.03) e+=((vn(vec2(p.x*26.,m+id*9.))-.5)*.030+(vn(vec2(p.x*75.,m))-.5)*.010)*ss(0.,.05,dx)*amp*3.2*ss(.03,.02,e); if(e<0.) continue; first=o2; n=m; r=q; d=e; }
  if(first>8.) return vec2(0.); float c=(n+.25+.5*r.x-id*7.31)*cell,H=amp*(.50+.50*r.y),sl=.80+.42*first,dx=p.x-c;
  float dn=base+H-p.y,cx=(vn(vec2(dn*13.,n*3.7+id))-.5)*.46*min(dn,.2)+(r.x-.5)*.35*dn,s=dx-cx,sd=s*lit>0.?1.:0.,f=abs(s)*sl/max(dn,.004); // the crest that comes down from the top parts light from shade
  float v=(dn-abs(s)*sl*.92)*(100.+20.*r.x)+n*.37,id2=floor(v+.5),len=mix(.10+.30*h2(vec2(id2,n)),.55+.50*h2(vec2(id2+7.,n)),sd);
  float w=mix(.10,.27,sd)*ss(len,len*.45,f)*ss(.0,.03,dn)*(1.-.55*ss(.10,amp*1.15,dn)),ink=max(stripe(v,w,150.*px),stroke(d*.74,LINE*1.05,px)); ink=max(ink,stroke(s*.8,LINE*.75,px)*step(.30,vn(vec2(dn*30.,n)))*ss(amp*1.0,amp*.3,dn));
  return vec2(ink,1.); }
float hill(float x,float id,float base,float amp){ return base+amp*(sin(x*2.1+id*2.4)+.55*sin(x*4.3+id*5.1)+.12*sin(x*11.+id)); }
vec2 furrows(vec2 p,float id,float base,float amp,float px,float lit){ // a ploughed field: rows that run together at the far edge
  float h=hill(p.x,id,base,amp),d=h-p.y; if(d<0.) return vec2(0.); float x0=.35*sin(id*3.7),k=1./(d+.075),X=(p.x-x0)*k,v=X*2.7+.35*sin(d*13.+id),r=vn(vec2(floor(v+.5)*1.7,d*22.)); vec2 g=vec2(2.7*k,2.7*X*k); float a=length(g)*px,w=(.085+.115*ss(-.9,.9,lit*sin(p.x*3.+id)))*ss(.0,.05,d)*(.6+.6*r);
  return vec2(max(max(stripe(v,w,a),stripe(v+.42,.035*ss(.02,.09,d),a)*step(.38,r)*.8),stroke(d,LINE*1.1,px)),1.); }
vec2 field(vec2 p,float id,float base,float amp,float px,float lit,float dens,float t){ // a round hill in lines that lie over it like terraces
  float h=hill(p.x,id,base,amp),d=h-p.y; if(d<0.) return vec2(0.); float e=.02,sl=(hill(p.x+e,id,base,amp)-hill(p.x-e,id,base,amp))/(2.*e);
  float warp=.045*sin(p.x*5.+id*3.+d*9.)*ss(0.,.12,d); float y=pow(d+warp*d*3.,.78),v=y*dens,g=dens*.78*pow(max(d,.004),-.22)*px*1.15; float li=ss(-.55,.55,-sl*lit*1.6+.35*sin(p.x*3.+id+d*14.));
  float w=.060+.19*li*(.55+.45*vn(vec2(p.x*7.+floor(v+.5)*2.3,floor(v+.5))))*(1.-.5*ss(.1,.5,d)); return vec2(max(stripe(v,w,g),stroke(d,LINE*1.1,px)),1.); }
float pine(vec2 p,float hgt,float px){ float y=p.y/hgt; if(y<-.02||y>1.) return -1.; float wd=.24*hgt*(1.-y)*(.80+.20*abs(sin(y*22.))); if(abs(p.x)>wd+.002) return -1.; // -1 beside the tree
  float v=(p.y-abs(p.x)*.75)/hgt*13.; return max(stripe(v,.25,13.*px/hgt*1.25),stroke(p.x,LINE*.6,px)); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y,px=1./uRes.y,t=uT*MOTION; vec2 p=(uv-.5)*vec2(as,1.); float lit=DIRX<0.?-1.:1.,sway=sin(t*.055)*.020;
  float dk=near_words(uv,.30),kind=uP[7]; vec2 sun=vec2(DIRX*.92,.255+.012*sin(t*.07)); float hz=-.075; if(kind>.5&&kind<1.5) sun.y=.20;
  // sky: the sun, its beams, and level lines that grow thick where there is light or cloud. Each line ends at its own length
  vec2 q=p-sun; float r=length(q),R=.074,glow=exp(-max(r-R,0.)*3.6),an=atan(q.x,q.y); float cl=fb3(p*vec2(1.5,5.2)+vec2(t*.016,uSeed)),ink=0.,far_=.0;
  float vy=p.y*74.+(cl-.5)*5.,w=clamp((kind>1.5?.30:.40)*glow*(.35+.75*K)+(kind>1.5?.45:.72)*max(cl-.50,0.)-.004-.045*h2(vec2(floor(vy+.5),7.)),0.,.32)*ss(R+.012,R+.05,r); ink=stripe(vy,w,74.*px*1.25);
  float na=48.,va=an/(2.*PI)*na,ia=floor(va+.5),lr=.055+.060*h2(vec2(ia,3.))+(mod(ia,2.)<.5?.05:0.),br=ss(R+.016,R+.020,r)*ss(R+.018+lr,R+.010+lr,r); ink=mix(ink,0.,ss(R+.17,R+.03,r)*ss(R,R+.004,r)); ink=max(ink,stroke((va-ia)*2.*PI*r/na,LINE*.8,px)*br);
  ink=max(ink,stroke(r-R,LINE*1.5,px)); if(r<R) ink=max(ink,stripe((q.y+q.x*.25)*95.,.10+.26*ss(R,-R,q.y+.02),95.*px)*ss(R,R-.006,r));
  float tone=.40+.45*glow; vec3 g=uA*(.78+.16*vn(p*2.3+5.))+uB*glow*(.05+.13*K); float cover=1.;
  float z=.20+.34*J; vec2 at=vec2(D5*.60,0.); int stage=kind>.5&&kind<1.5?1:2; // the layer the symbol stands on
  bool under=kind<.5&&p.y<hill(p.x+sway*1.8,6.2+uSeed,-.255,.042); // behind the near hills nothing of the mountains shows
  for(int n=0;n<4;n++){ float fn=float(n); vec2 l=vec2(0.); vec2 o_=p+vec2(sway*(fn+1.)*.6,0.);
    if(kind<.5){ if(n<2){ if(!under&&p.y<.29) l=n==0?mountains(o_,1.+uSeed,-.06,.30,.36,px,lit):mountains(o_,4.+uSeed,-.20,.27,.27,px,lit); }
      else { float b=n==2?-.255:-.40,a=.022+.010*fn; l=field(o_,fn*3.1+uSeed,b,a,px,lit,34.+8.*fn,t); // the near hills carry pines
        if(p.y<b+a*1.7+(n==2?.115:.185)) for(int k=-1;k<=1;k++){ float cs=n==2?.052:.085,i=floor(o_.x/cs)+float(k),rr=h2(vec2(i,fn+uSeed)),x=(i+.5+.5*(rr-.5))*cs; if(rr<(n==2?.35:.42)||abs(x-at.x)<z*(n==2?.55:.0)) continue; float ht=cs*(1.15+1.0*h2(vec2(i+9.,fn))); vec2 u=vec2(o_.x-x,p.y-hill(x,fn*3.1+uSeed,b,a)+.006); u.x+=u.y*u.y*sin(t*.5+x*9.)*.12; float v=pine(u,ht,px); if(v>=0.) l=vec2(v,1.); } } }
    else if(kind<1.5){ if(n==0) l=mountains(o_,2.+uSeed,hz-.012,.10,.30,px,lit)*step(hz,p.y);
      else if(n==1&&p.y<hz){ float d=hz-p.y,per=.16/(d+.045),X=(p.x+sway)*per; float wv=sin(X*7.+t*.35+4.*vn(vec2(X*1.3,d*7.)))*.30+sin(X*3.1-t*.22)*.38; float v=pow(d,.62)*46.+wv*ss(0.,.05,d),id=floor(v+.5),gg=46.*.62*pow(max(d,.002),-.38)*px*1.1;
        float path=exp(-pow((p.x-sun.x)/(.055+d*.42),2.)),sw=vn(vec2(X*4.5+t*.16+id*3.7,id*1.31)); float w2=(.03+.34*path*(.4+.8*K)*ss(.22,.62,sw)+.17*ss(.44,.80,sw)); l=vec2(stripe(v,min(w2,.40),gg),1.); } }
    else { float b=n==0?.045:n==1?-.085:n==2?-.235:-.41,a=n==0?.052:n==1?.040:.030; l=n==1||n==3?furrows(o_,fn*2.3+uSeed,b,a,px,lit):field(o_,fn*2.3+uSeed,b,a,px,lit,40.+6.*fn,t); }
    if(l.y>.5){ ink=l.x; tone=mix(.34,.80,fn/3.)+.22*exp(-length(p-sun)*2.2); g=uA*mix(.94,.62,fn/3.)+uB*glow*.05; }
    if(n==stage){ // the symbol stands here, before the next hill
      float gy=kind<.5?hill(at.x+sway*1.8,6.2+uSeed,-.255,.042):kind<1.5?hz-.055:hill(at.x+sway*1.8,4.6+uSeed,-.235,.030); vec2 c=vec2(at.x-sway*(kind<1.5&&kind>.5?-1.:0.),gy+z*.415+RAISE*.3+(kind>.5&&kind<1.5?.004*sin(t*.6):0.)); vec2 u=(p-c)/z; if(kind>.5&&kind<1.5) u=mat2(1.,.02*sin(t*.45),-.02*sin(t*.45),1.)*u;
      if(max(abs(u.x),abs(u.y))<.49&&(p.y>gy-.02||kind>1.5)){ vec3 s=Sn(u,0,0.); float in_=ss(-px,px,s.x*z); vec2 e=vec2(.014,0.); vec2 G=vec2(Sn(u+e.xy,0,2.).x-Sn(u-e.xy,0,2.).x,Sn(u+e.yx,0,2.).x-Sn(u-e.yx,0,2.).x)/(2.*e.x); float li=clamp(.36-.62*dot(G,normalize(vec2(lit,.8)))*ss(.07,0.,s.x),0.,1.);
        float halo=ss(-.010,-.003,s.x*z); ink*=1.-halo; float ht=stripe((u.x*.70+u.y*.72)*z*135.,.27*li,135.*px)*in_*.75; float ln=max(max(stroke(s.x*z,LINE,px),stroke(s.y*z,LINE,px)),stroke(s.z*z,LINE*.55,px)*.65); ink=max(ink,max(ht,ln)); tone=mix(tone,1.,halo); g=mix(g,uA*.80+uB*.05,in_); } } }
  vec3 pen=mix(uB*.85,uC,clamp(tone,0.,1.))*(.50+.62*K); vec3 c=mix(g,mix(pen,uB*.24,.88*dk),ink*(1.-.25*dk)); c*=ss(1.55,.45,length(p*vec2(.62,.85))); o=finish(c,fc); }
