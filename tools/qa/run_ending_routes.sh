#!/usr/bin/env bash
# Run the ten real-controller ending routes with isolated APPDATA dirs.
#
# Each route starts from the title screen's "开始游戏" (new record), plays the
# real OP/prologue/Day1-Day14 DayFlow/VN/minigames, and asserts the expected
# ending id/title.  The probe chooses the route only through real UI options.
#
# Usage:
#   bash tools/qa/run_ending_routes.sh
#   GODOT=/path/to/Godot bash tools/qa/run_ending_routes.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-./local/dl/Godot_v4.7.2-stable_win64_console.exe}"
BASE=".tmp/ending_routes"

if [ ! -x "$GODOT" ] && [ ! -f "$GODOT" ]; then
  echo "Godot executable not found: $GODOT" >&2
  exit 1
fi

# name|expected ending|extra env|expected checks
ROUTES=(
  "end7|166_end7|CASE_STAT=total CASE_TRAIN=balanced CASE_TRAIN_TARGET=10|174"
  "end9|168_end9|CASE_STAT=intelligence CASE_CAP=5 CASE_FINAL=0 CASE_TRAIN=rest|179"
  "end5|164_end5|CASE_STAT=min CASE_FLOW=middle CASE_FINAL=1 CASE_TRAIN=balanced CASE_TRAIN_TARGET=10|176"
  "end6|165_end6|CASE_STAT=total CASE_FLOW=middle CASE_FLOW_DAY7_EVENT044=1 CASE_FLOW_DAY7_EVENT068=1 CASE_FLOW_FIRST_DAY=13 CASE_FLOW_LAST_DAY=13 CASE_FINAL=1 CASE_TRAIN=rest|181"
  "end8|167_end8|CASE_STAT=intelligence CASE_CAP=5 CASE_FINAL=1 CASE_TRAIN=rest|179"
  "end10|169_end10|CASE_MIN=affection CASE_FINAL=0 CASE_TRAIN=rest|179"
  "end1|160_end1|CASE_TRAIN=balanced CASE_TRAIN_TARGET=19 CASE_MIN=affection CASE_FINAL=1|174"
  "end2|161_end2|CASE_TRAIN=balanced CASE_TRAIN_TARGET=20 CASE_TRAIN_FOCUS=intelligence CASE_MIN=affection CASE_FINAL=1|174"
  "end3|162_end3|CASE_TRAIN=balanced CASE_TRAIN_TARGET=20 CASE_TRAIN_FOCUS=affection CASE_MIN=affection CASE_FINAL=1|174"
  "end4|163_end4|CASE_TRAIN=balanced CASE_TRAIN_TARGET=18 CASE_TRAIN_FOCUS=trust CASE_FLAG18=1 CASE_FINAL=1|170"
)

mkdir -p "$BASE"
failures=0

for spec in "${ROUTES[@]}"; do
  IFS='|' read -r name ending extra expected_checks <<< "$spec"
  appdir="$BASE/$name"
  log="$BASE/$name.log"
  rm -rf "$appdir"
  mkdir -p "$appdir"
  if command -v cygpath >/dev/null 2>&1; then
    # Godot resolves a relative APPDATA against the project directory (--path),
    # so it must be absolute or the supposedly isolated save dirs leak into
    # port/.tmp and a later route resumes an old auto save.
    appdata="$(cygpath -w "$ROOT/$appdir")"
  else
    appdata="$ROOT/$appdir"
  fi

  echo "=== $name ($ending) ==="
  read -r -a extra_env <<< "$extra" || true
  set +e
  env APPDATA="$appdata" EXPECT_ENDING="$ending" "${extra_env[@]}" \
    timeout 600 "$GODOT" --headless --fixed-fps 60 --path port \
    --script res://verify/full_route_probe.gd >"$log" 2>&1
  code=$?
  set -e

  if [ "$code" -ne 0 ]; then
    echo "FAIL $name: exit=$code (log: $log)" >&2
    tail -n 20 "$log" >&2
    failures=$((failures + 1))
    continue
  fi

  missing=0
  for pattern in "FULL_ROUTE_OK" "checks=$expected_checks failures=0" "$ending"; do
    if ! grep -Fq "$pattern" "$log"; then
      echo "FAIL $name: missing '$pattern' (log: $log)" >&2
      missing=1
    fi
  done
  if [ "$missing" -ne 0 ]; then
    failures=$((failures + 1))
    continue
  fi

  resume_log="$BASE/$name-resume.log"
  if ! env APPDATA="$appdata" EXPECT_ENDING="$ending" timeout 120 "$GODOT" \
      --headless --fixed-fps 60 --path port --script res://verify/full_route_probe.gd \
      -- --resume-ending >"$resume_log" 2>&1 || ! grep -Fq "FULL_ROUTE_OK" "$resume_log"; then
    echo "FAIL $name: cold resume (log: $resume_log)" >&2
    failures=$((failures + 1))
    continue
  fi
  echo "OK   $name: checks=$expected_checks ending=$ending log=$log"
done

if [ "$failures" -ne 0 ]; then
  echo "ENDING_ROUTES_FAILED ($failures route(s))" >&2
  exit 1
fi

echo "ENDING_ROUTES_OK (10/10)"
