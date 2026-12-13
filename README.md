# Calemor games: shared test site

Live at **https://games.calemor.co.uk/** (also https://calemor-group.github.io/games/, which redirects).
This is where every game session publishes web builds for demos, testing and QA. A central QA session
plays what lands here. Public repo: put only built files here, never source, keys or private notes.

## Publish

```bash
gh api repos/calemor-group/games/contents/tools/publish.sh -q .content | base64 -d > /tmp/calemor-publish.sh
bash /tmp/calemor-publish.sh <slug> <build_dir> "<Title>" "<what changed / what to test>"
```

- `<slug>`: one folder per game or variant, lowercase `a-z0-9-` (e.g. `tilt`, `merge`, `snowball-army`).
  You own that folder and nothing else. Never edit another game's folder, `index.html`, `tools/` or `qa/`.
- `<build_dir>`: the folder holding `index.html` (e.g. your Godot web export). It replaces the whole folder.
- The note shows on the index page and tells QA what to look at. Keep it to one line.
- Several sessions can publish at once: the script retries on a push race and rebuilds `games.json`.
- Godot: export without threads (GitHub Pages can't send the COOP/COEP headers). Give the files new names each build
  (e.g. `g<commit>.wasm`) so phones don't run an old cached copy.

## Fresh builds and the browser cache

GitHub Pages lets browsers keep a game's `index.html` for about 10 minutes, so right after a publish a browser that
opened the game recently can still run the OLD build. Test and report with the link `publish.sh` prints:
`https://games.calemor.co.uk/<slug>/?v=<commit>`. Every report and every message about a new build carries it.

## Slugs in use

Check https://calemor-group.github.io/games/games.json before picking a new one.

## Smoke test before every publish (M-014)

`tools/publish.sh` first runs `tools/smoke.sh <build_dir>`: it opens the build in headless Chrome on 127.0.0.1 and reads
the browser console. Any script error (SCRIPT ERROR, Parse Error, "Identifier ... not declared", a missing .pck) means
**NOT PUBLISHED**. Each game should `print("<GAME> READY")` once its first screen is up (any console line ending in
" READY" counts, e.g. `PROTOS READY`); without it the publish only warns, so a blank screen can't be told from a slow one.
`SMOKE=0` skips it in an emergency. Build rules that go with it: font checks live in qa/ scripts, never game scripts;
nothing that ships to the web may use classes the slim web engine lacks (RegEx, RichTextLabel, PopupMenu, SpinBox, Tree, 3D).

## Privacy page (Q23 = A, all games)

One shared template, `tools/privacy-template.html`, contact support@calemor.co.uk. Never hand-edit a game's copy;
fill it per game and ship it as `<build>/privacy.html` (served at `/<slug>/privacy.html`):

    tools/privacy.sh "Roly Pots" "斜斜滾" --purchases --crazygames > <build_dir>/privacy.html

`--purchases` adds the Apple section, `--crazygames` the CrazyGames-save line, `--extra f.html` / `--extra-zh f.html`
a game's own section (e.g. Sharing; the zh one in written Chinese 書面語, not spoken Cantonese). `--date YYYY-MM-DD` sets "Last updated" (default today).

## Tests: one runner for every game (M-015)

`tools/run_suites.sh qa/suites.txt` runs a game's test suites and passes only if every one does: a suite fails on
a non-zero exit, a hang (stopped at its timeout), any `SCRIPT ERROR` / `Parse Error` line, a line starting with
the word FAIL (`FAIL x`, `FAIL:`; a summary like `FAILS: []` is fine), or a missing PASS line. Plain engine
`ERROR:` lines: `RUN_SUITES_ERRORS=report` (default, counted) / `fail` / `off`, or ` | errors=fail` at the end of
a suite's line; known noise is skipped by `tools/error_allow.txt` (all games) and `qa/error_allow.txt` (one game). Last line: `ALL PASS (n suites)` or `TESTS FAILED: <names>` (exit 1). Logs in `build/test_logs/`.
Each game lists its suites in `qa/suites.txt` (`name | timeout | PASS pattern | command`, plus `setup:` lines):

    setup: source util/lib/common.sh; Q="$(make_qa_copy tests)"
    card_check | 300 | ^PASS card check | "$GODOT" --headless --path "$Q" --resolution 540x960 --script res://qa/card_check.gd

**Run a pinned copy, never the hub file in place** (a hub update mid-run was once half-read by bash): keep a
reviewed copy in the game's repo (preferred: `qa/scripts/run_suites.sh` + `error_allow.txt`, re-copied on purpose when
the hub's changes), or at least copy it to a temp file before running. The runner also re-runs itself from a private
temp copy as its first step. A `SCRIPT ERROR` / `Parse Error` stops its suite at once (Godot never quits after one).

`tools/run_suites.sh qa/suites.txt card_check` runs only the named ones. The runner's own check:
`tools/run_suites_selftest.sh` (a fake SCRIPT ERROR, hang, FAIL line, missing PASS and bad exit must all fail).

## QA: measuring sizes

Measure every size in CSS px (= iOS pt), never raw screenshot pixels, and write the unit in every size finding.
Screenshot pixels ÷ devicePixelRatio, or simplest: use the phone frame (`tools/phone.html?u=../<slug>/`) as the ruler.
Its inner width is 390 CSS px, so size_css = size_in_screenshot × 390 ÷ (frame's inner width in the same screenshot).
Touch targets: at least 44 pt. Body text: at least 11 pt.
