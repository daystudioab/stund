#!/usr/bin/env python3
"""Ritar appikonen (Resources/AppIcon.png och .icns) i DAY-stil. Kräver Pillow."""
import math
from PIL import Image, ImageDraw

K = 8                      # ritas i 8 gånger 256 px och skalas ner för mjuka kanter
S = 256 * K
u = lambda v: v * K

# Mörk platta med svag diagonal toning, som DAY-märket
grad = Image.new("RGB", (S, S))
px = grad.load()
a, b = (0x2B, 0x31, 0x50), (0x12, 0x14, 0x1E)
for y in range(S):
    for x in range(0, S, 4):
        t = (x + y) / (2 * S)
        c = tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))
        for dx in range(4):
            px[x + dx, y] = c
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([u(16), u(16), u(240), u(240)], radius=u(52), fill=255)
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
img.paste(grad, (0, 0), mask)

# Ringen ritas på ett eget lager så att den svaga och den starka delen inte blandas fel
cx = cy = u(128)
r, w = u(66), u(17)
box = [cx - r - w // 2, cy - r - w // 2, cx + r + w // 2, cy + r + w // 2]
faint = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(faint).arc(box, 0, 360, fill=(255, 255, 255, 56), width=w)
img = Image.alpha_composite(img, faint)
d = ImageDraw.Draw(img)
d.arc(box, -90, 180, fill=(255, 255, 255, 255), width=w)          # tre fjärdedelar, från klockan tolv
for ang in (-90, 180):                                            # runda ändar
    ex, ey = cx + r * math.cos(math.radians(ang)), cy + r * math.sin(math.radians(ang))
    d.ellipse([ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2], fill=(255, 255, 255, 255))
d.ellipse([u(62) - u(8.5), cy - u(8.5), u(62) + u(8.5), cy + u(8.5)], fill=(0x8F, 0x9B, 0xFF, 255))   # blå punkt där tiden börjar
d.polygon([(u(113), u(100)), (u(113), u(156)), (u(159), u(128))], fill=(255, 255, 255, 255))           # play

img = img.resize((1024, 1024), Image.LANCZOS)
img.save("Resources/AppIcon.png")
img.save("Resources/AppIcon.icns", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
print("ok")
