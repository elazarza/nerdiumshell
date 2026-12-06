// Your bar: one bar on the bottom edge of every screen, standing in for the Windows taskbar.
// The look (colours, fonts, wallpaper) comes from the active theme: `nerdows theme set <name>`
// rewrites theme.qml and never touches this file.
import waku
import waku.widgets
import "widgets"

ShellRoot {
    Panel {
        edge: Panel.Bottom
        thickness: 40
        // Reserve the strip, so maximised windows stop above the bar instead of under it.
        exclusive: true
        backdrop: Backdrop.Blur
        content: PanelLayout {
            start: [
                StartButton {},
                // qmllint disable required
                Workspaces { hideEmpty: true },
                // qmllint enable required
                Taskbar {
                    iconSize: 18
                    grouping: true
                    tooltip: true
                    indicator: true
                    idleOpacity: 0.55
                    showOnlyVisible: true
                }
            ]
            center: [
                Clock { format: "ddd d MMM   HH:mm" }
            ]
            end: [
                Tray { iconSize: 16; unpinnedInPopup: true },
                Media {},
                // Its icons are drawn in JetBrainsMono Nerd Font ("waku-theme fonts").
                Wifi {},
                Bluetooth {},
                Volume {},
                Battery {},
                Cpu {},
                Memory {},
                Notifications {},
                ControlCenter {}
            ]
        }
    }
}
