---
name: verify
description: Prove a change works before calling it done or committing it. Runs every offline check in about 10 seconds, draws the windows that changed, and ends with what only Ryan can check in the game.
---

# Verify a change

Passing checks are evidence, not proof. Say what was checked and what wasn't, and never call something working because nothing complained.

## 1. Say what changed

Run `git status` and `git diff`. Write down what someone would see differently, and which screens and states show it. If only docs changed, stop here and say so.

## 2. Pick the pass

- **Quick**, before any commit: steps 3, 4 and 6.
- **Full**, when it touches a shared part, a look, a layout or saved data, or before a release: every step.

## 3. Run the checks

Use the command under "Only in Wanderlist". Read its output, not only whether it passed. If a check fails, find the cause before changing anything. Never loosen a check to get past it.

## 4. Look at it

Draw or open every screen and state from step 1, at the smallest and largest sizes. Confirm the thing that changed is really in the picture: open, filled in and not scrolled away. Then look for edges that don't line up, outlines that don't match their control, and neighbors that touch.

## 5. Prove the check can fail (full pass)

In a scratch copy, undo the fix or put the bug back, and run the check again. If it still passes, it isn't testing the change: fix the check. Never do this in the working folder.

## 6. Report

Keep it short, in this order:

1. **Checked:** what ran, and what it showed.
2. **Not checked:** what was skipped, and why.
3. **Only Ryan can check this:** two to five things to do in the real app for this change. Each says where to go, what to do and what should happen.

Say "passes the offline checks", not "works", for anything nobody has tried in the real app.

---

# Only in Wanderlist

Agents can't play WoW. These checks run the add-on against a stand-in for the game client, which knows what Wanderlist asks for and not what the game draws.

## The command for step 3

`git add` new files first, because the download is made from what's in git. Then, from the repository root:

```sh
sh .claude/skills/verify/checks.sh
```

| Check | What it proves |
| --- | --- |
| unit, smoke | The rules in `Core/`, and each flow from click to saved task |
| skins | All 28 windows and states look the same after all 42 changes of skin, made while open and while closed, without `/reload`. In Forever, nothing lights up as a square box |
| layout | Forever and Minimal, at text sizes 10, 13 and 20, and each resizable window at its narrowest, default and widest. Nothing overlaps or leaves its window, and each outline matches its control's art and clears its neighbors |
| package | Every file the TOC loads, the framework's own files and every picture the windows draw is in the download |
| changelog | The in-game release notes match `CHANGELOG.md` |

`KNOWN` lines are old problems listed in `tests/layout.lua`. Don't add to that list to get past a failure without asking Ryan. While working, name windows to go faster: `lua tests/layout.lua form card`.

**A new window or state** needs a line in `tests/windows.lua`, with the parts that must be showing. Opening it fails if they aren't. A new kind of Forever art needs its outline in `OUTLINE_FOR` in `tests/layout.lua`.

## Drawing for step 4

Each one is window:skin:text size:size, with names from `tests/windows.lua`. A window that can't be resized only has the default size. Write the page outside the repository.

```sh
lua tests/draw.lua /tmp/wanderlist.html form:forever:13 form:forever:20:narrowest form:minimal:13:widest
```

Turn the page into a picture with the preview or browser tool you have, and look at it. Close any browser you open. Places, sizes, colors, text widths and our own pictures are real. The game's art is drawn as plain shapes, and the font is a substitute.

## Added to the full pass

- `lua tests/layout.lua --every-skin` (about 20 seconds).
- Draw each changed window in Forever and one other skin, at text sizes 10, 13 and 20, narrowest, default and widest.
- Step 5's copy, with your uncommitted work in it and its own git so nothing touches this one:
  `rsync -a --exclude .git ./ <scratch>/ && cd <scratch> && git init -q && git add -A`

## What these checks can't see

Turn the ones this change touches into the list for Ryan:

- How the game draws its own art: stretching, tiling, glow and sharpness.
- The game's real font rendering, and any other font a player picks.
- Motion, sound, and how dragging and resizing feel.
- Menus and dropdown lists, tooltips, map markers and the minimap button. Smoke tests only check that they're set up.
- Real maps, quests, bags, vendors and combat.
- Lists longer than the four sample tasks, unless you add more.
- The faded ends of a long list, which the layout check and the drawings turn off.

Say whether trying it needs `/reload` or a full restart. New files, pictures, TOC or `Bindings.xml` changes need a restart.
