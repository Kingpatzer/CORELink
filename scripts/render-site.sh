#!/usr/bin/env bash
# Render the site into a gh-pages checkout: every site/*.html (index.html is the guide, download.html the
# downloads), style.css and channels.json.
#
#   scripts/render-site.sh <gh-pages dir> <pages url>
#
# Reads <dir>/latest/{VERSION,DATE,NOTES.md} and <dir>/rc/{VERSION,DATE,NOTES.md}. NOTES.md is the markdown
# changelog section the release wrote; it is converted to minimal escaped HTML and inserted into
# the pages by plain-text substitution, so & < > and newlines in commit messages are safe (#27).
# Called by scripts/release.sh; tests/site-render.sh runs it on a fixture.
set -euo pipefail
cd "$(dirname "$0")/.."
WT="${1:?gh-pages dir}"; PAGES_URL="${2:?pages url}"
command -v perl >/dev/null || { echo "perl is required to render the site"; exit 2; }

notes_html() {  # stdin markdown (changelog section) -> minimal HTML, escaped
  sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
      -E -e 's/\[([^]]+)\]\(([^)]+)\)/<a href="\2">\1<\/a>/g' -e 's/\*\*([^*]+)\*\*/<strong>\1<\/strong>/g' \
  | awk '
    function closelist() { if (inlist) { print "</ul>"; inlist = 0 } }
    /^### / { closelist(); sub(/^### /, ""); print "<h3>" $0 "</h3>"; next }
    /^## /  { closelist(); sub(/^## /, ""); print "<h3>" $0 "</h3>"; next }
    /^[*-] / { if (!inlist) { print "<ul>"; inlist = 1 } sub(/^[*-] /, ""); print "<li>" $0 "</li>"; next }
    /^Direct download/ { closelist(); next }
    /^[[:space:]]*$/ { closelist(); next }
    { closelist(); print "<p>" $0 "</p>" }
    END { closelist() }'
}
read_or() { if [ -f "$1" ]; then cat "$1"; else echo "$2"; fi; }

STABLE_VERSION=$(read_or "$WT/latest/VERSION" "none yet")
RC_VERSION=$(read_or "$WT/rc/VERSION" "none")
STABLE_DATE=$(read_or "$WT/latest/DATE" "-")
RC_DATE=$(read_or "$WT/rc/DATE" "-")
RC_CLASS=""
# The candidate card is shown only while the candidate is ahead of stable: rc/VERSION 0.3.0-rc2 (0.3.0 before
# #19) is hidden once stable is 0.3.0, and stays hidden when a hotfix makes stable 0.3.1.
rc_ahead() {
  local base=${RC_VERSION%-rc*}
  [ "$RC_VERSION" != none ] || return 1
  [ -f "$WT/latest/VERSION" ] || return 0
  [ "$base" != "$STABLE_VERSION" ] && [ "$(printf '%s\n%s\n' "$base" "$STABLE_VERSION" | sort -V | tail -1)" = "$base" ]
}
if rc_ahead; then RC_CLASS="show"; fi
STABLE_NOTES=""; if [ -f "$WT/latest/NOTES.md" ]; then STABLE_NOTES=$(notes_html < "$WT/latest/NOTES.md"); fi
RC_NOTES="";     if [ -f "$WT/rc/NOTES.md" ];     then RC_NOTES=$(notes_html < "$WT/rc/NOTES.md"); fi
UPDATED=$(date -u +'%Y-%m-%d %H:%M UTC')
CURSEFORGE_URL="https://www.curseforge.com/wow/addons/core-link"
STABLE_LABEL=""; if [ -f "$WT/latest/VERSION" ]; then STABLE_LABEL=" &middot; version $STABLE_VERSION"; fi
export STABLE_VERSION RC_VERSION STABLE_DATE RC_DATE RC_CLASS STABLE_NOTES RC_NOTES UPDATED PAGES_URL CURSEFORGE_URL STABLE_LABEL

# {{NAME}} -> the environment variable of that name, inserted literally (no pattern or & semantics).
# A page no longer in site/ is removed from the site; every other file in site/ (style, images) is copied as it is.
for page in "$WT"/*.html; do [ -e "$page" ] && [ ! -e "site/$(basename "$page")" ] && rm "$page"; done
for file in site/*; do
  case "$file" in
    *.html) perl -pe 's/\{\{([A-Z_]+)\}\}/exists $ENV{$1} ? $ENV{$1} : "{{$1}}"/ge' "$file" > "$WT/$(basename "$file")" ;;
    *) cp "$file" "$WT/" ;;
  esac
done
printf '{"stable":"%s","rc":"%s","updated":"%s"}\n' "$STABLE_VERSION" "$RC_VERSION" "$(date -u +%FT%TZ)" > "$WT/channels.json"
