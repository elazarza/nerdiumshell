import QtQuick
import Quickshell.Io

// The active icon pack: <Nerdium home>\iconpacks\<pack>.json, a font and one glyph per name
// (cpu, volume, theme, ...). An empty glyph means "no icon"; the Text pack has only those.
QtObject {
    id: root

    required property string home
    property string pack: "fluent"

    property string font: "Segoe Fluent Icons"
    property string title: ""
    property var glyphs: ({})

    function g(name) {
        const v = root.glyphs[name];
        return v === undefined ? "" : v;
    }

    property FileView file: FileView {
        path: root.home !== "" ? root.home + "/iconpacks/" + root.pack + ".json" : ""
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.glyphs = d.glyphs;
                root.font = d.font !== "" ? d.font : "Segoe Fluent Icons";
                root.title = d.title;
            } catch (e) {
                console.warn("nerdium: icon pack", root.pack, "is not valid JSON:", e);
            }
        }
    }
}
