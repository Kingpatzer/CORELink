#!/usr/bin/env bash
# Render the download page from a fixture whose notes contain & < > and several lines (#27) and check the page.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/latest" "$T/rc"
echo 1.2.3 > "$T/latest/VERSION"; echo 2026-01-01 > "$T/latest/DATE"
printf '%s\n' '## [1.2.3](https://x/compare/v1.2.2...v1.2.3) (2026-01-01)' '' '### Bug Fixes' '' \
  '* **setup:** /cl setup <channel> & password ([abc1234](https://x/commit/abc))' '' \
  'Direct download (stable): https://example.test/CORELink/latest/CORELink.zip' > "$T/latest/NOTES.md"
echo 1.3.0 > "$T/rc/VERSION"; echo 2026-02-02 > "$T/rc/DATE"
printf '%s\n' '## 1.3.0-rc1 (2026-02-02)' '' '### Features' '' '* line one' '* line "two" with $dollar and \backslash' > "$T/rc/NOTES.md"
bash scripts/render-site.sh "$T" https://example.test/CORELink
fail=0
has()  { if grep -qF -- "$2" "$T/download.html"; then echo "PASS site: $1"; else echo "FAIL site: $1"; fail=1; fi; }
lacks() { if grep -qF -- "$2" "$T/download.html"; then echo "FAIL site: $1"; fail=1; else echo "PASS site: $1"; fi; }
has   "entities in a commit subject survive"        "/cl setup &lt;channel&gt; &amp; password"
has   "commit link is rendered"                      '<a href="https://x/commit/abc">abc1234</a>'
has   "scope is bold"                                "<strong>setup:</strong>"
has   "stable version on the page"                   "1.2.3"
has   "rc version on the page"                       "1.3.0"
has   "rc notes keep every line"                     '<li>line "two" with $dollar and \backslash</li>'
has   "pages url substituted"                        "https://example.test/CORELink"
lacks "no template placeholder left"                 "{{"
lacks "download line is not shown as a paragraph"    "<p>Direct download"
if grep -q '"stable":"1.2.3","rc":"1.3.0"' "$T/channels.json"; then echo "PASS site: channels.json"; else echo "FAIL site: channels.json"; fail=1; fi
# Every icon a page uses is drawn in icons.svg.
for id in $(grep -ohE 'icons\.svg#i-[a-z]+' "$T"/*.html | sed 's/.*#//' | sort -u); do
  grep -qF "id=\"$id\"" "$T/icons.svg" 2>/dev/null || { echo "FAIL site: icon $id is not in icons.svg"; fail=1; }
done
for f in logo.jpg favicon.png icons.svg; do [ -f "$T/$f" ] || { echo "FAIL site: $f copied"; fail=1; }; done
[ -f "$T/hero-pattern.svg" ] && echo "PASS site: hero pattern copied" || { echo "FAIL site: hero pattern copied"; fail=1; }
[ -f "$T/style.css" ] && echo "PASS site: style.css copied" || { echo "FAIL site: style.css copied"; fail=1; }
# The candidate card: shown while the candidate is ahead of stable, hidden once its version shipped. A candidate
# says its rc number (0.3.0-rc1, #19); the ones before that said the bare version.
card() {  # card <stable> <rc> <shown|hidden>
  echo "$1" > "$T/latest/VERSION"; echo "$2" > "$T/rc/VERSION"
  bash scripts/render-site.sh "$T" https://example.test/CORELink
  local got=hidden; if grep -qF 'class="card rc show"' "$T/download.html"; then got=shown; fi
  if [ "$got" = "$3" ] && grep -qF "Version $2<" "$T/download.html"; then echo "PASS site: stable $1, rc $2: card $3"
  else echo "FAIL site: stable $1, rc $2: card $got, expected $3"; fail=1; fi
}
card 0.2.0 0.3.0-rc1 shown
card 0.3.0 0.3.0-rc2 hidden
card 0.3.0 0.3.1-rc1 shown
card 0.2.0 0.2.0     hidden
card 0.2.0 0.3.0     shown
card 0.3.1 0.3.0-rc2 hidden      # a hotfix without a candidate went out after 0.3.0
card 0.10.0 0.9.1-rc1 hidden     # compared as versions, not as text
rm "$T/latest/VERSION"; bash scripts/render-site.sh "$T" https://example.test/CORELink
if grep -qF 'class="card rc show"' "$T/download.html"; then echo "PASS site: no stable yet: candidate card shown"
else echo "FAIL site: no stable yet: candidate card shown"; fail=1; fi
# The guide pages: rendered, each links to the others, and between them they name every command in
# docs/COMMANDS.md (a command added there and not here fails this). /cl who is gone since 0.2.1 and only says so.
echo 1.2.3 > "$T/latest/VERSION"; bash scripts/render-site.sh "$T" https://example.test/CORELink
pages="index.html download.html guild-masters.html troubleshooting.html"
for page in $pages; do
  if [ -f "$T/$page" ]; then echo "PASS site: $page rendered"; else echo "FAIL site: $page rendered"; fail=1; continue; fi
  for link in ./ download.html guild-masters.html troubleshooting.html; do
    grep -qF "href=\"$link\"" "$T/$page" || { echo "FAIL site: $page lacks a link to $link"; fail=1; }
  done
  grep -qF "{{" "$T/$page" && { echo "FAIL site: $page has a placeholder left"; fail=1; }
  grep -qF 'href="https://www.curseforge.com/' "$T/$page" || { echo "FAIL site: $page lacks the CurseForge link"; fail=1; }
done
grep -qF "version 1.2.3" "$T/index.html" && echo "PASS site: the guide names the stable version" \
  || { echo "FAIL site: the guide names the stable version"; fail=1; }
# Each command is its words up to the first argument ("/cl mirror read", "/cl nickname clear"), and must be on a
# page as a whole: "/cl off" is not found inside "/cl officer".
missing=0
guide=$(cd "$T" && cat index.html guild-masters.html troubleshooting.html 2>/dev/null)
while IFS= read -r cmd; do
  [ "$cmd" = "/cl who" ] && continue
  if grep -qE "<code>$cmd([ <&]|$)" <<< "$guide"; then :   # no pipe: grep -q stops early, pipefail would fail it
  else echo "FAIL site: no guide page mentions $cmd"; missing=1; fi
done < <(grep -oE '^\| `/cl( [a-z]+)*[ `]' docs/COMMANDS.md | sed -e 's/^| `//' -e 's/[ `]$//' | sort -u)
if [ $missing = 0 ]; then echo "PASS site: the guide pages name every command in docs/COMMANDS.md"; else fail=1; fi
grep -qF 'download page</a>' "$T/troubleshooting.html" && ! grep -qE 'href="\./">download page' "$T"/*.html \
  && echo "PASS site: 'download page' links go to download.html" || { echo "FAIL site: a 'download page' link goes elsewhere"; fail=1; }
# No stable release yet: the guide names no version. A page deleted from site/ leaves the site.
rm "$T/latest/VERSION"; echo stale > "$T/old-page.html"; bash scripts/render-site.sh "$T" https://example.test/CORELink
grep -qF "version" <(grep -F 'class="eyebrow"' "$T/index.html") && { echo "FAIL site: no stable: the guide shows a version"; fail=1; } \
  || echo "PASS site: no stable: the guide shows no version"
[ -e "$T/old-page.html" ] && { echo "FAIL site: a page gone from site/ stays"; fail=1; } || echo "PASS site: a page gone from site/ is removed"
exit $fail
