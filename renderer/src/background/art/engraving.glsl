// Line engraving: every tone is a line. Light lines on a coloured ground, open hatching inside the figure, rays or sky around it
float hat(float v,float w){ float f=abs(fract(v)-.5)*2.,a=clamp(fwidth(v)*2.,.001,1.); return ss(-a,a,w-1.+1.-f)*ss(1.6,.6,a); }
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION; float z=.50+.62*J; vec2 c0=vec2(D5*.5,RAISE*.42),q=p-c0,u=q/z;
  float la=DIRX*1.1+.45*sin(t*.23); vec2 ld=normalize(vec2(sin(la),.9)); vec3 s=S(u); float in_=max(abs(u.x),abs(u.y))<.49?1.:0.; float w=wide(u)*z; float px=1./uRes.y; float dk=near_words(uv,.36),thin_line=1.-.62*dk,dimmed=1.-.80*dk; // towards the words the burin presses less: thinner, quieter lines on the same ground
  // around the figure
  float r=length(q),an=atan(q.x,q.y),l=0.; float cl=fb3(p*vec2(1.5,2.6)+vec2(t*.02,3.)),glow=exp(-max(-w,0.)*3.2);
  if(uP[7]<.5){ float beam=(.55+.45*sin(an*12.+1.2*sin(t*.17)))*(.65+.35*sin(an*5.-t*.12)); float hw=(.00115+.0033*beam*glow+.0012*cl)*(.45+.95*K)*thin_line; float n=56.; // half width of a line, in screen heights
    for(int k_=0;k_<5;k_++){ float v=an/(2.*PI)*n+(k_>0?.5:0.),id=floor(v+.5),dl=abs(v-id)*2.*PI*r/n; float r0=k_==0?.05:n*.0021*(.80+.75*h2(vec2(id,n))); float ta=ss(r0,r0+.10,r); float br=mix(1.,ss(.22,.34,vn(vec2(id*1.7+n,r*6.-t*.22))),.8); l=max(l,ss(px,-px,dl-hw*ta*br)*ta*step(.02,br)); if(k_>0) n*=2.; } }
  else { float y=p.y*86.+2.6*sin(p.x*2.1+cl*5.+t*.05)+9.*cl; float w0=clamp(.05+.95*(cl-.36)+.40*glow*K,.03,.58)*thin_line; l=hat(y,w0); }
  float halo=ss(.012,.034,-w); l*=halo*ss(1.25,.35,length(p*vec2(.55,.8)));
  vec3 g=uA*(.92+.35*exp(-r*r*2.))*(.97+.06*vn(fc*.6)); vec3 ink=mix(uB,uC,.35+.45*glow); vec3 c=mix(g,mix(uB*.35,ink*(.62+.5*K),dimmed),l*.85);
  // the figure: outline, inner drawing, hatching that follows its roundness
  if(in_>0.){ vec2 e=vec2(.012,0.); vec2 G=vec2(Sn(u+e.xy,0,2.).x-Sn(u-e.xy,0,2.).x,Sn(u+e.yx,0,2.).x-Sn(u-e.yx,0,2.).x)/(2.*e.x); float in2=ss(-px,px,s.x*z); float bul=ss(.055,.0,s.x); float li=.5-.62*dot(G,ld)*bul+.10*sin(u.y*3.+t*.4); li=clamp(li,0.,1.);
    float hv=(u.x*.74+u.y*.67)*58.*z/.8+G.x*bul*2.2; float h=hat(hv,clamp(li*.62-.06,.0,.5)); float hv2=(u.x*.74-u.y*.67)*58.*z/.8; h=max(h,hat(hv2,clamp(li*1.1-.72,0.,.40)));
    c=mix(c,g*.92,in2); c=mix(c,mix(uB*.35,mix(uB,uC,.55)*(.75+.5*K),dimmed),in2*h*.9); float ln=max(ss(.0062,.0030,abs(s.x*z-.003)),ss(.0046,.0016,min(s.y,s.z*1.25)*z)*in2); c=mix(c,mix(uB*.62,uC*(.95+.55*K),dimmed),ln); }
  o=finish(c,fc); }
