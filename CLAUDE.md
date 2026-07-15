# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`worklog` is a single-file CLI time tracker (Python 3 stdlib only — no
dependencies, no build step, no package manifest). All code lives in the
`worklog` script at the repo root; `install.sh` copies it to
`~/.local/bin/worklog` and ensures that's on `PATH`.

## Running / testing

There is no test suite or build system. To exercise changes, run the script
directly:

```bash
./worklog --help
./worklog add "Test entry" -f 09:00 -d 30m -tc TEST-1
./worklog list --today
```

By default this reads/writes the real user DB at `~/.worklog/worklog.db`.
To test against a scratch database without touching real data, point
`HOME` at a temp dir for the invocation:

```bash
HOME=/tmp/worklog-test ./worklog add "Test entry" -f 09:00 -d 30m
HOME=/tmp/worklog-test ./worklog jira --today
```

`dashboard` is a full-screen `curses` UI, so it can't be driven with plain
stdin/stdout piping. To exercise it non-interactively (e.g. after changing
its rendering), drive it through a real pty — see the git history of this
file/branch for an example using `pty.openpty()` plus timed `os.write`
keystrokes and a `SIGKILL` teardown; the `script(1)` command works too for
a quick manual capture (`script -q out.txt env TERM=xterm ./worklog dashboard`).

Since it's plain argparse + sqlite3 with no external deps, `python3 worklog ...`
works identically to `./worklog ...` (the shebang just saves typing).

## Architecture

Everything is in one file (`worklog`), organized top-to-bottom into five
sections separated by `# ---` banner comments:

1. **Storage** (`get_conn`) — opens/creates the SQLite DB at
   `~/.worklog/worklog.db` with two tables: `entries` (completed, logged
   sessions) and `current_timer` (at most one row, id fixed at 1 — the
   in-progress timer started by `worklog start`).
2. **Parsing helpers** — `parse_date`, `parse_clock`, `parse_duration`,
   `parse_day_month`, plus `format_duration`/`format_time`/`week_bounds`/
   `month_bounds`/`split_datetime_range`. These implement all the flexible
   input formats described in the README (relative dates like `-2`, weekday
   names, `9:30am`, `1h30m`, month-day like `07-13`, etc.) and are the most
   fiddly/regex-heavy part of the codebase. `parse_day_month` has no year —
   it assumes the current year and rolls back one if that date hasn't
   happened yet this year, since it's only used for logging *past* days
   (dashboard `p`). Every date elsewhere is `YYYY-MM-DD`, displayed and
   typed; `parse_day_month` drops the year but keeps the same `MM-DD` field
   ordering, not `DD-MM`. `split_datetime_range` breaks a session that
   crosses midnight into one `(date, start_str, end_str, duration_minutes)`
   segment per calendar day it touches (see the midnight invariant below).
3. **Shared filtering** (`resolve_range`, `add_range_args`) — the common
   `--today`/`--week`/`--month`/`--date`/`--from-date`/`--to-date` logic
   shared by the `list` and `jira` subcommands, so date-range handling only
   needs to be written once.
4. **Commands** (`cmd_*` functions) — one function per subcommand
   (`start`, `stop`, `set`, `status`, `add`, `list`, `edit`, `rm`, `jira`),
   each doing its own DB access directly (no ORM/repository layer).
5. **Dashboard** (`cmd_dashboard`, `_dashboard_main`, `_dashboard_draw`,
   `_dashboard_start`/`_dashboard_stop`/`_dashboard_log`/`_dashboard_log_past`/
   `_dashboard_delete_entries`/`_dashboard_delete_range`/`_dashboard_undo`,
   `_prompt`, `_mode_range`, `_entries_date_bounds`, `_safe_addstr`) — a
   full-screen `curses`-based live view (stdlib only, still zero
   dependencies) that can also log and delete work interactively.
   `_dashboard_main` owns the event loop (poll DB, redraw, read a key,
   dispatch, repeat) and tracks the current view `mode`
   (`"today"`/`"week"`/`"month"`); `_mode_range(mode)` is the single place
   that turns a mode into a `(start, end)` date range (via `week_bounds`/
   `month_bounds`), used by `_dashboard_draw` to decide what's on screen.
   `_dashboard_draw` groups `_fetch_entries` rows by date and renders one
   subheader + subtotal per day (so week/month views break out by day, not
   just one flat table) rather than re-querying differently than the
   plain-text commands do. `_dashboard_start`/`_stop`/`_log` mirror
   `cmd_start`/`cmd_stop`/`cmd_add`'s DB logic directly against the same
   tables (kept separate rather than reused, since the `cmd_*` versions read
   args/print to stdout and these read prompts/return a status string
   instead). `_dashboard_log(date)` is shared by the `a` (today) and `p`
   (past day, via `_dashboard_log_past` prompting a `parse_day_month` date)
   keys, and — like `cmd_add` — treats a blank "from" prompt as "continue
   from the last entry's end time on that date" (see `_last_entry_end`), not
   just a required field. `_prompt` does its own character-by-character
   input loop rather than `curses.getstr()` — `getstr()` never terminates on
   Enter if nothing has been typed yet, which hangs forever on an
   empty/optional field (e.g. skipping the ticket prompt); don't switch it
   back to `getstr()`. `_dashboard_delete_entries` takes a *space-separated*
   list of IDs (`3 4 6`) and reports deleted/not-found/invalid separately
   rather than aborting the whole batch on one bad token. `_dashboard_delete_range`
   is deliberately **not** tied to the currently displayed mode/range — it
   always prompts its own from/to dates (via `parse_date`, so it accepts the
   same relative/weekday/ISO forms as everywhere else), defaulting blank
   from/to to `_entries_date_bounds`' first/last logged day, and requires
   typing the literal word `yes` (via `_prompt`, not a single keypress)
   before deleting — that's intentional friction for a bulk-destructive
   action; don't reduce it to a single `y`/`n` keypress or silently tie it
   back to `mode`. Both delete functions return a third value (`stash`): the
   full deleted rows (via `_ENTRY_COLUMNS`, including `id`) so `[u]` can
   restore them verbatim, ids included, by re-`INSERT`ing with explicit ids
   — safe because SQLite `AUTOINCREMENT` never reissues a ids that has
   already been used, deleted or not. `_dashboard_main` holds `undo_stash`
   as a single slot (not a stack): it's overwritten by the next delete and
   cleared after one `[u]`, so undo only ever covers the most recent delete.
   `_safe_addstr` guards every `addstr` call against writing past the
   terminal's edge (curses raises `curses.error` if you do), which
   is the main source of crashes when extending this view. Long text (entry
   descriptions, the running-timer line, the status message) is word-wrapped
   rather than truncated, via `_wrap_lines`/`_safe_addstr_wrapped` — entry
   rows wrap the description under the fixed ID/TIME/DUR/TICKET prefix
   column, and the message can grow to multiple lines (e.g. a long
   bulk-delete report), so `_dashboard_draw` computes `message_lines` and
   `content_limit` *before* laying out anything else, sizing the content
   area to whatever's left above the message and the two fixed footer rows.
   The footer (`DASHBOARD_FOOTER_LINES`, two rows since the key list no
   longer fits on one) is the single source of truth for the keybinding list
   shown on screen — update it whenever a key is added or changed so the UI
   never drifts from what's actually wired up.

`build_parser()` wires up argparse subcommands and maps each to its
`cmd_*` function via `set_defaults(func=...)`; `main()` just parses args
and dispatches to `args.func(args)`, catching `sqlite3.Error` for a clean
error message.

Key invariants to preserve when editing:
- `current_timer` has exactly one row (`id = 1`, enforced by a `CHECK`
  constraint) — `start`/`stop` insert/delete it, `set` updates it in place.
- Entries store `start_time`/`end_time` as `HH:MM` strings and
  `duration_minutes` as an integer derived from them. A session that
  crosses midnight is **split into one entry per calendar day** by
  `split_datetime_range(start_dt, end_dt)` (used by `cmd_stop`, `cmd_add`,
  `cmd_edit`, `_dashboard_stop`, `_dashboard_log`) rather than stored as a
  single row with an end time earlier than its start — that would make
  per-day totals in `list`/`jira`/the dashboard wrong. The pre-midnight
  segment's `end_time` is the literal string `"24:00"` (not a valid
  `dt.time`, display-only — `_last_entry_end` special-cases it to mean "no
  time left that day to continue from" rather than trying to parse it).
  `cmd_edit` always derives `end_dt` as `start_dt + timedelta(minutes=duration)`
  (never re-parses the stored `end_time`) so this works whether or not
  `--to`/`--duration` was given; if editing produces more than one segment,
  it deletes the original row and inserts new ones (a single id can't
  represent two entries), so it must report the new id(s) to the user.
- `-f/--from` on `add` (CLI and dashboard `a`/`p`) is optional: omitting it
  means "continue from `_last_entry_end(conn, date)`", not "start of day" —
  don't default it to midnight or `now()`.
- `jira` and `list` both filter through `_fetch_entries` /
  `resolve_range` — extend those rather than duplicating range/ticket
  filtering logic in a new command.
