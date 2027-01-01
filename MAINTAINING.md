# Maintaining Wanderlist

## After a WoW Forever patch

Double-click **`Update Wanderlist.cmd`** in the project folder. It needs
[Python](https://www.python.org/downloads/) and installs `lupa` (for the tests)
the first time. From a terminal, the same thing is:

```sh
python tools/update-for-patch.py --check # see what's out of date (changes nothing)
python tools/update-for-patch.py         # update it
```

It doesn't watch for patches by itself: run it when WoW Forever patches (or
whenever). Patch alerts and a web dashboard are planned in the
[Wanderlist project on Linear](https://linear.app/ryan-furrer/project/wanderlist-007e8ae52efc/overview), where all planned work lives.

It also makes sure the addon is linked into the game, and then:

1. Finds the newest WoW Forever client build on [wago.tools](https://wago.tools) (product `wowf`).
2. Updates `## Interface:` in `Wanderlist/Wanderlist.toc` from the build's version
   (1.60.1 becomes 16001). If that number is out of date, the game lists Wanderlist
   as "out of date" and doesn't load it unless you allow out-of-date addons.
3. Regenerates `Wanderlist/Data/Areas.lua` (zones and subzones for the Location
   search) and lists what was added or removed.
4. Says whether a newer SomethingNeedDoing release is out (see below).
5. Runs the tests.
6. Prints a short in-game checklist.

Then restart the game (a `/reload` doesn't reread the TOC) and go through that
checklist. The tests only prove the code loads, the wiring works and nothing
overlaps. The game's own art, its fonts and real map data need the game.

### If something looks off

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| AddOns list says "out of date" | Interface number doesn't follow the version rule | In game: `/dump select(4, GetBuildInfo())`, then `python tools/update-for-patch.py --interface <number>` |
| A new zone or subzone isn't in search | wago.tools hasn't exported the newest build yet | Wait a day and rerun, or pass `--build <version>` from https://wago.tools/api/builds |
| Lua errors after a patch | The game changed or removed an API | `/console scriptErrors 1` to see them. All map calls are in `Wanderlist/Locator.lua`; the popup rules are in `Wanderlist/Tracker.lua` |
| Window looks broken in one skin | SND theme or game art changed | Check for an SND update (below) |

## Upgrading SomethingNeedDoing

The framework lives unmodified in `Wanderlist/Libs/SomethingNeedDoing`. Never edit
it; replace it with a tagged release:

1. Read the release's `CHANGELOG.md` on [GitHub](https://github.com/elithrar/SomethingNeedDoing) for breaking changes.
2. Run `python tools/update-for-patch.py --snd v0.7.0` (use the real tag). It
   downloads that release, checks it, replaces the folder, records the version
   and commit in `VENDORED.txt` and runs the tests.
3. If the tests fail, compare the changelog with the failing step.

## Releasing a version

Releases are built by GitHub Actions from a version tag; there's no version
number to edit (the TOC says `@project-version@` and the packager fills it in).

1. Write this release's notes at the top of `CHANGELOG.md`, above the last
   release's (keep the old ones: players who skipped a version see them in
   game): a line `# Wanderlist v0.2.0` (the tag), then short `## New`,
   `## Improved` and `## Fixed` lists for players. Then run
   `python tools/build-changelog.py` to update the in-game copy
   (`Data/Changelog.lua`). Only the newest section is published on GitHub and
   CurseForge. The release fails if the first line doesn't name the tag, or
   if the in-game copy is out of date.
2. Make sure `main` is pushed and the **Tests** workflow is green.
3. Tag and push:
   ```sh
   git tag -a v0.2.0 -m "v0.2.0"
   git push origin v0.2.0
   ```
4. The **Release** workflow ([.github/workflows/release.yml](.github/workflows/release.yml))
   runs the tests, builds `Wanderlist-v0.2.0-forever.zip` with
   [BigWigsMods/packager](https://github.com/BigWigsMods/packager) (game version
   from `## Interface: 16001`, i.e. WoW Forever 1.60.1) and uploads it with
   `CHANGELOG.md`'s newest section as its notes to GitHub Releases and, once
   set up, CurseForge (and Wago).

Tags containing `alpha` or `beta` (e.g. `v0.2.0-beta1`) upload as alpha/beta
files, which CurseForge only shows to people who opt in.

## Publishing on CurseForge (one-time setup)

1. Sign in at https://authors.curseforge.com and create a project:
   World of Warcraft > Addons, name **Wanderlist**, license **MIT**, source
   https://github.com/ryanfurrer/wanderlist. Paste the description from
   [docs/curseforge.md](docs/curseforge.md) and add a square avatar image.
2. Copy the **Project ID** from the project's "About Project" box into
   `Wanderlist/Wanderlist.toc` as `## X-Curse-Project-ID: <id>`, and commit.
3. Create an API token at https://authors.curseforge.com/#/settings/api-tokens
   and save it as the repository secret `CF_API_TOKEN`
   (GitHub > Settings > Secrets and variables > Actions, or
   `gh secret set CF_API_TOKEN`). Never commit it.
4. Push a version tag (above). New projects are reviewed by CurseForge before
   they're public; that can take a few days.

Wago Addons works the same way: `## X-Wago-ID: <id>` in the TOC and a
`WAGO_API_TOKEN` secret.

## Rules that keep it easy

These are also in [AGENTS.md](AGENTS.md), for anyone (or any AI) editing the code:

- `Wanderlist/Core/` is plain Lua with no game calls, so it's covered by fast unit
  tests and survives client changes.
- Every game map call goes through `Wanderlist/Locator.lua`, so an API change
  means fixing one file.
- `Wanderlist/Data/Areas.lua` is generated. Never edit it by hand.
- Every new flow gets a smoke test step in `tests/smoke.lua`, and every new window a
  line in `tests/windows.lua`.
