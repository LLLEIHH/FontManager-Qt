import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar
    property var hostWindow: null
    readonly property bool isCollection: Backend.navMode.indexOf("collection:") === 0
    readonly property bool isSnapshot: Backend.navMode.indexOf("snapshot:") === 0
    readonly property string targetName: isCollection
        ? Backend.navMode.slice(11)
        : (isSnapshot ? Backend.navMode.slice(9) : "")

    property bool renaming: false

    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    visible: isCollection || isSnapshot
    implicitHeight: visible ? Theme.dp(40) : 0
    color: Theme.sidebarBg

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    component BarBtn: Rectangle {
        property string label: ""
        property bool danger: false
        property bool enabledBtn: true
        signal clicked()

        implicitHeight: Theme.ctlSmH
        implicitWidth: bTxt.implicitWidth + Theme.dp(14)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        color: danger
            ? (bMa.containsMouse ? Theme.redBg : Theme.e1)
            : (bMa.containsMouse ? Theme.e3 : Theme.e1)
        border.width: Theme.hairline()
        border.color: danger ? Theme.expiryRed : (bMa.containsMouse ? Theme.borderHover : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        Text {
            id: bTxt
            anchors.centerIn: parent
            text: parent.label
            color: parent.danger ? Theme.expiryRed : Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(11)
        }
        MouseArea {
            id: bMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        spacing: Theme.dp(6)

        Text {
            text: bar.isSnapshot ? "快照" : "分组"
            color: Theme.textTertiary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(10)
        }

        // Title or inline rename field
        Text {
            visible: !bar.renaming
            text: bar.targetName
            color: Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(13)
            font.weight: Font.DemiBold
        }

        Rectangle {
            visible: bar.renaming
            implicitWidth: Theme.dp(160)
            implicitHeight: Theme.ctlSmH
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.accent
            TextInput {
                id: renameField
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(6)
                anchors.rightMargin: Theme.dp(6)
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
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
            implicitHeight: Theme.dp(18)
            implicitWidth: cntTxt.implicitWidth + Theme.dp(10)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.dp(4)
            color: Theme.e2
            Text {
                id: cntTxt
                anchors.centerIn: parent
                text: Backend.filteredFamilies + " 字族"
                color: Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
            }
        }

        // Switch / Merge
        BarBtn {
            label: bar.isSnapshot ? "切换到此快照" : "切换到此分组"
            enabledBtn: !Backend.busy
            onClicked: {
                if (bar.isSnapshot) Backend.applySnapshot(bar.targetName, false)
                else Backend.applyCollection(bar.targetName, false)
            }
        }
        BarBtn {
            label: "合并启用"
            enabledBtn: !Backend.busy
            onClicked: {
                if (bar.isSnapshot) Backend.applySnapshot(bar.targetName, true)
                else Backend.applyCollection(bar.targetName, true)
            }
        }

        // Snapshot-only actions
        BarBtn {
            visible: bar.isSnapshot
            label: "+ 补入当前启用"
            onClicked: Backend.addActiveToSnapshot(bar.targetName)
        }
        BarBtn {
            visible: bar.isSnapshot
            label: "清理缺失"
            onClicked: Backend.removeMissingFromSnapshot(bar.targetName)
        }

        Item { Layout.fillWidth: true }

        // Rename
        BarBtn {
            label: "重命名"
            onClicked: {
                renameField.text = bar.targetName
                bar.renaming = true
                renameField.forceActiveFocus()
                renameField.selectAll()
            }
        }

        // Collection-only: Create Snapshot / Export MD List
        BarBtn {
            visible: bar.isCollection
            label: "存为快照"
            onClicked: Backend.createSnapshotFromCollection(bar.targetName, bar.targetName)
        }
        BarBtn {
            visible: bar.isCollection
            label: "导出清单"
            onClicked: {
                var dst = WinHelper.pickSaveFile(
                    bar.hostWindow,
                    "导出字体清单 (Markdown)",
                    bar.targetName + "-fonts.md",
                    "Markdown (*.md)",
                    "*.md")
                if (dst) Backend.exportFontListMd(Backend.filteredFamilyNames(), bar.targetName, dst)
            }
        }

        // Snapshot-only: Export .S-FontManager / Clear
        BarBtn {
            visible: bar.isSnapshot
            label: "导出快照"
            onClicked: {
                var dst = WinHelper.pickSaveFile(
                    bar.hostWindow,
                    "导出快照",
                    "FontManager_" + bar.targetName + ".S-FontManager",
                    "FontManager Snapshot (*.S-FontManager)",
                    "*.S-FontManager")
                if (dst) Backend.exportSnapshotFile(bar.targetName, dst)
            }
        }
        BarBtn {
            visible: bar.isSnapshot
            label: "清空"
            onClicked: {
                var name = bar.targetName
                bar.requestConfirm("清空快照", "确定清空快照「" + name + "」中的所有字体记录吗？", "清空快照", function() {
                    Backend.clearSnapshot(name)
                })
            }
        }

        BarBtn {
            label: bar.isSnapshot ? "删除快照" : "删除分组"
            danger: true
            onClicked: {
                var name = bar.targetName
                var isSnap = bar.isSnapshot
                bar.requestConfirm(
                    isSnap ? "删除快照" : "删除分组",
                    "确定删除" + (isSnap ? "快照" : "分组") + "「" + name + "」吗？字体文件本身不会被删除。",
                    "确认删除",
                    function() {
                        if (isSnap) Backend.deleteSnapshot(name)
                        else Backend.deleteCollection(name)
                        Backend.navMode = "all"
                    })
            }
        }
    }
}
