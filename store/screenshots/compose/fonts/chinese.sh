#!/bin/bash
# The Chinese typeface weighs megabytes: this brings only the characters the
# captions use. Run it when a caption in Chinese changes. (Noto Sans SC, SIL
# Open Font License.) HyperFrames brings the other typefaces.
set -euo pipefail
cd "$(dirname "$0")"
used="$(node --input-type=module -e 'import { CAPTIONS } from "../shots.js"; process.stdout.write([...new Set(CAPTIONS["zh-Hans"].join(""))].sort().join(""))')"
asked="$(node -e 'process.stdout.write(encodeURIComponent(process.argv[1]))' "$used")"
file="$(curl -fsS -A "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36" \
  "https://fonts.googleapis.com/css2?family=Noto+Sans+SC:wght@600&text=$asked" | grep -oE 'https://[^)]+' | head -1)"
curl -fsS -o noto-sans-sc-600.woff2 "$file"
printf '%s' "$used" > noto-sans-sc-600.txt
echo "$used"
