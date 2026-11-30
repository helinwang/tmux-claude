#!/usr/bin/env bash
# tmux-claude plugin entry. Load from ~/.tmux.conf:
#   run-shell ~/path/to/tmux-claude/tmux-claude.tmux        (manual)
#   set -g @plugin 'helinwang/tmux-claude'              (TPM)
# Options (set before the run-shell / TPM line):
#   @tmux_claude_key_win   w    fuzzy window picker
#   @tmux_claude_key_grep  g    grep every pane's scrollback
#   @tmux_claude_key_last  b    jump to previously visited window (across sessions)
#   @tmux_claude_key_tree  W    native choose-tree without duplicated title
#   @tmux_claude_rename    on   window name = Claude Code task title
#   @tmux_claude_status    off  status bar = current window's model + context size + state counts (red needs you, yellow busy, cyan waiting on a background agent/shell); hides window list + session name
#   @tmux_claude_status_style  fg=colour232,bg=colour252  status-style set with @tmux_claude_status (none = leave yours)
#   @tmux_claude_cmd       claude  command ctrl-n / the picker's new-window page (ctrl-b w n) runs; @tmux_claude_cmd_alt (claude --model fable) after f
#   @tmux_claude_persist   off  snapshot named sessions; `tmux new -As NAME` after a reboot restores NAME (see README)
dir=$(cd "$(dirname "$0")" && pwd)
opt() { local v; v=$(tmux show -gqv "$1"); printf '%s' "${v:-$2}"; }

tmux bind "$(opt @tmux_claude_key_win w)"  display-popup -E -B -w 100% -h 100% -e "TMUX_CLAUDE_CLIENT=#{client_tty}" "$dir/bin/tmux-claude-win"
tmux bind "$(opt @tmux_claude_key_grep g)" display-popup -E -w 90% -h 80% -e "TMUX_CLAUDE_CLIENT=#{client_tty}" "$dir/bin/tmux-claude-grep"
tmux bind "$(opt @tmux_claude_key_last b)" run-shell -b "TMUX_CLAUDE_CLIENT=#{client_tty} $dir/bin/tmux-claude-win --last"
tmux bind "$(opt @tmux_claude_key_tree W)" choose-tree -Zw -F '#{?pane_format,#{pane_current_command}#{?pane_active,*,}:#{pane_title},#{?window_format,#{window_name}#{window_flags},#{session_windows} windows#{?session_attached, (attached),}}}'

# last-visited stamp, used for picker order and the back key
tmux set -g focus-events on
persist=$([ "$(opt @tmux_claude_persist off)" = on ] && echo "; $dir/bin/tmux-claude-persist save")
tmux set-hook -g pane-focus-in "run-shell -b \"tmux set -w -t #{window_id} @visited \$(date +%s)$persist\""
if [ -n "$persist" ]; then
  for h in window-renamed window-linked window-unlinked session-renamed client-detached; do
    tmux set-hook -g $h "run-shell -b '$dir/bin/tmux-claude-persist save'"
  done
  tmux set-hook -g session-created "run-shell -b '$dir/bin/tmux-claude-persist restore #{hook_session_name}'"
fi

[ "$(opt @tmux_claude_rename on)" = on ] && tmux set -gw automatic-rename-format '#{?pane_title,#{s/^✳ //:pane_title},#{pane_current_command}}'

if [ "$(opt @tmux_claude_status off)" = on ]; then
  # no window list or session name: titles are too long to fit, indexes say nothing; the picker shows both. Right side = counts
  tmux set -g window-status-format ''
  tmux set -g window-status-current-format ''
  tmux set -g window-status-separator ''
  tmux set -g status-left ''
  tmux set -g window-status-current-style default
  style=$(opt @tmux_claude_status_style 'fg=colour232,bg=colour252')   # explicit colors: readable on light and dark terminal themes; 'none' keeps yours
  [ "$style" = none ] || tmux set -g status-style "$style"
  tmux set -g status-right-length 70
  tmux set -g status-right "#($dir/bin/tmux-claude-ctx #{@claude_session}) #($dir/bin/tmux-claude-state --set --counts${persist:+$persist >/dev/null})"   # current window's context size, then counts; status refresh doubles as periodic snapshot
fi
exit 0
