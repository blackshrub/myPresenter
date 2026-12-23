// Foil-stamped paper: rows of line symbols, light travelling over the gold
int turn_index(float r){ float a=floor(abs(r)+.01); return a<.5?3:mod(a,2.)>.5?0:r>0.?1:2; } // main symbol right above and below the words, companions further out
void main(){ vec2 fc=gl_FragCoord.xy,uv=fc/uRes; float as=uRes.x/uRes.y; vec2 p=(uv-.5)*vec2(as,1.); float t=uT*MOTION,px=1./uRes.y;
  float n=floor(mix(2.6,6.4,1.-J)+.5),cs=1./n; float pick=0.,div=1.,fr=1.,dim=1.; int which=0; vec2 l=vec2(9.),q=p; float w=max(cs*.0050,px*1.05),z=cs*.86,ex=1.;
  if(D5<.5){ // rows, rosettes between the symbols
    float row=floor(q.y/cs+.5*mod(n,2.)); l.y=(q.y/cs+.5*mod(n,2.)-row-.5)*cs; q.x+=(mod(row,2.)<.5?1.:-1.)*t*.0035; float col=floor(q.x/cs+.5*mod(row,2.)); l.x=(q.x/cs+.5*mod(row,2.)-col-.5)*cs; pick=mod(col+row,2.); which=turn_index(row+(mod(n,2.)<.5?.5:0.)); div=abs(abs(l.y)-cs*.5);
    if(pick>.5){ float h=cs*.5; vec2 a=abs(l); float r=length(l),an=atan(l.x,l.y); float ry=abs(fract(an/(2.*PI)*16.)-.5)/16.*2.*PI*r; ex=min(min(abs(length(a-vec2(h))-h*.62),abs(r-h*(.44+.20*cos(an*8.)))),min(abs(r-h*.20),max(ry,max(h*.24-r,r-h*.60)))+w*.35); }
  } else if(D5<1.5){ // fans over each other, each with its symbol
    float R=cs*.80; q.x+=t*.002; float k=floor(q.y/R); vec2 u; for(int i=0;i<2;i++){ float j=k+float(i); float X=q.x/(2.*R)+.5*mod(j,2.); u=vec2((fract(X)-.5)*2.*R,q.y-j*R); which=turn_index(j); if(length(u)<R||i==1) break; }
    float r=length(u); float an=atan(u.x,u.y); div=min(abs(r-R),abs(r-R*.945)); float seg=abs(fract(an/(2.*PI)*48.)-.5)/48.*2.*PI*r; float pe=abs(r-R*(.845+.040*abs(cos(an*24.)))); ex=min(max(seg,max(R*.875-r,r-R*.945))+w*.35,min(pe,abs(r-R*.775)+w*.2)); l=u-vec2(0.,R*.13); z=R*1.12; w=max(R*.0052,px*1.05);
  } else { // diamonds in double lines, small flowers where they meet
    float a=cs*1.42,b=cs*1.78; q.x+=t*.002; vec2 v=vec2(q.x/a+q.y/b,q.x/a-q.y/b),id=floor(v),f=fract(v)-.5; l=vec2((f.x+f.y)*a,(f.x-f.y)*b)*.5; float g=1./length(vec2(1./a,1./b)); float bd=min(.5-abs(f.x),.5-abs(f.y))*g; div=min(abs(bd),abs(bd-cs*.055)); which=turn_index(id.x-id.y); z=cs*.92;
    vec2 m=abs(fract(v+.5)-.5); vec2 f2=fract(v+.5)-.5; vec2 o2=vec2((f2.x+f2.y)*a,(f2.x-f2.y)*b)*.5; float r=length(o2),an=atan(o2.x,o2.y); float fl=abs(r-cs*(.095+.045*cos(an*8.))); ex=min(fl,abs(r-cs*.035)); if(r<cs*.17) div=max(div,cs*.17-r); }
  vec3 s=vec3(-1.,1.,1.); if(pick<.5&&max(abs(l.x),abs(l.y))<z*.496) s=Sn(l/z,which,0.)*z; float ln=max(ss(w+px,w-px*.3,min(s.y,ex)),ss(w*.7+px,w*.7-px*.3,div)*.9); float fn=ss(w*.55+px,w*.55-px*.2,s.z)*.8;
  // foil: broad travelling sheen, small sparkle in the grain of the leaf
  float band=dot(p,normalize(vec2(1.,.42)))-(fract(t*.022)*3.6-1.8)*(DIRX<0.?-1.:1.); float sheen=exp(-band*band*7.)+.35*exp(-pow(band+.55,2.)*16.); float wob=fb3(p*3.2+t*.02); float leaf=vn(fc*.55)*.5+vn(fc*.21)*.5;
  float lit=.20+.30*wob+1.25*K*sheen*(.55+.9*wob); lit*=.72+.56*leaf; 
  float pap=fbm(p*vec2(3.1,2.6)+3.); float fib=vn(vec2(fc.x*.11,fc.y*.85))*.5+vn(vec2(fc.x*.9,fc.y*.13))*.5; vec3 g=uA*(.74+.42*pap)*(.90+.20*fib); g+=uA*sheen*.35*K; 
  g*=1.-.16*ss(0.,.004,s.x);
  vec3 gold=mix(uB*.75,uC*1.2,clamp(lit,0.,1.)); gold+=uC*pow(max(lit-.85,0.),1.5)*.9; float m=max(ln,fn); float dk=near_words(uv,.34); gold=mix(gold,uB*.30,.86*dk); // the foil gives way to a plain stamp behind the words
  vec3 c=mix(g,gold,m*(.42+.58*clamp(lit*1.3,0.,1.))); c*=ss(1.32,.35,length(p*vec2(.62,.92))); o=finish(c,fc); }
