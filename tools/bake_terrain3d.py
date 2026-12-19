#!/usr/bin/env python3
"""Turn the baked valley (assets/world/heights.bin + village_mask.png) into Terrain3D inputs
(github.com/TokisanGames/Terrain3D): a 32-bit control map (base/overlay texture + blend, the
same rules as shaders/terrain.gdshader: rock by slope, red dirt in the village and the temple
courts, meadow elsewhere), a colour map (laterite / lush tint, dark wet banks) and the packed
texture set Terrain3D wants (albedo+height, normal+roughness).
  python3 tools/bake_terrain3d.py <project dir>
Writes assets/world/t3d/{control.bin, color.png, tex_*_ah.png, tex_*_nr.png}."""
import sys, os, struct, math, numpy as np, cv2

PROJ = sys.argv[1]
W = f'{PROJ}/assets/world'
OUT = f'{W}/t3d'
os.makedirs(OUT, exist_ok=True)

# --- the valley
with open(f'{W}/heights.bin', 'rb') as f:
    assert f.read(4) == b'ASTH'
    N = struct.unpack('<I', f.read(4))[0]
    conf_z = struct.unpack('<f', f.read(4))[0]
    H = np.frombuffer(f.read(N * N * 4), np.float32).reshape(N, N)
    NR = np.frombuffer(f.read(N * N * 12), np.float32).reshape(N, N, 3)
zz, xx = np.mgrid[0:N, 0:N].astype(np.float64) - (N // 2)    # row = z, col = x (index - 256)

def big_z(x): return -135 + 10 * np.sin(.012 * x + .5) + 5 * np.sin(.031 * x + 2)
def big_hw(x): return 30 + 4 * np.sin(.02 * x + 1)
def wl_big(x): return -7 + .001 * x
def river_x(z): return 62 + 14 * np.sin(.021 * z + .6) + 6 * np.sin(.057 * z + 1.3)
conf_wl = float(wl_big(river_x(conf_z)))
def trib_level(z): return conf_wl + (z - conf_z) * 0.022
def sd_box(px, pz, hx, hz):
    dx = np.abs(px) - hx; dz = np.abs(pz) - hz
    return np.hypot(np.maximum(dx, 0), np.maximum(dz, 0)) + np.minimum(np.maximum(dx, dz), 0)
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

rng = np.random.default_rng(4)
def noise(scale, seed):
    g = np.random.default_rng(seed).random((N // scale + 3, N // scale + 3)).astype(np.float32)
    return cv2.resize(g, (N + scale * 3, N + scale * 3), interpolation=cv2.INTER_CUBIC)[:N, :N]
nz = noise(64, 1); nz2 = noise(8, 2)

# village dirt from the bake's mask (R), plus the gopuram forecourt and the temple court
m = cv2.imread(f'{W}/village_mask.png', cv2.IMREAD_UNCHANGED)
mr = (m[..., 2] if m.ndim == 3 else m).astype(np.float32) / 255.0      # cv2 is BGR: R = channel 2
x0, z0, mw, mh = -90.0, -100.0, 180.0, 180.0
u = (xx - x0) / mw * mr.shape[1]; v = (zz - z0) / mh * mr.shape[0]
inside = (u >= 0) & (u < mr.shape[1] - 1) & (v >= 0) & (v < mr.shape[0] - 1)
vm = np.zeros((N, N), np.float32)
vm[inside] = mr[v[inside].astype(int), u[inside].astype(int)]
village = ss(0.1, 0.6, vm + (nz2 - 0.5) * 0.25)
path = 1 - ss(-2, 3, sd_box(xx, zz + 80, 13, 8) + (nz2 - 0.5) * 6)
path = np.maximum(path, 1 - ss(-2, 4, sd_box(xx, zz + 201, 16, 27) + (nz2 - 0.5) * 6))
dirt = np.maximum(village, path)
slope = 1 - NR[..., 1]
rock = ss(0.24, 0.36, slope + (nz2 - 0.5) * 0.14)
rock = np.maximum(rock, ss(62, 80, H + (nz - 0.5) * 30) * ss(0.06, 0.16, slope))
db = np.abs(zz - big_z(xx)) - big_hw(xx)
dt = np.where(zz > conf_z - 20, np.abs(xx - river_x(zz)) - 6.0, 1e6)
above = np.where(db < dt, H - wl_big(xx), H - trib_level(zz))
bank = (1 - ss(0.3, 1.6, above + (nz2 - 0.5) * 0.8)) * (1 - ss(3, 12, np.minimum(db, dt)))

# --- control map: base 0 meadow, overlay 1 dirt / 2 rock, blend 0..255
over = np.where(rock >= dirt, 2, 1).astype(np.uint32)
blend = (np.clip(np.maximum(rock, dirt), 0, 1) * 255).astype(np.uint32)
base = np.zeros((N, N), np.uint32)
# where an overlay fully covers, make it the base so it gets full detail
full = blend > 245
base[full] = over[full]; blend[full] = 0
ctl = (base << 27) | (over << 22) | (blend << 14) | (np.uint32(1) << 1)   # +navigable bit
ctl.astype('<u4').tofile(f'{OUT}/control.bin')

# --- colour map: laterite <-> lush, wet banks darker
laterite = np.array([1.12, 0.86, 0.72]); lush = np.array([0.8, 1.1, 0.64])
k = ss(0.22, 0.55, nz)[..., None]
col = laterite * (1 - k) + lush * k
col = col * (0.85 + 0.23 * nz2[..., None])
wet = (bank * (1 - ss(-0.2, 0.9, above)) + bank * 0.25)[..., None]
col = col * (1 - wet) + col * np.array([0.55, 0.5, 0.47]) * wet
col = np.clip(col / 1.25, 0, 1)                       # Terrain3D colour map multiplies albedo; keep headroom
cv2.imwrite(f'{OUT}/color.png', (col[..., ::-1] * 255).astype(np.uint8))

# --- packed textures: albedo + height(A), normal + roughness(A)
def pack(name, a_path, n_path, rough):
    a = cv2.imread(a_path, cv2.IMREAD_COLOR)
    nn = cv2.imread(n_path, cv2.IMREAD_COLOR)
    hgt = cv2.cvtColor(a, cv2.COLOR_BGR2GRAY)
    hgt = cv2.normalize(cv2.GaussianBlur(hgt, (0, 0), 2), None, 0, 255, cv2.NORM_MINMAX)
    ah = cv2.merge([a[..., 0], a[..., 1], a[..., 2], hgt])
    r = np.full(nn.shape[:2], int(rough * 255), np.uint8)
    nr = cv2.merge([nn[..., 0], nn[..., 1], nn[..., 2], r])
    cv2.imwrite(f'{OUT}/tex_{name}_ah.png', ah)
    cv2.imwrite(f'{OUT}/tex_{name}_nr.png', nr)
T = f'{PROJ}/assets/textures'
pack('meadow', f'{T}/terrain/bank_a.jpg', f'{T}/terrain/bank_n.jpg', 0.9)
pack('dirt', f'{T}/ground/red_mud_stones_a.jpg', f'{T}/ground/red_mud_stones_n.jpg', 0.85)
pack('rock', f'{T}/terrain/rock_a.jpg', f'{T}/terrain/rock_n.jpg', 0.75)
print('terrain3d inputs:', N, 'x', N, 'dirt px', int((dirt > 0.5).sum()), 'rock px', int((rock > 0.5).sum()))
