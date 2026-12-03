from PIL import Image, ImageDraw, ImageFilter
import math, os

S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)

# 圆角底板 + 竖向渐变（深夜蓝紫 -> 墨黑）
radius = 224
grad = Image.new("RGB", (1, S))
for y in range(S):
    t = y / S
    r = int(26 + (12 - 26) * t)
    g = int(22 + (14 - 22) * t)
    b = int(46 + (22 - 46) * t)
    grad.putpixel((0, y), (r, g, b))
grad = grad.resize((S, S))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=radius, fill=255)
img.paste(grad, (0, 0), mask)

# 底部暖光
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([-200, 620, 780, 1400], fill=(217, 119, 87, 120))
gd.ellipse([420, 700, 1300, 1500], fill=(120, 90, 220, 90))
glow = glow.filter(ImageFilter.GaussianBlur(120))
img = Image.alpha_composite(img, Image.composite(glow, Image.new("RGBA", (S, S), (0, 0, 0, 0)), mask))
d = ImageDraw.Draw(img)

# 后面两张“卡片”，暗示图库
def card(x, y, w, h, ang, color, outline=None):
    layer = Image.new("RGBA", (w + 80, h + 80), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.rounded_rectangle([40, 40, 40 + w, 40 + h], radius=28, fill=color,
                         outline=outline, width=3 if outline else 0)
    layer = layer.rotate(ang, expand=True, resample=Image.BICUBIC)
    img.alpha_composite(layer, (x - layer.width // 2, y - layer.height // 2))

card(400, 545, 320, 220, -14, (255, 255, 255, 78))
card(640, 560, 320, 220, 12, (255, 255, 255, 96))

# 主卡片
cw, ch = 500, 360
card_img = Image.new("RGBA", (cw + 96, ch + 96), (0, 0, 0, 0))
cd = ImageDraw.Draw(card_img)
cd.rounded_rectangle([48, 48, 48 + cw, 48 + ch], radius=34, fill=(18, 20, 30, 255))
# 卡片内的“风景”：天空渐变 + 月亮 + 山
sky = Image.new("RGB", (1, ch - 8))
for y in range(ch - 8):
    t = y / max(1, ch - 9)
    sky.putpixel((0, y), (int(92 + 70 * t), int(88 + 40 * t), int(178 + 44 * t)))
sky = sky.resize((cw - 8, ch - 8))
smask = Image.new("L", (cw - 8, ch - 8), 0)
ImageDraw.Draw(smask).rounded_rectangle([0, 0, cw - 9, ch - 9], radius=30, fill=255)
card_img.paste(sky, (52, 52), smask)

cd = ImageDraw.Draw(card_img)
# 月亮
cd.ellipse([52 + 330, 52 + 50, 52 + 430, 52 + 150], fill=(255, 246, 230, 235))
# 山
cd.polygon([(52, 52 + 300), (52 + 150, 52 + 150), (52 + 250, 52 + 300)], fill=(34, 38, 66, 255))
cd.polygon([(52 + 120, 52 + 300), (52 + 260, 52 + 120), (52 + 400, 52 + 300)], fill=(24, 27, 48, 255))
cd.polygon([(52 + 250, 52 + 300), (52 + 380, 52 + 190), (52 + 480, 52 + 300)], fill=(17, 19, 34, 255))
# 卡片描边
cd.rounded_rectangle([48, 48, 48 + cw, 48 + ch], radius=34, outline=(255, 255, 255, 60), width=4)

card_img = card_img.rotate(-4, expand=True, resample=Image.BICUBIC)
img.alpha_composite(card_img, (512 - card_img.width // 2, 512 - card_img.height // 2 + 10))

# AI 星芒
def star(cx, cy, r, color):
    pts = []
    for i in range(8):
        ang = math.pi / 4 * i
        rr = r if i % 2 == 0 else r * 0.30
        pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    d.polygon(pts, fill=color)

d = ImageDraw.Draw(img)
star(760, 300, 118, (255, 236, 214, 255))
star(760, 300, 84, (255, 186, 140, 255))
star(760, 300, 44, (255, 255, 255, 255))

img.save("/Users/zhumaoqing/Documents/deepseek-harness/default-workspace/dsmgr/icon-1024.png")
print("icon ok")
