# Measurement for docs/text/spelling.md. Work files (the library text, the sample, findings) stay in
# $WORK on this server and are never committed: export WORK=<a scratch folder>, run extract.py first.
import os; HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(os.environ["WORK"])
import json,re,collections
lib=json.load(open(os.environ.get('LIBRARY', 'library.json')))
def title(n):
  n=n.lower(); n=re.sub(r"\(.*?\)|\[.*?\]","",n); n=re.sub(r"\b(with translate|xmas eve|sing \d+|ind|idn|eng|mandarin ver|reprise|med\..*|medley.*)\b","",n)
  n=re.sub(r"[^a-z ]"," ",n); n=re.sub(r"\b\d+\b"," ",n); return " ".join(n.split())
SUF=r'(ku|mu|nya)'
def key(l):
  l=l.lower().replace("'",'').replace('’','').replace('‘','')
  l=re.sub(r'[^a-z\s-]',' ',l); out=[]
  for w in l.split():
    w=w.replace('-','')
    m=re.match(r'^(.{3,}?)'+SUF+'$',w); out.append(m.group(1)+'#' if m else w)
  return ' '.join(out)
def sufs(l): return tuple(re.findall(r"(?<=[A-Za-z])-?(ku|mu|nya|Ku|Mu|Nya|KU|MU|NYA)\b", l))
pres=[p for p in lib['presentations'] if p['library'] in ('Song','SING','Others','PPT','Ayat')]
lines={}
for p in pres:
  ls=[]
  for g in p['groups']:
    for s in g['slides']:
      for e in s['elements']:
        t=e.get('text') or ''
        ls+= [l.strip() for l in t.split('\n') if len(l.strip())>=6]
  lines[p['id']]=(p['name'],ls)
# families: same title, or >=5 shared exact lines
parent={pid:pid for pid in lines}
def find(x):
  while parent[x]!=x: parent[x]=parent[parent[x]]; x=parent[x]
  return x
def union(a,b): parent[find(a)]=find(b)
bytitle=collections.defaultdict(list)
for pid,(n,_) in lines.items(): bytitle[title(n)].append(pid)
for t,ps in bytitle.items():
  if t:
    for q in ps[1:]: union(ps[0],q)
byline=collections.defaultdict(set)
for pid,(n,ls) in lines.items():
  for l in set(ls): byline[l.lower()].add(pid)
pair=collections.Counter()
for l,ps in byline.items():
  ps=sorted(ps)
  if 2<=len(ps)<=6:
    for i in range(len(ps)):
      for j in range(i+1,len(ps)): pair[(ps[i],ps[j])]+=1
for (a,b),n in pair.items():
  if n>=5: union(a,b)
fam=collections.defaultdict(list)
for pid in lines: fam[find(pid)].append(pid)
groups=[]
for f,ps in fam.items():
  g=collections.defaultdict(list)
  for pid in ps:
    for l in lines[pid][1]:
      k=key(l)
      if '#' in k: g[k].append((lines[pid][0],l))
  for k,v in g.items():
    var=collections.Counter(tuple(x.lower() for x in sufs(l)) for _,l in v)
    if len(var)>1: groups.append((k,v,var,len(ps)))
print('families',len(fam),'with copies',sum(1 for v in fam.values() if len(v)>1))
print('same-song groups with a pronoun difference',len(groups))
for k,v,var,np_ in groups:
  seen={}
  for n,l in v: seen.setdefault(tuple(x.lower() for x in sufs(l)),(n,l))
  print('---', f'family of {np_}')
  for t,c in var.most_common(): print(f'   {c}x  {seen[t][1][:60]:60s} | {seen[t][0][:34]}')
