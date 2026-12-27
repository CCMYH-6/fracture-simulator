#!/usr/bin/env python3
"""Generate high-res procedural PBR textures (albedo/normal/roughness) with PIL."""
import math, os, random
from PIL import Image, ImageDraw, ImageFilter

random.seed(42)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
S = 1024

def noise_img(base, var, scale=1):
    img = Image.new("RGB", (S, S))
    px = img.load()
    # value noise via layered random grids
    grids = []
    for cells in (4, 8, 16, 32, 64, 128):
        g = [[random.random() for _ in range(cells + 1)] for _ in range(cells + 1)]
        grids.append((cells, g))
    for y in range(S):
        for x in range(S):
            v = 0.0; amp = 0.5
            for cells, g in grids:
                fx = x / S * cells; fy = y / S * cells
                ix = int(fx) % cells; iy = int(fy) % cells
                tx = fx - int(fx); ty = fy - int(fy)
                sx = tx * tx * (3 - 2 * tx); sy = ty * ty * (3 - 2 * ty)
                a = g[iy][ix]; b = g[iy][ix + 1]; c = g[iy + 1][ix]; d = g[iy + 1][ix + 1]
                v += amp * (a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy)
                amp *= 0.55
            n = (v - 0.48) * 2 * var
            px[x, y] = tuple(max(0, min(255, int(c + n))) for c in base)
    return img

def speckle(img, count, colors, rmax=2):
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = random.randrange(S), random.randrange(S)
        r = random.uniform(0.5, rmax)
        d.ellipse([x - r, y - r, x + r, y + r], fill=random.choice(colors))
    return img

def height_to_normal(height, strength=2.0):
    h = height.convert("L")
    px = h.load()
    out = Image.new("RGB", (S, S)); op = out.load()
    for y in range(S):
        for x in range(S):
            dx = (px[(x + 1) % S, y] - px[(x - 1) % S, y]) / 255.0 * strength
            dy = (px[x, (y + 1) % S] - px[x, (y - 1) % S]) / 255.0 * strength
            inv = 1.0 / math.sqrt(dx * dx + dy * dy + 1)
            op[x, y] = (int((-dx * inv * 0.5 + 0.5) * 255), int((dy * inv * 0.5 + 0.5) * 255), int((inv * 0.5 + 0.5) * 255))
    return out

def save_set(name, albedo, rough_base=200, rough_var=40, normal_strength=2.0):
    albedo.save(f"{OUT}/{name}_albedo.png")
    height_to_normal(albedo.filter(ImageFilter.GaussianBlur(1)), normal_strength).save(f"{OUT}/{name}_normal.png")
    rough = noise_img((rough_base,) * 3, rough_var).convert("L")
    rough.save(f"{OUT}/{name}_rough.png")
    print("wrote", name)

# Asphalt with aggregate + cracks
img = speckle(noise_img((52, 54, 58), 16), 26000, [(70,72,78),(38,40,44),(88,90,96),(60,58,54)], 2.2)
d = ImageDraw.Draw(img)
for _ in range(14):
    x, y = random.randrange(S), random.randrange(S)
    pts = [(x, y)]
    for _ in range(8):
        x += random.randint(-70, 70); y += random.randint(-30, 90); pts.append((x, y))
    d.line(pts, fill=(30, 30, 33), width=2)
save_set("asphalt", img, 225, 25, 2.4)

# Concrete slabs
img = speckle(noise_img((148, 146, 140), 14), 9000, [(160,158,150),(132,130,124),(120,118,112)], 2)
d = ImageDraw.Draw(img)
for i in range(0, S + 1, 256):
    d.line([(i, 0), (i, S)], fill=(96, 94, 90), width=5)
    d.line([(0, i), (S, i)], fill=(96, 94, 90), width=5)
for _ in range(40):
    x, y = random.randrange(S), random.randrange(S)
    d.ellipse([x, y, x + random.randint(30, 160), y + random.randint(20, 90)], fill=(128, 124, 116))
save_set("concrete", img.filter(ImageFilter.GaussianBlur(0.6)), 210, 30, 1.6)

# Brick wall
img = Image.new("RGB", (S, S), (168, 158, 146))
d = ImageDraw.Draw(img)
bh, bw = 42, 128
for row in range(S // bh + 1):
    off = (row % 2) * bw // 2
    for col in range(-1, S // bw + 1):
        x = col * bw + off; y = row * bh
        tone = random.randint(-22, 22)
        d.rectangle([x + 3, y + 3, x + bw - 3, y + bh - 3],
                    fill=(146 + tone, 74 + tone // 2, 58 + tone // 3))
img = speckle(img, 7000, [(120,60,48),(170,92,70),(100,52,44)], 1.6)
save_set("brick", img, 215, 25, 2.6)

# Building facade: plaster + windows grid (one texture = one facade tile)
img = noise_img((196, 178, 152), 12)
d = ImageDraw.Draw(img)
for fy in range(4):
    for fx in range(4):
        x = 64 + fx * 256; y = 48 + fy * 256
        d.rectangle([x - 8, y - 8, x + 136, y + 168], fill=(226, 218, 200))
        glass = random.choice([(52, 74, 92), (66, 92, 112), (44, 62, 80), (96, 118, 132)])
        d.rectangle([x, y, x + 128, y + 160], fill=glass)
        d.line([(x + 64, y), (x + 64, y + 160)], fill=(210, 202, 186), width=6)
        d.line([(x, y + 80), (x + 128, y + 80)], fill=(210, 202, 186), width=6)
        d.polygon([(x, y + 160), (x + 70, y), (x + 110, y), (x + 40, y + 160)], fill=(140, 168, 186))
        if random.random() < 0.5:  # balcony
            d.rectangle([x - 14, y + 160, x + 142, y + 176], fill=(120, 112, 100))
            for bx in range(x - 10, x + 140, 18):
                d.line([(bx, y + 128), (bx, y + 160)], fill=(70, 68, 66), width=4)
        if random.random() < 0.4:  # AC unit
            d.rectangle([x + 140, y + 96, x + 196, y + 150], fill=(188, 190, 188), outline=(120, 122, 120), width=3)
            d.ellipse([x + 148, y + 102, x + 188, y + 144], outline=(110, 112, 110), width=3)
save_set("facade", img, 190, 30, 1.2)

# Glass shopfront
img = Image.new("RGB", (S, S), (38, 52, 64))
d = ImageDraw.Draw(img)
for i in range(4):
    x = i * 256
    grad = [(30 + i * 8, 52 + i * 6, 70 + i * 8)]
    d.rectangle([x + 6, 90, x + 250, 940], fill=grad[0])
    d.polygon([(x + 20, 940), (x + 150, 90), (x + 205, 90), (x + 80, 940)], fill=(120, 158, 182))
    d.polygon([(x + 110, 940), (x + 220, 90), (x + 245, 90), (x + 140, 940)], fill=(86, 122, 150))
    d.rectangle([x, 0, x + 256, 84], fill=(24, 26, 30))
    d.rectangle([x, 940, x + 256, S], fill=(24, 26, 30))
    d.line([(x, 0), (x, S)], fill=(16, 18, 20), width=8)
# warm interior silhouettes
for _ in range(26):
    x, y = random.randrange(S), random.randint(500, 900)
    d.rectangle([x, y, x + random.randint(24, 70), 940], fill=(150, 108, 62))
save_set("shopglass", img, 60, 30, 0.5)

# Striped awning
img = Image.new("RGB", (S, S))
d = ImageDraw.Draw(img)
cols = [(178, 44, 44), (238, 230, 216)]
for i in range(8):
    d.rectangle([i * 128, 0, (i + 1) * 128, S], fill=cols[i % 2])
    d.rectangle([i * 128, 0, i * 128 + 14, S], fill=(0, 0, 0))
img = speckle(img, 5000, [(150,140,128),(210,200,184)], 1.4)
save_set("awning", img.filter(ImageFilter.GaussianBlur(0.8)), 200, 20, 1.0)

# Wood crate planks
img = Image.new("RGB", (S, S), (150, 112, 70))
d = ImageDraw.Draw(img)
for i in range(5):
    y = i * 205
    tone = random.randint(-16, 16)
    d.rectangle([0, y, S, y + 205], fill=(150 + tone, 112 + tone // 2, 70 + tone // 3))
    for _ in range(46):
        gy = y + random.randint(6, 198)
        d.line([(0, gy), (S, gy + random.randint(-8, 8))], fill=(118, 86, 52), width=2)
    d.line([(0, y), (S, y)], fill=(84, 60, 36), width=7)
d.rectangle([0, 0, S, 70], fill=(132, 96, 58)); d.rectangle([0, S - 70, S, S], fill=(132, 96, 58))
d.rectangle([0, 0, 70, S], fill=(132, 96, 58)); d.rectangle([S - 70, 0, S, S], fill=(132, 96, 58))
d.line([(0, 0), (S, S)], fill=(120, 88, 52), width=54)
save_set("crate", img, 205, 25, 2.0)

# Rock / quarry
img = speckle(noise_img((116, 108, 98), 26), 16000, [(140,132,120),(92,86,78),(160,150,136),(76,72,66)], 3)
d = ImageDraw.Draw(img)
for _ in range(60):
    x, y = random.randrange(S), random.randrange(S); r = random.randint(24, 110)
    pts = [(x + r * math.cos(a), y + r * math.sin(a) * 0.7) for a in [i * math.pi / 3 + random.uniform(-0.3, 0.3) for i in range(6)]]
    tone = random.randint(-24, 24)
    d.polygon(pts, fill=(116 + tone, 108 + tone, 98 + tone), outline=(70, 66, 60))
save_set("rock", img, 230, 20, 3.2)

# Sign board (generic shop sign, no real brand)
img = Image.new("RGB", (S, 256), (28, 34, 48))
d = ImageDraw.Draw(img)
d.rectangle([8, 8, S - 8, 248], outline=(240, 196, 84), width=6)
words = ["CAFE", "BAKERY", "HOTEL", "MARKET", "BOOKS", "RAMEN"]
# blocky letterforms via rectangles fallback: use default font scaled
from PIL import ImageFont
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 150)
except Exception:
    font = ImageFont.load_default()
d.text((60, 48), "CAFE · BAR", font=font, fill=(245, 220, 150))
img.save(f"{OUT}/sign_albedo.png")
print("wrote sign")
print("done", os.listdir(OUT))
