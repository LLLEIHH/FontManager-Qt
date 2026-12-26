import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    implicitHeight: topWrapper.implicitHeight + Theme.dp(14)
    color: Theme.panelBg

    property var hostWindow: null
    property string sampleText: ""
    property string pendingSampleText: ""
    property int previewSize: 32
    property int pendingPreviewSize: 32
    property string viewMode: "grid" // "grid" | "list" | "specimen"
    property bool multiColumn: false

    Timer { id: sampleDebounce; interval: 80; onTriggered: root.sampleText = root.pendingSampleText }
    Timer { id: sizeThrottle; interval: 45; onTriggered: root.previewSize = root.pendingPreviewSize }

    // Responsive 2-row wrap when narrow so top-right action buttons NEVER clip or get occluded
    readonly property real actionsNeededWidth: Theme.dp(
        (root.viewMode !== "list" ? 124 : 0) + 32 + (Backend.activeFilterCount > 0 ? 20 : 0)
        + 76 + 32 + (Backend.compareCount > 0 ? 20 : 0) + 124 + 48)
    readonly property bool compactWrap: root.width > 0 && root.width < (actionsNeededWidth + Theme.dp(250))
    readonly property bool ultraNarrow: root.width > 0 && root.width < Theme.dp(540)

    readonly property var activeChips: {
        var _r = Theme.localeRev
        var list = []
        if (Backend.searchQuery.trim().length > 0) {
            list.push({ kind: "search", label: Theme.t("qt.chip.search", "搜索: {q}", { q: Backend.searchQuery.trim() }) })
        }
        if (Backend.ratingFilter > 0) {
            list.push({ kind: "rating", label: "≥ " + Backend.ratingFilter + "★" })
        }
        if (Backend.sourceFilter === "system") {
            list.push({ kind: "source", label: Theme.t("source.system", "系统字体") })
        } else if (Backend.sourceFilter === "user") {
            list.push({ kind: "source", label: Theme.t("source.user", "用户安装的字体") })
        }
        if (Backend.copyrightFilter.length > 0) {
            list.push({ kind: "copyright", label: Theme.copyrightLabel(Backend.copyrightFilter, false) })
        }
        if (Backend.scriptFilter.length > 0) {
            list.push({ kind: "script", label: root.scriptLabel(Backend.scriptFilter) })
        }
        if (Backend.formatFilter.length > 0) {
            list.push({ kind: "format", label: Backend.formatFilter.toUpperCase() })
        }
        if (Backend.featureFilter.length > 0) {
            list.push({ kind: "feature", label: Theme.t("qt.chip.feature", "特性: {tag}", { tag: Backend.featureFilter }) })
        }
        if (Backend.charFilter.length > 0) {
            list.push({ kind: "char", label: Theme.t("qt.chip.char", "含字符: {ch}", { ch: Backend.charFilter }) })
        }
        if (Backend.variableOnly) {
            list.push({ kind: "variable", label: Theme.t("filter.variableOnly", "仅可变字体") })
        }
        if (Backend.toggleableOnly) {
            list.push({ kind: "toggleable", label: Theme.t("filter.toggleableOnly", "隐藏不允许停用的字体") })
        }
        if (Backend.incompleteOnly) {
            list.push({ kind: "incomplete", label: Theme.t("filter.incompleteOnly", "只看无法预览 / 损坏") })
        }
        return list
    }
    readonly property bool showStatusStrip: activeChips.length > 0 || (Backend.navMode !== "all" && Backend.navMode !== "")

    signal openCompare()
    signal openQuickBar()
    signal openPalette()
    signal openSettings()
    signal openDuplicates()

    function focusSearch() {
        searchBox.focusField()
    }
    function applySamplePreset(txt) {
        sampleDebounce.stop()
        root.pendingSampleText = txt
        root.sampleText = txt
        presetPopup.close()
    }
    function clearChip(kind) {
        if (kind === "search") Backend.searchQuery = ""
        else if (kind === "rating") Backend.ratingFilter = 0
        else if (kind === "source") Backend.sourceFilter = ""
        else if (kind === "copyright") Backend.copyrightFilter = ""
        else if (kind === "script") Backend.scriptFilter = ""
        else if (kind === "format") Backend.formatFilter = ""
        else if (kind === "feature") Backend.featureFilter = ""
        else if (kind === "char") Backend.charFilter = ""
        else if (kind === "variable") Backend.variableOnly = false
        else if (kind === "toggleable") Backend.toggleableOnly = false
        else if (kind === "incomplete") Backend.incompleteOnly = false
    }
    function scriptLabel(code) {
        var m = {
            han: Theme.t("script.han", "中文"),
            latin: Theme.t("script.latin", "拉丁文"),
            kana: Theme.t("script.kana", "日文"),
            korean: Theme.t("script.korean", "韩文"),
            cyrillic: Theme.t("script.cyrillic", "西里尔文"),
            greek: Theme.t("script.greek", "希腊文"),
            arabic: Theme.t("script.arabic", "阿拉伯文"),
            hebrew: Theme.t("script.hebrew", "希伯来文"),
            devanagari: Theme.t("script.devanagari", "天城文"),
            thai: Theme.t("script.thai", "泰文"),
            vietnamese: Theme.t("script.vietnamese", "越南文")
        }
        return m[code] || code
    }
    function popupXFor(trigger, popW) {
        if (!trigger) return Theme.dp(8)
        var pt = trigger.mapToItem(root, trigger.width - popW, 0)
        return Math.max(Theme.dp(8), Math.min(pt.x, Math.max(Theme.dp(8), root.width - popW - Theme.dp(12))))
    }
    function popupYFor(trigger) { return trigger ? trigger.mapToItem(root, 0, trigger.height + Theme.dp(5)).y : (root.height + Theme.dp(2)) }
    function sortLabel(code) {
        var m = {
            styles: Theme.t("sort.styles", "样式数"),
            size: Theme.t("sort.size", "文件大小"),
            glyphs: Theme.t("sort.glyphs", "字形数量"),
            added: Theme.t("sort.added", "入库时间"),
            recent: Theme.t("sort.added", "入库时间"),
            activated: Theme.t("sort.activated", "按启用时间")
        }
        return m[code] || Theme.t("sort.name", "名称")
    }

    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }

    component ClearableInput: Rectangle {
        id: ci
        property string iconName: "search"
        property string placeholder: ""
        property string value: ""
        property string shortcutHint: ""
        property bool showPresetTrigger: false
        signal edited(string v)
        signal cleared()
        signal presetRequested(var anchorItem)
        function focusField() { ciIn.forceActiveFocus(); ciIn.selectAll() }
        onValueChanged: if (ciIn.text !== value) ciIn.text = value
        implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm
        color: ciIn.activeFocus ? Theme.surfaceRaised : (Theme.dark ? Theme.e1 : Theme.surfaceSunken)
        border.width: ciIn.activeFocus ? Math.max(Theme.hairline() * 1.4, 1.0) : Theme.hairline()
        border.color: ciIn.activeFocus ? Theme.focusBlue : Theme.border
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(5); spacing: Theme.dp(6)
            LucideIcon { name: ci.iconName; size: Theme.dp(13); color: ciIn.activeFocus ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
            TextInput {
                id: ciIn; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                text: ci.value; clip: true
                onTextChanged: if (ci.value !== text) ci.edited(text)
                Text { visible: !ciIn.text; anchors.verticalCenter: parent.verticalCenter; text: ci.placeholder; color: Theme.textTertiary; font: ciIn.font }
            }
            Rectangle {
                visible: ci.shortcutHint.length > 0 && !ciIn.text && !ciIn.activeFocus && ci.width > Theme.dp(150)
                implicitHeight: Theme.dp(17); implicitWidth: scHintTxt.implicitWidth + Theme.dp(8); radius: Theme.radiusXs
                color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.borderSubtle; Layout.alignment: Qt.AlignVCenter
                Text { id: scHintTxt; anchors.centerIn: parent; text: ci.shortcutHint; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
            }
            Rectangle {
                visible: ciIn.text.length > 0; implicitWidth: Theme.dp(18); implicitHeight: Theme.dp(18); radius: implicitWidth / 2
                color: clrMa.containsMouse ? Theme.e2 : "transparent"; Layout.alignment: Qt.AlignVCenter
                LucideIcon { anchors.centerIn: parent; name: "x"; size: Theme.dp(11); strokeWidth: 2.0; color: Theme.textTertiary }
                MouseArea { id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ciIn.text = ""; ci.cleared() } }
            }
            Rectangle {
                id: presetBtn
                visible: ci.showPresetTrigger
                implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(20); radius: Theme.radiusXs
                color: (presetPopup.visible || prMa.containsMouse) ? Theme.e2 : "transparent"; Layout.alignment: Qt.AlignVCenter
                LucideIcon { anchors.centerIn: parent; name: "sparkles"; size: Theme.dp(12); color: presetPopup.visible ? Theme.focusBlue : (prMa.containsMouse ? Theme.textPrimary : Theme.textTertiary) }
                MouseArea { id: prMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ci.presetRequested(presetBtn) }
                ToolTip.visible: prMa.containsMouse; ToolTip.delay: 380; ToolTip.text: Theme.t("qt.top.samplePresetsTip", "快速填入常用预览文案")
            }
        }
    }

    component IconActionBtn: Rectangle {
        id: icoBtn
        property string iconName: ""
        property string tip: ""
        property bool active: false
        property int badge: 0
        property bool enabledBtn: true
        property bool spinning: false
        property bool flat: false
        signal clicked()
        implicitWidth: flat ? (root.ultraNarrow ? Theme.dp(28) : Theme.dp(30)) : (badge > 0 ? (btnRow.implicitWidth + Theme.dp(14)) : Theme.ctlH)
        implicitHeight: flat ? Theme.dp(30) : Theme.ctlH
        Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; opacity: enabledBtn ? 1.0 : 0.45
        color: flat ? (btnMa.containsMouse ? Theme.e2 : "transparent")
             : (active ? (btnMa.containsMouse ? Theme.focusBlueSoftHover : Theme.focusBlueSoft) : (btnMa.pressed ? Theme.e3 : (btnMa.containsMouse ? Theme.e2 : Theme.surfaceRaised)))
        border.width: flat ? 0 : Theme.hairline()
        border.color: active ? Theme.focusBlueBorder : (btnMa.containsMouse ? Theme.borderHover : Theme.border)
        scale: (btnMa.pressed && enabledBtn) ? 0.96 : 1.0
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }
        RowLayout {
            id: btnRow; anchors.centerIn: parent; spacing: Theme.dp(5)
            LucideIcon {
                name: icoBtn.iconName; size: Theme.dp(icoBtn.flat ? 15 : 14)
                color: icoBtn.active ? Theme.focusBlue : ((icoBtn.flat && btnMa.containsMouse) ? Theme.textPrimary : Theme.textSecondary)
                cutoutColor: icoBtn.flat ? (btnMa.containsMouse ? Theme.e2 : Theme.panelBg) : icoBtn.color
                Layout.alignment: Qt.AlignVCenter
                RotationAnimation on rotation { running: icoBtn.spinning && !Theme.reduceMotion; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
            }
            Rectangle {
                visible: icoBtn.badge > 0; implicitWidth: Math.max(Theme.dp(15), bdgTxt.implicitWidth + Theme.dp(6)); implicitHeight: Theme.dp(15); radius: implicitHeight / 2; color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter
                Text { id: bdgTxt; anchors.centerIn: parent; text: icoBtn.badge.toString(); color: Theme.onPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); font.weight: Font.Bold }
            }
        }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true; enabled: icoBtn.enabledBtn; cursorShape: Qt.PointingHandCursor; onClicked: icoBtn.clicked() }
        ToolTip.visible: btnMa.containsMouse && icoBtn.tip.length > 0; ToolTip.delay: 420; ToolTip.text: icoBtn.tip
    }

    ColumnLayout {
        id: topWrapper
        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12)
        spacing: Theme.dp(6)

        GridLayout {
            id: mainGrid
            Layout.fillWidth: true
            columns: root.compactWrap ? 1 : 2; columnSpacing: Theme.dp(8); rowSpacing: Theme.dp(6)

            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(7)
                ClearableInput {
                    id: searchBox
                    Layout.fillWidth: true; Layout.preferredWidth: root.compactWrap ? Theme.dp(200) : Theme.dp(176)
                    Layout.minimumWidth: Theme.dp(92); Layout.maximumWidth: root.compactWrap ? 9999 : Theme.dp(240)
                    iconName: "search"; value: Backend.searchQuery; placeholder: Theme.t("top.searchPlaceholder", "搜索…")
                    shortcutHint: "Ctrl+F"
                    onEdited: function(v) { Backend.searchQuery = v }
                    onCleared: Backend.searchQuery = ""
                }
                ClearableInput {
                    id: sampleBox
                    Layout.fillWidth: true; Layout.preferredWidth: Theme.dp(248); Layout.minimumWidth: Theme.dp(110)
                    iconName: "type"; value: root.pendingSampleText; placeholder: Theme.t("top.samplePlaceholder", "输入一句预览文字…")
                    showPresetTrigger: true
                    onEdited: function(v) {
                        root.pendingSampleText = v
                        if (v.length === 0) { sampleDebounce.stop(); root.sampleText = "" }
                        else sampleDebounce.restart()
                    }
                    onCleared: { sampleDebounce.stop(); root.pendingSampleText = ""; root.sampleText = "" }
                    onPresetRequested: function(anchorItem) {
                        if (presetPopup.visible) presetPopup.close()
                        else {
                            presetPopup.anchorBtn = anchorItem
                            presetPopup.open()
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: root.compactWrap; Layout.alignment: Qt.AlignVCenter; spacing: root.ultraNarrow ? Theme.dp(4) : Theme.dp(6)

                RowLayout {
                    visible: root.viewMode !== "list"; spacing: Theme.dp(4); Layout.alignment: Qt.AlignVCenter
                    UiSlider {
                        id: sizeSlider
                        from: root.viewMode === "specimen" ? 8 : 14; to: 96; stepSize: 2
                        implicitWidth: root.ultraNarrow ? Theme.dp(54) : (root.compactWrap ? Theme.dp(72) : Theme.dp(86))
                        Layout.alignment: Qt.AlignVCenter
                        Binding { target: sizeSlider; property: "value"; value: root.previewSize; when: !sizeSlider.pressed; restoreMode: Binding.RestoreNone }
                        onMoved: { root.pendingPreviewSize = Math.round(value); if (!sizeThrottle.running) sizeThrottle.start() }
                        onPressedChanged: if (!pressed && sizeThrottle.running) { sizeThrottle.stop(); root.previewSize = Math.round(value) }
                    }
                    Text {
                        visible: !root.ultraNarrow; text: Math.round(sizeSlider.pressed ? sizeSlider.value : root.previewSize) + "px"; color: Theme.textSecondary
                        font.family: Theme.fontMono; font.pixelSize: Theme.fs(11); Layout.preferredWidth: Theme.dp(32); Layout.alignment: Qt.AlignVCenter; horizontalAlignment: Text.AlignRight
                    }
                }

                Item { visible: root.compactWrap; Layout.fillWidth: true; implicitWidth: 0; implicitHeight: 1 }

                IconActionBtn {
                    id: filterBtn; iconName: "filter"
                    tip: Backend.activeFilterCount > 0 ? Theme.t("qt.top.filterTipCount", "筛选条件（已启用 {count} 项）", { count: Backend.activeFilterCount }) : Theme.t("qt.top.filterTip", "筛选条件")
                    active: filterMenuPopup.visible || Backend.activeFilterCount > 0; badge: Backend.activeFilterCount
                    onClicked: filterMenuPopup.visible ? filterMenuPopup.close() : filterMenuPopup.open()
                }

                UiBtn {
                    id: sortBtn; iconName: "arrow-up-down"; label: root.sortLabel(Backend.sortBy); btnHeight: 28; hPad: 8; iconSize: 13
                    active: sortMenuPopup.visible; hintText: Theme.t("hint.sort", "排序方式")
                    onClicked: sortMenuPopup.visible ? sortMenuPopup.close() : sortMenuPopup.open()
                }

                IconActionBtn {
                    iconName: "columns-2"
                    tip: Backend.compareCount > 0 ? Theme.t("qt.top.compareTipCount", "字体对比（已选 {count} 个字族 · Ctrl+Shift+C）", { count: Backend.compareCount }) : Theme.t("qt.top.compareTip", "多字族对比 (Ctrl+Shift+C)")
                    active: Backend.compareCount > 0; badge: Backend.compareCount
                    onClicked: root.openCompare()
                }

                // View Mode Segmented Control (concentric 6dp outer / 2dp pad / 4dp inner)
                Rectangle {
                    implicitWidth: viewRow.implicitWidth + Theme.dp(4); implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm; color: Theme.dark ? Theme.e1 : Theme.surfaceSunken; border.width: Theme.hairline(); border.color: Theme.border
                    RowLayout {
                        id: viewRow; anchors.centerIn: parent; spacing: Theme.dp(2)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { modeKey: "card", ico: "rows-2", tip: Theme.t("qt.top.viewCard", "宽卡视图（可展开字重）") },
                                    { modeKey: "grid", ico: "layout-grid", tip: Theme.t("qt.top.viewGrid", "多列网格视图") },
                                    { modeKey: "list", ico: "list", tip: Theme.t("qt.top.viewList", "紧凑列表视图") },
                                    { modeKey: "specimen", ico: "columns-3", tip: Theme.t("qt.top.viewSpecimen", "样张对比墙") }
                                ]
                            }
                            delegate: Rectangle {
                                id: vmCell; required property var modelData
                                property bool active:
                                    (modelData.modeKey === "card" && root.viewMode === "grid" && !root.multiColumn) ||
                                    (modelData.modeKey === "grid" && root.viewMode === "grid" && root.multiColumn) ||
                                    (modelData.modeKey === "list" && root.viewMode === "list") ||
                                    (modelData.modeKey === "specimen" && root.viewMode === "specimen")
                                implicitWidth: root.ultraNarrow ? Theme.dp(25) : Theme.dp(28); implicitHeight: Theme.ctlH - Theme.dp(4); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                                color: active ? Theme.surfaceRaised : (vMa.containsMouse ? Theme.e2 : "transparent")
                                border.width: active ? Theme.hairline() : 0; border.color: Theme.borderHover
                                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                                Rectangle {
                                    visible: vmCell.active && Theme.dark
                                    anchors.top: parent.top; anchors.topMargin: Theme.hairline()
                                    anchors.left: parent.left; anchors.right: parent.right
                                    anchors.leftMargin: vmCell.radius; anchors.rightMargin: vmCell.radius
                                    height: Theme.hairline(); color: Theme.edgeHighlight
                                }
                                LucideIcon { anchors.centerIn: parent; name: vmCell.modelData.ico; size: Theme.dp(14); color: vmCell.active ? Theme.textPrimary : Theme.textTertiary }
                                MouseArea {
                                    id: vMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (vmCell.modelData.modeKey === "card") { root.viewMode = "grid"; root.multiColumn = false }
                                        else if (vmCell.modelData.modeKey === "grid") { root.viewMode = "grid"; root.multiColumn = true }
                                        else root.viewMode = vmCell.modelData.modeKey
                                    }
                                }
                                ToolTip.visible: vMa.containsMouse; ToolTip.delay: 420; ToolTip.text: vmCell.modelData.tip
                            }
                        }
                    }
                }
            }
        }

        // Active Filter Chips + Live Result Count Strip
        Flow {
            visible: root.showStatusStrip
            Layout.fillWidth: true
            spacing: Theme.dp(6)

            Rectangle {
                height: Theme.dp(22); width: cntTxt.implicitWidth + Theme.dp(12); radius: Theme.radiusXs
                color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderSubtle
                Text {
                    id: cntTxt; anchors.centerIn: parent
                    text: Theme.t("qt.top.resultCount", "显示 {shown} / {total} 个字族", { shown: Backend.filteredFamilies, total: Backend.totalFamilies })
                    color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); font.weight: Font.Medium
                }
            }

            Repeater {
                model: root.activeChips
                delegate: Rectangle {
                    id: chipPill; required property var modelData
                    height: Theme.dp(22); width: chipRow.implicitWidth + Theme.dp(10); radius: Theme.radiusXs
                    color: chipMa.containsMouse ? Theme.focusBlueSoftHover : Theme.focusBlueSoft
                    border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                    Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                    RowLayout {
                        id: chipRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                        Text { text: chipPill.modelData.label; color: Theme.focusBlue; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium }
                        LucideIcon { name: "x"; size: Theme.dp(10); strokeWidth: 2.2; color: Theme.focusBlue }
                    }
                    MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearChip(chipPill.modelData.kind) }
                }
            }

            Rectangle {
                visible: root.activeChips.length >= 2
                height: Theme.dp(22); width: clrAllTxt.implicitWidth + Theme.dp(10); radius: Theme.dp(5)
                color: clrAllMa.containsMouse ? Theme.e2 : "transparent"
                Text { id: clrAllTxt; anchors.centerIn: parent; text: Theme.t("empty.action.clearFilters", "清除筛选"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                MouseArea { id: clrAllMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.resetAllFilters() }
            }
        }
    }

    // Sample Text Quick Presets Popup
    Popup {
        id: presetPopup
        property var anchorBtn: null
        width: Theme.dp(300); padding: Theme.dp(5); closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            x = root.popupXFor(anchorBtn || sampleBox, width)
            y = root.popupYFor(anchorBtn || sampleBox)
        }
        background: Rectangle {
            radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
        }
        contentItem: Column {
            spacing: Theme.dp(2)
            Item {
                width: presetPopup.availableWidth; height: Theme.dp(22)
                Text { anchors.verticalCenter: parent.verticalCenter; x: Theme.dp(8); text: Theme.t("qt.top.samplePresetsTitle", "预览文案预设"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }
            }
            Repeater {
                model: {
                    var _r = Theme.localeRev
                    return [
                        { title: Theme.t("qt.preset.reset", "恢复默认（显示字体族名）"), sample: "" },
                        { title: Theme.t("qt.preset.zhProse", "中文排版样句"), sample: "永和九年，岁在癸丑，暮春之初 0123456789" },
                        { title: Theme.t("qt.preset.poster", "海报标题混排"), sample: "字形之美 · DESIGN STUDIO 2026" },
                        { title: Theme.t("qt.preset.enPangram", "英文全字母"), sample: "The quick brown fox jumps over the lazy dog" },
                        { title: Theme.t("qt.preset.digits", "数字与货币符号"), sample: "0123456789 ¥$€% @#&* (2026-12-17)" },
                        { title: Theme.t("qt.preset.uiMix", "界面中英混排"), sample: "FontManager 现代字体管理与高效排版体验" }
                    ]
                }
                delegate: Rectangle {
                    id: pRow; required property var modelData
                    readonly property bool isSel: root.sampleText === modelData.sample
                    width: presetPopup.availableWidth; height: modelData.sample ? Theme.dp(40) : Theme.dp(28); radius: Theme.dp(5)
                    color: pMa.containsMouse ? Theme.e2 : (isSel ? Theme.focusBlueSoft : "transparent")
                    Column {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(1)
                        Text { text: pRow.modelData.title; color: pRow.isSel ? Theme.focusBlue : Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: pRow.isSel ? Font.Medium : Font.Normal; elide: Text.ElideRight; width: parent.width }
                        Text { visible: pRow.modelData.sample.length > 0; text: pRow.modelData.sample; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; width: parent.width }
                    }
                    MouseArea { id: pMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.applySamplePreset(pRow.modelData.sample) }
                }
            }
        }
    }

    Popup {
        id: sortMenuPopup
        width: Theme.dp(188); padding: Theme.dp(4); closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: { x = root.popupXFor(sortBtn, width); y = root.popupYFor(sortBtn) }
        background: Rectangle {
            radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
        }
        contentItem: Column {
            spacing: Theme.dp(2)
            Repeater {
                model: {
                    var _r = Theme.localeRev
                    return [
                        { k: "name", l: Theme.t("sort.name", "名称") },
                        { k: "styles", l: Theme.t("sort.styles", "样式数") },
                        { k: "size", l: Theme.t("sort.size", "文件大小") },
                        { k: "glyphs", l: Theme.t("sort.glyphs", "字形数量") },
                        { k: "added", l: Theme.t("sort.added", "入库时间") },
                        { k: "activated", l: Theme.t("sort.activated", "按启用时间") }
                    ]
                }
                delegate: Rectangle {
                    id: sRow; required property var modelData
                    property bool sel: Backend.sortBy === modelData.k || (modelData.k === "added" && Backend.sortBy === "recent")
                    width: sortMenuPopup.availableWidth; height: Theme.dp(28); radius: Theme.dp(4); color: sMa.containsMouse ? Theme.e2 : (sel ? Theme.focusBlueSoft : "transparent")
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                        Text { text: sRow.modelData.l; color: sRow.sel ? Theme.focusBlue : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: sRow.sel ? Font.Medium : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                        LucideIcon { visible: sRow.sel; name: "check"; size: Theme.dp(13); strokeWidth: 2.0; color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
                    }
                    MouseArea { id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Backend.sortBy = sRow.modelData.k; sortMenuPopup.close() } }
                }
            }
        }
    }

    FilterPopover {
        id: filterMenuPopup; hostWindow: root.hostWindow
        onAboutToShow: { x = root.popupXFor(filterBtn, width); y = root.popupYFor(filterBtn) }
    }
}
