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
    implicitHeight: visible ? (barFlow.implicitHeight + Theme.dp(14)) : 0
    color: Theme.sidebarBg

    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }

    Flow {
        id: barFlow
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); anchors.topMargin: Theme.dp(7)
        spacing: Theme.dp(6)

        Text { height: Theme.dp(26); verticalAlignment: Text.AlignVCenter; text: bar.isSnapshot ? Theme.t("side.snapshots", "快照") : Theme.t("side.collections", "分组"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
        Text {
            visible: !bar.renaming; height: Theme.dp(26); width: Math.min(implicitWidth, Theme.dp(200)); elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
            text: bar.targetName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold
        }

        Rectangle {
            visible: bar.renaming; width: Theme.dp(160); height: Theme.dp(26)
            radius: Theme.radiusSm; color: Theme.surfaceRaised; border.width: Theme.hairline(); border.color: Theme.focusBlue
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

        Item {
            height: Theme.dp(26); width: cntPill.width
            Rectangle {
                id: cntPill; anchors.verticalCenter: parent.verticalCenter
                height: Theme.dp(19); width: cntTxt.implicitWidth + Theme.dp(10); radius: Theme.radiusXs; color: Theme.e2
                Text { id: cntTxt; anchors.centerIn: parent; text: Theme.t("qt.bar.families", "{count} 字族", { count: Backend.filteredFamilies }); color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
            }
        }

        UiBtn {
            label: bar.isSnapshot ? Theme.t("snap.applySwitch", "切换到此快照") : Theme.t("coll.applySwitch", "切换到此分组"); btnHeight: 26; hPad: 9; primary: true; enabledBtn: !Backend.busy
            onClicked: bar.isSnapshot ? Backend.applySnapshot(bar.targetName, false) : Backend.applyCollection(bar.targetName, false)
        }
        UiBtn {
            label: Theme.t("snap.applyMerge", "合并到当前启用"); btnHeight: 26; hPad: 7; enabledBtn: !Backend.busy
            onClicked: bar.isSnapshot ? Backend.applySnapshot(bar.targetName, true) : Backend.applyCollection(bar.targetName, true)
        }
        UiBtn { visible: bar.isSnapshot; label: "+ " + Theme.t("snap.addActive", "加入当前启用的字体"); btnHeight: 26; hPad: 7; onClicked: Backend.addActiveToSnapshot(bar.targetName) }
        UiBtn { visible: bar.isSnapshot; label: Theme.t("qt.bar.removeMissing", "清理缺失"); btnHeight: 26; hPad: 7; hintText: Theme.t("hint.removeMissing", "把本机已经找不到文件的记录从快照里去掉（不删字体文件本身）"); onClicked: Backend.removeMissingFromSnapshot(bar.targetName) }

        UiBtn { label: Theme.t("menu.rename", "重命名"); btnHeight: 26; hPad: 7; onClicked: { renameField.text = bar.targetName; bar.renaming = true; renameField.forceActiveFocus(); renameField.selectAll() } }
        UiBtn { visible: bar.isCollection; label: Theme.t("qt.bar.saveAsSnap", "存为快照"); btnHeight: 26; hPad: 7; onClicked: Backend.createSnapshotFromCollection(bar.targetName, bar.targetName) }
        UiBtn {
            visible: bar.isCollection; label: Theme.t("qt.bar.exportList", "导出清单"); btnHeight: 26; hPad: 7
            onClicked: {
                var dst = WinHelper.pickSaveFile(bar.hostWindow, Theme.t("menu.exportListTitle", "导出字体清单（仅元数据）"), bar.targetName + "-fonts.md", "Markdown (*.md)", "*.md")
                if (dst) Backend.exportFontListMd(Backend.filteredFamilyNames(), bar.targetName, dst)
            }
        }
        UiBtn {
            visible: bar.isSnapshot; label: Theme.t("menu.exportSnapshot", "导出"); btnHeight: 26; hPad: 7
            onClicked: {
                var dst = WinHelper.pickSaveFile(bar.hostWindow, Theme.t("menu.exportSnapshotTitle", "导出快照“{name}”", { name: bar.targetName }), "FontManager_" + bar.targetName + ".S-FontManager", "FontManager Snapshot (*.S-FontManager)", "*.S-FontManager")
                if (dst) Backend.exportSnapshotFile(bar.targetName, dst)
            }
        }
        UiBtn {
            visible: bar.isSnapshot; label: Theme.t("confirmDestructive.clear", "清除"); btnHeight: 26; hPad: 7
            onClicked: { var n = bar.targetName; bar.requestConfirm(Theme.t("confirmDestructive.snapshotTitle", "清除快照「{name}」内的所有字体？", { name: n }), Theme.t("hint.clearSnapshot", "清空快照里的所有字体记录（字体本身不删）"), Theme.t("confirmDestructive.clear", "清除"), function() { Backend.clearSnapshot(n) }) }
        }
        UiBtn {
            label: bar.isSnapshot ? Theme.t("menu.deleteSnapshot", "删除快照") : Theme.t("menu.deleteCollection", "删除分组"); btnHeight: 26; hPad: 7; danger: true
            onClicked: {
                var n = bar.targetName, isSnap = bar.isSnapshot
                bar.requestConfirm(
                    isSnap ? Theme.t("confirmDestructive.snapshotDeleteTitle", "删除快照“{name}”？", { name: n }) : Theme.t("confirmDestructive.collectionTitle", "删除分组「{name}」？", { name: n }),
                    isSnap ? Theme.t("hint.deleteSnapshot", "删除这个快照——字体本身仍留在字体库里") : Theme.t("hint.collDelete", "删除这个分组——字体本身还留在字体库里"),
                    isSnap ? Theme.t("menu.deleteSnapshot", "删除快照") : Theme.t("confirmDestructive.delete", "删除分组"),
                    function() { if (isSnap) Backend.deleteSnapshot(n); else Backend.deleteCollection(n); Backend.navMode = "all" }
                )
            }
        }
    }
}
