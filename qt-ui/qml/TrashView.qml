import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    ColumnLayout {
        anchors.fill: parent; anchors.margins: Theme.dp(16); spacing: Theme.dp(12)

        RowLayout {
            Layout.fillWidth: true
            Text { text: Theme.t("side.trash", "回收站") + " (" + Backend.trashList.length + ")"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold; Layout.fillWidth: true }
            UiBtn {
                visible: Backend.trashList.length > 0; label: Theme.t("trash.empty", "清空回收站"); btnHeight: 30; danger: true
                onClicked: root.requestConfirm(
                    Theme.t("confirmDestructive.trashEmptyTitle", "清空回收站？"),
                    Theme.t("confirmDestructive.trashEmptyBody", "这会永久删除回收站里的 {count} 个项目，删除后无法恢复。", { count: Backend.trashList.length }),
                    Theme.t("trash.empty", "清空回收站"),
                    function() { Backend.emptyTrash() }
                )
            }
        }

        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: Theme.dp(6); model: Backend.trashList
            ScrollBar.vertical: UiScrollBar {}
            delegate: Rectangle {
                width: ListView.view.width - Theme.dp(8); height: Theme.dp(56); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12); spacing: Theme.dp(10)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(2)
                        Text { text: modelData.family || Theme.t("copyright.unknown", "未知"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { text: modelData.originalPath; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                    UiBtn { label: Theme.t("trash.restore", "恢复"); btnHeight: 26; hPad: 8; customFg: Theme.activeGreen; accent: true; onClicked: Backend.restoreTrashEntry(modelData.id) }
                    UiBtn {
                        label: Theme.t("trash.deletePermanently", "永久删除"); btnHeight: 26; hPad: 8; danger: true
                        onClicked: {
                            var entryId = modelData.id
                            var famLabel = modelData.family || Theme.t("copyright.unknown", "未知")
                            root.requestConfirm(
                                Theme.t("confirmDestructive.trashEntryTitle", "永久删除“{name}”？", { name: famLabel }),
                                Theme.t("confirmDestructive.trashEntryBody", "这会从回收站永久删除该字体文件，删除后无法恢复。"),
                                Theme.t("trash.deletePermanently", "永久删除"),
                                function() { Backend.deleteTrashEntry(entryId) }
                            )
                        }
                    }
                }
            }
        }
    }

    Text { visible: Backend.trashList.length === 0; anchors.centerIn: parent; text: Theme.t("trash.emptyTitle", "回收站是空的"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14) }
}
