import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar
    property var hostWindow: null
    readonly property bool isCollection: Backend.navMode.indexOf("collection:") === 0
    readonly property bool isSnapshot: Backend.navMode.indexOf("snapshot:") === 0
    readonly property string targetName: isCollection ? Backend.navMode.slice(11) : (isSnapshot ? Backend.navMode.slice(9) : "")
    property bool renaming: false

    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    visible: isCollection || isSnapshot
    implicitHeight: visible ? Theme.dp(40) : 0
    color: Theme.sidebarBg

    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }

    RowLayout {
        anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(6)

        Text { text: bar.isSnapshot ? "快照" : "分组"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
        Text { visible: !bar.renaming; text: bar.targetName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold }

        Rectangle {
            visible: bar.renaming; implicitWidth: Theme.dp(160); implicitHeight: Theme.ctlSmH; Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.accent
            TextInput {
                id: renameField; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                onAccepted: {
                    var next = text.trim()
                    if (next && next !== bar.targetName) {
                        if (bar.isCollection) Backend.renameCollection(bar.targetName, next)
                        else if (bar.isSnapshot) Backend.renameSnapshot(bar.targetName, next)
                    }
                    bar.renaming = false
                }
                Keys.onEscapePressed: bar.renaming = false
            }
        }

        Rectangle {
            implicitHeight: Theme.dp(18); implicitWidth: cntTxt.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4); color: Theme.e2
            Text { id: cntTxt; anchors.centerIn: parent; text: Backend.filteredFamilies + " 字族"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
        }

        UiBtn {
            label: bar.isSnapshot ? "切换到此快照" : "切换到此分组"; btnHeight: 26; hPad: 7; enabledBtn: !Backend.busy
            onClicked: bar.isSnapshot ? Backend.applySnapshot(bar.targetName, false) : Backend.applyCollection(bar.targetName, false)
        }
        UiBtn {
            label: "合并启用"; btnHeight: 26; hPad: 7; enabledBtn: !Backend.busy
            onClicked: bar.isSnapshot ? Backend.applySnapshot(bar.targetName, true) : Backend.applyCollection(bar.targetName, true)
        }
        UiBtn { visible: bar.isSnapshot; label: "+ 补入当前启用"; btnHeight: 26; hPad: 7; onClicked: Backend.addActiveToSnapshot(bar.targetName) }
        UiBtn { visible: bar.isSnapshot; label: "清理缺失"; btnHeight: 26; hPad: 7; onClicked: Backend.removeMissingFromSnapshot(bar.targetName) }

        Item { Layout.fillWidth: true }

        UiBtn { label: "重命名"; btnHeight: 26; hPad: 7; onClicked: { renameField.text = bar.targetName; bar.renaming = true; renameField.forceActiveFocus(); renameField.selectAll() } }
        UiBtn { visible: bar.isCollection; label: "存为快照"; btnHeight: 26; hPad: 7; onClicked: Backend.createSnapshotFromCollection(bar.targetName, bar.targetName) }
        UiBtn {
            visible: bar.isCollection; label: "导出清单"; btnHeight: 26; hPad: 7
            onClicked: {
                var dst = WinHelper.pickSaveFile(bar.hostWindow, "导出字体清单 (Markdown)", bar.targetName + "-fonts.md", "Markdown (*.md)", "*.md")
                if (dst) Backend.exportFontListMd(Backend.filteredFamilyNames(), bar.targetName, dst)
            }
        }
        UiBtn {
            visible: bar.isSnapshot; label: "导出快照"; btnHeight: 26; hPad: 7
            onClicked: {
                var dst = WinHelper.pickSaveFile(bar.hostWindow, "导出快照", "FontManager_" + bar.targetName + ".S-FontManager", "FontManager Snapshot (*.S-FontManager)", "*.S-FontManager")
                if (dst) Backend.exportSnapshotFile(bar.targetName, dst)
            }
        }
        UiBtn {
            visible: bar.isSnapshot; label: "清空"; btnHeight: 26; hPad: 7
            onClicked: { var n = bar.targetName; bar.requestConfirm("清空快照", "确定清空快照「" + n + "」中的所有字体记录吗？", "清空快照", function() { Backend.clearSnapshot(n) }) }
        }
        UiBtn {
            label: bar.isSnapshot ? "删除快照" : "删除分组"; btnHeight: 26; hPad: 7; danger: true
            onClicked: {
                var n = bar.targetName, isSnap = bar.isSnapshot
                bar.requestConfirm(isSnap ? "删除快照" : "删除分组", "确定删除" + (isSnap ? "快照" : "分组") + "「" + n + "」吗？字体文件本身不会被删除。", "确认删除", function() {
                    if (isSnap) Backend.deleteSnapshot(n); else Backend.deleteCollection(n); Backend.navMode = "all"
                })
            }
        }
    }
}
