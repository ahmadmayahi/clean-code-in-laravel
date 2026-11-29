#!/usr/bin/env bash
#
# Regenerates skills/clean-code-in-laravel/references/ from ai-rules/rules/.
# ai-rules/rules/ is the source of truth; run this after editing any rule.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$root/ai-rules/rules"
target_dir="$root/skills/clean-code-in-laravel/references"

rm -rf "$target_dir"
mkdir -p "$target_dir"

for file in "$source_dir"/*.md; do
    name="$(basename "$file" .md | sed -E 's/^[0-9]+-//')"
    awk '
        NR == 1 && $0 == "---" { inside = 1; next }
        inside && $0 == "---" { inside = 0; next }
        !inside { print }
    ' "$file" | sed '/./,$!d' >"$target_dir/$name.md"
done

echo "Synced $(ls "$target_dir" | wc -l | tr -d ' ') reference files into ${target_dir#"$root"/}"
