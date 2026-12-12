import QtQuick

// Crisp vector icon renderer backed by C++ IconImageProvider (`image://lucide/...`).
// Avoids per-icon JS SVG string concatenation & unbounded Qt pixmap cache growth.
Item {
    id: ico

    property string name: ""
    property real size: Theme.dp(14)
    property color color: Theme.textSecondary
    property color cutoutColor: Theme.canvas
    property bool filled: false
    property real strokeWidth: 1.6

    implicitWidth: Math.round(size)
    implicitHeight: Math.round(size)

    function hex6(c) {
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        return r + g + b
    }

    function opaqueCutoutHex(fg, bg) {
        var a = fg.a
        if (a >= 0.999) return hex6(fg)
        var r = Math.round((fg.r * a + bg.r * (1.0 - a)) * 255).toString(16).padStart(2, "0")
        var g = Math.round((fg.g * a + bg.g * (1.0 - a)) * 255).toString(16).padStart(2, "0")
        var b = Math.round((fg.b * a + bg.b * (1.0 - a)) * 255).toString(16).padStart(2, "0")
        return r + g + b
    }

    Image {
        anchors.fill: parent
        opacity: ico.color.a
        smooth: true
        antialiasing: true
        mipmap: false
        asynchronous: false
        cache: false
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(
            Math.max(16, Math.round(ico.implicitWidth * Math.max(1.0, Theme.dpr))),
            Math.max(16, Math.round(ico.implicitHeight * Math.max(1.0, Theme.dpr))))
        source: ico.name
            ? ("image://lucide/" + ico.name
               + "/" + ico.hex6(ico.color)
               + "/" + (ico.name === "import-folder" ? ico.opaqueCutoutHex(ico.cutoutColor, Theme.canvas) : "0")
               + "/" + (ico.filled ? "1" : "0")
               + "/" + Math.round(ico.strokeWidth * 10))
            : ""
    }
}
