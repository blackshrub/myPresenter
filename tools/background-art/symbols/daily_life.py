"""General symbols, made for the line art styles. Plants stand on the lower edge, so that they can grow out of a side."""
import math
from shapes import sym,f,poly,circ,ell,arc,star,rays,leaf,mir,on_curve,curve,tapered,midrib,side_veins
@sym('zaitun')
def _():
    p=((-44,262),(-6,130),(46,10),(14,-214)); st=tapered(p,5.5,2); fi=[];fine=[];ol=[]
    for i in range(8):
        t=.10+.82*i/7; (x,y),a=on_curve(p,t); l=164-62*t+16*math.sin(i*2.3); w=17-4*t
        for m in (1,-1):
            q=a+m*(1.00-.30*t+.10*math.sin(i*1.7+m)); fi.append(leaf(x,y+(7 if m<0 else -7),q,l,w)); fine.append(midrib(x,y+(7 if m<0 else -7),q,l))
            if (i in (1,3,5) and m==1) or (i in (2,4,6) and m==-1):
                b=a+m*1.72; ex,ey=x+math.sin(b)*46,y-math.cos(b)*46; ol.append((ex,ey,b)); fine.append(poly([(x,y),(ex-math.sin(b)*14,ey+math.cos(b)*14)],False))
    (x,y),a=on_curve(p,1); fi.append(leaf(x,y+6,a,74,11)); fine.append(midrib(x,y+6,a,74)); o=[ell(13,17,x,y+6) for x,y,_ in ol]; fine+=[arc(8,.4,1.5,x+1,y+4) for x,y,_ in ol]
    A=fi+[st]+o; return A,[('layers',A)],fine,[(st,'#8a6a3c')]+[(q,'#6f9a4e') for q in fi]+[(q,'#4d5f8f') for q in o]
@sym('padi')
def _():
    A=[];fine=[];gr=[];bl=[]
    for p,n in ((((-6,264),(-20,40),(-60,-230),(-206,-60)),15),(((4,264),(10,20),(70,-300),(214,-84)),16),(((0,264),(-6,0),(-20,-330),(74,-150)),15)):
        A.append(tapered(p,4.5,1.6))
        for i in range(n):
            t=.56+.44*i/(n-1); (x,y),a=on_curve(p,t)
            for m in (1,-1): q=a+m*(.50+.16*math.sin(i*1.9)); L=36-6*t; gr.append(leaf(x,y,q,L,8.5)); fine.append(midrib(x,y,q,L,.95))
    for p in (((-4,262),(-70,150),(-150,70),(-236,92)),((6,262),(66,120),(150,30),(232,60)),((0,262),(-40,120),(-86,0),(-70,-70))):
        L=[];R=[]
        for i in range(25): t=i/24; (x,y),a=on_curve(p,t); w=11*math.sin(math.pi*min(.18+.82*t,1))**.8; L.append((x-math.cos(a)*w,y-math.sin(a)*w)); R.append((x+math.cos(a)*w,y+math.sin(a)*w))
        bl.append(poly(L+R[::-1])); fine.append(curve(p))
    X=bl+A+gr; return X,[('layers',X)],fine,[(q,'#5f9a4a') for q in bl]+[(q,'#e0b04a') for q in gr]
@sym('pakis')
def _():
    p=((-60,264),(-40,90),(30,-60),(70,-236)); A=[];fine=[]
    for i in range(14):
        t=.10+.885*i/13; (x,y),a=on_curve(p,t); l=(214*math.sin(math.pi*(.20+.78*(t-.1)/.885))**.85+10)*(1-.12*t)
        for m in (1,-1):
            q=a+m*(1.12-.50*t); n=max(3,int(l/15)); w=10.5-4.5*t; L=[];R=[]
            c=((x,y),(x+math.sin(q)*l*.4,y-math.cos(q)*l*.4),(x+math.sin(q-m*.10)*l*.75,y-math.cos(q-m*.10)*l*.75),(x+math.sin(q-m*.26)*l,y-math.cos(q-m*.26)*l))
            for j in range(n*2+1): # scalloped edge
                s=j/(n*2); (u,v),b=on_curve(c,s); r=w*(1-s)**.55*(1. if j%2 else .62)*(.5+.5*min(1,s*6)); L.append((u-math.cos(b)*r,v-math.sin(b)*r)); R.append((u+math.cos(b)*r,v+math.sin(b)*r))
            A.append(poly(L+R[::-1])); fine.append(curve(c))
    st=tapered(p,5,1.4); X=A+[st]; return X,[('layers',X)],fine,[(q,'#4f9a5a') for q in A]
def aster(x,y,r,rot,sq=1.,n=15): # a daisy, seen a little from the side
    pe=[]; 
    for i in range(n):
        a=rot+2*math.pi*i/n; l=r*(1+.07*math.sin(i*3.1)); d=lambda k,w:(x+(math.sin(a)*l*k+math.cos(a)*w),y-(math.cos(a)*l*k-math.sin(a)*w)*sq); w=r*.17
        pe.append(f'M{f(*d(.18,-w*.4))}C{f(*d(.5,-w))} {f(*d(.85,-w*1.1))} {f(*d(1.,-w*.25))}L{f(*d(.965,0))}L{f(*d(1.,w*.25))}C{f(*d(.85,w*1.1))} {f(*d(.5,w))} {f(*d(.18,w*.4))}Z')
    return pe,ell(r*.27,r*.27*sq,x,y),[poly([(x+math.sin(rot+2*math.pi*i/n)*r*.34,y-math.cos(rot+2*math.pi*i/n)*r*.34*sq),(x+math.sin(rot+2*math.pi*i/n)*r*.78,y-math.cos(rot+2*math.pi*i/n)*r*.78*sq)],False) for i in range(n)]+[ell(3,3,x+r*.16*math.sin(i*2.4)*math.sqrt(i/9),y+r*.16*sq*math.cos(i*2.4)*math.sqrt(i/9)) for i in range(9)]
@sym('bungapadang')
def _():
    A=[];fine=[];W=[]
    for (x,y,r,sq,rot),p in (((-104,-96,74,.82,.1),((-6,264),(-14,120),(-90,60),(-104,-80))),((112,-34,62,.62,.2),((8,264),(16,150),(100,110),(112,-20))),((14,-172,82,.95,0.),((0,264),(6,100),(-10,-20),(14,-150)))):
        st=tapered(p,4.2,3); pe,ct,fi=aster(x,y,r,rot,sq); A+=[st]+pe+[ct]; W+=[(st,'#5f9a4a')]+[(q,'#fff6e0') for q in pe]+[(ct,'#e9a92f')]; fine+=fi
        for t,m in ((.22,1),(.42,-1),(.60,1)): (u,v),a=on_curve(p,t); q=a+m*.85; A.insert(0,leaf(u,v,q,78-40*t,13-5*t)); W.insert(0,(A[0],'#5f9a4a')); fine.append(midrib(u,v,q,78-40*t))
    return A,[('layers',A)],fine,W
@sym('eukaliptus')
def _():
    p=((40,264),(30,120),(-50,0),(-4,-236)); A=[];fine=[]
    def grain(x,y,a,l,w): d=lambda k,s:(x+math.sin(a)*l*k+math.cos(a)*w*s,y-math.cos(a)*l*k+math.sin(a)*w*s); return f'M{f(x,y)}C{f(*d(.12,.75))} {f(*d(.42,1.18))} {f(*d(.72,.88))}C{f(*d(.92,.62))} {f(*d(1.,.2))} {f(*d(1.02,0))}C{f(*d(1.,-.2))} {f(*d(.92,-.62))} {f(*d(.72,-.88))}C{f(*d(.42,-1.18))} {f(*d(.12,-.75))} {f(x,y)}Z'
    for i in range(8):
        t=.12+.82*i/7; (x,y),a=on_curve(p,t); l=124-72*t+8*math.sin(i*2.1); w=l*.36
        for m in (1,-1): q=a+m*(1.02-.30*t+.08*math.sin(i+m)); yy=y+(9 if m<0 else -9)*(1-t*.6); A.append(grain(x,yy,q,l,w)); fine+=[midrib(x,yy,q,l,.88),side_veins(x,yy,q,l,w,3)]
    (x,y),a=on_curve(p,1); A+=[grain(x,y+4,a+.25,34,13),grain(x,y+4,a-.35,30,11),tapered(p,4.6,1.6)]
    return A,[('layers',A)],fine,[(q,'#7fb09a') for q in A[:-1]]
@sym('perahu')
def _():
    hull='M-196 92 C-120 112 90 112 206 66 C196 132 150 178 104 186 C20 196 -92 194 -132 180 C-166 164 -188 128 -196 92Z'; mast='M-9 98 L-5 -238 H3 L7 98Z'
    s1='M14 -222 C108 -150 164 -40 168 44 C120 58 60 64 14 62 C34 -30 34 -130 14 -222Z'; s2='M-20 -196 C-26 -110 -28 -20 -22 58 C-70 60 -120 54 -160 42 C-104 -30 -52 -112 -20 -196Z'; flag='M2 -238 C24 -252 40 -230 62 -242 L58 -222 C40 -212 24 -232 2 -220Z'
    wv=''.join(f'M{x0} {y}'+''.join(f'q{w/4:.1f} {-h} {w/2:.1f} 0 t{w/2:.1f} 0' for _ in range(n)) for x0,y,w,h,n in ((-236,206,96,12,5),(-196,232,92,10,4)))
    A=[mast,s2,s1,flag,hull]
    return A,[('layers',A),wv],['M-190 112 C-110 134 96 134 200 88 M-178 136 C-100 156 90 156 186 112 M-158 160 C-90 176 80 176 160 138','M28 -170 C74 -110 110 -30 118 54 M20 -200 C54 -130 74 -40 74 60','M-30 -150 C-66 -80 -100 -16 -132 48 M-24 -100 C-46 -50 -66 0 -84 56','M168 44 L206 66 M-160 42 L-196 92'],[(hull,'#8a5a34'),(s1,'#fff3d8'),(s2,'#f4dfb8'),(flag,'#c8283c')]
@sym('mercusuar')
def _():
    T=lambda y:34+(y+110)*.105; band=lambda a,b:f'M{-T(a):.1f} {a} H{T(a):.1f} L{T(b):.1f} {b} H{-T(b):.1f}Z'
    tw=[band(-110+i*50,-60+i*50) for i in range(6)]; gal='M-52 -110 H52 V-124 H-52Z'; lam='M-26 -124 H26 V-172 H-26Z'; roof='M-36 -172 C-30 -196 -14 -208 0 -212 C14 -208 30 -196 36 -172Z'; ball=circ(7,0,-218)
    rk='M-212 250 C-206 214 -176 222 -156 196 C-136 176 -112 196 -88 184 C-60 170 -40 192 0 184 C44 174 62 196 92 182 C120 174 134 202 160 204 C186 208 206 226 214 250Z'; door='M-13 190 V152 C-13 134 13 134 13 152 V190Z'
    be='M34 -160 L250 -226 M34 -150 L262 -150 M34 -140 L250 -74 M-34 -160 L-250 -226 M-34 -150 L-262 -150 M-34 -140 L-250 -74'
    A=tw+[gal,lam,roof,ball,door,rk]
    return A,[('layers',A),be],['M-9 -124V-172 M9 -124V-172 M-46 -124V-138H46V-124 M-23 -124V-138 M0 -124V-138 M23 -124V-138',''.join(f'M{-T(y)+4:.1f} {y} H{T(y)-4:.1f}' for a in (-50,50,150) for y in range(a-8,a+34,7)),'M-150 220 C-130 206 -110 224 -90 212 M-40 214 C-10 200 20 220 50 208 M90 212 C120 202 140 226 166 224','M40 -152 L170 -190 M42 -148 L190 -110 M-40 -152 L-170 -190 M-42 -148 L-190 -110'],[(q,'#c8283c' if i%2 else '#fff3e0') for i,q in enumerate(tw)]+[(lam,'#ffd257'),(roof,'#c8283c'),(rk,'#6d6a78')]
@sym('bahtera')
def _():
    hull='M-214 60 C-186 74 -150 80 -110 82 H110 C150 80 186 74 214 60 C206 132 164 184 104 192 H-104 C-164 184 -206 132 -214 60Z'; dk='M-128 82 V14 H128 V82Z'; rf='M-150 16 L-104 -34 H104 L150 16Z'; ca='M-52 -34 V-66 H52 V-34Z'; cr='M-66 -64 L0 -98 L66 -64Z'
    win=''.join(f'M{x-11} 64 V40 C{x-11} 26 {x+11} 26 {x+11} 40 V64Z' for x in (-92,-46,0,46,92)); bow=[('stroke',arc(r,-1.52,1.52,0,26,60),1) for r in ()]
    ri=''.join(arc(r,-1.50,1.50,0,14,70) for r in (168,186,204,222,240)); wv=''.join(f'M{x0} {y}'+''.join(f'q{w/4:.1f} {-h} {w/2:.1f} 0 t{w/2:.1f} 0' for _ in range(n)) for x0,y,w,h,n in ((-240,208,96,14,5),(-192,234,96,12,4)))
    A=[ca,cr,dk,rf,hull]
    return A,[('layers',A),win,ri,wv],['M-206 96 C-150 114 150 114 206 96 M-192 126 C-140 142 140 142 192 126 M-168 156 C-120 168 120 168 168 156','M-120 0 L-100 -22 M-80 6 L-66 -28 M-40 8 L-34 -30 M0 8V-30 M40 8L34 -30 M80 6L66 -28 M120 0L100 -22','M-150 88 V104 M-60 92 V110 M40 92V110 M130 90V106 M-110 118V134 M0 120V138 M110 118V134'],[(hull,'#8a5a34'),(dk,'#b07a46'),(rf,'#6a4326'),(ca,'#b07a46'),(cr,'#6a4326')]
@sym('gereja')
def _():
    nave='M-40 40 H176 V214 H-40Z'; roof='M-62 46 L-18 -44 H150 L196 46Z'; tow='M-150 -30 H-46 V214 H-150Z'; sp='M-164 -28 L-98 -188 L-32 -28Z'; cr='M-102 -188 V-252 H-94 V-188Z M-120 -234 H-76 V-226 H-120Z'
    dr='M-122 214 V150 C-122 116 -74 116 -74 150 V214Z'; ro=circ(20,-98,24); w=[f'M{x-14} 170 V112 C{x-14} 86 {x+14} 86 {x+14} 112 V170Z' for x in (4,68,132)]; gr='M-240 214 C-150 202 120 204 244 214 C160 226 -140 228 -240 214Z'
    A=[nave,roof,tow,sp,cr,dr,ro]+w+[gr]
    return A,[('layers',A),'M-150 70 H-46'],['M-98 214V128 M-84 178v8',star(6,18,7,-98,24),''.join(f'M{x} 170V94 M{x-14} 130H{x+14}' for x in (4,68,132)),''.join(f'M{-50+i*24+ -4+(-j*6):.0f} {-20+j*20} h18' for j in range(3) for i in range(8) if -50+i*24>-46+j*0 and -50+i*24<150+j*14),'M-98 -160 L-128 -40 M-98 -160 L-68 -40 M-98 -160V-40','M-36 200H172 M-146 200h20 M-70 200h20'],[(roof,'#b0482c'),(sp,'#b0482c'),(nave,'#fff1da'),(tow,'#fff7e8'),(cr,'#e0ad3c'),(dr,'#8a5a34')]+[(q,'#4d7fb0') for q in w]+[(gr,'#5f9a4a')]
@sym('domba')
def _():
    cl=[(-96,-34,40),(-60,-66,42),(-12,-76,44),(38,-70,42),(82,-46,40),(108,-6,38),(100,36,36),(62,58,38),(14,66,40),(-36,62,38),(-80,46,36),(-108,8,36)]; wool=[circ(r,x,y) for x,y,r in cl]+[ell(104,66,0,-4)]
    legs=[f'M{x-11} 74 L{x-9} 188 H{x+11} L{x+12} 74Z' for x in (-72,-34,48,86)]; hoof=[f'M{x-10} 186 H{x+12} V200 H{x-11}Z' for x in (-72,-34,48,86)]
    head='M-122 -96 C-98 -110 -74 -92 -74 -64 C-76 -34 -96 -6 -124 2 C-148 6 -168 -4 -170 -22 C-170 -40 -156 -46 -150 -62 C-146 -78 -140 -90 -122 -96Z'; ear='M-86 -86 C-66 -104 -40 -100 -34 -84 C-48 -66 -72 -62 -90 -70Z'; top=[circ(17,-120,-102),circ(17,-98,-110),circ(15,-138,-90)]; tail='M136 -18 C160 -18 170 6 160 26 C146 30 132 16 128 4Z'
    gd='M-232 200 C-120 192 110 192 232 200'; gs=''.join(leaf(x,204,a,l,4) for x,a,l in ((-190,-.3,34),(-182,.2,42),(-172,.6,30),(150,-.5,32),(160,0,44),(170,.45,34),(8,-.3,24),(16,.3,28)))
    A=legs+hoof+[tail]+['GAB']+[head,ear]+top; W='M'+'M'.join(q[1:] for q in wool)
    A=[('union',W) if q=='GAB' else q for q in A]
    return A,[('layers',A),gd,gs],[circ(5,-128,-58),'M-160 -20 C-152 -12 -142 -12 -136 -18 M-168 -28 q6 -6 12 -2','M-78 -80 C-66 -90 -52 -90 -44 -84',''.join(arc(r*.62,a,a+2.6,x*.72,y*.72) for (x,y,r),a in zip(cl,(3.6,4.2,4.8,5.2,5.8,.2,.8,1.4,2,2.4,2.8,3.2))),arc(20,3.6,6.2,-6,-10)+arc(18,.6,3.2,30,6)+arc(18,4,6.6,-40,12)],[(('union',W),'#fff6e6')]+[(q,'#fff6e6') for q in top]+[(head,'#e9c9a0'),(ear,'#e9c9a0')]
@sym('harpa')
def _():
    fr='M-120 206 C-132 110 -150 -40 -150 -196 C-150 -226 -120 -236 -104 -214 C-84 -182 -58 -162 -16 -160 C40 -158 72 -186 110 -190 C146 -192 164 -162 150 -136 C142 -120 122 -120 116 -134 C96 -136 60 -122 -10 -122 C-60 -122 -96 -142 -118 -168 C-116 -30 -104 90 -92 150Z'
    sb='M-92 206 L132 -130 C150 -124 160 -112 158 -98 L-44 214 C-60 224 -80 220 -92 206Z'; bs='M-140 200 H-16 C-4 214 -8 232 -26 236 H-136 C-152 230 -154 212 -140 200Z'; pt=lambda t:(-86+196*t,-138+ -14*math.sin(t*3.1)+ (8*t)); q=lambda t:(-84+208*t,194-312*t)
    A=[sb,fr,bs]; st=''.join(poly([(x,pt((x+92)/200)[1]+12),(x,206-(x+92)*1.5+0)],False) for x in range(-98,112,15))
    return A,[('layers',A),circ(13,-126,-208),circ(10,134,-154)],[st,'M-134 -190 C-134 -40 -118 100 -106 196','M-72 206 L144 -112'],[(fr,'#d9a441'),(sb,'#b87a34'),(bs,'#8a5a34')]
@sym('sangkakala')
def _():
    import math as m
    r=-.42; R=lambda x,y:(x*m.cos(r)-y*m.sin(r),x*m.sin(r)+y*m.cos(r)); g=lambda s:' '.join(s)
    def path(cmd): 
        o=''
        for c in cmd: o+=c if isinstance(c,str) else ' '+f(*R(*c))+' '
        return o
    bell=path(['M',(40,-9),'C',(120,-10),(176,-26),(214,-82),'C',(228,-60),(236,-30),(236,0),'C',(236,30),(228,60),(214,82),'C',(176,26),(120,10),(40,9),'Z']); tube=path(['M',(-214,-7),'L',(44,-9),'L',(44,9),'L',(-214,7),'Z']); mp=path(['M',(-240,-17),'L',(-214,-6),'L',(-214,6),'L',(-240,17),'Z']); rg=[path(['M',(x,-14),'L',(x+11,-14),'L',(x+11,14),'L',(x,14),'Z']) for x in (-120,-10,60)]
    ban=path(['M',(-112,14),'C',(-80,22),(-40,8),(-6,16),'C',(2,70),(-14,110),(-4,158),'L',(-34,136),'L',(-60,160),'L',(-86,134),'L',(-116,154),'C',(-106,110),(-124,60),(-112,14),'Z'])
    s='M-60 124V84 M-80 100H-40' ; ox,oy=R(-60,84); c=f'M{f(*R(-60,54))}L{f(*R(-60,122))} M{f(*R(-82,78))}L{f(*R(-38,78))}'
    A=[tube,bell,mp,ban]+rg; ex,ey=R(236,0)
    return A,[('layers',A),c],[path(['M',(216,-74),'C',(206,-30),(206,30),(216,74)]),path(['M',(70,0),'C',(130,0),(170,-8),(204,-30)]),path(['M',(-100,30),'C',(-96,70),(-108,100),(-104,136)]),path(['M',(-20,30),'C',(-14,70),(-26,100),(-20,136)]),rays(9,30,62,ex-6,ey+2,.3,1.95,.6,True)],[(q,'#e0ad3c') for q in [tube,bell,mp]+rg]+[(ban,'#c8283c')]
@sym('pelita')
def _():
    b='M-150 66 C-150 20 -90 -4 -10 -4 C70 -4 120 6 176 -28 C196 -40 220 -30 214 -10 C196 50 130 122 30 134 C-70 142 -150 118 -150 66Z'; h='M-142 44 C-200 20 -240 60 -222 104 C-208 136 -160 134 -128 112 L-136 98 C-160 112 -194 112 -202 92 C-210 62 -182 48 -150 66Z'; ft='M-62 132 C-40 138 24 138 52 128 L74 166 H-84Z M-104 166 H94 V184 H-104Z'; ld='M-66 0 C-56 -34 30 -38 46 -4Z'; kn=circ(11,-10,-38)
    x,y=200,-22; fl=f'M{x} {y-128} C{x+10} {y-92} {x+42} {y-72} {x+36} {y-32} C{x+32} {y-8} {x-30} {y-8} {x-36} {y-34} C{x-42} {y-66} {x-14} {y-86} {x} {y-128}Z'
    A=[h,b,ft,ld,kn,fl]; a=lambda k:math.pi*0
    return A,[('layers',A)],['M-132 56 C-60 30 90 34 166 -6 M-138 78 C-60 100 80 92 160 40',f'M{x} {y-84} C{x+4} {y-64} {x+18} {y-54} {x+15} {y-34} C{x+12} {y-22} {x-12} {y-22} {x-15} {y-36} C{x-17} {y-52} {x-4} {y-62} {x} {y-84}Z',rays(18,62,96,x,y-58,-2.2,2.2,.55,True),''.join(leaf(k,86-abs(k+10)*.12,0,22,6) for k in range(-90,90,22))],[(b,'#b0643a'),(h,'#b0643a'),(ft,'#8a4a2a'),(ld,'#b0643a'),(fl,'#ffb53a')]
@sym('hati')
def _():
    H=lambda s,dy=0:f'M0 {200*s+dy:.1f} C{-60*s:.1f} {140*s+dy:.1f} {-222*s:.1f} {52*s+dy:.1f} {-222*s:.1f} {-70*s+dy:.1f} C{-222*s:.1f} {-150*s+dy:.1f} {-164*s:.1f} {-196*s+dy:.1f} {-106*s:.1f} {-196*s+dy:.1f} C{-54*s:.1f} {-196*s+dy:.1f} {-16*s:.1f} {-164*s+dy:.1f} 0 {-122*s+dy:.1f} C{16*s:.1f} {-164*s+dy:.1f} {54*s:.1f} {-196*s+dy:.1f} {106*s:.1f} {-196*s+dy:.1f} C{164*s:.1f} {-196*s+dy:.1f} {222*s:.1f} {-150*s+dy:.1f} {222*s:.1f} {-70*s+dy:.1f} C{222*s:.1f} {52*s+dy:.1f} {60*s:.1f} {140*s+dy:.1f} 0 {200*s+dy:.1f}Z'
    cr='M-13 -96 H13 V-36 H62 V-10 H13 V104 H-13 V-10 H-62 V-36 H-13Z'
    return [H(1)],[H(1),cr],[H(.88,2),'M-168 -130 C-150 -156 -128 -166 -104 -166 M-186 -96 C-190 -60 -178 -26 -160 0'],[(H(1),'#c8283c'),(cr,'#fff1da')]
@sym('tempayan')
def _():
    r=-.62; cx,cy=-40,-40; R=lambda x,y:(cx+x*math.cos(-r)-y*math.sin(-r),cy+x*math.sin(-r)+y*math.cos(-r))
    def path(cmd): return ''.join(c if isinstance(c,str) else ' '+f(*R(*c))+' ' for c in cmd)
    jar=path(['M',(-34,-112),'C',(-34,-84),(-112,-62),(-116,14),'C',(-118,84),(-70,128),(-38,140),'H' if 0 else 'L',(38,140),'C',(70,128),(118,84),(116,14),'C',(112,-62),(34,-84),(34,-112),'Z']); lip=path(['M',(-50,-132),'L',(50,-132),'L',(42,-110),'L',(-42,-110),'Z']); hd=path(['M',(-38,-104),'C',(-104,-112),(-138,-60),(-112,-12),'L',(-102,-24),'C',(-116,-56),(-92,-92),(-36,-88),'Z'])
    (lx,ly)=R(50,-126); w=f'M{f(lx-10,ly-10)} C{f(lx+44,ly+8)} {f(lx+62,ly+70)} {f(lx+60,234)} L{f(lx+4,234)} C{f(lx+10,ly+90)} {f(lx+4,ly+40)} {f(lx-22,ly+12)}Z'; sp=ell(116,18,lx+30,236)
    A=[hd,jar,lip,w,sp]
    return A,[('layers',A),ell(76,11,lx+30,236)],[path(['M',(-106,-24),'C',(-50,-2),(50,-2),(106,-24)]),path(['M',(-116,10),'C',(-50,34),(50,34),(116,10)]),path(['M']+[(-104,-6),'L']+[c for i in range(1,17) for c in ((-104+13*i,(16 if i%2 else 2)-4*abs(i-8)/8),'L')][:-1]),path(['M',(-84,96),'C',(-40,114),(40,114),(84,96)]),f'M{f(lx+4,ly+8)} C{f(lx+36,ly+30)} {f(lx+44,ly+80)} {f(lx+42,226)} M{f(lx-6,ly+10)} C{f(lx+22,ly+36)} {f(lx+28,ly+90)} {f(lx+24,226)}'],[(jar,'#b0643a'),(lip,'#c87a4a'),(hd,'#b0643a'),(w,'#7fc4ee'),(sp,'#7fc4ee')]
@sym('bumi')
def _():
    g=circ(196); me=''.join(ell(abs(196*math.sin(k)),196) for k in (.42,.86))+'M0 -196V196'; pa=''.join(f'M{-math.sqrt(196**2-y*y):.1f} {y}Q0 {y+18} {math.sqrt(196**2-y*y):.1f} {y}' for y in (-132,-68,0,68,132))
    # Asia, the islands and Australia, seen from above Indonesia
    asia='M-150 -112 C-128 -150 -84 -178 -40 -184 C10 -192 70 -176 104 -150 C120 -134 112 -118 96 -116 C100 -96 84 -84 72 -88 C70 -66 52 -52 38 -58 C26 -40 30 -22 16 -8 C4 -14 6 -34 -4 -46 C-18 -44 -20 -28 -30 -10 C-40 2 -48 -14 -52 -30 C-58 -50 -70 -58 -84 -54 C-104 -58 -118 -74 -134 -72 C-150 -82 -158 -98 -150 -112Z'
    il=['M-22 2 C-8 10 8 30 14 44 C4 46 -14 26 -22 2Z','M16 50 C30 48 46 52 58 56 C46 62 28 60 16 50Z','M32 12 C44 2 60 4 62 18 C60 32 46 38 36 30 C30 24 28 18 32 12Z','M74 14 C80 8 88 12 84 20 C90 26 86 36 80 34 C74 30 72 20 74 14Z','M104 30 C124 26 148 36 158 50 C140 54 116 46 104 30Z']
    au='M66 104 C82 82 108 78 122 88 C132 74 140 82 144 94 C158 104 156 124 146 136 C128 150 104 142 90 146 C72 146 58 126 66 104Z'
    L=[asia,au]+il; return [g],[g]+L,[me,pa,arc(214,.5,2.2),arc(228,.7,2.,0,0)],[(g,'#5fa6dc')]+[(q,'#6fae5a') for q in L]
@sym('kupukupu')
def _():
    up='M8 -34 C40 -120 120 -204 196 -204 C246 -202 244 -130 214 -76 C186 -26 96 8 12 6Z'; lo='M10 8 C80 6 160 22 172 76 C180 118 146 128 138 154 C130 186 112 206 90 196 C48 176 14 90 8 34Z'; bd='M0 -62 C10 -58 12 -34 9 -10 C10 30 8 90 0 132 C-8 90 -10 30 -9 -10 C-12 -34 -10 -58 0 -62Z'; hd=circ(11,0,-70)
    ve='M12 -20 C70 -80 130 -140 204 -178 M12 -14 C80 -54 150 -100 222 -118 M14 -6 C80 -26 140 -50 196 -60 M12 20 C70 36 120 60 158 92 M10 30 C50 60 90 100 128 156 M10 38 C36 80 64 130 92 176'; iu='M20 -34 C56 -106 122 -178 186 -180 C220 -178 216 -124 194 -84 C166 -40 90 -12 22 -8Z'; ilo='M18 16 C80 18 144 34 152 78 C154 106 128 118 120 146 C114 168 104 180 92 174 C62 156 26 90 16 36Z'
    sp=circ(9,170,-150)+circ(7,188,-120)+circ(7,146,-166)+circ(9,132,96)+circ(7,110,134); at='M4 -78 C14 -120 34 -150 62 -170'
    A=[mir(lo),mir(up),bd,hd]; return A,[('layers',A),mir(at),mir(iu),mir(ilo)],[mir(ve),mir(sp),mir(circ(5,64,-172))],[(mir(up),'#f0a24a'),(mir(lo),'#e2703a'),(bd,'#4a3020')]
@sym('burung')
def _():
    def b(x,y,s,m=1): # a swallow in flight, wings swept back
        q=lambda u,v:f(x+u*s*m,y+v*s)
        return f'M{q(-74,14)}C{q(-50,2)} {q(-26,0)} {q(-8,2)}C{q(-18,-34)} {q(-52,-70)} {q(-98,-84)}C{q(-44,-86)} {q(8,-58)} {q(30,-14)}C{q(46,-20)} {q(60,-18)} {q(70,-8)}L{q(84,-4)}L{q(70,2)}C{q(60,16)} {q(44,22)} {q(28,20)}C{q(14,46)} {q(-12,72)} {q(-52,86)}C{q(-30,62)} {q(-14,38)} {q(-8,20)}C{q(-26,24)} {q(-44,28)} {q(-60,36)}L{q(-104,44)}L{q(-80,26)}L{q(-112,8)}Z',f'M{q(-86,-78)}C{q(-46,-66)} {q(-6,-36)} {q(14,-8)}M{q(-70,-64)}C{q(-36,-46)} {q(-10,-22)} {q(4,-2)}M{q(-40,74)}C{q(-14,54)} {q(4,34)} {q(14,18)}M{q(-60,24)}C{q(-30,14)} {q(10,12)} {q(50,2)}'
    B=[b(-60,52,1.35),b(96,-60,1.),b(-120,-130,.72),b(150,104,.62),b(18,-190,.5)]; A=[q for q,_ in B]
    return A,A,[v for _,v in B],[(q,'#4d7fb0') for q in A]
