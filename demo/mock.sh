#!/usr/bin/env bash
# Builds a throwaway tmux server (socket "tmux-claude-demo") full of fake Claude Code windows,
# runs the pickers inside it, and writes demo/picker.png, demo/new.png and demo/grep.png. Never touches your real
# server or your data: HOME, CLAUDE_CONFIG_DIR and the XDG dirs point at a temp dir with fake transcripts
# (model + context size) and a fake list of earlier project roots.
set -e
here=$(cd "$(dirname "$0")" && pwd); root=$(dirname "$here")
T="tmux -L tmux-claude-demo -f /dev/null"
$T kill-server 2>/dev/null || true
demo=$(mktemp -d); trap 'rm -rf "$demo"' EXIT
export HOME=$demo/home CLAUDE_CONFIG_DIR=$demo/claude XDG_CACHE_HOME=$demo/cache XDG_STATE_HOME=$demo/state TMUX_CLAUDE_STATE_DIR=$demo/state/tmux-claude
mkdir -p "$HOME/src"/{api-gateway,web-shop,infra-live,billing,mobile-app,design-system} "$HOME/notes" "$CLAUDE_CONFIG_DIR/projects/demo" "$XDG_CACHE_HOME/tmux-claude"
now=$(date +%s)
for r in billing mobile-app design-system; do echo "$((now - 86400 * ${#r}))	$HOME/src/$r"; done > "$XDG_CACHE_HOME/tmux-claude/roots"   # closed earlier
echo "$((now - 400000))	$HOME/notes" >> "$XDG_CACHE_HOME/tmux-claude/roots"
fc="$here/fake-claude.sh"; n=0
mk() { # session dir model ctx-tokens window-title state body...
  local s=$1 d=$HOME/src/$2 m=$3 c=$4 t=$5 st=$6 sid id; shift 6
  if $T has-session -t "$s" 2>/dev/null; then id=$($T new-window -d -P -F '#{window_id}' -t "$s" -c "$d" "$fc" "$t" "$st" "$@")
  else id=$($T new-session -d -P -F '#{window_id}' -s "$s" -x 110 -y 32 -c "$d" "$fc" "$t" "$st" "$@"); fi
  n=$((n + 1)); sid=00000000-0000-4000-8000-$(printf '%012d' $n); $T set -p -t "$id" @claude_session "$sid"
  printf '{"type":"user","message":{"role":"user","content":"%s"},"timestamp":"%s"}\n{"type":"assistant","message":{"model":"claude-%s","usage":{"input_tokens":3,"cache_creation_input_tokens":900,"cache_read_input_tokens":%d,"output_tokens":400}},"timestamp":"%s"}\n' \
    "$t" "$(date -u -d "@$((now - n * 211))" +%FT%TZ)" "$m" $((c - 1303)) "$(date -u -d "@$((now - n * 211 + 30))" +%FT%TZ)" > "$CLAUDE_CONFIG_DIR/projects/demo/$sid.jsonl"
}
mk api   api-gateway opus-5-5   84000  "Rate limiter for public API"      busy  "● Added token bucket in middleware/ratelimit.go" "  Running go test ./... (3 packages)"
mk api   api-gateway fable-5-2  312000 "Fix flaky upload test"            wait  "● The test races the temp dir cleanup. Patched with t.Cleanup." "  Soak run (200 iterations) is in a background shell."
mk api   api-gateway opus-5-5   41000  "Migrate sessions table"           idle  "● Migration 0042 written. Dry run against staging hit the 30s statement timeout," "  retry with a smaller batch size?"
mk web   web-shop    sonnet-5-5 23000  "Dark mode toggle"                 idle  "● Done. Theme persists in localStorage, respects prefers-color-scheme."
mk web   web-shop    fable-5-2  436000 "Checkout page timeout errors"     busy  "● Reproduced: fetch to /api/cart hits the 10s client timeout with >50 items." "  Profiling the serializer now."
mk web   web-shop    opus-5-5   67000  "Bundle size audit"                ask   "● lodash full import in 3 files. Switching to lodash-es saves 71 KB." "" "  Bash(npm uninstall lodash && npm install lodash-es)"
mk infra infra-live  haiku-5-5  12000  "Terraform drift in prod VPC"      idle  "● Drift: 2 security group rules added by hand. Plan to import them attached."
mk infra infra-live  opus-5-5   158000 "Alert on p99 latency"             busy  "● Writing the PromQL rule and a runbook link. Timeout threshold 800ms."
mk infra infra-live  sonnet-5-5 95000  "Rotate database credentials"      idle  "● Rotated. Old password revoked, 0 failed connections in the last 10 min."
sleep 1
$T run-shell "$root/tmux-claude.tmux"
i=0
for w in infra:2 web:1 api:0 api:2 web:0 infra:0 api:1 web:2 infra:1; do
  $T set -w -t "$w" @visited $((now - i * 97)); $T set -w -t "$w" automatic-rename off \; set -w -t "$w" automatic-rename on; i=$((i+1))
done
sleep 1
shoot() { # name cmd keys...
  local name=$1 cmd=$2; shift 2
  $T new-window -t api -n tmux-claude -c "$HOME/src/api-gateway" "$cmd"; sleep 1.5
  for k in "$@"; do $T send-keys -t api:tmux-claude "$k"; sleep 0.8; done; sleep 1   # let the last preview render
  $T capture-pane -p -e -t api:tmux-claude | sed -e 's/[[:space:]]*$//' | python3 "$here/ansi2png.py" "$here/$name.png"
  $T kill-window -t api:tmux-claude
}
shoot picker "$root/bin/tmux-claude-win" Up          # off the picker's own window, so the preview shows a Claude screen
shoot new    "$root/bin/tmux-claude-win" Up C-b w n
shoot grep   "$root/bin/tmux-claude-grep" "timeout"
$T kill-server
echo "wrote $here/picker.png $here/new.png $here/grep.png"
