"""The patrol car's door lettering -> game/assets/cars/livery_text.png.

Dark blue on transparent: "YPX" and the service's name, drawn on both
sides of the patrol car by police_livery.gdshader (object space).

    py pipeline/make_livery.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "assets" / "cars" / "livery_text.png"
BOLD = ROOT / "game" / "assets" / "fonts" / "Montserrat-ExtraBold.ttf"
INK = (14, 52, 128, 255)


def main() -> None:
    w, h = 2048, 256
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    big = ImageFont.truetype(str(BOLD), 200)
    d.text((40, h / 2), "YPX", font=big, fill=INK, anchor="lm")
    x = 40 + d.textlength("YPX", font=big) + 50
    d.rectangle([x, 40, x + 14, h - 40], fill=INK)
    small = ImageFont.truetype(str(BOLD), 92)
    d.text((x + 50, h / 2), "YOʻL PATRUL XIZMATI", font=small, fill=INK, anchor="lm")
    img.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
