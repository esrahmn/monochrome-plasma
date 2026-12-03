#!/usr/bin/env python3
"""Build the glass look of monogrub (1920x1080).

* background.png : wallpaper with a dark, translucent glass card baked in
                   (GRUB can't blur, but the wallpaper is static, so we blur it ourselves)
* select_*.png   : translucent rounded selection pill (9-slice)
* item_*.png     : fully transparent 9-slice with the SAME padding as the pill,
                   so selected and unselected rows line up (GRUB shifts the selected
                   row down by the pill padding otherwise)
* *.pf2          : OpenRunde fonts (same family as the MacSDDM login screen)
* logo.png       : pentagram monogram
* theme.txt      : generated, so coordinates and font names always match
The untouched wallpaper is kept in assets/background-base.png.

GRUB geometry notes (grub-core/gfxmenu/gui_list.c):
  pill height  = item_height + 2 * PILL_R, starting at the row's top
  row pitch    = item_height + item_spacing
  icon x       = menu left + PILL_R
  visible rows = (menu height + spacing - 2*PILL_R) // pitch
"""
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

HERE = Path(__file__).resolve().parent
THEME = HERE / "themes" / "monogrub"
ASSETS = HERE / "assets"
FONT_DIR = HERE.parent / "sddm" / "themes" / "MacSDDM" / "assets" / "fonts"
PENTAGRAM = ASSETS / "pentagram.png"

W, H = 1920, 1080

# ---- layout (single source of truth) ---------------------------------------
PILL_R = 14                       # selection pill corner radius == its padding
PILL_H = 56                       # visible height of the selection pill
ROW_GAP = 6                       # empty space between two pills
ITEM_H = PILL_H - 2 * PILL_R      # GRUB item_height (28)
PITCH = PILL_H + ROW_GAP          # distance between rows (62)
ROWS = 4                          # visible rows (CachyOS, Advanced, Windows, UEFI); bump to 5 if you have a snapshots entry

CARD = dict(x=72, y=410, w=600, h=128 + 20 + ROWS * PITCH - ROW_GAP + 28, r=36)   # h fits the rows
PAD = 40                          # card inner padding for header / divider / progress
LOGO = dict(x=CARD["x"] + PAD, y=CARD["y"] + 32, size=72)
TITLE = dict(x=LOGO["x"] + 88, y=LOGO["y"] - 2)
SUBTITLE = dict(x=LOGO["x"] + 90, y=LOGO["y"] + 50)
DIVIDER_Y = CARD["y"] + 128
MENU_SIDE = 26                    # card edge -> pill edge
MENU = dict(
    x=CARD["x"] + MENU_SIDE, y=DIVIDER_Y + 20, w=CARD["w"] - 2 * MENU_SIDE,
    item_h=ITEM_H, gap=PITCH - ITEM_H, icon=36, icon_gap=16,
)
MENU["h"] = ROWS * PITCH - ROW_GAP + 8          # a few px of slack so all rows fit
HINT = dict(x=1148, y=1020, w=724)
# countdown: thin line on the bottom row, left of the hint text (outside the card)
PROGRESS = dict(x=1200, y=HINT["y"] + 10, w=300, h=3)

FONTS = {  # key: (otf, family, size)
    "reg14": ("OpenRunde-Regular.otf", "runde", 14),
    "reg18": ("OpenRunde-Regular.otf", "runde", 18),
    "reg24": ("OpenRunde-Regular.otf", "runde", 24),
    "bold24": ("OpenRunde-Semibold.otf", "rundebold", 24),
    "bold40": ("OpenRunde-Semibold.otf", "rundebold", 40),
}


def rounded_mask(size, r, ss=4):
    w, h = size
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * ss - 1, h * ss - 1), r * ss, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def glass_image() -> Image.Image:
    """Wallpaper + dark translucent card (RGB, 1920x1080)."""
    ASSETS.mkdir(exist_ok=True)
    base_path = ASSETS / "background-base.png"
    if not base_path.exists():
        shutil.copy2(THEME / "background.png", base_path)
    base = Image.open(base_path).convert("RGB").resize((W, H), Image.LANCZOS)

    x, y, w, h, r = (CARD[k] for k in "xywhr")
    pad = 90
    blurred = base.crop((x - pad, y - pad, x + w + pad, y + h + pad)).filter(ImageFilter.GaussianBlur(26))
    blurred = ImageEnhance.Brightness(blurred).enhance(0.28)          # sink into the black
    card = blurred.crop((pad, pad, pad + w, pad + h)).convert("RGBA")

    grad = Image.linear_gradient("L").resize((w, h))                  # 0 top -> 255 bottom
    tint = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    tint.putalpha(grad.point(lambda v: int(3 * (1 - v / 255))))      # barely-there top sheen
    card = Image.alpha_composite(card, tint)

    mask = rounded_mask((w, h), r)
    inner = Image.new("L", (w, h), 0)
    inner.paste(rounded_mask((w - 2, h - 2), r - 1), (1, 1))
    ring = ImageChops.subtract(mask, inner)                           # 1px outline
    ring_a = ImageChops.multiply(grad.point(lambda v: int(16 - 11 * v / 255)), ring)
    border = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    border.putalpha(ring_a)
    card = Image.alpha_composite(card, border)

    out = base.convert("RGBA")
    shadow = Image.new("L", (W, H), 0)
    shadow.paste(mask, (x, y + 14))
    shadow = shadow.filter(ImageFilter.GaussianBlur(30)).point(lambda v: int(v * 0.45))
    out.paste((0, 0, 0, 255), mask=shadow)
    out.paste(card, (x, y), mask)

    line = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    ImageDraw.Draw(line).line((LOGO["x"], DIVIDER_Y, CARD["x"] + w - PAD, DIVIDER_Y), fill=(255, 255, 255, 14), width=1)
    return Image.alpha_composite(out, line).convert("RGB")


def build_pill():
    r = PILL_R
    s, ss = 2 * r + 2, 8
    im = Image.new("RGBA", (s * ss, s * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, s * ss - 1, s * ss - 1), r * ss, fill=(255, 255, 255, 10))
    d.rounded_rectangle((0, 0, s * ss - 1, s * ss - 1), r * ss, outline=(255, 255, 255, 24), width=ss)
    im = im.resize((s, s), Image.LANCZOS)
    c = r
    parts = {
        "nw": (0, 0, r, r), "n": (c, 0, c + 1, r), "ne": (s - r, 0, s, r),
        "w": (0, c, r, c + 1), "c": (c, c, c + 1, c + 1), "e": (s - r, c, s, c + 1),
        "sw": (0, s - r, r, s), "s": (c, s - r, c + 1, s), "se": (s - r, s - r, s, s),
    }
    for name, box in parts.items():
        piece = im.crop(box)
        piece.save(THEME / f"select_{name}.png")
        Image.new("RGBA", piece.size, (0, 0, 0, 0)).save(THEME / f"item_{name}.png")


def pf2_name(path: Path) -> str:
    b = path.read_bytes()
    i = b.find(b"NAME")
    n = int.from_bytes(b[i + 4:i + 8], "big")
    return b[i + 8:i + 8 + n].rstrip(b"\0").decode()


def build_fonts() -> dict:
    names = {}
    for key, (otf, family, size) in FONTS.items():
        out = THEME / f"{family}-{size}.pf2"
        subprocess.run(["grub-mkfont", "-s", str(size), "-n", family,
                        "-r", "0x20-0x7e,0xa0-0x17f,0x2010-0x2027",
                        "-o", str(out), str(FONT_DIR / otf)], check=True)
        names[key] = pf2_name(out)
    return names


def theme_txt(f: dict) -> str:
    m, p = MENU, PROGRESS
    return f'''# MonoGrub: glass GRUB theme for Monochrome Plasma. GENERATED by build-glass.py, edit there.
# Layout follows LoboGrubTheme (logo + title, menu bottom-left, hints bottom-right).
# Icons are read from icons/<class>.png.

title-text: ""
desktop-image: "background.png"
desktop-color: "#000000"

+ image {{
  left = {LOGO["x"]}
  top = {LOGO["y"]}
  width = {LOGO["size"]}
  height = {LOGO["size"]}
  file = "logo.png"
}}

+ label {{
  left = {TITLE["x"]}
  top = {TITLE["y"]}
  align = "left"
  text = "Monochrome"
  color = "#f5f5f5"
  font = "{f["bold40"]}"
}}

+ label {{
  left = {SUBTITLE["x"]}
  top = {SUBTITLE["y"]}
  align = "left"
  text = "Choose an operating system to start"
  color = "#8f8f8f"
  font = "{f["reg18"]}"
}}

+ boot_menu {{
  left = {m["x"]}
  top = {m["y"]}
  width = {m["w"]}
  height = {m["h"]}
  item_font = "{f["reg24"]}"
  item_color = "#9c9c9c"
  selected_item_font = "{f["bold24"]}"
  selected_item_color = "#ffffff"
  item_pixmap_style = "item_*.png"
  selected_item_pixmap_style = "select_*.png"
  icon_width = {m["icon"]}
  icon_height = {m["icon"]}
  item_icon_space = {m["icon_gap"]}
  item_height = {m["item_h"]}
  item_padding = 0
  item_spacing = {m["gap"]}
  scrollbar = false
}}

# countdown as a thin line
+ progress_bar {{
  id = "__timeout__"
  left = {p["x"]}
  top = {p["y"]}
  width = {p["w"]}
  height = {p["h"]}
  show_text = false
  fg_color = "#8a8a8a"
  bg_color = "#1a1a1a"
  border_color = "#1a1a1a"
}}

+ label {{
  left = {HINT["x"]}
  top = {HINT["y"]}
  width = {HINT["w"]}
  align = "right"
  text = "Enter  Select        E  Options        C  Command"
  color = "#8f8f8f"
  font = "{f["reg14"]}"
}}
'''


def main() -> None:
    glass_image().save(THEME / "background.png")
    build_pill()
    logo = Image.open(PENTAGRAM).convert("RGBA").resize((LOGO["size"], LOGO["size"]), Image.LANCZOS)
    logo.save(THEME / "logo.png")
    names = build_fonts()
    (THEME / "theme.txt").write_text(theme_txt(names))
    print("fonts:", names)
    print("ok")


if __name__ == "__main__":
    main()
