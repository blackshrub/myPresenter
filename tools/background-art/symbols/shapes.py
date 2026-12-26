"""Shapes for the symbols of the backgrounds, as SVG paths. The middle of a symbol is (0,0), its edge is 288 away, y points down.

@sym(key) registers a drawing: a function that returns (filled paths, main lines, fine lines) and, if stained glass
needs its own colours, a list of (path, '#rrggbb'). The key is the one in `art.symbols` of ui/assets/backgrounds/catalog.json;
keys are Indonesian because saved songs contain them. Next to a plain path, a list may hold:
    ('mir', path)              the path and its mirror image
    ('stroke', path, width)    a line with this width; 'stroke2' also mirrors it
    ('edge', path, width)      the outline of such a line
    ('union', path)            overlapping parts filled as one
    ('outer', paths)           one outline around all paths together
    ('layers', paths)          outlines of filled paths, where a later path covers an earlier one
    ('strokes', [(path, width, number)], clip)   the same for lines; equal numbers grow together"""
import math
P=lambda a,r,cx=0,cy=0:(cx+r*math.sin(a),cy-r*math.cos(a))      # angle from the top, clockwise
f=lambda *v:' '.join(f'{x:.1f}' for x in v)
def poly(p,close=True): return 'M'+' L'.join(f(*q) for q in p)+('Z' if close else '')
def circ(r,cx=0,cy=0): return f'M{f(cx-r,cy)}a{f(r,r)} 0 1 0 {f(2*r,0)}a{f(r,r)} 0 1 0 {f(-2*r,0)}Z'
def ell(rx,ry,cx=0,cy=0): return f'M{f(cx-rx,cy)}a{f(rx,ry)} 0 1 0 {f(2*rx,0)}a{f(rx,ry)} 0 1 0 {f(-2*rx,0)}Z'
def arc(r,a0,a1,cx=0,cy=0,n=48): return poly([P(a0+(a1-a0)*i/n,r,cx,cy) for i in range(n+1)],False)
def star(n,R,r,cx=0,cy=0,rot=0): return poly([P(rot+math.pi*i/n,R if i%2==0 else r,cx,cy) for i in range(2*n)])
def rays(n,r0,r1,cx=0,cy=0,a0=0,a1=2*math.pi,alt=1.0,ends=False):
    s=''
    for i in range(n+(1 if ends else 0)):
        a=a0+(a1-a0)*i/n; s+=poly([P(a,r0,cx,cy),P(a,r1 if i%2==0 else r0+(r1-r0)*alt,cx,cy)],False)
    return s
def leaf(x,y,a,l,w):   # pointed leaf from (x,y) along angle a
    dx,dy=math.sin(a),-math.cos(a); nx,ny=-dy,dx; t=(x+dx*l,y+dy*l); c=lambda k,s:(x+dx*l*k+nx*w*s,y+dy*l*k+ny*w*s)
    return f'M{f(x,y)}C{f(*c(.25,1))} {f(*c(.7,.9))} {f(*t)}C{f(*c(.7,-.9))} {f(*c(.25,-1))} {f(x,y)}Z'
def mir(d): return ('mir',d)      # drawn twice, mirrored
S={}
def sym(key):
    def add(draw): S[key]=draw(); return draw
    return add
def flame(x,y,h): w=h*.36; return f'M{f(x,y-h)}C{f(x+w*.35,y-h*.62)} {f(x+w,y-h*.45)} {f(x+w*.92,y-h*.2)}C{f(x+w*.8,y+h*.06)} {f(x-w*.8,y+h*.06)} {f(x-w*.92,y-h*.2)}C{f(x-w,y-h*.45)} {f(x-w*.35,y-h*.62)} {f(x,y-h)}Z'
def feather(x,y,a,l,w):   # feather: narrow at the root, round at the tip
    dx,dy=math.sin(a),-math.cos(a); nx,ny=-dy,dx; c=lambda k,s:(x+dx*l*k+nx*w*s,y+dy*l*k+ny*w*s)
    return f'M{f(*c(0,.35))}C{f(*c(.35,.9))} {f(*c(.7,1))} {f(*c(.88,.9))}C{f(*c(1.02,.8))} {f(*c(1.02,-.8))} {f(*c(.88,-.9))}C{f(*c(.7,-1))} {f(*c(.35,-.9))} {f(*c(0,-.35))}Z'
def tongue(x,y,h,s=1): # one tongue of fire, base at (x,y), leaning to side s
    q=lambda u,v:f(x+u*h*s,y-v*h); return f'M{q(.06,1)}C{q(.02,.80)} {q(.34,.60)} {q(.31,.27)}C{q(.29,.09)} {q(.14,0)} {q(0,0)}C{q(-.16,0)} {q(-.31,.10)} {q(-.29,.30)}C{q(-.27,.48)} {q(-.12,.52)} {q(-.13,.70)}C{q(-.02,.70)} {q(.07,.84)} {q(.06,1)}Z'
def on_curve(p,t): # point and direction on a cubic curve
    a,b,c,d=p; u=1-t; q=tuple(u**3*a[i]+3*u*u*t*b[i]+3*u*t*t*c[i]+t**3*d[i] for i in (0,1)); v=tuple(3*u*u*(b[i]-a[i])+6*u*t*(c[i]-b[i])+3*t*t*(d[i]-c[i]) for i in (0,1)); return q,math.atan2(v[0],-v[1])
def curve(p): return f'M{f(*p[0])}C{f(*p[1])} {f(*p[2])} {f(*p[3])}'
def tapered(p,w0,w1,n=26): # a stem that gets thinner
    L=[];R=[]
    for i in range(n+1):
        t=i/n; (x,y),a=on_curve(p,t); w=w0+(w1-w0)*t; dx,dy=math.cos(a)*w,math.sin(a)*w; L.append((x-dx,y-dy)); R.append((x+dx,y+dy))
    return poly(L+R[::-1])
def midrib(x,y,a,l,k=.86): return poly([(x+math.sin(a)*l*.06,y-math.cos(a)*l*.06),(x+math.sin(a)*l*k,y-math.cos(a)*l*k)],False)
def side_veins(x,y,a,l,w,n=4): # side veins of a leaf
    s=''
    for i in range(1,n+1):
        t=.16+.62*i/(n+.4); bx,by=x+math.sin(a)*l*t,y-math.cos(a)*l*t; r=w*1.15*math.sin(math.pi*min(t+.1,.96))
        for m in (1,-1): b=a+m*.62; s+=poly([(bx,by),(bx+math.sin(b)*r,by-math.cos(b)*r)],False)
    return s
