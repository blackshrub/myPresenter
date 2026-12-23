#!/bin/sh
# OMT against NDI on this server, as measured for docs/perf/omt.md. Each network case runs in a
# network namespace of its own with only loopback (unshare -n): three senders on one thread at
# 29.97 fps, one receiver per screen. The host is checked for NDI (5950-5999) and OMT (6400-6600)
# listeners before, every 2 s during, and after the runs.
# usage: run.sh <keyed.rgba> <video.rgba> <seconds> <out dir>
set -eu
B=${OMT:-/scratch/work/omt-eval/build}/omt_bench
export OMT_STORAGE_PATH=${OMT_STORAGE_PATH:-/scratch/work/omt-eval/omtstore}  # OMT logs and settings
export NDI_CONFIG_DIR=${NDI_CONFIG_DIR:-/scratch/work/ndi-sdk/config-direct}   # networks.ips 127.0.0.1

if [ "$1" = inner ]; then # inside the namespace: <name> <omt|ndi> <raw|vmx> <frames> <alpha> <secs> <out>
  name=$2 kind=$3 mode=$4 file=$5 alpha=$6 secs=$7 out=$8
  ip link set lo up
  before=$(awk '/lo:/ {print $2}' /proc/net/dev)
  if [ "$kind" = omt ]; then
    $B omt-send "$mode" "$file" "$alpha" 3 "$secs" > "$out/$name.send.txt" 2>&1 &
  else
    $B ndi-send "$file" "$alpha" 3 "$secs" > "$out/$name.send.txt" 2>&1 &
  fi
  sleep 1
  for i in 1 2 3; do
    if [ "$kind" = omt ]; then # senders take ports from 6400 up
      $B omt-recv "omt://127.0.0.1:$((6399 + i))" $((secs + 8)) "$file" "$alpha"
    else
      $B ndi-recv "(bench $i)" $((secs + 8)) "$file" "$alpha"
    fi > "$out/$name.recv$i.txt" 2>&1 &
  done
  sleep 3
  ss -ltnup > "$out/$name.ns-listeners.txt"
  wait
  echo "loopback bytes received in the namespace: $(($(awk '/lo:/ {print $2}' /proc/net/dev) - before))" >> "$out/$name.send.txt"
  exit 0
fi

KEYED=$1 VIDEO=$2 SECS=$3 OUT=$4
mkdir -p "$OUT" "$OMT_STORAGE_PATH"
host_listeners() { ss -Hltnup | awk '{n=split($5,a,":"); p=a[n]; if ((p>=5950&&p<=5999)||(p>=6400&&p<=6600)) print}'; }
host_listeners > "$OUT/host-listeners.txt"
CASES=${CASES:-"omt-still-vmx omt vmx $KEYED 1|omt-still-raw omt raw $KEYED 1|omt-video-raw omt raw $VIDEO 0|omt-video-vmxenc omt vmxenc $VIDEO 0|omt-still-vmxenc omt vmxenc $KEYED 1|ndi-still ndi raw $KEYED 1|ndi-video ndi raw $VIDEO 0"}
IFS='|'
for c in $CASES; do
  IFS=' '
  set -- $c
  unshare -n sh "$0" inner "$1" "$2" "$3" "$4" "$5" "$SECS" "$OUT" &
  pid=$!
  while kill -0 $pid 2>/dev/null; do host_listeners >> "$OUT/host-listeners.txt"; sleep 2; done
  wait $pid
  cat "$OUT/$1".send.txt "$OUT/$1".recv*.txt
done
host_listeners >> "$OUT/host-listeners.txt"
echo "omt_bench listeners on the host (5950-5999, 6400-6600) before, during or after: $(grep -c omt_bench "$OUT/host-listeners.txt")"
