import QtQuick

Rectangle {
    id: banner
    property string message: ""
    property string kind: "info"

    visible: opacity > 0.01
    opacity: 0
    height: Theme.dp(36)
    width: Math.min(Theme.dp(500), toastRow.implicitWidth + Theme.dp(28))
    radius: Theme.radius
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: kind === "error" ? Theme.expiryRed
                : (kind === "success" ? Theme.activeGreen : Theme.borderHover)

    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Row {
        id: toastRow
        anchors.centerIn: parent
        spacing: Theme.dp(8)

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.dp(7)
            height: Theme.dp(7)
            radius: width / 2
            color: banner.kind === "error" ? Theme.expiryRed
                 : (banner.kind === "success" ? Theme.activeGreen : Theme.blueAccent)
        }

        Text {
            id: msgTxt
            anchors.verticalCenter: parent.verticalCenter
            text: banner.message
            color: Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(12)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, Theme.dp(440))
        }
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
