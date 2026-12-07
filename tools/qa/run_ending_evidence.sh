#!/usr/bin/env bash
# 结局可达性证据链：阈值审计 → 可达性枚举 → 十条真实路线。
#
# 一次运行同时产出：
#   ENDING_THRESHOLDS_OK
#   ENDING_REACHABILITY_OK
#   ENDING_ROUTES_OK (10/10)
#
# Usage:
#   bash tools/qa/run_ending_evidence.sh [-o evidence.log]
#
# 任何一步失败都会保留日志并以非零码退出；不会用 grep 掩盖失败。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

LOG="docs/quality/evidence/ending_evidence_$(date +%Y-%m-%d).log"
if [ "${1:-}" = "-o" ] && [ -n "${2:-}" ]; then
  LOG="$2"
fi
mkdir -p "$(dirname "$LOG")"

PY="${PYTHON:-py -3}"
run() {
  echo "=== $* ===" | tee -a "$LOG"
  set +e
  "${@}" 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  set -e
  return "$code"
}

: > "$LOG"
run $PY tools/port/audit_ending_thresholds.py
run $PY tools/port/ending_reachability.py
run bash tools/qa/run_ending_routes.sh

for token in ENDING_THRESHOLDS_OK ENDING_REACHABILITY_OK "ENDING_ROUTES_OK (10/10)"; do
  if ! grep -Fq "$token" "$LOG"; then
    echo "FAIL: missing '$token' in $LOG" >&2
    exit 1
  fi
done
echo "ENDING_EVIDENCE_OK ($LOG)" | tee -a "$LOG"
