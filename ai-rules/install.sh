#!/usr/bin/env bash
#
# Clean Code in Laravel — AI rules installer
#
# Installs the book's AI rules and skills into a Laravel project, in the format
# each AI coding tool expects.
#
#   curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash                      # asks what to install
#   curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash -s -- --agent claude,cursor --yes
#   bash ai-rules/install.sh --agent all --skills all --dir ../my-laravel-app
#
# Run with --help for every option. Works with the bash 3.2 that ships with macOS.

set -euo pipefail
shopt -s extglob

REPO="${CCIL_REPO:-ahmadmayahi/clean-code-in-laravel}"
REF="${CCIL_REF:-main}"
PREFIX="clean-code-laravel"
MARK_START="<!-- clean-code-in-laravel:start -->"
MARK_END="<!-- clean-code-in-laravel:end -->"
ALL_AGENTS="claude cursor copilot windsurf devin junie agents gemini boost"
# AGENTS.md is asked separately, as a Yes/No question that defaults to No.
MENU_AGENTS="claude cursor copilot windsurf devin junie gemini boost"
DEFAULT_AGENTS="claude cursor"

TARGET_DIR="."
AGENTS=""
SKILLS=""
ASSUME_YES=0
DRY_RUN=0
UNINSTALL=0
LIST_ONLY=0
SOURCE_DIR=""
TMP_DIR=""
TTY_STATE=""

usage() {
    cat <<'USAGE'
Clean Code in Laravel — AI rules installer

Run it without options in a terminal and it asks which integrations you want
(Claude Code and Cursor are selected), whether to add the rules to AGENTS.md
(No by default), and whether to install the skill (Yes by default).

Usage:
  install.sh [options]

Options:
  -a, --agent LIST   Comma-separated integrations to install (skips the question):
                       claude    Claude Code      .claude/rules/       skills: .claude/skills/
                       cursor    Cursor           .cursor/rules/       skills: .cursor/skills/
                       copilot   GitHub Copilot   .github/instructions/ skills: .github/skills/
                       windsurf  Windsurf         .windsurf/rules/
                       devin     Devin Desktop    .devin/rules/
                       junie     JetBrains Junie  .junie/AGENTS.md     skills: .junie/skills/
                       agents    AGENTS.md        Codex, Zed, Amp, ...  skills: .agents/skills/
                       gemini    Gemini CLI       GEMINI.md
                       boost     Laravel Boost    .ai/guidelines/      skills: .ai/skills/
                                 (run `php artisan boost:update` afterwards)
                       all       every integration above
  -s, --skills LIST  Comma-separated skills to add, "all", or "none" (skips the question;
                     default: all). Skills go to every selected integration that supports them.
      --no-skill     Same as --skills none
  -y, --yes          Do not ask; use the defaults for anything not given on the command line
  -d, --dir PATH     Project directory to install into (default: current directory)
      --uninstall    Remove everything this installer added for the selected integrations
      --dry-run      Show what would change without writing anything
      --list         List the rule files and skills, then exit
  -h, --help         Show this help

Environment:
  CCIL_REF           Git branch or tag to download (default: main)
  CCIL_SOURCE        Use a local checkout of the book instead of downloading it
  NO_COLOR           Plain output without colors
USAGE
}

#------------------------------------------------------------------------------
# Output
#
# One line runs down the left and joins every question and step: ◆ is the open
# question, ◇ a finished question or step, ▲ a note, ■ a failure. The accent is
# the red of the book's cover.
#------------------------------------------------------------------------------

setup_output() {
    FANCY=0
    if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then FANCY=1; fi

    if [ "$FANCY" = 1 ] && [ -z "${NO_COLOR:-}" ]; then
        C_RESET=$'\033[0m' C_BOLD=$'\033[1m' C_DIM=$'\033[2m'
        C_ACCENT=$'\033[38;5;203m' C_GRAY=$'\033[90m' C_GREEN=$'\033[32m' C_RED=$'\033[31m' C_YELLOW=$'\033[33m'
        C_BADGE=$'\033[1;38;5;231;48;5;196m'
    else
        C_RESET='' C_BOLD='' C_DIM='' C_ACCENT='' C_GRAY='' C_GREEN='' C_RED='' C_YELLOW='' C_BADGE=''
    fi
    if [ "$FANCY" = 1 ]; then
        HIDE_CURSOR=$'\033[?25l' SHOW_CURSOR=$'\033[?25h'
    else
        HIDE_CURSOR='' SHOW_CURSOR=''
    fi

    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *UTF-8* | *utf-8* | *UTF8* | *utf8*)
            S_BAR='│' S_START='┌' S_END='└' S_LINE='─' S_JOIN='├' S_TOP_RIGHT='╮' S_BOTTOM_RIGHT='╯'
            S_ACTIVE='◆' S_DONE='◇' S_WARN='▲' S_FAIL='■' S_INFO='●'
            S_CHECKED='◼' S_UNCHECKED='◻' S_POINTER='›' S_UP_DOWN='↑/↓'
            S_ON='●' S_OFF='○' S_LEFT_RIGHT='←/→' UNICODE=1
            ;;
        *)
            S_BAR='|' S_START='+' S_END='+' S_LINE='-' S_JOIN='+' S_TOP_RIGHT='+' S_BOTTOM_RIGHT='+'
            S_ACTIVE='*' S_DONE='o' S_WARN='!' S_FAIL='x' S_INFO='*'
            S_CHECKED='[x]' S_UNCHECKED='[ ]' S_POINTER='>' S_UP_DOWN='up/down'
            S_ON='(*)' S_OFF='( )' S_LEFT_RIGHT='left/right' UNICODE=0
            ;;
    esac

    BAR=$C_GRAY$S_BAR$C_RESET
    START=$C_GRAY$S_START$C_RESET
    END=$C_GRAY$S_END$C_RESET
    ACTIVE=$C_ACCENT$S_ACTIVE$C_RESET
    ACTIVE_BAR=$C_ACCENT$S_BAR$C_RESET
    ACTIVE_END=$C_ACCENT$S_END$C_RESET
    DONE=$C_GREEN$S_DONE$C_RESET
    WARN=$C_YELLOW$S_WARN$C_RESET
    FAIL=$C_RED$S_FAIL$C_RESET
    INFO=$C_ACCENT$S_INFO$C_RESET
    LAST_BLOCK=other FRAME_ROWS=0 COLS=80
}

bold() { printf '%s%s%s' "$C_BOLD" "$*" "$C_RESET"; }
dim() { printf '%s%s%s' "$C_DIM" "$*" "$C_RESET"; }
accent() { printf '%s%s%s' "$C_ACCENT" "$*" "$C_RESET"; }

plain_text() { # strips colors, to measure what the terminal shows
    printf '%s' "${1//$'\033'\[*([0-9;])m/}"
}

# Blocks are parted by an empty stretch of the line; steps in a row stack.
block() {
    if [ "$1" != task ] || [ "$LAST_BLOCK" != task ]; then
        printf '  %s\n' "$BAR"
    fi
    LAST_BLOCK=$1
}

line() {
    printf '  %s  %s\n' "$BAR" "$*"
    LAST_BLOCK=text
}

ok() {
    block task
    printf '  %s  %s\n' "$DONE" "$*"
}

detail() { # a dimmed line under the last step
    printf '  %s     %s\n' "$BAR" "$C_DIM$*$C_RESET"
}

warn() {
    block warn
    printf '  %s  %s\n' "$WARN" "$*"
}

section() {
    block section
    printf '  %s  %s\n' "$INFO" "$C_BOLD$1$C_RESET${2:+  $C_DIM$2$C_RESET}"
}

answered() { # "Question" "Answer" — a question that needed no asking, or was just answered
    block answer
    printf '  %s  %s\n  %s  %s\n' "$DONE" "$1" "$BAR" "$C_DIM$2$C_RESET"
}

fail() {
    keys_off
    printf '  %s\n  %s  %s\n  %s\n\n' "$BAR" "$FAIL" "$*" "$END" >&2
    exit 1
}

intro() {
    printf '\n  %s  %s\n' "$START" "$C_BADGE $1 $C_RESET"
    LAST_BLOCK=other
}

outro() {
    printf '  %s\n  %s  %s\n\n' "$BAR" "$END" "$*"
}

# The logo: the stack of layers from the book's cover, two pixels per character
# (half blocks). R is the red top layer; G and g are the gray layers below.
LOGO=(
    "..........RR.........."
    "........RRRRRR........"
    "......RRRRRRRRRR......"
    "....RRRRRRRRRRRRRR...."
    "..RRRRRRRRRRRRRRRRRR.."
    "RRRRRRRRRRRRRRRRRRRRRR"
    "..RRRRRRRRRRRRRRRRRR.."
    "....RRRRRRRRRRRRRR...."
    "GG....RRRRRRRRRR....GG"
    "..GG....RRRRRR....GG.."
    "....GG....RR....GG...."
    "gg....GG......GG....gg"
    "..gg....GG..GG....gg.."
    "....gg....GG....gg...."
    "......gg......gg......"
    "........gg..gg........"
    "..........gg.........."
    "......................"
)

logo_color() { # pixel letter -> 256-color index
    case "$1" in
        R) printf '196' ;;
        G) printf '245' ;;
        g) printf '240' ;;
    esac
}

# logo_row TOP BOTTOM: one terminal row from two pixel rows
logo_row() {
    local top=$1 bottom=$2 out='' i a b
    i=0
    while [ "$i" -lt "${#top}" ]; do
        a=${top:i:1} b=${bottom:i:1}
        if [ -z "$C_RESET" ]; then
            if [ "$a" = . ] && [ "$b" = . ]; then out="$out "
            elif [ "$b" = . ]; then out="$out▀"
            elif [ "$a" = . ]; then out="$out▄"
            else out="$out█"; fi
        elif [ "$a" = . ] && [ "$b" = . ]; then
            out="$out "
        elif [ "$b" = . ]; then
            out="$out"$'\033'"[38;5;$(logo_color "$a")m▀$C_RESET"
        elif [ "$a" = . ]; then
            out="$out"$'\033'"[38;5;$(logo_color "$b")m▄$C_RESET"
        elif [ "$a" = "$b" ]; then
            out="$out"$'\033'"[38;5;$(logo_color "$a")m█$C_RESET"
        else
            out="$out"$'\033'"[38;5;$(logo_color "$a");48;5;$(logo_color "$b")m▀$C_RESET"
        fi
        i=$((i + 1))
    done
    printf '%s' "$out"
}

# The logo with the book's name, a tagline, the link and the author beside it.
banner() {
    local text=('' '' "$(bold 'Clean Code in Laravel')" "$(dim 'AI rules and skills for your coding agents')" \
        "$(accent 'https://mayahi.net/books/clean-code-in-laravel')" "$(dim 'by Ahmad Mayahi')" '' '' '')
    local i=0 row=0
    printf '\n'
    if [ "$UNICODE" != 1 ]; then
        printf '  %s\n  %s\n  %s\n  %s\n' "${text[2]}" "${text[3]}" "${text[4]}" "${text[5]}"
        return
    fi
    while [ "$i" -lt "${#LOGO[@]}" ]; do
        printf '  %s    %s\n' "$(logo_row "${LOGO[i]}" "${LOGO[i + 1]}")" "${text[row]:-}"
        i=$((i + 2))
        row=$((row + 1))
    done
}

# repeat_to VAR TEXT COUNT
repeat_to() {
    local out='' i=0
    while [ "$i" -lt "$3" ]; do out=$out$2; i=$((i + 1)); done
    printf -v "$1" '%s' "$out"
}

terminal_width() {
    local size
    size=$(stty size 2>/dev/null </dev/tty) || size=''
    COLS=${size#* }
    case $COLS in '' | *[!0-9]* | 0) COLS=80 ;; esac
}

# box "Title" LINE...: a framed note on the line. Too wide, it prints plainly.
box() {
    local title=$1 width=0 text plain fill
    shift
    for text in "$@"; do
        plain=$(plain_text "$text")
        if [ "${#plain}" -gt "$width" ]; then width=${#plain}; fi
    done
    if [ "$((${#title} + 2))" -gt "$width" ]; then width=$((${#title} + 2)); fi
    width=$((width + 2))

    terminal_width
    block note
    if [ "$((width + 6))" -gt "$COLS" ]; then
        printf '  %s  %s\n' "$DONE" "$title"
        for text in "$@"; do printf '  %s  %s\n' "$BAR" "$text"; done
        return
    fi
    repeat_to fill "$S_LINE" $((width - ${#title} - 1))
    printf '  %s  %s %s\n' "$DONE" "$title" "$C_GRAY$fill$S_TOP_RIGHT$C_RESET"
    for text in '' "$@" ''; do
        plain=$(plain_text "$text")
        repeat_to fill ' ' $((width - ${#plain}))
        printf '  %s  %s%s%s\n' "$BAR" "$text" "$fill" "$BAR"
    done
    repeat_to fill "$S_LINE" $((width + 2))
    printf '  %s\n' "$C_GRAY$S_JOIN$fill$S_BOTTOM_RIGHT$C_RESET"
    LAST_BLOCK=note
}

#------------------------------------------------------------------------------
# Questions (read from the terminal: stdin is this script when piped)
#
# An open question is drawn again after every key, over its last version.
# Once answered it shrinks to the question and the answer.
#------------------------------------------------------------------------------

keys_on() {
    if [ -z "$TTY_STATE" ]; then TTY_STATE=$(stty -g 2>/dev/null </dev/tty) || TTY_STATE=''; fi
    stty -echo -icanon min 1 time 0 2>/dev/null </dev/tty || true
    printf '%s' "$HIDE_CURSOR"
}

keys_off() {
    if [ -n "${TTY_STATE:-}" ]; then stty "$TTY_STATE" 2>/dev/null </dev/tty || true; fi
    printf '%s' "${SHOW_CURSOR:-}"
}

no_input() {
    keys_off
    printf '\n'
    fail 'Stopped: no answer. Nothing was changed.'
}

# Reads one key into KEY: enter, up, down, space, eof, char (in CHAR), other.
read_key() {
    local key rest=''
    CHAR=''
    IFS= read -rsn1 key </dev/tty || no_input
    case $key in
        '') KEY=enter ;;
        ' ') KEY=space ;;
        $'\033')
            IFS= read -rsn2 -t 1 rest </dev/tty || true
            case $rest in
                '[A' | OA) KEY=up ;;
                '[B' | OB) KEY=down ;;
                '[C' | OC) KEY=right ;;
                '[D' | OD) KEY=left ;;
                *) KEY=other ;;
            esac
            ;;
        $'\004') KEY=eof ;;
        $'\003') KEY=interrupt ;;
        *)
            if [[ $key == [[:print:]] ]]; then KEY=char CHAR=$key; else KEY=other; fi
            ;;
    esac
}

# draw LINE...: shows the open question over its last version.
draw() {
    local text plain rows=0
    if [ "$FRAME_ROWS" -gt 0 ]; then printf '\033[%dA' "$FRAME_ROWS"; fi
    printf '\r\033[J'
    for text in "$@"; do
        printf '%s\n' "$text"
        plain=$(plain_text "$text")
        rows=$((rows + 1 + (${#plain} > 0 ? (${#plain} - 1) / COLS : 0)))
    done
    FRAME_ROWS=$rows
}

# multiselect "Question" "OPTIONS" "DEFAULT" LABEL_FN NOTE_FN REQUIRED
# Arrow keys move, Space toggles, a toggles all, Enter confirms. Sets PICKED to
# the chosen option names, space separated, in the order of OPTIONS.
multiselect() {
    local title=$1 options=$2 default=$3 label_fn=$4 note_fn=$5 required=$6
    local names=() picked=() count=0 cursor=0 i name mark text hint problem='' all chosen
    for name in $options; do
        names[count]=$name
        if in_list "$name" "$default"; then picked[count]=1; else picked[count]=0; fi
        count=$((count + 1))
    done

    block question

    if [ "$FANCY" = 0 ]; then
        multiselect_plain "$title" "$options" "$default" "$label_fn" "$required"
        return
    fi

    terminal_width
    keys_on
    while true; do
        local frame=("  $ACTIVE  $C_BOLD$title$C_RESET")
        i=0
        while [ "$i" -lt "$count" ]; do
            if [ "${picked[i]}" = 1 ]; then mark="$C_GREEN$S_CHECKED$C_RESET"; else mark="$C_DIM$S_UNCHECKED$C_RESET"; fi
            text=$("$label_fn" "${names[i]}")
            if [ "$i" -eq "$cursor" ]; then
                hint=$("$note_fn" "${names[i]}")
                frame+=("  $ACTIVE_BAR  $C_ACCENT$S_POINTER$C_RESET $mark $C_BOLD$text$C_RESET${hint:+  $C_DIM$hint$C_RESET}")
            else
                frame+=("  $ACTIVE_BAR    $mark $text")
            fi
            i=$((i + 1))
        done
        if [ -n "$problem" ]; then
            frame+=("  $ACTIVE_END  $C_YELLOW$problem$C_RESET")
        else
            frame+=("  $ACTIVE_END  ${C_DIM}$S_UP_DOWN move · space select · a all · enter confirm$C_RESET")
        fi
        draw "${frame[@]}"

        read_key
        problem=''
        case $KEY in
            up) cursor=$(((cursor + count - 1) % count)) ;;
            down) cursor=$(((cursor + 1) % count)) ;;
            space) picked[cursor]=$((1 - picked[cursor])) ;;
            enter)
                chosen=0
                i=0
                while [ "$i" -lt "$count" ]; do chosen=$((chosen + picked[i])); i=$((i + 1)); done
                if [ "$required" = 1 ] && [ "$chosen" -eq 0 ]; then
                    problem='Select at least one with space.'
                else
                    break
                fi
                ;;
            char)
                case $CHAR in
                    k) cursor=$(((cursor + count - 1) % count)) ;;
                    j) cursor=$(((cursor + 1) % count)) ;;
                    a | A)
                        all=1
                        i=0
                        while [ "$i" -lt "$count" ]; do [ "${picked[i]}" = 1 ] || all=0; i=$((i + 1)); done
                        i=0
                        while [ "$i" -lt "$count" ]; do picked[i]=$((1 - all)); i=$((i + 1)); done
                        ;;
                esac
                ;;
            eof | interrupt) no_input ;;
        esac
    done

    PICKED=''
    local labels=''
    i=0
    while [ "$i" -lt "$count" ]; do
        if [ "${picked[i]}" = 1 ]; then
            PICKED="$PICKED ${names[i]}"
            labels="$labels, $("$label_fn" "${names[i]}")"
        fi
        i=$((i + 1))
    done
    PICKED=${PICKED# }
    labels=${labels#, }

    draw "  $DONE  $title" "  $BAR  $C_DIM${labels:-None}$C_RESET"
    FRAME_ROWS=0
    LAST_BLOCK=answer
    keys_off
}

# For terminals that cannot redraw: a numbered list and a typed answer.
multiselect_plain() {
    local title=$1 options=$2 default=$3 label_fn=$4 required=$5 name index answer marker
    printf '  %s  %s\n' "$ACTIVE" "$title"
    index=0
    for name in $options; do
        index=$((index + 1))
        if in_list "$name" "$default"; then marker='[x]'; else marker='[ ]'; fi
        printf '  %s  %s %2d) %s\n' "$BAR" "$marker" "$index" "$("$label_fn" "$name")"
    done
    while true; do
        printf '  %s  Numbers or names, "all", "none", or Enter for the checked ones: ' "$BAR"
        IFS= read -r answer </dev/tty || no_input
        if PICKED=$(normalize_choice "$answer" "$options" "$default"); then
            if [ "$required" = 1 ] && [ -z "$PICKED" ]; then
                printf '  %s  Select at least one.\n' "$BAR"
                continue
            fi
            break
        fi
        printf '  %s  Not recognized: %s\n' "$BAR" "$answer"
    done
    LAST_BLOCK=answer
}

# confirm "Question" "Note" [yes|no] — Yes/No with arrow keys or y/n.
# The third argument is the default (yes). Returns 0 for yes.
confirm() {
    local title=$1 note=$2 yes=1 choice answer
    if [ "${3:-yes}" = no ]; then yes=0; fi
    block question

    if [ "$FANCY" = 0 ]; then
        if [ "$yes" = 1 ]; then choice='(Y/n)'; else choice='(y/N)'; fi
        printf '  %s  %s %s ' "$ACTIVE" "$title" "$choice"
        IFS= read -r answer </dev/tty || no_input
        LAST_BLOCK=answer
        case $answer in
            y | Y | yes | YES | Yes) return 0 ;;
            n | N | no | NO | No) return 1 ;;
            *) [ "$yes" = 1 ] ;;
        esac
        return
    fi

    terminal_width
    keys_on
    while true; do
        if [ "$yes" = 1 ]; then
            choice="$C_GREEN$S_ON$C_RESET $C_BOLD""Yes$C_RESET  $C_DIM$S_OFF No$C_RESET"
        else
            choice="$C_DIM$S_OFF Yes$C_RESET  $C_GREEN$S_ON$C_RESET $C_BOLD""No$C_RESET"
        fi
        draw "  $ACTIVE  $C_BOLD$title$C_RESET" \
            "  $ACTIVE_BAR  ${note:+$C_DIM$note$C_RESET}" \
            "  $ACTIVE_BAR  $choice" \
            "  $ACTIVE_END  ${C_DIM}$S_LEFT_RIGHT or y/n · enter confirm$C_RESET"

        read_key
        case $KEY in
            left | right | up | down) yes=$((1 - yes)) ;;
            enter) break ;;
            char)
                case $CHAR in
                    y | Y) yes=1 && break ;;
                    n | N) yes=0 && break ;;
                    h) yes=1 ;;
                    l) yes=0 ;;
                esac
                ;;
            eof | interrupt) no_input ;;
        esac
    done

    if [ "$yes" = 1 ]; then answer='Yes'; else answer='No'; fi
    draw "  $DONE  $title" "  $BAR  $C_DIM$answer$C_RESET"
    FRAME_ROWS=0
    LAST_BLOCK=answer
    keys_off
    [ "$yes" = 1 ]
}

#------------------------------------------------------------------------------
# Arguments
#------------------------------------------------------------------------------

while [ $# -gt 0 ]; do
    case "$1" in
        -a|--agent|--agents) AGENTS="${2:-}"; shift 2 ;;
        --agent=*|--agents=*) AGENTS="${1#*=}"; shift ;;
        -s|--skills|--skill) SKILLS="${2:-}"; shift 2 ;;
        --skills=*|--skill=*) SKILLS="${1#*=}"; shift ;;
        --no-skill|--no-skills) SKILLS="none"; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -d|--dir) TARGET_DIR="${2:-}"; shift 2 ;;
        --dir=*) TARGET_DIR="${1#*=}"; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --list) LIST_ONLY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; printf '\nUnknown option: %s\n' "$1" >&2; exit 1 ;;
    esac
done

setup_output

cleanup() {
    keys_off
    if [ -n "$TMP_DIR" ]; then rm -rf "$TMP_DIR"; fi
    return 0
}
trap cleanup EXIT
trap 'keys_off; printf "\n"; exit 130' INT TERM

[ -d "$TARGET_DIR" ] || fail "Project directory not found: $TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"

#------------------------------------------------------------------------------
# Sources: a local checkout first, then a download of the book's repository
#------------------------------------------------------------------------------

script_dir=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [ -n "${CCIL_SOURCE:-}" ]; then
    SOURCE_DIR="$(cd "$CCIL_SOURCE" && pwd)"
elif [ -n "$script_dir" ] && [ -d "$script_dir/rules" ]; then
    SOURCE_DIR="$(cd "$script_dir/.." && pwd)"
else
    command -v tar >/dev/null 2>&1 || fail "tar is required."
    TMP_DIR="$(mktemp -d 2>/dev/null || mktemp -d -t ccil)"
    url="https://codeload.github.com/${REPO}/tar.gz/${REF}"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$TMP_DIR/source.tar.gz" || fail "Could not download $url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$TMP_DIR/source.tar.gz" "$url" || fail "Could not download $url"
    else
        fail "curl or wget is required."
    fi
    tar -xzf "$TMP_DIR/source.tar.gz" -C "$TMP_DIR"
    SOURCE_DIR="$(find "$TMP_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
fi

RULES_DIR="$SOURCE_DIR/ai-rules/rules"
SKILLS_SOURCE="$SOURCE_DIR/skills"
[ -d "$RULES_DIR" ] || fail "Rules not found in $RULES_DIR"

RULE_FILES=()
for file in "$RULES_DIR"/*.md; do
    RULE_FILES+=("$file")
done

AVAILABLE_SKILLS=""
for skill_file in "$SKILLS_SOURCE"/*/SKILL.md; do
    [ -f "$skill_file" ] || continue
    AVAILABLE_SKILLS="$AVAILABLE_SKILLS $(basename "$(dirname "$skill_file")")"
done
AVAILABLE_SKILLS="${AVAILABLE_SKILLS# }"

#------------------------------------------------------------------------------
# Front matter helpers
#------------------------------------------------------------------------------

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
        inside && $0 == "---" { inside = 0; next }
        !inside { print }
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

in_list() { # word list
    case " $2 " in *" $1 "*) return 0 ;; esac
    return 1
}

# normalize_choice ANSWER OPTIONS DEFAULT — turns "1,3" / "claude cursor" / "all" / "none" / "" into names
normalize_choice() {
    local answer options default token index option result=""
    answer="$(printf '%s' "$1" | tr ',' ' ' | tr '[:upper:]' '[:lower:]')"
    options="$2"
    default="$3"
    if [ -z "$(printf '%s' "$answer" | tr -d '[:space:]')" ]; then
        printf '%s' "$default"
        return 0
    fi
    for token in $answer; do
        case "$token" in
            all) printf '%s' "$options"; return 0 ;;
            none) printf ''; return 0 ;;
        esac
        index=0
        for option in $options; do
            index=$((index + 1))
            if [ "$token" = "$option" ] || [ "$token" = "$index" ]; then
                in_list "$option" "$result" || result="$result $option"
                continue 2
            fi
        done
        return 1
    done
    printf '%s' "${result# }"
}

#------------------------------------------------------------------------------
# Writers
#------------------------------------------------------------------------------

relative() { printf '%s' "${1#"$TARGET_DIR"/}"; }

write_file() { # path, content from stdin
    local path="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        cat >/dev/null
        return
    fi
    mkdir -p "$(dirname "$path")"
    cat >"$path"
}

remove_path() {
    local path="$1"
    [ -e "$path" ] || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        detail "would remove $(relative "$path")"
        return
    fi
    rm -rf "$path"
}

# Replace (or append) the managed block inside a shared file such as AGENTS.md.
upsert_block() { # path, block content from stdin
    local path="$1" content tmp
    content="$(cat)"
    if [ "$DRY_RUN" -eq 1 ]; then
        return
    fi
    mkdir -p "$(dirname "$path")"
    tmp="$(mktemp)"
    if [ -f "$path" ] && grep -qF "$MARK_START" "$path"; then
        printf '%s\n%s\n%s\n' "$MARK_START" "$content" "$MARK_END" >"$tmp.block"
        awk -v start="$MARK_START" -v end="$MARK_END" -v blockfile="$tmp.block" '
            BEGIN { while ((getline row < blockfile) > 0) text = text row "\n" }
            $0 == start { printf "%s", text; skipping = 1; next }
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
            printf '%s\n%s\n%s\n' "$MARK_START" "$content" "$MARK_END"
        } >"$tmp"
    fi
    mv "$tmp" "$path"
}

remove_block() {
    local path="$1" tmp
    [ -f "$path" ] && grep -qF "$MARK_START" "$path" || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        detail "would remove the managed block from $(relative "$path")"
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

#------------------------------------------------------------------------------
# Skills
#------------------------------------------------------------------------------

# skills_dir_for AGENT — where an integration looks for skills (empty when it has none)
skills_dir_for() {
    case "$1" in
        claude) printf '%s' "$TARGET_DIR/.claude/skills" ;;
        cursor) printf '%s' "$TARGET_DIR/.cursor/skills" ;;
        copilot) printf '%s' "$TARGET_DIR/.github/skills" ;;
        junie) printf '%s' "$TARGET_DIR/.junie/skills" ;;
        agents) printf '%s' "$TARGET_DIR/.agents/skills" ;;
        boost) printf '%s' "$TARGET_DIR/.ai/skills" ;;
        *) printf '' ;;
    esac
}

skill_selected() {
    in_list "$1" "$SKILLS"
}

install_skills() { # agent
    local dir skill
    dir="$(skills_dir_for "$1")"
    [ -n "$dir" ] && [ -n "$SKILLS" ] || return 0
    for skill in $SKILLS; do
        if [ "$DRY_RUN" -eq 0 ]; then
            rm -rf "${dir:?}/$skill"
            mkdir -p "$dir"
            cp -R "$SKILLS_SOURCE/$skill" "$dir/$skill"
        fi
        detail "skill $skill → $(relative "$dir")/$skill"
    done
}

uninstall_skills() { # agent
    local dir skill
    dir="$(skills_dir_for "$1")"
    [ -n "$dir" ] || return 0
    for skill in $AVAILABLE_SKILLS; do
        remove_path "$dir/$skill"
    done
}

#------------------------------------------------------------------------------
# Integrations
#------------------------------------------------------------------------------

agent_label() {
    case "$1" in
        claude) echo "Claude Code" ;;
        cursor) echo "Cursor" ;;
        copilot) echo "GitHub Copilot" ;;
        windsurf) echo "Windsurf" ;;
        devin) echo "Devin Desktop" ;;
        junie) echo "JetBrains Junie" ;;
        agents) echo "AGENTS.md" ;;
        gemini) echo "Gemini CLI" ;;
        boost) echo "Laravel Boost" ;;
    esac
}

agent_note() {
    local where
    case "$1" in
        claude) where=".claude/rules + skills" ;;
        cursor) where=".cursor/rules + skills" ;;
        copilot) where=".github/instructions + skills" ;;
        windsurf) where=".windsurf/rules" ;;
        devin) where=".devin/rules" ;;
        junie) where=".junie/AGENTS.md + skills" ;;
        agents) where="Codex, Zed, Amp and others + skills" ;;
        gemini) where="GEMINI.md" ;;
        boost) where=".ai/guidelines + skills, then boost:update" ;;
    esac
    if in_list "$1" "$DETECTED_AGENTS"; then where="$where · found in this project"; fi
    printf '%s' "$where"
}

skill_label() { printf '%s' "$1"; }

skill_summary() { # skill — first sentence of its description, shortened
    fm_value "$SKILLS_SOURCE/$1/SKILL.md" description | sed -E 's/^"//; s/"$//; s/ —.*//; s/\. .*//' \
        | awk '{ if (length($0) <= 60) { print; exit } text = substr($0, 1, 60); sub(/ [^ ]*$/, "", text); print text "..." }'
}

install_claude() {
    local dir="$TARGET_DIR/.claude/rules/$PREFIX" file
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
    ok "Claude Code  $(dim "${#RULE_FILES[@]} rules → .claude/rules/$PREFIX/")"
}

install_cursor() {
    local dir="$TARGET_DIR/.cursor/rules" file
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
    ok "Cursor  $(dim "${#RULE_FILES[@]} rules → .cursor/rules/$PREFIX-*.mdc")"
}

install_copilot() {
    local dir="$TARGET_DIR/.github/instructions" file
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
    ok "GitHub Copilot  $(dim "${#RULE_FILES[@]} rules → .github/instructions/")"
}

install_cascade() { # directory label (Windsurf / Devin Desktop share the format)
    local dir="$TARGET_DIR/$1" file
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
    ok "$2  $(dim "${#RULE_FILES[@]} rules → $1/")"
}

install_junie() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/.junie/AGENTS.md"
    ok "JetBrains Junie  $(dim "core rules → .junie/AGENTS.md, topics → ai-rules/")"
}

install_agents_md() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/AGENTS.md"
    ok "AGENTS.md  $(dim "core rules → AGENTS.md, topics → ai-rules/")"
}

install_gemini() {
    install_topic_files
    slim_rules files | upsert_block "$TARGET_DIR/GEMINI.md"
    ok "Gemini CLI  $(dim "core rules → GEMINI.md, topics → ai-rules/")"
}

# Laravel Boost merges every guideline into CLAUDE.md / AGENTS.md, so only the
# short always-on rules go there. The skill carries the full rule set on demand.
install_boost() {
    local mode="skill"
    if ! skill_selected clean-code-in-laravel; then
        mode="files"
        install_topic_files
    fi
    slim_rules "$mode" | write_file "$TARGET_DIR/.ai/guidelines/$PREFIX.md"
    ok "Laravel Boost  $(dim "core rules → .ai/guidelines/$PREFIX.md")"
    NEEDS_BOOST_UPDATE=1
}

# Topic files referenced from the slim AGENTS.md / GEMINI.md / Junie blocks.
TOPIC_FILES_WRITTEN=0
install_topic_files() {
    local file
    [ "$TOPIC_FILES_WRITTEN" -eq 1 ] && return 0
    TOPIC_FILES_WRITTEN=1
    for file in "${RULE_FILES[@]}"; do
        write_file "$TARGET_DIR/ai-rules/$(basename "$file")" <"$file"
    done
}

# Removes the ai-rules/ copies once nothing installed by this script points at them.
remove_topic_files() {
    local f
    for f in "$TARGET_DIR/AGENTS.md" "$TARGET_DIR/GEMINI.md" "$TARGET_DIR/.junie/AGENTS.md"; do
        if [ -f "$f" ] && grep -qF "$MARK_START" "$f"; then
            return 0
        fi
    done
    f="$TARGET_DIR/.ai/guidelines/$PREFIX.md"
    if [ -f "$f" ] && grep -qF '`ai-rules/' "$f"; then
        return 0
    fi
    for f in "${RULE_FILES[@]}"; do
        remove_path "$TARGET_DIR/ai-rules/$(basename "$f")"
    done
    rmdir "$TARGET_DIR/ai-rules" 2>/dev/null || true
}

uninstall_target() {
    local f
    case "$1" in
        claude) remove_path "$TARGET_DIR/.claude/rules/$PREFIX" ;;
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
            remove_path "$TARGET_DIR/.ai/guidelines/$PREFIX" ;;
    esac
    uninstall_skills "$1"
    ok "$(agent_label "$1")  $(dim 'removed')"
}

detect_agents() {
    local found=""
    { [ -d "$TARGET_DIR/.claude" ] || [ -f "$TARGET_DIR/CLAUDE.md" ]; } && found="$found claude"
    [ -d "$TARGET_DIR/.cursor" ] && found="$found cursor"
    { [ -f "$TARGET_DIR/.github/copilot-instructions.md" ] || [ -d "$TARGET_DIR/.github/instructions" ]; } && found="$found copilot"
    [ -d "$TARGET_DIR/.windsurf" ] && found="$found windsurf"
    [ -d "$TARGET_DIR/.devin" ] && found="$found devin"
    [ -d "$TARGET_DIR/.junie" ] && found="$found junie"
    [ -f "$TARGET_DIR/AGENTS.md" ] && found="$found agents"
    [ -f "$TARGET_DIR/GEMINI.md" ] && found="$found gemini"
    [ -d "$TARGET_DIR/.ai/guidelines" ] && found="$found boost"
    printf '%s' "${found# }"
}

labels_for() { # names — "Claude Code, Cursor"
    local name out=''
    for name in $1; do out="$out, $(agent_label "$name")"; done
    printf '%s' "${out#, }"
}

can_prompt() {
    [ "$ASSUME_YES" -eq 0 ] && [ "$UNINSTALL" -eq 0 ] && (exec </dev/tty) 2>/dev/null
}

#------------------------------------------------------------------------------
# Main
#------------------------------------------------------------------------------

if [ "$LIST_ONLY" -eq 1 ]; then
    printf 'Rules:\n'
    for file in "${RULE_FILES[@]}"; do
        printf '  %-34s %s\n' "$(rule_name "$file")" "$(fm_value "$file" description)"
    done
    printf '\nSkills:\n'
    for skill in $AVAILABLE_SKILLS; do
        printf '  %-34s %s\n' "$skill" "$(skill_summary "$skill")"
    done
    exit 0
fi

# Tools found in the project are labelled in the list, not ticked: Laravel Boost
# and other tools create AGENTS.md or .junie for you, which says nothing about
# what you use.
DETECTED_AGENTS="$(detect_agents)"
DEFAULT_SELECTION="$DEFAULT_AGENTS"
NEEDS_BOOST_UPDATE=0

banner
if [ "$UNINSTALL" -eq 1 ]; then intro 'Remove AI rules'; else intro 'Install AI rules'; fi

project_note="$TARGET_DIR"
tilde='~'
case "$project_note" in "$HOME"/*) project_note="$tilde/${project_note#"$HOME"/}" ;; esac
terminal_width
if [ "${#project_note}" -gt "$((COLS - 8))" ] && [ "$COLS" -gt 20 ]; then
    project_note="...${project_note: -$((COLS - 11))}"
fi
answered 'Project' "$project_note"
if [ ! -f "$TARGET_DIR/artisan" ] && [ "$UNINSTALL" -eq 0 ]; then
    line "$C_YELLOW${S_WARN} No artisan file here. Is this a Laravel project? Installing anyway.$C_RESET"
fi
if [ "$DRY_RUN" -eq 1 ]; then
    line "$C_YELLOW${S_WARN} Dry run: nothing will be written.$C_RESET"
fi

# Integrations
if [ -z "$AGENTS" ]; then
    if can_prompt; then
        multiselect 'Which integrations do you want to install?' "$MENU_AGENTS" "$DEFAULT_SELECTION" agent_label agent_note 1
        AGENTS="$PICKED"
        agents_note='For Codex, Zed, Amp and other agents'
        if in_list agents "$DETECTED_AGENTS"; then
            agents_note="$agents_note · keeps what is already in it"
        fi
        if confirm 'Also add the rules to AGENTS.md?' "$agents_note" no; then
            AGENTS="$AGENTS agents"
        fi
    elif [ "$UNINSTALL" -eq 1 ]; then
        AGENTS="${DETECTED_AGENTS:-$DEFAULT_AGENTS}"
    else
        AGENTS="$DEFAULT_SELECTION"
    fi
elif [ "$AGENTS" = "all" ]; then
    AGENTS="$ALL_AGENTS"
fi
AGENTS="$(printf '%s' "$AGENTS" | tr ',' ' ')"
[ -n "$(printf '%s' "$AGENTS" | tr -d '[:space:]')" ] || fail "No integrations selected."
for agent in $AGENTS; do
    in_list "$agent" "$ALL_AGENTS" || fail "Unknown integration: $agent. Choose from: $ALL_AGENTS, all."
done
if [ "$LAST_BLOCK" != answer ]; then answered 'Integrations' "$(labels_for "$AGENTS")"; fi

# Skills
SKILL_AGENTS=""
for agent in $AGENTS; do
    [ -n "$(skills_dir_for "$agent")" ] && SKILL_AGENTS="$SKILL_AGENTS $agent"
done
SKILL_AGENTS="${SKILL_AGENTS# }"

if [ "$UNINSTALL" -eq 0 ] && [ -n "$SKILL_AGENTS" ] && [ -n "$AVAILABLE_SKILLS" ]; then
    if [ -z "$SKILLS" ] && can_prompt; then
        if [ "$AVAILABLE_SKILLS" = "clean-code-in-laravel" ]; then
            if confirm 'Would you like to install the Clean Code in Laravel skill?' "Builds, refactors and reviews code with the book's rules · for $(labels_for "$SKILL_AGENTS")"; then
                SKILLS="$AVAILABLE_SKILLS"
            else
                SKILLS=""
            fi
        else
            multiselect 'Which skills do you want to add?' "$AVAILABLE_SKILLS" "$AVAILABLE_SKILLS" skill_label skill_summary 0
            SKILLS="$PICKED"
        fi
    else
        case "$SKILLS" in
            '' | all) SKILLS="$AVAILABLE_SKILLS" ;;
            none) SKILLS="" ;;
            *) SKILLS="$(normalize_choice "$SKILLS" "$AVAILABLE_SKILLS" "")" || fail "Unknown skill in --skills. Available: $AVAILABLE_SKILLS" ;;
        esac
        answered 'Skills' "${SKILLS:-None}"
    fi
elif [ "$UNINSTALL" -eq 0 ]; then
    SKILLS=""
fi

# Work
if [ "$UNINSTALL" -eq 1 ]; then
    section 'Removing'
else
    section 'Installing'
fi

CLEAN_TOPICS=0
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
        windsurf) install_cascade ".windsurf/rules" "Windsurf" ;;
        devin) install_cascade ".devin/rules" "Devin Desktop" ;;
        junie) install_junie ;;
        agents) install_agents_md ;;
        gemini) install_gemini ;;
        boost) install_boost ;;
    esac
    install_skills "$agent"
done

if [ "$UNINSTALL" -eq 1 ] && [ "$CLEAN_TOPICS" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
    remove_topic_files
fi

if [ "$UNINSTALL" -eq 1 ]; then
    outro "Done. The rules and skills are gone."
    exit 0
fi

next_steps=("Commit the new files so your whole team, and every agent, shares them.")
if [ "$NEEDS_BOOST_UPDATE" -eq 1 ]; then
    next_steps+=("Run $(accent 'php artisan boost:update') so Boost picks up the rules.")
fi
if skill_selected clean-code-in-laravel && in_list claude "$AGENTS"; then
    next_steps+=("In Claude Code, try $(accent '/clean-code-in-laravel review app/Http/Controllers')")
fi
box 'Next steps' "${next_steps[@]}"
outro "Done. Happy clean coding."
