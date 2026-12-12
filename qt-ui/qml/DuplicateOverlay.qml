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
    property int selectedCount: 0
    property real selectedBytes: 0
    property bool didAutoSelectOnce: false

    function formatSize(bytes) {
        if (bytes >= 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(2) + " MB"
        if (bytes >= 1024) return Math.round(bytes / 1024) + " KB"
        return bytes + " B"
    }
    function recomputeSelectedStats() {
        var cnt = 0, total = 0, groups = Backend.duplicateGroups || []
        for (var i = 0; i < groups.length; ++i) {
            var items = groups[i].items || []
            for (var j = 0; j < items.length; ++j) {
                if (selectedMap[items[j].path]) {
                    cnt += 1
                    total += Number(items[j].fileSize || 0)
                }
            }
        }
        selectedCount = cnt
        selectedBytes = total
    }
    function isPathChecked(path) { var _r = selectedRev; return !!selectedMap[path] }
    function togglePath(path) {
        var next = Object.assign({}, selectedMap)
        if (next[path]) delete next[path]; else next[path] = true
        selectedMap = next; selectedRev += 1; recomputeSelectedStats()
    }
    function clearChecked() { selectedMap = ({}); selectedCount = 0; selectedBytes = 0; selectedRev += 1 }
    function smartSelect(exactOnly) {
        var next = {}, cnt = 0, total = 0, groups = Backend.duplicateGroups || []
        for (var i = 0; i < groups.length; ++i) {
            if (exactOnly && groups[i].kind !== "exact") continue
            var items = groups[i].items || []
            for (var j = 0; j < items.length; ++j) {
                if (!items[j].recommendedKeep && !next[items[j].path]) {
                    next[items[j].path] = true
                    cnt += 1
                    total += Number(items[j].fileSize || 0)
                }
            }
        }
        selectedMap = next; selectedCount = cnt; selectedBytes = total; selectedRev += 1
    }
    function selectedPathsList() {
        var out = []
        for (var k in selectedMap) if (selectedMap[k]) out.push(k)
        return out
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
            if (!Backend.duplicateScanning && dupOverlay.activeTab === "library" && !dupOverlay.didAutoSelectOnce && Backend.duplicateGroups.length > 0) {
                dupOverlay.didAutoSelectOnce = true
                dupOverlay.smartSelect(true)
            } else {
                dupOverlay.recomputeSelectedStats()
            }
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

    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true }; onClicked: dupOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(880))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(720))
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Theme.dp(20); spacing: Theme.dp(14)

            // Header bar
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(12)
                ColumnLayout {
                    spacing: Theme.dp(2); Layout.fillWidth: true
                    Text { text: Theme.t("qt.dup.title", "字体重复检测与清理"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold }
                    Text {
                        text: Theme.t("qt.dup.subtitle", "精准识别逐字节相同的冗余副本与同名同字重字体，所有清理均安全移入回收站或归置目录，支持一键还原。")
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
                UiSeg {
                    value: dupOverlay.activeTab; segHeight: 30
                    options: {
                        var _r = Theme.localeRev
                        return [
                            { id: "library", label: Theme.t("qt.dup.tabLib", "库内重复清理") },
                            { id: "system", label: Theme.t("qt.dup.tabSys", "系统字体去重归置") }
                        ]
                    }
                    onPicked: function(k) { dupOverlay.activeTab = k }
                }
                UiBtn { iconName: "x"; btnHeight: 28; hPad: 0; iconSize: 13; onClicked: dupOverlay.closeRequested() }
            }

            // TAB 1: IN-LIBRARY DUPLICATE SCAN & CLEANUP
            ColumnLayout {
                visible: dupOverlay.activeTab === "library"; Layout.fillWidth: true; Layout.fillHeight: true; spacing: Theme.dp(10)

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: dupBarFlow.implicitHeight + Theme.dp(18); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    Flow {
                        id: dupBarFlow
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12); anchors.topMargin: Theme.dp(9)
                        spacing: Theme.dp(8)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { key: "all", txt: Theme.t("qt.settings.onlineAll", "全部") },
                                    { key: "exact", txt: Theme.t("qt.dup.exact", "逐字节相同") },
                                    { key: "same_face", txt: Theme.t("qt.dup.sameFace", "同名同字重") }
                                ]
                            }
                            delegate: UiBtn {
                                required property var modelData
                                label: modelData.txt; btnHeight: 26; hPad: 6; fontSize: 10; active: dupOverlay.kindFilter === modelData.key
                                onClicked: dupOverlay.kindFilter = modelData.key
                            }
                        }
                        Text {
                            height: Theme.dp(26); verticalAlignment: Text.AlignVCenter
                            width: Math.min(implicitWidth, Math.max(Theme.dp(180), dupBarFlow.width - Theme.dp(16)))
                            text: Backend.duplicateScanning ? Theme.t("qt.dup.scanning", "正在哈希比对字库文件...")
                                : Theme.t("qt.dup.summary", "共 {groups} 组重复 · {extra} 个冗余副本 · 可释放 {mb} MB", { groups: Backend.duplicateGroupCount, extra: Backend.duplicateExtraFiles, mb: Backend.duplicateReclaimableMb.toFixed(1) })
                            color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideRight
                        }
                        UiBtn { label: Theme.t("qt.dup.smartSelect", "智能勾选完全重复"); btnHeight: 26; hPad: 6; fontSize: 10; accent: true; onClicked: dupOverlay.smartSelect(true) }
                        UiBtn { label: Theme.t("qt.dup.selectAllExtra", "全选冗余"); btnHeight: 26; hPad: 6; fontSize: 10; onClicked: dupOverlay.smartSelect(false) }
                        UiBtn {
                            label: Theme.t("qt.dup.rescan", "重新检测"); btnHeight: 26; hPad: 6; fontSize: 10; accent: true; enabledBtn: !Backend.duplicateScanning
                            onClicked: { dupOverlay.didAutoSelectOnce = false; dupOverlay.clearChecked(); Backend.scanDuplicates() }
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
                                        text: modelData.kind === "exact" ? Theme.t("qt.dup.exact", "逐字节相同") : Theme.t("qt.dup.sameFace", "同名同字重")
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
                                                    Pill { visible: modelData.recommendedKeep; text: Theme.t("qt.dup.keep", "推荐保留"); fg: Theme.activeGreen; bg: Theme.greenBg; bold: true }
                                                    Pill { visible: modelData.active; text: Theme.t("detail.active", "已启用"); fg: Theme.activeGreen; bg: Theme.e3 }
                                                    Text { text: modelData.inManaged ? Theme.t("detail.sourceManaged", "已托管") : Theme.t("detail.sourceUser", "用户"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                                                }
                                                Text { text: modelData.path; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                            }
                                            Text { text: modelData.format.toUpperCase() + " · " + dupOverlay.formatSize(modelData.fileSize); color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                            UiBtn { label: Theme.t("qt.detail.reveal", "定位文件"); btnHeight: 22; hPad: 6; fontSize: 9; onClicked: WinHelper.openPathInExplorer(modelData.path) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: !Backend.duplicateScanning && dupListView.count === 0; anchors.centerIn: parent; width: Math.min(parent.width - Theme.dp(48), Theme.dp(520)); spacing: Theme.dp(6)
                        Text { Layout.alignment: Qt.AlignHCenter; text: "✓"; color: Theme.activeGreen; font.pixelSize: Theme.fs(26) }
                        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: Theme.t("qt.dup.cleanTitle", "字库非常整洁，未检测到重复字体文件"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: Theme.t("settings.dedupeSub", "系统里已经装好的字体，字体库又收了一份时，列表里会出现两个同名字族、样式数也会翻倍。"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; height: Theme.dp(46); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                        Text {
                            text: dupOverlay.selectedCount > 0
                                ? Theme.t("qt.dup.selectedSummary", "已勾选 {count} 个冗余文件 · 预计释放 {size}", { count: dupOverlay.selectedCount, size: dupOverlay.formatSize(dupOverlay.selectedBytes) })
                                : Theme.t("qt.dup.emptySelHint", "请勾选需要清理的冗余文件（清理后移入回收站，不会直接永久删除）")
                            color: dupOverlay.selectedCount > 0 ? Theme.textPrimary : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        UiBtn { visible: dupOverlay.selectedCount > 0; label: Theme.t("qt.dup.clearChecked", "清空勾选"); btnHeight: 30; hPad: 8; onClicked: dupOverlay.clearChecked() }
                        Rectangle {
                            id: cleanBtn
                            property int cnt: dupOverlay.selectedCount
                            implicitHeight: Theme.ctlH; implicitWidth: cleanBtnTxt.implicitWidth + Theme.dp(20); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm
                            color: cnt > 0 ? Theme.expiryRed : Theme.e2; opacity: (cnt > 0 && !Backend.busy) ? 1.0 : 0.45
                            Text { id: cleanBtnTxt; anchors.centerIn: parent; text: Theme.t("menu.moveToTrash", "移到回收站") + " (" + cleanBtn.cnt + ")"; color: cleanBtn.cnt > 0 ? "#ffffff" : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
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
                        Text { text: Theme.t("settings.dedupe", "与系统重复的字体"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold }
                        Text {
                            text: Theme.t("settings.dedupeRule", "判定标准：文件里每个字重系统都有、且与系统那份逐字节完全相同，才会被挪走；同名但版本不同的会保留。") + "\n" + Theme.t("settings.dedupeWhy", "归置只挪位置、不删文件：移到「_重复字体」目录后不再扫描和显示，需要时去那个目录就能拿回来。")
                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); lineHeight: 1.45; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Flow {
                            Layout.fillWidth: true; Layout.topMargin: Theme.dp(4); spacing: Theme.dp(10)
                            UiBtn { label: Backend.systemDedupeBusy ? Theme.t("online.loadingDetail", "加载中…") : Theme.t("settings.dedupePreview", "预览"); btnHeight: 30; accent: true; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(true) }
                            Rectangle {
                                width: execTxt.implicitWidth + Theme.dp(18); height: Theme.dp(30); radius: Theme.radiusSm; color: Theme.accent; opacity: Backend.systemDedupeBusy ? 0.5 : 1.0
                                Text { id: execTxt; anchors.centerIn: parent; text: Theme.t("settings.dedupeRun", "立即归置"); color: Theme.canvas; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
                                MouseArea { anchors.fill: parent; enabled: !Backend.systemDedupeBusy; cursorShape: Qt.PointingHandCursor; onClicked: Backend.runSystemDedupe(false) }
                            }
                            UiBtn { label: Theme.t("settings.dedupeRestore", "还原归置"); btnHeight: 30; customFg: Theme.activeGreen; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.restoreSystemDeduped() }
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
                                text: (Backend.systemDedupeReport.dryRun
                                    ? Theme.t("settings.dedupePreviewResult", "会归置 {count} 个文件", { count: Backend.systemDedupeReport.moved || 0 })
                                    : Theme.t("settings.dedupeDone", "已归置 {count} 个重复字体", { count: Backend.systemDedupeReport.moved || 0 }))
                                    + " · " + dupOverlay.formatSize(Backend.systemDedupeReport.bytes || 0)
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold; Layout.fillWidth: true
                            }
                            UiBtn { visible: !!Backend.systemDedupeReport.dest; label: Theme.t("qt.update.btnOpenFolder", "打开所在目录"); btnHeight: 26; hPad: 6; fontSize: 10; accent: true; onClicked: WinHelper.openPathInExplorer(Backend.systemDedupeReport.dest) }
                        }
                        Text {
                            text: Theme.t("settings.dedupeSkippedSub", "另有 {count} 个同名副本内容不同（可能是另一个版本），已保留未动。", { count: (Backend.systemDedupeReport.skippedDifferent || 0) + (Backend.systemDedupeReport.skippedPartial || 0) })
                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text {
                            visible: !!(Backend.systemDedupeReport && Backend.systemDedupeReport.samples && Backend.systemDedupeReport.samples.length > 0)
                            text: Backend.systemDedupeReport.samples ? Backend.systemDedupeReport.samples.join(" · ") : ""
                            color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text { text: Backend.systemDedupeReport.dest || ""; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
