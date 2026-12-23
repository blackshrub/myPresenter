# Measurement for docs/text/spelling.md. Work files (the library text, the sample, findings) stay in
# $WORK on this server and are never committed: export WORK=<a scratch folder>, run extract.py first.
import os; HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(os.environ["WORK"])
import json,re,collections,sys
exec(open(os.path.join(HERE, 'gold_di.py')).read())
F=[json.loads(l) for l in open(sys.argv[1] if len(sys.argv)>1 else 'rep/findings.jsonl')]
gold_split={k.lower() for k in SPLIT}; gold_join={k.lower().replace('’',"'") for k in JOIN}
def norm(s): return s.lower().replace('’',"'").replace('‘',"'")
res=collections.defaultdict(lambda: collections.Counter()); fps=collections.defaultdict(list)
found=collections.Counter()
for f in F:
  r=f['rule']
  if 'di.split' in r or 'di.join' in r:
    b=norm(f['before'])
    key='split' if 'di.split' in r else r.split('+')[0]
    ok = (b in gold_split) if key=='split' else (b in gold_join)
    res[key]['TP' if ok else 'FP']+=1
    if ok: found[b]+=1
    else: fps[key].append((f['before'],f['after'],f['presentation'][:30]))
# false negatives: gold occurrences in the library not found
c=json.load(open('corpus.json'))
tot=collections.Counter()
for r in c:
  for w in list(SPLIT)+list(JOIN):
    for m in re.finditer(r"(?<![\w'’-])"+re.escape(w).replace("'", "['’]")+r"(?![\w'’-])", r['text'], re.I): tot[w.lower()]+=1
fn={w:n-found[w] for w,n in tot.items() if n-found[w]>0}
nsplit=sum(n for w,n in tot.items() if w in gold_split); njoin=sum(n for w,n in tot.items() if w in gold_join)
print('gold split',nsplit,'gold join',njoin)
for k,v in res.items(): print(k, dict(v))
print('missed',fn)
for k,v in fps.items(): print('FP',k,v[:30])
