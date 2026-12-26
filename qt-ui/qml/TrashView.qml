import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    ColumnLayout {
        anchors.fill: parent; anchors.margins: Theme.dp(16); spacing: Theme.dp(12)

        RowLayout {
            Layout.fillWidth: true; spacing: Theme.dp(8)
            Text { text: Theme.t("side.trash", "回收站"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold }
            Rectangle {
                implicitHeight: Theme.dp(20); implicitWidth: trCnt.implicitWidth + Theme.dp(10); radius: Theme.radiusXs; color: Theme.e2
                Text { id: trCnt; anchors.centerIn: parent; text: String(Backend.trashList.length); color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); font.weight: Font.Medium }
            }
            Item { Layout.fillWidth: true }
            UiBtn {
                visible: Backend.trashList.length > 0; iconName: "trash-2"; label: Theme.t("trash.empty", "清空回收站"); btnHeight: 30; danger: true
                onClicked: root.requestConfirm(
                    Theme.t("confirmDestructive.trashEmptyTitle", "清空回收站？"),
                    Theme.t("confirmDestructive.trashEmptyBody", "这会永久删除回收站里的 {count} 个项目，删除后无法恢复。", { count: Backend.trashList.length }),
                    Theme.t("trash.empty", "清空回收站"),
                    function() { Backend.emptyTrash() }
                )
            }
        }

        ListView {
            visible: Backend.trashList.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: Theme.dp(6); model: Backend.trashList
            ScrollBar.vertical: UiScrollBar {}
            delegate: Rectangle {
                id: trRow
                width: ListView.view.width - Theme.dp(8); height: Theme.dp(58); radius: Theme.radiusSm
                color: trHover.hovered ? Theme.cardHover : Theme.cardBg
                border.width: Theme.hairline(); border.color: trHover.hovered ? Theme.borderHover : Theme.border
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                HoverHandler { id: trHover }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12); spacing: Theme.dp(10)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(2)
                        Text { text: modelData.family || Theme.t("copyright.unknown", "未知"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { text: modelData.originalPath; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                    UiBtn { label: Theme.t("trash.restore", "恢复"); btnHeight: 26; hPad: 9; customFg: Theme.activeGreen; accent: true; onClicked: Backend.restoreTrashEntry(modelData.id) }
                    UiBtn {
                        label: Theme.t("trash.deletePermanently", "永久删除"); btnHeight: 26; hPad: 9; danger: true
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

    UiEmptyState {
        visible: Backend.trashList.length === 0
        anchors.fill: parent; iconName: "trash-2"
        title: Theme.t("trash.emptyTitle", "回收站是空的")
        subtitle: Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。")
    }
}
