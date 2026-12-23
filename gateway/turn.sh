#!/usr/bin/env bash
# The TURN server that a speaker's laptop on another network relays through (gateway/laptop.py).
# deploy.sh runs it at every release, after its Sunday check; when everything is in place it changes
# nothing. FaithFlow's TURN server keeps port 3478 on this address and all of its own address, which the
# edge firewall forwards to it (nft table edge_specialist_ingress). Nothing here changes it: the
# gateway only signs logins for it, as the spare server.
set -euo pipefail
[[ ! -f ../tools/own-server.sh ]] || . ../tools/own-server.sh
ip=${MYPRESENTER_TURN_IP:?the public address of the TURN server}
port=3480
relay=41000:41999
dir=/etc/mypresenter-turn
env=/etc/mypresenter-web/gateway.env
changed=0

# Debian's own unit would listen on every address of this server, FaithFlow's included.
[[ $(systemctl is-enabled coturn 2>/dev/null || true) == masked ]] || systemctl mask --quiet coturn
command -v turnserver >/dev/null ||
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends coturn >/dev/null

# Writes stdin to the file only when it differs: then the server starts again.
place() {
  local new
  new=$(mktemp)
  cat >"$new"
  if cmp -s "$new" "$1"; then
    rm -f "$new"
  else
    install -m "$2" -o root -g "$3" "$new" "$1"
    rm -f "$new"
    changed=1
  fi
}

install -d -m 0750 -o root -g turnserver "$dir"
secret=$(sed -n 's/^static-auth-secret=//p' "$dir/turnserver.conf" 2>/dev/null || true)
[[ -n $secret ]] || secret=$(openssl rand -hex 32)
place "$dir/turnserver.conf" 0640 turnserver <<EOF
# Written by gateway/turn.sh at every release: change that file, not this one.
listening-ip=$ip
relay-ip=$ip
listening-port=$port
min-port=${relay%:*}
max-port=${relay#*:}
realm=presenter.gkbj.org
use-auth-secret
static-auth-secret=$secret
fingerprint
no-cli
no-tls
no-dtls
no-tcp-relay
no-multicast-peers
no-software-attribute
total-quota=100
# Bytes per second for each laptop: 32 Mbit/s, above the page's 20 Mbit/s.
max-bps=4000000
# Only public peers: never a private network or this server's own.
denied-peer-ip=0.0.0.0-0.255.255.255
denied-peer-ip=10.0.0.0-10.255.255.255
denied-peer-ip=100.64.0.0-100.127.255.255
denied-peer-ip=127.0.0.0-127.255.255.255
denied-peer-ip=169.254.0.0-169.254.255.255
denied-peer-ip=172.16.0.0-172.31.255.255
denied-peer-ip=192.0.0.0-192.0.0.255
denied-peer-ip=192.168.0.0-192.168.255.255
denied-peer-ip=198.18.0.0-198.19.255.255
denied-peer-ip=224.0.0.0-255.255.255.255
denied-peer-ip=${MYPRESENTER_TURN_DENY:?the addresses of this network that a guest may not reach}
log-file=stdout
simple-log
pidfile=/run/mypresenter-turn/turnserver.pid
EOF
place /etc/systemd/system/mypresenter-turn.service 0644 root <<EOF
[Unit]
Description=myPresenter TURN server for a speaker's laptop on another network (gateway/turn.sh)
After=network-online.target
Wants=network-online.target

[Service]
User=turnserver
Group=turnserver
RuntimeDirectory=mypresenter-turn
ExecStart=/usr/bin/turnserver -c $dir/turnserver.conf
Restart=always
RestartSec=2
LimitNOFILE=65536
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes

[Install]
WantedBy=multi-user.target
EOF

rules=$(ufw status)
grep -q 'myPresenter TURN$' <<<"$rules" || {
  ufw allow proto udp to "$ip" port "$port" comment 'myPresenter TURN' >/dev/null
  ufw allow proto tcp to "$ip" port "$port" comment 'myPresenter TURN' >/dev/null
}
grep -q 'myPresenter TURN relay' <<<"$rules" ||
  ufw allow proto udp to "$ip" port "$relay" comment 'myPresenter TURN relay' >/dev/null

# FaithFlow's TURN server stands in when ours is down, and takes TLS on port 443 for
# a network that lets only HTTPS out. Its certificate names turn.flow.gkbj.org. The gateway signs
# its login with FaithFlow's secret, read here from the running server: after FaithFlow changes that
# secret, run this script again and restart mypresenter-web.
spare=$(docker inspect faithflow-coturn --format '{{range .Config.Env}}{{println .}}{{end}}' 2>/dev/null |
  sed -n 's/^static-auth-secret=//p' | head -n 1 || true)

# The gateway gives the laptop a login for each server and names them to the booth (laptop.py).
new=$(mktemp)
{
  grep -v '^MP_TURN' "$env" || true
  echo "MP_TURN_SECRET=$secret"
  echo "MP_TURN_URLS=turn:$ip:$port?transport=udp,turn:$ip:$port?transport=tcp"
  if [[ -n $spare ]]; then
    echo "MP_TURN2_SECRET=$spare"
    echo "MP_TURN2_URLS=turn:turn.flow.gkbj.org:3478?transport=udp,turns:turn.flow.gkbj.org:443?transport=tcp"
  fi
} >"$new"
cmp -s "$new" "$env" || install -m 0600 -o root -g root "$new" "$env"
rm -f "$new"

systemctl daemon-reload
systemctl enable --quiet mypresenter-turn
if ((changed)) || ! systemctl is-active --quiet mypresenter-turn; then
  systemctl restart mypresenter-turn
fi
# It answers a STUN request within 5 seconds, or the release stops here.
python3 - "$ip" "$port" <<'EOF'
import os, socket, sys, time
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.settimeout(0.5)
tid = os.urandom(12)
until = time.monotonic() + 5
while time.monotonic() < until:
    sock.sendto(b'\x00\x01\x00\x00\x21\x12\xa4\x42' + tid, (sys.argv[1], int(sys.argv[2])))
    try:
        data = sock.recv(1500)
        if data[:2] == b'\x01\x01' and data[8:20] == tid:
            sys.exit(0)
    except OSError:
        time.sleep(0.5)
sys.exit(f'The TURN server does not answer on {sys.argv[1]}:{sys.argv[2]}.')
EOF
echo "TURN server on $ip:$port is ready."
[[ -n $spare ]] && echo "FaithFlow's TURN server is the spare, with TLS on port 443." ||
  echo "FaithFlow's TURN server is not running here: no spare server and no port 443." >&2
