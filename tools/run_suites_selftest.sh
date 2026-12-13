#!/usr/bin/env bash
# Checks tools/run_suites.sh itself: a clean list passes; a SCRIPT ERROR (even with PASS printed after it), a hang,
# a FAIL line, a missing PASS line and a non-zero exit each fail the run and are named. Prints SELFTEST OK / FAILED.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/repo/qa"; cd "$T/repo" && git init -q .
export RUN_SUITES_LOGS="$T/logs"
bad=0
check() { if eval "$2"; then echo "ok   $1"; else echo "BAD  $1"; bad=1; fi; }

cat > qa/suites.txt <<'EOF'
# a clean list
setup: GREETING=hello
good | 10 | ^PASS | echo "$GREETING"; echo PASS
also_good | 10 | all fine | echo "all fine"
EOF
out="$("$HERE/run_suites.sh" qa/suites.txt)"; code=$?
check "clean list: exit 0" "[ $code -eq 0 ]"
check "clean list: ALL PASS (2 suites)" "echo \"\$out\" | tail -1 | grep -qx 'ALL PASS (2 suites)'"
check "setup variable reaches the suite" "grep -q hello '$T/logs/good.log'"

cat > qa/suites.txt <<'EOF'
good | 10 | ^PASS | echo PASS
script_error | 10 | ^PASS | echo "SCRIPT ERROR: Invalid call. Nonexistent function 'x'"; echo PASS
hang | 2 | ^PASS | sleep 60; echo PASS
fail_line | 10 | ^PASS | echo "FAIL something broke"; echo PASS
no_pass | 10 | ^PASS | echo "finished"
exit_code | 10 | ^PASS | echo PASS; exit 3
EOF
start=$(date +%s)
out="$("$HERE/run_suites.sh" qa/suites.txt)"; code=$?
took=$(( $(date +%s) - start ))
last="$(echo "$out" | tail -1)"
check "broken list: exit 1" "[ $code -eq 1 ]"
check "the hang is stopped at its timeout (took ${took}s)" "[ $took -lt 20 ]"
for s in script_error hang fail_line no_pass exit_code; do
  check "names $s" "echo \"\$last\" | grep -q '$s'"
done
check "good suite not named" "! echo \"\$last\" | grep -qw 'good'"
check "last line starts TESTS FAILED" "echo \"\$last\" | grep -q '^TESTS FAILED: '"
check "the hang says hung" "echo \"\$out\" | grep -q 'FAIL hang.*hung'"

out="$("$HERE/run_suites.sh" qa/suites.txt good)"; code=$?
check "only 'good' chosen: ALL PASS (1 suites)" "[ $code -eq 0 ] && echo \"\$out\" | tail -1 | grep -qx 'ALL PASS (1 suites)'"

printf 'setup: false\ngood | 10 | ^PASS | echo PASS\n' > qa/suites.txt
"$HERE/run_suites.sh" qa/suites.txt > /dev/null; code=$?
check "a failing setup line fails the run" "[ $code -eq 1 ]"

[ $bad -eq 0 ] && echo "SELFTEST OK" || { echo "SELFTEST FAILED"; exit 1; }
