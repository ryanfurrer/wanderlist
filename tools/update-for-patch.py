"""Bring Wanderlist up to date after a WoW Forever patch, in one command.

    python tools/update-for-patch.py             # update everything that changed
    python tools/update-for-patch.py --check     # only report; change nothing
    python tools/update-for-patch.py --snd v0.7.0   # also upgrade SomethingNeedDoing

Steps:
  1. Find the latest WoW Forever client build on wago.tools (or --build).
  2. Set "## Interface:" in Wanderlist/Wanderlist.toc to match it (1.60.1 -> 16001),
     so the game doesn't list Wanderlist as out of date (or --interface N).
  3. Regenerate Wanderlist/Data/Areas.lua and list zones/subzones added or removed.
  4. Say whether a newer SomethingNeedDoing release exists; --snd TAG installs it
     (replaces Wanderlist/Libs/SomethingNeedDoing and updates VENDORED.txt).
  5. Run the tests.
  6. Print what still needs a look in game.

Uses only the Python standard library, plus lupa for the tests (pip install lupa).
See MAINTAINING.md.
"""
import argparse
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOC = os.path.join(ROOT, "Wanderlist", "Wanderlist.toc")
AREAS = os.path.join(ROOT, "Wanderlist", "Data", "Areas.lua")
SND_DIR = os.path.join(ROOT, "Wanderlist", "Libs", "SomethingNeedDoing")
SND_REPO = "elithrar/SomethingNeedDoing"
USER_AGENT = "Mozilla/5.0 (Wanderlist addon maintenance)"


def fetch(url, binary=False):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    return data if binary else data.decode("utf-8")


def load_build_areas():
    spec = importlib.util.spec_from_file_location("build_areas", os.path.join(ROOT, "tools", "build-areas.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def interface_for(version):
    """1.60.1.71542 -> 16001: major, then minor and patch as two digits each."""
    major, minor, patch = (int(part) for part in version.split(".")[:3])
    return major * 10000 + minor * 100 + patch


def read_text(path):
    with io.open(path, encoding="utf-8", newline="") as handle:
        return handle.read()


def write_text(path, text):
    with io.open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)


# ---------------------------------------------------------------- TOC

def toc_interface():
    match = re.search(r"^## Interface:\s*(\d+)", read_text(TOC), re.M)
    return int(match.group(1)) if match else None


def set_toc_interface(value):
    text = read_text(TOC)
    write_text(TOC, re.sub(r"^(## Interface:\s*)\d+", lambda m: m.group(1) + str(value), text, count=1, flags=re.M))


# ---------------------------------------------------------------- area data

LUA_STRING = r"'((?:[^'\\]|\\.)*)'"


def unlua(text):
    return re.sub(r"\\(.)", r"\1", text)


INSTANCES = "dungeons and raids"


def read_areas():
    """Returns (build, {zone name: set of subzone names}) from Areas.lua. Dungeons and
    raids are listed as if they were the subzones of INSTANCES."""
    if not os.path.exists(AREAS):
        return None, {}
    text = read_text(AREAS)
    build = re.search(r"build = " + LUA_STRING, text)
    zones, current = {}, None
    for line in text.splitlines():
        zone = re.search(r"mapID = \d+, name = " + LUA_STRING, line)
        if zone:
            current = zones.setdefault(unlua(zone.group(1)), set())
            continue
        instance = re.search(r"instanceID = \d+, name = " + LUA_STRING, line)
        if instance:
            zones.setdefault(INSTANCES, set()).add(unlua(instance.group(1)))
            continue
        sub = re.search(r"\{ -?\d+, " + LUA_STRING + r" \}", line)
        if sub and current is not None:
            current.add(unlua(sub.group(1)))
    return (build.group(1) if build else None), zones


def describe_area_changes(before, after):
    lines = []
    for zone in sorted(set(after) - set(before)):
        lines.append(f"  + zone {zone} ({len(after[zone])} subzones)")
    for zone in sorted(set(before) - set(after)):
        lines.append(f"  - zone {zone}")
    for zone in sorted(set(before) & set(after)):
        for sub in sorted(after[zone] - before[zone]):
            lines.append(f"  + {sub} ({zone})")
        for sub in sorted(before[zone] - after[zone]):
            lines.append(f"  - {sub} ({zone})")
    return lines


# ---------------------------------------------------------------- SomethingNeedDoing

def vendored_snd():
    path = os.path.join(SND_DIR, "VENDORED.txt")
    if not os.path.exists(path):
        return None
    match = re.search(r"SomethingNeedDoing (v[\w.\-]+)", read_text(path))
    return match.group(1) if match else None


def snd_tags():
    """Release tags, newest first, as (name, commit sha)."""
    tags = json.loads(fetch(f"https://api.github.com/repos/{SND_REPO}/tags?per_page=20"))
    return [(tag["name"], tag["commit"]["sha"]) for tag in tags]


def version_key(tag):
    return tuple(int(part) for part in re.findall(r"\d+", tag))


def install_snd(tag, sha):
    """Replace the vendored folder with the tagged tree. The download is
    unpacked into its own empty folder and checked before anything is replaced."""
    work = tempfile.mkdtemp(prefix="wanderlist-snd-")
    try:
        archive = fetch(f"https://codeload.github.com/{SND_REPO}/zip/refs/tags/{tag}", binary=True)
        extract = os.path.join(work, "extract")
        os.makedirs(extract)
        with zipfile.ZipFile(io.BytesIO(archive)) as bundle:
            for member in bundle.namelist():
                target = os.path.realpath(os.path.join(extract, member))
                if not target.startswith(os.path.realpath(extract) + os.sep):
                    raise SystemExit(f"Refusing archive entry outside the folder: {member}")
            bundle.extractall(extract)
        tops = os.listdir(extract)
        if len(tops) != 1:
            raise SystemExit(f"Unexpected archive layout: {tops}")
        tree = os.path.join(extract, tops[0])
        for required in ("Embed.xml", "src", "API.md"):
            if not os.path.exists(os.path.join(tree, required)):
                raise SystemExit(f"{tag} has no {required}; not installing it.")
        shutil.rmtree(SND_DIR)
        shutil.copytree(tree, SND_DIR, ignore=shutil.ignore_patterns(".*"))  # no .github etc.
        write_text(os.path.join(SND_DIR, "VENDORED.txt"),
                   f"SomethingNeedDoing {tag}\n"
                   f"Source: https://github.com/{SND_REPO}\n"
                   f"Commit: {sha}\n"
                   "Vendored unmodified. Update by replacing this folder with a newer tagged tree\n"
                   "(python tools/update-for-patch.py --snd <tag>).\n")
    finally:
        shutil.rmtree(work, ignore_errors=True)


# ---------------------------------------------------------------- tests

TESTS = ["tests/run.lua", "tests/smoke.lua", "tests/skins.lua", "tests/layout.lua"]


def run_tests():
    lua = shutil.which("lua5.1") or shutil.which("lua")
    if lua:
        commands = [[lua, test] for test in TESTS]
    else:
        commands = [[sys.executable, "tools/test.py", *TESTS]]
    for command in commands:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
        output = (result.stdout + result.stderr).strip()
        summary = [line for line in output.splitlines() if not line.startswith("PASS ")]
        print("\n".join("  " + line for line in summary))
        if result.returncode != 0:
            return False
    return True


# ---------------------------------------------------------------- main

IN_GAME = """
In game (offline tests can't check these):
  - Restart the game if Wanderlist.toc changed (a /reload doesn't reread it).
  - The AddOns list shouldn't call Wanderlist "out of date". If it does, run
    /dump select(4, GetBuildInfo())  and rerun this with --interface <that number>.
  - /console scriptErrors 1, then: /wanderlist, add a task with a searched location,
    Shift+Enter a task here, walk out and back in: the popup should appear.
  - Look at both skins (Settings > Skin) and the minimap button.
  - Anything new in the zone list above? Search for it in the Location field.
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true", help="report only; change nothing")
    parser.add_argument("--build", help="client build to target (default: latest WoW Forever)")
    parser.add_argument("--interface", type=int, help="TOC interface number (default: from the build version)")
    parser.add_argument("--snd", metavar="TAG", help="install this SomethingNeedDoing release, e.g. v0.7.0")
    args = parser.parse_args()
    changed = False

    build_areas = load_build_areas()
    build = args.build or build_areas.latest_build()
    print(f"WoW Forever build: {build}")

    # 1-2. Interface number.
    wanted = args.interface or interface_for(build)
    current = toc_interface()
    if current == wanted:
        print(f"TOC interface: {current} (up to date)")
    else:
        print(f"TOC interface: {current} -> {wanted}")
        if not args.check:
            set_toc_interface(wanted)
            changed = True

    # 3. Zones and subzones.
    old_build, before = read_areas()
    if old_build == build:
        print(f"Zone data: build {build} (up to date)")
    elif args.check:
        print(f"Zone data: build {old_build} -> {build} (run without --check to regenerate)")
    else:
        print(f"Zone data: build {old_build} -> {build}")
        sys.argv = [sys.argv[0], "--build", build]
        build_areas.main()
        _, after = read_areas()
        differences = describe_area_changes(before, after)
        print("\n".join(differences) if differences else "  (same zones, subzones, dungeons and raids)")
        changed = True

    # 4. Framework.
    vendored = vendored_snd()
    try:
        tags = snd_tags()
    except Exception as error:  # GitHub rate limits or offline: not fatal
        tags = []
        print(f"SomethingNeedDoing: couldn't check for releases ({error})")
    if args.snd:
        sha = dict(tags).get(args.snd)
        if not sha:
            raise SystemExit(f"No SomethingNeedDoing release named {args.snd}.")
        if args.check:
            print(f"SomethingNeedDoing: would install {args.snd} (have {vendored})")
        else:
            install_snd(args.snd, sha)
            print(f"SomethingNeedDoing: {vendored} -> {args.snd}. Read its CHANGELOG.md for breaking changes.")
            changed = True
    elif tags:
        newest = max((name for name, _ in tags), key=version_key)
        if vendored and version_key(newest) > version_key(vendored):
            print(f"SomethingNeedDoing: {vendored} installed, {newest} available."
                  f" Read its changelog, then: python tools/update-for-patch.py --snd {newest}")
        else:
            print(f"SomethingNeedDoing: {vendored} (latest)")

    # 5. Tests.
    if args.check:
        print("\nCheck only: nothing was changed.")
        return
    print("\nTests:")
    passed = run_tests()
    print(IN_GAME if changed else "\nNothing needed updating.")
    if not passed:
        raise SystemExit("Tests failed: fix them before releasing (see the output above).")


if __name__ == "__main__":
    main()
