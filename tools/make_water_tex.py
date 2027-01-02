#!/usr/bin/env python3
"""Bake real whitewater reference photos into water shader textures.

Reads the downloaded whitewater water-surface photos and produces two
seamless-tiling textures that the water shader samples:

  foam.png   - luminance map of the churning foam and bubbles. White areas
               are breaking water; the shader uses it to add real foam detail
               on top of the solved flow field.
  tint.png   - the water's own colour, averaged and smoothed. The shader
               uses it to tint the deep/mid water tones toward a real river
               rather than a flat blue.

Both are made seamless by mirroring the edges and given mipmaps, then saved
to assets/water/ for Godot to import as ImageTexture resources.
"""
import os
import sys
from PIL import Image, ImageFilter, ImageOps

SRC_DIR = sys.argv[1] if len(sys.argv) > 1 else "image-search"
OUT_DIR = sys.argv[2] if len(sys.argv) > 2 else "assets/water"
SIZE = 256  # square, power-of-two for clean mipmaps


def to_seamless(img: Image.Image, size: int) -> Image.Image:
    """Crop/resize to a square and mirror the edges so it tiles without a seam."""
    img = ImageOps.fit(img, (size, size), Image.LANCZOS)
    # Mirror a strip on each side and blend, which hides the wrap seam.
    px = img.load()
    half = size // 4
    blended = Image.new("RGB", (size, size))
    bp = blended.load()
    for y in range(size):
        for x in range(size):
            # Sample the mirrored coordinate and blend near the edges.
            mx = x if x < half else (size - 1 - x if x >= size - half else x)
            my = y if y < half else (size - 1 - y if y >= size - half else y)
            r, g, b = px[x, y]
            rm, gm, bm = px[mx, my]
            # Stronger blend right at the border.
            edge_x = min(x, size - 1 - x)
            edge_y = min(y, size - 1 - y)
            k = 1.0 - min(1.0, max(edge_x, edge_y) / float(half))
            k = k * k
            bp[x, y] = (
                int(r * (1 - k) + rm * k),
                int(g * (1 - k) + gm * k),
                int(b * (1 - k) + bm * k),
            )
    return blended


def make_foam(img: Image.Image) -> Image.Image:
    """Luminance of the white foam; bright, bubbly areas become high values."""
    gray = ImageOps.grayscale(img)
    # Emphasize the bright foam and suppress the darker water.
    gray = gray.point(lambda v: min(255, int(v * 1.35) - 18))
    gray = gray.filter(ImageFilter.GaussianBlur(0.6))
    # Sharpen the bubble edges a little so the detail reads at distance.
    gray = gray.filter(ImageFilter.UnsharpMask(radius=1.2, percent=90, threshold=8))
    return gray


def make_tint(img: Image.Image) -> Image.Image:
    """Average the water colour, keeping the blues/greens of a real river."""
    small = img.resize((64, 64), Image.LANCZOS)
    # Average each channel, then build a flat tint that still has some
    # luminance variation so it is not a flat fill.
    px = small.load()
    rs = gs = bs = 0
    for y in range(64):
        for x in range(64):
            r, g, b = px[x, y]
            rs += r
            gs += g
            bs += b
    n = 64 * 64
    ar, ag, ab = rs / n, gs / n, bs / n
    # Lift the greens/blues a touch: whitewater reads as pale jade, not grey.
    ar = min(255, ar * 0.85 + 12)
    ag = min(255, ag * 0.92 + 18)
    ab = min(255, ab * 0.95 + 22)
    flat = Image.new("RGB", (SIZE, SIZE), (int(ar), int(ag), int(ab)))
    # Add subtle variation from the source so the tint is not perfectly flat.
    gray = ImageOps.grayscale(img).resize((SIZE, SIZE), Image.LANCZOS)
    gray = gray.filter(ImageFilter.GaussianBlur(4.0))
    gp = gray.load()
    fp = flat.load()
    for y in range(SIZE):
        for x in range(SIZE):
            v = gp[x, y] / 255.0
            r, g, b = fp[x, y]
            fp[x, y] = (
                int(r * (0.82 + 0.18 * v)),
                int(g * (0.82 + 0.18 * v)),
                int(b * (0.85 + 0.15 * v)),
            )
    return flat


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    foam_acc = Image.new("L", (SIZE, SIZE), 0)
    tint_acc = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    count = 0
    for name in sorted(os.listdir(SRC_DIR)):
        if not name.lower().endswith((".jpg", ".jpeg", ".png")):
            continue
        path = os.path.join(SRC_DIR, name)
        try:
            img = Image.open(path).convert("RGB")
        except Exception as exc:  # skip unreadable
            print("skip", name, exc)
            continue
        seamless = to_seamless(img, SIZE)
        foam_acc = Image.blend(foam_acc, make_foam(seamless), 0.5)
        tint_acc = Image.blend(tint_acc, make_tint(seamless), 0.5)
        count += 1
        print("processed", name)
    if count == 0:
        print("no source images found in", SRC_DIR)
        sys.exit(1)
    foam_acc = foam_acc.filter(ImageFilter.GaussianBlur(0.4))
    foam_acc.save(os.path.join(OUT_DIR, "foam.png"))
    tint_acc.save(os.path.join(OUT_DIR, "tint.png"))
    for f in ("foam.png", "tint.png"):
        full = os.path.join(OUT_DIR, f)
        im = Image.open(full)
        im.save(full)  # ensure PNG
        print("wrote", full, im.size)


if __name__ == "__main__":
    main()
