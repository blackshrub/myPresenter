#!/usr/bin/env bash
# Read-only checks. Generate bindings separately so stale committed files fail CI.
set -euo pipefail
cd "$(dirname "$0")/.."
pnpm exec openapi-typescript ../../contracts/myplan/openapi.yaml -o src/services/api/contract.ts --check
python3 scripts/contract.py --check
python3 tests/wire_contract.py
python3 tests/check-contract.py --port 0
(
  cd ../..
  cargo run --locked --manifest-path tools/api-codegen/Cargo.toml -- --dart --check
  cd ui
  ../tools/own-network.sh flutter test --no-pub --concurrency=1 --reporter expanded test/operator_contract_test.dart test/myplan_parity_test.dart test/lyric_languages_test.dart
)
pnpm types
if [[ "${1:-}" == --with-browser ]]; then
  # CI already ran all Jest suites and exported the Web app.
  bash scripts/check-booth.sh
else
  pnpm test tests/parity.test.ts
  bash scripts/check-booth.sh --contract-only
fi
