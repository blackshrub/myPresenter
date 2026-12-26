"""Draws the sheet of symbols of the backgrounds: python make.py [--quick]

Writes into assets/backgrounds/art:
    symbols.webp   red: distance to the edge of the filled shape, green: to a main line, blue: to a fine line
    distance.bin   the same edge from further away, 96 x 96 half floats for each symbol
    tones.webp     the colours of each symbol for stained glass
The order comes from `art.symbols` in ui/assets/backgrounds/catalog.json. It takes about a minute on twelve cores, longer
without --quick, which packs the sheet less tightly. The shaders read the size of the sheet from the catalogue too."""
import io, json, os, sys
from concurrent.futures import ProcessPoolExecutor
import cairosvg, numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt as edt
import church_year, daily_life
from shapes import S

def element(p,style):
    if isinstance(p,tuple):
        k=p[0]
        if k=='mir': return element(p[1],style)+f'<g transform="scale(-1,1)">{element(p[1],style)}</g>'
        if k=='union': return f'<path d="{p[1]}" fill="#fff" style="fill-rule:nonzero"/>'
        if k=='stroke': return f'<path d="{p[1]}" fill="none" stroke="#fff" stroke-width="{p[2]}" stroke-linejoin="round"/>'
        if k=='stroke2': t=f'<path d="{p[1]}" fill="none" stroke="#fff" stroke-width="{p[2]}" stroke-linecap="round"/>'; return t+f'<g transform="scale(-1,1)">{t}</g>'
        if k in TAGS: return ''
    return f'<path d="{p}" {style}/>'
SIZE=640 # pixels of a symbol on the sheet
SPREAD=96*SIZE/768 # distance that fills half the 8-bit range, in pixels
TAGS=('edge','outer','strokes','layers') # drawn in cell(), not as an SVG element
def raster(parts,style,size=SIZE):
    s=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="-288 -288 576 576" width="{size}" height="{size}"><rect x="-288" y="-288" width="576" height="576" fill="#000"/>'+''.join(element(p,style) for p in parts)+'</svg>'
    return np.asarray(Image.open(io.BytesIO(cairosvg.svg2png(s.encode()))).convert('L'))
def edges(lab): # edges between labels, about two fine pixels wide
    e=np.zeros(lab.shape,bool); e[1:]|=lab[1:]!=lab[:-1]; e[:,1:]|=lab[:,1:]!=lab[:,:-1]; return edt(~e)<1.6
def cell(k): # the colours for glass, the wide distance field, and the three channels of the sheet
    fi,li,de=S[k][:3]; wr=S[k][3] if len(S[k])>3 else []; N=3
    F=raster(fi,'fill="#fff" fill-rule="evenodd"',SIZE*N)>127
    line='fill="none" stroke="#fff" stroke-width="1.2" stroke-linejoin="round" stroke-linecap="round"'
    L=raster([p for p in li if not (isinstance(p,tuple) and p[0] in TAGS)],line,SIZE*N)>60
    for p in li:
        if isinstance(p,tuple) and p[0]=='edge': m=raster([('stroke',p[1],p[2])],'',SIZE*N)>127; L|=m^(edt(m)>1.5)&m
        if isinstance(p,tuple) and p[0]=='outer': L|=edges((raster(p[1],'fill="#fff"',SIZE*N)>127).astype('i4'))
        if isinstance(p,tuple) and p[0]=='strokes':
            lab=np.zeros((SIZE*N,SIZE*N),'i4')
            for q,w,n in p[1]: lab[raster([('stroke',q,w)],'',SIZE*N)>127]=n
            if len(p)>2: lab[raster(p[2],'fill="#fff"',SIZE*N)<=127]=0
            L|=edges(lab)
        if isinstance(p,tuple) and p[0]=='layers':
            lab=np.zeros((SIZE*N,SIZE*N),'i4')
            for n,q in enumerate(p[1]): lab[raster([q],'fill="#fff"',SIZE*N)>127]=n+1
            L|=edges(lab)
    D=raster(de,line,SIZE*N)>60
    W=np.zeros((160,160,3),'u1')+255
    for q,h in wr: W[raster([q],'fill="#fff"',160)>127]=[int(h[i:i+2],16) for i in (1,3,5)]
    sd=(edt(F)-edt(~F))/N; g=lambda m:edt(~m)/N if m.any() else np.full(m.shape,999.)
    low=lambda a:a.reshape(SIZE,N,SIZE,N).mean((1,3))
    F3=np.pad(F[::4,::4],F.shape[0]//4); n=F3.shape[0]//96; far=(edt(F3)-edt(~F3))/(F3.shape[0]/3); far=far.reshape(96,n,96,n).mean((1,3)) # wide field: three symbol heights
    return k,W,far.astype('f2'),np.stack([(lambda v:.5+.5*v/(np.abs(v)+.06))(low(sd)/SIZE),np.clip(1-low(g(L))/SPREAD,0,1),np.clip(1-low(g(D))/SPREAD,0,1)],-1)

if __name__=='__main__':
    root=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../..'); art=os.path.join(root,'assets/backgrounds/art')
    catalog=json.load(open(os.path.join(root,'ui/assets/backgrounds/catalog.json')))['art']
    keys=[s['key'] for s in catalog['symbols']]; cols,rows=catalog['cols'],catalog['rows']
    if set(keys)!=set(S): raise SystemExit(f'only in the catalogue: {sorted(set(keys)-set(S))}, only drawn: {sorted(set(S)-set(keys))}')
    if len(keys)>cols*rows: raise SystemExit(f'{len(keys)} symbols do not fit on {cols} x {rows}: raise rows in the catalogue')
    sheet=np.zeros((rows*SIZE,cols*SIZE,3)); far=np.zeros((rows*96,cols*96),'f2'); tones=np.zeros((rows*160,cols*160,3),'u1')+255
    def put(to,i,size,a): y,x=i//cols*size,i%cols*size; to[y:y+size,x:x+size]=a
    with ProcessPoolExecutor(min(12,os.cpu_count())) as pool:
        for i,(k,colours,wide,near) in enumerate(pool.map(cell,keys)): put(tones,i,160,colours); put(far,i,96,wide); put(sheet,i,SIZE,near)
    far.tofile(art+'/distance.bin'); Image.fromarray(tones).save(art+'/tones.webp',lossless=True,method=6)
    Image.fromarray((sheet*255+.5).astype('uint8')).save(art+'/symbols.webp',lossless=True,method=0 if '--quick' in sys.argv else 6)
    print(len(keys),'symbols,',os.path.getsize(art+'/symbols.webp')//1024,'KB')
