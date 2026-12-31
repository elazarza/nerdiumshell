# The Nerdium menu

Everything about the look and layout of Nerdium is one menu away. Open it with:

- **Win+Alt+Space** (change it in `nerdium.json`, `menu.hotkey`);
- the **NerdiumShell** button at the top of the control center (the sliders icon on the bar);
- a **right click on the Start button**;
- `nerdium menu` in a terminal (also `nerdium themes`, `nerdium backgrounds`, `nerdium monitor`).

Type to filter, Up and Down to move, Enter or a click to pick, Right to open a submenu, Left or
Backspace to go back, Escape or a click outside to close. A ✓ marks the current choice; toggles keep
the menu open so you can change several. A label too long for its row is cut short; the whole of it shows beside the menu while the cursor is on that row.

| Item | What it does |
| --- | --- |
| **Apps** | search and start any installed app |
| **Appearance → Theme** | a carousel of your installed themes, plus a card that leads to all the others; Enter switches |
| **Appearance → Background** | a carousel of the theme's backgrounds, plus a card to add your own |
| **Appearance → Background Rotation** | rotate the backgrounds on a timer (below) |
| **Appearance → Cyberspace Background** | your folders as a city of lit towers on the desktop, to fly through (below) |
| **Appearance → Font** | any installed font for the bar and popups, or the theme's default |
| **Appearance → Icons** | the icon pack (below) |
| **Appearance → Menu Bar** | hide or show; position (top, bottom, left, right); background (opaque, glassy, clear); size; indicators (clock and its format, keyboard language, desktops, music, tray, Wi-Fi, Bluetooth, volume, battery, CPU, RAM, notifications, control center, a Nerdium button) |
| **Appearance → Background Rotation** | on or off and how often; a different picture per screen; shuffle; **Next** and **Previous Backgrounds**; **Change One Screen**; **What Is on Screen**; **Animated Backgrounds** (off, mixed, only animated; GIFs; videos; only from an `animated` folder; pause when a window covers the screen; pause on battery); **Rotate Which Screens**; where pictures come from (the theme, or a folder of your own). Win+Ctrl+R (`rotation.hotkey`) rotates now |
| **Appearance → Shortcut Docks** | hidden docks of your own apps, files and folders (below): on or off (off by default); **Add a Dock**; and for each dock its screen edge, where along the edge (start, middle or end), icon size, whether it hides until the cursor touches the edge, and **Remove This Dock** |
| **Appearance → Cyberspace Background** | on or off (off by default); **Enter Cyberspace** (flight mode, also Win+Alt+C); the frame rate (60, 30 or 15 a second); pause on battery |
| **Appearance → Dock** | hide or show; **Dock Style**: in the bar (the Windows-taskbar layout: Start and app icons at the bar's start), a panel along an edge, or **floating** (macOS style: large icons on a rounded pill off the screen edge, magnified under the cursor, optional **auto-hide**: never, only while a window is maximised on that screen, or always), or **Dynamic Glass** (the floating dock in clear glass, in the colours of whatever theme is active, with light drifting through it and its border; neighbouring icons slide aside as one grows); position; icon size; **magnify icons** (in the bar and on the floating dock, each with its own setting); **group windows** (by app, by program, by app id, or not at all); the **window picker**; **window previews on hover** (live thumbnails, like the Windows taskbar); **dim apps not in front**; **open files dropped on icons** (a file held over a running app brings its window up; a file dragged to the edge brings an auto-hidden dock out); the Start button. A right click on an app shows its jump list (pinned and recent files, its own sections and tasks), starts it again, adds a **divider** after it (a right click on a divider removes it), pins or unpins it and closes it. Icons are all lit; a dot marks an open app and a short line the one in front (**dim apps not in front** to dim the rest) |
| **Appearance → App Windows** | the theme outside Nerdium, one switch each: **Windows Dark/Light and Accent**, **Window Borders and Title Bars**, **Windows Terminal**, **VS Code** (off unless you turn it on). Off puts back what was there before ([more](themes.md#the-theme-in-windows-and-other-programs)) |
| **Monitor** | the system monitor (below) |
| **Trigger** | screenshot, do not disturb, light and dark mode, next background, reload |
| **Setup** | start at sign-in, open the config folder, edit the bar, the settings or the theme tweaks, run the doctor |
| **Install** | a theme, picked from preview cards: Nerdium's library first, then every theme of [Omarchy's catalogue](https://themes.omarchy.org) (below); a background, the Nerd Font, community themes |
| **Remove** | a theme, one of your added backgrounds |
| **Update** | Nerdium, your downloaded themes; Update When Nerdium Starts and Update After Sleep (both on by default: a newer release is installed when Nerdium starts and when the PC wakes from sleep) |
| **Learn** | the manual, the theme guide, the community |
| **System** | lock, sleep, sign out, restart, shut down, restart or quit Nerdium |

The menu, the pickers and the monitor are drawn in the active theme's colours, font and border
radius, and change with it.

## Installing a theme

**Install → Theme** shows the themes you do not have yet: Nerdium's library, then all of Omarchy's
catalogue (about a thousand), the featured ones first and the rest by stars. Type to search by name,
author, colour or tag; the buttons under the search (Tab steps through the first three) keep only
dark or light themes, or those of one colour. Left, Right and the wheel move, Enter installs the
theme in front and switches to it, Escape clears the search and then closes.

A preview is downloaded when its card comes on screen, about 15 KB each and a sharper copy for the
card in front, and kept in `%LOCALAPPDATA%\waku\pictures` (at most 100 MB). The list itself is under
100 KB, is refreshed after six hours and is kept in `%LOCALAPPDATA%\Nerdium\cache`, so the picker
also opens without a network.

A theme from Omarchy's catalogue is downloaded from its author at the version Omarchy checked, and
only what Nerdium reads is installed: colours, bar and popup settings, pictures and the licence. No
scripts, no QML. `nerdium theme update` moves it to the version Omarchy checked last.

## Settings: nerdium.json

The menu writes `%USERPROFILE%\.config\nerdium\nerdium.json`; you (or an agent) can edit it by hand
and the bar follows when the file is saved. Missing keys take the defaults below; delete the file
to go back to all of them.

```json
{
  "bar": {
    "visible": true,
    "edge": "bottom",
    "style": "glassy",
    "thickness": 40,
    "clockFormat": "ddd d MMM   HH:mm",
    "indicators": {
      "workspaces": true, "clock": true, "language": true, "tray": true, "media": true, "wifi": true,
      "bluetooth": true, "volume": true, "battery": true, "cpu": true, "memory": true,
      "notifications": true, "controlCenter": true, "nerdium": false
    }
  },
  "dock": {
    "visible": true, "merged": true, "edge": "bottom",
    "iconSize": 18, "grouping": true, "groupBy": "app", "windowPicker": true, "showStart": true,
    "magnify": true,
    "style": "panel",
    "floating": { "iconSize": 40, "magnify": true, "autoHide": false, "border": true, "hideDelay": 700, "gap": 8 }
  },
  "shortcuts": { "enabled": false, "docks": [ { "edge": "right", "place": "middle", "iconSize": 36, "autoHide": true, "hideDelay": 700, "items": [] } ] },
  "icons": "fluent",
  "rotation": { "enabled": false, "minutes": 30, "perMonitor": true, "shuffle": true },
  "cyberspace": { "enabled": false, "root": "", "fps": 30, "hotkey": "win+alt+c", "pauseOnBattery": true, "mouseLook": true },
  "menu": { "hotkey": "win+alt+space" }
}
```

| Key | Values |
| --- | --- |
| `bar.edge`, `dock.edge` | `top`, `bottom`, `left`, `right` |
| `bar.style` | `opaque`, `glassy` (blur behind), `clear` |
| `bar.clockFormat` | a [Qt date format](https://doc.qt.io/qt-6/qml-qtqml-qt.html#formatDateTime-method), e.g. `dddd h:mm AP` |
| `dock.merged` | `true`: the dock's icons are in the bar; `false`: a separate dock on `dock.edge` |
| `dock.style` | with `merged` off: `panel` (a strip along the edge) or `floating` (a macOS-style dock); put the bar on another edge, e.g. `{"bar":{"edge":"top"}}` |
| `dock.floating.*` | the floating dock: `iconSize` (32, 40, 48, 56), `magnify` (icons grow under the cursor), `autoHide`: `false` (never; maximised windows stop above the dock), `"maximized"` (or `true`: hides only while a maximised or fullscreen window is in front on that screen, and shows again on the desktop or when an ordinary window is in front), `"always"`; a hidden dock comes back when the cursor touches its edge; `hideDelay` (milliseconds the dock stays after the cursor leaves it: `0` hides it at once; the menu offers 0, 350, 700 and 1500); `border` (the thin outline around the dock; `false` for none), `glass` (`true`: Dynamic Glass, in place of the theme's own dock material; its light follows **Glass Motion**, always moving unless that says otherwise; default `false`), `gap` (pixels between the dock and the screen edge) |
| `apps.*` | the theme in Windows and other programs: `windows` (dark or light mode, accent colour), `frames` (window borders and title bars), `terminal`, `vscode`; all `true` but `vscode` |
| `dock.magnify` | the dock in the bar: the icon under the cursor grows, up to 1.5 times or as far as the bar's thickness allows (default `true`) |
| `dock.groupBy` | with `grouping` on: `app` (one button per app, every File Explorer window together), `process` (every window of one program, e.g. all Chrome profiles), `id` (Windows' app id: each Explorer folder apart) |
| `dock.windowPicker` | `true`: clicking a button with several windows shows a live preview of each to pick from; `false`: the click goes to the next window |
| `icons` | a pack in `%LOCALAPPDATA%\Programs\Nerdium\iconpacks`: `fluent`, `classic`, `nerd`, `text` |
| `shortcuts.*` | the shortcut docks (below): `enabled`, and `docks`, a list with one entry per dock: `edge` (`left`, `right`, `top`, `bottom`); `place`, where along the edge (`start`: the top or the left corner, `middle`, `end`); `iconSize` (16 to 96); `autoHide` (`false`: it stays in view); `hideDelay` (milliseconds it stays after the cursor leaves it); `items`, what is on it: `{ "path": "C:\\Tools\\app.exe" }`, with an optional `"name"` for its tooltip. Without `docks` there is one dock on the right edge |
| `cyberspace.*` | the cyberspace background (below): `enabled`; `root`, the folder it starts in (`""`: your home folder); `fps`, the most frames a second (5 to 144); `hotkey`, into flight mode and out of it; `pauseOnBattery`; `mouseLook`, the mouse looks around in flight without a button held (off: drag to look) |
| `menu.hotkey` | e.g. `win+alt+space`, `alt+space`, `ctrl+shift+f5` |

An indicator also hides itself when it has nothing to show (no battery, nothing playing).

## App icons

- **Dimmed icons** are pinned apps that are not running (they start when clicked) and windows that
  are minimised. A lit icon is a window on screen; a line under an icon marks a running app, a
  longer line the window in front.
- **Grouping**: windows of one app share a button with a count. Pins join their running app.
- **Window picker**: click a button with several windows and pick one from the live previews;
  middle click a preview, or its close mark, to close that window.
- **Many windows**: when the icons need more room than the bar has (up to the clock), they scroll:
  arrows appear at both ends, the mouse wheel scrolls, and the window in front scrolls into view.

## Keyboard language

The bar shows the keyboard language of the app in front (`EN`). Click it to pick another installed
layout; right click or scroll on it to go to the next one, as Win+Space does. Layouts are added in
Windows Settings → Time & language → Language & region.

## Background rotation

Ported from [wallrotate](https://github.com/elazarza/wallrotate): the theme's backgrounds, plus the
ones you added, play as a shuffled playlist (no repeats until every one has been shown, then a new
shuffle), each screen gets a different one when `perMonitor` is on, and a rotation that fell due
while the PC was off happens when Nerdium starts.

```powershell
nerdium theme rotate -PerMonitor            # one rotation now
nerdium theme wallpaper add                 # pick images to add to the active theme
nerdium theme wallpaper folder              # open the folder of your added backgrounds
```

Your added backgrounds live in `%USERPROFILE%\.config\nerdium\backgrounds\<theme>`, so updating or
reinstalling the theme keeps them.

## Shortcut docks

Extra docks for the apps, files and folders you want close at hand, off by default
(**Appearance → Shortcut Docks**, or `shortcuts.enabled`). There is one to start with, on the right
edge; **Add a Dock** makes another on a free edge, and each dock has its own page for its edge, its
place along the edge, its icon size and whether it hides. So you can have one at the right, one at
the top, one in the top left corner, each with its own shortcuts. A dock waits out of sight at its
screen edge and slides out when the cursor touches that edge where the dock is: in the middle of
the edge, or at one of its corners. The glass is clearer and lighter than the main dock's.

- **The plus** at a dock's end adds apps or files to that dock: the file window opens on the
  Start menu's programs, and a shortcut picked there is added as the program it points to. A right
  click on the plus adds a folder.
- **Files and folders dropped on a dock** are added too; a file dragged to the edge brings the
  dock out.
- **A click** on a shortcut opens it, as File Explorer would.
- **The small cross** on the shortcut under the cursor removes it from the dock (the file stays).

With several screens a dock shows on those where its edge is an outer edge of the desktop, so that
moving the cursor from one screen to the next does not bring it out. The docks never take room
from windows. The list is `shortcuts.docks` in `nerdium.json`, each dock with its `items` in the
order shown.

## Cyberspace background

An optional live background in the style of a film's "cyberspace", off by default
(**Appearance → Cyberspace Background**, or `cyberspace.enabled`). The desktop of the primary
screen becomes a dark city built from your folders; other screens keep their background.

- **The city is one folder**, at first your home folder (`cyberspace.root` for another).
- **Each folder in it is a tower** with its name at the top; a folder that holds more is taller.
- **What a folder holds is on its tower** as lit drawers: its own folders first, in white, then
  its files. A folder with few files and many folders is still a full tower.
- **Each file is a lit drawer** on its folder's tower, coloured by kind (documents, pictures,
  music, video, code, archives, programs) and brighter the more recently it changed. The files
  of the city's own folder are on the wider tower in the middle. The names on the drawers appear
  when you are near a tower.

On the desktop the camera drifts through the city by itself. The desktop icons are in front of a
background and take the mouse, so to steer you enter **flight mode**: Win+Alt+C
(`cyberspace.hotkey`), **Enter Cyberspace** in the menu, or `nerdiumctl call nerdium cyberspace`. The
city then comes to the front and has the keyboard and the mouse:

| Input | Does |
| --- | --- |
| W A S D, or the arrow keys | fly forwards, back and sideways (the left and right arrows turn) |
| Space, C | up, down |
| Shift | faster |
| move the mouse | look around; the crosshair in the middle is what points, and a click acts on what it is on. With `cyberspace.mouseLook` off (**Mouse Looks Around Without a Click**) the cursor points and a drag looks around |
| mouse wheel | forwards and back |
| click a tower | fly to it; a second click or a double click goes into that folder, which becomes the city |
| fly into a tower | go into that folder |
| Enter | go into the folder of the tower you chose or point at (pointing at one of its files counts), else of the tower you are beside; a chosen white folder drawer is gone into instead |
| Backspace, Home | the folder above; the folder it started in |
| click a drawer | pull it out and show the file's name, size and date; a second click, a double click or O opens it with its program; the flight stays open behind the program, and a click on it carries on. On the middle tower, the folder you are in, Enter opens the chosen file too |
| Esc | back to the desktop (so does going to another window) |

It is kept light: at most `cyberspace.fps` frames a second (30), and nothing is drawn while a
window covers the screen, the session is locked, the display is off, a fullscreen app runs, or
the PC is on battery (`cyberspace.pauseOnBattery`). Only names, sizes and dates are read, never
what is in a file, and nothing is sent anywhere. A folder shows at most 64 towers and 200 drawers
a tower (a `+N` after a tower's name counts the files left out); hidden and system files and names
that start with a dot are left out. Needs Direct3D 11. File names are readable on your desktop
while it is on.

## Icon packs

| Pack | Look |
| --- | --- |
| `fluent` | Windows 11 icons (Segoe Fluent Icons), the default |
| `classic` | Windows 10 icons (Segoe MDL2 Assets) |
| `nerd` | Linux and Omarchy style (JetBrainsMono Nerd Font) |
| `text` | no icons, words only |

A pack is one JSON file; make your own from [iconpacks/README.md](../../iconpacks/README.md).

## The monitor

CPU history and every core, memory and swap, disks, network up and down, and the processes (click
a column heading to sort by it), btop style. It samples only while it is open.

## For shell authors

The Nerdium shell is the `nerdium` folder in the config home (`Nerdium.Shell {}` in `shell.qml`). It
is replaced on every update, so build your own bar in `shell.qml` instead of editing it; you can
still use its pieces (`Nerdium.Menu`, `Nerdium.Monitor`, `Nerdium.Carousel`) in your own shell.
