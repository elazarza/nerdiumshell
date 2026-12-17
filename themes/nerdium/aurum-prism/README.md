# Aurum Prism

![Aurum Prism](preview.jpg)

Gold glass over a violet night. The bar and the dock are slabs of cut gold glass: panes cut on a
slant like the NerdiumShell mark, a sheen along the top and a gold rim. When the cursor comes onto
the bar or the dock, a band of light sweeps across, glints at each cut and breaks into colour where
it meets the edge. Magenta and cyan neon around it.

An [Omarchy](https://omarchy.org/) theme made for Nerdium, and built into it. Omarchy reads the
palette and the wallpapers; the glass is Nerdium's, from `nerdium/material.json`.

```powershell
nerdium theme install aurum-prism
```

Or in the Nerdium menu: Install > Theme > Aurum Prism.

![The light running across the dock](../../../docs/screenshots/aurum-prism-dock.gif)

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
| `1-prism-rain.webp` | a rain-soaked street under floating gold crystals (the one the theme starts with) |
| `2-aurum-skyline.webp` | a megacity of gold-glass towers splitting light into prismatic shards under a violet night sky |
| `3-gilded-void.webp` | three panes of gold and violet glass over a magenta grid |
| `animated/gilded-void-live.mp4` | the same, alive: light sweeps through the glass, dust drifts, the grid pulses (a 16 s seamless loop, 1920x1080); `gilded-void-live.jpg` beside it is its poster |

The stills are 2560x1440. The live one is in the **Background** picker (Appearance > Background),
marked *animated*: pick it and it plays on every screen. The rotation's animated mode
(Appearance > Background Rotation > Animated Backgrounds) uses it too.

![The live wallpaper](../../../docs/screenshots/aurum-prism-live.gif)

## Credits

All wallpapers were generated for this theme with OpenAI image generation (ChatGPT) from our own
prompts and upscaled; the live one animates the third with our own code
([`tools/theme/aurum-prism-live.py`](../../../tools/theme/aurum-prism-live.py):
`python tools/theme/aurum-prism-live.py 3-gilded-void.png out.mp4 16 30`, needs numpy, scipy,
Pillow and ffmpeg). The preview and the GIFs use mock icons and text. Original work, MIT like the rest of the theme.
