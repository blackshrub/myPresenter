# Measurement for docs/text/spelling.md. Work files (the library text, the sample, findings) stay in
# $WORK on this server and are never committed: export WORK=<a scratch folder>, run extract.py first.
import os; HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(os.environ["WORK"])
import json,collections,sys
exec(open(os.path.join(HERE, 'gold_sample.py')).read())
S=json.load(open('sample.json'))
key={(r['slide'],r['el']):r['n'] for r in S}
idkey={f"{r['slide']}:{r['el']}":r['n'] for r in S}
gold=collections.defaultdict(list)
for n,w,r,cat in GOLD: gold[n].append((w,r,cat))
def norm(s): return s.replace('’',"'").replace('‘',"'")
def match(n,before,after=None):
  for w,r,cat in gold.get(n,[]):
    if norm(w).lower() in norm(before).lower() or norm(before).lower() in norm(w).lower():
      return (w,r,cat, after is None or norm(r).lower() in norm(after).lower() or norm(after).lower() in norm(r).lower())
  return None
out={}
# engine (word-level rules only; whitespace and apostrophe-character rules scored separately)
WS={'space.edge','space.double','space.before_punct','space.after_comma','space.paren','char.hidden','punct.apostrophe','punct.quotes','punct.ellipsis','lines.blank','line.caps','punct.dash','punct.double','punct.paren','redup.space'}
eng={'auto':collections.Counter(),'held':collections.Counter()}; hit=set(); fps=[]
for l in open('rep/findings.jsonl'):
  d=json.loads(l)
  if 'before' not in d: continue
  n=key.get((d['slide'],d['element']))
  if n is None or d['rule'] in WS: continue
  rules=set(d['rule'].split('+'))-{'punct.apostrophe'}
  if not rules: continue
  m=match(n,d['before'],d['after'])
  g='auto' if d['auto'] else 'held'
  if m and m[3]: eng[g]['TP']+=1; hit.add((n,m[0]))
  elif m: eng[g]['wrongfix']+=1
  else: eng[g]['FP']+=1; fps.append((g,d['rule'],d['before'],d['after']))
print('ENGINE', {k:dict(v) for k,v in eng.items()}, 'recall', len(hit), '/', len(GOLD))
print('  missed', [(n,w) for n,w,r,c in GOLD if (n,w) not in hit])
print('  FP', fps)
# hunspell
for name in ['hunspell-spellbook','hunspell-zspell']:
  tp=fp=sugg_ok=0; hitg=set(); cats=collections.Counter()
  for l in open(f'out/{name}.jsonl'):
    d=json.loads(l); n=idkey.get(d['id'])
    if n is None: continue
    m=match(n,d['word'])
    if m: tp+=1; hitg.add((n,m[0])); sugg_ok+= any(norm(m[1]).lower()==norm(s).lower() for s in d['suggest'])
    else:
      fp+=1; w=d['word']
      cats['elision' if ("'" in w or '’' in w or '‘' in w) else 'other']+=1
  print(name, 'flags',tp+fp,'TP',tp,'FP',fp,dict(cats),'recall',len(hitg),'/',len(GOLD),'right suggestion',sugg_ok)
# LLMs
for f in sys.argv[1:]:
  tp=wf=fp=0; hitg=set(); unmatched=[]; secs=[]
  for l in open(f):
    d=json.loads(l); n=idkey.get(d['id']); secs.append(d['secs'])
    for x in d['fixes']:
      if 'error' in x or 'salah' not in x: continue
      if norm(x['salah'])==norm(x.get('benar','')): continue
      m=match(n,x['salah'],x.get('benar',''))
      if m and m[3]: tp+=1; hitg.add((n,m[0]))
      elif m: wf+=1
      else: fp+=1; unmatched.append((n,x['salah'],x.get('benar','')))
  secs.sort()
  print(f, 'suggestions',tp+wf+fp,'TP',tp,'wrong fix',wf,'unmatched',fp,'recall',len(hitg),'/',len(GOLD),'median s/item',secs[len(secs)//2])
  json.dump(unmatched,open(f+'.unmatched.json','w'),ensure_ascii=False)
