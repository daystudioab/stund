#!/usr/bin/env python3
"""Ritar appikonen (Resources/AppIcon.png och .icns). Kräver Pillow."""
from PIL import Image, ImageDraw

S = 1024 * 2  # ritas i dubbel storlek och skalas ner för mjuka kanter
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
pad = int(S * 0.098)
d.rounded_rectangle([pad, pad, S - pad, S - pad], radius=int(S * 0.185), fill=(17, 17, 17, 255))
cx = cy = S // 2
r = int(S * 0.27)
w = int(S * 0.045)
# Urtavla: en ring som är öppen uppe till höger, som en klocka som går
d.arc([cx - r, cy - r, cx + r, cy + r], start=-40, end=265, fill=(255, 255, 255, 255), width=w)
# Play-triangel i mitten
t = int(S * 0.115)
d.polygon([(cx - t * 0.62, cy - t), (cx - t * 0.62, cy + t), (cx + t * 1.05, cy)], fill=(255, 255, 255, 255))
# Liten prick där ringen börjar
import math
a = math.radians(-65)
dot = int(S * 0.034)
px, py = cx + r * math.cos(a), cy + r * math.sin(a)
d.ellipse([px - dot, py - dot, px + dot, py + dot], fill=(255, 92, 53, 255))

img = img.resize((1024, 1024), Image.LANCZOS)
img.save("Resources/AppIcon.png")
img.save("Resources/AppIcon.icns", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
print("ok")
