# Aurora Veil

![Aurora Veil](preview.jpg)

Frosted polar glass with the northern lights living inside it. The bar and the dock are slabs of
night-blue ice sprinkled with stars, with two veils of aurora drifting through them in opposite
directions: a near one of bright green and teal rays, a far one of violet and magenta glow. A frost
rim sits in front, and a hem of aurora light runs along the lower edge. When the cursor comes onto
the bar or the dock, the aurora flares up.

An [Omarchy](https://omarchy.org/) theme made for Nerdium. Omarchy reads the palette and the
wallpapers; the ice is Nerdium's, from `nerdium/material.json`.

```powershell
nerdium theme install aurora-veil
```

Or in the Nerdium menu: Install > Theme > Aurora Veil.

![The aurora flaring up in the dock](../../../docs/screenshots/aurora-veil-dock.gif)

## The ice

`nerdium/material.json` sets what the bar and the floating dock are made of:

| Key | What |
| --- | --- |
| `style` | `"aurora"` (Nerdium also has `"prism"`, Aurum Prism's cut glass) |
| `body`, `bodyAlpha` | the ice, top to bottom, and how see-through it is |
| `aurora` | the lights: the near veil's hem (two colours it shifts between), its crown, and the far veil |
| `frost` | the stars, the sheen along the top and the top of the rim |
| `rim` | the middle of the rim |
| `flow` | `"hover"` (the default, and this theme's): the veils drift only while the cursor is on the bar or the dock; `"always"`: they drift all the time; `"off"`: they stand still |
| `flowSeconds` | how long the near veil takes to drift one width (the far one takes 1.7 times as long) |
| `shimmer` | the flare: `"hover"` (default: when the cursor comes onto the bar or the dock) or `"off"` |

Standing still, the ice costs the graphics card nothing; drifting, it redraws the bar and the dock
every frame. You don't have to edit the file to choose: **Appearance > Glass Motion** in the
Nerdium menu sets it for every glass theme (Always Moving, Only on Hover, Still, or As the Theme
Sets It).

## Wallpapers

| File | |
| --- | --- |
| `1-veil-fjord.webp` | aurora curtains over a frozen fjord that mirrors them (the one the theme starts with) |
| `2-glass-observatory.webp` | a faceted glass observatory on a snowy ridge under a swirling aurora |
| `3-silk-aurora.webp` | abstract ribbons of aurora like folded silk over the dark, the left half kept clear for icons |
| `animated/veil-fjord-live.mp4` | the fjord, alive: the curtains sway and ripple, light runs along them, rays flicker, stars twinkle, and the ice mirrors all of it (a 20 s seamless loop, 1920x1080); `veil-fjord-live.jpg` beside it is its poster |

The stills are 2560x1440. The live one is in the **Background** picker (Appearance > Background),
marked *animated*: pick it and it plays on every screen. The rotation's animated mode
(Appearance > Background Rotation > Animated Backgrounds) uses it too.

![The live wallpaper](../../../docs/screenshots/aurora-veil-live.gif)

## Credits

All wallpapers were generated for this theme with OpenAI image generation (ChatGPT) from our own
prompts and upscaled; the live one animates the first with our own code
([`tools/theme/aurora-veil-live.py`](../../../tools/theme/aurora-veil-live.py):
`python tools/theme/aurora-veil-live.py 1-veil-fjord.png out.mp4 20 30 0.615`, needs numpy, scipy,
Pillow and ffmpeg). The preview uses mock icons and text. Original work, MIT like the rest of the
theme.
