"""Puts a vehicle's five preview renders on one sheet (review/<id>/sheet.png).

    py pipeline/vehicles/review_sheet.py <id> [...]
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
for vid in sys.argv[1:]:
    d = os.path.join(ROOT, "assets-src", "vehicles", "review", vid)
    out = Image.new("RGB", (1200, 1200), (255, 255, 255))
    for i, n in enumerate(["q34_front", "q34_rear", "left", "front", "rear"]):
        out.paste(Image.open(os.path.join(d, n + ".png")).convert("RGB").resize((600, 400)), ((i % 2) * 600, (i // 2) * 400))
    out.save(os.path.join(d, "sheet.png"))
    print(os.path.join(d, "sheet.png"))
