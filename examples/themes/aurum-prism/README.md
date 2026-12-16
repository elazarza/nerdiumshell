# Aurum Prism

![Aurum Prism](preview.jpg)

Gold glass over a violet night. The bar and the dock are slabs of cut gold glass: panes cut on a
slant like the NerdiumShell mark, a sheen along the top, a prismatic rim, and now and then a band
of light that sweeps across and breaks into colour at its edges (on the dock, also when the cursor
comes onto it). Magenta and cyan neon around it.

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
| `edge` | the prismatic rim, colours around it |
| `rays` | thin prismatic rays through the glass (default on) |
| `shimmer`, `shimmerEvery` | the sweeping light, and seconds between sweeps |

## Wallpapers

| File | |
| --- | --- |
| `1-aurum-skyline.webp` | a megacity of gold-glass towers splitting moonlight into prismatic shards |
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
