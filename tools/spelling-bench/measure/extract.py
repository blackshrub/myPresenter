# Measurement for docs/text/spelling.md. Work files (the library text, the sample, findings) stay in
# $WORK on this server and are never committed: export WORK=<a scratch folder>, run extract.py first.
import os; HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(os.environ["WORK"])
import json,sys
d=json.load(open(os.environ.get('LIBRARY', 'library.json')))
out=[]
for p in d['presentations']:
  for g in p['groups']:
    for s in g['slides']:
      for i,e in enumerate(s['elements']):
        if 'text' in e and e['text'].strip():
          out.append({'lib':p['library'],'pres':p['name'],'group':g['name'],'slide':s['id'],'el':i,'caps':e['all_caps'],'text':e['text']})
json.dump(out,open('corpus.json','w'),ensure_ascii=False)
print(len(out))

# The hand-labelled sample: 200 lyric, 60 scripture-library and 40 other boxes, fixed seed.
import random
c = out
random.seed(20261211)
lyr = [r for r in c if r['lib'] in ('Song', 'SING')]; ay = [r for r in c if r['lib'] == 'Ayat']; oth = [r for r in c if r['lib'] in ('Others', 'PPT')]
s = random.sample(lyr, 200) + random.sample(ay, 60) + random.sample(oth, 40)
for i, r in enumerate(s): r['n'] = i
json.dump(s, open('sample.json', 'w'), ensure_ascii=False)
json.dump([{'id': f"{r['slide']}:{r['el']}", 'text': r['text']} for r in s], open('items_sample.json', 'w'), ensure_ascii=False)
