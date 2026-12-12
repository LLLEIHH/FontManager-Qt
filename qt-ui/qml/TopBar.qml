import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    implicitHeight: mainGrid.implicitHeight + Theme.dp(16)
    color: Theme.canvas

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
    function popupYFor(trigger) { return trigger ? trigger.mapToItem(root, 0, trigger.height + Theme.dp(4)).y : (root.height + Theme.dp(2)) }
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
        signal edited(string v)
        signal cleared()
        onValueChanged: if (ciIn.text !== value) ciIn.text = value
        implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: Theme.e1
        border.width: Theme.hairline(); border.color: ciIn.activeFocus ? Theme.accent : Theme.border
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
            LucideIcon { name: ci.iconName; size: Theme.dp(13); color: ciIn.activeFocus ? Theme.textPrimary : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
            TextInput {
                id: ciIn; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary; selectionColor: Theme.accentSoft; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                text: ci.value; clip: true
                onTextChanged: if (ci.value !== text) ci.edited(text)
                Text { visible: !ciIn.text; anchors.verticalCenter: parent.verticalCenter; text: ci.placeholder; color: Theme.textTertiary; font: ciIn.font }
            }
            Rectangle {
                visible: ciIn.text.length > 0; implicitWidth: Theme.dp(18); implicitHeight: Theme.dp(18); radius: implicitWidth / 2
                color: clrMa.containsMouse ? Theme.e2 : "transparent"; Layout.alignment: Qt.AlignVCenter
                LucideIcon { anchors.centerIn: parent; name: "x"; size: Theme.dp(11); strokeWidth: 2.0; color: Theme.textTertiary }
                MouseArea { id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ciIn.text = ""; ci.cleared() } }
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
        color: flat ? (btnMa.containsMouse ? Theme.e2 : "transparent") : (active ? Theme.accentSoft : (btnMa.containsMouse ? Theme.e2 : Theme.e1))
        border.width: flat ? 0 : Theme.hairline()
        border.color: (active || btnMa.containsMouse) ? Theme.borderHover : Theme.border
        RowLayout {
            id: btnRow; anchors.centerIn: parent; spacing: Theme.dp(5)
            LucideIcon {
                name: icoBtn.iconName; size: Theme.dp(icoBtn.flat ? 15 : 14)
                color: (icoBtn.active || (icoBtn.flat && btnMa.containsMouse)) ? Theme.textPrimary : Theme.textSecondary
                cutoutColor: icoBtn.flat ? (btnMa.containsMouse ? Theme.e2 : Theme.canvas) : icoBtn.color
                Layout.alignment: Qt.AlignVCenter
                RotationAnimation on rotation { running: icoBtn.spinning && !Theme.reduceMotion; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
            }
            Rectangle {
                visible: icoBtn.badge > 0; implicitWidth: Math.max(Theme.dp(15), bdgTxt.implicitWidth + Theme.dp(6)); implicitHeight: Theme.dp(15); radius: implicitHeight / 2; color: Theme.accent; Layout.alignment: Qt.AlignVCenter
                Text { id: bdgTxt; anchors.centerIn: parent; text: icoBtn.badge.toString(); color: Theme.canvas; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.Bold }
            }
        }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true; enabled: icoBtn.enabledBtn; cursorShape: Qt.PointingHandCursor; onClicked: icoBtn.clicked() }
        ToolTip.visible: btnMa.containsMouse && icoBtn.tip.length > 0; ToolTip.delay: 450; ToolTip.text: icoBtn.tip
    }

    GridLayout {
        id: mainGrid
        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12)
        columns: root.compactWrap ? 1 : 2; columnSpacing: Theme.dp(7); rowSpacing: Theme.dp(6)

        RowLayout {
            Layout.fillWidth: true; spacing: Theme.dp(7)
            ClearableInput {
                Layout.fillWidth: true; Layout.preferredWidth: root.compactWrap ? Theme.dp(200) : Theme.dp(168)
                Layout.minimumWidth: Theme.dp(88); Layout.maximumWidth: root.compactWrap ? 9999 : Theme.dp(230)
                iconName: "search"; value: Backend.searchQuery; placeholder: Theme.t("top.searchPlaceholder", "搜索…")
                onEdited: function(v) { Backend.searchQuery = v }
                onCleared: Backend.searchQuery = ""
            }
            ClearableInput {
                Layout.fillWidth: true; Layout.preferredWidth: Theme.dp(240); Layout.minimumWidth: Theme.dp(100)
                iconName: "type"; value: root.pendingSampleText; placeholder: Theme.t("top.samplePlaceholder", "输入一句预览文字…")
                onEdited: function(v) {
                    root.pendingSampleText = v
                    if (v.length === 0) { sampleDebounce.stop(); root.sampleText = "" }
                    else sampleDebounce.restart()
                }
                onCleared: { sampleDebounce.stop(); root.pendingSampleText = ""; root.sampleText = "" }
            }
        }

        RowLayout {
            Layout.fillWidth: root.compactWrap; Layout.alignment: Qt.AlignVCenter; spacing: root.ultraNarrow ? Theme.dp(4) : Theme.dp(6)

            RowLayout {
                visible: root.viewMode !== "list"; spacing: Theme.dp(5); Layout.alignment: Qt.AlignVCenter
                Slider {
                    id: sizeSlider
                    from: root.viewMode === "specimen" ? 8 : 14; to: 96; stepSize: 2
                    implicitWidth: root.ultraNarrow ? Theme.dp(50) : (root.compactWrap ? Theme.dp(68) : Theme.dp(82)); implicitHeight: Theme.dp(20); Layout.alignment: Qt.AlignVCenter
                    Binding { target: sizeSlider; property: "value"; value: root.previewSize; when: !sizeSlider.pressed; restoreMode: Binding.RestoreNone }
                    onMoved: { root.pendingPreviewSize = Math.round(value); if (!sizeThrottle.running) sizeThrottle.start() }
                    onPressedChanged: if (!pressed && sizeThrottle.running) { sizeThrottle.stop(); root.previewSize = Math.round(value) }
                    background: Rectangle {
                        x: sizeSlider.leftPadding; y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: sizeSlider.availableWidth; height: Theme.dp(3); radius: height / 2; color: Theme.e3
                        Rectangle { width: sizeSlider.visualPosition * parent.width; height: parent.height; radius: height / 2; color: Theme.accent }
                    }
                    handle: Rectangle {
                        x: sizeSlider.leftPadding + sizeSlider.visualPosition * (sizeSlider.availableWidth - width)
                        y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: Theme.dp(13); height: Theme.dp(13); radius: width / 2
                        color: sizeSlider.pressed ? Theme.textPrimary : Theme.accent; border.width: Theme.hairline(); border.color: Theme.canvas
                    }
                }
                Text {
                    visible: !root.ultraNarrow; text: Math.round(sizeSlider.pressed ? sizeSlider.value : root.previewSize) + "px"; color: Theme.textSecondary
                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.preferredWidth: Theme.dp(30); Layout.alignment: Qt.AlignVCenter; horizontalAlignment: Text.AlignRight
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
                id: sortBtn; iconName: "arrow-up-down"; label: root.sortLabel(Backend.sortBy); btnHeight: 30; hPad: 8; iconSize: 13
                active: sortMenuPopup.visible; hintText: Theme.t("hint.sort", "排序方式")
                onClicked: sortMenuPopup.visible ? sortMenuPopup.close() : sortMenuPopup.open()
            }

            IconActionBtn {
                iconName: "columns-2"
                tip: Backend.compareCount > 0 ? Theme.t("qt.top.compareTipCount", "字体对比（已选 {count} 个字族 · Ctrl+Shift+C）", { count: Backend.compareCount }) : Theme.t("qt.top.compareTip", "多字族对比 (Ctrl+Shift+C)")
                active: Backend.compareCount > 0; badge: Backend.compareCount
                onClicked: root.openCompare()
            }

            // View Mode Segmented Control
            Rectangle {
                implicitWidth: viewRow.implicitWidth + Theme.dp(6); implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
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
                            implicitWidth: root.ultraNarrow ? Theme.dp(25) : Theme.dp(28); implicitHeight: Theme.ctlH - Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                            color: active ? Theme.e3 : (vMa.containsMouse ? Theme.e2 : "transparent")
                            LucideIcon { anchors.centerIn: parent; name: vmCell.modelData.ico; size: Theme.dp(14); color: vmCell.active ? Theme.textPrimary : Theme.textTertiary }
                            MouseArea {
                                id: vMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (vmCell.modelData.modeKey === "card") { root.viewMode = "grid"; root.multiColumn = false }
                                    else if (vmCell.modelData.modeKey === "grid") { root.viewMode = "grid"; root.multiColumn = true }
                                    else root.viewMode = vmCell.modelData.modeKey
                                }
                            }
                            ToolTip.visible: vMa.containsMouse; ToolTip.delay: 450; ToolTip.text: vmCell.modelData.tip
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: sortMenuPopup
        width: Theme.dp(188); padding: Theme.dp(4); closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: { x = root.popupXFor(sortBtn, width); y = root.popupYFor(sortBtn) }
        background: Rectangle { radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover }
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
                    width: sortMenuPopup.availableWidth; height: Theme.dp(30); radius: Theme.dp(4); color: sMa.containsMouse ? Theme.e2 : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                        Text { text: sRow.modelData.l; color: sRow.sel ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: sRow.sel ? Font.Medium : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                        LucideIcon { visible: sRow.sel; name: "check"; size: Theme.dp(13); strokeWidth: 2.0; color: Theme.accent; Layout.alignment: Qt.AlignVCenter }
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
