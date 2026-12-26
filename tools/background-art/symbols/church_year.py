"""Symbols of the church year."""
import math
from shapes import S,sym,f,P,poly,circ,ell,arc,star,rays,leaf,mir,flame,feather
@sym('lilin')
def _():
    b='M-34 -40 L34 -40 L34 150 L-34 150Z'; h='M-92 150 L92 150 C84 186 44 196 0 196 C-44 196 -84 186 -92 150Z'
    ft='M-20 196 L20 196 L30 226 L-30 226Z'
    return [b,h,ft,flame(0,-52,120)],[b,h,ft,flame(0,-52,120),arc(150,-2.0,2.0,0,-96)],[flame(0,-56,62),'M-14 -40V150 M14 -40V150 M0 -40V-54','M-80 164 H80',rays(24,164,196,0,-96,-1.9,1.9,.5,True),arc(134,-2.0,2.0,0,-96)]
@sym('adven')
def _():
    fi=[];li=[];de=[]
    for x,t in ((-132,-20),(-44,-64),(44,-64),(132,-20)):
        b=f'M{x-22} {t}H{x+22}V120H{x-22}Z'; fi+=[b,flame(x,t-10,84)]; li+=[b,flame(x,t-10,84)]; de+=[f'M{x-8} {t}V120 M{x+8} {t}V120',flame(x,t-13,42)]
    base='M-208 120 H208 C196 178 120 200 0 200 C-120 200 -196 178 -208 120Z'; fi.append(base); li.append(base)
    for i in range(13):
        x=-180+30*i; y=150+16*math.cos(x/208*1.5); de+=[leaf(x,y+12,(-.7 if x<0 else .7) if x else 0,34,9)]
    return fi,li,de+[rays(20,226,244,0,40,-1.25,1.25,.5,True)]
@sym('palungan')
def _():
    tub='M-168 20 L168 20 L120 126 L-120 126Z'; legs='M-132 206 L-108 206 L118 20 L94 20Z M132 206 L108 206 L-118 20 L-94 20Z'
    hay=''.join(leaf(x,24,a,62+18*math.cos(x/60),10) for x,a in [(-140+20*i,(-140+20*i)/210) for i in range(15)])
    st=star(4,74,15,0,-158); st2=star(4,34,12,0,-158,math.pi/4)
    return [tub,legs,hay,st,st2],[tub,legs,st,st2,'M-158 54H158','M-138 90 H138'],[hay,rays(14,92,128,0,-158,.22,2*math.pi+.22,.5),'M-70 20V126 M0 20V126 M70 20V126']
@sym('hiasan')
def _():
    b=circ(140,0,44); cap='M-30 -96 H30 V-122 H-30Z'; ring=circ(20,0,-142)
    return [b,cap,ring],[b,cap,ring,'M-137 14 H137 M-137 74 H137','M0 -162 V-250'],[''.join(poly([(-137+274*i/8,14),(-137+274*(i+.5)/8,74),(-137+274*(i+1)/8,14)],False) for i in range(8)),star(8,44,18,0,-42),''.join(arc(r,2.2,4.08,0,44) for r in (122,106)),rays(9,60,122,0,44,2.35,3.93,.6,True)]
@sym('lonceng')
def _():
    b='M0 -170 C62 -168 84 -112 92 -40 C98 30 118 78 158 112 L-158 112 C-118 78 -98 30 -92 -40 C-84 -112 -62 -168 0 -170Z'
    r='M-158 112 H158 V140 H-158Z'; c=circ(28,0,166); k=circ(22,0,-194)
    return [b,r,c,k],[b,r,c,k,'M-104 32 C-40 52 40 52 104 32','M-112 56 C-40 78 40 78 112 56'],[''.join(star(4,14,5,x,-54+abs(x)*.0) for x in (-50,0,50)),'M-60 -110 C-70 -60 -74 -10 -78 24 M60 -110 C70 -60 74 -10 78 24','M0 -20V36',arc(232,-.62,-.3,0,-10),arc(232,.3,.62,0,-10)]
@sym('salib')
def _():
    y=-52; a='M-24 -230 H24 V%d H138 V%d H24 V230 H-24 V%d H-138 V%d H-24Z'%(y-24,y+24,y+24,y-24)
    i='M-12 -216 V%d H-126 V%d H-12 V216 H12 V%d H126 V%d H12 V-216Z'%(y-12,y+12,y+12,y-12)
    return [a],[a,circ(74,0,y)],[i]+[rays(5,86,128 if k%2==0 else 128,0,y,k*math.pi/2+.32,k*math.pi/2+math.pi/2-.32,.6,True) for k in range(4)]
@sym('cawan')
def _():
    cup='M-104 -46 H104 C104 40 62 84 0 88 C-62 84 -104 40 -104 -46Z'; stem='M-13 88 H13 L17 168 H-17Z'; foot='M-78 210 C-70 180 -30 170 0 168 C30 170 70 180 78 210Z'; knot=ell(26,12,0,124); host=circ(62,0,-128)
    return [cup,stem,foot,knot,host],[cup,stem,foot,knot,host,'M-100 -14 H100'],['M-6 -166 H6 V-136 H34 V-124 H6 V-88 H-6 V-124 H-34 V-136 H-6Z',rays(22,76,112,0,-128,-1.95,1.95,.5,True),''.join(poly([(x,-14),(x+13,14),(x+26,-14)],False) for x in range(-91,90,26)),'M-60 30 C-40 60 40 60 60 30']
@sym('anggur')
def _():
    g=[]
    for r,n in enumerate((5,6,5,4,3,2,1)):
        for i in range(n): g.append((( i-(n-1)/2)*52,-62+r*44))
    c=[circ(27,*p) for p in g]; lf='M0 -84 C-40 -150 -120 -160 -168 -118 C-150 -106 -150 -92 -158 -76 C-120 -84 -104 -60 -100 -44 C-70 -76 -34 -70 0 -84Z'
    return c+[mir(lf),'M-6 -230 H6 V-80 H-6Z'],c+[mir(lf),'M0 -90 C-4 -150 10 -190 34 -226'],[arc(17,-1.4,.3,*p) for p in g]+[mir('M0 -84 C-50 -110 -100 -116 -150 -110 M-60 -106 L-96 -66')]
@sym('duri')
def _():
    fi=[];li=[];de=[]
    for k in range(3):
        o=k*2*math.pi/3; q=[P(a:=2*math.pi*i/240,166+17*math.sin(7*a+o)) for i in range(240)]; li.append(poly(q))
        fi.append(('stroke',poly(q),13))
        for i in range(12):
            a=2*math.pi*(i+k/3)/12; r=166+17*math.sin(7*a+o); m=1 if (i+k)%2 else -1; x,y=P(a,r); t=P(a+.13*m,r+(50 if (i+k)%3 else -42)); w1=P(a-.035,r); w2=P(a+.035,r); th=poly([w1,t,w2]); fi.append(th); li.append(th)
    return fi,li,[rays(48,238,252,0,0,0,2*math.pi,.5)]
@sym('kitab')
def _():
    pg='M0 -8 C50 -50 130 -58 206 -34 V124 C130 100 50 108 0 150Z'; cv='M0 172 C50 130 140 122 226 148 V-20 H206 V124 C130 100 50 108 0 150Z'
    ln=''.join(f'M22 {18+i*22} C66 {-14+i*22} 126 {-20+i*22} 184 {-8+i*22}' for i in range(5))
    return [mir(pg),mir(cv)],[mir(pg),mir(cv),'M0 -8V172'],[mir(ln),rays(22,60,196,0,-20,-1.12,1.12,.62,True)]
@sym('ikan')
def _():
    u='M-206 0 C-120 -116 40 -118 214 86'; q='M-206 0 C-120 -116 40 -116 150 14 L214 -72 V72 L150 -14 C40 116 -120 116 -206 0Z'
    return ['M-206 0 C-120 -116 30 -116 142 -8 L214 -84 V84 L142 8 C30 116 -120 116 -206 0Z'],['M-206 0 C-120 -116 30 -116 142 -8 L214 -84 V84 L142 8 C30 116 -120 116 -206 0Z',circ(10,-138,-14),'M-88 -70 C-62 -30 -62 30 -88 70'],[''.join(arc(24,-math.pi*.0+.0,math.pi,-52+c*38,-48+r*24+(12 if c%2 else 0)) for c in range(4) for r in range(4) if abs(-48+r*24)<76-c*12)]
@sym('pohon')
def _():
    fi=[];li=[]; tr='M-14 236 C-8 170 -10 120 -6 40 L6 40 C10 120 8 170 14 236Z'; fi.append(tr); li.append(tr)
    for i,(y,a,l) in enumerate([(120,1.05,176),(80,.86,196),(36,.66,206),(-6,.44,208),(-40,.2,190)]):
        x1,y1=P(a,l,0,y); mx,my=P(a+.3,l*.55,0,y); br=f'M0 {y}Q{f(mx,my)} {f(x1,y1)}'; li.append(mir(br)); fi.append(('stroke2',br,7))
        for j in range(1,7):
            t=j/6; bx=2*(1-t)*t*mx+t*t*x1; by=(1-t)**2*y+2*(1-t)*t*my+t*t*y1
            for m in (1,-1):
                e=leaf(bx,by,a+m*.95-.1,34,9); fi.append(mir(e)); li.append(mir(e))
    e=leaf(0,-160,0,60,12); return fi+[e,'M-3 -170 H3 V60 H-3Z'],li+[e,'M0 40 V-160'],[]
@sym('bakung')
def _():
    fr='M0 104 C-30 40 -62 -34 -52 -92 C-44 -132 -18 -160 0 -180 C18 -160 44 -132 52 -92 C62 -34 30 40 0 104Z'
    si='M0 104 C-40 52 -66 -10 -100 -52 C-128 -88 -178 -92 -222 -48 C-222 -98 -190 -146 -138 -150 C-96 -152 -66 -126 -52 -92 C-62 -34 -30 40 0 104Z'
    bk='M-50 -106 C-76 -138 -104 -172 -110 -222 C-64 -212 -26 -190 -7 -170 C-26 -152 -42 -132 -50 -106Z'
    st='M-6 100 H6 V262 H-6Z'; lf='M0 254 C26 226 34 176 92 142 C124 124 158 126 190 146 C150 150 130 176 100 206 C72 234 34 246 0 254Z'; l2=''; an=''.join(ell(6,12,x,y) for x,y in ((-24,-226),(0,-242),(24,-226)))
    return [mir(bk),mir(si),fr,st,mir(lf),an],[('layers',[mir(bk),mir(si),fr,mir(lf)]),'M0 104V262'],['M0 70 V-150',mir('M8 244 C50 214 90 164 170 146'),mir('M-8 60 C-60 0 -90 -60 -140 -112 C-160 -126 -190 -112 -210 -76'),mir('M-46 -128 C-60 -160 -80 -190 -98 -212'),an,'M0 -180V-230 M-12 -170L-24 -214 M12 -170L24 -214'],[(st,'#4f8f4a'),(mir(lf),'#4f8f4a'),(an,'#f0a83a')]
@sym('merpati')
def _():
    n=9; fe=[]
    for i in range(n): t=i/(n-1); fe.append((24+92*t,58-52*t**1.4,.04+.98*t**1.1,104+66*math.sin(math.pi*(.12+.60*t)),17))
    sh=[(28+78*t,64-44*t**1.4,.15+.95*t,64+26*t,15) for t in [i/6 for i in range(7)]]
    w=[mir(feather(*q)) for q in reversed(fe)]; s2=[mir(feather(*q)) for q in reversed(sh)]; arm='M14 104 C60 100 116 62 138 -4 C104 10 56 32 14 36Z'
    body='M0 226 L-10 200 C-30 192 -34 164 -24 148 C-46 122 -46 84 -36 44 C-28 6 -16 -24 -12 -56 H12 C16 -24 28 6 36 44 C46 84 46 122 24 148 C34 164 30 192 10 200Z'; tl=[feather(0,-30,a,l,13) for a,l in ((-.42,118),(.42,118),(-.21,138),(.21,138),(0,146))]
    A=w+s2+tl+[mir(arm),body]
    return A,[('layers',A)],[rays(13,238,268,0,40,math.pi-.66,math.pi+.66,.5,True)]
@sym('malaikat')
def _():
    n=8; w=[mir(feather(30+8*i/(n-1),-34+i*4,.42+i*.20,226-i*15,19)) for i in range(n)]; s2=[mir(feather(34,-30+i*3,.62+i*.23,118-i*7,15)) for i in range(6)]
    robe='M-40 -62 C-52 10 -84 140 -122 236 C-60 222 60 222 122 236 C84 140 52 10 40 -62 C20 -74 -20 -74 -40 -62Z'; hem='M-122 236 C-60 222 60 222 122 236'
    slv='M40 -60 C66 -30 84 20 88 66 C60 58 28 40 6 6 L0 -18 C14 -34 26 -48 40 -60Z'; hand='M0 -52 C10 -36 13 -14 9 8 H-9 C-13 -14 -10 -36 0 -52Z'
    head=ell(25,30,0,-112); hair='M-30 -92 C-46 -150 -20 -168 0 -166 C20 -168 46 -150 30 -92 C28 -116 18 -134 0 -136 C-18 -134 -28 -116 -30 -92Z'; halo=circ(56,0,-118)
    A=w+s2+[robe,mir(slv),hand,hair,head]
    return A,[('layers',A),halo],['M-14 60C-20 120 -34 180 -48 226 M14 60C20 120 34 180 48 226 M0 40V224',rays(20,66,86,0,-118,-2.0,2.0,.5,True)],[(hair,'#e6a23c'),(head,'#f0c39a'),(hand,'#f0c39a')]
@sym('mahkota')
def _():
    band='M-178 96 Q0 150 178 96 L166 172 Q0 226 -166 172Z'
    pt=lambda x,y,h,w,k:f'M{f(x-w,y)}C{f(x-w*.7+k*.4,y-h*.45)} {f(x-w*.25+k*.8,y-h*.75)} {f(x+k,y-h)}C{f(x+w*.25+k*.8,y-h*.75)} {f(x+w*.7+k*.4,y-h*.45)} {f(x+w,y)}Z'
    fr=[pt(0,122,250,64,0)]; sd=[pt(104,114,214,50,20)]; ed=[pt(168,98,178,18,44)]; back=[pt(54,112,150,34,4)]
    balls=[circ(19,0,-140)]; bs=[circ(16,124,-112),circ(15,212,-90)]; bb=[circ(10,58,-46)]
    gem=[ell(17,21,0,160)]; gs=[poly([(62,133),(80,154),(62,176),(44,154)]),ell(13,17,124,143)]
    G=[band]+fr+[mir(x) for x in sd+ed]+balls+[mir(x) for x in bs]
    filling='M-176 88 Q0 142 176 88 L174 112 Q0 166 -174 112Z' # closes the slits between the points and the band
    return [band,filling]+fr+[mir(x) for x in sd+ed+back+bs+bb]+balls,[('outer',G+[filling]),band]+fr+[mir(x) for x in sd+bs+back+bb]+balls,gem+[mir(x) for x in gs]+['M-174 112 Q0 166 174 112 M-168 158 Q0 211 168 158',poly([(0,-74),(20,6),(0,66),(-20,6)]),mir(poly([(118,-52),(128,10),(108,58),(94,10)]))],[(gem[0],'#c8283c'),(mir(gs[0]),'#2f6fc0'),(mir(gs[1]),'#c8283c'),(poly([(0,-74),(20,6),(0,66),(-20,6)]),'#2f6fc0')]
@sym('api')
def _(): # three slim tongues out of one foot
    a='M6 226 C-58 220 -84 164 -72 96 C-60 36 0 4 2 -62 C4 -112 -28 -146 -14 -204 C-10 -224 4 -240 22 -252 C14 -206 30 -176 54 -138 C84 -90 92 -52 72 6 C64 30 78 62 82 96 C88 164 66 220 6 226Z'
    l='M-2 226 C-70 222 -122 176 -124 112 C-126 58 -94 26 -104 -26 C-110 -58 -122 -84 -142 -114 C-98 -94 -60 -64 -48 -18 C-38 18 -56 48 -58 84 C-60 136 -40 186 -2 226Z'
    r_='M10 226 C76 220 126 176 130 116 C132 78 112 52 120 14 C126 -16 140 -44 160 -74 C118 -58 84 -34 74 4 C62 38 78 62 76 100 C72 148 44 192 10 226Z'
    i_='M8 206 C-24 200 -38 164 -28 124 C-18 86 16 66 12 16 C36 50 54 92 50 134 C47 172 34 202 8 206Z'
    return [l,r_,a],[('layers',[l,r_,a])],[i_,'M-40 196 C-84 170 -100 130 -92 82 C-88 54 -74 30 -76 -4','M52 194 C92 168 108 132 102 92 C98 66 90 44 96 20'],[(l,'#d8431b'),(r_,'#d8431b'),(a,'#e9641f'),(i_,'#ffc85a')]
@sym('bintang')
def _(): # eight full rays, the lower one no longer than the others: never a figure with arms
    four=lambda R,r,o:poly([P(o+k*math.pi/4,R[k//2] if k%2==0 else r) for k in range(8)]); o=math.pi/4; big=four((226,200,226,200),60,0); d=four((162,)*4,60,o); y=''.join(poly([(0,0),P(k*math.pi/4,60 if k%2 else (226 if k%4==0 else 200))],False) for k in range(8))
    return [d,big],[('layers',[d,big])],[y,''.join(poly([P(o+k*math.pi/2,58),P(o+k*math.pi/2,162)],False) for k in range(4)),rays(16,206,250,0,0,math.pi/16,2*math.pi+math.pi/16,.45)]
@sym('triquetra')
def _():
    r=196; d=r/math.sqrt(3); y=34; q=lambda k,a,b:arc(r,k*2*math.pi/3+math.pi+a,k*2*math.pi/3+math.pi+b,*P(k*2*math.pi/3,d,0,y),n=90); h=math.pi/2
    # where two arcs meet, a pointed corner closes the band
    tip=[]
    for k in range(3):
        ang=k*2*math.pi/3; c0=P(ang,d,0,y)
        for s in (-1,1):
            e=P(ang+math.pi+s*h,r,*c0); o=math.hypot(e[0],e[1]-y); u=(e[0]/o,(e[1]-y)/o); tip.append((e,u))
    done=[];co=[]
    for e,u in tip:
        if any(math.hypot(e[0]-a,e[1]-b)<6 for a,b in done): continue
        done.append(e); n=(-u[1],u[0]); co.append(poly([(e[0]+u[0]*30,e[1]+u[1]*30),(e[0]+n[0]*21,e[1]+n[1]*21),(e[0]-u[0]*16,e[1]-u[1]*16),(e[0]-n[0]*21,e[1]-n[1]*21)]))
    full=[(q(k,-h-.17,h+.17),36,k+1) for k in range(3)]; over=[(q(k,-h*.62,-h*.02),36,k+1) for k in range(3)]; U=[('stroke',q(k,-h,h),36) for k in range(3)]+co
    return [('stroke',q(k,-h,h),36) for k in range(3)]+co,[('outer',[('stroke',q(k,-h,h),36) for k in range(3)]+co),('strokes',full+over,U)],[rays(48,250,266,0,10,0,2*math.pi,.5)]
@sym('paku')
def _():
    fi=[];de=[]
    for a in (.40,-.40,0):
        c,s=math.cos(a),math.sin(a); R=lambda x,y:(x*c-(y-226)*s,x*s+(y-226)*c+226); n=[R(*p) for p in ((-17,-190),(17,-190),(11,120),(0,226),(-11,120))]; h=[R(*p) for p in ((-44,-222),(-20,-236),(20,-236),(44,-222),(38,-196),(20,-188),(-20,-188),(-38,-196))]; fi+=[poly(n),poly(h)]; de+=[poly([R(4,-180),R(3,130)],False),poly([R(-38,-212),R(38,-212)],False)]
    return fi,[('layers',fi)],de
@sym('gandum')
def _():
    fi=[];de=[]; stem=[]
    for a,L in ((-.42,430),(.42,430),(0,476)):
        q=lambda t:P(a*t**.9 if a else 0,L*t,0,236); stem.append(('stroke',poly([q(i/20) for i in range(3,17)],False),7))
        for i in range(5):
            t=.56+i*.085; x,y=q(t)
            for m in (1,-1): e=feather(x,y,a+m*.52,70-i*4,15); fi.append(e); de.append(poly([P(a+m*.52,66-i*4,x,y),P(a+m*.30,118,x,y)],False))
        x,y=q(.955); fi.append(feather(x,y,a,62,15)); de.append(poly([(x,y),P(a,120,x,y)],False))
    b='M-44 96 C-14 112 14 112 44 96 L38 130 C12 144 -12 144 -38 130Z'; return stem+fi+[b],[('layers',stem+fi+[b])],de,[(b,'#c8283c')]
@sym('palma')
def _():
    lv=[];ln=[];n=10; ax=lambda t:(34*math.sin(t*1.5),232-396*t)
    for i in range(n):
        t=.20+.78*i/(n-1); x,y=ax(t); l=88+112*math.sin(math.pi*(.16+.72*(i/(n-1)))); 
        for m in (1,-1): a=m*(1.14-.80*i/(n-1))+.16; lv.append(leaf(x,y,a,l,7.5)); ln.append(poly([(x,y),P(a,l*.8,x,y)],False))
    x,y=ax(1); top=leaf(x,y,.16,70,8); st=poly([(p[0]-5+3*t,p[1]) for t in [i/20 for i in range(21)] for p in [ax(t)]]+[(p[0]+5-3*t,p[1]) for t in [i/20 for i in range(20,-1,-1)] for p in [ax(t)]])
    return lv+[top,st],[('outer',lv+[top,st])],ln
@sym('kubur')
def _():
    rock='M-262 196 C-256 150 -244 96 -214 60 C-206 18 -172 -22 -132 -40 C-104 -86 -40 -112 16 -100 C64 -110 122 -84 150 -40 C196 -14 224 36 232 86 C252 118 260 160 262 196Z'
    door='M-128 196 V52 C-128 -6 -92 -40 -50 -40 C-8 -40 28 -6 28 52 V196Z'; st=circ(78,122,118); rim='M-146 196 V50 C-146 -18 -104 -58 -50 -58 C4 -58 46 -18 46 50'
    return [rock,st],[('outer',[rock,st]),door,rim,st,'M-280 196 H280'],[circ(58,122,118),circ(20,122,118),rays(19,214,256,0,70,-1.35,1.35,.5,True),'M-206 150 C-200 120 -190 96 -176 78 M-120 -14 C-104 -40 -80 -56 -54 -62 M70 -66 C100 -56 124 -36 140 -10 M212 160 C214 130 208 104 198 84',''.join(poly([P(a,26,-50,196),P(a,min(64/max(abs(math.sin(a)),1e-3),206),-50,196)],False) for a in [i*.17 for i in range(-6,7)])],[(rock,'#8d8a86'),(st,'#b9b2a6'),(door,'#ffe9b0')]
@sym('kenaikan')
def _():
    def awan(y,cs): x0,x1,h=cs[0][0],cs[-1][0],cs[0][1]*1.3; return ''.join(circ(r,cx,y-r*.35) for cx,r in cs)+f'M{x0} {y-h}V{y+10}H{x1}V{y-h}Z' # same direction, so they join
    c=awan(66,((-150,40),(-88,58),(-10,72),(74,60),(146,42))); b=awan(138,((-214,44),(-150,62),(-66,56),(16,66),(100,58),(168,62),(222,40))); a=awan(212,((-140,34),(-84,50),(-10,56),(66,52),(134,36)))
    sw=''.join(arc(r,-2.6,.2,x,y) for x,y,r in ((-88,48,34),(-6,44,44),(76,46,36),(-150,118,36),(-64,120,32),(20,116,40),(166,118,36),(-82,196,28),(-8,194,32),(68,196,30)))
    sun='M-92 -20 A92 92 0 0 1 92 -20Z'
    pis=lambda q:['M'+s for s in q.split('M')[1:]]
    return [('union',sun+c+b+a)],[('layers',[sun,c,b,a])],[rays(27,112,250,0,-20,-1.45,1.45,.62,True),sw],[(sun,'#ffd987')]
@sym('mawar')
def _():
    def petal(a,r0,R,w): x=lambda t,s:P(a+s,t); return f'M{f(*x(r0,-.30))}C{f(*x(R*.72,-w*1.05))} {f(*x(R*1.04,-w))} {f(*x(R*1.02,-w*.30))}Q{f(*x(R*.93,0))} {f(*x(R*1.02,w*.30))}C{f(*x(R*1.04,w))} {f(*x(R*.72,w*1.05))} {f(*x(r0,.30))}Z'
    a5=[k*2*math.pi/5 for k in range(5)]; big=[petal(a,60,196,.66) for a in a5]; sm=[petal(a,46,128,.66) for a in a5]; lf=[leaf(*P(a+math.pi/5,110),a+math.pi/5,112,24) for a in a5]
    h='M0 66 C-78 12 -70 -50 -34 -52 C-14 -52 -4 -38 0 -26 C4 -38 14 -52 34 -52 C70 -50 78 12 0 66Z'; x='M-6 -34 H6 V-12 H26 V0 H6 V42 H-6 V0 H-26 V-12 H-6Z'
    return [circ(254)],[('layers',[circ(254),circ(232)]+lf+big+sm+[h,x])],[''.join(poly([P(a,136,0,0),P(a,180,0,0)],False) for a in a5)],[(circ(254),'#e0ad3c'),(circ(232),'#2f6fc0'),(''.join(lf),'#4f9a4c'),(''.join(big),'#fbf6ea'),(''.join(sm),'#f1e6d2'),(h,'#cf2436'),(x,'#1a1410')]
@sym('emaspersembahan')
def _():
    lid='M-176 -30 C-176 -120 -120 -150 0 -150 C120 -150 176 -120 176 -30Z'; box='M-176 6 H176 L160 186 H-160Z'; rim='M-188 -30 H188 V6 H-188Z'; lock='M-28 -14 H28 V40 C28 62 -28 62 -28 40Z'; ft='M-172 186 H172 V210 H-172Z'
    return [lid,box,rim,lock,ft],[('layers',[lid,box,rim,ft,lock])],['M-100 -34 V-134 M100 -34 V-134 M-96 10 L-88 182 M96 10 L88 182',star(8,26,11,-128,96),star(8,26,11,128,96),circ(7,0,22),star(8,30,12,0,-92),rays(17,176,214,0,-20,-1.2,1.2,.5,True)],[(lid,'#d99a2b'),(box,'#d99a2b'),(lock,'#cf2436')]
@sym('kemenyan')
def _():
    bowl='M-132 40 H132 C128 118 72 156 0 158 C-72 156 -128 118 -132 40Z'; lid='M-118 26 C-108 -34 -56 -62 0 -64 C56 -62 108 -34 118 26Z'; rim='M-146 24 H146 V44 H-146Z'; ft='M-20 156 H20 L30 196 H-30Z M-84 196 H84 V216 H-84Z'; kn=circ(14,0,-78)
    sm=''.join(f'M{x} {-96-abs(x)*.1}C{x-38} -130 {x+38} -160 {x} -196 C{x-26} -218 {x+6} -236 {x+14} -250' for x in (-54,0,54))
    return [bowl,lid,rim,ft,kn],[('layers',[bowl,lid,rim,ft,kn])]+[sm],[''.join(leaf(x,10,0,44-abs(x)*.12,9) for x in (-72,-36,0,36,72)),'M-104 74 C-60 100 60 100 104 74 M-84 108 C-40 130 40 130 84 108']
@sym('mur')
def _():
    jar='M-34 -96 C-34 -60 -120 -40 -128 60 C-132 140 -84 196 0 200 C84 196 132 140 128 60 C120 -40 34 -60 34 -96Z'; nk='M-44 -120 H44 V-94 H-44Z'; st='M-26 -122 C-30 -160 30 -160 26 -122Z M-10 -152 C-24 -196 24 -196 10 -152Z'; ft='M-62 200 H62 V220 H-62Z'
    return [jar,nk,st,ft],[('layers',[jar,nk,st,ft])]+[mir('M40 -70 C120 -80 150 -20 112 10')],['M-124 40 C-60 62 60 62 124 40 M-128 84 C-60 108 60 108 128 84',''.join(poly([(x-22,66+(1-(x/110)**2)*16),(x,46+(1-(x/110)**2)*16),(x+22,66+(1-(x/110)**2)*16),(x,88+(1-(x/110)**2)*16)]) for x in (-88,-44,0,44,88))],[(jar,'#4d7fb0'),(nk,'#e0ad3c'),(st,'#e0ad3c')]
S['lilin']+=([(flame(0,-52,120),'#ffb53a'),(flame(0,-56,62),'#fff3c4')],) # the colours of the flame for glass
TEAR=((-196,30),(-172,22),(-150,26),(-126,2),(-104,4),(-84,-18),(-66,-20)) # the tear runs slanted, so that no half looks like a face
def half_loaf(s): # half of a broken loaf; s: side
    q=lambda *v:' '.join(f'{x:.1f}' for x in v); e=[(x+s*13,y) for y,x in TEAR]
    return f'M{q(*e[0])}C{q(s*92+8,-206)} {q(s*132,-166)} {q(s*130,-116)}C{q(s*129,-82)} {q(s*100,-66)} {q(s*70,-66)}L{q(*e[-1])}'+''.join('L'+q(*v) for v in e[-2:0:-1])+'Z',f'M{q(s*76+6,-180)}C{q(s*98,-170)} {q(s*110,-150)} {q(s*110,-126)}M{q(s*62+4,-148)}C{q(s*78,-140)} {q(s*86,-122)} {q(s*86,-102)}'
(right,right_tear),(left,left_tear)=half_loaf(1),half_loaf(-1); c=S['cawan']; cup=c[0][:4]
S['cawan']=(cup+[right,left],c[1][:4]+[right,left,'M-104 -22 H104','M-99 8 H99',right_tear,left_tear],[],[(cup[0],'#e0ad3c'),(cup[1],'#e0ad3c'),(cup[2],'#e0ad3c'),(cup[3],'#c8283c'),(right,'#e9c07a'),(left,'#e9c07a')])
@sym('merpatiterbang')
def _(): # both wings grow broad out of the shoulder
    bz=lambda a,b,c,t:tuple((1-t)**2*a[k]+2*(1-t)*t*b[k]+t*t*c[k] for k in (0,1)); w=[];s2=[];fw=[];f2=[]; n=11; A0,A1,A2=(96,14),(92,-74),(14,-122); B0,B1,B2=(120,-2),(130,-80),(186,-124)
    for i in range(n): t=i/(n-1); x,y=bz(A0,A1,A2,t); a=-1.80+1.30*t**1.1; w.append(feather(x,y,a,150+18*t-10*(1-t)**2+20*math.sin(math.pi*t),20))
    for i in range(8): t=i/7*.86; x,y=bz(A0,A1,A2,t); s2.append(feather(x,y,-1.76+1.26*t**1.1,78-6*t,17))
    for i in range(8): t=i/7; x,y=bz(B0,B1,B2,t); fw.append(feather(x,y,-.95+1.02*t,120-10*t+14*math.sin(math.pi*t),18))
    for i in range(6): t=i/5*.84; x,y=bz(B0,B1,B2,t); f2.append(feather(x,y,-.90+.98*t,62-6*t,15))
    arm='M118 34 C126 -30 98 -96 12 -132 C-4 -136 -8 -120 6 -112 C48 -92 66 -52 58 -8 C54 10 36 24 12 34 C48 50 96 56 118 34Z'; fa='M142 10 C138 -40 152 -96 192 -132 C194 -144 180 -144 172 -136 C130 -98 108 -46 106 4Z'
    tl=[feather(-98,120,a,l,17) for a,l in ((-1.18,146),(-1.98,146),(-1.38,160),(-1.78,160),(-1.58,168))]
    body='M194 34 L163 16 C157 -16 118 -28 90 -4 C54 26 4 56 -56 78 C-92 92 -112 102 -130 116 C-108 144 -72 160 -24 162 C52 164 112 126 142 74 C150 58 160 48 168 42Z'
    st='M184 34 C214 44 230 70 230 106 L222 106 C220 76 208 54 182 42Z'; lf=[feather(222,68,1.15,52,11),feather(228,92,1.9,50,11),feather(216,66,3.5,52,11),feather(226,100,3.2,52,11)]
    A=fw[::-1]+f2[::-1]+[fa]+tl+[body]+w[::-1]+s2[::-1]+[arm,st]+lf
    return A,[('layers',A)],[circ(5,138,10),'M-40 128 C10 142 64 124 104 88'],[(q,'#6fae5a') for q in [st]+lf]
@sym('jangkar')
def _():
    ring=circ(40,0,-196)+circ(20,0,-196); sh='M-14 -158 H14 V200 H-14Z'; stk='M-104 -116 H104 V-86 H-104Z'; bl=circ(24,-112,-101)+circ(24,112,-101)
    arm='M0 244 C-96 236 -172 164 -190 66 L-222 98 L-200 2 L-128 66 L-162 64 C-144 134 -84 182 0 194 C84 182 144 134 162 64 L128 66 L200 2 L222 98 L190 66 C172 164 96 236 0 244Z'
    A=[ring,arm,sh,stk,bl]; return A,[('layers',A)],['M0 -76V186','M-86 -101H-22M22 -101H86','M-172 84 C-150 158 -84 208 0 218 C84 208 150 158 172 84'],[]
a=S['anggur']; S['anggur']=a[:3]+([(q,'#7a45b8' if 'A' in q else '#4f9a4c') for q in a[0] if isinstance(q,str)],) # grapes and leaves for glass
