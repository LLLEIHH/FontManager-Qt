import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    visible: opacity > 0.01
    opacity: Backend.selectionCount > 0 ? 1.0 : 0.0
    width: barRow.implicitWidth + Theme.dp(28)
    height: Theme.dp(46)
    radius: Theme.radiusLg
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: Theme.borderHover
    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    property var hostWindow: null
    property bool tagPromptOpen: false
    property bool colPromptOpen: false
    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    component InlinePrompt: Rectangle {
        id: ip
        property string placeholder: ""
        signal submitted(string v)
        function focusIn() { ipIn.forceActiveFocus() }
        implicitWidth: Theme.dp(120); implicitHeight: Theme.ctlSmH; Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.accent
        TextInput {
            id: ipIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
            onAccepted: { var v = text.trim(); if (v) { ip.submitted(v); text = "" } }
            Text { visible: !ipIn.text; anchors.verticalCenter: parent.verticalCenter; text: ip.placeholder; color: Theme.textTertiary; font: ipIn.font }
        }
    }

    RowLayout {
        id: barRow
        anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(8)

        Text { text: "已选中 " + Backend.selectionCount + " 个字族"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
        UiBtn { label: "批量启用"; btnHeight: 26; hPad: 8; customFg: Theme.activeGreen; accent: true; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(true) }
        UiBtn { label: "临时启用"; btnHeight: 26; hPad: 7; customFg: Theme.blueAccent; enabledBtn: !Backend.busy; onClicked: Backend.activateSelectedSession() }
        UiBtn { label: "批量停用"; btnHeight: 26; hPad: 8; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(false) }

        InlinePrompt { id: bulkTagPrompt; visible: bar.tagPromptOpen; placeholder: "输入标签回车..."; onSubmitted: function(v) { Backend.addTagToSelected(v); bar.tagPromptOpen = false } }
        UiBtn { label: "+ 标签"; btnHeight: 26; hPad: 7; active: bar.tagPromptOpen; onClicked: { bar.tagPromptOpen = !bar.tagPromptOpen; bar.colPromptOpen = false; if (bar.tagPromptOpen) bulkTagPrompt.focusIn() } }

        InlinePrompt { id: bulkColPrompt; visible: bar.colPromptOpen; placeholder: "分组名回车..."; onSubmitted: function(v) { Backend.addSelectedToCollection(v); bar.colPromptOpen = false } }
        UiBtn { label: "+ 分组"; btnHeight: 26; hPad: 7; active: bar.colPromptOpen; onClicked: { bar.colPromptOpen = !bar.colPromptOpen; bar.tagPromptOpen = false; if (bar.colPromptOpen) bulkColPrompt.focusIn() } }

        UiBtn { label: "加入对比"; btnHeight: 26; hPad: 7; onClicked: Backend.addSelectedToCompare() }
        UiBtn {
            label: "导出文件"; btnHeight: 26; hPad: 7
            onClicked: { var dir = WinHelper.pickDirectory(bar.hostWindow, "选择批量导出目标文件夹"); if (dir) Backend.exportFamiliesToDir(Backend.selectedFamilies, dir) }
        }
        UiBtn {
            label: "移入回收站"; btnHeight: 26; hPad: 7; danger: true; enabledBtn: !Backend.busy
            onClicked: bar.requestConfirm("批量移入回收站", "确定将已选中的 " + Backend.selectionCount + " 个字族移入回收站吗？（系统字体将自动跳过）", "移入回收站", function() { Backend.trashSelected() })
        }
        Text {
            text: "取消"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
            MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(4); cursorShape: Qt.PointingHandCursor; onClicked: Backend.clearSelection() }
        }
    }
}
