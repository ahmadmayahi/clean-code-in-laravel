#!/usr/bin/env bash
# Renders cover/cover.html to cover.png (1792x2400) with headless Chrome.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
"$chrome" --headless=new --disable-gpu --hide-scrollbars \
    --window-size=896,1200 --force-device-scale-factor=2 \
    --virtual-time-budget=2000 \
    --screenshot="$root/cover.png" "file://$root/cover/cover.html" >/dev/null 2>&1
echo "Rendered $root/cover.png"
