"""Aurum Prism live wallpaper: light moving through the gilded-void still, as a seamless loop.

Every effect is periodic in T, so the last frame flows into the first.
usage: python tools/theme/aurum-prism-live.py <still.png> <out.mp4> [seconds] [fps]
It made themes/nerdium/aurum-prism/backgrounds/animated/gilded-void-live.mp4 from 3-gilded-void.
"""
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

src, dst = sys.argv[1], sys.argv[2]
T = float(sys.argv[3]) if len(sys.argv) > 3 else 16.0
FPS = int(sys.argv[4]) if len(sys.argv) > 4 else 30
W, H = 1920, 1080
N = int(T * FPS)

base = np.asarray(Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS), dtype=np.float32) / 255.0
lum = base @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
mx, mn = base.max(2), base.min(2)
sat = (mx - mn) / (mx + 1e-4)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# Where the glass is: bright, saturated areas above the horizon.
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
horizon = 0.775 * H
glass = smooth(lum, 0.18, 0.7) * (0.35 + 0.65 * smooth(sat, 0.15, 0.6)) * smooth(horizon - yy, -10, 40)
glass = gaussian_filter(glass, 1.5)
# Bright edges of the slabs (rims): where light should glint.
edges = smooth(lum, 0.55, 0.92)
edges = np.clip(edges - gaussian_filter(edges, 4) * 0.6, 0, 1)
# Grid lines below the horizon: magenta-ish, thin.
grid = smooth(yy - horizon, 0, 30) * smooth(base[..., 0] + base[..., 2] - 1.6 * base[..., 1], 0.18, 0.6)
# Soft bloom of the bright parts, for breathing.
bloom = np.stack([gaussian_filter(base[..., c] * smooth(lum, 0.45, 0.95), 28) for c in range(3)], -1)

GOLD = np.array([1.0, 0.82, 0.45], np.float32)
WHITE = np.array([1.0, 0.97, 0.9], np.float32)
MAGENTA = np.array([1.0, 0.25, 0.65], np.float32)
CYAN = np.array([0.25, 0.88, 1.0], np.float32)
VIOLET = np.array([0.57, 0.41, 0.95], np.float32)

# Sweeps: bands of light across the glass, each along its own axis, with colour split at the edges.
sweeps = [
    # angle (deg) of travel, band width px, offset in the loop, strength
    (-28.0, 140.0, 0.0, 0.7),
    (22.0, 110.0, 0.5, 0.65),
    (-62.0, 220.0, 0.27, 0.35),
]


U = [(xx * np.cos(np.deg2rad(a)) + yy * np.sin(np.deg2rad(a))).astype(np.float32) for a, *_ in sweeps]
R1 = (xx * 0.011 + yy * 0.006).astype(np.float32)
R2 = (xx * 0.004 - yy * 0.013).astype(np.float32)


def band(u, c, w):
    return np.exp(-((u - c) / w) ** 2)


rng = np.random.default_rng(7)
P = 170
px0, py0 = rng.uniform(0, W, P), rng.uniform(0, H * 0.82, P)
pax, pay = rng.uniform(20, 90, P), rng.uniform(15, 70, P)
pk = rng.integers(1, 3, P)
pph = rng.uniform(0, 2 * np.pi, (P, 3))
psize = rng.uniform(1.2, 3.6, P) ** 1.2
pcol = np.array([GOLD, WHITE, MAGENTA, CYAN, GOLD, GOLD])[rng.integers(0, 6, P)]

import os
PREVIEW = os.environ.get("PREVIEW")
ff = None if PREVIEW else subprocess.Popen([
    "ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
    "-c:v", "libx264", "-preset", "slow", "-crf", "19", "-pix_fmt", "yuv420p", "-tune", "film",
    "-movflags", "+faststart", dst,
], stdin=subprocess.PIPE)

frames = [int(N * p) for p in (0.0, 0.2, 0.45, 0.7)] if PREVIEW else range(N)
for f in frames:
    t = f / N  # 0..1, loops
    ph = 2 * np.pi * t
    img = base.copy()

    # Breathing glow.
    img += bloom * (0.10 + 0.08 * np.sin(ph))

    # Light moving inside the glass: slow caustic ripples.
    rip = (np.sin(R1 + np.float32(ph * 2)) * np.sin(R2 - np.float32(ph * 3))) * 0.5 + 0.5
    img += (glass * rip ** 3 * 0.16)[..., None] * GOLD

    for (ang, w, off, s), u in zip(sweeps, U):
        lo, hi = u.min() - 2 * w, u.max() + 2 * w
        c = lo + ((t + off) % 1.0) * (hi - lo)
        core = band(u, c, w)
        red = band(u, c - w * 0.55, w * 0.6)
        blue = band(u, c + w * 0.55, w * 0.6)
        light = core[..., None] * WHITE * 0.75 + core[..., None] * GOLD * 0.5 + red[..., None] * MAGENTA * 0.35 + blue[..., None] * CYAN * 0.35
        img += light * (glass * s)[..., None]
        # Rims flare as the band passes.
        img += (edges * band(u, c, w * 0.7) * s * 1.2)[..., None] * WHITE

    # The grid: pulses running towards the viewer.
    d = (yy - horizon) / (H - horizon)
    pulse = np.clip(np.sin((np.sqrt(np.clip(d, 0, 1)) * 3.0 - t * 2.0) * 2 * np.pi), 0, 1) ** 6
    img += (grid * (0.25 + 0.9 * pulse))[..., None] * (MAGENTA * 0.7 + VIOLET * 0.3)

    # Dust: drifting motes on closed paths, twinkling.
    for i in range(P):
        x = px0[i] + pax[i] * np.sin(ph * pk[i] + pph[i, 0])
        y = py0[i] + pay[i] * np.sin(ph * 1 + pph[i, 1]) - 18 * np.sin(ph * 2 + pph[i, 2])
        tw = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(ph * 3 * pk[i] + pph[i, 2])) ** 2
        r = psize[i]
        R = int(r * 4) + 2
        x0, y0 = int(x) - R, int(y) - R
        x1, y1 = x0 + 2 * R + 1, y0 + 2 * R + 1
        if x1 <= 0 or y1 <= 0 or x0 >= W or y0 >= H:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1) - x, np.arange(y0, y1) - y)
        spot = np.exp(-(gx * gx + gy * gy) / (2 * r * r)) * tw * 0.9
        sx0, sy0 = max(0, -x0), max(0, -y0)
        sx1, sy1 = spot.shape[1] - max(0, x1 - W), spot.shape[0] - max(0, y1 - H)
        img[max(0, y0):min(H, y1), max(0, x0):min(W, x1)] += spot[sy0:sy1, sx0:sx1, None] * pcol[i]

    # Soft tone map so highlights roll off instead of clipping.
    k = 0.78
    over = np.maximum(img - k, 0)
    img = np.where(img > k, k + (1 - k) * (1 - np.exp(-over / (1 - k))), img)
    out = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    if PREVIEW:
        Image.fromarray(out).save(f"{PREVIEW}-{f:04d}.jpg", quality=88)
        continue
    ff.stdin.write(out.tobytes())
    if f % 60 == 0:
        print(f"frame {f}/{N}", flush=True)

if ff:
    ff.stdin.close()
    ff.wait()
print("done", dst)
