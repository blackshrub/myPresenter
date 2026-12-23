"""Check the pixels of both source marks after OTA, not just the label or focus target."""
import sys
from pathlib import Path

from PIL import Image


def marks(path):
    with Image.open(path) as shot:
        im = shot.convert("RGB").resize((390, round(shot.height * 390 / shot.width)))
    # Drive has green and yellow lobes. Canva blends cyan into violet.
    # Other controls use the neutral palette. Check both lobes in each
    # mark and their relative position on the same row.
    yellow, green, cyan, violet = [], [], [], []
    for i, (r, g, b) in enumerate(im.get_flattened_data()):
        x, y = i % im.width, i // im.width
        if y < im.height // 3:
            continue
        if r > 205 and 140 < g < 233 and b < 80:
            yellow.append((x, y))
        if r < 68 and g > 142 and b < 136:
            green.append((x, y))
        if r < 63 and g > 155 and b > 175:
            cyan.append((x, y))
        if 64 < r < 174 and g < 100 and b > 200:
            violet.append((x, y))
    for points in (yellow, green, cyan, violet):
        assert len(points) >= 12, f"Missing Drive or Canva image in {path}"
    def near(points, x, y):
        return sum(abs(a-x) < 20 and abs(b-y) < 20 for a, b in points) >= 8
    assert any(near(green, x, y) and near(cyan, x+23, y) and near(violet, x+23, y)
               for x, y in yellow), f"Missing adjacent Drive and Canva marks in {path}"


if __name__ == "__main__":
    for name in sys.argv[1:]:
        marks(Path(name))
        print("Drive and Canva rendered in", Path(name).name)
