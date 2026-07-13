# worklog

A tiny CLI time tracker. Log what you did, when, and for how long — fast —
then export it in a format you can paste straight into Jira whenever you
feel like doing your weekly logging.

No dependencies, no server, no account. Just Python 3 (already on Debian
and macOS) and a SQLite file in `~/.worklog/worklog.db`.

## Install

**Debian:**
```bash
mkdir -p ~/.local/bin
cp worklog ~/.local/bin/worklog
chmod +x ~/.local/bin/worklog
# make sure ~/.local/bin is on PATH (add to ~/.bashrc if not):
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc && source ~/.bashrc
```

**macOS:**
```bash
mkdir -p ~/.local/bin
cp worklog ~/.local/bin/worklog
chmod +x ~/.local/bin/worklog
# zsh is the default shell on modern macOS:
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc && source ~/.zshrc
```

Check it works: `worklog --help`

## Two ways to log a session

**1. Timer, when you remember to start it:**
```bash
worklog start "Fixing login redirect bug" -t PROJ-123
# ... work ...
worklog stop
```
You can attach the ticket/MR later instead of up front:
```bash
worklog start "Investigating flaky test"
worklog set -t PROJ-200 -m https://github.com/org/repo/pull/50   # anytime while running
worklog stop
```
`worklog status` shows what's currently running and for how long.

**2. Retroactive, when you forgot (the normal case):**
```bash
worklog add "Fixed login redirect bug" -f 09:00 -D 1h30m -t PROJ-123
worklog add "Code review PR #45" -f 10:30 --to 11:15 -t PROJ-124 -m https://github.com/org/repo/pull/45
worklog add "Standup + unplanned support" -f 11:15 -D 20m
```
`-f/--from` is a clock time (`09:00`, `9:30am`). Give either `-D/--duration`
(`1h30m`, `1.5h`, `45m`, `1:30`) or `--to` (another clock time).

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
worklog add "Sprint planning" -f 10:00 -D 1h -t PROJ-5 --date mon
worklog add "Prod incident"   -f 15:00 --to 17:30 -t PROJ-9 --date -2
```

The same shortcuts work anywhere `--date` appears, including `list` and
`jira` (e.g. `worklog list --date friday`).

## Reviewing and fixing entries

```bash
worklog list --today
worklog list --week
worklog list --from-date 2026-07-01 --to-date 2026-07-13 --ticket PROJ-123

worklog edit 4 -t PROJ-999          # fix the ticket on entry 4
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

## All commands

| Command | Purpose |
|---|---|
| `worklog start "desc" [-t TICKET] [-m MR]` | start a timer |
| `worklog stop [-d DESC] [-t TICKET] [-m MR]` | stop it, save the entry |
| `worklog set [-d DESC] [-t TICKET] [-m MR]` | edit the running timer without stopping it |
| `worklog status` | show the running timer |
| `worklog add "desc" -f TIME (-D DURATION \| --to TIME) [--date DATE] [-t TICKET] [-m MR]` | log a past session |
| `worklog list [--today\|--week\|--date D\|--from-date D --to-date D] [--ticket T]` | list entries |
| `worklog edit ID [...]` | edit an entry |
| `worklog rm ID` | delete an entry |
| `worklog jira [--today\|--week\|...] [--ticket T] [--format text\|csv]` | export for Jira |

Every subcommand also takes `-h` for its own help, e.g. `worklog add -h`.
