# tmux-claude

Running twenty [Claude Code](https://docs.anthropic.com/en/docs/claude-code) sessions in tmux
windows all named `claude`? tmux-claude names each window after its task, shows which ones are
busy, idle, or waiting on a background agent or shell, and gives you Emacs-style buffer navigation
over all of them: fuzzy switch, grep every scrollback, jump back.

Everything except the busy/idle detection is plain tmux and works for any window.

- **`prefix w`** – fuzzy window picker (think `ivy-switch-buffer`). Type to narrow, Enter to jump.
  Rows show session, what Claude is doing (`●` busy, `◐` waiting on a background agent or shell, `○` idle, `?` needs you), task name, model (`opus-5.5`, `fable-5.2`, … from the window's Claude transcript), context size (`89k`, tokens in the window now, the number `/context` shows; yellow from 250k, red from 400k), and age.
  Windows waiting on a question (`?`) come first, the rest by last visited; the current window is dimmed and starts under the cursor, so Enter alone just closes the picker. Filter with `alt-n` / `alt-b` / `alt-w` / `alt-i` / `alt-a`; `alt-m` cycles through the models in use (or just type `fable`),
  `ctrl-b w` opens a sort menu in the preview pane: `l` last visited (default), `r` recency (last message in the Claude session), `m` model (fable, opus, sonnet, haiku), `t` context size; picking the current sort again reverses it and the choice sticks across opens; `esc` (or `ctrl-g`, no tmux escape delay) cancels the menu,
  kill with `ctrl-x`, `ctrl-n` opens a new window in the highlighted window's directory and starts `claude`,
  The menu's second column, `c` compact, runs handoff + compact on the highlighted window: types `write handoff before compact`, waits for the turn to end, types `/compact`, waits, then types `read handoff, we just did compact` (messages: `@tmux_claude_handoff_msg`, `@tmux_claude_resume_msg`; stops if a prompt needs you). `u` types `/usage` in the highlighted window and switches to it. `n` opens a new-window page: every project root (git toplevel, else the directory) of open windows, and of closed windows and sessions seen before (kept in `~/.cache/tmux-claude/roots`, plus persist snapshots), most recently visited first, keyed `q w e r t y …`; the key opens a window there and runs `@tmux_claude_cmd` (default `claude`), or `@tmux_claude_cmd_alt` (default `claude --model fable`) after `f` toggles it; `esc` or Enter goes back to the menu.
- **`prefix g`** – grep the scrollback of *every* pane at once (think `multi-occur` / `counsel-rg`).
  Live results with context preview. Enter jumps to that window and scrolls to the line.
- **`prefix b`** – back to the previously visited window, across sessions.
- **Window names = Claude's task title.** Claude Code writes the task summary into the pane title;
  tmux-claude makes the window name follow it, so every native tmux picker shows
  "Fix flaky upload test" instead of `claude`.
- **Optional status bar**: current window's model and context size (`opus-5.5 ctx 80k`), then
  per-state counts: `●` busy (yellow), `◐` waiting on a background agent/shell/monitor (cyan), `○` idle,
  `⏸` restored and waiting for Enter, `?` needs you (red, rightmost).
- **Optional persistence**: named sessions survive a reboot or a dead tmux server. `tmux new -As NAME`
  brings every window back with its name, directory and Claude conversation (`claude --resume`).

![window picker](demo/picker.png)

![new window in a project root](demo/new.png)

![grep all panes](demo/grep.png)

Screenshots are generated from mock data by `demo/mock.sh` on a throwaway tmux server (fake transcripts, home and cache; nothing from yours).

## Requirements

tmux ≥ 3.3 (`display-popup -e`), [fzf](https://github.com/junegunn/fzf) ≥ 0.36, [ripgrep](https://github.com/BurntSushi/ripgrep) ≥ 13, bash, awk.

## Install

With [TPM](https://github.com/tmux-plugins/tpm):

```tmux
set -g @tmux_claude_status on          # optional, see below
set -g @plugin 'helinwang/tmux-claude'
```

Manually:

```sh
git clone https://github.com/helinwang/tmux-claude ~/.tmux/tmux-claude
```

```tmux
# ~/.tmux.conf
set -g @tmux_claude_status on          # optional
run-shell ~/.tmux/tmux-claude/tmux-claude.tmux
```

Then `tmux source-file ~/.tmux.conf`. No restart needed. Existing windows pick up the new
naming on their next title change; to rename them all right away:

```sh
for w in $(tmux list-windows -a -F '#{session_name}:#{window_index}'); do
  tmux set -w -t "$w" automatic-rename off \; set -w -t "$w" automatic-rename on
done
```

## Options

Set before the `run-shell` / `@plugin` line.

| option                  | default | effect                                                                 |
|-------------------------|---------|------------------------------------------------------------------------|
| `@tmux_claude_key_win`  | `w`     | window picker                                                          |
| `@tmux_claude_key_grep` | `g`     | grep all panes                                                         |
| `@tmux_claude_key_last` | `b`     | previously visited window                                              |
| `@tmux_claude_key_tree` | `W`     | native `choose-tree`, with the duplicated title suffix removed         |
| `@tmux_claude_rename`   | `on`    | window name follows the pane title                                     |
| `@tmux_claude_status`   | `off`   | rewrite `window-status-format` / `status-right` with states, counts, and the current window's context size; hides the window list and session name |
| `@tmux_claude_status_style` | `fg=colour232,bg=colour252` | `status-style` applied with the status bar (high contrast on light or dark themes); `none` keeps yours |
| `@tmux_claude_cmd`      | `claude` | command `ctrl-n` and the new-window page run (e.g. a shell alias) |
| `@tmux_claude_cmd_alt`  | `claude --model fable` | command the new-window page runs after `f` |
| `@tmux_claude_persist`  | `off`   | snapshot named sessions and restore them by name, see below              |

Environment: `TMUX_CLAUDE_GREP_LINES` (default 5000) lines of scrollback per pane for `prefix g`.

## Surviving a reboot

tmux keeps sessions in memory; Claude Code keeps every conversation on disk. With
`@tmux_claude_persist on`, tmux-claude bridges the two:

```tmux
set -g @tmux_claude_persist on
```

```sh
~/.tmux/tmux-claude/bin/tmux-claude-persist install-hook   # once; TPM path: ~/.tmux/plugins/tmux-claude
```

`install-hook` adds a `SessionStart` hook to `~/.claude/settings.json` so each Claude pane records its
session id (Claude cannot be asked for it from outside). Claude sessions already running pick it up on
their next `/clear` or restart; until then they restore via `claude --resume` with Claude's own
session picker.

What happens:

- **Save.** Every named session is written to `~/.local/state/tmux-claude/NAME.tsv` on every
  window change (and every status refresh when the status bar is on): window index, name,
  directory, Claude session id, visit order, and the exact command line Claude was started with.
  The previous copy is kept as `.bak`. Auto-named sessions (`0`, `1`, … from a bare `tmux`) are
  never saved, so a throwaway `tmux` is just that.
- **Restore.** After a reboot, `tmux new -As NAME` (attach or create) recreates `NAME`, tmux fires
  `session-created`, and tmux-claude fills in the windows from `NAME.tsv`. A session is only filled
  while it is fresh (one window, a shell), and it is only ever written by a session of the same name,
  so a fresh `NAME` cannot clobber its own snapshot and a different name never touches it.
- **Resume, lazily.** Each restored Claude window runs a placeholder (`⏸` in the picker and status
  bar) showing the task name; **Enter** starts Claude with the saved flags plus `--resume <id>`,
  **q** closes it. Forty windows restore in a second and cost nothing until you visit them.
  Plain shell windows come back as shells in their directory.
- **Lost**: the turn that was running, scrollback, pane splits.

```sh
tmux-claude-persist ls            # what is saved
tmux-claude-persist forget NAME   # drop a snapshot (e.g. you killed NAME on purpose and will reuse the name)
tmux-claude-persist save          # force a snapshot now
```

`TMUX_CLAUDE_STATE_DIR` overrides the snapshot directory. `prefix w` → `ctrl-n` starts Claude with
`--session-id`, so windows opened from the picker are tracked even without the hook.

## How it works

Nothing exotic. `display-popup -E` runs a script in a floating pane; fzf draws the UI;
`tmux list-windows -F` and `capture-pane -p` feed it; `switch-client -t session:index` jumps.

- **State** (`bin/tmux-claude-state`): reads the last few lines of each pane. A permission prompt,
  question menu, or `[y/n]` means it needs you; `esc to interrupt` in the footer means busy;
  `Waiting for N background agents`, `N shells · ↓ to manage` in the footer, `done · N shells still running`,
  or a `◯` row in the task list under the footer means waiting (the turn ended, a background shell, monitor
  or agent will wake it); otherwise a `❯` prompt means idle. Stored in the window
  option `@state` for the status bar. Counts on the right cover every session, not just the one on screen.
- **Last visited**: a `pane-focus-in` hook stamps an epoch into `@visited` on every window you land in.
  The picker sorts by it; `prefix b` takes the second entry.
- **Grep**: dumps every pane's scrollback to a temp dir, then re-runs `rg` on each keystroke
  (`fzf --disabled --bind change:reload`). About 0.4 s for 80 panes × 5000 lines.

Works fine without Claude Code: every window still gets a row, just with a blank state icon.

## Native alternatives

If you only want one thing, tmux already has some of it:

- `prefix f` – `find-window`: plain-text filter over window names, titles, and *visible* pane content.
- `choose-tree` (tmux's `prefix w`, moved to `prefix W` here): `C-s` searches names, `f` takes a format expression, not plain text.

Neither knows about scrollback, fuzzy matching, or what Claude is doing.

## License

MIT
