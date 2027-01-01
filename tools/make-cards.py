"""Make the CurseForge gallery cards from docs/curseforge-images/card.html.

    python3 tools/make-cards.py OUT                        render every card
    python3 tools/make-cards.py OUT --settings SHOT.png    swap in a new Settings picture, then render

SHOT.png is a full-size, uncropped screenshot with the Forever skin at the same
resolution and UI scale as the others. Needs Pillow, numpy and Google Chrome.
"""

import argparse
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

SOURCE = Path(__file__).resolve().parent.parent / "docs" / "curseforge-images"
WINDOWS = SOURCE / "windows"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ORDER = ["list", "popup", "search", "task", "farming", "settings"]

FRAME_CHAMFER = 9
CLOSE_CHAMFER = 6
CLOSE_WIDTH = 48
CLOSE_HEIGHT = 46
CORNER = 40
WORST_MATCH = 30


def chamfered(mask, left, top, right, bottom, chamfer):
    ys, xs = np.mgrid[top:bottom, left:right]
    from_side = np.minimum(xs - left, right - 1 - xs)
    from_end = np.minimum(ys - top, bottom - 1 - ys)
    mask[top:bottom, left:right] |= from_side + from_end >= chamfer


def cut(shot, windows):
    """Keep only the windows: each a frame (left, top, right, bottom) and its close button's (right, top)."""
    mask = np.zeros(shot.shape[:2], bool)
    for frame, (close_right, close_top) in windows:
        chamfered(mask, *frame, FRAME_CHAMFER)
        chamfered(mask, close_right - CLOSE_WIDTH, close_top, close_right, close_top + CLOSE_HEIGHT, CLOSE_CHAMFER)
    picture = np.dstack([shot, np.where(mask, 255, 0).astype(np.uint8)])
    picture[~mask] = 0
    rows, columns = np.where(mask.any(axis=1))[0], np.where(mask.any(axis=0))[0]
    return Image.fromarray(picture[rows[0] : rows[-1] + 1, columns[0] : columns[-1] + 1])


def locate(shot, patch):
    """Where the patch's visible pixels match the shot best, as (x, y)."""
    size = shot.shape[:2]
    visible = (patch[..., 3] > 0).astype(float)
    spectrum = lambda plane: np.fft.rfft2(plane, size)
    wanted = np.conj(spectrum(visible))
    difference = np.zeros(size)
    for channel in range(3):
        plane, target = shot[..., channel].astype(float), patch[..., channel] * visible
        difference += np.fft.irfft2(spectrum(plane**2) * wanted - 2 * spectrum(plane) * np.conj(spectrum(target)), size)
        difference += (target**2).sum()
    difference = difference[: size[0] - patch.shape[0] + 1, : size[1] - patch.shape[1] + 1]
    y, x = np.unravel_index(difference.argmin(), difference.shape)
    error = np.sqrt(max(difference[y, x], 0) / (3 * visible.sum()))
    if error > WORST_MATCH:
        raise SystemExit(f"Couldn't find the Settings window in that screenshot (match error {error:.0f}).")
    return x, y


def find_window(shot):
    """The Settings window, found by the corners of the picture it replaces.

    Other game frames share its corners, so the close button is found first and
    the rest only along its row and column.
    """
    known = np.asarray(Image.open(WINDOWS / "settings.png"))
    close_x, close_y = locate(shot, known[:CORNER, -CORNER:])
    row, column = max(close_y - 2, 0), max(close_x - 2, 0)
    left, top = locate(shot[row : close_y + CORNER + 2, :close_x], known[:CORNER, :CORNER])
    _, grip_y = locate(shot[close_y:, column : close_x + CORNER + 2], known[-CORNER:, -CORNER:])
    close_right, top = close_x + CORNER, row + top
    frame = trim(shot, [left, top, close_right - 1, close_y + grip_y + CORNER])
    return frame, (close_right, frame[1] + 1)


def trim(shot, frame):
    """Drop an outermost line that's part scenery: the frame's own edge is always brown."""
    left, top, right, bottom = frame
    middle = lambda line: np.median(line.reshape(-1, 3), axis=0)
    brown = lambda line: middle(line)[0] > middle(line)[2] + 20
    across, down = slice(left + 60, right - 60), slice(top + 60, bottom - 60)
    return (
        left + (not brown(shot[down, left])),
        top + (not brown(shot[top, across])),
        right - (not brown(shot[down, right - 1])),
        bottom - (not brown(shot[bottom - 1, across])),
    )


def render(card, out):
    target = out / f"{ORDER.index(card) + 1:02}-{card}.png"
    with tempfile.TemporaryDirectory() as profile:
        subprocess.run(
            [
                CHROME,
                "--headless",
                "--hide-scrollbars",
                "--force-device-scale-factor=1",
                "--window-size=1920,1080",
                f"--user-data-dir={profile}",
                f"--screenshot={target}",
                f"{(SOURCE / 'card.html').as_uri()}?card={card}",
            ],
            check=True,
            capture_output=True,
            timeout=60,
        )
    if Image.open(target).size != (1920, 1080):
        raise SystemExit(f"{target} isn't 1920x1080.")
    print(target)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--settings", type=Path, metavar="SHOT.png")
    options = parser.parse_args()
    if options.settings:
        shot = np.asarray(Image.open(options.settings).convert("RGB"))
        cut(shot, [find_window(shot)]).save(WINDOWS / "settings.png")
    out = options.out.expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)
    for card in ORDER:
        render(card, out)


if __name__ == "__main__":
    main()
