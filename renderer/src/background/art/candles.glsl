// About twenty candles in the dark, some in focus. Everything bright stays below the words
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y; float M=floor(mix(14.,30.,J)+.5),pw=.7+.9*K;
  vec3 c=uA*.05+uA*.30*exp(-pow((p.y+.42)*2.6,2.)); float gl=0.;
  for(int i=0;i<30;i++){ float fi=float(i); if(fi>=M) break; float f=fi/(M-1.); // far to near
    float r=h1(fi*3.7+1.),slot=fract(fi*.618034+.21),bx=(slot-.5+(r-.5)*.25/M)*(as+.10); if(abs(p.x-bx)>.75) continue; // too far to light this spot
    float r2=h1(fi*9.1+2.),r3=h1(fi*5.3+3.); vec2 b=vec2(bx,mix(-.155,-.415,pow(f,.85))+(r2-.5)*.13); float z=mix(.62,1.35,f);
    float foc=abs(f-.45); float bl=.0022+.028*ss(.12,.55,foc)*(.5+r3); // blur radius
    float fk=1.+.07*sin(t*2.9+r*40.)*sin(t*1.3+r2*25.)+.04*sin(t*6.1+r*70.); vec2 q=p-b;
    vec2 l=q-vec2(0.,.05*z); if(abs(q.x)<.10*z&&q.y<.16*z){ q.x-=(.0055*sin(t*1.5+r*30.)+.003*sin(t*3.7+r2*50.))*ss(0.,.07*z,q.y); float hw=.0215*z; float wax=ss(hw+bl*.8+px,hw-bl*.8-px,abs(q.x))*ss(bl*.6+px,-bl*.6-px,q.y); float rd=sqrt(max(0.,1.-pow(q.x/(hw+bl),2.))); float sub=exp(min(q.y,0.)/(.055*z)); vec3 wc=uA*.05*rd+mix(uB*.55,uC*.75,sub*sub)*sub*.62*fk*(.30+.70*rd)*pw+uB*.05*rd*exp(min(q.y,0.)/(.20*z)); c=mix(c,wc,wax);
      float H=.058*z*fk,W=.0165*z; vec2 g=q-vec2(0.,H*.86); float yy=g.y/H; float tear=mix(1.,.30,ss(-.30,1.05,yy)); vec2 e=vec2(g.x/((W+bl*.75)*mix(tear,1.,ss(.006,.024,bl))),g.y/(H*mix(1.,.72,ss(.006,.026,bl))+bl*.30)); float dd=length(e); float ed=.035+px*1.5/W+ss(.002,.010,bl)*.10+mix(.16,0.,ss(.002,.010,bl)); float body=ss(1.+ed*.4,1.-ed*1.6,dd);
      vec2 co=vec2(g.x/(W*.8),(g.y+H*.18)/(H*.72)); float hot=mix(ss(1.25,.15,length(co)),.55+.35*ss(.4,.95,dd),ss(.008,.026,bl)); vec3 fl=mix(uB*1.5+uC*.12,uC*3.4,hot)*mix(1.,.50,ss(.008,.030,bl)); float base=ss(-H*.98,-H*.55,g.y); fl=mix(uB*.45,fl,mix(base,1.,ss(.004,.012,bl))); c=mix(c,fl*fk*pw,body); }
    float d2=dot(l,l),e=exp(-d2*7.),e3=e*e*e; gl+=(exp(-sqrt(d2)/(.030*z+bl))*.16+e3*e3*.018+e*.0055)*fk; }
  c+=mix(uB,uC,.12)*gl*pw; o=finish(c,fc); }
