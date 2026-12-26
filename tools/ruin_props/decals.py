"""Finishes the litter sheet decals.gd shot: contact shadows, and the drawn
pictures (glass, cracks, a burn, leaves).

python3 decals.py SHOT.png LEAVES.jpg OUT.png   (needs Pillow and numpy)
LEAVES.jpg: Poly Haven dry_decay_leaves, diffuse, 1k.
"""
import math
import random
import sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
shot, leaves, out = sys.argv[1:4]
R = random.Random(4)
C = 512
sheet = Image.open(shot).convert("RGBA")


def shadow(cell):
    """A soft dark rim down and right of everything, as on real ground."""
    a = cell.getchannel("A")
    near = ImageChops.offset(a.filter(ImageFilter.GaussianBlur(5)), 4, 4)
    far = ImageChops.offset(a.filter(ImageFilter.GaussianBlur(16)), 8, 8)
    s = Image.fromarray((np.asarray(near) * 0.5 + np.asarray(far) * 0.35).clip(0, 255).astype(np.uint8))
    base = Image.new("RGBA", cell.size, (22, 18, 15, 255))
    base.putalpha(s)
    base.alpha_composite(cell)
    return base


def cracks():
    a = Image.new("L", (C, C), 0)
    d = ImageDraw.Draw(a)

    def run(x, y, ang, w, n):
        # Concrete snaps: straight stretches with sharp turns.
        way = ang
        for _ in range(n):
            ang = way + R.uniform(-0.75, 0.75)
            step = R.uniform(8, 30)
            q = (x + math.cos(ang) * step, y + math.sin(ang) * step)
            fade = max(0.0, 1.0 - math.hypot(q[0] - C / 2, q[1] - C / 2) / (C * 0.47))
            if fade <= 0:
                return
            d.line([(x, y), q], fill=int(255 * min(1, fade * 1.8)), width=max(1, round(w * R.uniform(0.6, 1.3))))
            x, y = q
            w *= 0.96
            if w > 1.4 and R.random() < 0.2:
                run(x, y, way + R.choice((-1, 1)) * R.uniform(0.6, 1.3), w * 0.55, n // 2)
    for i in range(4):
        run(C / 2, C / 2, (0.3, 2.2, 3.5, 5.0)[i], 5, 26)
    im = Image.new("RGBA", (C, C), (30, 26, 23, 255))
    im.putalpha(a.filter(ImageFilter.GaussianBlur(0.8)).point(lambda v: int(v * 0.8)))
    # A worn light lip beside the crack.
    lip = Image.new("RGBA", (C, C), (190, 182, 170, 255))
    lip.putalpha(ImageChops.offset(a.filter(ImageFilter.GaussianBlur(2)), -3, -3).point(lambda v: int(v * 0.35)))
    lip.alpha_composite(im)
    return lip


def glass():
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    for i in range(110):
        a, r = R.uniform(0, math.tau), R.random() ** 0.7 * C * 0.42
        z = R.uniform(4, 13) if i < 75 else R.uniform(16, 44)
        c = C / 2 + math.cos(a) * r, C / 2 + math.sin(a) * r
        t = R.uniform(0, math.tau)
        pts = [(c[0] + math.cos(t + q) * z * k, c[1] + math.sin(t + q) * z * k) for q, k in ((0, 1.0), (R.uniform(1.6, 2.5), R.uniform(0.3, 0.8)), (R.uniform(3.4, 4.6), R.uniform(0.4, 1.0)))]
        one = Image.new("RGBA", (C, C), (0, 0, 0, 0))
        dr = ImageDraw.Draw(one)
        v = R.uniform(0, 1) ** 2
        dr.polygon(pts, fill=(int(120 + 110 * v), int(138 + 104 * v), int(138 + 104 * v), int(70 + 120 * v)))
        dr.line(pts + [pts[0]], fill=(222, 234, 232, 190), width=2)
        im.alpha_composite(one)
    return shadow(im)


def noise(n, sd):
    g = np.random.default_rng(sd).random((n, n)) * 255
    return np.asarray(Image.fromarray(g.astype(np.uint8)).resize((C, C), Image.BICUBIC)).astype(np.float32) / 255


def burn():
    y, x = np.mgrid[0:C, 0:C] / (C / 2) - 1
    d = np.hypot(x, y)
    n = noise(6, 1) * 0.5 + noise(20, 2) * 0.3 + noise(90, 3) * 0.2
    a = (1.25 - d * 1.25 - (n - 0.2) * 1.0).clip(0, 1) * 0.78 * (d < 0.98)
    im = np.zeros((C, C, 4), np.uint8)
    im[..., :3] = (np.array([26, 22, 20]) + (noise(120, 5)[..., None] * 22)).astype(np.uint8)
    im[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(im)


def fallen():
    src = Image.open(leaves).convert("RGB")
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    for _ in range(95):
        w, h = R.randint(18, 34), R.randint(9, 15)
        m = Image.new("L", (w * 4, h * 4), 0)
        ImageDraw.Draw(m).polygon([(w * 4 * t, h * 2 * (1 + s * math.sin(math.pi * t) ** 0.8 * 0.95)) for s, ts in ((1, range(0, 11)), (-1, range(10, -1, -1))) for t in [k / 10 for k in ts]], fill=255)
        m = m.resize((w, h), Image.LANCZOS)
        p = R.randint(0, 900), R.randint(0, 900)
        k = R.uniform(0.75, 1.25)
        leaf = src.crop((p[0], p[1], p[0] + w, p[1] + h)).point(lambda v: int(min(255, v * k)))
        ImageDraw.Draw(leaf).line([(0, h // 2), (w, h // 2)], fill=(70, 48, 34))
        leaf.putalpha(m)
        leaf = leaf.rotate(R.uniform(0, 360), expand=True, resample=Image.BICUBIC)
        a, r = R.uniform(0, math.tau), R.random() ** 0.6 * C * 0.42
        im.alpha_composite(leaf, (int(C / 2 + math.cos(a) * r - leaf.width / 2), int(C / 2 + math.sin(a) * r - leaf.height / 2)))
    return shadow(im)


full = Image.new("RGBA", (C * 4, C * 4))
for i in range(13):
    box = (i % 4 * C, i // 4 * C)
    full.paste(shadow(sheet.crop(box + (box[0] + C, box[1] + C))), box)
for i, f in ((4, glass), (13, cracks), (14, burn), (15, fallen)):
    full.paste(f(), (i % 4 * C, i // 4 * C))
# No picture may touch its border, or its neighbour would show.
g = np.asarray(full).copy()
for k in range(5):
    lo, hi = max(0, k * C - 6), min(4 * C, k * C + 6)
    g[lo:hi, :, 3] = 0
    g[:, lo:hi, 3] = 0
small = Image.fromarray(g).resize((1024, 1024), Image.LANCZOS)
g = np.asarray(small).copy()
g[g[..., 3] == 0] = (60, 52, 45, 0)
Image.fromarray(g).save(out)
