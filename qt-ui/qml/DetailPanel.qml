import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: panel
    color: Theme.panelBg

    property var hostWindow: null
    property string familyName: ""
    property string sampleText: ""
    property var faces: []
    property var meta: ({})
    property int selectedFaceIndex: 0
    property var axisValues: ({})
    property var pendingAxisValues: ({})
    property string variationStr: ""
    property var featureOverrides: ({})
    property string featuresStr: ""
    property var charset: []
    property bool showAllGlyphs: false
    property string hoveredGlyphHex: ""
    property bool licenseExpanded: false
    property string editingFamily: ""
    property bool syncingInputs: false
    property string activeTab: "preview" // "preview" | "glyphs" | "info"

    readonly property string effectiveSample: sampleText.trim().length > 0 ? sampleText : (familyName || Theme.t("qt.sample.default", "永和九年 FontManager 0123"))
    readonly property var activeFace: (!faces || faces.length === 0) ? null : faces[Math.max(0, Math.min(selectedFaceIndex, faces.length - 1))]
    readonly property string activeFaceId: activeFace ? activeFace.id : ""
    readonly property var activeInstances: (activeFace && activeFace.instances) ? activeFace.instances : []
    readonly property bool familyAnyActive: {
        if (!faces || faces.length === 0) return false
        for (var i = 0; i < faces.length; ++i) if (faces[i] && faces[i].active) return true
        return false
    }
    readonly property bool isSystemFamily: !!(activeFace && activeFace.source === "system")
    readonly property var matchedInstance: {
        var _v = variationStr
        var _p = pendingAxisValues
        if (!activeInstances || activeInstances.length === 0) return null
        for (var i = 0; i < activeInstances.length; ++i) {
            if (isInstanceActive(activeInstances[i])) return activeInstances[i]
        }
        return null
    }
    readonly property string ovr: meta.copyrightOverride || "auto"
    readonly property string cpyClass: meta.copyrightClass || "unknown"
    readonly property bool cpyExpired: !!meta.copyrightExpired

    signal closeRequested()
    signal openCompare()
    signal contextMenuRequested(string name, real gx, real gy, string faceId)
    signal requestConfirm(string title, string msg, string btnLabel, var callback)
    signal resizeStarted()
    signal resizeChanged(int widthDp)
    signal resizeCommitted(int widthDp)

    function currentFace() { return activeFace }
    function flushPendingEdits(targetFam) {
        if (!targetFam) return
        if (expIn && expIn.activeFocus) {
            var trimmedExp = expIn.text.trim()
            if (trimmedExp !== (meta.copyrightExpiry || "")) Backend.setCopyrightExpiry(targetFam, trimmedExp)
            expIn.focus = false
        }
        if (noteEdit && noteEdit.activeFocus) {
            if (noteEdit.text !== (meta.note || "")) Backend.setFamilyNote(targetFam, noteEdit.text)
            noteEdit.focus = false
        }
    }
    function syncInputFields(forceAll) {
        syncingInputs = true
        if (expIn && (forceAll || !expIn.activeFocus)) expIn.text = meta.copyrightExpiry || ""
        if (noteEdit && (forceAll || !noteEdit.activeFocus)) noteEdit.text = meta.note || ""
        syncingInputs = false
    }
    Timer {
        id: axisThrottle
        interval: 45
        onTriggered: {
            panel.axisValues = panel.pendingAxisValues
            panel.syncVariationStr()
        }
    }
    function syncVariationStr() {
        var parts = []; for (var k in axisValues) parts.push(k + ":" + Number(axisValues[k]).toFixed(1)); variationStr = parts.join(",")
    }
    function syncFeaturesStr() {
        var parts = []; for (var k in featureOverrides) parts.push(k + ":" + (featureOverrides[k] ? "1" : "0")); featuresStr = parts.join(",")
    }
    function reloadAll() {
        if (!familyName) { faces = []; meta = ({}); charset = []; syncInputFields(true); return }
        faces = Backend.familyFaces(familyName)
        if (!faces || faces.length === 0) { meta = ({}); charset = []; closeRequested(); return }
        meta = Backend.familyDetailMeta(familyName)
        if (selectedFaceIndex >= faces.length) selectedFaceIndex = 0
        resetAxes(); featureOverrides = ({}); syncFeaturesStr(); loadCharset(); syncInputFields(true)
    }
    function resetAxes() {
        axisThrottle.stop()
        var f = activeFace, next = {}
        if (f && f.axes) for (var i = 0; i < f.axes.length; ++i) next[f.axes[i].tag] = f.axes[i].defaultVal
        pendingAxisValues = next; axisValues = next; syncVariationStr()
    }
    function applyInstance(inst) {
        if (!inst || !inst.coordinates) return
        axisThrottle.stop()
        var f = activeFace, next = {}
        if (f && f.axes) for (var i = 0; i < f.axes.length; ++i) next[f.axes[i].tag] = f.axes[i].defaultVal
        for (var j = 0; j < inst.coordinates.length; ++j) next[inst.coordinates[j].tag] = inst.coordinates[j].value
        pendingAxisValues = next; axisValues = next; syncVariationStr()
    }
    function isInstanceActive(inst) {
        if (!inst || !inst.coordinates || inst.coordinates.length === 0) return false
        var cur = pendingAxisValues
        for (var i = 0; i < inst.coordinates.length; ++i) {
            var c = inst.coordinates[i]
            var v = cur[c.tag]
            if (v === undefined || Math.abs(Number(v) - Number(c.value)) > 0.05) return false
        }
        return true
    }
    function loadCharset() { charset = activeFace ? Backend.faceCharset(activeFace.id, 4096) : [] }
    function isFeatureOn(tag) { return featureOverrides[tag] !== undefined ? !!featureOverrides[tag] : (tag === "liga" || tag === "calt") }
    function toggleFeature(tag) { var c = Object.assign({}, featureOverrides); c[tag] = !isFeatureOn(tag); featureOverrides = c; syncFeaturesStr() }
    function fileNameOf(p) { if (!p) return ""; var n = p.replace(/\\/g, "/"), i = n.lastIndexOf("/"); return i >= 0 ? n.slice(i + 1) : n }

    onFamilyNameChanged: {
        var prev = editingFamily
        if (prev && prev !== familyName) flushPendingEdits(prev)
        editingFamily = familyName
        selectedFaceIndex = 0; showAllGlyphs = false; licenseExpanded = false; bodyFlick.contentY = 0; reloadAll()
    }
    onActiveTabChanged: bodyFlick.contentY = 0
    Component.onCompleted: { editingFamily = familyName; syncInputFields(true) }
    Connections {
        target: Backend
        function onDetailMutated(name) {
            if (name === panel.familyName) {
                panel.faces = Backend.familyFaces(panel.familyName)
                if (!panel.faces || panel.faces.length === 0) { panel.closeRequested(); return }
                panel.meta = Backend.familyDetailMeta(panel.familyName)
                panel.syncInputFields(false)
            }
        }
        function onStatsChanged() {
            if (panel.familyName && !Backend.scanning) {
                var cur = Backend.familyFaces(panel.familyName)
                if (!cur || cur.length === 0) panel.closeRequested()
            }
        }
    }

    UiResizeHandle {
        targetPanel: panel; hostWindow: panel.hostWindow; leftEdge: true
        minDp: 296; maxDp: 680; defaultDp: 360; maxWinRatio: 0.62
        tipText: Theme.t("qt.detail.resizeTip", "拖动调整详情栏宽度（双击恢复默认）")
        onResizeStarted: panel.resizeStarted()
        onResizeChanged: function(w) { panel.resizeChanged(w) }
        onResizeCommitted: function(w) { panel.resizeCommitted(w) }
    }

    component SecTitle: Text {
        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold
    }
    component MetaLine: Text {
        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.fillWidth: true
    }
    component SmallBtn: Rectangle {
        id: sbtn
        property string label: ""
        property bool active: false
        property bool accentGreen: false
        property bool enabledBtn: true
        signal clicked()
        implicitHeight: Theme.dp(24); implicitWidth: sbTxt.implicitWidth + Theme.dp(14); Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm; opacity: enabledBtn ? 1.0 : 0.45
        color: active ? (sbMa.containsMouse ? Theme.focusBlueSoftHover : Theme.focusBlueSoft)
             : (accentGreen ? Theme.greenBg : (sbMa.pressed ? Theme.e3 : (sbMa.containsMouse ? Theme.e2 : Theme.e1)))
        border.width: Theme.hairline()
        border.color: accentGreen ? Theme.greenBorder : (active ? Theme.focusBlueBorder : (sbMa.containsMouse ? Theme.borderHover : Theme.borderSubtle))
        scale: (sbMa.pressed && enabledBtn) ? 0.97 : 1.0
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }
        Text {
            id: sbTxt; anchors.centerIn: parent; text: sbtn.label
            color: sbtn.accentGreen ? Theme.activeGreen : (sbtn.active ? Theme.focusBlue : Theme.textPrimary)
            font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: (sbtn.active || sbtn.accentGreen) ? Font.Medium : Font.Normal
        }
        MouseArea { id: sbMa; anchors.fill: parent; hoverEnabled: true; enabled: sbtn.enabledBtn; cursorShape: Qt.PointingHandCursor; onClicked: sbtn.clicked() }
    }
    component LinkAction: Text {
        color: Theme.focusBlue; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
        signal triggered()
        MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(4); cursorShape: Qt.PointingHandCursor; onClicked: parent.triggered() }
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 0

        // Sticky Header: Family Name + Activation + Rating + Copyright + Quick Apply + 3-Tab Switcher
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: stickyCol.implicitHeight + Theme.dp(22)
            color: Theme.panelBg

            ColumnLayout {
                id: stickyCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); anchors.topMargin: Theme.dp(12)
                spacing: Theme.dp(8)

                // Row 1: Family Name + Favorite + Active Toggle + Close
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(6)
                    Text {
                        text: panel.familyName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold
                        elide: Text.ElideRight; Layout.fillWidth: true
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Backend.copyText(panel.familyName, Theme.t("toast.copied", "已复制{what}", { what: " " + panel.familyName })) }
                    }
                    UiToggle {
                        visible: !panel.isSystemFamily
                        pillW: 34; pillH: 18
                        checked: panel.familyAnyActive
                        onColor: panel.meta.sessionActive ? Theme.focusBlue : Theme.activeGreen
                        onToggled: function(next) {
                            Backend.toggleFamilyActive(panel.familyName, next)
                            Backend.playSound(next ? "toggle-on" : "toggle-off")
                        }
                    }
                    Rectangle {
                        implicitWidth: Theme.dp(25); implicitHeight: Theme.dp(25); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm
                        color: favMa.containsMouse ? Theme.e2 : "transparent"
                        LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: !!panel.meta.favorite; color: panel.meta.favorite ? Theme.starAmber : Theme.textTertiary }
                        MouseArea { id: favMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Backend.toggleFavorite(panel.familyName, !panel.meta.favorite); Backend.playSound(!panel.meta.favorite ? "star-on" : "star-off") } }
                    }
                    UiBtn { iconName: "x"; ghost: true; btnHeight: 25; hPad: 0; iconSize: 13; onClicked: panel.closeRequested() }
                }

                // Row 2: Star Rating + Copyright Pill
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(2)
                    Repeater {
                        model: 5
                        delegate: Rectangle {
                            id: stBtn
                            property int starNum: index + 1
                            property bool lit: (panel.meta.rating || 0) >= starNum
                            implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(20); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                            color: detStarMa.containsMouse ? Theme.e2 : "transparent"
                            LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: stBtn.lit; color: stBtn.lit ? Theme.starAmber : Theme.textTertiary }
                            MouseArea { id: detStarMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.setRating(panel.familyName, panel.meta.rating === stBtn.starNum ? 0 : stBtn.starNum) }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitHeight: Theme.dp(19); implicitWidth: cpyMetaLbl.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                        color: Theme.copyrightBg(panel.cpyClass, panel.cpyExpired)
                        Text {
                            id: cpyMetaLbl; anchors.centerIn: parent
                            text: Theme.copyrightBadgeLabel(panel.cpyClass, panel.ovr, panel.meta.copyrightExpiry || "", panel.cpyExpired)
                            color: Theme.copyrightFg(panel.cpyClass, panel.cpyExpired); font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.Medium
                        }
                    }
                }

                // Row 3: Quick Apply PS / AI / CDR + Compare + Reveal File
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(4)
                    Repeater {
                        model: [{ lbl: "→ PS", app: "photoshop" }, { lbl: "→ AI", app: "illustrator" }, { lbl: "→ CDR", app: "coreldraw" }]
                        delegate: SmallBtn {
                            required property var modelData
                            label: modelData.lbl; enabledBtn: !Backend.busy
                            accentGreen: modelData.app === "photoshop" ? Backend.psRunning : (modelData.app === "illustrator" ? Backend.aiRunning : Backend.cdrRunning)
                            onClicked: {
                                if (!panel.activeFace) return
                                var inst = panel.matchedInstance
                                if (inst) Backend.applyFaceInstanceToApp(panel.activeFace.id, modelData.app, inst.name || "", inst.postscriptName || "")
                                else Backend.applyFaceToApp(panel.activeFace.id, modelData.app)
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    SmallBtn {
                        property bool inCmp: { var _c = Backend.compareCount; return Backend.isInCompare(panel.familyName) }
                        label: inCmp ? Theme.t("qt.detail.inCompare", "✓ 对比中") : ("+ " + Theme.t("compare.button", "对比")); active: inCmp
                        onClicked: { Backend.toggleCompare(panel.familyName); if (Backend.isInCompare(panel.familyName)) panel.openCompare() }
                    }
                    UiBtn {
                        iconName: "folder-open"; btnHeight: 24; hPad: 0; iconSize: 12
                        hintText: Theme.t("qt.detail.reveal", "定位文件")
                        onClicked: if (panel.activeFace && panel.activeFace.path) WinHelper.openPathInExplorer(panel.activeFace.path)
                    }
                }

                // Row 4: 3-Tab Segmented Navigation
                UiSeg {
                    Layout.fillWidth: true
                    fillWidth: true
                    segHeight: 28
                    fontSize: 11
                    value: panel.activeTab
                    options: {
                        var _r = Theme.localeRev
                        return [
                            { id: "preview", label: Theme.t("qt.detail.tabPreview", "预览与字重") },
                            { id: "glyphs", label: Theme.t("qt.detail.tabGlyphs", "字形表") },
                            { id: "info", label: Theme.t("qt.detail.tabInfo", "信息与归类") }
                        ]
                    }
                    onPicked: function(id) { panel.activeTab = id }
                }
            }

            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }
        }

        // Tab Body Scroll Container
        Flickable {
            id: bodyFlick
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; boundsBehavior: Flickable.StopAtBounds
            contentWidth: width; contentHeight: detailCol.implicitHeight + Theme.dp(24)
            ScrollBar.vertical: UiScrollBar {}

            ColumnLayout {
                id: detailCol
                x: Theme.dp(14); y: Theme.dp(14); width: Math.max(Theme.dp(220), bodyFlick.width - Theme.dp(28)); spacing: Theme.dp(16)

                // ==================== TAB 1: PREVIEW & WEIGHTS ====================
                ColumnLayout {
                    visible: panel.activeTab === "preview"
                    Layout.fillWidth: true; spacing: Theme.dp(16)

                    // Style Picker + Per-Face Toggle
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(6)
                        RowLayout {
                            Layout.fillWidth: true
                            SecTitle { text: Theme.t("detail.styles", "样式") + " (" + panel.faces.length + ")"; Layout.fillWidth: true }
                            SmallBtn {
                                visible: !!(panel.activeFace && panel.activeFace.source !== "system")
                                label: (panel.activeFace && panel.activeFace.active) ? Theme.t("menu.deactivate", "停用") : Theme.t("menu.activate", "启用")
                                accentGreen: !!(panel.activeFace && panel.activeFace.active)
                                onClicked: if (panel.activeFace) Backend.setFaceActive(panel.activeFace.id, panel.familyName, !panel.activeFace.active)
                            }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: panel.faces
                                delegate: Rectangle {
                                    id: stChip
                                    property bool activeSel: index === panel.selectedFaceIndex
                                    height: Theme.dp(25); width: styleRow.implicitWidth + Theme.dp(12); radius: Theme.radiusSm
                                    color: activeSel ? (stChipMa.containsMouse ? Theme.focusBlueSoftHover : Theme.focusBlueSoft) : (stChipMa.containsMouse ? Theme.e2 : Theme.e1)
                                    border.width: Theme.hairline(); border.color: activeSel ? Theme.focusBlueBorder : (stChipMa.containsMouse ? Theme.borderHover : Theme.borderSubtle)
                                    Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                                    RowLayout {
                                        id: styleRow; anchors.centerIn: parent; spacing: Theme.dp(5)
                                        Rectangle { implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: modelData.active ? Theme.activeGreen : Theme.textDisabled }
                                        Text { text: modelData.style; color: stChip.activeSel ? Theme.focusBlue : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: stChip.activeSel ? Font.Medium : Font.Normal; Layout.alignment: Qt.AlignVCenter }
                                    }
                                    MouseArea {
                                        id: stChipMa
                                        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                        onClicked: function(m) {
                                            panel.selectedFaceIndex = index; panel.showAllGlyphs = false; panel.resetAxes(); panel.featureOverrides = ({}); panel.syncFeaturesStr(); panel.loadCharset()
                                            if (m.button === Qt.RightButton) {
                                                var gp = mapToItem(null, m.x, m.y)
                                                panel.contextMenuRequested(panel.familyName, gp.x, gp.y, (modelData && modelData.id) ? modelData.id : "")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Variable Font Preset Weights & Interactive Axes
                    ColumnLayout {
                        visible: !!(panel.activeFace && panel.activeFace.axes && panel.activeFace.axes.length > 0); Layout.fillWidth: true; spacing: Theme.dp(6)
                        ColumnLayout {
                            visible: panel.activeInstances.length > 0; Layout.fillWidth: true; spacing: Theme.dp(5)
                            RowLayout {
                                Layout.fillWidth: true
                                SecTitle { text: Theme.t("detail.presetWeights", "预设字重") + " (" + panel.activeInstances.length + ")"; Layout.fillWidth: true }
                                Text {
                                    text: panel.matchedInstance ? (panel.matchedInstance.coordLabel || panel.matchedInstance.name) : Theme.t("qt.detail.presetCustom", "自定义")
                                    color: panel.matchedInstance ? Theme.textSecondary : Theme.textTertiary
                                    font.family: Theme.fontMono; font.pixelSize: Theme.fs(9)
                                }
                            }
                            Flow {
                                Layout.fillWidth: true; spacing: Theme.dp(5)
                                Repeater {
                                    model: panel.activeInstances
                                    delegate: SmallBtn {
                                        id: presetChip
                                        required property var modelData
                                        label: modelData.name
                                        active: { var _p = panel.pendingAxisValues; return panel.isInstanceActive(modelData) }
                                        onClicked: panel.applyInstance(modelData)
                                        ToolTip.visible: presetHover.hovered && ((modelData.coordLabel || "").length > 0 || (modelData.postscriptName || "").length > 0)
                                        ToolTip.delay: 350
                                        ToolTip.text: (modelData.coordLabel || "") + (modelData.postscriptName ? (" · " + modelData.postscriptName) : "")
                                        HoverHandler { id: presetHover }
                                    }
                                }
                            }
                        }
                        RowLayout { Layout.fillWidth: true; SecTitle { text: Theme.t("detail.variableAxes", "可变轴"); Layout.fillWidth: true } LinkAction { text: Theme.t("detail.reset", "重置"); onTriggered: panel.resetAxes() } }
                        Repeater {
                            model: (panel.activeFace && panel.activeFace.axes) ? panel.activeFace.axes : []
                            delegate: RowLayout {
                                Layout.fillWidth: true; spacing: Theme.dp(8)
                                Text { text: modelData.tag; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10.5); font.weight: Font.Medium; Layout.preferredWidth: Theme.dp(40) }
                                UiSlider {
                                    id: axisSlider
                                    Layout.fillWidth: true; from: modelData.min; to: modelData.max
                                    Binding {
                                        target: axisSlider; property: "value"
                                        value: panel.pendingAxisValues[modelData.tag] !== undefined ? panel.pendingAxisValues[modelData.tag] : modelData.defaultVal
                                        when: !axisSlider.pressed; restoreMode: Binding.RestoreNone
                                    }
                                    onMoved: {
                                        var c = Object.assign({}, panel.pendingAxisValues)
                                        c[modelData.tag] = value
                                        panel.pendingAxisValues = c
                                        if (!axisThrottle.running) axisThrottle.start()
                                    }
                                    onPressedChanged: if (!pressed && axisThrottle.running) {
                                        axisThrottle.stop()
                                        panel.axisValues = panel.pendingAxisValues
                                        panel.syncVariationStr()
                                    }
                                }
                                Text {
                                    text: Math.round(axisSlider.pressed ? axisSlider.value : (panel.pendingAxisValues[modelData.tag] !== undefined ? panel.pendingAxisValues[modelData.tag] : modelData.defaultVal)).toString()
                                    color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10.5); Layout.preferredWidth: Theme.dp(38); horizontalAlignment: Text.AlignRight
                                }
                            }
                        }
                    }

                    // OpenType Feature Toggles
                    ColumnLayout {
                        visible: !!(panel.activeFace && panel.activeFace.features && panel.activeFace.features.length > 0); Layout.fillWidth: true; spacing: Theme.dp(6)
                        RowLayout {
                            Layout.fillWidth: true
                            SecTitle { text: Theme.t("qt.detail.featuresHint", "OpenType 特性（点击实时切换）"); Layout.fillWidth: true }
                            LinkAction { visible: Object.keys(panel.featureOverrides).length > 0; text: Theme.t("detail.reset", "重置"); onTriggered: { panel.featureOverrides = ({}); panel.syncFeaturesStr() } }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: (panel.activeFace && panel.activeFace.features) ? panel.activeFace.features.slice(0, 24) : []
                                delegate: SmallBtn {
                                    label: modelData
                                    active: { var _o = panel.featureOverrides; return panel.isFeatureOn(modelData) }
                                    onClicked: panel.toggleFeature(modelData)
                                }
                            }
                        }
                    }

                    // 1:1 Crisp Multi-Size Waterfall
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(10)
                        SecTitle { text: Theme.t("qt.detail.waterfall", "字号瀑布流 (1:1 物理像素光栅化)") }
                        Repeater {
                            model: [24, 32, 44, 60, 80]
                            delegate: ColumnLayout {
                                id: wfRow; required property int modelData; required property int index
                                Layout.fillWidth: true; spacing: Theme.dp(3)
                                Rectangle { visible: wfRow.index > 0; Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.borderSubtle; Layout.bottomMargin: Theme.dp(2) }
                                Text { text: wfRow.modelData + " px"; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5) }
                                FontPreview {
                                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(wfRow.modelData * 1.45)
                                    faceId: panel.activeFaceId; text: panel.effectiveSample; fontSize: wfRow.modelData
                                    color: Theme.previewColor; variation: panel.variationStr; features: panel.featuresStr
                                }
                            }
                        }
                    }
                }

                // ==================== TAB 2: GLYPH MAP ====================
                ColumnLayout {
                    visible: panel.activeTab === "glyphs"
                    Layout.fillWidth: true; spacing: Theme.dp(8)

                    RowLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(6)
                        SecTitle {
                            text: Theme.t("qt.detail.glyphMap", "字符集网格 ({count} 码位 · {suffix})", { count: panel.charset.length, suffix: panel.hoveredGlyphHex || Theme.t("detail.clickToCopy", "点击复制") })
                            Layout.fillWidth: true
                        }
                        LinkAction {
                            visible: panel.charset.length > 96 && !panel.showAllGlyphs
                            text: Theme.t("glyph.showAll", "显示全部 {count} 个字形", { count: panel.charset.length })
                            onTriggered: panel.showAllGlyphs = true
                        }
                    }

                    GridView {
                        id: glyphGrid
                        visible: panel.charset && panel.charset.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(Theme.dp(320), bodyFlick.height - Theme.dp(58))
                        clip: true
                        cellWidth: Theme.dp(42); cellHeight: Theme.dp(42); cacheBuffer: Theme.dp(200)
                        model: panel.activeTab === "glyphs" ? (panel.showAllGlyphs ? panel.charset : panel.charset.slice(0, 128)) : []
                        ScrollBar.vertical: UiScrollBar {}
                        delegate: Rectangle {
                            id: gCell
                            width: glyphGrid.cellWidth - Theme.dp(4); height: glyphGrid.cellHeight - Theme.dp(4); radius: Theme.radiusSm
                            color: gHover.containsMouse ? Theme.focusBlueSoft : Theme.e1
                            border.width: Theme.hairline(); border.color: gHover.containsMouse ? Theme.focusBlueBorder : Theme.borderSubtle
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            property string glyphChar: String.fromCodePoint(modelData)
                            property string hexCode: "U+" + modelData.toString(16).toUpperCase().padStart(4, "0")
                            FontPreview { anchors.fill: parent; anchors.margins: Theme.dp(2); faceId: panel.activeFaceId; text: gCell.glyphChar; fontSize: 20; color: Theme.previewColor; variation: panel.variationStr; centerAlign: true }
                            MouseArea {
                                id: gHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: panel.hoveredGlyphHex = gCell.hexCode
                                onExited: if (panel.hoveredGlyphHex === gCell.hexCode) panel.hoveredGlyphHex = ""
                                onClicked: Backend.copyText(gCell.glyphChar, Theme.t("glyph.copied", "已复制“{ch}”", { ch: gCell.glyphChar }) + " (" + gCell.hexCode + ")")
                            }
                        }
                    }

                    UiEmptyState {
                        visible: !panel.charset || panel.charset.length === 0
                        Layout.fillWidth: true; Layout.preferredHeight: Theme.dp(220)
                        showCard: false; iconName: "type"
                        title: Theme.t("qt.detail.noGlyphs", "当前字重暂无可展示的字符集数据")
                    }
                }

                // ==================== TAB 3: INFO & ORGANIZATION ====================
                ColumnLayout {
                    visible: panel.activeTab === "info"
                    Layout.fillWidth: true; spacing: Theme.dp(14)

                    // Collections Membership (NEW one-click toggle + inline create)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(6)
                        SecTitle { text: Theme.t("qt.detail.collections", "所属分组") }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: Backend.collectionList
                                delegate: SmallBtn {
                                    required property var modelData
                                    readonly property bool inCol: (panel.meta.collections || []).indexOf(modelData.name) >= 0
                                    label: (inCol ? "✓ " : "+ ") + modelData.name
                                    active: inCol
                                    onClicked: {
                                        if (inCol) Backend.removeFamiliesFromCollection(modelData.name, [panel.familyName])
                                        else Backend.addFamiliesToCollection(modelData.name, [panel.familyName])
                                    }
                                }
                            }
                            Rectangle {
                                width: Theme.dp(116); height: Theme.dp(24); radius: Theme.radiusSm
                                color: newDetColIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                                border.width: Theme.hairline(); border.color: newDetColIn.activeFocus ? Theme.focusBlue : Theme.border
                                TextInput {
                                    id: newDetColIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); clip: true
                                    onAccepted: {
                                        var v = text.trim()
                                        if (v) { Backend.addFamiliesToCollection(v, [panel.familyName]); text = "" }
                                    }
                                    Text { visible: !newDetColIn.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("qt.detail.newColPlaceholder", "+ 新建分组…"); color: Theme.textTertiary; font: newDetColIn.font }
                                }
                            }
                        }
                    }

                    // Snapshot Quick Toggles
                    ColumnLayout {
                        visible: Backend.snapshotList.length > 0; Layout.fillWidth: true; spacing: Theme.dp(5)
                        SecTitle { text: Theme.t("qt.detail.snapSwitch", "快照成员开关") }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: Backend.snapshotList
                                delegate: SmallBtn {
                                    property bool inSnap: (panel.meta.snapshots || []).indexOf(modelData.name) >= 0
                                    label: (inSnap ? "✓ " : "+ ") + modelData.name; active: inSnap
                                    onClicked: Backend.toggleFamilyInSnapshot(modelData.name, panel.familyName)
                                }
                            }
                        }
                    }

                    // Tags editor
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(6)
                        SecTitle { text: Theme.t("detail.tags", "标签") }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: panel.meta.tags || []
                                delegate: Rectangle {
                                    id: dtPill
                                    property string dotHex: { var _r = Backend.tagRev; var c = Backend.tagColor(modelData); return c ? Theme.tagColorHex(c) : "" }
                                    height: Theme.dp(23); width: chipRow.implicitWidth + Theme.dp(12); radius: Theme.dp(5); color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border
                                    RowLayout {
                                        id: chipRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                                        Rectangle { visible: dtPill.dotHex.length > 0; implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); radius: implicitWidth / 2; color: dtPill.dotHex || "transparent" }
                                        Text { text: "#" + modelData; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                        Rectangle {
                                            implicitWidth: Theme.dp(14); implicitHeight: Theme.dp(14); radius: Theme.radiusXs
                                            color: rmTagMa.containsMouse ? Theme.e3 : "transparent"
                                            LucideIcon { anchors.centerIn: parent; name: "x"; size: Theme.dp(9); strokeWidth: 2.2; color: rmTagMa.containsMouse ? Theme.textPrimary : Theme.textTertiary }
                                            MouseArea {
                                                id: rmTagMa; anchors.fill: parent; anchors.margins: -Theme.dp(2); hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: Backend.setFamilyTags(panel.familyName, (panel.meta.tags || []).filter(function(t) { return t !== modelData }))
                                            }
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                width: Theme.dp(116); height: Theme.dp(23); radius: Theme.dp(5)
                                color: addTagInput.activeFocus ? Theme.surfaceRaised : Theme.e1
                                border.width: Theme.hairline(); border.color: addTagInput.activeFocus ? Theme.focusBlue : Theme.border
                                TextInput {
                                    id: addTagInput; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                    onAccepted: {
                                        var v = text.trim().toLowerCase()
                                        if (v) {
                                            var cur = (panel.meta.tags || []).slice()
                                            if (cur.indexOf(v) < 0) cur.push(v)
                                            Backend.setFamilyTags(panel.familyName, cur); Backend.playSound("tag-add"); text = ""
                                        }
                                    }
                                    Text { visible: !addTagInput.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("tag.addPlaceholder", "添加标签…"); color: Theme.textTertiary; font: addTagInput.font }
                                }
                            }
                        }
                    }

                    // Manual Copyright Status Override & Expiry Date + License Card
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(6)
                        SecTitle { text: Theme.t("detail.copyrightStatus", "版权状态") }
                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(5)
                            Repeater {
                                model: {
                                    var _r = Theme.localeRev
                                    return [
                                        { key: "auto", text: Theme.t("copyright.auto", "自动识别") },
                                        { key: "free_commercial", text: Theme.t("copyright.free_commercial", "商用免费") },
                                        { key: "free_personal", text: Theme.t("copyright.free_personal", "个人免费") },
                                        { key: "timelimited", text: Theme.t("copyright.timelimitedChip", "已购买（到期日期）") }
                                    ]
                                }
                                delegate: SmallBtn {
                                    required property var modelData
                                    label: modelData.text; active: panel.ovr === modelData.key
                                    onClicked: Backend.setCopyrightStatus(panel.familyName, modelData.key)
                                }
                            }
                        }
                        RowLayout {
                            visible: panel.ovr === "timelimited"; Layout.fillWidth: true; spacing: Theme.dp(6)
                            Text { text: Theme.t("copyright.expiryDate", "到期日期"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            Rectangle {
                                Layout.preferredWidth: Theme.dp(116); implicitHeight: Theme.dp(24); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: expIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                                border.width: Theme.hairline(); border.color: expIn.activeFocus ? Theme.focusBlue : (panel.cpyExpired ? Theme.expiryRed : Theme.border)
                                TextInput {
                                    id: expIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); verticalAlignment: TextInput.AlignVCenter
                                    color: panel.cpyExpired ? Theme.expiryRed : Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10)
                                    onEditingFinished: {
                                        if (panel.syncingInputs || !panel.familyName || panel.editingFamily !== panel.familyName) return
                                        var v = text.trim()
                                        if (v !== (panel.meta.copyrightExpiry || "")) Backend.setCopyrightExpiry(panel.familyName, v)
                                    }
                                    Text { visible: !expIn.text; anchors.verticalCenter: parent.verticalCenter; text: "YYYY-MM-DD"; color: Theme.textTertiary; font: expIn.font }
                                }
                            }
                            Text { visible: !panel.meta.copyrightExpiry; text: Theme.t("copyright.expiryForever", "留空 = 永久"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            UiBtn { visible: !!panel.meta.copyrightExpiry; iconName: "x"; ghost: true; btnHeight: 20; hPad: 0; iconSize: 11; hintText: Theme.t("copyright.clearExpiry", "清除到期日期"); onClicked: Backend.setCopyrightExpiry(panel.familyName, "") }
                            Item { Layout.fillWidth: true }
                        }
                        Text { visible: panel.cpyExpired; text: Theme.t("copyright.expired", "版权已到期"); color: Theme.expiryRed; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }

                        Rectangle {
                            id: licCard
                            property bool hasManual: panel.ovr !== "auto"
                            property string rawLicText: panel.meta.license || panel.meta.licenseNote || ""
                            visible: hasManual || rawLicText.length > 0 || !!panel.meta.licenseUrl
                            Layout.fillWidth: true; implicitHeight: licCol.implicitHeight + Theme.dp(18); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                            ColumnLayout {
                                id: licCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(9); spacing: Theme.dp(5)
                                RowLayout {
                                    Layout.fillWidth: true; spacing: Theme.dp(6)
                                    LucideIcon { name: "scale"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.copyrightFg(panel.cpyClass, panel.cpyExpired); Layout.alignment: Qt.AlignVCenter }
                                    Text {
                                        text: licCard.hasManual
                                            ? Theme.copyrightBadgeLabel(panel.cpyClass, panel.ovr, panel.meta.copyrightExpiry || "", panel.cpyExpired)
                                            : Theme.autoLicenseLabel(panel.meta.autoCopyrightClass || panel.cpyClass)
                                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium
                                        Layout.fillWidth: true; elide: Text.ElideRight; Layout.alignment: Qt.AlignVCenter
                                    }
                                    UiBtn { visible: !!panel.meta.licenseUrl; iconName: "external-link"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: Theme.t("license.openPage", "打开许可页面"); onClicked: WinHelper.openExternalUrl(panel.meta.licenseUrl) }
                                }
                                Text {
                                    visible: licCard.hasManual && (licCard.rawLicText.length > 0 || !!panel.meta.licenseUrl)
                                    text: Theme.t("copyright.autoWithText", "自动识别：{text}", { text: Theme.autoLicenseLabel(panel.meta.autoCopyrightClass || "unknown") })
                                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.fillWidth: true
                                }
                                Text {
                                    visible: licCard.rawLicText.length > 0
                                    text: (panel.licenseExpanded || licCard.rawLicText.length <= 180) ? licCard.rawLicText : (licCard.rawLicText.slice(0, 180) + "… " + Theme.t("license.more", "展开"))
                                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true
                                    MouseArea { anchors.fill: parent; enabled: licCard.rawLicText.length > 180; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: panel.licenseExpanded = !panel.licenseExpanded }
                                }
                                Text { text: Theme.t("license.disclaimer", "基于内嵌元数据的尽力解读，不构成法律意见"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                        }
                    }

                    // Conflict Files Warning
                    Rectangle {
                        visible: !!(panel.meta.conflictPaths && panel.meta.conflictPaths.length > 0)
                        Layout.fillWidth: true; implicitHeight: confCol.implicitHeight + Theme.dp(16); radius: Theme.radiusSm; color: Theme.amberBg; border.width: Theme.hairline(); border.color: Theme.amberBorder
                        ColumnLayout {
                            id: confCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(9); spacing: Theme.dp(5)
                            RowLayout {
                                Layout.fillWidth: true; spacing: Theme.dp(5)
                                LucideIcon { name: "alert-triangle"; size: Theme.dp(12); color: Theme.starAmber; Layout.alignment: Qt.AlignVCenter }
                                Text { text: Theme.t("detail.conflictTitle", "名称冲突") + " (" + (panel.meta.conflictPaths ? panel.meta.conflictPaths.length : 0) + ")"; color: Theme.starAmber; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }
                            }
                            Repeater {
                                model: panel.meta.conflictPaths || []
                                delegate: RowLayout {
                                    Layout.fillWidth: true; spacing: Theme.dp(4)
                                    LucideIcon { name: "chevron-right"; size: Theme.dp(10); color: Theme.starAmber; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(2) }
                                    Text {
                                        text: modelData; color: Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5); wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: WinHelper.openPathInExplorer(modelData) }
                                    }
                                }
                            }
                        }
                    }

                    // Persistent Note editor
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(4)
                        SecTitle { text: Theme.t("detail.notes", "备注") }
                        Rectangle {
                            Layout.fillWidth: true; height: Theme.dp(62); radius: Theme.radiusSm
                            color: noteEdit.activeFocus ? Theme.surfaceRaised : Theme.e1
                            border.width: Theme.hairline(); border.color: noteEdit.activeFocus ? Theme.focusBlue : Theme.border
                            TextEdit {
                                id: noteEdit; anchors.fill: parent; anchors.margins: Theme.dp(8); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); wrapMode: TextEdit.Wrap
                                onEditingFinished: {
                                    if (panel.syncingInputs || !panel.familyName || panel.editingFamily !== panel.familyName) return
                                    if (text !== (panel.meta.note || "")) Backend.setFamilyNote(panel.familyName, text)
                                }
                            }
                        }
                    }

                    // File & Session Actions
                    Flow {
                        Layout.fillWidth: true; spacing: Theme.dp(5)
                        SmallBtn {
                            visible: !panel.isSystemFamily
                            label: panel.meta.sessionActive ? Theme.t("qt.detail.sessionOn", "● 临时启用中") : Theme.t("side.activatedUntilClose", "启用至关闭"); active: !!panel.meta.sessionActive; enabledBtn: !Backend.busy
                            onClicked: Backend.activateFamiliesSession([panel.familyName])
                        }
                        SmallBtn {
                            label: Theme.t("qt.detail.exportZip", "导出 ZIP"); enabledBtn: !Backend.busy
                            onClicked: {
                                var dst = WinHelper.pickSaveFile(panel.hostWindow, Theme.t("menu.exportFamilyTitle", "导出 {name} —— 保存为 ZIP 文件", { name: panel.familyName }), panel.familyName + ".zip", "ZIP (*.zip)", "*.zip")
                                if (dst) Backend.exportFamilyZip(panel.familyName, dst)
                            }
                        }
                        SmallBtn {
                            label: Theme.t("qt.detail.exportSingle", "导出单字重")
                            onClicked: {
                                var f = panel.activeFace; if (!f) return
                                var base = panel.fileNameOf(f.path) || (panel.familyName + "." + f.format)
                                var dst = WinHelper.pickSaveFile(panel.hostWindow, Theme.t("menu.exportFontFile", "导出字体文件"), base, "Font (*." + f.format + ")", "*." + f.format)
                                if (dst) Backend.exportSingleFace(f.id, dst)
                            }
                        }
                    }

                    // Technical, Charset, Info Files & Copyright Metadata
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: metaCol.implicitHeight + Theme.dp(20); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                        ColumnLayout {
                            id: metaCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(10); spacing: Theme.dp(5)
                            property var f: panel.activeFace
                            SecTitle { text: Theme.t("qt.detail.metaHeading", "技术与版权元数据") }
                            MetaLine {
                                readonly property string effectivePs: (panel.matchedInstance && panel.matchedInstance.postscriptName) ? panel.matchedInstance.postscriptName : (metaCol.f ? metaCol.f.postscriptName : "")
                                text: "PostScript: " + (effectivePs || "-"); elide: Text.ElideRight; font.family: Theme.fontMono
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (parent.effectivePs) Backend.copyText(parent.effectivePs, Theme.t("toast.copied", "已复制{what}", { what: " PostScript" })) }
                            }
                            MetaLine {
                                font.family: Theme.fontMono
                                text: Theme.t("detail.format", "格式") + ": " + (metaCol.f ? metaCol.f.format.toUpperCase() : "-") + "  ·  " + Theme.t("detail.glyphs", "字形") + ": " + (metaCol.f ? metaCol.f.glyphCount : 0) + "  ·  " + Theme.t("detail.fileSize", "文件大小") + ": " + Theme.formatBytes(panel.meta.totalSize || (metaCol.f ? metaCol.f.fileSize : 0))
                            }
                            MetaLine { visible: (panel.meta.charsetTotal || 0) > 0; font.family: Theme.fontMono; text: Theme.t("detail.charset", "字符集") + ": " + Theme.t("detail.charsetValue", "{total} 字符 · 汉字 {han}", { total: panel.meta.charsetTotal || 0, han: panel.meta.hanCount || 0 }) }
                            MetaLine { visible: !!panel.meta.foundry; text: Theme.t("detail.foundry", "字体厂商") + ": " + (panel.meta.foundry || ""); wrapMode: Text.Wrap }
                            MetaLine { visible: !!(metaCol.f && metaCol.f.scripts && metaCol.f.scripts.length > 0); text: Theme.t("detail.scripts", "文字系统") + ": " + ((metaCol.f && metaCol.f.scripts) ? metaCol.f.scripts.join(" · ") : ""); wrapMode: Text.Wrap }
                            ColumnLayout {
                                visible: !!(panel.meta.infoFiles && panel.meta.infoFiles.length > 0); Layout.fillWidth: true; spacing: Theme.dp(3)
                                Text { text: Theme.t("qt.detail.infoFiles", "目录内授权 / 说明文件（点击打开）:"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                                Flow {
                                    Layout.fillWidth: true; spacing: Theme.dp(4)
                                    Repeater { model: panel.meta.infoFiles || []; delegate: SmallBtn { label: panel.fileNameOf(modelData); onClicked: WinHelper.openLocalFile(modelData) } }
                                }
                            }
                            MetaLine { visible: !!(panel.meta.licenseNote || panel.meta.license || panel.meta.copyright); text: panel.meta.licenseNote || panel.meta.license || panel.meta.copyright || ""; color: Theme.textTertiary; wrapMode: Text.Wrap }
                            MetaLine {
                                visible: !!panel.meta.licenseUrl; text: Theme.t("license.openPage", "打开许可页面") + " ↗ " + (panel.meta.licenseUrl || ""); color: Theme.focusBlue; elide: Text.ElideRight
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: WinHelper.openExternalUrl(panel.meta.licenseUrl) }
                            }
                            Text {
                                text: metaCol.f ? metaCol.f.path : ""; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5); wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (metaCol.f && metaCol.f.path) WinHelper.openPathInExplorer(metaCol.f.path) }
                            }
                        }
                    }

                    // Move to Trash (confirmed)
                    UiBtn {
                        visible: !panel.isSystemFamily
                        Layout.fillWidth: true; btnHeight: 32; danger: true; label: Theme.t("qt.detail.trashBtn", "将此字族移入回收站")
                        onClicked: {
                            var target = panel.familyName
                            panel.requestConfirm(
                                Theme.t("menu.moveToTrash", "移到回收站"),
                                Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。"),
                                Theme.t("trashConfirm.confirm", "移到回收站"),
                                function() { panel.closeRequested(); Backend.trashFamilies([target]); Backend.playSound("trash") })
                        }
                    }
                }
            }
        }
    }
}
