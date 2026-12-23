#!/usr/bin/env bash
# Runs every API research bench and writes results/*.txt. Needs: Rust, protoc (PROTOC), Dart SDK on PATH,
# and the library export at /scratch/work/pp-tools/library.json (real lyrics: keep it local).
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-/scratch/work/cargo-target/api-research}
export PROTOC=${PROTOC:-/scratch/work/protoc/bin/protoc}
export PUB_CACHE=${PUB_CACHE:-/scratch/work/pub-cache}
D=/scratch/work/api-research-data
mkdir -p results "$D"
(cd bench && cargo build --release -q)
B=$CARGO_TARGET_DIR/release
(cd dart && dart pub get >/dev/null && dart compile exe bin/decode.dart -o $D/decode >/dev/null \
  && dart compile exe bin/client.dart -o $D/dart-grpc-client >/dev/null && dart compile exe bin/yjs_interop.dart -o $D/yjs_interop >/dev/null)
(cd dart_transport && dart pub get --offline >/dev/null && dart compile exe bin/transport_client.dart -o $D/dart-client >/dev/null)

$B/codec | tee results/codec.txt
$B/sync | tee results/sync.txt
$D/decode | tee results/dart-decode-aot.txt
$D/yjs_interop | tee results/yjs-interop.txt

T=$B/transport
H='| transport | client | test | RTT p50 | RTT p99 | RTT p99.9 | core CPU | client CPU | one-way p50 / p99 |'
{ echo "$H"; echo '|---|---|---|---|---|---|---|---|---|'
  for k in ws-json ws-msgpack tcp-json uds-json grpc grpc-bidi; do $T run $k rtt 30000; done
  for k in ws-json ws-msgpack tcp-json uds-json grpc; do $T run $k stream 1000 10; done
  for k in ws-json uds-json grpc; do $T run $k stream 30 10; done
  for k in ws-json tcp-json uds-json; do
    for t in "rtt 20000" "stream 1000 10" "stream 30 10"; do $T run $k $t --client $D/dart-client; done
  done
  for t in "grpc rtt 20000" "grpc-bidi rtt 20000" "grpc stream 1000 10" "grpc stream 30 10"; do $T run $t --client $D/dart-grpc-client; done
} | tee results/transport.txt
