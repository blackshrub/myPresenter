#version 300 es
precision highp float; precision highp int;
uniform vec2 uRes; uniform float uT; uniform vec3 uA,uB,uC;        // three inks, linear: ground, body, light
uniform float uP[10]; uniform float uSeed;
uniform vec4 uWords; uniform float uHasWords;   // where the words are (middle, half size), and whether there are any
uniform sampler2D uSim,uArt,uGrain,uFar; out vec4 o;
const float PI=3.14159265;
#define J uP[0]   // amount / size
#define K uP[1]   // light
#define DIRX uP[2]
#define MOTION uP[3]
// The words need lum .09 at most behind them. Each style makes that dark itself, with near_words() or words_band(); finish() only holds down what is still brighter.
// REACH: how far that reaches past the words. FULL_WIDTH: along the whole width, for skies and glass. TINT: how much held-down light takes the main colour
#if defined(CLOUDS)||defined(GRADIENT)||defined(RIBBED_GLASS)||defined(WATER)||defined(HORIZON)
#define FULL_WIDTH
#endif
#if defined(PAPER)
#define REACH .30
#define TINT .60
#elif defined(CLOUDS)
#define REACH .10 // the clouds carry their own shade, down to the bottom edge
#define TINT .70
#elif defined(ECLIPSE)||defined(HALL)||defined(STAINED_GLASS)
#define REACH .12
#define TINT .35
#elif defined(FULL_WIDTH)
#define REACH .30
#define TINT .70
#else
#define REACH .22
#define TINT .35
#endif
#define TEXT uP[4]  // how much the middle calms down for the words
#define D5 uP[5]
#define D6 uP[6]
#define RAISE uP[8]
float h1(float n){return fract(sin(n*127.1+uSeed)*43758.5453);}
float h2(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x*1.7);}
vec2 h22(vec2 p){vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));q+=dot(q,q.yzx+33.33);return fract((q.xx+q.yz)*q.zy);}
vec4 corner(vec2 i){ // h2 at the four corners of a cell; the first step is rounded, so that neighbouring cells agree on a corner to the last bit and no seam shows
 vec4 q=floor(fract(vec4(i.x,i.x+1.,i.y,i.y+1.)*vec4(.1031,.1031,.1030,.1030))*10000.+.5)*.0001,X=q.xyxy,Y=q.zzww,d=2.*X*Y+33.33*(X+Y);X+=d;Y+=d;return fract((X+Y)*X*1.7);}
float vn(vec2 p){vec2 i=floor(p),f=p-i;f=f*f*f*(f*(f*6.-15.)+10.);vec4 d=corner(i);vec2 m=mix(d.xz,d.yw,f.x);return mix(m.x,m.y,f.y);}
vec3 vnd(vec2 p){vec2 i=floor(p),f=p-i,u=f*f*f*(f*(f*6.-15.)+10.),w=30.*f*f*(f*(f-2.)+1.);vec4 d=corner(i);float a=d.y-d.x,b=d.z-d.x,c=d.x-d.y-d.z+d.w;return vec3(d.x+a*u.x+b*u.y+c*u.x*u.y,w*(vec2(a,b)+c*u.yx));} // the same noise with its slope
float fbm(vec2 p){float a=.5,s=0.;for(int i=0;i<5;i++){s+=a*vn(p);p=mat2(1.6,1.2,-1.2,1.6)*p+7.1;a*=.5;}return s;}
float fb3(vec2 p){float a=.5,s=0.;for(int i=0;i<3;i++){s+=a*vn(p);p=mat2(1.6,1.2,-1.2,1.6)*p+7.1;a*=.5;}return s/.875;}
float fb4(vec2 p){float a=.5,s=.0156;for(int i=0;i<4;i++){s+=a*vn(p);p=mat2(1.6,1.2,-1.2,1.6)*p+7.1;a*=.5;}return s;} // fbm without its finest step
float ss_(float a,float b,float x){return smoothstep(a,b,x);}
float dist(float r){ float v=(r-.5)*2.; return .06*v/(1.0001-abs(v)); }
uniform vec4 uCells[4];
vec3 Sn(vec2 p,int n,float l){ // symbol distances in units of its own height: silhouette (inside > 0), main line, fine line; p in -.5...5
  vec2 q=clamp(vec2(p.x+.5,.5-p.y),.006,.994); vec4 c=uCells[n]; vec3 t=textureLod(uSim,(c.xy+q)/c.zw,l).xyz; return vec3(dist(t.x),(1.-t.y)*.125,(1.-t.z)*.125); }
vec3 S(vec2 p){return Sn(p,0,0.);}
float far(vec2 p){ // wide smooth distance to the silhouette, p in -1.5...1.5, B-spline filtered
  vec4 c=uCells[0]; vec2 q=clamp(vec2(p.x,-p.y)/3.+.5,.02,.98)*96.-.5; vec2 i=floor(q),f=q-i,f2=f*f,f3=f2*f; vec2 w0=(1.-3.*f+3.*f2-f3)/6.,w1=(4.-6.*f2+3.*f3)/6.,w3=f3/6.,w2=1.-w0-w1-w3; vec2 g0=w0+w1,g1=w2+w3; vec2 a=i-1.+w1/g0+.5,b=i+1.+w3/g1+.5; vec2 o_=c.xy*96.,s=1./(c.zw*96.);
  return mix(mix(textureLod(uFar,(o_+vec2(b.x,b.y))*s,0.).x,textureLod(uFar,(o_+vec2(a.x,b.y))*s,0.).x,g0.x),mix(textureLod(uFar,(o_+vec2(b.x,a.y))*s,0.).x,textureLod(uFar,(o_+a)*s,0.).x,g0.x),g0.y); }
float wide(vec2 p){ float a=far(p); if(max(abs(p.x),abs(p.y))>.49) return a; float b=S(p).x; return mix(a,b,ss_(-.055,-.02,b)); }
float ss(float a,float b,float x){return smoothstep(a,b,x);}
float lum(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
vec3 inks(float t){return t<.5?mix(uA,uB,ss(0.,.5,t)):mix(uB,uC,ss(.5,1.,t));}
float n1(float x,float s){float i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(h2(vec2(i,s)),h2(vec2(i+1.,s)),f);}
float gr(vec2 fc){return texture(uGrain,fc/256.).x-.5;}
float wordmask(vec2 uv){ float as=uRes.x/uRes.y; vec2 h=uWords.zw*vec2(as,1.); float r=min(h.x,h.y)*.4; return length(max(abs((uv-uWords.xy)*vec2(as,1.))-h+r,0.))-r; } // height units to the edge of the words
float near_words(vec2 uv,float w){ return uHasWords*ss(0.,.55,TEXT)*(1.-ss(0.,w,wordmask(uv))); } // 1 behind the words, 0 from w outside them
float words_band(vec2 uv,float w){ return uHasWords*ss(0.,.55,TEXT)*(1.-ss(0.,w,abs(uv.y-uWords.y)-uWords.w)); } // the same along the whole width
vec3 limit(vec3 c,float m){ return c*min(1.,m/max(lum(c),.0001)); } // no lighter than m
vec3 putar(vec3 c,float a){ float l=lum(c); vec3 k=vec3(.57735); c=c*cos(a)+cross(k,c)*sin(a)+k*dot(k,c)*(1.-cos(a)); c=max(c,0.); return c*l/max(lum(c),1e-4); } // same light, other hue
// Lines at every whole v, w: half their width in v, g: how much v changes per pixel. Too fine for the screen, they become their own mean tone.
float stripe(float v,float w,float g){ float a=max(g,1e-4)*.75,d=abs(fract(v-.5)-.5); return mix(ss(w+a,w-a,d)*ss(.0,.012,w),min(2.*w,1.),ss(.30,.75,g)); }
float stroke(float d,float w,float px){ return ss(w+px*.75,w-px*.75,abs(d)); } // one line, d away from its middle
vec4 finish(vec3 c,vec2 fc){ // hot lights turn white, light behind the words is held at 7.3:1 and dark parts stay as they are, fine grain
  vec2 uv=fc/uRes; c=max(c,0.); float l=lum(c)+1e-6; c=mix(c,vec3(l)*mix(vec3(1.),uC/(lum(uC)+.02),.45),ss(1.,5.,l)*.8); c/=1.+l*.22; l=lum(c)+1e-6;
#ifdef CLOUDS
  float near=uHasWords*ss(0.,.55,TEXT)*(1.-ss(0.,REACH,uv.y-uWords.y-uWords.w));
#elif defined(FULL_WIDTH)
  float near=words_band(uv,REACH);
#else
  float near=near_words(uv,REACH);
#endif
  float cap=exp(mix(2.1,-2.46,near)),k=cap*.45; if(l>k){ float x=(l-k)/(cap-k),l2=k+(cap-k)*x/(1.+x); c*=l2/l; c=mix(c,uB*l2/(lum(uB)+.002),(1.-l2/l)*TINT*near); }
  c.g*=mix(1.,.80,ss(.15,1.1,(c.r-c.b)/(lum(c)+.004))*ss(.35,.02,lum(c))); // dark gold stays gold instead of turning olive
  c=mix(c*12.92,1.055*pow(max(c,.00001),vec3(1./2.4))-.055,step(.0031308,c)); c+=gr(fc)*(.012+.022*D6); return vec4(c,1.); }
