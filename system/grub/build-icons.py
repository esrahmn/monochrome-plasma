#!/usr/bin/env python3
"""Generate the monogrub icons/ folder and logo.png.

GRUB only looks for icons in <theme>/icons/<class>.png, where <class> is the
--class of a menu entry (cachyos, windows, advanced_options, ...).
All icons here are white, 64x64, transparent, to match the monochrome look.
"""
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
THEME = HERE / "themes" / "monogrub"
OUT = THEME / "icons"
# Source icons: https://github.com/rats-scamper/LoboGrubTheme (GPLv3), cloned to ~/LoboGrubTheme
LOBO = Path.home() / "LoboGrubTheme" / "lobocorp" / "icons"
CACHY = Path("/usr/share/grub/themes/cachyos/icons/cachyos.png")  # official CachyOS logo
PENTAGRAM = HERE / "assets" / "pentagram.png"

WHITE = (242, 242, 242)
SIZE = 64


def whiten(src: Path) -> Image.Image:
    """Keep the alpha shape of an icon, paint it white."""
    im = Image.open(src).convert("RGBA")
    out = Image.new("RGBA", im.size, WHITE + (0,))
    out.putalpha(im.getchannel("A"))
    return out.resize((SIZE, SIZE), Image.LANCZOS)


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
    mapping = {
        "windows": "windows.png",
        "advanced_options": "advanced_options.png",
        "uefi_firmware_settings": "uefi_firmware_settings.png",
        "efi": "efi.png",
        "gnu-linux": "gnu-linux.png",
        "linux": "linux.png",
        "unknown": "unknown.png",
    }
    for name, src in mapping.items():
        whiten(LOBO / src).save(OUT / f"{name}.png")
    snapshots_icon().save(OUT / "snapshots.png")

    # drop misplaced root-level icons (GRUB never read them; arch.png was the Arch logo)
    for stale in ("arch.png", "cachyos.png", "efi.png", "windows.png", "advanced_options.png"):
        p = THEME / stale
        if p.exists():
            p.unlink()

    print("icons:", ", ".join(sorted(p.name for p in OUT.iterdir())))


if __name__ == "__main__":
    main()
