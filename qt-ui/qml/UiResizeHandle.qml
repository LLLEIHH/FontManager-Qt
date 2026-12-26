import QtQuick
import QtQuick.Controls

// Shared draggable panel-edge resize handle (used by Sidebar right edge & DetailPanel left edge).
// Uses scene coordinates to avoid self-shifting feedback jitter; double-click resets to `defaultDp`.
Item {
    id: handle
    property var targetPanel: null
    property var hostWindow: null
    property bool leftEdge: true // true = dragging left widens (DetailPanel); false = dragging right widens (Sidebar)
    property int minDp: 280
    property int maxDp: 680
    property int defaultDp: 348
    property real maxWinRatio: 0.62
    property string tipText: ""
    signal resizeStarted()
    signal resizeChanged(int widthDp)
    signal resizeCommitted(int widthDp)

    readonly property bool hot: rMa.containsMouse || rMa.pressed

    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.left: leftEdge ? parent.left : undefined
    anchors.right: leftEdge ? undefined : parent.right
    width: Theme.dp(leftEdge ? 10 : 8)
    z: 20

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: handle.leftEdge ? parent.left : undefined
        anchors.right: handle.leftEdge ? undefined : parent.right
        width: Theme.hairline()
        color: handle.hot ? Theme.focusBlue : Theme.border
    }
    Rectangle {
        anchors.fill: parent
        opacity: rMa.pressed ? 0.24 : (rMa.containsMouse ? 0.14 : 0.0)
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: handle.leftEdge ? Theme.focusBlue : "transparent" }
            GradientStop { position: 1.0; color: handle.leftEdge ? "transparent" : Theme.focusBlue }
        }
    }
    LucideIcon {
        anchors.centerIn: parent
        name: "grip-vertical"
        size: Theme.dp(handle.leftEdge ? 12 : 11)
        strokeWidth: 1.5
        color: rMa.pressed ? Theme.textPrimary : Theme.textTertiary
        opacity: handle.hot ? 0.95 : 0.0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: rMa
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SizeHorCursor
        property real startSceneX: 0
        property real startWidthDp: handle.defaultDp
        property int lastWidthDp: handle.defaultDp
        onPressed: function(mouse) {
            var sc = Math.max(0.5, Theme.uiScale)
            startSceneX = mapToItem(null, mouse.x, 0).x
            startWidthDp = handle.targetPanel ? (handle.targetPanel.width / sc) : handle.defaultDp
            lastWidthDp = Math.round(startWidthDp)
            handle.resizeStarted()
        }
        onPositionChanged: function(mouse) {
            if (!pressed) return
            var sc = Math.max(0.5, Theme.uiScale)
            var curX = mapToItem(null, mouse.x, 0).x
            var deltaPx = handle.leftEdge ? (startSceneX - curX) : (curX - startSceneX)
            var limDp = handle.hostWindow
                ? Math.min(handle.maxDp, Math.round((handle.hostWindow.width * handle.maxWinRatio) / sc))
                : handle.maxDp
            var nextDp = Math.max(handle.minDp, Math.min(limDp, Math.round(startWidthDp + deltaPx / sc)))
            if (nextDp !== lastWidthDp) { lastWidthDp = nextDp; handle.resizeChanged(nextDp) }
        }
        onReleased: handle.resizeCommitted(lastWidthDp)
        onCanceled: handle.resizeCommitted(lastWidthDp)
        onDoubleClicked: {
            lastWidthDp = handle.defaultDp
            handle.resizeChanged(handle.defaultDp)
            handle.resizeCommitted(handle.defaultDp)
        }
    }
    ToolTip.visible: rMa.containsMouse && !rMa.pressed && handle.tipText.length > 0
    ToolTip.delay: 500
    ToolTip.text: handle.tipText
}
