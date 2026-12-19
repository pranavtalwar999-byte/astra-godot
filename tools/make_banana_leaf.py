"""Banana leaf texture: long paddle, pale midrib, fine parallel veins, wind tears along the edges.
v = 0 at the stalk, v = 1 at the tip. Usage: python3 tools/make_banana_leaf.py out.png"""
import math, random, sys
import numpy as np
import cairocffi as cairo
from PIL import Image, ImageFilter

W, H = 256, 1024
rnd = random.Random(3)
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
c = cairo.Context(s)
cx = W / 2

def half_width(t):
    return (W * 0.47) * (math.sin(math.pi * min(1.0, 0.08 + t * 0.95)) ** 0.55)

# leaf blade with tears: each side is a run of strips, some separated by slits
for side in (-1, 1):
    t = 0.02
    while t < 0.985:
        dt = rnd.uniform(0.012, 0.05)
        t1 = min(0.985, t + dt)
        y0, y1 = t * H, t1 * H
        w0, w1 = half_width(t), half_width(t1)
        # strips angle slightly towards the tip like real torn banana leaves
        sl = 0.06 * H
        g = cairo.LinearGradient(cx, 0, cx + side * w0, 0)
        k = rnd.uniform(0.9, 1.08)
        g.add_color_stop_rgb(0, 0.36 * k, 0.55 * k, 0.16 * k)
        g.add_color_stop_rgb(0.7, 0.30 * k, 0.5 * k, 0.13 * k)
        g.add_color_stop_rgb(1, 0.42 * k, 0.5 * k, 0.17 * k)
        c.set_source(g)
        c.move_to(cx, y0)
        c.line_to(cx + side * w0, y0 + sl)
        c.line_to(cx + side * w1, y1 + sl)
        c.line_to(cx, y1)
        c.close_path()
        c.fill()
        t = t1 + (rnd.uniform(0.002, 0.006) if rnd.random() < 0.35 else 0.0)   # a slit
# lateral veins
c.set_line_width(1.0)
for i in range(160):
    t = i / 160
    y = t * H
    for side in (-1, 1):
        c.set_source_rgba(0.22, 0.38, 0.1, 0.35)
        c.move_to(cx, y)
        c.line_to(cx + side * half_width(t) * 0.98, y + 0.06 * H)
        c.stroke()
# midrib
c.set_source_rgb(0.68, 0.76, 0.42)
c.set_line_width(9)
c.move_to(cx, 0)
c.line_to(cx, H * 0.985)
c.stroke()
c.set_source_rgb(0.52, 0.62, 0.3)
c.set_line_width(3)
c.move_to(cx - 3, 0)
c.line_to(cx - 3, H * 0.985)
c.stroke()
# dry brown edges near the tip and a few sun-scorched patches
a = np.frombuffer(s.get_data(), np.uint8).reshape(H, W, 4).astype(np.float32)
al = a[..., 3:4]
rgb = np.where(al > 0, a[..., :3] * 255.0 / np.maximum(al, 1), 0)[..., ::-1]
yy, xx = np.mgrid[0:H, 0:W]
edge = np.abs(xx - cx) / np.maximum(1, np.array([half_width(min(0.999, y / H)) for y in range(H)])[:, None])
brown = np.clip((edge - 0.82) * 5, 0, 1) * np.clip((yy / H - 0.4) * 2, 0, 1)
rgb = rgb * (1 - brown[..., None] * 0.6) + np.array([120, 90, 40]) * brown[..., None] * 0.6
img = np.concatenate([rgb, al], -1).clip(0, 255).astype(np.uint8)
im = Image.fromarray(img, "RGBA")
base = im.convert("RGB").filter(ImageFilter.GaussianBlur(5))
out = Image.composite(im.convert("RGB"), base, im.split()[3])
out.putalpha(im.split()[3])
out.save(sys.argv[1])
