"""Generate the nature textures and ambience loops for Astra's landscape.

Usage: python3 tools/make_nature_assets.py <out_dir>
Writes:
  textures/leaf_cluster.png   alpha-cut sprigs of broad leaves (tree canopy cards)
  textures/palm_frond.png     one palm frond, rib along the long axis
  textures/leaf_single.png    one leaf for wind-blown particles
  textures/mist.png           soft puff for waterfall mist
  textures/wind_noise.png     tileable gust noise the grass and trees sample
  audio/waterfall.ogg, river.ogg, wind.ogg   seamless loops (built in the frequency domain)
"""
import math, os, random, subprocess, sys, wave
import numpy as np
import cairocffi as cairo

out = sys.argv[1]
os.makedirs(f"{out}/textures", exist_ok=True)
os.makedirs(f"{out}/audio", exist_ok=True)
rnd = random.Random(7)


def surf(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)


def save(s, path):
    # cairo stores premultiplied BGRA; write straight RGBA through numpy + PIL
    from PIL import Image
    a = np.frombuffer(s.get_data(), np.uint8).reshape(s.get_height(), s.get_width(), 4).astype(np.float32)
    al = a[..., 3:4]
    rgb = np.where(al > 0, a[..., :3] * 255.0 / np.maximum(al, 1), 0)
    img = np.concatenate([rgb[..., ::-1], al], -1).clip(0, 255).astype(np.uint8)
    # bleed colour into transparent texels so mipmaps don't fringe dark
    from PIL import ImageFilter
    im = Image.fromarray(img, "RGBA")
    base = im.convert("RGB").filter(ImageFilter.GaussianBlur(6))
    solid = Image.composite(im.convert("RGB"), base, im.split()[3])
    solid.putalpha(im.split()[3])
    solid.save(path)


def leaf(ctx, x, y, ang, L, W, col, vein=True):
    ctx.save()
    ctx.translate(x, y)
    ctx.rotate(ang)
    ctx.move_to(0, 0)
    ctx.curve_to(W, L * 0.25, W * 0.8, L * 0.75, 0, L)
    ctx.curve_to(-W * 0.8, L * 0.75, -W, L * 0.25, 0, 0)
    ctx.close_path()
    g = cairo.LinearGradient(-W, 0, W, 0)
    r, gg, b = col
    g.add_color_stop_rgb(0, r * 0.75, gg * 0.8, b * 0.7)
    g.add_color_stop_rgb(0.5, r * 1.1, gg * 1.08, b * 1.0)
    g.add_color_stop_rgb(1, r * 0.85, gg * 0.9, b * 0.8)
    ctx.set_source(g)
    ctx.fill()
    if vein:
        ctx.set_source_rgba(r * 0.55, gg * 0.6, b * 0.45, 0.8)
        ctx.set_line_width(max(1.0, W * 0.08))
        ctx.move_to(0, 0)
        ctx.line_to(0, L * 0.95)
        ctx.stroke()
    ctx.restore()


# --- canopy card: a sprig with a twig and ~40 leaves, dense in the middle ---
s, c = surf(512, 512)
for _ in range(3):
    c.set_source_rgba(0.28, 0.2, 0.12, 1)
    c.set_line_width(5)
    sx, sy = 256 + rnd.uniform(-60, 60), 500
    c.move_to(sx, sy)
    c.curve_to(sx + rnd.uniform(-80, 80), 360, 256 + rnd.uniform(-120, 120), 200, 256 + rnd.uniform(-150, 150), 60)
    c.stroke()
for i in range(70):
    a = rnd.uniform(0, math.tau)
    r = 200 * math.sqrt(rnd.random())
    x, y = 256 + math.cos(a) * r, 256 + math.sin(a) * r * 0.95
    k = rnd.random()
    col = (0.20 + k * 0.16, 0.34 + k * 0.2, 0.10 + k * 0.07)
    leaf(c, x, y, rnd.uniform(0, math.tau), rnd.uniform(46, 70), rnd.uniform(14, 20), col)
save(s, f"{out}/textures/leaf_cluster.png")

# --- palm frond: rib down the middle, leaflets angled out, tips drooping (v=0 base, v=1 tip) ---
s, c = surf(256, 1024)
c.set_source_rgba(0.42, 0.38, 0.2, 1)
c.set_line_width(7)
c.move_to(128, 0)
c.line_to(128, 1010)
c.stroke()
for i in range(70):
    t = i / 70.0
    y = 20 + t * 980
    span = 118 * math.sin(math.pi * (0.15 + t * 0.85)) + 6
    for side in (-1, 1):
        k = rnd.random()
        col = (0.22 + k * 0.1, 0.36 + k * 0.12, 0.12 + k * 0.05)
        c.save()
        c.translate(128, y)
        c.rotate(side * (1.1 - t * 0.35))
        c.move_to(0, -3)
        c.curve_to(span * 0.3 * side, -6, span * 0.8 * side, 2, span * side * 1.0, 10)
        c.curve_to(span * 0.8 * side, 8, span * 0.3 * side, 6, 0, 4)
        c.close_path()
        c.set_source_rgb(*col)
        c.fill()
        c.restore()
save(s, f"{out}/textures/palm_frond.png")

# --- single leaf for particles ---
s, c = surf(128, 128)
leaf(c, 64, 8, 0, 112, 30, (0.5, 0.42, 0.14))
save(s, f"{out}/textures/leaf_single.png")

# --- mist puff ---
from PIL import Image
yy, xx = np.mgrid[0:256, 0:256] / 255.0 * 2 - 1
r = np.sqrt(xx ** 2 + yy ** 2)
rng = np.random.default_rng(3)
n = np.zeros((256, 256))
for o in range(5):
    f = 2 ** (o + 2)
    g = rng.random((f + 1, f + 1))
    n += np.array(Image.fromarray((g * 255).astype(np.uint8)).resize((256, 256), Image.BICUBIC)) / 255.0 / (2 ** o)
n /= n.max()
alpha = np.clip(1 - r, 0, 1) ** 1.6 * (0.55 + 0.45 * n)
img = np.dstack([np.full_like(r, 255), np.full_like(r, 255), np.full_like(r, 255), alpha * 255]).astype(np.uint8)
Image.fromarray(img, "RGBA").save(f"{out}/textures/mist.png")

# --- tileable wind noise (sum of periodic sines on a torus, so it wraps exactly) ---
N = 256
u = np.linspace(0, 2 * np.pi, N, endpoint=False)
U, V = np.meshgrid(u, u)
w = np.zeros((N, N))
for o in range(1, 7):
    for _ in range(4):
        kx, ky = rng.integers(-o * 2, o * 2 + 1, 2)
        if kx == 0 and ky == 0:
            continue
        w += np.sin(kx * U + ky * V + rng.uniform(0, 6.28)) / (o ** 1.3)
w = (w - w.min()) / (w.max() - w.min())
w2 = np.roll(w, 97, axis=0) * 0.5 + np.roll(w, 41, axis=1) * 0.5
rgb = np.dstack([w, w2, (w + w2) * 0.5]) * 255
Image.fromarray(rgb.astype(np.uint8), "RGB").save(f"{out}/textures/wind_noise.png")


# --- ambience: shaped noise generated in the frequency domain => exactly periodic, loops with no seam ---
SR = 44100


def shaped_noise(seconds, shape, seed):
    n = int(SR * seconds)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.random.default_rng(seed)
    spec = (g.normal(size=f.size) + 1j * g.normal(size=f.size)) * shape(f)
    spec[0] = 0
    x = np.fft.irfft(spec, n)
    return x / np.max(np.abs(x))


def periodic_env(n, cycles, seed, depth):
    g = np.random.default_rng(seed)
    t = np.arange(n) / n * 2 * np.pi
    e = np.zeros(n)
    for k in cycles:
        e += np.sin(k * t + g.uniform(0, 6.28)) / k
    e = (e - e.min()) / (e.max() - e.min())
    return 1 - depth + depth * e


def write_ogg(x, name):
    x = (x / np.max(np.abs(x)) * 0.89 * 32767).astype(np.int16)
    tmp = f"/tmp/{name}.wav"
    with wave.open(tmp, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(x.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4", f"{out}/audio/{name}.ogg"], check=True)


secs = 24.0
# waterfall: broad roar, pink-ish with a low rumble hump and soft highs
fall = shaped_noise(secs, lambda f: (1 / np.sqrt(np.maximum(f, 20))) * (1 + 2.5 * np.exp(-((f - 90) / 70) ** 2)) * np.exp(-f / 7000), 1)
fall *= periodic_env(fall.size, [3, 7, 13, 29], 2, 0.18)
write_ogg(fall, "waterfall")
# river: brighter babble — band noise with fast periodic gurgles
riv = shaped_noise(secs, lambda f: np.exp(-((np.log(np.maximum(f, 1)) - np.log(900)) / 1.0) ** 2), 3)
riv *= periodic_env(riv.size, [37, 61, 97, 151, 233], 4, 0.55)
write_ogg(riv, "river")
# wind: low whoosh with slow gusts and a faint whistle band
wnd = shaped_noise(secs, lambda f: np.exp(-((np.log(np.maximum(f, 1)) - np.log(260)) / 0.9) ** 2) + 0.08 * np.exp(-((f - 1400) / 220) ** 2), 5)
wnd *= periodic_env(wnd.size, [1, 2, 3, 5], 6, 0.75)
write_ogg(wnd, "wind")
print("ok")
