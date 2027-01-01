#!/bin/sh
# Every offline check, side by side: about 10 seconds. Prints only what needs reading.
# Run from the repository root: sh .claude/skills/verify/checks.sh
lua=$(command -v lua5.1 || command -v lua) || { echo "Lua 5.1 isn't installed: run python tools/test.py"; exit 1; }
logs=$(mktemp -d) || exit 1
trap 'rm -rf "$logs"' EXIT

start() { name=$1; shift; { "$@" > "$logs/$name" 2>&1; echo $? > "$logs/$name.exit"; } & }
start unit "$lua" tests/run.lua
start smoke "$lua" tests/smoke.lua
start layout "$lua" tests/layout.lua
start package "$lua" tests/package.lua
start changelog python3 tools/build-changelog.py --check
for part in 1 2 3 4; do start "skins-$part" "$lua" tests/skins.lua "--part=$part/4"; done
wait

failed=0
for check in unit smoke layout package changelog skins-1 skins-2 skins-3 skins-4; do
    code=$(cat "$logs/$check.exit")
    [ "$code" = 0 ] && word=passed || { word=FAILED; failed=1; }
    echo "== $check: $word"
    grep -v '^PASS ' "$logs/$check"
done
exit $failed
