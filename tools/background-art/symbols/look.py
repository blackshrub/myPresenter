"""A quick look at some symbols as line drawings, without the sheet: python look.py out.png key..."""
import math, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
from make import S, TAGS, edt, raster
def one(k):
    fi,li,de=S[k][:3]; n=900; line='fill="none" stroke="#fff" stroke-width="3.2" stroke-linejoin="round" stroke-linecap="round"'
    L=raster([p for p in li if not (isinstance(p,tuple) and p[0] in TAGS)],line,n)/255.
    for p in li:
        if isinstance(p,tuple) and p[0]=='layers':
            lab=np.zeros((n,n),'i4')
            for i,q in enumerate(p[1]): lab[raster([q],'fill="#fff"',n)>127]=i+1
            e=np.zeros(lab.shape,bool); e[1:]|=lab[1:]!=lab[:-1]; e[:,1:]|=lab[:,1:]!=lab[:,:-1]; L=np.maximum(L,np.clip(3.2-edt(~e),0,1))
    D=raster(de,line.replace('3.2','1.6'),n)/255.; F=raster(fi,'fill="#fff"',n)/255.
    return Image.fromarray((np.clip(np.maximum(L,D*.7)+F*.1,0,1)*255).astype('u1')).resize((450,450),Image.LANCZOS)
if __name__=='__main__':
    ks=sys.argv[2:]; W=min(4,len(ks)); o=Image.new('L',(W*450,math.ceil(len(ks)/W)*450))
    with ProcessPoolExecutor(8) as p:
        for i,im in enumerate(p.map(one,ks)): o.paste(im,(i%W*450,i//W*450))
    o.save(sys.argv[1])
