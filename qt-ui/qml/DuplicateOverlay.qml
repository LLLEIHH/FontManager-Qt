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

    function isPathChecked(path) {
        var _r = selectedRev
        return !!selectedMap[path]
    }

    function togglePath(path) {
        var next = Object.assign({}, selectedMap)
        if (next[path]) delete next[path]
        else next[path] = true
        selectedMap = next
        selectedRev += 1
    }

    function clearChecked() {
        selectedMap = ({})
        selectedRev += 1
    }

    function smartSelect(exactOnly) {
        var next = {}
        var groups = Backend.duplicateGroups
        for (var i = 0; i < groups.length; ++i) {
            var g = groups[i]
            if (exactOnly && g.kind !== "exact") continue
            var items = g.items || []
            for (var j = 0; j < items.length; ++j) {
                if (!items[j].recommendedKeep) {
                    next[items[j].path] = true
                }
            }
        }
        selectedMap = next
        selectedRev += 1
    }

    function selectedPathsList() {
        var _r = selectedRev
        var out = []
        for (var k in selectedMap) {
            if (selectedMap[k]) out.push(k)
        }
        return out
    }

    function selectedBytesTotal() {
        var _r = selectedRev
        var total = 0
        var groups = Backend.duplicateGroups
        for (var i = 0; i < groups.length; ++i) {
            var items = groups[i].items || []
            for (var j = 0; j < items.length; ++j) {
                if (selectedMap[items[j].path]) {
                    total += items[j].fileSize
                }
            }
        }
        return total
    }

    function filteredGroups() {
        var all = Backend.duplicateGroups
        if (kindFilter === "all") return all
        var out = []
        for (var i = 0; i < all.length; ++i) {
            if (all[i].kind === kindFilter) out.push(all[i])
        }
        return out
    }

    Component.onCompleted: {
        Backend.scanDuplicates()
    }

    Connections {
        target: Backend
        function onDuplicatesChanged() {
            // Auto-select exact byte duplicates on fresh scan when nothing is checked yet
            if (!Backend.duplicateScanning && dupOverlay.selectedPathsList().length === 0) {
                dupOverlay.smartSelect(true)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: dupOverlay.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(880))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(720))
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(20)
            spacing: Theme.dp(14)

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(12)

                ColumnLayout {
                    spacing: Theme.dp(2)
                    Layout.fillWidth: true
                    Text {
                        text: "字体重复检测与清理"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(16)
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: "精准识别逐字节相同的冗余副本与同名同字重字体，所有清理均安全移入回收站或归置目录，支持一键还原。"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Segmented Tab Switcher
                Rectangle {
                    implicitHeight: Theme.ctlH
                    implicitWidth: tabRow.implicitWidth + Theme.dp(6)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    RowLayout {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: Theme.dp(2)

                        Repeater {
                            model: ListModel {
                                ListElement { tabId: "library"; label: "库内重复清理" }
                                ListElement { tabId: "system"; label: "系统字体去重归置" }
                            }
                            delegate: Rectangle {
                                required property string tabId
                                required property string label
                                property bool active: dupOverlay.activeTab === tabId
                                implicitHeight: Theme.ctlH - Theme.dp(6)
                                implicitWidth: tabLbl.implicitWidth + Theme.dp(16)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.dp(4)
                                color: active ? Theme.e3 : "transparent"

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: tabLbl
                                    anchors.centerIn: parent
                                    text: parent.label
                                    color: parent.active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: parent.active ? Font.DemiBold : Font.Normal
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: dupOverlay.activeTab = parent.tabId
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    implicitWidth: Theme.dp(28)
                    implicitHeight: Theme.dp(28)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: closeDupMa.containsMouse ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    LucideIcon {
                        anchors.centerIn: parent
                        name: "x"
                        size: Theme.dp(13)
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        id: closeDupMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dupOverlay.closeRequested()
                    }
                }
            }

            // ─────────── TAB 1: IN-LIBRARY DUPLICATE SCAN & CLEANUP ───────────
            ColumnLayout {
                visible: dupOverlay.activeTab === "library"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Theme.dp(10)

                // Summary & Toolbar
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Theme.dp(44)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(12)
                        anchors.rightMargin: Theme.dp(12)
                        spacing: Theme.dp(8)

                        // Kind filter pills
                        Repeater {
                            model: ListModel {
                                ListElement { key: "all"; label: "全部" }
                                ListElement { key: "exact"; label: "逐字节相同" }
                                ListElement { key: "same_face"; label: "同名同字重" }
                            }
                            delegate: Rectangle {
                                required property string key
                                required property string label
                                property bool active: dupOverlay.kindFilter === key
                                implicitHeight: Theme.ctlSmH
                                implicitWidth: kLbl.implicitWidth + Theme.dp(12)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusSm
                                color: active ? Theme.e3 : "transparent"
                                border.width: Theme.hairline()
                                border.color: active ? Theme.borderHover : Theme.border

                                Text {
                                    id: kLbl
                                    anchors.centerIn: parent
                                    text: parent.label
                                    color: parent.active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: dupOverlay.kindFilter = parent.key
                                }
                            }
                        }

                        Text {
                            text: Backend.duplicateScanning
                                ? "正在哈希比对字库文件..."
                                : ("共 " + Backend.duplicateGroupCount + " 组重复 · "
                                   + Backend.duplicateExtraFiles + " 个冗余副本 · 可释放 "
                                   + Backend.duplicateReclaimableMb.toFixed(1) + " MB")
                            color: Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            implicitHeight: Theme.ctlSmH
                            implicitWidth: smartExactTxt.implicitWidth + Theme.dp(12)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: Theme.e2
                            border.width: Theme.hairline()
                            border.color: Theme.borderHover
                            Text {
                                id: smartExactTxt
                                anchors.centerIn: parent
                                text: "智能勾选完全重复"
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: dupOverlay.smartSelect(true)
                            }
                        }

                        Rectangle {
                            implicitHeight: Theme.ctlSmH
                            implicitWidth: smartAllTxt.implicitWidth + Theme.dp(12)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: Theme.e2
                            border.width: Theme.hairline()
                            border.color: Theme.border
                            Text {
                                id: smartAllTxt
                                anchors.centerIn: parent
                                text: "全选冗余"
                                color: Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: dupOverlay.smartSelect(false)
                            }
                        }

                        Rectangle {
                            implicitHeight: Theme.ctlSmH
                            implicitWidth: rescanDupTxt.implicitWidth + Theme.dp(12)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: Theme.e2
                            border.width: Theme.hairline()
                            border.color: Theme.borderHover
                            opacity: Backend.duplicateScanning ? 0.5 : 1.0
                            Text {
                                id: rescanDupTxt
                                anchors.centerIn: parent
                                text: "重新检测"
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !Backend.duplicateScanning
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dupOverlay.clearChecked()
                                    Backend.scanDuplicates()
                                }
                            }
                        }
                    }
                }

                // Duplicate Groups List
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: dupListView
                        anchors.fill: parent
                        clip: true
                        spacing: Theme.dp(10)
                        model: dupOverlay.filteredGroups()

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: Theme.dp(6)
                            contentItem: Rectangle {
                                radius: width / 2
                                color: Theme.borderHover
                            }
                        }

                        delegate: Rectangle {
                            id: grpCard
                            width: dupListView.width - Theme.dp(10)
                            height: grpCol.implicitHeight + Theme.dp(20)
                            radius: Theme.radiusSm
                            color: Theme.e1
                            border.width: Theme.hairline()
                            border.color: modelData.kind === "exact" ? Theme.borderHover : Theme.border

                            ColumnLayout {
                                id: grpCol
                                anchors.fill: parent
                                anchors.margins: Theme.dp(10)
                                spacing: Theme.dp(8)

                                // Group Header
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(8)

                                    Rectangle {
                                        implicitHeight: Theme.dp(18)
                                        implicitWidth: kindBadgeTxt.implicitWidth + Theme.dp(10)
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: Theme.dp(4)
                                        color: modelData.kind === "exact" ? Theme.redBg : Theme.amberBg
                                        Text {
                                            id: kindBadgeTxt
                                            anchors.centerIn: parent
                                            text: modelData.kind === "exact" ? "逐字节完全相同" : "同名同字重"
                                            color: modelData.kind === "exact" ? Theme.expiryRed : Theme.starAmber
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(9)
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Text {
                                        text: modelData.title
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: modelData.subtitle
                                        color: Theme.textTertiary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(10)
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }

                                // Group Files
                                Repeater {
                                    model: modelData.items
                                    delegate: Rectangle {
                                        property bool checked: dupOverlay.isPathChecked(modelData.path)
                                        Layout.fillWidth: true
                                        height: Theme.dp(42)
                                        radius: Theme.dp(5)
                                        color: checked ? Theme.redBg : (itemMa.containsMouse ? Theme.e2 : Theme.canvas)
                                        border.width: Theme.hairline()
                                        border.color: checked ? Theme.expiryRed : Theme.border

                                        MouseArea {
                                            id: itemMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dupOverlay.togglePath(modelData.path)
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.dp(10)
                                            anchors.rightMargin: Theme.dp(10)
                                            spacing: Theme.dp(8)

                                            // Checkbox
                                            Rectangle {
                                                implicitWidth: Theme.dp(16)
                                                implicitHeight: Theme.dp(16)
                                                Layout.alignment: Qt.AlignVCenter
                                                radius: Theme.dp(3)
                                                color: parent.parent.checked ? Theme.expiryRed : "transparent"
                                                border.width: Theme.hairline()
                                                border.color: parent.parent.checked ? Theme.expiryRed : Theme.borderHover
                                                LucideIcon {
                                                    visible: parent.parent.parent.checked
                                                    anchors.centerIn: parent
                                                    name: "check"
                                                    size: Theme.dp(11)
                                                    strokeWidth: 2.4
                                                    color: "#ffffff"
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(1)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    Text {
                                                        text: modelData.fileName
                                                        color: Theme.textPrimary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(11)
                                                        font.weight: Font.Medium
                                                    }
                                                    Rectangle {
                                                        visible: modelData.recommendedKeep
                                                        implicitHeight: Theme.dp(16)
                                                        implicitWidth: keepTxt.implicitWidth + Theme.dp(8)
                                                        Layout.alignment: Qt.AlignVCenter
                                                        radius: Theme.dp(3)
                                                        color: Theme.greenBg
                                                        Text {
                                                            id: keepTxt
                                                            anchors.centerIn: parent
                                                            text: "推荐保留"
                                                            color: Theme.activeGreen
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: Theme.fs(9)
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }
                                                    Rectangle {
                                                        visible: modelData.active
                                                        implicitHeight: Theme.dp(16)
                                                        implicitWidth: actBadgeTxt.implicitWidth + Theme.dp(8)
                                                        Layout.alignment: Qt.AlignVCenter
                                                        radius: Theme.dp(3)
                                                        color: Theme.e3
                                                        Text {
                                                            id: actBadgeTxt
                                                            anchors.centerIn: parent
                                                            text: "已启用"
                                                            color: Theme.activeGreen
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: Theme.fs(9)
                                                        }
                                                    }
                                                    Text {
                                                        text: modelData.inManaged ? "托管库" : "外部目录"
                                                        color: Theme.textTertiary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(9)
                                                    }
                                                }
                                                Text {
                                                    text: modelData.path
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: Theme.fs(9)
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                text: modelData.format.toUpperCase() + " · " + dupOverlay.formatSize(modelData.fileSize)
                                                color: Theme.textSecondary
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.fs(10)
                                            }

                                            Rectangle {
                                                implicitHeight: Theme.dp(22)
                                                implicitWidth: revTxt.implicitWidth + Theme.dp(10)
                                                Layout.alignment: Qt.AlignVCenter
                                                radius: Theme.dp(4)
                                                color: Theme.e2
                                                border.width: Theme.hairline()
                                                border.color: Theme.border
                                                Text {
                                                    id: revTxt
                                                    anchors.centerIn: parent
                                                    text: "定位"
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(9)
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: function(m) {
                                                        m.accepted = true
                                                        WinHelper.revealFileInExplorer(modelData.path)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Empty State
                    ColumnLayout {
                        visible: !Backend.duplicateScanning && dupListView.count === 0
                        anchors.centerIn: parent
                        spacing: Theme.dp(6)
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "✓"
                            color: Theme.activeGreen
                            font.pixelSize: Theme.fs(26)
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "字库非常整洁，未检测到重复字体文件"
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Medium
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "如需清理与 Windows 系统自带字体重复的托管文件，可切换至「系统字体去重归置」标签页。"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                    }
                }

                // Footer Action Bar
                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(46)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(14)
                        anchors.rightMargin: Theme.dp(14)
                        spacing: Theme.dp(10)

                        Text {
                            property var sel: dupOverlay.selectedPathsList()
                            text: sel.length > 0
                                ? ("已勾选 " + sel.length + " 个冗余文件 · 预计释放 " + dupOverlay.formatSize(dupOverlay.selectedBytesTotal()))
                                : "请勾选需要清理的冗余文件（清理后移入回收站，不会直接永久删除）"
                            color: sel.length > 0 ? Theme.textPrimary : Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: dupOverlay.selectedPathsList().length > 0
                            implicitHeight: Theme.ctlH
                            implicitWidth: clrSelTxt.implicitWidth + Theme.dp(14)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: Theme.e2
                            border.width: Theme.hairline()
                            border.color: Theme.border
                            Text {
                                id: clrSelTxt
                                anchors.centerIn: parent
                                text: "清空勾选"
                                color: Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: dupOverlay.clearChecked()
                            }
                        }

                        Rectangle {
                            property int cnt: dupOverlay.selectedPathsList().length
                            implicitHeight: Theme.ctlH
                            implicitWidth: cleanBtnTxt.implicitWidth + Theme.dp(20)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: cnt > 0 ? Theme.expiryRed : Theme.e2
                            opacity: (cnt > 0 && !Backend.busy) ? 1.0 : 0.45
                            Text {
                                id: cleanBtnTxt
                                anchors.centerIn: parent
                                text: "移入回收站 (" + parent.cnt + ")"
                                color: parent.cnt > 0 ? "#ffffff" : Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: parent.cnt > 0 && !Backend.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var paths = dupOverlay.selectedPathsList()
                                    dupOverlay.clearChecked()
                                    Backend.trashDuplicatePaths(paths)
                                }
                            }
                        }
                    }
                }
            }

            // ─────────── TAB 2: SYSTEM FONT DEDUPE & RESTORE ───────────
            ColumnLayout {
                visible: dupOverlay.activeTab === "system"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Theme.dp(12)

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: sysExplainCol.implicitHeight + Theme.dp(24)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    ColumnLayout {
                        id: sysExplainCol
                        anchors.fill: parent
                        anchors.margins: Theme.dp(14)
                        spacing: Theme.dp(8)

                        Text {
                            text: "与 Windows 系统字体去重归置（严格三级防误伤）"
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "• 仅当托管字体库中的文件与 C:\\Windows\\Fonts 中已安装字体满足「全部字面 PostScript 匹配 + 整包匹配 + 逐字节完全一致」三条规则时才会归置。\n• 同名但不同版本、子集或 TTC 含额外字族的文件会自动跳过保留。\n• 归置仅将文件保留目录结构挪入 <托管字库>/_重复字体/ 并写入 _归置记录.json，随时可一键原路还原。"
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            lineHeight: 1.45
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        RowLayout {
                            Layout.topMargin: Theme.dp(4)
                            spacing: Theme.dp(10)

                            Rectangle {
                                implicitHeight: Theme.ctlH
                                implicitWidth: dryTxt.implicitWidth + Theme.dp(18)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusSm
                                color: Theme.e2
                                border.width: Theme.hairline()
                                border.color: Theme.borderHover
                                opacity: Backend.systemDedupeBusy ? 0.5 : 1.0
                                Text {
                                    id: dryTxt
                                    anchors.centerIn: parent
                                    text: Backend.systemDedupeBusy ? "执行中..." : "试算预览（不移动文件）"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !Backend.systemDedupeBusy
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.runSystemDedupe(true)
                                }
                            }

                            Rectangle {
                                implicitHeight: Theme.ctlH
                                implicitWidth: execTxt.implicitWidth + Theme.dp(18)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusSm
                                color: Theme.accent
                                opacity: Backend.systemDedupeBusy ? 0.5 : 1.0
                                Text {
                                    id: execTxt
                                    anchors.centerIn: parent
                                    text: "归置到 _重复字体/"
                                    color: Theme.canvas
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !Backend.systemDedupeBusy
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.runSystemDedupe(false)
                                }
                            }

                            Rectangle {
                                implicitHeight: Theme.ctlH
                                implicitWidth: restTxt.implicitWidth + Theme.dp(18)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusSm
                                color: Theme.e2
                                border.width: Theme.hairline()
                                border.color: Theme.border
                                opacity: Backend.systemDedupeBusy ? 0.5 : 1.0
                                Text {
                                    id: restTxt
                                    anchors.centerIn: parent
                                    text: "一键原路还原"
                                    color: Theme.activeGreen
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !Backend.systemDedupeBusy
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.restoreSystemDeduped()
                                }
                            }
                        }
                    }
                }

                // System Dedupe Result Card
                Rectangle {
                    visible: !!(Backend.systemDedupeReport && Backend.systemDedupeReport.dest !== undefined)
                    Layout.fillWidth: true
                    implicitHeight: repCol.implicitHeight + Theme.dp(24)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover

                    ColumnLayout {
                        id: repCol
                        anchors.fill: parent
                        anchors.margins: Theme.dp(14)
                        spacing: Theme.dp(8)

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: (Backend.systemDedupeReport.dryRun ? "试算结果：" : "归置完成：")
                                      + (Backend.systemDedupeReport.moved || 0) + " 个文件 · "
                                      + dupOverlay.formatSize(Backend.systemDedupeReport.bytes || 0)
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(13)
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            Rectangle {
                                visible: !!(Backend.systemDedupeReport.dest)
                                implicitHeight: Theme.ctlSmH
                                implicitWidth: openDestTxt.implicitWidth + Theme.dp(12)
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.radiusSm
                                color: Theme.e2
                                border.width: Theme.hairline()
                                border.color: Theme.borderHover
                                Text {
                                    id: openDestTxt
                                    anchors.centerIn: parent
                                    text: "打开归置目录"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WinHelper.openPathInExplorer(Backend.systemDedupeReport.dest)
                                }
                            }
                        }

                        Text {
                            text: "保留未动（版本内容不同）：" + (Backend.systemDedupeReport.skippedDifferent || 0)
                                  + " 个  ·  保留未动（部分字面或 TTC）：" + (Backend.systemDedupeReport.skippedPartial || 0) + " 个"
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }

                        Text {
                            visible: !!(Backend.systemDedupeReport && Backend.systemDedupeReport.samples && Backend.systemDedupeReport.samples.length > 0)
                            text: "示例文件：" + (Backend.systemDedupeReport.samples ? Backend.systemDedupeReport.samples.join("、") : "")
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        Text {
                            text: "归置路径：" + (Backend.systemDedupeReport.dest || "")
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }
    }
}
