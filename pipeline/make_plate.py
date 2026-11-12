"""The game's number plates (520 x 112 mm):
  game/assets/cars/plate_navkent.png  - the sample plate (menu cars)
  game/assets/cars/plate_police.png   - the patrol car's (blue, white figures)
  game/assets/cars/plates_atlas.png   - 64 plates for the traffic, 4 x 16,
  game/data/plates.json               - and their texts in atlas order.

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


LETTERS = "ABCDEFHIJKLMNOPQRSTUVXYZ"


def plate(text: str, bg=(250, 250, 248), ink=(18, 18, 20)) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([2, 2, W - 3, H - 3], radius=22, fill=bg, outline=ink, width=8)
    # Region code box.
    d.line([(190, 14), (190, H - 14)], fill=ink, width=7)
    big = ImageFont.truetype(str(BOLD), 150)
    region, rest = text.split(" ", 1)
    d.text((98, H / 2 + 6), region, font=ImageFont.truetype(str(BOLD), 122), fill=ink, anchor="mm")
    size = 150
    while size > 90 and d.textlength(rest, font=ImageFont.truetype(str(BOLD), size)) > 700:
        size -= 6
    d.text((560, H / 2 + 6), rest, font=ImageFont.truetype(str(BOLD), size), fill=ink, anchor="mm")
    small = ImageFont.truetype(str(FONT), 54)
    d.rounded_rectangle([925, 40, 1012, 184], radius=10, fill=(30, 70, 150))
    d.text((968, 112), "NK", font=small, fill=(255, 255, 255), anchor="mm")
    return img


def main() -> None:
    import json
    import random

    OUT.parent.mkdir(parents=True, exist_ok=True)
    plate("00 A 001 TA").save(OUT)
    # The service's cars: blue plates, white figures (as the police's own).
    plate("00 0712 P", bg=(28, 64, 140), ink=(250, 250, 250)).save(OUT.parent / "plate_police.png")
    rng = random.Random(20261112)
    texts = []
    cols, rows = 4, 16
    cw, chh = W // 2, H // 2
    atlas = Image.new("RGBA", (cols * cw, rows * chh), (0, 0, 0, 0))
    while len(texts) < cols * rows:
        if rng.random() < 0.8:
            t = f"00 {rng.choice(LETTERS)} {rng.randint(1, 999):03d} {rng.choice(LETTERS)}{rng.choice(LETTERS)}"
        else:
            t = f"00 {rng.randint(1, 999):03d} {''.join(rng.choice(LETTERS) for _ in range(3))}"
        if t in texts:
            continue
        i = len(texts)
        texts.append(t)
        atlas.paste(plate(t).resize((cw, chh), Image.LANCZOS), ((i % cols) * cw, (i // cols) * chh))
    atlas.save(OUT.parent / "plates_atlas.png")
    data = ROOT / "game" / "data" / "plates.json"
    data.write_text(json.dumps({"cols": cols, "rows": rows, "plates": texts}, ensure_ascii=False, indent=0),
                    encoding="utf-8")
    print("wrote", OUT, "plate_police.png, plates_atlas.png,", len(texts), "plates")


if __name__ == "__main__":
    main()
