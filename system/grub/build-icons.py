#!/usr/bin/env python3
"""Generate the monogrub icons/ folder and logo.png.

GRUB only looks for icons in <theme>/icons/<class>.png, where <class> is the
--class of a menu entry (cachyos, windows, advanced_options, ...).
All icons here are white, 64x64, transparent, to match the monochrome look.
"""
import math
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
THEME = HERE / "themes" / "monogrub"
OUT = THEME / "icons"
CACHY = Path("/usr/share/grub/themes/cachyos/icons/cachyos.png")  # official CachyOS logo
PENTAGRAM = HERE / "assets" / "pentagram.png"

WHITE = (242, 242, 242)
SIZE = 64


S = SIZE * 4                      # draw at 4x, then downsample
INK = WHITE + (255,)
CLEAR = (0, 0, 0, 0)


def _canvas():
    im = Image.new("RGBA", (S, S), CLEAR)
    return im, ImageDraw.Draw(im)


def _done(im: Image.Image) -> Image.Image:
    return im.resize((SIZE, SIZE), Image.LANCZOS)


def windows_icon() -> Image.Image:
    im, d = _canvas()
    margin, gap = 40, 12
    side = (S - 2 * margin - gap) // 2
    for ix in (0, 1):
        for iy in (0, 1):
            x, y = margin + ix * (side + gap), margin + iy * (side + gap)
            d.rounded_rectangle((x, y, x + side, y + side), radius=14, fill=INK)
    return _done(im)


def cube_icon() -> Image.Image:
    """Isometric cube: three separated faces."""
    im, d = _canvas()
    c, r = S // 2, 108
    pts = {a: (c + r * math.cos(math.radians(a)), c + r * math.sin(math.radians(a)))
           for a in (-90, -30, 30, 90, 150, 210)}
    mid = (c, c)
    faces = [
        ([pts[-90], pts[-30], mid, pts[210]], 255),   # top
        ([pts[-30], pts[30], pts[90], mid], 232),     # right
        ([pts[210], mid, pts[90], pts[150]], 200),    # left
    ]
    for poly, alpha in faces:
        cx = sum(x for x, _ in poly) / 4
        cy = sum(y for _, y in poly) / 4
        shrunk = [(cx + (x - cx) * 0.9, cy + (y - cy) * 0.9) for x, y in poly]
        d.polygon(shrunk, fill=WHITE + (alpha,))
    return _done(im)


def gear_icon() -> Image.Image:
    im, d = _canvas()
    c, body, tip, hole = S // 2, 80, 108, 32
    d.ellipse((c - body, c - body, c + body, c + body), fill=INK)
    for i in range(8):
        th = math.radians(i * 45)
        cs, sn = math.cos(th), math.sin(th)
        quad = []
        for rad, half in ((body - 10, 24), (tip, 18), (tip, -18), (body - 10, -24)):
            quad.append((c + rad * cs - half * sn, c + rad * sn + half * cs))
        d.polygon(quad, fill=INK)
    d.ellipse((c - hole, c - hole, c + hole, c + hole), fill=CLEAR)
    return _done(im)


def chip_icon() -> Image.Image:
    im, d = _canvas()
    d.rounded_rectangle((64, 64, 192, 192), radius=20, outline=INK, width=20)
    d.rounded_rectangle((100, 100, 156, 156), radius=8, fill=INK)
    for p in (92, 128, 164):
        d.rounded_rectangle((32, p - 7, 62, p + 7), radius=4, fill=INK)
        d.rounded_rectangle((194, p - 7, 224, p + 7), radius=4, fill=INK)
        d.rounded_rectangle((p - 7, 32, p + 7, 62), radius=4, fill=INK)
        d.rounded_rectangle((p - 7, 194, p + 7, 224), radius=4, fill=INK)
    return _done(im)


def penguin_icon() -> Image.Image:
    im, d = _canvas()
    d.ellipse((78, 208, 122, 238), fill=INK)          # feet
    d.ellipse((134, 208, 178, 238), fill=INK)
    d.ellipse((40, 116, 86, 196), fill=INK)           # flippers
    d.ellipse((170, 116, 216, 196), fill=INK)
    d.ellipse((60, 86, 196, 226), fill=INK)           # body
    d.ellipse((82, 20, 174, 112), fill=INK)           # head
    d.ellipse((88, 112, 168, 212), fill=CLEAR)        # belly
    d.ellipse((106, 50, 120, 68), fill=CLEAR)         # eyes
    d.ellipse((136, 50, 150, 68), fill=CLEAR)
    d.polygon([(112, 76), (144, 76), (128, 98)], fill=CLEAR)   # beak
    return _done(im)


def unknown_icon() -> Image.Image:
    im, d = _canvas()
    d.ellipse((20, 20, 236, 236), outline=INK, width=18)
    d.arc((94, 70, 162, 138), start=180, end=90, fill=INK, width=20)
    d.line((128, 136, 128, 162), fill=INK, width=20)
    d.ellipse((116, 178, 140, 202), fill=INK)
    return _done(im)


def snapshots_icon() -> Image.Image:
    """Clock with a circular arrow, drawn at 4x then downsampled."""
    s = SIZE * 4
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c, r, w = s // 2, int(s * 0.36), int(s * 0.075)
    col = WHITE + (255,)
    d.arc((c - r, c - r, c + r, c + r), start=60, end=330, fill=col, width=w)
    # arrow head at the end of the arc (angle 330 deg, clockwise)
    import math
    th = math.radians(330)
    px, py = c + r * math.cos(th), c + r * math.sin(th)
    tx, ty = -math.sin(th), math.cos(th)          # tangent
    nx, ny = math.cos(th), math.sin(th)           # normal
    L, H = s * 0.17, s * 0.15
    d.polygon([(px + tx * L, py + ty * L),
               (px + nx * H, py + ny * H),
               (px - nx * H, py - ny * H)], fill=col)
    # clock hands
    d.line((c, c, c, c - int(r * 0.62)), fill=col, width=w)
    d.line((c, c, c + int(r * 0.45), c + int(r * 0.25)), fill=col, width=w)
    return im.resize((SIZE, SIZE), Image.LANCZOS)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)

    # CachyOS: the real logo, not Arch
    Image.open(CACHY).convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS).save(OUT / "cachyos.png")

    # classes used by GRUB entries on this machine
    icons = {
        "windows": windows_icon(),
        "advanced_options": cube_icon(),
        "uefi_firmware_settings": gear_icon(),
        "efi": chip_icon(),
        "gnu-linux": penguin_icon(),
        "linux": penguin_icon(),
        "unknown": unknown_icon(),
    }
    for name, im in icons.items():
        im.save(OUT / f"{name}.png")
    snapshots_icon().save(OUT / "snapshots.png")

    # drop misplaced root-level icons (GRUB never read them; arch.png was the Arch logo)
    for stale in ("arch.png", "cachyos.png", "efi.png", "windows.png", "advanced_options.png"):
        p = THEME / stale
        if p.exists():
            p.unlink()

    print("icons:", ", ".join(sorted(p.name for p in OUT.iterdir())))


if __name__ == "__main__":
    main()
