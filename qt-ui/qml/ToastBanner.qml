import QtQuick
import QtQuick.Layouts

Rectangle {
    id: banner
    property string message: ""
    property string kind: "info"
    property bool showing: false

    visible: showing || opacity > 0.01
    opacity: showing ? 1.0 : 0.0
    height: Theme.dp(36)
    width: Math.min(Theme.dp(520), toastRow.implicitWidth + Theme.dp(26))
    radius: Theme.radius
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: kind === "error" ? Theme.redBorder
                : (kind === "success" ? Theme.greenBorder : Theme.borderHover)

    transform: Translate {
        y: banner.showing ? 0 : -Theme.dp(8)
        Behavior on y { NumberAnimation { duration: banner.showing ? Theme.motionBase : Theme.motionExit; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: banner.showing ? Theme.motionBase : Theme.motionExit; easing.type: Easing.OutCubic } }

    Rectangle {
        visible: Theme.dark
        anchors.top: parent.top; anchors.topMargin: Theme.hairline()
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: banner.radius; anchors.rightMargin: banner.radius
        height: Theme.hairline(); color: Theme.edgeHighlightStrong
    }
    Rectangle {
        visible: !Theme.dark
        z: -1; anchors.fill: parent
        anchors.topMargin: Theme.dp(3); anchors.bottomMargin: -Theme.dp(5)
        anchors.leftMargin: Theme.dp(2); anchors.rightMargin: Theme.dp(2)
        radius: banner.radius; color: Theme.shadowSoft
    }
    Rectangle {
        visible: !Theme.dark
        z: -1; anchors.fill: parent
        anchors.topMargin: Theme.dp(1); anchors.bottomMargin: -Theme.dp(3)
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
            MouseArea { id: dismissMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { hideTimer.stop(); banner.showing = false } }
        }
    }

    Timer {
        id: hideTimer
        interval: 2800
        onTriggered: banner.showing = false
    }

    function show(msg, k) {
        message = msg
        kind = k || "info"
        showing = true
        hideTimer.restart()
    }
}
