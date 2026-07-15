# worklog

A tiny CLI time tracker. Log what you did, when, and for how long — fast —
then export it in a format you can paste straight into Jira whenever you
feel like doing your weekly logging.

No dependencies, no server, no account. Just Python 3 (already on Debian
and macOS) and a SQLite file in `~/.worklog/worklog.db`.

## Install

```bash
git clone <this repo>
cd worklog
./install.sh
```

This copies `worklog` to `~/.local/bin` and adds it to your `PATH` (in
`~/.zshrc` or `~/.bashrc`, whichever matches your shell) if it isn't
already there. Restart your shell, or `source` the rc file it mentions,
then check it works: `worklog --help`

Prefer to do it by hand? It's just one file:
```bash
mkdir -p ~/.local/bin
cp worklog ~/.local/bin/worklog
chmod +x ~/.local/bin/worklog
```

## Two ways to log a session

**1. Timer, when you remember to start it:**
```bash
worklog start "Fixing login redirect bug" -tc PROJ-123
# ... work ...
worklog stop
```
You can attach the ticket/MR later instead of up front:
```bash
worklog start "Investigating flaky test"
worklog set -tc PROJ-200 -m https://github.com/org/repo/pull/50   # anytime while running
worklog stop
```
`worklog status` shows what's currently running and for how long.

**2. Retroactive, when you forgot (the normal case):**
```bash
worklog add "Fixed login redirect bug" -f 09:00 -d 1h30m -tc PROJ-123
worklog add "Code review PR #45" -f 10:30 -t 11:15 -tc PROJ-124 -m https://github.com/org/repo/pull/45
worklog add "Standup + unplanned support" -f 11:15 -d 20m
```
`-f/--from` is a clock time (`09:00`, `9:30am`). Give either `-d/--duration`
(`1h30m`, `1.5h`, `45m`, `1:30`) or `-t/--to` (another clock time).

You can leave out `-f/--from` entirely — it then continues from the end
time of the last entry logged on that day:
```bash
worklog add "Fixed login redirect bug" -f 09:00 -d 1h30m -tc PROJ-123
worklog add "Code review PR #45" -d 45m -tc PROJ-124   # starts at 10:30, where the last entry left off
```
If there's no previous entry on that day, you'll get an error asking for
an explicit `-f/--from`.

**Sessions that cross midnight** are split automatically into one entry
per calendar day, so each day's total stays correct:
```bash
worklog add "Overnight incident" -f 23:00 -t 01:00 -tc PROJ-1
# Logged "Overnight incident" - 2h total, split across midnight into 2 entries: [PROJ-1]
#   2026-07-15  23:00-24:00  1h
#   2026-07-16  00:00-01:00  1h
```
This also applies to `worklog stop` and `edit` when a change pushes an
entry past midnight — `edit` in that case deletes the original id and
reports the new id(s), since one entry can no longer represent it.

### Logging different days

`--date` defaults to today, but accepts several comfy shortcuts so you rarely
have to type a full date when backfilling:

| `--date` value | Means |
|---|---|
| `today` / `yesterday` / `tomorrow` | the obvious |
| `-2`, `-3`, `+1` | days relative to today (e.g. `-2` = two days ago) |
| `mon`, `tue`, … `friday` | most recent occurrence of that weekday (today if it matches) |
| `2026-07-10` | an explicit date |

```bash
worklog add "Sprint planning" -f 10:00 -d 1h -tc PROJ-5 --date mon
worklog add "Prod incident"   -f 15:00 -t 17:30 -tc PROJ-9 --date -2
```

The same shortcuts work anywhere `--date` appears, including `list` and
`jira` (e.g. `worklog list --date friday`).

## Reviewing and fixing entries

```bash
worklog list --today
worklog list --week
worklog list --month
worklog list --from-date 2026-07-01 --to-date 2026-07-13 --ticket PROJ-123

worklog edit 4 -tc PROJ-999          # fix the ticket on entry 4
worklog rm 4                        # delete entry 4
```

## Exporting for Jira

When you're ready to actually log time in Jira (e.g. once a week):

```bash
worklog jira --week
```

This groups entries by ticket, shows a per-ticket and grand total, and
calls out anything with no ticket attached so you don't forget it:

```
# Jira worklog export for 2026-07-07 .. 2026-07-13

PROJ-123  (total 1h 30m)
  2026-07-13   1h 30m  Fixed login redirect bug

PROJ-124  (total 45m)
  2026-07-13      45m  Code review PR #45  (https://github.com/org/repo/pull/45)

⚠ NO TICKET  (total 20m)
  2026-07-13      20m  Standup + unplanned support

Grand total: 2h 35m
```

Copy each ticket's lines into Jira's "Log work" dialog (date + time spent +
comment). If you'd rather pipe it somewhere else, `--format csv` gives you
`date,ticket,duration_hours,description,mr`.

## Dashboard

For a live, at-a-glance view instead of one-shot commands:

```bash
worklog dashboard
```

An interactive, full-screen view (built on the stdlib `curses` module —
still no dependencies) showing the running timer with a live elapsed
time, and a table of today's, this week's, or this month's entries with
a running total. Week and month views break entries out by day, each
with its own subtotal. Entries with no ticket attached are highlighted
so you don't forget them. You can log and delete work directly from
here too, no need to drop back to the shell. The full set of shortcuts
is always shown in the footer at the bottom of the screen:

| Key | Action |
|---|---|
| `s` | start a timer (prompts for description, then ticket, then MR link) |
| `x` | stop the running timer and save it as an entry |
| `a` | log an entry for today (prompts for description, from, duration/to, ticket, MR link) |
| `p` | log an entry for a past day — prompts for a date as MM-DD (e.g. `07-13`), then the same as `a` |
| `d` | delete one or more entries by ID — space-separated, e.g. `3 4 6` (the ID column is shown in the table) |
| `D` | delete entries in a date range you type in — blank "from" defaults to the first logged day, blank "to" defaults to the last, after typing `yes` to confirm |
| `u` | undo the last `d`/`D` delete — restores the deleted entries with their original IDs |
| `t` | show today's entries |
| `w` | show this week's entries, broken out by day |
| `m` | show this month's entries, broken out by day |
| `q` / `Esc` | quit |

Ticket and MR link are always optional when prompted — leave either
blank and press Enter to skip it. The "from" time is also optional on
`a`/`p` — leave it blank
to continue from the end of the last entry logged on that day, same as
`worklog add` without `-f`. `p` only takes MM-DD (no year, matching
YYYY-MM-DD with the year dropped): it assumes the current year, rolling
back to last year if that date hasn't happened yet this year — handy
for logging a day from last December in January. Every date displayed
or typed elsewhere in the app (`--date`, `list`, `jira`, the `D` range
prompts, etc.) uses the full `YYYY-MM-DD` form.

`u` only remembers the single most recent delete (`d` or `D`) for the
current dashboard session — it isn't a full undo history, and it's
overwritten the next time you delete something.

## All commands

| Command | Purpose |
|---|---|
| `worklog start "desc" [-tc TICKET] [-m MR]` | start a timer |
| `worklog stop [--description DESC] [-tc TICKET] [-m MR]` | stop it, save the entry |
| `worklog set [--description DESC] [-tc TICKET] [-m MR]` | edit the running timer without stopping it |
| `worklog status` | show the running timer |
| `worklog add "desc" [-f TIME] (-d DURATION \| -t TIME) [--date DATE] [-tc TICKET] [-m MR]` | log a past session; omit `-f` to continue from the last entry that day |
| `worklog list [--today\|--week\|--month\|--date D\|--from-date D --to-date D] [--ticket T]` | list entries |
| `worklog edit ID [...]` | edit an entry |
| `worklog rm ID` | delete an entry |
| `worklog jira [--today\|--week\|--month\|...] [--ticket T] [--format text\|csv]` | export for Jira |
| `worklog dashboard` | interactive live view of the timer + entries |

Every subcommand also takes `-h` for its own help, e.g. `worklog add -h`.
