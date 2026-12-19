"""Bake Astra's valley: terrain heights, the far mountain ring, grass and tree placement.

GDScript is far too slow to evaluate ~300k noisy heights and ~200k grass candidates at start-up,
so this does it once with numpy and writes compact binaries the game just loads:

  assets/world/heights.bin  'ASTH', N, fall_z, N*N float32 heights, N*N*3 float32 normals (row z, column x; x,z = index - 256)
  assets/world/ring.bin     'ASTR', n, half, step, n*n float32  (coarse 16 m grid out to +-1536 m)
  assets/world/grass.bin    'ASTG', batches; per batch: variant, count, centre xyz, count*16 float32
                            (MultiMesh buffer: 3x4 row-major transform relative to the centre + RGBA)
  assets/world/trees.bin    'ASTT', cells; per cell: kind, count, centre xyz, count*12 float32
                            (transforms relative to the centre), then colliders: count, count*(x, y, z, radius)
Batches/cells are placed at their own centre so culling and visibility ranges work per batch.

Usage: python3 tools/bake_world.py <project_dir>
The river path, water level and village box must match scripts/world/landscape.gd and shaders/terrain.gdshader.
"""
import math, os, struct, sys, time
import numpy as np

proj = sys.argv[1]
out = os.path.join(proj, "assets", "world")
os.makedirs(out, exist_ok=True)

SIZE, HALF = 512, 256
N = SIZE + 1
WL_UP, WL_LOW = 24.0, 1.0
RING_HALF, RING_STEP = 1536.0, 16.0

# ------------------------------------------------------------------ gradient noise (vectorised)
class Noise:
    def __init__(self, seed):
        r = np.random.default_rng(seed)
        p = r.permutation(256)
        self.perm = np.concatenate([p, p]).astype(np.int64)
        a = r.uniform(0, 2 * np.pi, 256)
        self.gx, self.gy = np.cos(a), np.sin(a)

    def raw(self, x, y):
        xi = np.floor(x).astype(np.int64)
        yi = np.floor(y).astype(np.int64)
        xf, yf = x - xi, y - yi
        xi &= 255
        yi &= 255
        P = self.perm

        def g(ix, iy, dx, dy):
            h = P[P[ix] + iy] & 255
            return self.gx[h] * dx + self.gy[h] * dy

        n00 = g(xi, yi, xf, yf)
        n10 = g(xi + 1, yi, xf - 1, yf)
        n01 = g(xi, yi + 1, xf, yf - 1)
        n11 = g(xi + 1, yi + 1, xf - 1, yf - 1)
        u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
        v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
        return ((n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v) * 1.414

    def fbm(self, x, y, freq, octaves, ridged=False):
        s = np.zeros_like(x, dtype=np.float64)
        amp, tot, f = 1.0, 0.0, freq
        for o in range(octaves):
            n = self.raw(x * f + o * 17.3, y * f - o * 9.1)
            if ridged:
                n = 1.0 - np.abs(n) * 2.0
            s += n * amp
            tot += amp
            amp *= 0.5
            f *= 2.0
        return s / tot


n_base, n_ridge, n_detail, n_edge, n_patch = Noise(11), Noise(23), Noise(5), Noise(41), Noise(77)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def sd_box(x, z, bx, bz):
    dx, dz = np.abs(x) - bx, np.abs(z) - bz
    return np.hypot(np.maximum(dx, 0), np.maximum(dz, 0)) + np.minimum(np.maximum(dx, dz), 0)


def river_x(z):
    return 62.0 + 14.0 * np.sin(z * 0.021 + 0.6) + 6.0 * np.sin(z * 0.057 + 1.3)


def river_hw(z):
    return 6.0 + 1.5 * np.sin(z * 0.031 + 0.4)


# ---- the big river: flows east -> west across the valley north of the village, well below it.
# The gopuram gate stands on the bluff above its south bank; a bridge will cross to a second
# temple on the north bank. The old N-S river is now a tributary that joins it.
def big_z(x):
    return -135.0 + 10.0 * np.sin(x * 0.012 + 0.5) + 5.0 * np.sin(x * 0.031 + 2.0)


def big_hw(x):
    return 30.0 + 4.0 * np.sin(x * 0.02 + 1.0)


def wl_big(x):
    return -7.0 + 0.001 * x


z = -120.0
for _ in range(6):
    z = float(big_z(np.array(river_x(z))))
CONF_Z = z          # where the tributary meets the big river (stored in heights.bin)
CONF_WL = float(wl_big(np.array(river_x(CONF_Z))))


def trib_level(z):
    return CONF_WL + (z - CONF_Z) * 0.022


def water_near(x, z):
    """level of, and distance to, the nearest river"""
    db = np.abs(z - big_z(x)) - big_hw(x)
    dt = np.where(z > CONF_Z - 20, np.abs(x - river_x(z)) - river_hw(z), 1e9)
    return np.where(db < dt, wl_big(x), trib_level(z)), np.minimum(db, dt)


def water_level(z):            # tributary (kept for callers that only know z)
    return trib_level(z)


GATE_Z = -80.0      # the raja gopuram, on the bluff above the big river
FAR_Z = -201.0      # the temple complex on the north bank (its gateway faces the bridge)
# temple tank under the complex's own little bridge (between its gateway and the main shrine)
TANK = (0.0, -197.0, 12.0, 7.5)      # centre x, centre z, half x, half z
TANK_WL = -0.9


def height(x, z):
    d = np.hypot(x, z * 0.85)
    amp = 1.5 + 9.0 * ss(40, 170, d)
    h = n_base.fbm(x, z, 0.006, 5) * amp + n_detail.fbm(x, z, 0.06, 3) * (0.25 + amp * 0.04)
    h += 3.0 * ss(60, 170, d)
    dr = np.abs(x - river_x(z))
    db = np.abs(z - big_z(x))
    trib_on = z > CONF_Z - 20
    mm = ss(140, 290, d) * np.where(trib_on, ss(18, 90, dr), 1.0) * ss(45, 140, db)
    r = n_ridge.fbm(x, z, 0.0042, 5, ridged=True) * 0.5 + 0.5
    h += mm * (r * r * 95.0 + 18.0) * (1.0 + 1.6 * ss(300, 1000, d))
    # flat sites: village, the gate on the bluff, the far temple
    vm = 1.0 - ss(0, 28, sd_box(x, z, 34.0, 46.0))
    vm = np.maximum(vm, 1.0 - ss(0, 12, sd_box(x, z - GATE_Z, 16.0, 10.0)))
    h = h * (1 - vm)
    fm = 1.0 - ss(0, 20, sd_box(x, z - FAR_Z, 24.0, 30.0))
    h = h * (1 - fm)
    # big river: banks kept above the water, then the wide channel; steep bluff on the south (village) side
    wlb = wl_big(x)
    hwb = big_hw(x)
    h = np.maximum(h, wlb + 0.8 - np.maximum(0, db - hwb - 4.0) * 0.5)
    kb = np.where(z > big_z(x), 1.4, 0.55)
    h = np.minimum(h, wlb - 4.5 * (1 - ss(0, hwb, db)) + np.maximum(0, db - hwb) * kb)
    # tributary: runs north from the far south and drops into the big river
    wl = trib_level(z)
    hw = river_hw(z)
    ht = np.where(db > hwb + 3.0, np.maximum(h, wl + 0.7 - np.maximum(0, dr - 18.0) * 0.25), h)
    ht = np.minimum(ht, wl - 2.0 * (1 - ss(0, hw, dr)) + np.maximum(0, dr - hw) * 0.6)
    h = np.where(trib_on, ht, h)
    # temple tank: stepped stone basin (two terraces) below the complex's little bridge
    tb = sd_box(x - TANK[0], z - TANK[1], TANK[2], TANK[3])
    tank = np.where(tb < 0, np.where(tb < -1.6, -2.6, -1.3), 0.0)
    h = np.where(tb < 0, np.minimum(h, tank), h)
    return h


t0 = time.time()
g = np.arange(N, dtype=np.float64) - HALF
X, Z = np.meshgrid(g, g)              # rows = z, columns = x
H = height(X, Z).astype(np.float32)
print(f"heights {time.time() - t0:.1f}s  range {H.min():.1f}..{H.max():.1f}  confluence z {CONF_Z:.2f}")
with open(os.path.join(out, "heights.bin"), "wb") as f:
    f.write(b"ASTH" + struct.pack("<if", N, CONF_Z))
    f.write(H.tobytes())
    hx = np.zeros_like(H); hz = np.zeros_like(H)
    hx[:, 1:-1] = H[:, :-2] - H[:, 2:]; hx[:, 0] = H[:, 0] - H[:, 1]; hx[:, -1] = H[:, -2] - H[:, -1]
    hz[1:-1, :] = H[:-2, :] - H[2:, :]; hz[0, :] = H[0, :] - H[1, :]; hz[-1, :] = H[-2, :] - H[-1, :]
    nrm = np.dstack([hx, np.full_like(H, 2.0), hz]).astype(np.float32)
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    f.write(nrm.astype(np.float32).tobytes())

# coarse ring (inside the detail square use the detail heights so the edge matches)
rn = int(RING_HALF * 2 / RING_STEP) + 1
rg = -RING_HALF + np.arange(rn) * RING_STEP
RX, RZ = np.meshgrid(rg, rg)
RH = height(RX, RZ)
inside = (np.abs(RX) <= HALF) & (np.abs(RZ) <= HALF)
RH[inside] = H[(RZ[inside] + HALF).astype(int), (RX[inside] + HALF).astype(int)]
with open(os.path.join(out, "ring.bin"), "wb") as f:
    f.write(b"ASTR" + struct.pack("<iff", rn, RING_HALF, RING_STEP))
    f.write(RH.astype(np.float32).tobytes())

# ------------------------------------------------------------------ sampling helpers
Hd = H.astype(np.float64)
gnx = np.zeros_like(Hd)
gnz = np.zeros_like(Hd)
gnx[:, 1:-1] = Hd[:, :-2] - Hd[:, 2:]
gnz[1:-1, :] = Hd[:-2, :] - Hd[2:, :]
NY = 2.0 / np.sqrt(gnx ** 2 + 4.0 + gnz ** 2)     # y of the normalised normal


def bilinear(A, x, z):
    fx = np.clip(x + HALF, 0, SIZE - 1e-3)
    fz = np.clip(z + HALF, 0, SIZE - 1e-3)
    i, j = fx.astype(int), fz.astype(int)
    tx, tz = fx - i, fz - j
    a, b, c, e = A[j, i], A[j, i + 1], A[j + 1, i], A[j + 1, i + 1]
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + e * tx) * tz


def fertility(x, z):
    h = bilinear(Hd, x, z)
    ny = bilinear(NY, x, z)
    vd = np.minimum(np.minimum(sd_box(x, z, 30.0, 42.0), sd_box(x, z - GATE_Z, 14.0, 9.0)), sd_box(x, z + 62.0, 0.5, 21.0))   # village, gate, path
    vd = np.minimum(vd, sd_box(x, z - FAR_Z, 20.0, 27.0))
    wlv, dw = water_near(x, z)
    above = np.where(dw < 25.0, h - wlv, 10.0)
    f = ss(4, 12, vd) * ss(0.7, 2.0, above) * ss(0.86, 0.93, ny)
    f *= (np.abs(x) < 250) & (np.abs(z) < 250)
    p = n_patch.fbm(x, z, 0.018, 3) * 0.5 + 0.5
    return f * (0.45 + 0.55 * ss(0.25, 0.6, p)), h


rng = np.random.default_rng(2026)

# ------------------------------------------------------------------ grass
GR, GC, DENS = 165.0, 32.0, 2.2
t0 = time.time()
chunks = []
nck = int(math.ceil(GR / GC))
total = 0
for cj in range(-nck, nck):
    for ci in range(-nck, nck):
        x0, z0 = ci * GC, cj * GC
        if math.hypot(x0 + GC / 2, z0 + GC / 2) > GR + GC:
            continue
        m = int(GC * GC * DENS)
        x = x0 + rng.random(m) * GC
        zz = z0 + rng.random(m) * GC
        keep = np.hypot(x, zz) <= GR
        f, h = fertility(x, zz)
        keep &= (f > 0) & (rng.random(m) <= f)
        if not keep.any():
            continue
        x, zz, f, h = x[keep], zz[keep], f[keep], h[keep]
        n = x.size
        s = rng.uniform(0.75, 1.35, n) * (0.7 + 0.4 * f)
        a = rng.random(n) * 2 * np.pi
        c, si = np.cos(a) * s, np.sin(a) * s
        # Basis(UP, a) scaled: rows of the 3x4 matrix
        buf = np.zeros((n, 16), np.float32)
        buf[:, 0], buf[:, 1], buf[:, 2], buf[:, 3] = c, 0, si, x
        buf[:, 4], buf[:, 5], buf[:, 6], buf[:, 7] = 0, s, 0, h - 0.04
        buf[:, 8], buf[:, 9], buf[:, 10], buf[:, 11] = -si, 0, c, zz
        hue = rng.uniform(0.17, 0.27, n)
        sat = rng.uniform(0.12, 0.4, n)
        val = rng.uniform(0.9, 1.0, n)
        import colorsys
        rgb = np.array([colorsys.hsv_to_rgb(*t) for t in zip(hue, sat, val)])
        buf[:, 12:15] = rgb
        buf[:, 15] = 1.0
        chunks.append(((ci * 7 + cj * 13) & 3, buf))
        total += n
with open(os.path.join(out, "grass.bin"), "wb") as fo:
    fo.write(b"ASTG" + struct.pack("<i", len(chunks)))
    for v, part in chunks:
        c = np.array([part[:, 3].mean(), part[:, 7].mean(), part[:, 11].mean()], np.float32)
        loc = part.copy()
        loc[:, 3] -= c[0]; loc[:, 7] -= c[1]; loc[:, 11] -= c[2]
        fo.write(struct.pack("<ii3f", v, len(part), *c))
        fo.write(loc.astype(np.float32).tobytes())
print(f"grass {total} clumps in {len(chunks)} batches, {time.time() - t0:.1f}s")

# ------------------------------------------------------------------ trees (3 broadleaf kinds, 2 palm kinds)
t0 = time.time()
T = 12000
x = rng.uniform(-245, 245, T)
zz = rng.uniform(-245, 245, T)
h = bilinear(Hd, x, zz)
ny = bilinear(NY, x, zz)
vd = np.minimum(np.minimum(sd_box(x, zz, 30.0, 42.0), sd_box(x, zz - GATE_Z, 14.0, 9.0)), sd_box(x, zz - FAR_Z, 22.0, 30.0))
dr = np.abs(x - river_x(zz))
wlv, dw = water_near(x, zz)
above = np.where(dw < 25.0, h - wlv, 10.0)
forest = n_patch.fbm(x - 300, zz, 0.01, 3) * 0.5 + 0.5
near_r = 1 - ss(8, 30, dr)
near_v = 1 - ss(10, 45, vd)
want = ss(0.45, 0.72, forest) * 0.9 + near_r * 0.5 + near_v * 0.35
ok = (vd >= 7) & ~((np.abs(x) < 9) & (zz > 30) & (zz < 70)) & ~((np.abs(x) < 10) & (zz > -95) & (zz < -38)) & (above >= 1.2) & (ny >= 0.84) & (h <= 85)
ok &= rng.random(T) <= want * 0.55
grid = {}
kinds = [[] for _ in range(7)]
cols = []
for i in np.nonzero(ok)[0]:
    px, pz = x[i], zz[i]
    cell = (int(px // 6), int(pz // 6))
    if any((qx - px) ** 2 + (qz - pz) ** 2 < 30 for oy in (-1, 0, 1) for ox in (-1, 0, 1) for qx, qz in grid.get((cell[0] + ox, cell[1] + oy), [])):
        continue
    grid.setdefault(cell, []).append((px, pz))
    palm = rng.random() < (0.15 + near_r[i] * 0.45 + near_v[i] * 0.55) * (1 - float(ss(20, 28, h[i])))
    k = 3 + int(rng.integers(2)) if palm else int(rng.integers(3))
    s = rng.uniform(0.8, 1.25)
    a = rng.random() * 2 * np.pi
    c, si = math.cos(a) * s, math.sin(a) * s
    kinds[k].append([c, 0, si, px, 0, s, 0, h[i], -si, 0, c, pz])
    cols.append([px, h[i] + 1.8, pz, (0.22 if palm else 0.38) * s])
# banana groves: behind the houses, round the temple and along the river (South Indian village gardens)
cand = []
for _ in range(450):
    r = rng.random()
    if r < 0.55:
        bx, bz = rng.choice([-1, 1]) * rng.uniform(25.5, 40.0), rng.uniform(-44, 46)
    elif r < 0.75:
        bx, bz = rng.choice([-1, 1]) * rng.uniform(16.0, 30.0), rng.uniform(-86, -46)
    else:
        zr = rng.uniform(-100, 150)
        bx, bz = float(river_x(zr)) + rng.choice([-1, 1]) * rng.uniform(9, 22), zr
    cand.append((bx, bz))
bananas = 0
for bx, bz in cand:
    if abs(bx) < 9 or (abs(bx) < 12 and -96 < bz < -38) or (sd_box(np.array(bx), np.array(bz - FAR_Z), 22.0, 30.0) < 2.0) or (sd_box(np.array(bx), np.array(bz - GATE_Z), 13.0, 8.0) < 1.5):
        continue
    hh = float(bilinear(Hd, np.array(bx), np.array(bz)))
    wv, dv = water_near(np.array(bx), np.array(bz))
    if (float(dv) < 25.0 and hh - float(wv) < 1.0) or float(bilinear(NY, np.array(bx), np.array(bz))) < 0.85:
        continue
    cell = (int(bx // 6), int(bz // 6))
    near = [q for oy in (-1, 0, 1) for ox in (-1, 0, 1) for q in grid.get((cell[0] + ox, cell[1] + oy), [])]
    if any((qx - bx) ** 2 + (qz - bz) ** 2 < 6.0 for qx, qz in near):
        continue
    grid.setdefault(cell, []).append((bx, bz))
    s_ = rng.uniform(0.8, 1.2)
    a = rng.random() * 2 * np.pi
    c, si = math.cos(a) * s_, math.sin(a) * s_
    kinds[5 + int(rng.integers(2))].append([c, 0, si, bx, 0, s_, 0, hh - 0.05, -si, 0, c, bz])
    cols.append([bx, hh + 1.5, bz, 0.16 * s_])
    bananas += 1
print("bananas", bananas)

CELL = 128.0
cells = {}
for k, L in enumerate(kinds):
    for t in L:
        key = (k, int(t[3] // CELL), int(t[11] // CELL))
        cells.setdefault(key, []).append(t)
with open(os.path.join(out, "trees.bin"), "wb") as fo:
    fo.write(b"ASTT" + struct.pack("<i", len(cells)))
    for (k, _, _), L in sorted(cells.items()):
        A = np.array(L, np.float32)
        c = np.array([A[:, 3].mean(), A[:, 7].mean(), A[:, 11].mean()], np.float32)
        A[:, 3] -= c[0]; A[:, 7] -= c[1]; A[:, 11] -= c[2]
        fo.write(struct.pack("<ii3f", k, len(L), *c))
        fo.write(A.reshape(-1).tobytes())
    fo.write(struct.pack("<i", len(cols)))
    fo.write(np.array(cols, np.float32).reshape(-1).tobytes())
print(f"trees {[len(k) for k in kinds]} in {len(cells)} cells {time.time() - t0:.1f}s")

# quick top-down preview for checking the layout
try:
    from PIL import Image
    sh = np.clip(0.5 + (gnx * 0.6 - gnz * 0.4) * 0.5, 0, 1)
    wl, dwp = water_near(X, Z)
    rgb = np.dstack([0.35 + 0.3 * sh, 0.45 + 0.25 * sh, 0.25 + 0.2 * sh])
    rgb = np.where((NY < 0.8)[..., None], np.dstack([0.5 * sh + .2] * 3), rgb)
    rgb = np.where((Hd < wl + 0.05)[..., None] & (dwp < 3)[..., None], [0.15, 0.3, 0.45], rgb)
    rgb = np.where((sd_box(X, Z, 30, 42) < 0)[..., None], [0.55, 0.35, 0.25], rgb)
    img = (rgb * 255).clip(0, 255).astype(np.uint8)
    for L, colr in zip(kinds, [(20, 70, 20)] * 3 + [(160, 160, 40)] * 2):
        for t in L:
            i, j = int(t[3] + HALF), int(t[11] + HALF)
            img[max(j - 1, 0):j + 2, max(i - 1, 0):i + 2] = colr
    Image.fromarray(img).save("/tmp/world_preview.png")
except Exception as e:
    print("preview failed", e)
