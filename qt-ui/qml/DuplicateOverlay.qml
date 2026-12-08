import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: dupOverlay
    color: Theme.scrim

    signal closeRequested()

    property string activeTab: "library" // "library" | "system"
    property string kindFilter: "all"    // "all" | "exact" | "same_face"
    property var selectedMap: ({})
    property int selectedRev: 0

    function formatSize(bytes) {
        if (bytes >= 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(2) + " MB"
        if (bytes >= 1024) return Math.round(bytes / 1024) + " KB"
        return bytes + " B"
    }
    function isPathChecked(path) { var _r = selectedRev; return !!selectedMap[path] }
    function togglePath(path) {
        var next = Object.assign({}, selectedMap)
        if (next[path]) delete next[path]; else next[path] = true
        selectedMap = next; selectedRev += 1
    }
    function clearChecked() { selectedMap = ({}); selectedRev += 1 }
    function smartSelect(exactOnly) {
        var next = {}, groups = Backend.duplicateGroups
        for (var i = 0; i < groups.length; ++i) {
            if (exactOnly && groups[i].kind !== "exact") continue
            var items = groups[i].items || []
            for (var j = 0; j < items.length; ++j) if (!items[j].recommendedKeep) next[items[j].path] = true
        }
        selectedMap = next; selectedRev += 1
    }
    function selectedPathsList() {
        var _r = selectedRev, out = []
        for (var k in selectedMap) if (selectedMap[k]) out.push(k)
        return out
    }
    function selectedBytesTotal() {
        var _r = selectedRev, total = 0, groups = Backend.duplicateGroups
        for (var i = 0; i < groups.length; ++i) {
            var items = groups[i].items || []
            for (var j = 0; j < items.length; ++j) if (selectedMap[items[j].path]) total += items[j].fileSize
        }
        return total
    }
    function filteredGroups() {
        var all = Backend.duplicateGroups
        if (kindFilter === "all") return all
        return all.filter(function(g) { return g.kind === kindFilter })
    }

    Component.onCompleted: Backend.scanDuplicates()
    Connections {
        target: Backend
        function onDuplicatesChanged() {
            if (!Backend.duplicateScanning && dupOverlay.selectedPathsList().length === 0) dupOverlay.smartSelect(true)
        }
    }

    component Pill: Rectangle {
        id: pl
        property string text: ""
        property color fg: Theme.textPrimary
        property color bg: Theme.e2
        property bool bold: false
        implicitHeight: Theme.dp(16); implicitWidth: pTxt.implicitWidth + Theme.dp(8); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(3); color: bg
        Text { id: pTxt; anchors.centerIn: parent; text: pl.text; color: pl.fg; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: pl.bold ? Font.DemiBold : Font.Normal }
    }

    MouseArea { anchors.fill: parent; onClicked: dupOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(880))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(720))
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Theme.dp(20); spacing: Theme.dp(14)

            // Header bar
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(12)
                ColumnLayout {
                    spacing: Theme.dp(2); Layout.fillWidth: true
                    Text { text: "字体重复检测与清理"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold }
                    Text {
                        text: "精准识别逐字节相同的冗余副本与同名同字重字体，所有清理均安全移入回收站或归置目录，支持一键还原。"
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
                UiSeg {
                    value: dupOverlay.activeTab; segHeight: 30
                    options: [{ id: "library", label: "库内重复清理" }, { id: "system", label: "系统字体去重归置" }]
                    onPicked: function(k) { dupOverlay.activeTab = k }
                }
                UiBtn { iconName: "x"; btnHeight: 28; hPad: 0; iconSize: 13; onClicked: dupOverlay.closeRequested() }
            }

            // TAB 1: IN-LIBRARY DUPLICATE SCAN & CLEANUP
            ColumnLayout {
                visible: dupOverlay.activeTab === "library"; Layout.fillWidth: true; Layout.fillHeight: true; spacing: Theme.dp(10)

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(44); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12); spacing: Theme.dp(8)
                        Repeater {
                            model: [{ key: "all", txt: "全部" }, { key: "exact", txt: "逐字节相同" }, { key: "same_face", txt: "同名同字重" }]
                            delegate: UiBtn {
                                required property var modelData
                                label: modelData.txt; btnHeight: 26; hPad: 6; fontSize: 10; active: dupOverlay.kindFilter === modelData.key
                                onClicked: dupOverlay.kindFilter = modelData.key
                            }
                        }
                        Text {
                            text: Backend.duplicateScanning ? "正在哈希比对字库文件..."
                                : ("共 " + Backend.duplicateGroupCount + " 组重复 · " + Backend.duplicateExtraFiles + " 个冗余副本 · 可释放 " + Backend.duplicateReclaimableMb.toFixed(1) + " MB")
                            color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.fillWidth: true; elide: Text.ElideRight
                        }
                        UiBtn { label: "智能勾选完全重复"; btnHeight: 26; hPad: 6; fontSize: 10; accent: true; onClicked: dupOverlay.smartSelect(true) }
                        UiBtn { label: "全选冗余"; btnHeight: 26; hPad: 6; fontSize: 10; onClicked: dupOverlay.smartSelect(false) }
                        UiBtn {
                            label: "重新检测"; btnHeight: 26; hPad: 6; fontSize: 10; accent: true; enabledBtn: !Backend.duplicateScanning
                            onClicked: { dupOverlay.clearChecked(); Backend.scanDuplicates() }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    ListView {
                        id: dupListView
                        anchors.fill: parent; clip: true; spacing: Theme.dp(10)
                        model: dupOverlay.filteredGroups()
                        ScrollBar.vertical: UiScrollBar {}
                        delegate: Rectangle {
                            width: dupListView.width - Theme.dp(10); height: grpCol.implicitHeight + Theme.dp(20); radius: Theme.radiusSm; color: Theme.e1
                            border.width: Theme.hairline(); border.color: modelData.kind === "exact" ? Theme.borderHover : Theme.border
                            ColumnLayout {
                                id: grpCol; anchors.fill: parent; anchors.margins: Theme.dp(10); spacing: Theme.dp(8)
                                RowLayout {
                                    Layout.fillWidth: true; spacing: Theme.dp(8)
                                    Pill {
                                        implicitHeight: Theme.dp(18)
                                        text: modelData.kind === "exact" ? "逐字节完全相同" : "同名同字重"
                                        fg: modelData.kind === "exact" ? Theme.expiryRed : Theme.starAmber
                                        bg: modelData.kind === "exact" ? Theme.redBg : Theme.amberBg; bold: true
                                    }
                                    Text { text: modelData.title; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    Text { text: modelData.subtitle; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                                Repeater {
                                    model: modelData.items
                                    delegate: Rectangle {
                                        id: dupFileRow
                                        property bool checked: dupOverlay.isPathChecked(modelData.path)
                                        Layout.fillWidth: true; height: Theme.dp(42); radius: Theme.dp(5)
                                        color: checked ? Theme.redBg : (itemMa.containsMouse ? Theme.e2 : Theme.canvas)
                                        border.width: Theme.hairline(); border.color: checked ? Theme.expiryRed : Theme.border
                                        MouseArea { id: itemMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dupOverlay.togglePath(modelData.path) }
                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                                            Rectangle {
                                                implicitWidth: Theme.dp(16); implicitHeight: Theme.dp(16); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(3)
                                                color: dupFileRow.checked ? Theme.expiryRed : "transparent"; border.width: Theme.hairline(); border.color: dupFileRow.checked ? Theme.expiryRed : Theme.borderHover
                                                LucideIcon { visible: dupFileRow.checked; anchors.centerIn: parent; name: "check"; size: Theme.dp(11); strokeWidth: 2.4; color: "#ffffff" }
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(1)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    Text { text: modelData.fileName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium }
                                                    Pill { visible: modelData.recommendedKeep; text: "推荐保留"; fg: Theme.activeGreen; bg: Theme.greenBg; bold: true }
                                                    Pill { visible: modelData.active; text: "已启用"; fg: Theme.activeGreen; bg: Theme.e3 }
                                                    Text { text: modelData.inManaged ? "托管库" : "外部目录"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                                                }
                                                Text { text: modelData.path; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                            }
                                            Text { text: modelData.format.toUpperCase() + " · " + dupOverlay.formatSize(modelData.fileSize); color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                            UiBtn { label: "定位"; btnHeight: 22; hPad: 6; fontSize: 9; onClicked: WinHelper.revealFileInExplorer(modelData.path) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: !Backend.duplicateScanning && dupListView.count === 0; anchors.centerIn: parent; spacing: Theme.dp(6)
                        Text { Layout.alignment: Qt.AlignHCenter; text: "✓"; color: Theme.activeGreen; font.pixelSize: Theme.fs(26) }
                        Text { Layout.alignment: Qt.AlignHCenter; text: "字库非常整洁，未检测到重复字体文件"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                        Text { Layout.alignment: Qt.AlignHCenter; text: "如需清理与 Windows 系统自带字体重复的托管文件，可切换至「系统字体去重归置」标签页。"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; height: Theme.dp(46); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                        Text {
                            property var sel: dupOverlay.selectedPathsList()
                            text: sel.length > 0
                                ? ("已勾选 " + sel.length + " 个冗余文件 · 预计释放 " + dupOverlay.formatSize(dupOverlay.selectedBytesTotal()))
                                : "请勾选需要清理的冗余文件（清理后移入回收站，不会直接永久删除）"
                            color: sel.length > 0 ? Theme.textPrimary : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true
                        }
                        UiBtn { visible: dupOverlay.selectedPathsList().length > 0; label: "清空勾选"; btnHeight: 30; hPad: 8; onClicked: dupOverlay.clearChecked() }
                        Rectangle {
                            id: cleanBtn
                            property int cnt: dupOverlay.selectedPathsList().length
                            implicitHeight: Theme.ctlH; implicitWidth: cleanBtnTxt.implicitWidth + Theme.dp(20); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm
                            color: cnt > 0 ? Theme.expiryRed : Theme.e2; opacity: (cnt > 0 && !Backend.busy) ? 1.0 : 0.45
                            Text { id: cleanBtnTxt; anchors.centerIn: parent; text: "移入回收站 (" + cleanBtn.cnt + ")"; color: cleanBtn.cnt > 0 ? "#ffffff" : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
                            MouseArea {
                                anchors.fill: parent; enabled: cleanBtn.cnt > 0 && !Backend.busy; cursorShape: Qt.PointingHandCursor
                                onClicked: { var paths = dupOverlay.selectedPathsList(); dupOverlay.clearChecked(); Backend.trashDuplicatePaths(paths) }
                            }
                        }
                    }
                }
            }

            // TAB 2: SYSTEM FONT DEDUPE & RESTORE
            ColumnLayout {
                visible: dupOverlay.activeTab === "system"; Layout.fillWidth: true; Layout.fillHeight: true; spacing: Theme.dp(12)

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: sysExplainCol.implicitHeight + Theme.dp(24); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    ColumnLayout {
                        id: sysExplainCol; anchors.fill: parent; anchors.margins: Theme.dp(14); spacing: Theme.dp(8)
                        Text { text: "与 Windows 系统字体去重归置（严格三级防误伤）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold }
                        Text {
                            text: "• 仅当托管字体库中的文件与 C:\\Windows\\Fonts 中已安装字体满足「全部字面 PostScript 匹配 + 整包匹配 + 逐字节完全一致」三条规则时才会归置。\n• 同名但不同版本、子集或 TTC 含额外字族的文件会自动跳过保留。\n• 归置仅将文件保留目录结构挪入 <托管字库>/_重复字体/ 并写入 _归置记录.json，随时可一键原路还原。"
                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); lineHeight: 1.45; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        RowLayout {
                            Layout.topMargin: Theme.dp(4); spacing: Theme.dp(10)
                            UiBtn { label: Backend.systemDedupeBusy ? "执行中..." : "试算预览（不移动文件）"; btnHeight: 30; accent: true; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(true) }
                            Rectangle {
                                implicitHeight: Theme.ctlH; implicitWidth: execTxt.implicitWidth + Theme.dp(18); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: Theme.accent; opacity: Backend.systemDedupeBusy ? 0.5 : 1.0
                                Text { id: execTxt; anchors.centerIn: parent; text: "归置到 _重复字体/"; color: Theme.canvas; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
                                MouseArea { anchors.fill: parent; enabled: !Backend.systemDedupeBusy; cursorShape: Qt.PointingHandCursor; onClicked: Backend.runSystemDedupe(false) }
                            }
                            UiBtn { label: "一键原路还原"; btnHeight: 30; customFg: Theme.activeGreen; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.restoreSystemDeduped() }
                        }
                    }
                }

                Rectangle {
                    visible: !!(Backend.systemDedupeReport && Backend.systemDedupeReport.dest !== undefined)
                    Layout.fillWidth: true; implicitHeight: repCol.implicitHeight + Theme.dp(24); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderHover
                    ColumnLayout {
                        id: repCol; anchors.fill: parent; anchors.margins: Theme.dp(14); spacing: Theme.dp(8)
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: (Backend.systemDedupeReport.dryRun ? "试算结果：" : "归置完成：") + (Backend.systemDedupeReport.moved || 0) + " 个文件 · " + dupOverlay.formatSize(Backend.systemDedupeReport.bytes || 0)
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold; Layout.fillWidth: true
                            }
                            UiBtn { visible: !!Backend.systemDedupeReport.dest; label: "打开归置目录"; btnHeight: 26; hPad: 6; fontSize: 10; accent: true; onClicked: WinHelper.openPathInExplorer(Backend.systemDedupeReport.dest) }
                        }
                        Text {
                            text: "保留未动（版本内容不同）：" + (Backend.systemDedupeReport.skippedDifferent || 0) + " 个  ·  保留未动（部分字面或 TTC）：" + (Backend.systemDedupeReport.skippedPartial || 0) + " 个"
                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                        }
                        Text {
                            visible: !!(Backend.systemDedupeReport && Backend.systemDedupeReport.samples && Backend.systemDedupeReport.samples.length > 0)
                            text: "示例文件：" + (Backend.systemDedupeReport.samples ? Backend.systemDedupeReport.samples.join("、") : "")
                            color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text { text: "归置路径：" + (Backend.systemDedupeReport.dest || ""); color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
