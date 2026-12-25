#!/usr/bin/env python3
"""Draws every icon from the TesseraMark geometry in lib/core/design/widgets.dart.

Run from the project root:  python3 tool/icons/generate.py   (needs Pillow)
"""
import json
import pathlib

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets"
COBALT, SAFFRON, WHITE = (0x23, 0x42, 0xD0), (0xF6, 0xC4, 0x4F), (255, 255, 255)
LIGHT = dict(ground=(0xF5, 0xF6, 0xF9), tile=COBALT, accent=(0xE3, 0xA0, 0x12))
DARK = dict(ground=(0x0C, 0x0F, 0x15), tile=(0x94, 0xA8, 0xFF), accent=SAFFRON)
SS = 4  # supersampling


def mark(size, tile, accent):
    """The mark on a transparent square of `size` px. Units are 1/100 of the side."""
    n = size * SS
    u = n / 100
    im = Image.new("RGBA", (n, n), (*tile, 0))
    d = ImageDraw.Draw(im)
    for box in ((6, 6, 58, 58), (6, 64, 34, 94), (40, 64, 94, 94)):
        d.rounded_rectangle([v * u for v in box], 9 * u, fill=(*tile, 255))
    # The lifted tile: 27x42 centred on (80, 32), turned 0.26 rad clockwise.
    t = Image.new("RGBA", (n, n), (*accent, 0))
    ImageDraw.Draw(t).rounded_rectangle([(80 - 13.5) * u, 11 * u, (80 + 13.5) * u, 53 * u], 9 * u, fill=(*accent, 255))
    t = t.rotate(-14.897, resample=Image.BICUBIC, center=(80 * u, 32 * u))
    im.alpha_composite(t)
    return im.resize((size, size), Image.LANCZOS)


def icon(size, fill=0.58, bg=COBALT, tile=WHITE, accent=SAFFRON, radius=0.0, alpha=True):
    """The mark centred on a filled square. `radius` rounds the square's corners (fraction of side)."""
    n = size * SS
    base = Image.new("RGBA", (n, n), (*bg, 0))
    ImageDraw.Draw(base).rounded_rectangle([0, 0, n - 1, n - 1], radius * n, fill=(*bg, 255))
    base = base.resize((size, size), Image.LANCZOS)
    m = mark(max(1, round(size * fill)), tile, accent)
    base.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
    return base if alpha else base.convert("RGB")


def layer(size, fill, tile, accent):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    m = mark(round(size * fill), tile, accent)
    im.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
    return im


def save(im, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)


def android():
    for name, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
        save(icon(round(48 * k), radius=0.22), RES / f"mipmap-{name}/ic_launcher.png")
        # Adaptive layers are 108 dp; launchers mask them, and the middle 66 dp is always visible.
        save(layer(round(108 * k), 0.42, WHITE, SAFFRON), RES / f"mipmap-{name}/ic_launcher_foreground.png")
        save(layer(round(108 * k), 0.42, WHITE, WHITE), RES / f"mipmap-{name}/ic_launcher_monochrome.png")
        save(layer(round(24 * k), 0.88, WHITE, WHITE), RES / f"drawable-{name}/ic_notification.png")
        save(mark(round(96 * k), LIGHT["tile"], LIGHT["accent"]), RES / f"drawable-{name}/splash_mark.png")
        save(mark(round(96 * k), DARK["tile"], DARK["accent"]), RES / f"drawable-night-{name}/splash_mark.png")
        # Android 12+ draws the splash icon at 288 dp and shows the inner two thirds.
        save(layer(round(288 * k), 0.34, LIGHT["tile"], LIGHT["accent"]), RES / f"drawable-{name}/splash_icon.png")
        save(layer(round(288 * k), 0.34, DARK["tile"], DARK["accent"]), RES / f"drawable-night-{name}/splash_icon.png")


def ios():
    contents = json.loads((IOS / "AppIcon.appiconset/Contents.json").read_text())
    for img in contents["images"]:
        px = round(float(img["size"].split("x")[0]) * int(img["scale"][0]))
        save(icon(px, alpha=False), IOS / "AppIcon.appiconset" / img["filename"])
    images = []
    for k in (1, 2, 3):
        for dark in (False, True):
            p = DARK if dark else LIGHT
            name = f"LaunchImage{'-dark' if dark else ''}{'' if k == 1 else f'@{k}x'}.png"
            save(mark(96 * k, p["tile"], p["accent"]), IOS / "LaunchImage.imageset" / name)
            entry = {"idiom": "universal", "filename": name, "scale": f"{k}x"}
            if dark:
                entry["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
            images.append(entry)
    write(IOS / "LaunchImage.imageset/Contents.json", {"images": images})

    def colour(c):
        return {"color-space": "srgb", "components": dict(zip(("red", "green", "blue", "alpha"), [f"0x{v:02X}" for v in c] + ["1.000"]))}

    write(IOS / "LaunchGround.colorset/Contents.json", {"colors": [
        {"idiom": "universal", "color": colour(LIGHT["ground"])},
        {"idiom": "universal", "color": colour(DARK["ground"]), "appearances": [{"appearance": "luminosity", "value": "dark"}]},
    ]})


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({**data, "info": {"version": 1, "author": "xcode"}}, indent=2) + "\n")


def web():
    for px in (192, 512):
        save(icon(px, radius=0.22), ROOT / f"web/icons/Icon-{px}.png")
        save(icon(px, fill=0.48), ROOT / f"web/icons/Icon-maskable-{px}.png")
    save(icon(32, fill=0.72, radius=0.22), ROOT / "web/favicon.png")


def store():
    save(icon(512, alpha=False), ROOT / "docs/store/play-icon-512.png")
    w, h = 1024, 500
    im = Image.new("RGBA", (w, h), (*COBALT, 255))
    m = mark(230, WHITE, SAFFRON)
    im.alpha_composite(m, (110, (h - 230) // 2))
    d = ImageDraw.Draw(im)
    title = ImageFont.truetype(str(ROOT / "assets/fonts/BricolageGrotesque.ttf"), 104)
    title.set_variation_by_axes([96, 700, 100])
    body = ImageFont.truetype(str(ROOT / "assets/fonts/Figtree.ttf"), 32)
    body.set_variation_by_axes([500])
    d.text((400, 236), "Tessera", font=title, fill=WHITE, anchor="ls")
    d.text((404, 296), "Your photos, arranged by you.", font=body, fill=(0xE1, 0xE7, 0xFD), anchor="ls")
    save(im.convert("RGB"), ROOT / "docs/store/feature-graphic-1024x500.png")


if __name__ == "__main__":
    android(), ios(), web(), store()
    print("Icons written.")
