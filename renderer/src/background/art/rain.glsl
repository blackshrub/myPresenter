// Threads of light falling, brighter where they cross the figure; kind 1 lets them run out over a floor
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION; vec2 q=p; float fl=0.;
  if(uP[7]>.5){ float h=-.20,d=max(h+.16-p.y,0.); fl=ss(.0,.22,d); float k=1.+5.5*d*d+1.1*d; q.x=p.x/k; q.y=p.y-d*.9-3.2*d*d; }
  float z=.62+.50*J; vec2 c0=vec2(0.,RAISE*.42+.02); vec3 c=uA*(.10+.30*exp(-dot(p,p)*2.2)); vec3 warm=mix(uB,uC,.35); float rest_of=1.-.80*near_words(uv,.26); // the rain grows faint behind the words
  for(int i=0;i<4;i++){ float f=float(i),n=46.+f*31.; float x=q.x*n+f*11.3,id=floor(x),fx=fract(x)-.5; float a=h1(id+f*37.),b=h1(id*1.7+f*91.+4.),sp=(.05+.13*a)*(1.-.12*f); float len=.16+.34*b; float per=.62+.75*h1(id*2.3+f*13.);
    float y=q.y/per+t*sp/per+a*17.; float cy=floor(y),hh=(y-cy)*per; float al=ss(.30,.36,h2(vec2(id+f*50.,cy))); vec2 hd=vec2((id+.5-f*11.3)/n,q.y); float tr=ss(-.004,.004,hh)*exp(-hh/len*2.6)*al; float core=exp(-fx*fx*mix(34.,90.,a)); float head=exp(-pow(hh/(.010),2.))*al*exp(-fx*fx*22.);
    float m=0.; vec2 u=(vec2(hd.x,p.y)-c0)/z; if(fl<1.) m=ss(-.010,.012,wide(u))*(1.-fl); float am=(.22+.50*K)*(.45+.75*b)*(1.-.13*f)*rest_of; c+=mix(uB,uC,.25+.5*a)*core*tr*am*(1.+m*3.6)+uC*head*am*(1.1+2.*m); c+=warm*m*core*(.22+.34*K)*rest_of*(.8+.3*sin(t*.5+id)); }
  float g=wide((p-c0)/z); c+=warm*(1.-fl)*.22*K*exp(-max(-g,0.)*7.)*rest_of; c+=warm*fl*.10*exp(-pow(p.x*1.3,2.)); c*=ss(1.35,.35,length(p*vec2(.62,.8))); o=finish(c,fc); }
