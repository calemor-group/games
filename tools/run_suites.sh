#!/usr/bin/env bash
# The shared test runner for every game (M-015). A test run passes ONLY when every suite passes; no more
# false PASS from a SCRIPT ERROR that the suite survived, or from a hang.
#   tools/run_suites.sh <suites file> [only-these-names...]      (from the game's repo root, or give its path)
# The suites file (each game: qa/suites.txt), one suite per line, fields split by " | ":
#   name | timeout seconds | PASS pattern (grep -E, must appear in the log) | command (bash, run from the repo root)
# plus optional "setup: <bash>" lines, run once first in the same shell; the variables they set are exported to
# every command (e.g.  setup: source util/lib/common.sh  ). Blank lines and lines starting with # are skipped.
# A suite FAILS when: its command exits non-zero (124/137 = it hung and was stopped at the timeout), its log has
# "SCRIPT ERROR", "Parse Error" or a line starting with the word FAIL ("FAIL x", "FAIL:"; not "FAILS: []"), or its PASS pattern is missing from the log.
# Logs: $RUN_SUITES_LOGS (default build/test_logs/). Last line: "ALL PASS (n suites)" (exit 0) or
# "TESTS FAILED: a, b" (exit 1). Self-test: tools/run_suites_selftest.sh.
# Plain engine "ERROR:" lines (e.g. "ERROR: Error calling deferred method"): RUN_SUITES_ERRORS=report (default:
# counted and shown, not failing), fail (a suite with any fails) or off. A suite line may end in " | errors=fail"
# (or report/off) to set its own. Known engine noise is skipped: grep -E patterns, one per line, in
# tools/error_allow.txt (every game) and <suites dir>/error_allow.txt (this game).
set -uo pipefail
LIST="${1:-}"; [ -n "$LIST" ] && [ -f "$LIST" ] || { sed -n 2,17p "$0"; exit 2; }
shift; ONLY=" $* "
LIST="$(cd "$(dirname "$LIST")" && pwd)/$(basename "$LIST")"
ROOT="$(git -C "$(dirname "$LIST")" rev-parse --show-toplevel 2>/dev/null)" || ROOT="$(cd "$(dirname "$LIST")/.." && pwd)"
LOGS="${RUN_SUITES_LOGS:-$ROOT/build/test_logs}"; mkdir -p "$LOGS"
TO="$(command -v timeout || command -v gtimeout || true)"
[ -n "$TO" ] || { echo "TESTS FAILED: no timeout command (brew install coreutils)"; exit 1; }
cd "$ROOT"
ERRMODE="${RUN_SUITES_ERRORS:-report}"
ALLOW="$(mktemp)"; trap 'rm -f "$ALLOW"' EXIT
cat "$(dirname "$0")/error_allow.txt" "$(dirname "$LIST")/error_allow.txt" 2>/dev/null | grep -v -E '^\s*(#|$)' > "$ALLOW" || true

# setup lines, with every variable they set exported to the suites
set -a
while IFS= read -r line; do
  case "$line" in setup:*) eval "${line#setup:}" || { echo "TESTS FAILED: setup: ${line#setup:}"; exit 1; } ;; esac
done < "$LIST"
set +a

n=0; failed=()
while IFS= read -r line; do
  case "$line" in ''|'#'*|setup:*) continue ;; esac
  emode="$ERRMODE"
  if [[ "$line" =~ \|[[:space:]]*errors=(fail|report|off)[[:space:]]*$ ]]; then
    emode="${BASH_REMATCH[1]}"; line="${line%|*}"
  fi
  IFS='|' read -r name secs pass cmd <<< "$line"
  name="$(echo "$name" | xargs)"; secs="$(echo "$secs" | xargs)"; pass="$(echo "$pass" | sed 's/^ *//;s/ *$//')"
  cmd="$(echo "$cmd" | sed 's/^ *//')"
  [ -n "$name" ] && [ -n "$cmd" ] && [[ "$secs" =~ ^[0-9]+$ ]] || { echo "FAIL suites file line: $line"; failed+=("bad line"); continue; }
  [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $name "* ]] || continue
  n=$((n + 1)); log="$LOGS/$name.log"
  start=$(date +%s)
  "$TO" --kill-after=10 "$secs" bash -c "$cmd" > "$log" 2>&1 < /dev/null
  code=$?
  why=""
  [ $code -eq 124 ] || [ $code -eq 137 ] && why="hung: stopped after ${secs}s"
  [ -z "$why" ] && [ $code -ne 0 ] && why="exit code $code"
  bad="$(grep -m 3 -E "SCRIPT ERROR|Parse Error|^[[:space:]]*FAIL([[:space:]]|:|$)" "$log" | cut -c1-160)"
  [ -z "$why" ] && [ -n "$bad" ] && why="$(echo "$bad" | head -1)"
  [ -z "$why" ] && [ -n "$pass" ] && ! grep -q -E "$pass" "$log" && why="no PASS line ($pass)"
  errs=""; nerr=0
  if [ "$emode" != off ]; then
    errs="$(grep -E "^[[:space:]]*ERROR:" "$log" | { if [ -s "$ALLOW" ]; then grep -v -E -f "$ALLOW"; else cat; fi; } || true)"
    [ -n "$errs" ] && nerr=$(echo "$errs" | wc -l | tr -d ' ')
    [ -z "$why" ] && [ "$emode" = fail ] && [ "$nerr" -gt 0 ] && why="$nerr plain ERROR line(s): $(echo "$errs" | head -1 | cut -c1-140)"
  fi
  if [ -n "$why" ]; then
    echo "FAIL $name ($(( $(date +%s) - start ))s): $why   [log: $log]"
    [ -n "$bad" ] && echo "$bad" | sed 's/^/     /'
    failed+=("$name")
  else
    echo "ok   $name ($(( $(date +%s) - start ))s)"
  fi
  if [ "$nerr" -gt 0 ] && [ "$emode" = report ]; then
    echo "note $name: $nerr plain ERROR line(s) (RUN_SUITES_ERRORS=fail will fail them); kinds:"
    echo "$errs" | sed -E 's/[0-9]+/N/g' | cut -c1-120 | sort | uniq -c | sort -rn | head -5 | sed 's/^/     /'
  fi
done < "$LIST"

if [ ${#failed[@]} -eq 0 ] && [ $n -gt 0 ]; then
  echo "ALL PASS ($n suites)"; exit 0
fi
[ $n -eq 0 ] && failed+=("no suites ran")
echo "TESTS FAILED: $(IFS=,; echo "${failed[*]}" | sed 's/,/, /g')"; exit 1
