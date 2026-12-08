#!/usr/bin/env bash
# Arrange a tmux window's panes into a Claude-friendly grid.
#
#   grid.sh WINDOW_ID PANE_ID [N|auto]
#
# auto (the tmux hooks): do nothing if the window is pinned (@grid-manual, set by Prefix -).
# Otherwise (Prefix =, the Grid menu) clear the pin and re-grid.
# With N, first add panes (in PANE_ID's directory) until the window has N.
# Never closes panes: if there are more than N, it says so and you close them (Prefix x).
# Then it lays out the panes by count:
#   1 -> 1x1   2 -> 2x1   3 -> 3x1   4 -> 2x2   5 -> 3+2   6 -> 3x2   7+ -> tmux "tiled"
set -u
win=$1 pane=$2 target=${3:-}

count() { tmux display -p -t "$win" '#{window_panes}' 2>/dev/null; }

n=$(count) || exit 0          # window already gone (e.g. its last pane exited)
[[ -n $n ]] || exit 0

if [[ $target == auto ]]; then
    [[ -n $(tmux show-options -wqv -t "$win" @grid-manual) ]] && exit 0
    target=
else
    tmux set-option -wu -t "$win" @grid-manual
fi

if [[ -n $target ]]; then
    dir=$(tmux display -p -t "$pane" '#{pane_current_path}' 2>/dev/null) || dir=$HOME
    while (( n < target )); do
        # Re-tile between splits so panes never get too small to split.
        tmux split-window -d -t "$win" -c "$dir" \; select-layout -t "$win" tiled || break
        n=$(count)
    done
    if (( n > target )); then
        tmux display-message -d 4000 "Grid: $n panes, $((n - target)) more than $target. Close extras with Prefix x."
    fi
fi

case $n in
    1|2|3) tmux select-layout -t "$win" even-horizontal; exit ;;
    4)     cols=2 ;;
    5|6)   cols=3 ;;
    *)     tmux select-layout -t "$win" tiled; exit ;;
esac

# Two rows: build a tmux layout string. Panes fill the top row left to right, then the bottom.
read -r W H < <(tmux display -p -t "$win" '#{window_width} #{window_height}')
ids=( $(tmux list-panes -t "$win" -F '#{s/%//:pane_id}') )   # no mapfile: macOS ships bash 3.2

# row Y HEIGHT FIRST COUNT -> one row's layout cell
row() {
    local y=$1 h=$2 first=$3 m=$4
    if (( m == 1 )); then
        printf '%dx%d,0,%d,%s' "$W" "$h" "$y" "${ids[first]}"
        return
    fi
    local avail=$(( W - (m - 1) )) x=0 i w out=""
    for (( i = 0; i < m; i++ )); do
        w=$(( avail / m + (i < avail % m ? 1 : 0) ))
        out+="${out:+,}${w}x${h},${x},${y},${ids[first + i]}"
        x=$(( x + w + 1 ))
    done
    printf '%dx%d,0,%d{%s}' "$W" "$h" "$y" "$out"
}

h1=$(( (H - 1 + 1) / 2 )) h2=$(( (H - 1) / 2 ))
body="${W}x${H},0,0[$(row 0 "$h1" 0 "$cols"),$(row $(( h1 + 1 )) "$h2" "$cols" $(( n - cols )))]"

# tmux's layout checksum (layout_checksum in layout-custom.c).
csum=0
for (( i = 0; i < ${#body}; i++ )); do
    printf -v c '%d' "'${body:i:1}"
    csum=$(( ((csum >> 1) + ((csum & 1) << 15) + c) & 0xffff ))
done

tmux select-layout -t "$win" "$(printf '%04x' "$csum"),$body"
