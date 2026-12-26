import QtQuick
import QtQuick.Layouts

Rectangle {
    id: dlg
    property bool openState: false
    visible: openState || opacity > 0.01
    opacity: openState ? 1.0 : 0.0
    color: Theme.scrim
    Behavior on opacity { NumberAnimation { duration: dlg.openState ? Theme.motionMedium : Theme.motionExit; easing.type: Easing.OutCubic } }

    property string title: ""
    property string message: ""
    property string confirmLabel: Theme.t("qt.confirm.ok", "确认")
    property bool danger: true
    property var onConfirmed: null

    function ask(t, msg, btnLabel, isDanger, callback) {
        title = t || Theme.t("qt.confirm.title", "确认操作"); message = msg || ""; confirmLabel = btnLabel || Theme.t("qt.confirm.ok", "确认")
        danger = isDanger !== undefined ? isDanger : true; onConfirmed = callback || null; openState = true; forceActiveFocus()
    }
    function dismiss() { openState = false; onConfirmed = null }

    MouseArea { anchors.fill: parent; enabled: dlg.openState; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true }; onClicked: dlg.dismiss() }

    Rectangle {
        id: dlgCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Theme.dp(18)
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(430)); implicitHeight: bodyCol.implicitHeight + Theme.dp(36)
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        scale: dlg.openState ? 1.0 : 0.96
        Behavior on scale { NumberAnimation { duration: dlg.openState ? Theme.motionMedium : Theme.motionExit; easing.type: Easing.OutCubic } }

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: dlgCard.radius; anchors.rightMargin: dlgCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(6); anchors.bottomMargin: -Theme.dp(10)
            anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
            radius: dlgCard.radius; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: dlgCard.radius; color: Theme.shadowDeep
        }

        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            id: bodyCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(18); spacing: Theme.dp(12)
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(10)
                Rectangle {
                    visible: dlg.danger
                    implicitWidth: Theme.dp(28); implicitHeight: Theme.dp(28); radius: Theme.radiusSm
                    color: Theme.redBg; border.width: Theme.hairline(); border.color: Theme.redBorder; Layout.alignment: Qt.AlignVCenter
                    LucideIcon { anchors.centerIn: parent; name: "alert-triangle"; size: Theme.dp(14); color: Theme.expiryRed }
                }
                Text { text: dlg.title; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                UiBtn { iconName: "x"; ghost: true; btnHeight: 24; hPad: 0; iconSize: 13; onClicked: dlg.dismiss() }
            }
            Text { text: dlg.message; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; lineHeight: 1.45; Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: Theme.dp(6); spacing: Theme.dp(8)
                Item { Layout.fillWidth: true }
                UiBtn { label: Theme.t("bulk.cancel", "取消"); btnHeight: 30; hPad: 12; onClicked: dlg.dismiss() }
                UiBtn {
                    label: dlg.confirmLabel; btnHeight: 30; hPad: 14; dangerSolid: dlg.danger; primary: !dlg.danger
                    onClicked: { var cb = dlg.onConfirmed; dlg.dismiss(); if (cb) cb() }
                }
            }
        }
    }
}
