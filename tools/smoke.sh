#!/bin/bash
# Web smoke test (build rule M-014, 2026-12-13): open a web build in headless Chrome BEFORE it is published,
# and refuse it if the game does not start. publish.sh runs this for you; you can also run it alone:
#   smoke.sh <build_dir>
# It serves the folder on 127.0.0.1 (a secure context, as Godot needs), keeps the page open, and reads the
# browser console (a headless screenshot can't see a Godot canvas, so the console is the check):
#   FAIL  any script error (SCRIPT ERROR, Parse Error, "Identifier ... not declared", Failed to load ...),
#         or the engine never started.
#   PASS  the game printed its READY line, e.g. print("DIMSUM READY") once its first screen is up
#         (any console line ending in " READY" counts).
#   WARN  engine started, no errors, but no READY line yet: published anyway for now; please add the line.
# Based on puzzle-protos util/web_smoke.sh. Skip in an emergency with SMOKE=0.
DIR="${1:-}"
[ -f "$DIR/index.html" ] || { echo "smoke: no index.html in '$DIR'"; exit 2; }
[ "${SMOKE:-1}" = "0" ] && { echo "SMOKE SKIPPED (SMOKE=0)"; exit 0; }
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
[ -x "$CHROME" ] || { echo "SMOKE SKIPPED: Chrome not found at $CHROME"; exit 0; }
WAIT="${SMOKE_WAIT:-40}"
PORT=$((20000 + RANDOM % 20000))
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$DIR" >/dev/null 2>&1 &
SRV=$!
PROFILE=$(mktemp -d)
CH=""
trap '[ -n "$CH" ] && kill $CH 2>/dev/null; kill $SRV 2>/dev/null; wait 2>/dev/null; rm -rf "$PROFILE"' EXIT
sleep 1
"$CHROME" --headless=new --user-data-dir="$PROFILE" --no-first-run --enable-logging=stderr --v=0 \
  --ignore-gpu-blocklist --enable-unsafe-swiftshader --use-angle=swiftshader --window-size=390,844 \
  --remote-debugging-port=0 "http://127.0.0.1:$PORT/index.html" 2> "$PROFILE/log.txt" &
CH=$!
ERRS='SCRIPT ERROR|Parse Error|USER ERROR|Identifier .* not declared|Failed to load|Unable to (load|open)|Couldn.t load project data'
for i in $(seq 1 "$WAIT"); do
  sleep 1
  grep -qE " READY\b|$ERRS" "$PROFILE/log.txt" && { sleep 1; break; }
done
kill $CH 2>/dev/null; wait $CH 2>/dev/null; CH=""
LOG=$(grep "CONSOLE" "$PROFILE/log.txt" | sed -E 's/^.*CONSOLE[(:][0-9]+\)?\] //')
ERR=$(echo "$LOG" | grep -E "$ERRS" | head -6)
if [ -n "$ERR" ]; then
  echo "SMOKE FAIL: script errors in the browser console"; echo "$ERR"; exit 1
elif echo "$LOG" | grep -qE " READY\b"; then
  echo "SMOKE OK: $(echo "$LOG" | grep -oE '[A-Z0-9_-]+ READY' | head -1), no script errors"
elif echo "$LOG" | grep -q "Godot Engine"; then
  echo "SMOKE WARN: engine started with no errors, but the game printed no READY line in ${WAIT}s."
  echo "  Add print(\"<GAME> READY\") when the first screen is up, so a blank screen can be told from a slow one."
else
  echo "SMOKE FAIL: the engine never started (blank page?)"; echo "$LOG" | tail -6; exit 1
fi
