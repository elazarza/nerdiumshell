# Icon packs

An icon pack is one JSON file: a font and a glyph for each name the Nerdium shell asks for (`cpu`,
`volume`, `theme`, `background`, `system`, ...). Pick one in the Nerdium menu: **Appearance → Icons**
(it sets `"icons"` in `nerdium.json`).

| Pack | Font | Look |
| --- | --- | --- |
| `fluent` | Segoe Fluent Icons | Windows 11 (the default) |
| `classic` | Segoe MDL2 Assets | Windows 10 |
| `nerd` | JetBrainsMono NFP | Linux and Omarchy style (Material Design Icons from Nerd Fonts) |
| `text` | none | no icons, words only |

An empty glyph means "no icon"; for `start` it means the Start button draws its four-square mark.

## Making a pack

Copy a pack, give it a new file name (the pack's name) and change `title`, `font` and the glyphs. Use
`\uXXXX` escapes for private-use characters. Put it in `%LOCALAPPDATA%\Programs\Nerdium\iconpacks`;
it shows up in the menu. To ship it with Nerdium, add a column to
[`tools/iconpacks/make_iconpacks.py`](../tools/iconpacks/make_iconpacks.py), regenerate, and check
every glyph exists in its font with [`tools/iconpacks/verify_glyphs.ps1`](../tools/iconpacks/verify_glyphs.ps1).
Nerd glyphs are named in the Nerd Fonts `glyphnames.json` of the release the installer pins.
