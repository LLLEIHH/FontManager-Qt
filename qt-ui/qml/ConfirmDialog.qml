import QtQuick
import QtQuick.Layouts

Rectangle {
    id: dlg
    visible: false
    color: Theme.scrim

    property string title: ""
    property string message: ""
    property string confirmLabel: "确认"
    property bool danger: true
    property var onConfirmed: null

    function ask(t, msg, btnLabel, isDanger, callback) {
        title = t || "确认操作"
        message = msg || ""
        confirmLabel = btnLabel || "确认"
        danger = isDanger !== undefined ? isDanger : true
        onConfirmed = callback || null
        visible = true
    }

    function dismiss() {
        visible = false
        onConfirmed = null
    }

    MouseArea {
        anchors.fill: parent
        onClicked: dlg.dismiss()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(420))
        implicitHeight: bodyCol.implicitHeight + Theme.dp(36)
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: bodyCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.dp(18)
            spacing: Theme.dp(12)

            Text {
                text: dlg.title
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(14)
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            Text {
                text: dlg.message
                color: Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                wrapMode: Text.Wrap
                lineHeight: 1.35
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.dp(4)
                spacing: Theme.dp(8)

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitHeight: Theme.ctlH
                    implicitWidth: cancelTxt.implicitWidth + Theme.dp(20)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: cancelMa.containsMouse ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    Text {
                        id: cancelTxt
                        anchors.centerIn: parent
                        text: "取消"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: cancelMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.dismiss()
                    }
                }

                Rectangle {
                    implicitHeight: Theme.ctlH
                    implicitWidth: okTxt.implicitWidth + Theme.dp(22)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: dlg.danger
                        ? (okMa.containsMouse ? Theme.expiryRed : Theme.redBg)
                        : (okMa.containsMouse ? Theme.e4 : Theme.e3)
                    border.width: Theme.hairline()
                    border.color: dlg.danger ? Theme.expiryRed : Theme.borderHover

                    Text {
                        id: okTxt
                        anchors.centerIn: parent
                        text: dlg.confirmLabel
                        color: dlg.danger
                            ? (okMa.containsMouse ? "#ffffff" : Theme.expiryRed)
                            : Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: okMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var cb = dlg.onConfirmed
                            dlg.dismiss()
                            if (cb) cb()
                        }
                    }
                }
            }
        }
    }
}
