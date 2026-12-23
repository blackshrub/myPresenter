// Dark rock split open: the figure is the opening, light comes through it and along the cracks (0); a doorway with its round stone rolled aside, the figure stands in the light (1)
vec3 vor(vec2 p){ // distance to the crack, and which piece this is
  vec2 n=floor(p),f=p-n,mr=vec2(0.),mg=vec2(0.); float md=8.; for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){ vec2 g=vec2(float(i),float(j)),r=g+.1+.8*h22(n+g+uSeed)-f; float d=dot(r,r); if(d<md){md=d;mr=r;mg=g;} }
  float b=8.; for(int j=-2;j<=2;j++)for(int i=-2;i<=2;i++){ int m=abs(i)+abs(j); if(m>2||m<1) continue; vec2 g=mg+vec2(float(i),float(j)),r=g+.1+.8*h22(n+g+uSeed)-f; b=min(b,dot(.5*(mr+r),normalize(r-mr))); } return vec3(b,n+mg); }
vec3 rough(vec2 p){ // rough stone: height and slope, steep places stay bare of finer detail as in weathered rock
  float a=.5,s=0.; vec2 d=vec2(0.),c=vec2(1.,0.); for(int i=0;i<5;i++){ vec3 n=vnd(p); vec2 g=a*vec2(c.x*n.y+c.y*n.z,c.x*n.z-c.y*n.y); float w=1./(1.+.9*dot(d,d)); d+=g*w; s+=a*n.x*w; p=mat2(1.6,1.2,-1.2,1.6)*p+7.1; c=vec2(1.6*c.x-1.2*c.y,1.2*c.x+1.6*c.y); a*=.5; } return vec3(s,d); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y; float z=.66+.50*J; vec2 c0=vec2(D5*.5,RAISE*.42),q=p-c0; bool doorway=uP[7]>.5; float g,rs=.150*z,rock_shape=-1.; vec2 bq=vec2(0.);
  if(doorway){ float hw=.128*z; vec2 d=q-vec2(0.,.085*z); g=d.y>0.?hw-length(d):min(hw-abs(d.x),d.y+.255*z); bq=q-vec2(.305*z,-.170*z+rs); rock_shape=rs-length(bq); } else g=wide(q/z)*z;
  if(abs(g)<.07||abs(rock_shape)<.03){ vec2 jag=vec2(fb3(p*9.),fb3(p*9.+31.))-.5; float a=dot(jag,vec2(.022,.016))*ss(.07,.03,abs(g)); g+=a; rock_shape+=dot(jag,vec2(.008,-.010)); }
  float out_=max(-g,0.),near=exp(-out_*4.2),gel=near_words(uv,.22),pul=.88+.12*sin(t*.45)+.08*sin(t*.93+p.x*3.); vec3 c=vec3(0.); float la=DIRX*1.2+.3*sin(t*.2); vec2 G=normalize(-q+vec2(0.,doorway?.02*z:0.)+.001);
  if(g<.004){ // the rock
    bool wheel=rock_shape>0.; vec3 v=vec3(1.,3.,5.); float cr=1.; if(!wheel){ vec2 wq=p*2.7+(vec2(fb3(p*3.1),fb3(p*3.1+9.))-.5)*.75; v=vor(wq); cr=v.x/2.7; }
    float hi=h2(v.yz+3.); vec3 k=rough(wheel?bq*6.:p*5.2+v.yz*3.7); vec2 tilt=vec2(hi-.5,h2(v.yz+8.)-.5)*.75; if(wheel) tilt=bq/rs*ss(.62,1.,length(bq)/rs)*1.5; vec3 n=normalize(vec3(-k.yz*.55+tilt,1.)); vec3 ld=normalize(vec3(la,.75,.50)); float df=max(dot(n,ld),0.),back=max(dot(n.xy,G),0.);
    vec3 rock=mix(uA*.55,mix(uA,uB,.30),.35)*(.05+.95*df)*(.45+.95*k.x); rock+=mix(uB,uC,.25)*back*near*(.25+.9*K); rock*=ss(0.,.035,cr)*.55+.45; if(wheel) rock*=.55+.45*ss(0.,.10*rs,rock_shape); else if(doorway) rock*=.35+.65*ss(0.,.05*z,-rock_shape);
    float w=.0016+.0085*near*(.5+hi)+(k.x-.35)*.0035; vec3 L=mix(uB,uC,.55); c=mix(rock,uA*.02,ss(w+.006,w,cr)); if(cr<.15){ float along=near*(.35+.9*K)*pul*(.5+.8*vn(p*6.-vec2(0.,t*.15))); c+=L*ss(w,w*.25,cr)*along*2.+mix(uB,uC,.2)*exp(-cr*46.)*along*.5; }
    c+=mix(uB,uC,.3)*exp(-out_*17.)*.5*(.3+K)*(wheel?.5:1.); if(out_<1.) c+=mix(uB,uC,.35)*.10*K*exp(-out_*2.4)*vn(p*2.+vec2(t*.05,0.)); if(wheel) c+=mix(uB,uC,.5)*ss(.09*rs,0.,rock_shape)*max(dot(bq,vec2(-1.,.15))/rs,0.)*near*(.3+K)*1.3; }
  c*=exp(-1.1*gel);
  if(g>-.0015){ // the light behind it, deeper in where words stand
    vec3 li=mix(mix(uB,uC,.35)*1.1,uC*(1.7+2.1*K),ss(.0,.05,g))*pul*(.80+.35*fb3(p*3.+vec2(0.,-t*.12))); if(doorway){ float zf=.30*z; vec2 u=(q-vec2(0.,.012*z))/zf; if(max(abs(u.x),abs(u.y))<.49){ vec3 s=S(u)*zf; li=mix(li,mix(uA,uB,.55)*(.9-.5*ss(-.3,.3,u.y))+uC*.55*ss(.0022,.0006,min(s.y,s.z)),ss(-px,px,s.x)); } } li*=mix(vec3(1.),uB/(lum(uB)+.05)*.5+.5,gel*.7)*exp(-3.1*gel); c=mix(c,li,ss(-.0015,.0025,g)); }
  c*=ss(1.4,.35,length(p*vec2(.6,.8))); o=finish(c,fc); }
