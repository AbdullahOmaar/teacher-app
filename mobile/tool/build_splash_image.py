#!/usr/bin/env python3
"""Compose the native-splash image from the web boot-splash assets.

Mirror of the web boot-splash (index.html #boot-splash, default state):
  doffy mascot on top + the name «مستر» below it, on a transparent
  background (the native background colour comes from
  flutter_native_splash.yaml: #f7f8fc light / #0e1120 dark).

Sources (single source of truth — the web assets, no copies):
  mascot : ../public/mascot/doffy-splash.webp  (374x384, transparent)
  font   : assets/fonts/IBMPlexSansArabic-Bold.ttf (weight 700 — the
           bundled weight; the web synthesises 800, we use 700 as-is)
  name colours: #141a2e light / #f2f4fa dark (index.html .boot-name)

Deliberately NOT included: /logo.svg — on the web it is shown ONLY
when the mascot is off (:root[data-mascot="off"] #boot-logo); a native
splash has no such state, and the default state users see is doffy +
name. Showing both at once would deviate from the web layout.

Outputs (regenerate with: python3 tool/build_splash_image.py):
  tool/brand/splash.png       (light text)
  tool/brand/splash_dark.png  (light text for the dark background)

Geometry mirrors the web ratio (doffy 150px : name 21px) at 560px
doffy width. flutter_native_splash scales the image per density, so
the block displays at ~150dp wide on Android / ~190pt on iOS.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent  # mobile/
DOFFY_SRC = ROOT.parent / "public" / "mascot" / "doffy-splash.webp"
FONT_SRC = ROOT / "assets" / "fonts" / "IBMPlexSansArabic-Bold.ttf"
OUT_DIR = ROOT / "tool" / "brand"

DOFFY_WIDTH = 560
GAP = 36
PAD_X = 48
PAD_Y = 48
FONT_SIZE = 84
TEXT_LIGHT = (20, 26, 46, 255)  # #141a2e
TEXT_DARK = (242, 244, 250, 255)  # #f2f4fa


def build(text_fill: str) -> Image.Image:
    doffy = Image.open(DOFFY_SRC).convert("RGBA")
    scale = DOFFY_WIDTH / doffy.width
    doffy = doffy.resize(
        (DOFFY_WIDTH, round(doffy.height * scale)), Image.LANCZOS
    )
    font = ImageFont.truetype(str(FONT_SRC), FONT_SIZE)
    # Measure the name first so the canvas fits the wider element.
    probe = Image.new("RGBA", (10, 10))
    probe_draw = ImageDraw.Draw(probe)
    bbox = probe_draw.textbbox((0, 0), "مستر", font=font)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]

    width = max(DOFFY_WIDTH, text_w) + 2 * PAD_X
    height = doffy.height + GAP + text_h + 2 * PAD_Y
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    canvas.alpha_composite(doffy, ((width - doffy.width) // 2, PAD_Y))
    draw = ImageDraw.Draw(canvas)
    draw.text(
        (width // 2, PAD_Y + doffy.height + GAP - bbox[1]),
        "مستر",
        font=font,
        fill=text_fill,
        anchor="ma",
    )
    return canvas


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, fill in (("splash.png", TEXT_LIGHT), ("splash_dark.png", TEXT_DARK)):
        out = OUT_DIR / name
        build(fill).save(out)
        print(f"wrote {out} {Image.open(out).size}")


if __name__ == "__main__":
    main()
