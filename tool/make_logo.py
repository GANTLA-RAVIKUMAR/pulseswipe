#!/usr/bin/env python3
"""Generate the Instanews logo (1024x1024 PNG) with PIL.

Design: deep-red gradient rounded tile (brand tokens #DC2626 -> #450A0A)
with a bold white pulse line sweeping into a forward arrow — "live
pulse + swipe forward". Supersampled 4x for smooth edges.
Outputs: assets/branding/logo.png and assets/icon/icon.png
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024
SS = 4  # supersample factor
W = SIZE * SS


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def main():
    top = (0xDC, 0x26, 0x26)
    bottom = (0x45, 0x0A, 0x0A)

    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    mask = Image.new("L", (W, W), 0)
    md = ImageDraw.Draw(mask)
    radius = int(0.22 * W)
    md.rounded_rectangle([0, 0, W - 1, W - 1], radius=radius, fill=255)

    gradient = Image.new("RGB", (1, W))
    for y in range(W):
        gradient.putpixel((0, y), lerp(top, bottom, y / W))
    gradient = gradient.resize((W, W))
    img.paste(gradient, (0, 0), mask)

    draw = ImageDraw.Draw(img)
    s = W / SIZE  # scale factor to logical 1024 coords

    def pt(x, y):
        return (x * s, y * s)

    # Pulse line: flat -> spike -> trough -> rise -> arrow shaft.
    points = [
        pt(130, 540),
        pt(330, 540),
        pt(405, 370),
        pt(490, 710),
        pt(565, 470),
        pt(640, 540),
        pt(845, 540),
    ]
    width = int(44 * s)
    draw.line(points, fill=(255, 255, 255, 255), width=width, joint="curve")
    for x, y in points:
        r = width // 2
        draw.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 255))

    # Arrowhead at the right end of the shaft.
    tip = pt(905, 540)
    top_corner = pt(790, 440)
    bottom_corner = pt(790, 640)
    draw.polygon([tip, top_corner, bottom_corner], fill=(255, 255, 255, 255))

    # Re-apply the rounded mask so anti-aliased edges stay inside the tile.
    out = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    out = out.resize((SIZE, SIZE), Image.LANCZOS)

    for rel in ("assets/branding/logo.png", "assets/icon/icon.png"):
        path = ROOT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        out.save(path)
        print(f"wrote {path} ({SIZE}x{SIZE})")


if __name__ == "__main__":
    main()
