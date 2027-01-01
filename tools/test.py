"""Run the Lua test files with an embedded Lua 5.1 when `lua` isn't installed.

    pip install lupa
    python tools/test.py

Equivalent to running `lua tests/run.lua && lua tests/smoke.lua && lua tests/skins.lua` from the repo root.
"""
import os
import sys

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa is not installed: pip install lupa")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = sys.argv[1:] or ["tests/run.lua", "tests/smoke.lua", "tests/skins.lua"]

os.chdir(ROOT)
failed = False
for path in FILES:
    print(f"== {path}")
    lua = lua51.LuaRuntime()
    try:
        lua.execute(f"dofile({path!r})")
    except Exception as error:  # LuaError carries the Lua message
        print(f"ERROR {path}: {error}")
        failed = True
sys.exit(1 if failed else 0)
