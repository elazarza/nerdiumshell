# NerdiumShell Prismatic Cut

The dark PNG wordmark and color PNG icon preserve the artwork shown in the Prismatic Cut concept. The SVGs are vector redraws of that artwork. The light wordmark uses darker lettering for contrast.

- Wordmarks are provided as SVG and transparent PNG for dark and light backgrounds.
- The color icon is provided as SVG and a 256 px transparent PNG.
- The grayscale bar icon is provided as SVG and transparent PNG at 16, 24, 32, and 256 px.
- The included TrueType font contains the Prismatic Cut silhouette at U+E001.

## QML

Place the font next to the component.

```qml
import QtQuick

Item {
    FontLoader {
        id: prismatic
        source: "NerdiumShellPrismaticCut.ttf"
    }

    Text {
        font.family: prismatic.name
        font.pixelSize: 16
        text: "\uE001"
        color: "#CDD5E3"
    }
}
```
