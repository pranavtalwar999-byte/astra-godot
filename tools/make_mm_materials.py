#!/usr/bin/env python3
"""Cloth texture set made with Material Maker's node maths (github.com/RodZill4/material-maker,
MIT): the `weave` generator (nodes/weave.mmg, ported from its GLSL) for the threads, value-noise
fbm (nodes/fbm2.mmg style) for slubs and dye variation, height -> normal like MM's normal_map node.
  python3 tools/make_mm_materials.py <out dir>   -> cloth_a.jpg, cloth_n.jpg (tileable, 1024)"""
import sys, numpy as np, cv2

N = 1024
OUT = sys.argv[1]

def mm_weave(u, v, count=(48, 48), stitch=1.0, wx=0.82, wy=0.82):
    # vec3 weave(vec2 uv, vec2 count, float stitch, float width_x, float width_y)
    u = u * stitch * count[0]
    v = v * stitch * count[1]
    c1 = (np.sin(np.pi / stitch * (u + np.floor(v) - (stitch - 1.0))) * 0.25 + 0.75) * (np.abs(np.mod(v, 1.0) - 0.5) <= wx * 0.5)
    c2 = (np.sin(np.pi / stitch * (1.0 + v + np.floor(u))) * 0.25 + 0.75) * (np.abs(np.mod(u, 1.0) - 0.5) <= wy * 0.5)
    return np.maximum(c1, c2), (c1 >= c2)          # height, warp-on-top mask

def value_noise(u, v, size, seed):
    rng = np.random.default_rng(seed)
    g = rng.random((size, size))
    x = u * size; y = v * size
    x0 = np.floor(x).astype(int) % size; y0 = np.floor(y).astype(int) % size
    fx = x - np.floor(x); fy = y - np.floor(y)
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % size; y1 = (y0 + 1) % size
    a = g[y0, x0]; b = g[y0, x1]; c = g[y1, x0]; d = g[y1, x1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

def fbm(u, v, size=4, octaves=5, persistence=0.5, seed=1):
    tot = 0.0; amp = 1.0; norm = 0.0
    for o in range(octaves):
        tot = tot + value_noise(u, v, size * 2 ** o, seed + o) * amp
        norm += amp; amp *= persistence
    return tot / norm

v, u = np.mgrid[0:N, 0:N] / N
h, warp_top = mm_weave(u, v)
slub_u = fbm(u * 0 + 0.37, v, size=96, octaves=2, seed=11)        # thickness changes along weft rows
slub_v = fbm(u, v * 0 + 0.71, size=96, octaves=2, seed=17)
h = h * (0.85 + 0.3 * np.where(warp_top, slub_v, slub_u))
dye = fbm(u, v, size=6, octaves=5, seed=5)
fuzz = fbm(u, v, size=256, octaves=2, seed=9)
alb = 0.72 + 0.16 * h + 0.07 * (dye - 0.5) + 0.05 * (fuzz - 0.5) - 0.04 * (~warp_top)
alb = np.clip(alb, 0, 1)
cv2.imwrite(f'{OUT}/cloth_a.jpg', (np.dstack([alb] * 3) * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 90])
# height -> normal (central differences, wrap = tileable)
hh = cv2.GaussianBlur(h.astype(np.float32), (0, 0), 0.8)
dx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 2.2
dy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 2.2
n = np.dstack([-dx, -dy, np.ones_like(dx)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
rgb = ((n * 0.5 + 0.5) * 255).astype(np.uint8)
cv2.imwrite(f'{OUT}/cloth_n.jpg', rgb[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 92])   # OpenGL-style (+Y up)
print('cloth set written')
