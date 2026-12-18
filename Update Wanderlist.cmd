@echo off
rem Double-click after a WoW Forever patch (or any time). It:
rem   1. links Wanderlist into the game (and finishes the move from Errands),
rem   2. updates the TOC interface number, zone data and framework check,
rem   3. runs the tests and shows what to check in game.
rem Nothing here needs admin rights. See MAINTAINING.md.
setlocal
cd /d "%~dp0"
title Update Wanderlist

where python >nul 2>nul
if errorlevel 1 (
    echo Python isn't installed or isn't on PATH. Get it from https://www.python.org/downloads/
    goto done
)

python -c "import lupa" >nul 2>nul
if errorlevel 1 (
    echo Installing lupa, which runs the tests ^(one time^)...
    python -m pip install --user --quiet lupa
)

echo == Linking into the game
powershell -NoProfile -ExecutionPolicy Bypass -File tools\link-addon.ps1
echo.
echo == Updating for the current WoW Forever build
python tools\update-for-patch.py
if errorlevel 1 (
    echo.
    echo Something failed: see the messages above.
) else (
    echo.
    echo Done.
)

:done
echo.
pause
