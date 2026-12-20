# -*- coding: utf-8 -*-
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = r"C:/Users/SuiBian/WorkBuddy/2026-12-20-19-54-43/YanYouWu-iOS"
FONT = os.path.join(ROOT, "YanYouWu", "Resources", "Fonts", "LiuJianMaoCao-Regular.ttf")
OUT = os.path.join(ROOT, "YanYouWu", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
S = 1024
GLYPH = "言"
INK_TOP = (134, 92, 30)
INK_BOT = (70, 45, 12)

img = Image.new("RGB", (S, S), (243, 239, 230))
# 背景：暖象牙白纵向渐变
top, bot = (250, 246, 238), (234, 226, 210)
arr = np.zeros((S, S, 3), dtype=np.float32)
for y in range(S):
    t = y / (S - 1)
    arr[y, :, :] = [top[i] + (bot[i] - top[i]) * t for i in range(3)]
img = Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")
# 右下暖金柔光
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse((S * 0.42, S * 0.42, S * 1.25, S * 1.25), fill=(217, 168, 95, 70))
glow = glow.filter(ImageFilter.GaussianBlur(150))
img = Image.alpha_composite(img, glow)

font = ImageFont.truetype(FONT, int(S * 0.74))
txt = Image.new("RGBA", (S, S), (0, 0, 0, 0))
td = ImageDraw.Draw(txt)
bb = td.textbbox((0, 0), GLYPH, font=font)
tw, th = bb[2] - bb[0], bb[3] - bb[1]
td.text((S / 2 - tw / 2 - bb[0], S / 2 - th / 2 - bb[1]), GLYPH, font=font, fill=(124, 84, 26, 255), stroke_width=6, stroke_fill=(124, 84, 26, 255))
# 按视觉质心居中
alpha = np.array(txt)[:, :, 3].astype(float)
ys, xs = np.nonzero(alpha > 10)
cx, cy = xs.mean(), ys.mean()
dx, dy = int(round(S / 2 - cx)), int(round(S / 2 - cy))
txt = txt.transform((S, S), Image.AFFINE, (1, 0, -dx, 0, 1, -dy), resample=Image.BICUBIC)
# 用纵向渐变给字上色
grad = Image.new("RGBA", (S, S))
gp = grad.load()
for y in range(S):
    t = y / (S - 1)
    c = tuple(int(INK_TOP[i] + (INK_BOT[i] - INK_TOP[i]) * t) for i in range(3)) + (255,)
    for x in range(S):
        gp[x, y] = c
ink = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ink.paste(grad, (0, 0), txt.split()[3])
# 轻微投影增加层次
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sh.paste(Image.new("RGBA", (S, S), (80, 50, 10, 60)), (0, 10), txt.split()[3])
sh = sh.filter(ImageFilter.GaussianBlur(9))
img = Image.alpha_composite(img, sh)
img = Image.alpha_composite(img, ink)
out = img.convert("RGB")
out.save(OUT, "PNG")
print("saved", OUT, os.path.getsize(OUT))
prev = os.path.join(ROOT, "scripts", "icon_preview.png")
out.resize((256, 256), Image.LANCZOS).save(prev)
print("preview", prev)
