import QtQuick
import QtQuick.Layouts

Rectangle {
    id: banner
    property string message: ""
    property string kind: "info"

    visible: opacity > 0.01
    opacity: 0
    height: Theme.dp(36)
    width: Math.min(Theme.dp(520), toastRow.implicitWidth + Theme.dp(26))
    radius: Theme.radius
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: kind === "error" ? Theme.expiryRed
                : (kind === "success" ? Theme.activeGreen : Theme.borderHover)

    Behavior on opacity { NumberAnimation { duration: Theme.animMs(110); easing.type: Easing.OutCubic } }

    Rectangle {
        z: -1; anchors.fill: parent
        anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
        anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
        radius: banner.radius; color: Theme.shadowDeep
    }

    RowLayout {
        id: toastRow
        anchors.centerIn: parent
        spacing: Theme.dp(8)

        Rectangle {
            implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(20); radius: Theme.dp(6)
            Layout.alignment: Qt.AlignVCenter
            color: banner.kind === "error" ? Theme.redBg
                 : (banner.kind === "success" ? Theme.greenBg : Theme.focusBlueSoft)
            LucideIcon {
                anchors.centerIn: parent
                name: banner.kind === "error" ? "alert-triangle"
                    : (banner.kind === "success" ? "check-circle" : "info")
                size: Theme.dp(12)
                color: banner.kind === "error" ? Theme.expiryRed
                     : (banner.kind === "success" ? Theme.activeGreen : Theme.focusBlue)
            }
        }

        Text {
            id: msgTxt
            Layout.alignment: Qt.AlignVCenter
            text: banner.message
            color: Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(12)
            font.weight: Font.Medium
            elide: Text.ElideRight
            Layout.maximumWidth: Theme.dp(420)
        }

        Rectangle {
            implicitWidth: Theme.dp(18); implicitHeight: Theme.dp(18); radius: Theme.dp(4)
            Layout.alignment: Qt.AlignVCenter
            color: dismissMa.containsMouse ? Theme.e2 : "transparent"
            LucideIcon { anchors.centerIn: parent; name: "x"; size: Theme.dp(10); strokeWidth: 2.0; color: Theme.textTertiary }
            MouseArea { id: dismissMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { hideTimer.stop(); banner.opacity = 0 } }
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
