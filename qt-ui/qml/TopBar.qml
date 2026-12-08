import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    implicitHeight: mainGrid.implicitHeight + Theme.dp(16)
    color: Theme.canvas

    property var hostWindow: null
    property string sampleText: ""
    property int previewSize: 32
    property string viewMode: "grid" // "grid" | "list" | "specimen"
    property bool multiColumn: false

    // Responsive 2-row wrap when narrow so top-right action buttons NEVER clip or get occluded
    readonly property real actionsNeededWidth: Theme.dp(
        (root.viewMode !== "list" ? 124 : 0)
        + 32 + (Backend.activeFilterCount > 0 ? 20 : 0)
        + 76
        + 32 + (Backend.compareCount > 0 ? 20 : 0)
        + 124 + 1 + 126 + 64
    )
    readonly property bool compactWrap: root.width > 0 && root.width < (actionsNeededWidth + Theme.dp(250))
    readonly property bool ultraNarrow: root.width > 0 && root.width < Theme.dp(610)

    signal openCompare()
    signal openQuickBar()
    signal openPalette()
    signal openSettings()
    signal openDuplicates()

    function popupXFor(trigger, popW) {
        if (!trigger) return Theme.dp(8)
        var pt = trigger.mapToItem(root, trigger.width - popW, 0)
        return Math.max(Theme.dp(8), Math.min(pt.x, Math.max(Theme.dp(8), root.width - popW - Theme.dp(12))))
    }

    function popupYFor(trigger) {
        if (!trigger) return root.height + Theme.dp(2)
        var pt = trigger.mapToItem(root, 0, trigger.height + Theme.dp(4))
        return pt.y
    }

    function t(key, fallback) {
        var _rev = Backend.localeRev
        return Backend.trKey(key, fallback)
    }

    function sortLabel(code) {
        switch (code) {
        case "styles":    return "样式数"
        case "size":      return "体积"
        case "glyphs":    return "字形数"
        case "added":
        case "recent":    return "入库"
        case "activated": return "启用"
        default:          return "名称"
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    // Compact icon-only square action button (matches original TopBar / Titlebar .tb-action)
    component IconActionBtn: Rectangle {
        id: icoBtn
        property string iconName: ""
        property string tip: ""
        property bool active: false
        property int badge: 0
        property bool enabledBtn: true
        property bool spinning: false
        property color iconColor: active ? Theme.textPrimary : Theme.textSecondary
        signal clicked()

        implicitWidth: badge > 0 ? (btnRow.implicitWidth + Theme.dp(14)) : Theme.ctlH
        implicitHeight: Theme.ctlH
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        color: active ? Theme.accentSoft : (btnMa.containsMouse ? Theme.e2 : Theme.e1)
        border.width: Theme.hairline()
        border.color: active ? Theme.borderHover : (btnMa.containsMouse ? Theme.borderHover : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: Theme.dp(5)

            LucideIcon {
                id: btnIcon
                name: icoBtn.iconName
                size: Theme.dp(14)
                color: icoBtn.iconColor
                cutoutColor: icoBtn.color
                Layout.alignment: Qt.AlignVCenter

                RotationAnimation on rotation {
                    running: icoBtn.spinning && !Theme.reduceMotion
                    from: 0
                    to: 360
                    duration: 1100
                    loops: Animation.Infinite
                }
            }

            Rectangle {
                visible: icoBtn.badge > 0
                implicitWidth: Math.max(Theme.dp(15), bdgTxt.implicitWidth + Theme.dp(6))
                implicitHeight: Theme.dp(15)
                radius: implicitHeight / 2
                color: Theme.accent
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: bdgTxt
                    anchors.centerIn: parent
                    text: icoBtn.badge.toString()
                    color: Theme.canvas
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    font.weight: Font.Bold
                }
            }
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }

        ToolTip.visible: btnMa.containsMouse && tip.length > 0
        ToolTip.delay: 450
        ToolTip.text: tip
    }

    // Flat titlebar-style icon-only button (matches original Titlebar right action strip)
    component ChromeIconBtn: Rectangle {
        id: chromeBtn
        property string iconName: ""
        property string tip: ""
        property bool enabledBtn: true
        property bool spinning: false
        signal clicked()

        implicitWidth: root.ultraNarrow ? Theme.dp(28) : Theme.dp(30)
        implicitHeight: Theme.dp(30)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        color: cMa.containsMouse ? Theme.e2 : "transparent"
        opacity: enabledBtn ? 1.0 : 0.45

        LucideIcon {
            anchors.centerIn: parent
            name: chromeBtn.iconName
            size: Theme.dp(15)
            color: cMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
            cutoutColor: cMa.containsMouse ? Theme.e2 : Theme.canvas

            RotationAnimation on rotation {
                running: chromeBtn.spinning && !Theme.reduceMotion
                from: 0
                to: 360
                duration: 1100
                loops: Animation.Infinite
            }
        }

        MouseArea {
            id: cMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }

        ToolTip.visible: cMa.containsMouse && tip.length > 0
        ToolTip.delay: 450
        ToolTip.text: tip
    }

    GridLayout {
        id: mainGrid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.dp(12)
        anchors.rightMargin: Theme.dp(12)
        columns: root.compactWrap ? 1 : 2
        columnSpacing: Theme.dp(7)
        rowSpacing: Theme.dp(6)

        // Group 1: Search + Sample Preview Inputs (fills Row 1 when wrapped on narrow windows)
        RowLayout {
            id: inputsRow
            Layout.fillWidth: true
            spacing: Theme.dp(7)

            // 1. Search Input (with Lucide Search + clear X icons)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: root.compactWrap ? Theme.dp(200) : Theme.dp(168)
                Layout.minimumWidth: Theme.dp(88)
                Layout.maximumWidth: root.compactWrap ? 9999 : Theme.dp(230)
                implicitHeight: Theme.ctlH
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: searchInput.activeFocus ? Theme.accent : Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(9)
                    anchors.rightMargin: Theme.dp(6)
                    spacing: Theme.dp(6)

                    LucideIcon {
                        name: "search"
                        size: Theme.dp(13)
                        color: searchInput.activeFocus ? Theme.textPrimary : Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        selectionColor: Theme.accentSoft
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(12)
                        text: Backend.searchQuery
                        clip: true
                        onTextChanged: if (Backend.searchQuery !== text) Backend.searchQuery = text

                        Text {
                            visible: !searchInput.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.t("top.searchPlaceholder", "搜索字族 / 标签...")
                            color: Theme.textTertiary
                            font: searchInput.font
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length > 0
                        implicitWidth: Theme.dp(18)
                        implicitHeight: Theme.dp(18)
                        radius: implicitWidth / 2
                        color: clrSearchMa.containsMouse ? Theme.e2 : "transparent"
                        Layout.alignment: Qt.AlignVCenter

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: Theme.dp(11)
                            strokeWidth: 2.0
                            color: Theme.textTertiary
                        }
                        MouseArea {
                            id: clrSearchMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { searchInput.text = ""; Backend.searchQuery = "" }
                        }
                    }
                }
            }

            // 2. Sample Preview Input (with Lucide Type + clear X icons)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: Theme.dp(240)
                Layout.minimumWidth: Theme.dp(100)
                implicitHeight: Theme.ctlH
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: sampleInput.activeFocus ? Theme.accent : Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(9)
                    anchors.rightMargin: Theme.dp(6)
                    spacing: Theme.dp(6)

                    LucideIcon {
                        name: "type"
                        size: Theme.dp(13)
                        color: sampleInput.activeFocus ? Theme.textPrimary : Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }

                    TextInput {
                        id: sampleInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        selectionColor: Theme.accentSoft
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(12)
                        text: root.sampleText
                        clip: true
                        onTextChanged: root.sampleText = text

                        Text {
                            visible: !sampleInput.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "输入预览文案（留空显示字体名）..."
                            color: Theme.textTertiary
                            font: sampleInput.font
                        }
                    }

                    Rectangle {
                        visible: sampleInput.text.length > 0
                        implicitWidth: Theme.dp(18)
                        implicitHeight: Theme.dp(18)
                        radius: implicitWidth / 2
                        color: clrSampleMa.containsMouse ? Theme.e2 : "transparent"
                        Layout.alignment: Qt.AlignVCenter

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: Theme.dp(11)
                            strokeWidth: 2.0
                            color: Theme.textTertiary
                        }
                        MouseArea {
                            id: clrSampleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { sampleInput.text = ""; root.sampleText = "" }
                        }
                    }
                }
            }
        }

        // Group 2: Slider + Filter/Sort/Compare/View + Right Chrome Actions (always 100% visible)
        RowLayout {
            id: actionsRow
            Layout.fillWidth: root.compactWrap
            Layout.alignment: Qt.AlignVCenter
            spacing: root.ultraNarrow ? Theme.dp(4) : Theme.dp(6)

            // 3. Preview Font Size Slider (hidden in List view, matches original TopBar)
            RowLayout {
                visible: root.viewMode !== "list"
                spacing: Theme.dp(5)
                Layout.alignment: Qt.AlignVCenter

                Slider {
                    id: sizeSlider
                    from: root.viewMode === "specimen" ? 8 : 14
                    to: 96
                    stepSize: 2
                    value: root.previewSize
                    implicitWidth: root.ultraNarrow ? Theme.dp(50) : (root.compactWrap ? Theme.dp(68) : Theme.dp(82))
                    implicitHeight: Theme.dp(20)
                    Layout.alignment: Qt.AlignVCenter
                    onMoved: root.previewSize = Math.round(value)

                    background: Rectangle {
                        x: sizeSlider.leftPadding
                        y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: sizeSlider.availableWidth
                        height: Theme.dp(3)
                        radius: height / 2
                        color: Theme.e3

                        Rectangle {
                            width: sizeSlider.visualPosition * parent.width
                            height: parent.height
                            radius: height / 2
                            color: Theme.accent
                        }
                    }

                    handle: Rectangle {
                        x: sizeSlider.leftPadding + sizeSlider.visualPosition * (sizeSlider.availableWidth - width)
                        y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: Theme.dp(13)
                        height: Theme.dp(13)
                        radius: width / 2
                        color: sizeSlider.pressed ? Theme.textPrimary : Theme.accent
                        border.width: Theme.hairline()
                        border.color: Theme.canvas
                    }
                }

                Text {
                    visible: !root.ultraNarrow
                    text: root.previewSize + "px"
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    Layout.preferredWidth: Theme.dp(30)
                    Layout.alignment: Qt.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                }
            }

            // Flexible spacer on Row 2 when wrapped: keeps action controls right-aligned cleanly
            Item {
                visible: root.compactWrap
                Layout.fillWidth: true
                implicitWidth: 0
                implicitHeight: 1
            }

            // 4. Filter Button — ICON-ONLY with active count badge (matches original FilterMenu)
            IconActionBtn {
                id: filterBtn
                iconName: "filter"
                tip: Backend.activeFilterCount > 0
                    ? ("筛选条件（已启用 " + Backend.activeFilterCount + " 项）")
                    : "筛选条件"
                active: filterMenuPopup.visible || Backend.activeFilterCount > 0
                badge: Backend.activeFilterCount
                onClicked: filterMenuPopup.visible ? filterMenuPopup.close() : filterMenuPopup.open()
            }

            // 5. Sort Menu Trigger (ArrowUpDown icon + compact current mode label)
            Rectangle {
                id: sortBtn
                implicitWidth: sortBtnRow.implicitWidth + Theme.dp(16)
                implicitHeight: Theme.ctlH
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm
                color: sortMenuPopup.visible ? Theme.e2 : (sortBtnMa.containsMouse ? Theme.e2 : Theme.e1)
                border.width: Theme.hairline()
                border.color: sortMenuPopup.visible || sortBtnMa.containsMouse ? Theme.borderHover : Theme.border

                RowLayout {
                    id: sortBtnRow
                    anchors.centerIn: parent
                    spacing: Theme.dp(5)

                    LucideIcon {
                        name: "arrow-up-down"
                        size: Theme.dp(13)
                        color: sortMenuPopup.visible ? Theme.textPrimary : Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: root.sortLabel(Backend.sortBy)
                        color: sortMenuPopup.visible ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Medium
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: sortBtnMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sortMenuPopup.visible ? sortMenuPopup.close() : sortMenuPopup.open()
                }
                ToolTip.visible: sortBtnMa.containsMouse
                ToolTip.delay: 450
                ToolTip.text: "排序方式"
            }

            // 6. Compare Button — ICON-ONLY + count badge (saves space, matches Columns2)
            IconActionBtn {
                iconName: "columns-2"
                tip: Backend.compareCount > 0
                    ? ("字体对比（已选 " + Backend.compareCount + " 个字族 · Ctrl+Shift+C）")
                    : "多字族对比 (Ctrl+Shift+C)"
                active: Backend.compareCount > 0
                badge: Backend.compareCount
                onClicked: root.openCompare()
            }

            // 7. View Mode Segmented Control — ICON-ONLY (matches original view-toggle)
            Rectangle {
                implicitWidth: viewRow.implicitWidth + Theme.dp(6)
                implicitHeight: Theme.ctlH
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                RowLayout {
                    id: viewRow
                    anchors.centerIn: parent
                    spacing: Theme.dp(2)

                    Repeater {
                        model: ListModel {
                            ListElement { modeKey: "card"; ico: "rows-2"; tip: "宽卡视图（可展开字重）" }
                            ListElement { modeKey: "grid"; ico: "layout-grid"; tip: "多列网格视图" }
                            ListElement { modeKey: "list"; ico: "list"; tip: "紧凑列表视图" }
                            ListElement { modeKey: "specimen"; ico: "columns-3"; tip: "样张对比墙" }
                        }
                        delegate: Rectangle {
                            required property string modeKey
                            required property string ico
                            required property string tip
                            property bool active:
                                (modeKey === "card" && root.viewMode === "grid" && !root.multiColumn) ||
                                (modeKey === "grid" && root.viewMode === "grid" && root.multiColumn) ||
                                (modeKey === "list" && root.viewMode === "list") ||
                                (modeKey === "specimen" && root.viewMode === "specimen")
                            implicitWidth: root.ultraNarrow ? Theme.dp(25) : Theme.dp(28)
                            implicitHeight: Theme.ctlH - Theme.dp(6)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.dp(4)
                            color: active ? Theme.e3 : (vMa.containsMouse ? Theme.e2 : "transparent")

                            LucideIcon {
                                anchors.centerIn: parent
                                name: parent.ico
                                size: Theme.dp(14)
                                color: parent.active ? Theme.textPrimary : Theme.textTertiary
                            }
                            MouseArea {
                                id: vMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modeKey === "card") { root.viewMode = "grid"; root.multiColumn = false }
                                    else if (modeKey === "grid") { root.viewMode = "grid"; root.multiColumn = true }
                                    else { root.viewMode = modeKey }
                                }
                            }
                            ToolTip.visible: vMa.containsMouse
                            ToolTip.delay: 450
                            ToolTip.text: tip
                        }
                    }
                }
            }

            // Subtle divider before library/window icon actions
            Rectangle {
                visible: !root.ultraNarrow
                implicitWidth: Theme.hairline()
                implicitHeight: Theme.dp(18)
                Layout.alignment: Qt.AlignVCenter
                color: Theme.border
            }

            // 8. Icon-Only Library & Window Actions (matches original Titlebar action strip)
            RowLayout {
                spacing: Theme.dp(2)
                Layout.alignment: Qt.AlignVCenter

                ChromeIconBtn {
                    iconName: "refresh-cw"
                    tip: Backend.scanning ? "正在扫描字体库..." : "重新扫描字体库 (F5)"
                    enabledBtn: !Backend.scanning
                    spinning: Backend.scanning
                    onClicked: Backend.startScan()
                }

                ChromeIconBtn {
                    iconName: "import-folder"
                    tip: "导入字体文件夹"
                    onClicked: {
                        var dir = WinHelper.pickDirectory(root.hostWindow, "选择要导入的字体文件夹")
                        if (dir) Backend.importDroppedUrls(["file:///" + dir.replace(/\\/g, "/")], Backend.importMode)
                    }
                }

                ChromeIconBtn {
                    iconName: "panel-top"
                    tip: "速览选字 (" + Backend.quickbarHotkey + ")"
                    onClicked: root.openQuickBar()
                }

                ChromeIconBtn {
                    iconName: "settings"
                    tip: "设置 (Ctrl+,)"
                    onClicked: root.openSettings()
                }
            }
        }
    }

    // ── 6-Mode Sort Popover Menu (matches original SortMenu) ─────────────────
    Popup {
        id: sortMenuPopup
        width: Theme.dp(156)
        padding: Theme.dp(4)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            x = root.popupXFor(sortBtn, width)
            y = root.popupYFor(sortBtn)
        }

        background: Rectangle {
            radius: Theme.radius
            color: Theme.panelBg
            border.width: Theme.hairline()
            border.color: Theme.borderHover
        }

        contentItem: Column {
            spacing: Theme.dp(2)
            Repeater {
                model: ListModel {
                    ListElement { key: "name"; label: "按名称" }
                    ListElement { key: "styles"; label: "按样式数" }
                    ListElement { key: "size"; label: "按文件体积" }
                    ListElement { key: "glyphs"; label: "按字形数量" }
                    ListElement { key: "added"; label: "按最近入库" }
                    ListElement { key: "activated"; label: "按启用时间" }
                }
                delegate: Rectangle {
                    required property string key
                    required property string label
                    property bool sel: Backend.sortBy === key || (key === "added" && Backend.sortBy === "recent")
                    width: sortMenuPopup.availableWidth
                    height: Theme.dp(30)
                    radius: Theme.dp(4)
                    color: sMa.containsMouse ? Theme.e2 : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        spacing: Theme.dp(8)

                        Text {
                            text: label
                            color: sel ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(12)
                            font.weight: sel ? Font.Medium : Font.Normal
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }
                        LucideIcon {
                            visible: sel
                            name: "check"
                            size: Theme.dp(13)
                            strokeWidth: 2.0
                            color: Theme.accent
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                    MouseArea {
                        id: sMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { Backend.sortBy = key; sortMenuPopup.close() }
                    }
                }
            }
        }
    }

    // ── Original-Style Vertical Filter Popover Menu ──────────────────────────
    FilterPopover {
        id: filterMenuPopup
        hostWindow: root.hostWindow
        onAboutToShow: {
            x = root.popupXFor(filterBtn, width)
            y = root.popupYFor(filterBtn)
        }
    }
}
