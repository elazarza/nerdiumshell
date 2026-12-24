pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import waku

// The colours of the Dynamic Glass dock, from the active theme's colors.toml, so that every
// theme has them: `body` tints the glass (background), `accent` is the rim and the first light
// (accent), `edge` the second light. A theme names no second light, so it is the palette's most
// vivid colour well away from the accent; the themes in `edges` have one picked by eye.
QtObject {
    id: palette

    required property string configHome
    // The active theme's name ("": none, then the shell's own colours).
    required property string theme

    property var colors: ({})
    readonly property color accent: colors.accent || Theme.accent
    readonly property color body: colors.background || Qt.alpha(Theme.surface, 1)
    readonly property color edge: edges[theme] || second()
    // For the frames of other programs' windows: the title bar's text, and the border of a window
    // that is not in front.
    readonly property color text: colors.foreground || Theme.text
    readonly property color line: colors.lighter_background || Qt.tint(body, Qt.alpha(text, 0.14))
    // On a light body, marks are dark.
    readonly property color mark: 0.299 * body.r + 0.587 * body.g + 0.114 * body.b > 0.55 ? "#1b2430" : "#ffffff"

    readonly property var edges: ({
            "aurora-veil": "#c25cff",
            "aurum-prism": "#d957ff",
            "outpost": "#7fb8b0",
            "matrix": "#c9a45a",
            "rose-pine-moon": "#ea9a97",
            "obsidian-circuit": "#ff5a36",
            "abyssal-cartographer": "#3a8dff",
            "hermarchy": "#f1f1ec"
        })

    function second(): color {
        let best = Qt.hsva((Math.max(0, accent.hsvHue) + 0.45) % 1, Math.max(0.35, accent.hsvSaturation), 0.95, 1);
        let bestScore = 0.03;
        for (const name of ["magenta", "blue", "cyan", "red", "orange", "yellow", "green", "color5", "color4", "color6", "color1", "color3", "color2"]) {
            if (!colors[name])
                continue;
            const c = Qt.color(colors[name]);
            const apart = Math.abs(c.hsvHue - accent.hsvHue);
            // A grey accent has no hue: then only how vivid the colour is counts.
            const away = accent.hsvSaturation < 0.08 ? 0.3 : Math.min(apart, 1 - apart, 0.3);
            const score = c.hsvSaturation * c.hsvValue * away;
            if (score > bestScore) {
                bestScore = score;
                best = c;
            }
        }
        return best;
    }

    property FileView file: FileView {
        path: palette.theme !== "" ? palette.configHome + "/themes/" + palette.theme + "/colors.toml" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const found = {};
            for (const line of text().split("\n")) {
                const m = /^\s*(\w+)\s*=\s*["'](#[0-9a-fA-F]{6})["']/.exec(line);
                if (m)
                    found[m[1]] = m[2];
            }
            palette.colors = found;
        }
        onLoadFailed: palette.colors = {}
    }
    onThemeChanged: if (theme === "")
        colors = {}
}
