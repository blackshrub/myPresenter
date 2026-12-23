# Measurement for docs/text/spelling.md. Work files (the library text, the sample, findings) stay in
# $WORK on this server and are never committed: export WORK=<a scratch folder>, run extract.py first.
import os; HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(os.environ["WORK"])
import json,sys,re
items={x['id']:x for x in json.load(open('items_di.json'))}
def n(s): return s.lower().replace('’',"'").replace('‘',"'").strip()
for f in sys.argv[1:]:
  tp=wf=0; fa=0; gold_total=sum(len(x['gold']) for x in items.values()); found=set(); secs=[]
  for l in open(f):
    d=json.loads(l); it=items[d['id']]; secs.append(d['secs'])
    for x in d['fixes']:
      if 'salah' not in x or n(x['salah'])==n(x.get('benar','')): continue
      g=[(w,r) for w,r in it['gold'] if n(w) in n(x['salah'])]
      if g:
        if n(g[0][1]) in n(x.get('benar','')): tp+=1; found.add((d['id'],n(g[0][0])))
        else: wf+=1
      elif re.search(r"\b(di|ke)\s?\w", n(x['salah'])+' '+n(x.get('benar',''))) and re.sub(r'\s','',n(x['salah']))==re.sub(r'\s','',n(x.get('benar',''))):
        fa+=1  # moved a di/ke boundary where the census says it was right
  secs.sort()
  print(f,'di/ke errors',gold_total,'found',len(found),'wrong fix',wf,'di/ke false alarms',fa,'median s',secs[len(secs)//2])
