#!/usr/bin/env bash
#
# Clean Code in Laravel — AI rules installer
#
# Copies the book's AI rules (and the Claude Code skill) into a Laravel project,
# in the format each AI coding tool expects.
#
#   curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash
#   curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash -s -- --agent claude,cursor
#   bash ai-rules/install.sh --agent all --dir ../my-laravel-app
#
# Run with --help for every option.

set -euo pipefail

REPO="${CCIL_REPO:-ahmadmayahi/clean-code-in-laravel}"
REF="${CCIL_REF:-main}"
PREFIX="clean-code-laravel"
MARK_START="<!-- clean-code-in-laravel:start -->"
MARK_END="<!-- clean-code-in-laravel:end -->"
ALL_AGENTS="claude cursor copilot windsurf devin junie agents gemini boost raw"

TARGET_DIR="."
AGENTS=""
DRY_RUN=0
UNINSTALL=0
WITH_SKILL=1
SOURCE_DIR=""
TMP_DIR=""

usage() {
    cat <<'USAGE'
Clean Code in Laravel — AI rules installer

Usage:
  install.sh [options]

Options:
  -a, --agent LIST   Comma-separated tools to install for (default: auto-detect,
                     falling back to "claude,agents"):
                       claude    .claude/rules/clean-code-laravel/*.md  + .claude/skills/clean-code-in-laravel
                       cursor    .cursor/rules/clean-code-laravel-*.mdc
                       copilot   .github/instructions/clean-code-laravel-*.instructions.md
                       windsurf  .windsurf/rules/clean-code-laravel-*.md
                       devin     .devin/rules/clean-code-laravel-*.md   (Devin Desktop, formerly Windsurf)
                       junie     .junie/AGENTS.md — managed block + ai-rules/*.md
                       agents    AGENTS.md (Codex, Cursor, Copilot, Junie, Zed, Amp, ... ) — managed block + ai-rules/*.md
                       gemini    GEMINI.md — managed block + ai-rules/*.md
                       boost     .ai/guidelines/clean-code-laravel.md  + .ai/skills/clean-code-in-laravel
                                 (Laravel Boost; run `php artisan boost:update` afterwards)
                       raw       ai-rules/*.md (plain copies, tool-agnostic)
                       all       every target above
  -d, --dir PATH     Project directory to install into (default: current directory)
      --no-skill     Do not install the Claude Code / Boost skill
      --uninstall    Remove everything this installer added for the selected tools
      --dry-run      Print what would change without writing anything
      --list         List the available rule files and exit
  -h, --help         Show this help

Environment:
  CCIL_REF           Git branch or tag to download (default: main)
  CCIL_SOURCE        Use a local checkout of the book instead of downloading it
USAGE
}

info() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
note() { printf '  \033[33m•\033[0m %s\n' "$*"; }
fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

cleanup() { [ -n "$TMP_DIR" ] && rm -rf "$TMP_DIR"; return 0; }
trap cleanup EXIT

# ----------------------------------------------------------------------------
# Arguments
# ----------------------------------------------------------------------------

LIST_ONLY=0
while [ $# -gt 0 ]; do
    case "$1" in
        -a|--agent|--agents) AGENTS="${2:-}"; shift 2 ;;
        --agent=*|--agents=*) AGENTS="${1#*=}"; shift ;;
        -d|--dir) TARGET_DIR="${2:-}"; shift 2 ;;
        --dir=*) TARGET_DIR="${1#*=}"; shift ;;
        --no-skill) WITH_SKILL=0; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --list) LIST_ONLY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; fail "unknown option: $1" ;;
    esac
done

[ -d "$TARGET_DIR" ] || fail "project directory not found: $TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"

# ----------------------------------------------------------------------------
# Locate the rule sources: local checkout first, then download
# ----------------------------------------------------------------------------

script_dir=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [ -n "${CCIL_SOURCE:-}" ]; then
    SOURCE_DIR="$(cd "$CCIL_SOURCE" && pwd)"
elif [ -n "$script_dir" ] && [ -d "$script_dir/rules" ]; then
    SOURCE_DIR="$(cd "$script_dir/.." && pwd)"
else
    command -v tar >/dev/null 2>&1 || fail "tar is required"
    TMP_DIR="$(mktemp -d 2>/dev/null || mktemp -d -t ccil)"
    url="https://codeload.github.com/${REPO}/tar.gz/${REF}"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$TMP_DIR/source.tar.gz" || fail "could not download $url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$TMP_DIR/source.tar.gz" "$url" || fail "could not download $url"
    else
        fail "curl or wget is required"
    fi
    tar -xzf "$TMP_DIR/source.tar.gz" -C "$TMP_DIR"
    SOURCE_DIR="$(find "$TMP_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
fi

RULES_DIR="$SOURCE_DIR/ai-rules/rules"
SKILL_DIR="$SOURCE_DIR/skills/clean-code-in-laravel"
[ -d "$RULES_DIR" ] || fail "rules not found in $RULES_DIR"

RULE_FILES=()
for file in "$RULES_DIR"/*.md; do
    RULE_FILES+=("$file")
done

# ----------------------------------------------------------------------------
# Front matter helpers
# ----------------------------------------------------------------------------

# fm_value FILE KEY — prints a front matter value
fm_value() {
    awk -v key="$2" '
        NR == 1 && $0 == "---" { inside = 1; next }
        inside && $0 == "---" { exit }
        inside {
            split($0, parts, ":")
            if (parts[1] == key) {
                value = substr($0, length(key) + 2)
                sub(/^[ \t]+/, "", value)
                print value
                exit
            }
        }
    ' "$1"
}

# body FILE — prints the file without its front matter
body() {
    awk '
        NR == 1 && $0 == "---" { inside = 1; next }
        inside && $0 == "---" { inside = 0; started = 1; next }
        !inside { if (started || NR > 0) print }
    ' "$1" | sed '/./,$!d'
}

# rule_name FILE — "02-controllers-and-routes.md" -> "controllers-and-routes"
rule_name() {
    basename "$1" .md | sed -E 's/^[0-9]+-//'
}

# globs_yaml_list FILE INDENT — globs as YAML list items
globs_yaml_list() {
    fm_value "$1" globs | tr ',' '\n' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | awk -v indent="$2" 'NF { printf "%s- \"%s\"\n", indent, $0 }'
}

# globs_csv FILE — "a, b" -> "a,b"
globs_csv() {
    fm_value "$1" globs | tr ',' '\n' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | awk 'NF' | paste -sd, -
}

is_always() {
    [ "$(fm_value "$1" alwaysApply)" = "true" ]
}

# ----------------------------------------------------------------------------
# Writers
# ----------------------------------------------------------------------------

write_file() { # path, content from stdin
    local path="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        cat >/dev/null
        note "would write ${path#"$TARGET_DIR"/}"
        return
    fi
    mkdir -p "$(dirname "$path")"
    cat >"$path"
}

remove_path() {
    local path="$1"
    [ -e "$path" ] || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        note "would remove ${path#"$TARGET_DIR"/}"
        return
    fi
    rm -rf "$path"
}

# Replace (or append) the managed block inside a shared file such as AGENTS.md.
upsert_block() { # path, block content from stdin
    local path="$1" block tmp
    block="$(cat)"
    if [ "$DRY_RUN" -eq 1 ]; then
        note "would update managed block in ${path#"$TARGET_DIR"/}"
        return
    fi
    mkdir -p "$(dirname "$path")"
    tmp="$(mktemp)"
    if [ -f "$path" ] && grep -qF "$MARK_START" "$path"; then
        printf '%s\n%s\n%s\n' "$MARK_START" "$block" "$MARK_END" >"$tmp.block"
        awk -v start="$MARK_START" -v end="$MARK_END" -v blockfile="$tmp.block" '
            BEGIN { while ((getline line < blockfile) > 0) block = block line "\n" }
            $0 == start { printf "%s", block; skipping = 1; next }
            skipping && $0 == end { skipping = 0; next }
            !skipping { print }
        ' "$path" >"$tmp"
        rm -f "$tmp.block"
    else
        {
            if [ -f "$path" ] && [ -s "$path" ]; then
                cat "$path"
                printf '\n'
            fi
            printf '%s\n%s\n%s\n' "$MARK_START" "$block" "$MARK_END"
        } >"$tmp"
    fi
    mv "$tmp" "$path"
}

remove_block() {
    local path="$1" tmp
    [ -f "$path" ] && grep -qF "$MARK_START" "$path" || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        note "would remove managed block from ${path#"$TARGET_DIR"/}"
        return
    fi
    tmp="$(mktemp)"
    awk -v start="$MARK_START" -v end="$MARK_END" '
        $0 == start { skipping = 1; next }
        skipping && $0 == end { skipping = 0; next }
        !skipping { print }
    ' "$path" >"$tmp"
    if [ -z "$(tr -d '[:space:]' <"$tmp")" ]; then
        rm -f "$path" "$tmp"
    else
        mv "$tmp" "$path"
    fi
}

# slim_rules — the always-on rules plus an index of topic rules to read on demand.
# Keeps always-loaded files (AGENTS.md, GEMINI.md, Boost guidelines) short.
#   $1: "files" to point at the ai-rules/ copies, "skill" to point at the skill
slim_rules() {
    local mode="$1" file
    printf '# Clean Code in Laravel\n\n'
    printf 'Coding conventions from the book *Clean Code in Laravel* (https://github.com/%s). ' "$REPO"
    printf 'Follow them for all Laravel code in this project unless the existing code establishes a different convention.\n'
    for file in "${RULE_FILES[@]}"; do
        is_always "$file" || continue
        printf '\n'
        body "$file" | sed -E 's/^(#+) /#\1 /'
    done
    printf '\n## Topic rules\n\n'
    if [ "$mode" = "skill" ]; then
        printf 'Detailed rules for each topic are in the `clean-code-in-laravel` skill. Use it before you write, refactor, or review Laravel controllers, actions, models, form requests, jobs, policies, migrations, API resources, or tests.\n'
        return
    fi
    printf 'Before you change code in an area below, read the matching file. Read only the files the task needs.\n\n'
    printf '| Read | When working on |\n|---|---|\n'
    for file in "${RULE_FILES[@]}"; do
        is_always "$file" && continue
        printf '| `ai-rules/%s` | %s |\n' "$(basename "$file")" "$(fm_value "$file" description)"
    done
}

install_skill() { # destination directory
    [ "$WITH_SKILL" -eq 1 ] || return 0
    if [ ! -d "$SKILL_DIR" ]; then
        note "skill not found in source, skipping"
        return 0
    fi
    local destination="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        note "would copy skill to ${destination#"$TARGET_DIR"/}"
        return
    fi
    rm -rf "$destination"
    mkdir -p "$(dirname "$destination")"
    cp -R "$SKILL_DIR" "$destination"
    info "skill → ${destination#"$TARGET_DIR"/}"
}

# ----------------------------------------------------------------------------
# Targets
# ----------------------------------------------------------------------------

install_claude() {
    local dir="$TARGET_DIR/.claude/rules/$PREFIX"
    for file in "${RULE_FILES[@]}"; do
        {
            if ! is_always "$file"; then
                printf -- '---\ndescription: %s\npaths:\n' "$(fm_value "$file" description)"
                globs_yaml_list "$file" "  "
                printf -- '---\n\n'
            fi
            body "$file"
        } | write_file "$dir/$(rule_name "$file").md"
    done
    info "claude → .claude/rules/$PREFIX/ (${#RULE_FILES[@]} files)"
    install_skill "$TARGET_DIR/.claude/skills/clean-code-in-laravel"
}

install_cursor() {
    local dir="$TARGET_DIR/.cursor/rules"
    for file in "${RULE_FILES[@]}"; do
        {
            printf -- '---\ndescription: %s\n' "$(fm_value "$file" description)"
            if is_always "$file"; then
                printf 'globs:\nalwaysApply: true\n'
            else
                printf 'globs: %s\nalwaysApply: false\n' "$(globs_csv "$file")"
            fi
            printf -- '---\n\n'
            body "$file"
        } | write_file "$dir/$PREFIX-$(rule_name "$file").mdc"
    done
    info "cursor → .cursor/rules/$PREFIX-*.mdc"
}

install_copilot() {
    local dir="$TARGET_DIR/.github/instructions"
    for file in "${RULE_FILES[@]}"; do
        {
            printf -- '---\ndescription: "%s"\n' "$(fm_value "$file" description)"
            if is_always "$file"; then
                printf 'applyTo: "**"\n'
            else
                printf 'applyTo: "%s"\n' "$(globs_csv "$file")"
            fi
            printf -- '---\n\n'
            body "$file"
        } | write_file "$dir/$PREFIX-$(rule_name "$file").instructions.md"
    done
    info "copilot → .github/instructions/$PREFIX-*.instructions.md"
}

install_cascade() { # directory label (Windsurf / Devin Desktop share the format)
    local dir="$TARGET_DIR/$1"
    for file in "${RULE_FILES[@]}"; do
        {
            if is_always "$file"; then
                printf -- '---\ntrigger: always_on\ndescription: %s\n---\n\n' "$(fm_value "$file" description)"
            else
                printf -- '---\ntrigger: glob\ndescription: %s\nglobs: %s\n---\n\n' "$(fm_value "$file" description)" "$(globs_csv "$file")"
            fi
            body "$file"
        } | write_file "$dir/$PREFIX-$(rule_name "$file").md"
    done
    info "$2 → $1/$PREFIX-*.md"
}

install_junie() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/.junie/AGENTS.md"
    info "junie → .junie/AGENTS.md (managed block) + ai-rules/"
}

install_agents_md() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/AGENTS.md"
    info "agents → AGENTS.md (managed block) + ai-rules/"
}

install_gemini() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/GEMINI.md"
    info "gemini → GEMINI.md (managed block) + ai-rules/"
}

# Laravel Boost merges every guideline into CLAUDE.md / AGENTS.md, so only the
# short always-on rules go there. The skill carries the full rule set on demand.
install_boost() {
    local mode="skill"
    if [ "$WITH_SKILL" -eq 0 ] || [ ! -d "$SKILL_DIR" ]; then
        mode="files"
        install_topic_files
    fi
    slim_rules "$mode" | write_file "$TARGET_DIR/.ai/guidelines/$PREFIX.md"
    info "boost → .ai/guidelines/$PREFIX.md — run: php artisan boost:update"
    install_skill "$TARGET_DIR/.ai/skills/clean-code-in-laravel"
}

# Topic files referenced from the slim AGENTS.md / GEMINI.md / Junie blocks.
TOPIC_FILES_WRITTEN=0
install_topic_files() {
    [ "$TOPIC_FILES_WRITTEN" -eq 1 ] && return 0
    TOPIC_FILES_WRITTEN=1
    install_raw >/dev/null
}

install_raw() {
    local dir="$TARGET_DIR/ai-rules"
    for file in "${RULE_FILES[@]}"; do
        write_file "$dir/$(basename "$file")" <"$file"
    done
    info "raw → ai-rules/"
}

# Removes the ai-rules/ copies once nothing installed by this script points at them.
remove_topic_files() {
    local f
    for f in "$TARGET_DIR/AGENTS.md" "$TARGET_DIR/GEMINI.md" "$TARGET_DIR/.junie/AGENTS.md"; do
        if [ -f "$f" ] && grep -qF "$MARK_START" "$f"; then
            note "keeping ai-rules/ — ${f#"$TARGET_DIR"/} still references it"
            return 0
        fi
    done
    f="$TARGET_DIR/.ai/guidelines/$PREFIX.md"
    if [ -f "$f" ] && grep -qF '`ai-rules/' "$f"; then
        note "keeping ai-rules/ — ${f#"$TARGET_DIR"/} still references it"
        return 0
    fi
    for f in "${RULE_FILES[@]}"; do
        remove_path "$TARGET_DIR/ai-rules/$(basename "$f")"
    done
    rmdir "$TARGET_DIR/ai-rules" 2>/dev/null || true
}

uninstall_target() {
    case "$1" in
        claude)
            remove_path "$TARGET_DIR/.claude/rules/$PREFIX"
            remove_path "$TARGET_DIR/.claude/skills/clean-code-in-laravel" ;;
        cursor) for f in "$TARGET_DIR"/.cursor/rules/"$PREFIX"-*.mdc; do remove_path "$f"; done ;;
        copilot) for f in "$TARGET_DIR"/.github/instructions/"$PREFIX"-*.instructions.md; do remove_path "$f"; done ;;
        windsurf) for f in "$TARGET_DIR"/.windsurf/rules/"$PREFIX"-*.md; do remove_path "$f"; done ;;
        devin) for f in "$TARGET_DIR"/.devin/rules/"$PREFIX"-*.md; do remove_path "$f"; done ;;
        junie)
            remove_block "$TARGET_DIR/.junie/AGENTS.md"
            for f in "$TARGET_DIR"/.junie/rules/"$PREFIX"-*.md; do remove_path "$f"; done ;;
        agents) remove_block "$TARGET_DIR/AGENTS.md" ;;
        gemini) remove_block "$TARGET_DIR/GEMINI.md" ;;
        boost)
            remove_path "$TARGET_DIR/.ai/guidelines/$PREFIX.md"
            remove_path "$TARGET_DIR/.ai/guidelines/$PREFIX"
            remove_path "$TARGET_DIR/.ai/skills/clean-code-in-laravel" ;;
        raw) remove_topic_files ;;
    esac
    info "removed $1"
}

# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------

if [ "$LIST_ONLY" -eq 1 ]; then
    for file in "${RULE_FILES[@]}"; do
        printf '%-36s %s\n' "$(rule_name "$file")" "$(fm_value "$file" description)"
    done
    exit 0
fi

detect_agents() {
    local found=""
    [ -d "$TARGET_DIR/.claude" ] || [ -f "$TARGET_DIR/CLAUDE.md" ] && found="$found claude"
    [ -d "$TARGET_DIR/.cursor" ] && found="$found cursor"
    [ -f "$TARGET_DIR/.github/copilot-instructions.md" ] || [ -d "$TARGET_DIR/.github/instructions" ] && found="$found copilot"
    [ -d "$TARGET_DIR/.windsurf" ] && found="$found windsurf"
    [ -d "$TARGET_DIR/.devin" ] && found="$found devin"
    [ -d "$TARGET_DIR/.junie" ] && found="$found junie"
    [ -f "$TARGET_DIR/AGENTS.md" ] && found="$found agents"
    [ -f "$TARGET_DIR/GEMINI.md" ] && found="$found gemini"
    [ -d "$TARGET_DIR/.ai/guidelines" ] && found="$found boost"
    if [ -z "$found" ]; then
        found="claude agents"
    fi
    printf '%s' "$found"
}

if [ -z "$AGENTS" ]; then
    AGENTS="$(detect_agents)"
    note "no --agent given; using:$AGENTS"
elif [ "$AGENTS" = "all" ]; then
    AGENTS="$ALL_AGENTS"
fi
AGENTS="$(printf '%s' "$AGENTS" | tr ',' ' ')"

if [ ! -f "$TARGET_DIR/artisan" ] && [ "$UNINSTALL" -eq 0 ]; then
    note "no artisan file in $TARGET_DIR — is this a Laravel project? Installing anyway."
fi

printf '\n%s Clean Code in Laravel AI rules %s %s\n' \
    "$([ "$UNINSTALL" -eq 1 ] && echo Removing || echo Installing)" \
    "$([ "$UNINSTALL" -eq 1 ] && echo from || echo into)" "$TARGET_DIR"
[ "$DRY_RUN" -eq 1 ] && note "dry run — nothing will be written"

for agent in $AGENTS; do
    if [ "$UNINSTALL" -eq 1 ]; then
        uninstall_target "$agent"
        case "$agent" in agents|gemini|junie|boost) CLEAN_TOPICS=1 ;; esac
        continue
    fi
    case "$agent" in
        claude) install_claude ;;
        cursor) install_cursor ;;
        copilot) install_copilot ;;
        windsurf) install_cascade ".windsurf/rules" windsurf ;;
        devin) install_cascade ".devin/rules" devin ;;
        junie) install_junie ;;
        agents) install_agents_md ;;
        gemini) install_gemini ;;
        boost) install_boost ;;
        raw) install_raw ;;
        *) fail "unknown agent: $agent (expected one of: $ALL_AGENTS, all)" ;;
    esac
done

if [ "$UNINSTALL" -eq 1 ] && [ "${CLEAN_TOPICS:-0}" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
    remove_topic_files
fi

if [ "$UNINSTALL" -eq 1 ]; then
    printf '\nDone.\n'
else
    printf '\nDone. Commit the generated files so your whole team (and every agent) shares the same rules.\n'
fi
