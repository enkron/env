#!/usr/bin/env bash
# Claude Code status line.
# Reads session JSON on stdin and prints one line with model, cwd, git branch,
# context-window usage (with threshold colors), session cost and duration,
# lines changed, rate/spend limits, prompt-cache health, and reasoning effort.
# Optional segments are dropped from the right when the line would not fit.
# Field reference: https://code.claude.com/docs/en/statusline
#
# Since v2.1.336 context_window.used_percentage is measured against the
# auto-compact window (~400k on 1M models), not context_window_size. The
# payload does not carry that window, so it is derived from the percentage.

shopt -s extglob
export LC_ALL=en_US.UTF-8 # ${#s} must count characters, not bytes

input=$(cat)

RED=$'\033[31m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
BLUE=$'\033[34m'
MAGENTA=$'\033[35m'
CYAN=$'\033[36m'
GREY=$'\033[90m'
ACCENT=$'\033[38;2;57;114;168m'
BOLD=$'\033[1m'
RESET=$'\033[0m'

# One jq pass; @sh quotes every value for eval.
eval "$(jq -r '
    .context_window as $cw
    | ($cw.total_input_tokens // 0) as $tin
    | ($cw.context_window_size // 200000) as $size
    | ($cw.used_percentage) as $pct
    # Window the percentage refers to. The percentage is a rounded integer,
    # so only trust the estimate once it is large enough, and snap it to 25k.
    | (if $pct == null or $pct < 20 or $tin == 0 then null
       else ($tin * 100 / $pct / 25000 | round * 25000) end) as $est
    | (if $est != null and $est >= $size * 0.95 then $size else $est end) as $win
    | @sh "MODEL=\(.model.display_name // "claude")",
      @sh "DIR=\(.workspace.current_dir // .cwd // "")",
      @sh "WORKTREE=\(.workspace.git_worktree // "")",
      @sh "PCT=\($pct // 0 | floor)",
      @sh "CTX_USED=\($tin)",
      @sh "CTX_SIZE=\($size)",
      @sh "CTX_WIN=\($win // "")",
      @sh "COST=\(.cost.total_cost_usd // 0)",
      @sh "DURATION_MS=\(.cost.total_duration_ms // 0 | floor)",
      @sh "LINES_ADDED=\(.cost.total_lines_added // 0)",
      @sh "LINES_REMOVED=\(.cost.total_lines_removed // 0)",
      @sh "FIVE_H=\(.rate_limits.five_hour.used_percentage // "")",
      @sh "WEEK=\(.rate_limits.seven_day.used_percentage // "")",
      @sh "SPEND=\(.rate_limits.spend_limit.used_percentage // "")",
      @sh "CACHE_WARM=\(.prompt_cache.warm // "")",
      @sh "CACHE_HIT=\(.prompt_cache.hit_ratio // "")",
      @sh "STYLE=\(.output_style.name // "")",
      @sh "EFFORT=\(.effort.level // "")"
' <<<"$input")"

BRANCH=$(git -C "$DIR" branch --show-current 2>/dev/null || true)

if   (( PCT >= 90 )); then BAR_COLOR="$RED"
elif (( PCT >= 70 )); then BAR_COLOR="$YELLOW"
else                       BAR_COLOR="$GREEN"
fi

BAR_WIDTH=10
FILLED=$((PCT * BAR_WIDTH / 100))
(( FILLED > BAR_WIDTH )) && FILLED=$BAR_WIDTH
EMPTY=$((BAR_WIDTH - FILLED))
BAR=""
(( FILLED > 0 )) && { printf -v F "%${FILLED}s" ''; BAR="${F// /▓}"; }
(( EMPTY  > 0 )) && { printf -v E "%${EMPTY}s"  ''; BAR="${BAR}${E// /░}"; }

human_tokens() {
    awk -v n="$1" 'BEGIN {
        if (n >= 1000000)      { v = n/1000000; printf (v == int(v) ? "%dM" : "%.1fM"), v }
        else if (n >= 1000)    { printf "%dk", n/1000 }
        else                   { printf "%d",  n }
    }'
}

# Tokens against the window the percentage is of: exact when that is the
# full window, "~" when estimated, bare count while it cannot be estimated.
CTX_TOKENS=$(human_tokens "$CTX_USED")
if [ "$CTX_WIN" = "$CTX_SIZE" ]; then
    CTX_TOKENS="${CTX_TOKENS}/$(human_tokens "$CTX_SIZE")"
elif [ -n "$CTX_WIN" ]; then
    CTX_TOKENS="${CTX_TOKENS}/~$(human_tokens "$CTX_WIN")"
fi

DURATION_SEC=$((DURATION_MS / 1000))

# Segments, highest priority first; optional ones are dropped from the end.
CORE="${ACCENT}❯${RESET} ${CYAN}${MODEL}${RESET} ${BOLD}${DIR##*/}${RESET}"
[ -n "$BRANCH" ] && CORE+=" ${GREY}(${RESET}${BLUE}${BRANCH}${RESET}${GREY})${RESET}"
[ -n "$WORKTREE" ] && CORE+=" ${GREY}wt:${RESET}${MAGENTA}${WORKTREE}${RESET}"
CORE+=" ${BAR_COLOR}${BAR}${RESET} ${PCT}% ${GREY}${CTX_TOKENS}${RESET}"

SEGS=()
SEGS+=("${YELLOW}$(printf '$%.2f' "$COST")${RESET}")
SEGS+=("${GREY}$(printf '%dm%02ds' $((DURATION_SEC / 60)) $((DURATION_SEC % 60)))${RESET}")

if (( LINES_ADDED > 0 || LINES_REMOVED > 0 )); then
    SEGS+=("${GREEN}+${LINES_ADDED}${RESET}${GREY}/${RESET}${RED}-${LINES_REMOVED}${RESET}")
fi

LIMITS=""
[ -n "$FIVE_H" ] && LIMITS=$(printf '5h:%.0f%%' "$FIVE_H")
[ -n "$WEEK"   ] && LIMITS="${LIMITS:+$LIMITS }$(printf '7d:%.0f%%' "$WEEK")"
[ -n "$SPEND"  ] && LIMITS="${LIMITS:+$LIMITS }$(printf 'spend:%.0f%%' "$SPEND")"
[ -n "$LIMITS" ] && SEGS+=("${GREY}${LIMITS}${RESET}")

if [ -n "$CACHE_HIT" ]; then
    CACHE_COLOR="$YELLOW"
    [ "$CACHE_WARM" = "true" ] && CACHE_COLOR="$GREEN"
    SEGS+=("${CACHE_COLOR}cache:$(awk -v r="$CACHE_HIT" 'BEGIN { printf "%.0f", r * 100 }')%${RESET}")
fi

[ -n "$STYLE" ] && [ "$STYLE" != "default" ] && SEGS+=("${MAGENTA}${STYLE}${RESET}")
[ -n "$EFFORT" ] && SEGS+=("${MAGENTA}${EFFORT}${RESET}")

visible_len() {
    local s="${1//$'\033'\[*([0-9;])m/}"
    echo "${#s}"
}

# The docs ask for at least four columns of slack below the terminal width.
MAX=$(( ${COLUMNS:-200} - 4 ))
LINE="$CORE"
for seg in "${SEGS[@]}"; do
    (( $(visible_len "$LINE $seg") > MAX )) && break
    LINE+=" $seg"
done

printf '%s\n' "$LINE"
