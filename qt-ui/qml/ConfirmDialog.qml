import QtQuick
import QtQuick.Layouts

Rectangle {
    id: dlg
    visible: false
    color: Theme.scrim

    property string title: ""
    property string message: ""
    property string confirmLabel: Theme.t("qt.confirm.ok", "确认")
    property bool danger: true
    property var onConfirmed: null

    function ask(t, msg, btnLabel, isDanger, callback) {
        title = t || Theme.t("qt.confirm.title", "确认操作"); message = msg || ""; confirmLabel = btnLabel || Theme.t("qt.confirm.ok", "确认")
        danger = isDanger !== undefined ? isDanger : true; onConfirmed = callback || null; visible = true; forceActiveFocus()
    }
    function dismiss() { visible = false; onConfirmed = null }

    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true }; onClicked: dlg.dismiss() }

    Rectangle {
        anchors.centerIn: parent; width: Math.min(parent.width - Theme.dp(48), Theme.dp(420)); implicitHeight: bodyCol.implicitHeight + Theme.dp(36)
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            id: bodyCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(18); spacing: Theme.dp(12)
            Text { text: dlg.title; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold; Layout.fillWidth: true }
            Text { text: dlg.message; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; lineHeight: 1.35; Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: Theme.dp(4); spacing: Theme.dp(8)
                Item { Layout.fillWidth: true }
                UiBtn { label: Theme.t("bulk.cancel", "取消"); btnHeight: 30; hPad: 10; onClicked: dlg.dismiss() }
                UiBtn {
                    label: dlg.confirmLabel; btnHeight: 30; hPad: 11; danger: dlg.danger; accent: !dlg.danger
                    onClicked: { var cb = dlg.onConfirmed; dlg.dismiss(); if (cb) cb() }
                }
            }
        }
    }
}
