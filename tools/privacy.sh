#!/usr/bin/env bash
# Fills tools/privacy-template.html (the shared privacy page, Simon Q23 = A) for one game and prints it.
#   tools/privacy.sh "<name EN>" "<name zh>" [--purchases] [--crazygames] [--date YYYY-MM-DD]
#                    [--extra <file.html>] [--extra-zh <file.html>]  > <game build>/privacy.html
#   --purchases   the App Store version sells something (Apple handles it)
#   --crazygames  the game has a CrazyGames build that saves through CrazyGames
#   --extra       a game's own section(s), e.g. <h2>Sharing</h2><p>...</p>, in English; --extra-zh the same in zh
# Example: tools/privacy.sh "Roly Pots" "斜斜滾" --purchases --crazygames > build/web/privacy.html
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
[ $# -ge 2 ] || { sed -n 2,9p "$0"; exit 2; }
exec python3 -I - "$HERE/privacy-template.html" "$@" <<'PY'
import re, sys, datetime
tpl, name, name_zh, *rest = sys.argv[1:]
keep, date, extra, extra_zh = set(), datetime.date.today(), "", ""
i = 0
while i < len(rest):
    a = rest[i]
    if a in ("--purchases", "--crazygames"): keep.add(a[2:])
    elif a == "--date": i += 1; date = datetime.date.fromisoformat(rest[i])
    elif a == "--extra": i += 1; extra = open(rest[i], encoding="utf-8").read().strip()
    elif a == "--extra-zh": i += 1; extra_zh = open(rest[i], encoding="utf-8").read().strip()
    else: sys.exit("privacy.sh: unknown option " + a)
    i += 1
html = open(tpl, encoding="utf-8").read()
html = re.sub(r"<!-- The shared privacy page.*?-->\n", "", html, count=1, flags=re.S)   # the maker notes
def block(m):
    return m.group(2) if m.group(1) in keep else ""
html = re.sub(r"<!--IF (\w+)-->\n(.*?)<!--END \1-->\n", block, html, flags=re.S)
months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
          "November", "December"]
for k, v in {"{{GAME}}": name, "{{GAME_ZH}}": name_zh, "{{DATE}}": f"{date.day} {months[date.month - 1]} {date.year}",
             "{{DATE_ZH}}": f"{date.year}年{date.month}月{date.day}日", "{{EXTRA}}": extra, "{{EXTRA_ZH}}": extra_zh}.items():
    html = html.replace(k, v)
html = re.sub(r"\n\n+", "\n", html)
left = re.findall(r"\{\{\w+\}\}|<!--(?:IF|END) \w+-->", html)
if left: sys.exit("privacy.sh: unfilled " + ", ".join(left))
sys.stdout.write(html)
PY
