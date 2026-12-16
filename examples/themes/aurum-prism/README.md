# Aurum Prism

![Aurum Prism](preview.jpg)

Gold glass over a violet night. The bar and the dock are slabs of cut gold glass: panes cut on a
slant like the NerdiumShell mark, a sheen along the top and a gold rim. When the cursor comes onto
the bar or the dock, a band of light sweeps across, glints at each cut and breaks into colour where
it meets the edge. Magenta and cyan neon around it.

An [Omarchy](https://omarchy.org/) theme made for Nerdium. Omarchy reads the palette and the
wallpapers; the glass is Nerdium's, from `nerdium/material.json`.

```powershell
nerdium theme install <path to this folder>
```

## The glass

`nerdium/material.json` sets what the bar and the floating dock are made of:

| Key | What |
| --- | --- |
| `style` | `"prism"` (the only material so far) |
| `body`, `bodyAlpha` | the glass, top to bottom, and how see-through it is |
| `sheen` | the light along the top edge |
| `facets` | the cut shards the light breaks into, brightest first |
| `rim` | the gold edge |
| `edge` | the colours the light breaks into where it meets the edge |
| `shimmer` | the sweep of light: `"hover"` (default: when the cursor comes onto the bar or the dock), `"always"` or `"off"` |
| `shimmerEvery` | with `"always"`: seconds between sweeps |

## Wallpapers

| File | |
| --- | --- |
| `1-aurum-skyline.webp` | a megacity of gold-glass towers splitting light into prismatic shards under a violet night sky |
| `2-prism-rain.webp` | a rain-soaked street under floating gold crystals |
| `3-gilded-void.webp` | three panes of gold and violet glass over a magenta grid |
| `4-gilded-void-live.mp4` | the same, alive: light sweeps through the glass, dust drifts, the grid pulses (a 16 s seamless loop, 1920x1080) |

The stills are 2560x1440. Turn on animated backgrounds in the Nerdium menu (Backgrounds →
Animated) to see the live one.

## Credits

All wallpapers were generated for this theme with OpenAI image generation (ChatGPT) from our own
prompts and upscaled; the live one animates the third with our own code
([`animate.py`](animate.py): `python animate.py 3-gilded-void.png out.mp4 16 30`, needs numpy, scipy,
Pillow and ffmpeg). The preview uses mock icons
and text. Original work, MIT like the rest of the theme.
