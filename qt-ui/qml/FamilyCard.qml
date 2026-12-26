import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: card

    property string familyName: ""
    property string displayName: ""
    property string format: ""
    property string copyrightClass: ""
    property string source: ""
    property int faceCount: 0
    property int presetCount: 0
    property int activeCount: 0
    property bool allActive: false
    property bool anyActive: false
    property bool favorite: false
    property int rating: 0
    property bool isVariable: false
    property string primaryFaceId: ""
    property var tags: []
    property bool sessionActive: false
    property bool hasConflict: false
    property int brokenFaces: 0
    property bool copyrightExpired: false

    property string sampleText: ""
    property int previewSize: 32
    property bool selected: false
    property bool allowInlineExpand: true

    property bool expanded: false
    property var expandedFaces: []
    property var expandedRows: []
    property string hoveredFaceId: ""
    property string hoveredVariation: ""
    property string hoveredRowKey: ""
    property string copiedRowKey: ""

    readonly property var applyTargets: [
        { lbl: "PS",  app: "photoshop",   name: "Photoshop",   minW: 28 },
        { lbl: "AI",  app: "illustrator", name: "Illustrator", minW: 28 },
        { lbl: "CDR", app: "coreldraw",   name: "CorelDRAW",   minW: 34 }
    ]

    readonly property bool partialActive: activeCount > 0 && activeCount < faceCount
    readonly property bool canExpand: faceCount > 1 || presetCount > 0
    readonly property string effectiveSample: sampleText.trim().length > 0 ? sampleText : displayName
    readonly property string activePreviewFaceId: hoveredFaceId.length > 0 ? hoveredFaceId : primaryFaceId
    readonly property string activePreviewVariation: hoveredVariation
    property bool multiChecked: { var _c = Backend.selectionCount; return Backend.isSelected(card.familyName) }

    signal clickedFamily(string name, int modifiers)
    signal contextMenuRequested(string name, real gx, real gy, string faceId)
    signal dragStarted(string name, real gx, real gy)
    signal dragMoved(real gx, real gy)
    signal dragEnded(real gx, real gy, bool canceled)

    function clearHoverPreview() {
        card.hoveredRowKey = ""
        card.hoveredFaceId = ""
        card.hoveredVariation = ""
    }
    function buildExpandedRows(faces) {
        var rows = []
        if (!faces) return rows
        for (var i = 0; i < faces.length; ++i) {
            var f = faces[i]
            if (!f) continue
            if (f.instances && f.instances.length > 0) {
                for (var j = 0; j < f.instances.length; ++j) {
                    var inst = f.instances[j]
                    rows.push({
                        rowKey: f.id + "@" + (inst.variation || j),
                        id: f.id,
                        style: inst.name || f.style,
                        variation: inst.variation || "",
                        coordLabel: inst.coordLabel || "",
                        postscriptName: inst.postscriptName || "",
                        active: !!f.active,
                        source: f.source || "",
                        isPreset: true
                    })
                }
            } else {
                rows.push({
                    rowKey: f.id,
                    id: f.id,
                    style: f.style || "",
                    variation: "",
                    coordLabel: "",
                    postscriptName: f.postscriptName || "",
                    active: !!f.active,
                    source: f.source || "",
                    isPreset: false
                })
            }
        }
        return rows
    }
    function refreshExpandedRows() {
        card.expandedFaces = Backend.familyFaces(card.familyName)
        card.expandedRows = card.buildExpandedRows(card.expandedFaces)
    }
    function prefetchExpandedFaces() {
        if (!previewItem || !card.expandedRows || card.expandedRows.length <= 1) return
        var entries = []
        for (var i = 0; i < card.expandedRows.length; ++i) {
            var r = card.expandedRows[i]
            if (r && r.id) entries.push({ faceId: r.id, variation: r.variation || "" })
        }
        if (entries.length > 0) previewItem.prefetchEntries(entries)
    }
    function toggleExpand() {
        if (!card.canExpand) return
        if (!card.expanded) { card.refreshExpandedRows(); card.expanded = true; card.prefetchExpandedFaces() }
        else { card.expanded = false; card.clearHoverPreview() }
    }
    function tagColorFor(tagName) {
        var c = Backend.tagColor(tagName)
        return c ? Theme.tagColorHex(c) : ""
    }

    onFamilyNameChanged: {
        if (card.expanded) card.expanded = false
        if (card.hoveredRowKey.length > 0 || card.hoveredFaceId.length > 0 || card.hoveredVariation.length > 0) card.clearHoverPreview()
        if (card.expandedFaces.length > 0) card.expandedFaces = []
        if (card.expandedRows.length > 0) card.expandedRows = []
    }
    onEffectiveSampleChanged: if (card.expanded || facePopover.visible) Qt.callLater(card.prefetchExpandedFaces)
    onPreviewSizeChanged: if (card.expanded || facePopover.visible) Qt.callLater(card.prefetchExpandedFaces)
    onActiveCountChanged: if (card.expanded || facePopover.visible) card.refreshExpandedRows()

    implicitHeight: mainCol.implicitHeight + Theme.dp(26)
    radius: Theme.radius
    color: selected ? Theme.cardSelected : (multiChecked ? Theme.focusBlueSoft : (cardHover.hovered ? Theme.cardHover : Theme.cardBg))
    border.width: selected ? Math.max(Theme.hairline() * 1.5, 1.0) : Theme.hairline()
    border.color: selected ? Theme.focusBlueBorder : (multiChecked ? Theme.focusBlueBorder : (cardHover.hovered ? Theme.borderHover : Theme.border))
    opacity: (anyActive || source === "system") ? 1.0 : 0.92
    Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

    // Dark-mode subtle top-edge light rim on hover/selection
    Rectangle {
        visible: Theme.dark && (cardHover.hovered || card.selected)
        anchors.top: parent.top; anchors.topMargin: Theme.hairline()
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: card.radius; anchors.rightMargin: card.radius
        height: Theme.hairline()
        color: card.selected ? Theme.edgeHighlightStrong : Theme.edgeHighlight
    }

    // Light-mode two-layer elevation shadow (ambient + direct, pure QML)
    Rectangle {
        z: -1
        visible: !Theme.dark
        anchors.fill: parent
        anchors.topMargin: Theme.dp(2)
        anchors.bottomMargin: -Theme.dp(cardHover.hovered || card.selected ? 4 : 2)
        anchors.leftMargin: Theme.dp(2)
        anchors.rightMargin: Theme.dp(2)
        radius: card.radius
        color: Theme.shadowSoft
    }
    Rectangle {
        z: -1
        visible: !Theme.dark && (cardHover.hovered || card.selected)
        anchors.fill: parent
        anchors.topMargin: Theme.dp(1)
        anchors.bottomMargin: -Theme.dp(2)
        anchors.leftMargin: Theme.dp(1)
        anchors.rightMargin: Theme.dp(1)
        radius: card.radius
        color: Theme.shadowDirect
    }

    // Crisp left cobalt selection indicator
    Rectangle {
        visible: card.selected
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.dp(8)
        anchors.bottomMargin: Theme.dp(8)
        anchors.leftMargin: Theme.dp(2)
        width: Theme.dp(3)
        radius: Theme.dp(1.5)
        color: Theme.focusBlue
    }

    HoverHandler { id: cardHover }
    Timer { id: hoverClearTimer; interval: 45; onTriggered: if (!stylesAreaHover.hovered && !popAreaHover.hovered) card.clearHoverPreview() }
    Timer { id: copiedResetTimer; interval: 1400; onTriggered: card.copiedRowKey = "" }

    // Shared zero-flicker style / VF preset row (used in both inline expansion & multi-column popover)
    component FaceRow: Item {
        id: fRow
        property var faceData: ({})
        property bool showExtras: true
        implicitHeight: Theme.dp(28)
        readonly property string rowKey: faceData.rowKey || faceData.id || ""
        readonly property bool isHot: card.hoveredRowKey === rowKey && rowKey.length > 0
        readonly property bool isCopied: card.copiedRowKey === rowKey && rowKey.length > 0

        HoverHandler {
            onHoveredChanged: if (hovered) {
                hoverClearTimer.stop()
                if (card.hoveredRowKey !== fRow.rowKey) {
                    card.hoveredRowKey = fRow.rowKey
                    card.hoveredFaceId = fRow.faceData.id || ""
                    card.hoveredVariation = fRow.faceData.variation || ""
                }
            }
        }
        Rectangle {
            anchors.fill: parent; anchors.topMargin: Theme.dp(1); anchors.bottomMargin: Theme.dp(1)
            radius: Theme.dp(fRow.showExtras ? 5 : 4); color: fRow.isHot ? Theme.e2 : "transparent"
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                onClicked: function(m) {
                    m.accepted = true
                    if (m.button === Qt.RightButton) {
                        var gp = mapToItem(null, m.x, m.y)
                        var fid = (fRow.faceData && fRow.faceData.id) ? fRow.faceData.id : ""
                        if (!fRow.showExtras && facePopover.visible) facePopover.close()
                        card.contextMenuRequested(card.familyName, gp.x, gp.y, fid)
                        return
                    }
                    if (fRow.showExtras) { card.copiedRowKey = fRow.rowKey; copiedResetTimer.restart() }
                    Backend.copyText(card.familyName + " " + fRow.faceData.style, Theme.t("toast.copied", "已复制{what}", { what: " " + card.familyName + " " + fRow.faceData.style }))
                }
            }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: Theme.dp(fRow.showExtras ? 10 : 8); anchors.rightMargin: Theme.dp(fRow.showExtras ? 8 : 6); spacing: Theme.dp(fRow.showExtras ? 8 : 6)
                Rectangle { implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: fRow.faceData.active ? Theme.activeGreen : Theme.textDisabled }
                Text {
                    text: fRow.faceData.style || ""; color: fRow.isHot ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                    font.weight: (fRow.showExtras && fRow.isHot) ? Font.Medium : Font.Normal; Layout.alignment: Qt.AlignVCenter; elide: Text.ElideRight
                    Layout.fillWidth: !fRow.showExtras; Layout.maximumWidth: fRow.showExtras ? Theme.dp(220) : 10000
                }
                Rectangle {
                    visible: fRow.showExtras && !!fRow.faceData.isPreset && !!fRow.faceData.coordLabel
                    implicitHeight: Theme.dp(16); implicitWidth: coordLbl.implicitWidth + Theme.dp(8); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(3)
                    color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    Text { id: coordLbl; anchors.centerIn: parent; text: fRow.faceData.coordLabel || ""; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
                }
                RowLayout {
                    visible: fRow.showExtras
                    spacing: Theme.dp(3)
                    opacity: fRow.isCopied ? 1.0 : 0.0
                    Layout.alignment: Qt.AlignVCenter
                    Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                    LucideIcon { name: "check"; size: Theme.dp(11); strokeWidth: 2.2; color: Theme.activeGreen; Layout.alignment: Qt.AlignVCenter }
                    Text { text: Theme.t("copy.done", "已复制"); color: Theme.activeGreen; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                }
                Item { visible: fRow.showExtras; Layout.fillWidth: true; implicitHeight: 1 }
                RowLayout {
                    spacing: Theme.dp(4)
                    Layout.alignment: Qt.AlignVCenter
                    Repeater {
                        model: card.applyTargets
                        delegate: Rectangle {
                            id: appBtn
                            required property var modelData
                            readonly property bool isRunning: modelData.app === "photoshop"
                                ? Backend.psRunning
                                : (modelData.app === "illustrator" ? Backend.aiRunning : Backend.cdrRunning)
                            readonly property bool isHotBtn: appMa.containsMouse && !Backend.busy

                            implicitWidth: Math.max(Theme.dp(modelData.minW), appLbl.implicitWidth + Theme.dp(10))
                            implicitHeight: Theme.dp(20)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.dp(4)
                            opacity: Backend.busy ? 0.45 : 1.0
                            color: isRunning
                                ? (isHotBtn ? Theme.activeGreen : Theme.greenBg)
                                : (appMa.pressed && !Backend.busy ? Theme.e4 : (isHotBtn ? Theme.e3 : Theme.e1))
                            border.width: Theme.hairline()
                            border.color: isRunning ? Theme.activeGreen : (isHotBtn ? Theme.borderHover : Theme.border)
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

                            Text {
                                id: appLbl
                                anchors.centerIn: parent
                                text: appBtn.modelData.lbl
                                color: appBtn.isRunning
                                    ? (appBtn.isHotBtn ? (Theme.dark ? "#0b0b0b" : "#ffffff") : Theme.activeGreen)
                                    : (appBtn.isHotBtn ? Theme.textPrimary : Theme.textSecondary)
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                                font.weight: (appBtn.isRunning || appBtn.isHotBtn) ? Font.DemiBold : Font.Medium
                            }
                            MouseArea {
                                id: appMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Backend.busy ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    if (!Backend.busy && fRow.faceData && fRow.faceData.id) {
                                        if (fRow.faceData.isPreset)
                                            Backend.applyFaceInstanceToApp(fRow.faceData.id, appBtn.modelData.app, fRow.faceData.style || "", fRow.faceData.postscriptName || "")
                                        else
                                            Backend.applyFaceToApp(fRow.faceData.id, appBtn.modelData.app)
                                    }
                                }
                            }
                            ToolTip.visible: appMa.containsMouse
                            ToolTip.delay: 350
                            ToolTip.text: Theme.t("qt.card.applyToApp", "一键套用到 {app}", { app: appBtn.modelData.name }) + (appBtn.isRunning ? Theme.t("qt.card.running", "（运行中）") : "")
                        }
                    }
                }
                Rectangle {
                    visible: !fRow.faceData.isPreset && fRow.faceData.source !== "system"; implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                    color: eyeMa.containsMouse ? Theme.e3 : "transparent"
                    LucideIcon { anchors.centerIn: parent; name: fRow.faceData.active ? "eye" : "eye-off"; size: Theme.dp(12); color: fRow.faceData.active ? Theme.activeGreen : Theme.textTertiary }
                    MouseArea {
                        id: eyeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: function(m) {
                            m.accepted = true
                            Backend.setFaceActive(fRow.faceData.id, card.familyName, !fRow.faceData.active)
                        }
                    }
                    ToolTip.visible: eyeMa.containsMouse; ToolTip.delay: 450; ToolTip.text: fRow.faceData.active ? Theme.t("hint.faceToggleOn", "这个字重已启用，点击可停用") : Theme.t("hint.faceToggleOff", "这个字重未启用，点击可启用")
                }
            }
        }
    }

    component IconTip: Item {
        id: itip
        property string iconName: ""
        property color iconColor: Theme.textTertiary
        property string tip: ""
        implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(20); Layout.alignment: Qt.AlignVCenter
        LucideIcon { anchors.centerIn: parent; name: itip.iconName; size: Theme.dp(13); color: itip.iconColor }
        MouseArea { id: itMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
        ToolTip.visible: itMa.containsMouse; ToolTip.delay: 350; ToolTip.text: itip.tip
    }

    MouseArea {
        id: cardDragArea
        anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: isDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        property real pressGx: 0
        property real pressGy: 0
        property bool isDragging: false
        property bool suppressNextClick: false
        onPressed: function(m) {
            if (m.button === Qt.LeftButton) {
                var gp = mapToItem(null, m.x, m.y)
                pressGx = gp.x; pressGy = gp.y; isDragging = false; suppressNextClick = false
            }
        }
        onPositionChanged: function(m) {
            if (!(m.buttons & Qt.LeftButton)) return
            var gp = mapToItem(null, m.x, m.y)
            if (!isDragging) {
                var dx = gp.x - pressGx, dy = gp.y - pressGy
                if (Math.abs(dx) >= Theme.dp(10) || (dx * dx + dy * dy) >= Theme.dp(14) * Theme.dp(14)) {
                    isDragging = true
                    preventStealing = true
                    suppressNextClick = true
                    card.dragStarted(card.familyName, gp.x, gp.y)
                }
            } else {
                card.dragMoved(gp.x, gp.y)
            }
        }
        onReleased: function(m) {
            if (isDragging) {
                var gp = mapToItem(null, m.x, m.y)
                isDragging = false
                preventStealing = false
                card.dragEnded(gp.x, gp.y, false)
            }
        }
        onCanceled: {
            if (isDragging) {
                isDragging = false
                preventStealing = false
                card.dragEnded(0, 0, true)
            }
        }
        onClicked: function(m) {
            if (suppressNextClick) { suppressNextClick = false; return }
            if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); card.contextMenuRequested(card.familyName, gp.x, gp.y, "") }
            else card.clickedFamily(card.familyName, m.modifiers)
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(13); spacing: Theme.dp(9)

        // Card Header Row (calm resting state; progressive hover reveal + running app quick-apply)
        RowLayout {
            Layout.fillWidth: true; spacing: Theme.dp(7)

            // Multi-select checkbox (fades in smoothly on hover or during bulk selection)
            Rectangle {
                id: chkBox
                readonly property bool shown: card.multiChecked || cardHover.hovered || Backend.selectionCount > 0
                implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                color: card.multiChecked ? Theme.focusBlue : (chkMa.containsMouse ? Theme.e2 : "transparent")
                border.width: Theme.hairline(); border.color: card.multiChecked ? Theme.focusBlue : Theme.borderHover
                opacity: shown ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                LucideIcon { visible: card.multiChecked; anchors.centerIn: parent; name: "check"; size: Theme.dp(10); strokeWidth: 2.4; color: Theme.onPrimary }
                MouseArea { id: chkMa; anchors.fill: parent; anchors.margins: -Theme.dp(4); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleSelect(card.familyName) } }
            }

            // Active status dot
            Rectangle { visible: card.anyActive; implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: card.sessionActive ? Theme.focusBlue : Theme.activeGreen }

            // Family display name
            Text {
                text: card.displayName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold
                elide: Text.ElideRight; Layout.fillWidth: true; Layout.minimumWidth: Theme.dp(48); Layout.alignment: Qt.AlignVCenter
            }

            // Format / VAR metadata (quiet mono text for static formats; subtle cobalt pill only for VAR)
            Rectangle {
                visible: card.isVariable
                implicitHeight: Theme.dp(18); implicitWidth: varLbl.implicitWidth + Theme.dp(9); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                color: Theme.focusBlueSoft; border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                Text { id: varLbl; anchors.centerIn: parent; text: "VAR"; color: Theme.focusBlue; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); font.weight: Font.DemiBold }
            }
            Text {
                visible: !card.isVariable && card.format.length > 0
                text: card.format.toUpperCase()
                color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5); font.weight: Font.Medium
                Layout.alignment: Qt.AlignVCenter
            }

            // Broken faces indicator
            Rectangle {
                visible: card.brokenFaces > 0; implicitHeight: Theme.dp(18); implicitWidth: brkTxt.implicitWidth + Theme.dp(8); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4); color: Theme.amberBg
                Text { id: brkTxt; anchors.centerIn: parent; text: Theme.t("qt.card.brokenCount", "损坏 {count}", { count: card.brokenFaces }); color: Theme.starAmber; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
            }

            // Expandable styles / VF preset weights button
            Rectangle {
                visible: card.canExpand; implicitHeight: Theme.dp(22); implicitWidth: stRow.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(5)
                color: card.expanded ? Theme.focusBlueSoft : (stMa.containsMouse ? Theme.e2 : "transparent")
                border.width: (card.expanded || stMa.containsMouse) ? Theme.hairline() : 0
                border.color: card.expanded ? Theme.focusBlueBorder : Theme.border
                RowLayout {
                    id: stRow; anchors.centerIn: parent; spacing: Theme.dp(3)
                    LucideIcon { name: "chevron-right"; size: Theme.dp(11); color: card.expanded ? Theme.focusBlue : Theme.textTertiary; rotation: card.expanded ? 90 : 0; Layout.alignment: Qt.AlignVCenter; Behavior on rotation { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } } }
                    Text {
                        text: card.partialActive
                            ? Theme.t("card.stylesPartial", "{active}/{total} 已启用", { active: card.activeCount, total: card.faceCount })
                            : (card.presetCount > 0 && card.faceCount <= 2
                                ? Theme.tp("card.presetsCount", card.presetCount, "{count} 个预设字重")
                                : Theme.tp("card.stylesCount", card.faceCount, "{count} 种样式"))
                        color: card.expanded ? Theme.focusBlue : (card.partialActive ? Theme.activeGreen : Theme.textSecondary)
                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: function(m) {
                        m.accepted = true
                        if (card.allowInlineExpand) card.toggleExpand()
                        else { card.refreshExpandedRows(); card.prefetchExpandedFaces(); facePopover.open() }
                    }
                }
            }

            // Copyright badge pill
            Rectangle {
                implicitHeight: Theme.dp(18); implicitWidth: cpyTagTxt.implicitWidth + Theme.dp(9); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                color: Theme.copyrightBg(card.copyrightClass, card.copyrightExpired)
                Text { id: cpyTagTxt; anchors.centerIn: parent; text: Theme.copyrightLabel(card.copyrightClass, card.copyrightExpired); color: Theme.copyrightFg(card.copyrightClass, card.copyrightExpired); font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.Medium }
            }

            IconTip { visible: card.hasConflict; iconName: "alert-triangle"; iconColor: Theme.starAmber; tip: Theme.t("card.conflict", "与另一个已安装字体的名称冲突") }

            RowLayout {
                visible: card.rating > 0; spacing: Theme.dp(2); Layout.alignment: Qt.AlignVCenter
                LucideIcon { name: "star"; size: Theme.dp(11); filled: true; color: Theme.starAmber; Layout.alignment: Qt.AlignVCenter }
                Text { text: card.rating.toString(); color: Theme.starAmber; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
            }

            // Hover-revealed quick apply buttons for running design apps (PS / AI / CDR)
            RowLayout {
                visible: cardHover.hovered && !card.expanded && (Backend.psRunning || Backend.aiRunning || Backend.cdrRunning) && card.primaryFaceId.length > 0
                spacing: Theme.dp(3); Layout.alignment: Qt.AlignVCenter
                Repeater {
                    model: card.applyTargets
                    delegate: Rectangle {
                        id: quickAppBtn
                        required property var modelData
                        readonly property bool isRunning: modelData.app === "photoshop"
                            ? Backend.psRunning
                            : (modelData.app === "illustrator" ? Backend.aiRunning : Backend.cdrRunning)
                        readonly property bool isHot: qaMa.containsMouse && !Backend.busy
                        visible: isRunning
                        implicitWidth: Math.max(Theme.dp(modelData.minW), qaLbl.implicitWidth + Theme.dp(9))
                        implicitHeight: Theme.dp(20)
                        Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                        opacity: Backend.busy ? 0.45 : 1.0
                        color: isHot ? Theme.activeGreen : Theme.greenBg
                        border.width: Theme.hairline(); border.color: Theme.activeGreen
                        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                        Text {
                            id: qaLbl; anchors.centerIn: parent; text: quickAppBtn.modelData.lbl
                            color: quickAppBtn.isHot ? (Theme.dark ? "#0b0b0b" : "#ffffff") : Theme.activeGreen
                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: qaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Backend.busy ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: function(m) {
                                m.accepted = true
                                if (!Backend.busy && card.activePreviewFaceId) Backend.applyFaceToApp(card.activePreviewFaceId, quickAppBtn.modelData.app)
                            }
                        }
                        ToolTip.visible: qaMa.containsMouse; ToolTip.delay: 320
                        ToolTip.text: Theme.t("qt.card.applyToApp", "一键套用到 {app}", { app: quickAppBtn.modelData.name }) + Theme.t("qt.card.running", "（运行中）")
                    }
                }
            }

            // Compare icon button (always shown when in compare; hover-revealed otherwise)
            Rectangle {
                id: cmpBtn
                property bool inCmp: { var _c = Backend.compareCount; return Backend.isInCompare(card.familyName) }
                readonly property bool shown: inCmp || cardHover.hovered
                visible: shown
                implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(5)
                color: inCmp ? Theme.focusBlueSoft : (cmpCardMa.containsMouse ? Theme.e2 : "transparent")
                border.width: inCmp ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                LucideIcon { anchors.centerIn: parent; name: "columns-2"; size: Theme.dp(13); color: cmpBtn.inCmp ? Theme.focusBlue : (cmpCardMa.containsMouse ? Theme.textPrimary : Theme.textTertiary) }
                MouseArea { id: cmpCardMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleCompare(card.familyName) } }
                ToolTip.visible: cmpCardMa.containsMouse; ToolTip.delay: 400; ToolTip.text: cmpBtn.inCmp ? Theme.t("qt.card.removeCompare", "移出对比") : Theme.t("qt.card.addCompare", "加入对比")
            }

            // Favorite star button (always shown when favorited; hover-revealed otherwise)
            Rectangle {
                visible: card.favorite || cardHover.hovered
                implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(5); color: starMouse.containsMouse ? Theme.e2 : "transparent"
                LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: card.favorite; color: card.favorite ? Theme.starAmber : (starMouse.containsMouse ? Theme.textPrimary : Theme.textTertiary) }
                MouseArea {
                    id: starMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: function(m) { m.accepted = true; Backend.toggleFavorite(card.familyName, !card.favorite); Backend.playSound(!card.favorite ? "star-on" : "star-off") }
                }
                ToolTip.visible: starMouse.containsMouse; ToolTip.delay: 400; ToolTip.text: card.favorite ? Theme.t("detail.unfavorite", "取消收藏") : Theme.t("detail.favorite", "收藏")
            }

            IconTip { visible: card.source === "system"; implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); iconName: "lock"; tip: Theme.t("card.osManaged", "由操作系统管理 — 无法停用") }

            // Unified activation toggle switch (supports cobalt sessionActive)
            UiToggle {
                visible: card.source !== "system"
                pillW: 34; pillH: 18
                checked: card.anyActive
                onColor: card.sessionActive ? Theme.focusBlue : Theme.activeGreen
                onToggled: function(next) {
                    Backend.toggleFamilyActive(card.familyName, next)
                    Backend.playSound(next ? "toggle-on" : "toggle-off")
                }
            }
        }

        // Crisp 1:1 Physical-Pixel Rust Swash Font Preview (hero of the card)
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: Math.max(Theme.dp(50), Math.round(card.previewSize * 1.68)); clip: true
            FontPreview { id: previewItem; anchors.fill: parent; faceId: card.activePreviewFaceId; text: card.effectiveSample; fontSize: card.previewSize; color: Theme.previewColor; variation: card.activePreviewVariation }
            Rectangle {
                id: skelBar
                visible: !!(previewItem && previewItem.loading && !previewItem.ready); anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(parent.width * 0.52, Theme.dp(260)); height: Math.max(Theme.dp(18), card.previewSize * 0.62); radius: Theme.dp(5); color: Theme.e2
                SequentialAnimation on opacity {
                    running: skelBar.visible && !Theme.reduceMotion; loops: Animation.Infinite
                    NumberAnimation { from: 0.45; to: 0.9; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.9; to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                }
            }
        }

        // Inline tags strip
        Flow {
            visible: !!(card.tags && card.tags.length > 0); Layout.fillWidth: true; spacing: Theme.dp(4)
            Repeater {
                model: card.tags ? card.tags.slice(0, 8) : []
                delegate: Rectangle {
                    id: tagPill; property string dotHex: { var _r = Backend.tagRev; return card.tagColorFor(modelData) }
                    height: Theme.dp(18); width: tagRow.implicitWidth + Theme.dp(10); radius: Theme.dp(4); color: Theme.e2
                    RowLayout {
                        id: tagRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                        Rectangle { visible: tagPill.dotHex.length > 0; implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: tagPill.dotHex || "transparent" }
                        Text { text: "#" + modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                    }
                }
            }
        }

        // Inline expanded styles / VF preset weights list (smooth clipped height + continuous HoverHandler)
        Item {
            id: expandWrap
            Layout.fillWidth: true; clip: true; visible: implicitHeight > 0.5
            implicitHeight: (card.allowInlineExpand && card.expanded && card.expandedRows.length > 0) ? stylesInner.implicitHeight : 0
            opacity: (card.allowInlineExpand && card.expanded) ? 1.0 : 0.0
            Behavior on implicitHeight { NumberAnimation { duration: Theme.motionBase; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: stylesInner; anchors.left: parent.left; anchors.right: parent.right; spacing: 0
                HoverHandler { id: stylesAreaHover; onHoveredChanged: if (hovered) hoverClearTimer.stop(); else hoverClearTimer.restart() }
                Item {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(8)
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; height: Theme.hairline(); color: Theme.border }
                }
                Repeater {
                    model: (card.allowInlineExpand && (card.expanded || expandWrap.implicitHeight > 0.5)) ? card.expandedRows : []
                    delegate: FaceRow { Layout.fillWidth: true; faceData: modelData; showExtras: true }
                }
            }
        }
    }

    // Anchored face popup for multi-column grid cards
    Popup {
        id: facePopover
        x: Theme.dp(12); y: Theme.dp(38)
        width: Math.min(card.width - Theme.dp(24), Theme.dp(360))
        height: Math.min(Theme.dp(280), facePopList.contentHeight + Theme.dp(14))
        padding: Theme.dp(5); closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            var popH = Math.min(Theme.dp(280), facePopList.contentHeight + Theme.dp(14))
            var gp = card.mapToItem(null, 0, Theme.dp(38))
            var winH = Overlay.overlay ? Overlay.overlay.height : 800
            y = (gp.y + popH > winH - Theme.dp(12)) ? Math.max(-gp.y + Theme.dp(12), Theme.dp(30) - popH) : Theme.dp(38)
        }
        onClosed: card.clearHoverPreview()
        background: Rectangle {
            radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
        }
        contentItem: ListView {
            id: facePopList; clip: true; spacing: 0; model: card.expandedRows
            ScrollBar.vertical: UiScrollBar {}
            HoverHandler { id: popAreaHover; onHoveredChanged: if (hovered) hoverClearTimer.stop(); else hoverClearTimer.restart() }
            delegate: FaceRow { width: facePopList.width; faceData: modelData; showExtras: false }
        }
    }
}
