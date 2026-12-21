"""Aurora Veil live wallpaper: the aurora over the frozen fjord, alive, as a seamless loop.

The curtains sway and ripple, light runs along them, their rays flicker, stars twinkle, and the
ice below mirrors all of it. Every effect is periodic in T, so the last frame flows into the first.
usage: python tools/theme/aurora-veil-live.py <still.png> <out.mp4> [seconds] [fps] [horizon]
`horizon`: where the ice meets the mountains, as a fraction of the height (0.615 for 1-veil-fjord).
It made themes/nerdium/aurora-veil/backgrounds/animated/veil-fjord-live.mp4 from 1-veil-fjord.
"""
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, maximum_filter

src, dst = sys.argv[1], sys.argv[2]
T = float(sys.argv[3]) if len(sys.argv) > 3 else 20.0
FPS = int(sys.argv[4]) if len(sys.argv) > 4 else 30
HZ = float(sys.argv[5]) if len(sys.argv) > 5 else 0.615
W, H = 1920, 1080
N = int(T * FPS)
TAU = 2 * np.pi

base = np.asarray(Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS), dtype=np.float32) / 255.0
lum = base @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
mx, mn = base.max(2), base.min(2)
sat = (mx - mn) / (mx + 1e-4)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
horizon = HZ * H


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# The aurora: bright, saturated sky above the horizon (the snowy peaks are pale and grey, so the
# saturation keeps them out).
sky = smooth(horizon - yy, -4, 20)
aur = smooth(sat, 0.25, 0.6) * smooth(lum, 0.08, 0.45) * sky
aur = gaussian_filter(aur, 2.0)
# Where the mountains are: pale and above the horizon; they must not move.
rock = smooth(0.25 - sat, 0, 0.12) * smooth(lum, 0.35, 0.6) * sky
aur *= 1 - gaussian_filter(rock, 1.5)

# Stars: small, isolated bright points in the dark parts of the sky.
peak = (lum == maximum_filter(lum, size=5)) & (lum > 0.42) & (aur < 0.25) & (yy < horizon - 30)
stars = gaussian_filter(peak.astype(np.float32), 0.8) * 3.0
star_phase = (np.sin(xx * 12.9898 + yy * 78.233) * 43758.5453) % 1.0

# The ice: below the horizon it mirrors what moves above it.
ice = smooth(yy - horizon, 0, 10)
mirror_y = np.clip(2 * horizon - yy, 0, H - 1)

# The reflection's own ripple, fixed in space (the ice is still; the light on it shimmers).
ripple_x = np.sin(yy * 0.09) * 1.6

frames = subprocess.Popen(
    ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
     "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "20",
     "-pix_fmt", "yuv420p", "-movflags", "+faststart", dst],
    stdin=subprocess.PIPE)

for f in range(N):
    t = f / N  # 0..1, periodic
    # Sway: the curtains drift sideways in slow waves that travel up the sky.
    sway = (9.0 * np.sin(TAU * (yy / 260.0 - t) + 0.6)
            + 5.0 * np.sin(TAU * (xx / 700.0 + 2 * t) + 1.7)
            + 2.5 * np.sin(TAU * (yy / 90.0 + xx / 400.0 - 3 * t))) * aur
    sx = np.clip(xx + sway, 0, W - 1)
    moved = np.stack([map_coordinates(base[..., c], [yy, sx], order=1, mode="nearest") for c in range(3)], -1)

    # Light running along the curtains, and the rays flickering.
    run = 0.5 + 0.5 * np.sin(TAU * (xx / 820.0 - 2 * t) + np.sin(TAU * (yy / 500.0 + t)))
    rays = 0.5 + 0.5 * np.sin(TAU * (xx / 23.0 + 5 * t)) * np.sin(TAU * (xx / 61.0 - 3 * t))
    gain = 1.0 + aur * (0.42 * (run - 0.45) + 0.22 * (rays - 0.5))
    frame = base * (1 - aur[..., None]) + moved * aur[..., None] * gain[..., None]

    # Stars twinkle, each at its own pace.
    tw = 0.5 + 0.5 * np.sin(TAU * (2 * t + star_phase))
    frame += (stars * (tw - 0.5) * 0.5)[..., None] * np.array([0.85, 0.95, 1.0], dtype=np.float32)

    # The ice mirrors the change in the sky, softened and rippled.
    delta = frame - base
    my = mirror_y
    mxr = np.clip(xx + ripple_x * np.sin(TAU * (t + yy / 140.0)), 0, W - 1)
    refl = np.stack([map_coordinates(delta[..., c], [my, mxr], order=1, mode="nearest") for c in range(3)], -1)
    fade = ice * np.exp(-(yy - horizon).clip(0) / (H * 0.32))
    frame = frame + refl * (0.75 * fade)[..., None]

    out = (np.clip(frame, 0, 1) * 255 + 0.5).astype(np.uint8)
    frames.stdin.write(out.tobytes())
    if f % 60 == 0:
        print(f"frame {f}/{N}", flush=True)

frames.stdin.close()
frames.wait()
print("done", dst)
