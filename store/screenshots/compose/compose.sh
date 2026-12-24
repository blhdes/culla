#!/bin/bash
# The App Store pictures, from the robot's captures: caption, ground and size,
# for iPhone and iPad. Nothing is uploaded.
#
#   store/screenshots/compose/compose.sh              # every language
#   store/screenshots/compose/compose.sh fr-FR it     # only these
#
# Reads store/screenshots/raw/<language>/ (device-test.sh shots --go) and leaves
# store/screenshots/final/<language>/<iphone|ipad>/. Both are out of git: the
# photos are his. The look is DEFAULTS in shots.js: the line from the workshop.
#
# STYLE='{"size": 5}' tries something else without changing them.
#
# Drawn with HyperFrames, on this Mac.

set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
store="$(dirname "$here")"
photos="${PHOTOS:-$HOME/Pictures/Culla capturas/iphone}"
stop() { echo "compose.sh: $1" >&2; exit 1; }

plugin="$(ls -d "$HOME"/.claude/plugins/cache/hyperframes/hyperframes/*/skills/hyperframes/scripts/plugin-cli.mjs 2>/dev/null | sort -V | tail -1)"
hyperframes() { if [ -n "$plugin" ]; then node "$plugin" "$@"; else npx hyperframes "$@"; fi; }

languages=("$@")
if [ ${#languages[@]} -eq 0 ]; then
  while IFS= read -r name; do languages+=("$name"); done < <(ls "$store/raw")
fi
names=()
while IFS= read -r name; do names+=("$name"); done < <(sed -nE 's/.*\{ name: "([^"]+)".*/\1/p' "$here/shots.js")
for language in "${languages[@]}"; do
  for name in "${names[@]}"; do
    [ -f "$store/raw/$language/$name.png" ] || stop "there's no $language/$name.png: scripts/device-test/device-test.sh shots --go $language"
  done
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
for device in iphone ipad; do
  page="$work/$device"
  mkdir -p "$page"
  ln -s "$store/raw" "$page/raw"
  ln -s "$photos" "$page/photos"
  ln -s "$here/fonts" "$page/fonts"
  seconds="$(node "$here/page.mjs" "$page" "$device" "${STYLE:-}" "${languages[@]}")"
  echo "== $device: does every caption fit?"
  hyperframes check "$page" --at "$seconds" --json > "$work/check.json" 2>"$work/check.log" || true
  python3 -I "$here/fits.py" "$work/check.json" $((${#languages[@]} * ${#names[@]})) || stop "a caption doesn't fit, or the check didn't run: $(tail -3 "$work/check.log")"
  echo "== $device: ${#languages[@]} languages × ${#names[@]}"
  hyperframes snapshot "$page" --at "$seconds" --no-end --output "$page/out" > "$work/snapshot.log" 2>&1 || stop "HyperFrames stopped: $(tail -5 "$work/snapshot.log")"
  size="$(node --input-type=module -e "import { CANVAS } from '$here/shots.js'; const c = CANVAS['$device']; console.log(c.w + 'x' + c.h)")"
  second=0
  for language in "${languages[@]}"; do
    folder="$store/final/$language/$device"
    mkdir -p "$folder"
    for name in "${names[@]}"; do
      drawn="$(ls "$page"/out/frame-*-at-"$second".5s.png)"
      # The App Store takes no transparency.
      magick "$drawn" -background white -alpha remove -alpha off -strip "PNG24:$folder/$name.png"
      [ "$(magick identify -format '%wx%h %[channels]' "$folder/$name.png" | cut -d' ' -f1)" = "$size" ] || stop "$language/$device/$name.png isn't $size"
      second=$((second + 1))
    done
    echo "   ✅ $language: ${#names[@]} at $size"
  done
done
echo "== in $store/final/"
