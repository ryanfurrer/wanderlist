"""Run the Lua test files with an embedded Lua 5.1 when `lua` isn't installed.

    pip install lupa
    python tools/test.py

Equivalent to running each of FILES with `lua` from the repo root.
"""
import os
import subprocess
import sys

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa is not installed: pip install lupa")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = sys.argv[1:] or [
    "tests/run.lua", "tests/smoke.lua", "tests/skins.lua", "tests/layout.lua", "tests/package.lua",
]

os.chdir(ROOT)


def git_files():
    try:
        return subprocess.run(["git", "ls-files", "Wanderlist"], capture_output=True, text=True).stdout
    except FileNotFoundError:
        sys.exit("git is not installed, and tests/package.lua needs it")


failed = False
for path in FILES:
    print(f"== {path}")
    lua = lua51.LuaRuntime()
    if path == "tests/package.lua":
        lua.globals().GIT_FILES = git_files()
    try:
        lua.execute(f"dofile({path!r})")
    except Exception as error:  # LuaError carries the Lua message
        print(f"ERROR {path}: {error}")
        failed = True
sys.exit(1 if failed else 0)
