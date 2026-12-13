#!/bin/bash
# Publish a web build to the shared Calemor games site: https://games.calemor.co.uk/<slug>/
#   publish.sh <slug> <build_dir> "<Title>" ["one-line note: what changed / what to test"]
# - <slug>: lowercase a-z 0-9 -, one folder per game or variant (e.g. tilt, snowball-army). Only that folder changes.
# - <build_dir>: a folder holding index.html (e.g. a Godot web export).
# The ?v= link and meta.json commit come from the build: COMMIT=<sha> publish.sh ..., or <build_dir>/version.txt.
# Before publishing it runs tools/smoke.sh: a build that does not start is refused.
# Safe to run from several sessions at once: it retries on a push race and rebuilds games.json from */meta.json.
# Get it anywhere:  gh api repos/calemor-group/games/contents/tools/publish.sh -q .content | base64 -d > /tmp/publish.sh
set -euo pipefail
SLUG="${1:-}"; SRC="${2:-}"; TITLE="${3:-}"; NOTE="${4:-}"
[[ "$SLUG" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { sed -n 2,8p "$0" | sed 's/^# \{0,1\}//'; exit 1; }
case "$SLUG" in tools|qa) echo "'$SLUG' is reserved"; exit 1;; esac
[ -f "$SRC/index.html" ] || { echo "No index.html in '$SRC'"; exit 1; }
SRC="$(cd "$SRC" && pwd)"; TITLE="${TITLE:-$SLUG}"
# Smoke test first (M-014): the build must start in headless Chrome with no script errors, or nothing is published.
SMOKE_SH="$(dirname "$0")/smoke.sh"
[ -f "$SMOKE_SH" ] || { SMOKE_SH="$(mktemp)"; gh api repos/calemor-group/games/contents/tools/smoke.sh -q .content | base64 -d > "$SMOKE_SH"; }
bash "$SMOKE_SH" "$SRC" || { echo "NOT PUBLISHED: the web build did not start (see above). Fix it, or SMOKE=0 to skip in an emergency."; exit 1; }
REPO=calemor-group/games
CACHE="${GAMES_CACHE:-$HOME/.cache/calemor-games}"
if [ ! -d "$CACHE/.git" ]; then   # sparse clone: root files, every meta.json, and only this game's folder
  rm -rf "$CACHE"; gh repo clone "$REPO" "$CACHE" -- -q --depth 1 --filter=blob:none --no-checkout
fi
cd "$CACHE"
git sparse-checkout set --no-cone '/*' '!/*/' '/*/meta.json' "/$SLUG/" >/dev/null
# The commit the BUILD was made from, so ?v= and meta.json match the build: COMMIT=<sha> if given, else the first
# word of <build_dir>/version.txt, else git HEAD (of the build dir, then of the folder publish.sh was run from).
SRC_COMMIT="${COMMIT:-}"
[ -n "$SRC_COMMIT" ] || { [ -f "$SRC/version.txt" ] && SRC_COMMIT="$(awk 'NR==1{print $1}' "$SRC/version.txt")"; } || true
[ -n "$SRC_COMMIT" ] || SRC_COMMIT="$(git -C "$SRC" rev-parse --short HEAD 2>/dev/null || true)"
[ -n "$SRC_COMMIT" ] || SRC_COMMIT="$(cd "$OLDPWD" && git rev-parse --short HEAD 2>/dev/null || echo '-')"
HEAD_NOW="$(cd "$OLDPWD" && git rev-parse --short HEAD 2>/dev/null || true)"
[ -z "$HEAD_NOW" ] || [ "$HEAD_NOW" = "$SRC_COMMIT" ] || echo "Note: publishing build $SRC_COMMIT (from the build); this folder's HEAD is $HEAD_NOW."
for try in 1 2 3 4 5 6; do
  git fetch -q --depth 1 origin main && git reset -q --hard origin/main
  rm -rf "$SLUG" && mkdir -p "$SLUG" && cp -R "$SRC/." "$SLUG/" && rm -rf "$SLUG/.git"
  python3 - "$SLUG" "$TITLE" "$NOTE" "$SRC_COMMIT" <<'PY'
import json, sys, glob, os, datetime
slug, title, note, commit = sys.argv[1:5]
meta = {"slug": slug, "title": title, "note": note, "commit": commit,
        "published": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ")}
json.dump(meta, open(f"{slug}/meta.json", "w"), ensure_ascii=False, indent=1)
games = []
for p in sorted(glob.glob("*/meta.json")):
    try: games.append(json.load(open(p)))
    except Exception: pass
games.sort(key=lambda g: g.get("published", ""), reverse=True)
json.dump({"games": games}, open("games.json", "w"), ensure_ascii=False, indent=1)
PY
  git add -A -- "$SLUG" games.json
  git -c user.name="Calemor build" -c user.email="simonyaus@users.noreply.github.com" \
    commit -qm "$TITLE ($SLUG) $SRC_COMMIT" || { echo "No changes."; exit 0; }
  if git push -q origin HEAD:main 2>/dev/null; then
    echo "Published: https://games.calemor.co.uk/$SLUG/  (live in ~1 min)"; echo "Test this build (skips the browser cache): https://games.calemor.co.uk/$SLUG/?v=$SRC_COMMIT"; exit 0
  fi
  echo "Push race, retrying ($try)..."; sleep $((RANDOM % 5 + 2))
done
echo "Gave up after 6 tries"; exit 1
