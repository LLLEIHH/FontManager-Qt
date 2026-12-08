import QtQuick

Rectangle {
    id: banner
    property string message: ""
    property string kind: "info"

    visible: opacity > 0.01
    opacity: 0
    height: Theme.dp(34)
    width: Math.min(Theme.dp(480), msgTxt.implicitWidth + Theme.dp(28))
    radius: Theme.radiusSm
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: kind === "error" ? Theme.expiryRed
                : (kind === "success" ? Theme.activeGreen : Theme.borderHover)

    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Text {
        id: msgTxt
        anchors.centerIn: parent
        text: banner.message
        color: Theme.textPrimary
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(12)
        elide: Text.ElideRight
        width: Math.min(implicitWidth, Theme.dp(450))
    }

    Timer {
        id: hideTimer
        interval: 2800
        onTriggered: banner.opacity = 0
    }

    function show(msg, k) {
        message = msg
        kind = k || "info"
        opacity = 1
        hideTimer.restart()
    }
}
