"""Measure the rendered login button from native screenshots at default text size."""
from collections import Counter
from json import loads
from math import pi
from pathlib import Path

from PIL import Image


def radius(path, button_height):
    with Image.open(path) as shot:
        image = shot.convert("RGB")
    width, height = image.size
    pixels = image.load()
    # The banner also has wide dark areas. Identify the dominant solid
    # fill across full-width rows, then measure its one continuous band.
    bands = {}
    for y in range(height//3, height*87//100):
        fill, count = Counter(pixels[x, y] for x in range(0, width, 12)).most_common(1)[0]
        if fill[0] < 125 and count > width * .53 / 12:
            bands.setdefault(fill, []).append(y)
    rows = max(bands.values(), key=len, default=[])
    assert rows and max(rows)-min(rows)+1 == len(rows), f"Sign-in button missing in {path}"
    h = len(rows)
    mid = min(rows) + h // 2
    dark = [x for x in range(width) if pixels[x, mid][0] < 125]
    left, right = min(dark), max(dark)+1
    sides = [*range(left, left+h*2//5), *range(right-h*2//5, right)]
    corners = sum(pixels[x, y][0] > 125 for y in rows for x in sides)
    # Four corner cutouts of radius r have combined area (4 - pi) * r**2.
    return (corners / (4-pi))**.5 * button_height / h


scenario = loads(Path("tests/service.json").read_text())
target = scenario["buttonRadius"]
for name, expected in (("baseline", 8), ("rollback", target), ("active", target)):
    measured = radius(f"artifacts/ota-{name}.png", scenario["buttonHeight"])
    print(f"OTA {name} radius {measured:.1f} expected {expected}")
    assert abs(measured - expected) < 1.5
