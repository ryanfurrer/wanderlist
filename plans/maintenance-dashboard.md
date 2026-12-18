# Plan: maintenance web dashboard and patch alerts

Status: idea for later (2026-12-18). Today, `Update Wanderlist.cmd` does the
maintenance in one double-click (see MAINTAINING.md).

## Goal

A local web page for the chores that currently need a terminal or a text editor:

- **Patch status:** current WoW Forever build vs. what Wanderlist targets, the
  TOC interface number, the zone data build and the SomethingNeedDoing version,
  with an "Update now" button that runs `tools/update-for-patch.py`.
- **What changed:** zones and subzones added or removed by the last data
  update, and test results.
- **Saved data:** view, search, back up and restore the tasks in
  `WTF\Account\*\SavedVariables\Wanderlist.lua` (read-only while the game is
  running, because the game rewrites the file on logout).
- **Release:** bump the version in both places, run the tests, build the zip.

## Patch alerts

The updater only checks when you run it. Two ways to be told:

1. A Windows scheduled task (daily, no admin rights) running
   `python tools/update-for-patch.py --check` and showing a Windows notification
   when the game build, zone data or framework is out of date. Needs a
   `--check` exit code (e.g. 3 = updates available) and a small PowerShell toast.
2. The dashboard shows the same status on open.

## Shape

- Python standard library `http.server` (no dependencies) serving one page on
  `localhost`, started by a `Wanderlist Dashboard.cmd`; reuses the functions in
  `tools/update-for-patch.py` and `tools/build-areas.py` instead of shelling out.
- Bind to 127.0.0.1 only. Actions that write files ask for confirmation, and
  refuse while WoW is running.

## Open questions

- Is the saved-data editor worth it, or is backup/restore enough?
- Publishing: if Wanderlist goes on CurseForge or Wago, the release step could
  upload too (needs an API token, kept out of the repo).
