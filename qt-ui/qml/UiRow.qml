import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Standard setting row with optional icon, info tooltip, flash highlight, and right-aligned control slot.
Rectangle {
    id: row
    property string title: ""
    property string desc: ""
    property string hint: ""
    property string iconName: ""
    property bool flashed: false
    property bool showDivider: false
    default property alias control: slot.data

    Layout.fillWidth: true
    implicitHeight: Math.max(Theme.dp(42), inner.implicitHeight + Theme.dp(16))
    radius: Theme.radiusSm
    color: flashed ? Theme.focusBlueSoft : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.motionMedium; easing.type: Easing.OutCubic } }

    Rectangle {
        visible: row.showDivider
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: Theme.hairline(); color: Theme.border
    }

    RowLayout {
        id: inner
        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
        spacing: Theme.dp(14)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(2)
            RowLayout {
                spacing: Theme.dp(6)
                LucideIcon {
                    visible: row.iconName.length > 0
                    name: row.iconName; size: Theme.dp(13); strokeWidth: 1.6
                    color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    text: row.title; color: Theme.textPrimary
                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(12.5); font.weight: Font.Medium
                    Layout.alignment: Qt.AlignVCenter
                }
                Item {
                    visible: row.hint.length > 0
                    implicitWidth: Theme.dp(16); implicitHeight: Theme.dp(16)
                    Layout.alignment: Qt.AlignVCenter
                    LucideIcon {
                        anchors.centerIn: parent; name: "info"; size: Theme.dp(12); strokeWidth: 1.7
                        color: hMa.containsMouse ? Theme.textSecondary : Theme.textTertiary
                        opacity: hMa.containsMouse ? 1.0 : 0.55
                    }
                    MouseArea { id: hMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.WhatsThisCursor }
                    ToolTip {
                        visible: hMa.containsMouse && row.hint.length > 0
                        delay: 260; timeout: 12000; padding: Theme.dp(8)
                        contentItem: Text {
                            text: row.hint; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                            wrapMode: Text.Wrap; width: Math.min(implicitWidth, Theme.dp(280)); lineHeight: 1.45
                        }
                        background: Rectangle { radius: Theme.radiusSm; color: Theme.surfaceRaised; border.width: Theme.hairline(); border.color: Theme.borderHover }
                    }
                }
            }
            Text {
                visible: row.desc.length > 0
                text: row.desc; color: Theme.textTertiary
                font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.35
            }
        }

        RowLayout {
            id: slot
            spacing: Theme.dp(6)
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
