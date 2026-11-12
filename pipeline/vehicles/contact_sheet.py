"""Lays the part renders of parts_sheet.py out on labelled sheets.

    py pipeline/vehicles/contact_sheet.py <parts_dir> <out_prefix> [per_sheet]
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

src, out = sys.argv[1], sys.argv[2]
per = int(sys.argv[3]) if len(sys.argv) > 3 else 12
names = sorted({os.path.basename(p).rsplit("__", 1)[0] for p in glob.glob(os.path.join(src, "*__0.png"))})
cols = 2
for sheet in range(0, len(names), per):
    chunk = names[sheet:sheet + per]
    rows = (len(chunk) + cols - 1) // cols
    img = Image.new("RGB", (cols * 720, rows * 256), (40, 40, 40))
    d = ImageDraw.Draw(img)
    for i, n in enumerate(chunk):
        x, y = (i % cols) * 720, (i // cols) * 256
        for k in range(2):
            p = os.path.join(src, f"{n}__{k}.png")
            if os.path.exists(p):
                img.paste(Image.open(p).convert("RGB"), (x + k * 360, y + 14))
        d.text((x + 4, y + 1), n, fill=(255, 255, 0))
    img.save(f"{out}_{sheet // per}.png")
    print(f"{out}_{sheet // per}.png")
