"""The app's icons -> game/assets/ui/icon_*.png: a white shield with the
service's blue band under a red-blue roof beacon, on night blue.
Fictional: no real emblem.

    py pipeline/make_icon.py
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "game" / "assets" / "ui"
NAVY = (14, 30, 66)
BLUE = (22, 70, 160)
RED = (220, 36, 40)
LBLUE = (40, 110, 240)


def emblem(size: int, scale: float, mono: bool = False) -> Image.Image:
    """The foreground: shield + beacon, centred, `scale` of the canvas."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s = size * scale
    cx, cy = size / 2, size / 2 + s * 0.06
    w, h = s * 0.62, s * 0.74
    top = cy - h * 0.42
    shield = [(cx - w / 2, top), (cx + w / 2, top), (cx + w / 2, top + h * 0.5), (cx, top + h),
              (cx - w / 2, top + h * 0.5)]
    white = (255, 255, 255, 255)
    d.polygon(shield, fill=white)
    if not mono:
        # The blue band across the shield.
        band = [(cx - w / 2, top + h * 0.36), (cx + w / 2, top + h * 0.36), (cx + w / 2, top + h * 0.5),
                (cx + w * 0.4, top + h * 0.6), (cx - w * 0.4, top + h * 0.6), (cx - w / 2, top + h * 0.5)]
        d.polygon(band, fill=BLUE + (255,))
    # The beacon on top: red half, blue half.
    bw, bh = s * 0.5, s * 0.14
    by = top - bh - s * 0.03
    d.rounded_rectangle([cx - bw / 2, by, cx, by + bh], radius=bh * 0.4, fill=white if mono else RED + (255,))
    d.rounded_rectangle([cx, by, cx + bw / 2, by + bh], radius=bh * 0.4, fill=white if mono else LBLUE + (255,))
    return img


def main() -> None:
    UI.mkdir(parents=True, exist_ok=True)
    bg = Image.new("RGBA", (432, 432), NAVY + (255,))
    bg.save(UI / "icon_adaptive_bg.png")
    # Adaptive icons: the safe zone is the middle 66%.
    emblem(432, 0.62).save(UI / "icon_adaptive_fg.png")
    emblem(432, 0.62, mono=True).save(UI / "icon_adaptive_mono.png")
    full = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    ImageDraw.Draw(full).rounded_rectangle([0, 0, 191, 191], radius=40, fill=NAVY + (255,))
    full.alpha_composite(emblem(192, 0.86))
    full.save(UI / "icon_192.png")
    full.resize((128, 128), Image.LANCZOS).save(UI / "icon.png")
    print("wrote icons to", UI)


if __name__ == "__main__":
    main()
