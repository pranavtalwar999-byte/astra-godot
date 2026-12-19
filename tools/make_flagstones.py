"""Tileable village flagstones (albedo + normal), laid irregular like an old South Indian lane.
Voronoi stones on a torus so the tile wraps; worn bevels, dark joints with earth in them.
Usage: python3 tools/make_flagstones.py <out_dir>   (writes flagstone_a.jpg, flagstone_n.jpg)"""
import sys, numpy as np
from PIL import Image

S = 1024
rng = np.random.default_rng(5)
# jittered grid of stone centres (about 0.5-0.7 m stones on a 4 m tile)
n = 7
pts = []
for i in range(n):
    for j in range(n):
        pts.append(((i + rng.uniform(0.15, 0.85)) / n, (j + rng.uniform(0.15, 0.85)) / n))
pts = np.array(pts)
yy, xx = (np.mgrid[0:S, 0:S] + 0.5) / S
F1 = np.full((S, S), 9.0); F2 = np.full((S, S), 9.0); ID = np.zeros((S, S), int)
for k, (px, py) in enumerate(pts):
    dx = np.abs(xx - px); dx = np.minimum(dx, 1 - dx)
    dy = np.abs(yy - py); dy = np.minimum(dy, 1 - dy)
    d = np.sqrt(dx * dx * 1.0 + dy * dy * 1.15)
    m1 = d < F1
    F2 = np.where(m1, F1, np.minimum(F2, d)); ID = np.where(m1, k, ID); F1 = np.where(m1, d, F1)
edge = (F2 - F1) * S          # pixels to the joint


def noise(freq, seed):
    r = np.random.default_rng(seed)
    g = r.random((freq, freq))
    g = np.vstack([g, g[:1]]); g = np.hstack([g, g[:, :1]])
    im = Image.fromarray((g * 255).astype(np.uint8)).resize((S + S // freq, S + S // freq), Image.BICUBIC)
    return np.array(im)[:S, :S] / 255.0


nz = noise(64, 1) * 0.5 + noise(16, 2) * 0.35 + noise(256, 3) * 0.15
tone = rng.uniform(0.75, 1.1, len(pts))[ID]
tint = rng.uniform(-0.06, 0.06, len(pts))[ID]
bevel = np.clip(edge / 14.0, 0, 1) ** 0.6
height = bevel * (0.85 + 0.15 * nz) * (0.9 + 0.1 * tone)
base = np.array([0.56, 0.5, 0.43])           # weathered granite, warm grey
col = base[None, None, :] * (tone * (0.82 + 0.3 * nz))[..., None]
col[..., 0] *= 1 + tint; col[..., 2] *= 1 - tint
joint = edge < 5.0
earth = np.array([0.42, 0.24, 0.15])          # red earth in the joints
col = np.where(joint[..., None], earth * (0.7 + 0.3 * nz[..., None]), col * (0.6 + 0.4 * bevel[..., None]))
Image.fromarray((col.clip(0, 1) * 255).astype(np.uint8)).save(sys.argv[1] + "/flagstone_a.jpg", quality=90)
gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 6.0
gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 6.0
nrm = np.dstack([-gx, gy, np.ones_like(gx)])
nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(sys.argv[1] + "/flagstone_n.jpg", quality=92)
print("ok")
