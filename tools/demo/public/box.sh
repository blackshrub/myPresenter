#!/bin/bash
# The myPresenter of one visitor, started by mypresenter-demo-box@.service without network, in a read-only system.
# It waits for front.py, runs until front.py lets the pipe go, and leaves nothing: /data is memory.
set -eu; umask 007; exec 2>&1
rm -f /run/box/*; mkfifo /run/box/go
exec 3< /run/box/go; read -r -t 10 commit zone <&3
[[ $commit =~ ^[0-9a-f]{40}$ ]]; app=/releases/$commit; [ -x "$app/mypresenter" ]; [ -e "/usr/share/zoneinfo/$zone" ] || zone=UTC
export TZ=$zone HOME=/data LD_LIBRARY_PATH=$app/lib MYPRESENTER_PDFIUM=$app/lib MYPRESENTER_NO_HW_VIDEO=1 MYPRESENTER_DEMO=1 LP_NUM_THREADS=4 \
  CORE=$app/mypresenter BIBLES=$app/bibles CORE_ARGS="--system-fonts --monitors-only" SOCKET=/run/box/web.sock PYTHONDONTWRITEBYTECODE=1
mkdir -p /data/web; cp -r /library/. /data/; ln -s "$app/data" /data/data; cd /data
# The sample service starts in a few minutes, on the clock of the visitor
python3 - <<'P'
import datetime, json, sqlite3
db = sqlite3.connect('/data/library.db')
now = datetime.datetime.now()
service = now + datetime.timedelta(minutes=10 - now.minute % 5)
start = service.hour * 60 + service.minute
for seq, doc in db.execute("select seq, doc from plan where kind = 'rundown'").fetchall():
    doc = json.loads(doc) | {'date': service.date().isoformat(), 'start_minute': start, 'target_end_minute': (start + 75) % 1440}
    db.execute('update plan set doc = ? where seq = ?', (json.dumps(doc, ensure_ascii=False), seq))
db.commit()
P
python3 "$app/gateway.py" /data /data/web 17950 &
cat <&3 > /dev/null &
wait -n
