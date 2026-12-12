import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    visible: opacity > 0.01
    opacity: Backend.selectionCount > 0 ? 1.0 : 0.0
    readonly property real maxW: parent ? Math.max(Theme.dp(260), parent.width - Theme.dp(32)) : Theme.dp(920)
    width: Math.min(maxW, Math.max(Theme.dp(200), barFlow.childrenRect.width) + Theme.dp(28))
    height: barFlow.implicitHeight + Theme.dp(16)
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
        width: Theme.dp(120); height: Theme.dp(26)
        radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.accent
        TextInput {
            id: ipIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
            onAccepted: { var v = text.trim(); if (v) { ip.submitted(v); text = "" } }
            Text { visible: !ipIn.text; anchors.verticalCenter: parent.verticalCenter; text: ip.placeholder; color: Theme.textTertiary; font: ipIn.font }
        }
    }

    Flow {
        id: barFlow
        x: Theme.dp(14); y: Theme.dp(8)
        width: bar.maxW - Theme.dp(28)
        spacing: Theme.dp(8)

        Text { height: Theme.dp(26); verticalAlignment: Text.AlignVCenter; text: Theme.t("sel.count", "已选 {count} 个", { count: Backend.selectionCount }); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
        UiBtn { label: Theme.t("qt.sel.activate", "批量启用"); btnHeight: 26; hPad: 8; customFg: Theme.activeGreen; accent: true; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(true) }
        UiBtn { label: Theme.t("qt.sel.session", "临时启用"); btnHeight: 26; hPad: 7; customFg: Theme.blueAccent; enabledBtn: !Backend.busy; onClicked: Backend.activateSelectedSession() }
        UiBtn { label: Theme.t("qt.sel.deactivate", "批量停用"); btnHeight: 26; hPad: 8; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(false) }

        InlinePrompt { id: bulkTagPrompt; visible: bar.tagPromptOpen; placeholder: Theme.t("bulk.placeholder", "标签名称…"); onSubmitted: function(v) { Backend.addTagToSelected(v); bar.tagPromptOpen = false } }
        UiBtn { label: Theme.t("qt.sel.addTag", "+ 标签"); btnHeight: 26; hPad: 7; active: bar.tagPromptOpen; onClicked: { bar.tagPromptOpen = !bar.tagPromptOpen; bar.colPromptOpen = false; if (bar.tagPromptOpen) bulkTagPrompt.focusIn() } }

        InlinePrompt { id: bulkColPrompt; visible: bar.colPromptOpen; placeholder: Theme.t("side.collectionPlaceholder", "分组名称…"); onSubmitted: function(v) { Backend.addSelectedToCollection(v); bar.colPromptOpen = false } }
        UiBtn { label: Theme.t("qt.sel.addCol", "+ 分组"); btnHeight: 26; hPad: 7; active: bar.colPromptOpen; onClicked: { bar.colPromptOpen = !bar.colPromptOpen; bar.tagPromptOpen = false; if (bar.colPromptOpen) bulkColPrompt.focusIn() } }

        UiBtn { label: Theme.t("qt.card.addCompare", "加入对比"); btnHeight: 26; hPad: 7; onClicked: Backend.addSelectedToCompare() }
        UiBtn {
            label: Theme.t("qt.sel.exportFiles", "导出文件"); btnHeight: 26; hPad: 7
            onClicked: { var dir = WinHelper.pickDirectory(bar.hostWindow, Theme.t("menu.exportFamiliesTitle", "导出 {count} 个字体家族 —— 选择一个文件夹", { count: Backend.selectionCount })); if (dir) Backend.exportFamiliesToDir(Backend.selectedFamilies, dir) }
        }
        UiBtn {
            label: Theme.t("menu.moveToTrash", "移到回收站"); btnHeight: 26; hPad: 7; danger: true; enabledBtn: !Backend.busy
            onClicked: bar.requestConfirm(Theme.t("trashConfirm.title", "将 {count} 个字族移到回收站？", { count: Backend.selectionCount }), Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。"), Theme.t("trashConfirm.confirm", "移到回收站"), function() { Backend.trashSelected() })
        }
        Text {
            height: Theme.dp(26); verticalAlignment: Text.AlignVCenter
            text: Theme.t("bulk.cancel", "取消"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
            MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(4); cursorShape: Qt.PointingHandCursor; onClicked: Backend.clearSelection() }
        }
    }
}
