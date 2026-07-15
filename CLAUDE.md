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
   plus `format_duration`/`format_time`/`week_bounds`. These implement all
   the flexible input formats described in the README (relative dates like
   `-2`, weekday names, `9:30am`, `1h30m`, etc.) and are the most
   fiddly/regex-heavy part of the codebase.
3. **Shared filtering** (`resolve_range`, `add_range_args`) — the common
   `--today`/`--week`/`--date`/`--from-date`/`--to-date` logic shared by
   the `list` and `jira` subcommands, so date-range handling only needs to
   be written once.
4. **Commands** (`cmd_*` functions) — one function per subcommand
   (`start`, `stop`, `set`, `status`, `add`, `list`, `edit`, `rm`, `jira`),
   each doing its own DB access directly (no ORM/repository layer).
5. **Dashboard** (`cmd_dashboard`, `_dashboard_main`, `_dashboard_draw`,
   `_safe_addstr`) — a full-screen `curses`-based live view (stdlib only,
   still zero dependencies). `_dashboard_main` owns the event loop (poll
   DB, redraw, read a key, repeat) and toggles between `today`/`week`
   modes; `_dashboard_draw` is the pure rendering step and reuses
   `_fetch_entries`/`week_bounds` rather than re-querying differently than
   the plain-text commands do. `_safe_addstr` guards every `addstr` call
   against writing past the terminal's edge (curses raises `curses.error`
   if you do), which is the main source of crashes when extending this view.

`build_parser()` wires up argparse subcommands and maps each to its
`cmd_*` function via `set_defaults(func=...)`; `main()` just parses args
and dispatches to `args.func(args)`, catching `sqlite3.Error` for a clean
error message.

Key invariants to preserve when editing:
- `current_timer` has exactly one row (`id = 1`, enforced by a `CHECK`
  constraint) — `start`/`stop` insert/delete it, `set` updates it in place.
- Entries store `start_time`/`end_time` as `HH:MM` strings and
  `duration_minutes` as an integer derived from them; when adding `edit`
  logic, keep these three fields consistent (see how `cmd_edit` recomputes
  `duration`/`to_t` depending on whether `--to` or `--duration` was given).
- `jira` and `list` both filter through `_fetch_entries` /
  `resolve_range` — extend those rather than duplicating range/ticket
  filtering logic in a new command.
