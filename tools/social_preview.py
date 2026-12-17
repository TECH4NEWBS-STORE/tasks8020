#!/usr/bin/env python3
"""Draws the 1280x640 GitHub social preview (social-preview.png) from icons/256.png."""
import os, sys
from PIL import Image, ImageDraw, ImageFont
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
W, H = 1280, 640
img = Image.new("RGB", (W, H), (14, 22, 36))
d = ImageDraw.Draw(img)
for y in range(H):  # soft vertical gradient
    t = y / H
    d.line([(0, y), (W, y)], fill=(int(14 + 10 * t), int(22 + 14 * t), int(36 + 30 * t)))
logo = Image.open(os.path.join(root, "icons", "256.png")).convert("RGBA").resize((360, 360), Image.LANCZOS)
img.paste(logo, (110, (H - 360) // 2), logo)
bold = "/usr/share/fonts/google-noto/NotoSans-Bold.ttf"
reg = "/usr/share/fonts/google-noto/NotoSans-Regular.ttf"
x = 540
d.text((x, 190), "Tasks8020", font=ImageFont.truetype(bold, 104), fill=(240, 244, 250))
d.text((x, 330), "CalDAV tasks for Sailfish OS", font=ImageFont.truetype(reg, 44), fill=(150, 200, 250))
d.text((x, 395), "on the Commodore Callback 8020", font=ImageFont.truetype(reg, 44), fill=(150, 200, 250))
img.save(sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "social-preview.png"))
