pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

// The active theme's surface material: what the bar and the floating dock are made of when a theme
// wants more than a flat colour. A theme ships it as nerdium\material.json beside its colors.toml
// (Omarchy ignores the folder, so the same theme still works there):
//
//     {
//         "style": "prism",
//         "body":    ["#5c3d0e", "#2b1a05"],           // the glass, top to bottom
//         "bodyAlpha": 0.78,
//         "sheen":   ["#fff3c8", "#ffcf6a"],           // the light along the top edge
//         "facets":  ["#fff6d8", "#ffd77a", "#f5b942"], // the cut shards the light breaks into
//         "edge":    ["#fff1c4", "#ffcf6a", "#ff7ac0", "#9168f3", "#3fe0ff", "#ffcf6a"],
//         "rim": "#ffcf6a",
//         "shimmer": "hover",                          // the sweep of light: "hover" (when the cursor comes
//                                                      // onto the bar or the dock), "always" or "off"
//         "shimmerEvery": 9                            // with "always": seconds between sweeps
//     }
//
// "style": "aurora" is frosted ice with the northern lights drifting inside (AuroraGlass):
//
//     {
//         "style": "aurora",
//         "body":    ["#0d2035", "#061020"],           // the ice, top to bottom
//         "bodyAlpha": 0.82,
//         "aurora":  ["#3dffb0", "#2ee6d6", "#7a6bff", "#ff5fd2"], // the lights: hem, hem, crown, far veil
//         "frost": "#cfefff",                          // stars, the top sheen and the rim's top
//         "rim": "#8fe9ff",
//         "flow": "hover",                             // the veils drift: "hover" (only while the cursor
//                                                      // is on the bar or the dock), "always" or "off"
//         "flowSeconds": 30,                           // one drift across, the near veil
//         "shimmer": "hover"                           // the aurora flares when the cursor comes on
//     }
//
// Anything else (or no file) keeps the flat Theme.surface. The bar and the dock draw "prism" with
// PrismGlass and "aurora" with AuroraGlass. The user's Glass Motion setting (`motion`) overrides
// both "shimmer" and "flow" unless it is "theme".
QtObject {
    id: material

    required property string configHome
    // The user's choice (settings glass.motion): "theme", "always", "hover" or "off".
    property string motion: "theme"
    readonly property bool overridden: motion === "always" || motion === "hover" || motion === "off"

    property string theme: ""
    property var spec: ({})

    readonly property string style: spec.style === "prism" || spec.style === "aurora" ? spec.style : ""
    readonly property bool active: style !== ""
    readonly property var body: list(spec.body, ["#5c3d0e", "#2b1a05"])
    readonly property real bodyAlpha: num(spec.bodyAlpha, 0.78)
    readonly property var sheen: list(spec.sheen, ["#fff3c8", "#ffcf6a"])
    readonly property var facets: list(spec.facets, ["#fff6d8", "#ffd77a", "#f5b942"])
    readonly property var edge: list(spec.edge, ["#fff1c4", "#ffcf6a", "#ff7ac0", "#9168f3", "#3fe0ff", "#ffcf6a"])
    readonly property color rim: spec.rim || "#ffcf6a"
    readonly property var aurora: list(spec.aurora, ["#3dffb0", "#2ee6d6", "#7a6bff", "#ff5fd2"])
    readonly property color frost: spec.frost || "#cfefff"
    // When the aurora drifts: "always", "hover" or "off" (true and false mean "always" and "off").
    readonly property string flowMode: overridden ? motion : spec.flow === true || spec.flow === "always" ? "always" : spec.flow === false || spec.flow === "off" ? "off" : "hover"
    readonly property bool flow: flowMode !== "off"
    readonly property real flowSeconds: Math.max(6, num(spec.flowSeconds, 30))
    // true and "always" sweep on their own too; false and "off" never.
    readonly property string shimmerMode: overridden ? motion : spec.shimmer === false || spec.shimmer === "off" ? "off" : spec.shimmer === true || spec.shimmer === "always" ? "always" : "hover"
    readonly property bool shimmer: shimmerMode !== "off"
    readonly property real shimmerEvery: Math.max(3, num(spec.shimmerEvery, 9))

    function list(v, fallback) {
        return Array.isArray(v) && v.length > 0 ? v : fallback;
    }
    function num(v, fallback) {
        return typeof v === "number" ? v : fallback;
    }

    // themes\.current names the active theme; `nerdium theme set` rewrites it.
    property FileView current: FileView {
        path: material.configHome + "/themes/.current"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: material.theme = text().trim()
        onLoadFailed: material.theme = ""
    }

    property FileView file: FileView {
        path: material.theme !== "" ? material.configHome + "/themes/" + material.theme + "/nerdium/material.json" : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                material.spec = parsed && typeof parsed === "object" ? parsed : {};
            } catch (e) {
                material.spec = {};
            }
        }
        onLoadFailed: material.spec = {}
    }
    onThemeChanged: if (theme === "")
        spec = {}
}
