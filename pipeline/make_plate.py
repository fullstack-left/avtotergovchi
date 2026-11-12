"""The game's number plate -> game/assets/cars/plate_navkent.png (520 x 112 mm).

Navkent's plates use the made-up region code 00 and a plain "NK" mark in
place of any real flag or emblem (docs/01-konsepsiya.md: everything fictional).

    py pipeline/make_plate.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "assets" / "cars" / "plate_navkent.png"
FONT = ROOT / "game" / "assets" / "fonts" / "Inter.ttf"
BOLD = ROOT / "game" / "assets" / "fonts" / "Montserrat-ExtraBold.ttf"

W, H = 1040, 224


def main() -> None:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([2, 2, W - 3, H - 3], radius=22, fill=(250, 250, 248), outline=(20, 20, 22), width=8)
    # Region code box.
    d.line([(190, 14), (190, H - 14)], fill=(20, 20, 22), width=7)
    big = ImageFont.truetype(str(BOLD), 150)
    d.text((95, H / 2 + 6), "00", font=big, fill=(18, 18, 20), anchor="mm")
    d.text((565, H / 2 + 6), "A 001 TA", font=big, fill=(18, 18, 20), anchor="mm")
    small = ImageFont.truetype(str(FONT), 54)
    d.rounded_rectangle([925, 40, 1012, 184], radius=10, fill=(30, 70, 150))
    d.text((968, 112), "NK", font=small, fill=(255, 255, 255), anchor="mm")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
