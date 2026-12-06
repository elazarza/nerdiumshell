"""Write iconpacks/*.json: one glyph per semantic name for each bundled pack.

fluent:  Segoe Fluent Icons (Windows 11)   classic: Segoe MDL2 Assets (Windows 10)
nerd:    JetBrainsMono NFP (Nerd Font, Material Design Icons; codepoints from glyphnames.json)
text:    no icons
"""
import json
import os
import sys

GLYPHNAMES, OUT = sys.argv[1], sys.argv[2]
nerd_names = json.load(open(GLYPHNAMES, encoding="utf-8"))

# name: (fluent, classic, nerd glyph name)
TABLE = {
    "nerdium": ("E7FC", "E7FC", "md-gamepad_variant"),
    # Empty: the Start button draws the four-square mark itself (no Windows logo in these fonts).
    "start": ("", "", "md-microsoft_windows"),
    "apps": ("E71D", "E71D", "md-apps"),
    "appearance": ("E771", "E771", "md-palette"),
    "theme": ("E790", "E790", "md-palette_swatch"),
    "background": ("E91B", "E91B", "md-image"),
    "rotate": ("E7AD", "E7AD", "md-autorenew"),
    "font": ("E8D2", "E8D2", "md-format_font"),
    "icons": ("E76E", "E76E", "md-emoticon_outline"),
    "bar": ("E700", "E700", "md-menu"),
    "dock": ("E90E", "E90E", "md-dock_bottom"),
    "monitor": ("E9D9", "E9D9", "md-chart_line"),
    "trigger": ("E945", "E945", "md-rocket_launch"),
    "setup": ("E713", "E713", "md-cog"),
    "install": ("E896", "E896", "md-download"),
    "remove": ("E74D", "E74D", "md-delete_outline"),
    "update": ("E895", "E895", "md-update"),
    "learn": ("E8F1", "E8F1", "md-school"),
    "system": ("E7E8", "E7E8", "md-power"),
    "lock": ("E72E", "E72E", "md-lock"),
    "sleep": ("E708", "E708", "md-power_sleep"),
    "restart": ("E777", "E777", "md-restart"),
    "shutdown": ("E7E8", "E7E8", "md-power"),
    "signout": ("E748", "E748", "md-logout"),
    "screenshot": ("E722", "E722", "md-camera"),
    "dnd": ("E7ED", "E7ED", "md-bell_off"),
    "darkmode": ("E706", "E706", "md-theme_light_dark"),
    "clock": ("E917", "E823", "md-clock_outline"),
    "music": ("E8D6", "E8D6", "md-music"),
    "cpu": ("EEA1", "E9D9", "oct-cpu"),
    "memory": ("EEA0", "E81E", "md-memory"),
    "volume": ("E767", "E767", "md-volume_high"),
    "volumeMuted": ("E74F", "E74F", "md-volume_off"),
    "notifications": ("E91C", "E91C", "md-bell_outline"),
    "notificationsUnread": ("ED0C", "ED0C", "md-bell_badge_outline"),
    "controlCenter": ("E62A", "E9E9", "md-tune_variant"),
    "bluetooth": ("E702", "E702", "md-bluetooth"),
    "check": ("E73E", "E73E", "md-check"),
    "chevron": ("E76C", "E76C", "md-chevron_right"),
    "back": ("E72B", "E72B", "md-arrow_left"),
    "search": ("E721", "E721", "md-magnify"),
    "add": ("E710", "E710", "md-plus"),
    "folder": ("E8B7", "E8B7", "md-folder_outline"),
    "edit": ("E70F", "E70F", "md-pencil"),
    "link": ("E71B", "E71B", "md-link"),
    "hide": ("ED1A", "ED1A", "md-eye_off"),
    "show": ("E7B3", "E7B3", "md-eye"),
    "up": ("E74A", "E74A", "md-arrow_up"),
    "down": ("E74B", "E74B", "md-arrow_down"),
    "left": ("E72B", "E72B", "md-arrow_left"),
    "right": ("E72A", "E72A", "md-arrow_right"),
    "opaque": ("E73B", "E73B", "md-square"),
    "glassy": ("E73A", "E73A", "md-square_opacity"),
    "clear": ("E739", "E739", "md-square_outline"),
    "merge": ("E71B", "E71B", "md-merge"),
    "size": ("E740", "E740", "md-resize"),
    "group": ("E8FD", "E8FD", "md-group"),
    "quit": ("E711", "E711", "md-close"),
    "reload": ("E72C", "E72C", "md-reload"),
    "keyboard": ("E765", "E765", "md-keyboard"),
    "community": ("E716", "E716", "md-account_group"),
    "docs": ("E8A5", "E8A5", "md-book_open_variant"),
    "images": ("EB9F", "EB9F", "md-image_multiple"),
    "screens": ("E7F4", "E7F4", "md-monitor_multiple"),
    "shuffle": ("E8B1", "E8B1", "md-shuffle_variant"),
    "timer": ("E916", "E916", "md-timer_outline"),
    "github": ("E943", "E943", "md-github"),
    "language": ("E775", "E775", "md-translate"),
    "picker": ("E7C4", "E7C4", "md-view_grid_outline"),
}

PACKS = {
    "fluent": ("Fluent", "Windows 11 icons (Segoe Fluent Icons)", "Segoe Fluent Icons", 0),
    "classic": ("Classic", "Windows 10 icons (Segoe MDL2 Assets)", "Segoe MDL2 Assets", 1),
    "nerd": ("Nerd", "Linux-style icons, like Omarchy (JetBrainsMono Nerd Font)", "JetBrainsMono NFP", 2),
    "text": ("Text", "No icons: words only", "", 3),
}

os.makedirs(OUT, exist_ok=True)
for pack, (title, description, font, col) in PACKS.items():
    glyphs = {}
    for name, row in TABLE.items():
        if pack == "text":
            glyphs[name] = ""
        elif pack == "nerd":
            glyphs[name] = chr(int(nerd_names[row[2]]["code"], 16))
        else:
            glyphs[name] = chr(int(row[col], 16)) if row[col] else ""
    data = {"name": pack, "title": title, "description": description, "font": font, "glyphs": glyphs}
    with open(os.path.join(OUT, f"{pack}.json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=True, indent=1)
        f.write("\n")
    print(pack, len(glyphs))
