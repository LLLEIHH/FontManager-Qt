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
    property var featureOverrides: ({})
    property var charset: []
    property bool showAllGlyphs: false
    property string hoveredGlyphHex: ""
    property bool licenseExpanded: false

    readonly property string effectiveSample: sampleText.trim().length > 0 ? sampleText : (familyName || "永和九年 FontManager 0123")

    signal closeRequested()
    signal openCompare()
    signal requestConfirm(string title, string msg, string btnLabel, var callback)
    signal resizeStarted()
    signal resizeChanged(int widthDp)
    signal resizeCommitted(int widthDp)

    function reloadAll() {
        if (!familyName) {
            faces = []
            meta = ({})
            charset = []
            return
        }
        faces = Backend.familyFaces(familyName)
        meta = Backend.familyDetailMeta(familyName)
        if (selectedFaceIndex >= faces.length) selectedFaceIndex = 0
        resetAxes()
        featureOverrides = ({})
        loadCharset()
    }

    onFamilyNameChanged: {
        selectedFaceIndex = 0
        showAllGlyphs = false
        licenseExpanded = false
        bodyFlick.contentY = 0
        reloadAll()
    }

    Connections {
        target: Backend
        function onDetailMutated(name) {
            if (name === panel.familyName) {
                panel.faces = Backend.familyFaces(panel.familyName)
                panel.meta = Backend.familyDetailMeta(panel.familyName)
            }
        }
    }

    function currentFace() {
        if (!faces || faces.length === 0) return null
        var idx = Math.max(0, Math.min(selectedFaceIndex, faces.length - 1))
        return faces[idx]
    }

    function resetAxes() {
        var f = currentFace()
        var next = {}
        if (f && f.axes) {
            for (var i = 0; i < f.axes.length; ++i) {
                next[f.axes[i].tag] = f.axes[i].defaultVal
            }
        }
        axisValues = next
    }

    function loadCharset() {
        var f = currentFace()
        if (!f) {
            charset = []
            return
        }
        charset = Backend.faceCharset(f.id, 4096)
    }

    function variationQuery() {
        var parts = []
        for (var k in axisValues) {
            parts.push(k + ":" + Number(axisValues[k]).toFixed(1))
        }
        return parts.join(",")
    }

    function featuresQuery() {
        var parts = []
        for (var k in featureOverrides) {
            parts.push(k + ":" + (featureOverrides[k] ? "1" : "0"))
        }
        return parts.join(",")
    }

    function isFeatureOn(tag) {
        if (featureOverrides[tag] !== undefined) return !!featureOverrides[tag]
        return tag === "liga" || tag === "calt"
    }

    function toggleFeature(tag) {
        var copy = Object.assign({}, featureOverrides)
        copy[tag] = !isFeatureOn(tag)
        featureOverrides = copy
    }

    function fileNameOf(p) {
        if (!p) return ""
        var norm = p.replace(/\\/g, "/")
        var idx = norm.lastIndexOf("/")
        return idx >= 0 ? norm.slice(idx + 1) : norm
    }

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: Theme.hairline()
        color: resizeMa.containsMouse || resizeMa.pressed ? Theme.blueAccent : Theme.border
        z: 19
    }

    // Left-edge drag handle to resize DetailPanel width (double-click resets to 348dp)
    Item {
        id: resizeHandle
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: Theme.dp(10)
        z: 20

        Rectangle {
            anchors.fill: parent
            opacity: resizeMa.pressed ? 0.24 : (resizeMa.containsMouse ? 0.14 : 0.0)
            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.blueAccent }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        LucideIcon {
            anchors.centerIn: parent
            name: "grip-vertical"
            size: Theme.dp(12)
            strokeWidth: 1.5
            color: resizeMa.pressed ? Theme.textPrimary : Theme.textTertiary
            opacity: resizeMa.containsMouse || resizeMa.pressed ? 0.95 : 0.0
            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
        }

        MouseArea {
            id: resizeMa
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeHorCursor

            property real startSceneX: 0
            property real startWidthDp: 348
            property int lastWidthDp: 348
            property bool dragged: false

            onPressed: function(mouse) {
                startSceneX = mapToItem(null, mouse.x, 0).x
                startWidthDp = panel.width / Math.max(0.5, Theme.uiScale)
                lastWidthDp = Math.round(startWidthDp)
                dragged = false
                panel.resizeStarted()
            }

            onPositionChanged: function(mouse) {
                if (!pressed) return
                var curSceneX = mapToItem(null, mouse.x, 0).x
                var deltaPx = startSceneX - curSceneX
                if (Math.abs(deltaPx) > 1) dragged = true
                var maxDp = panel.hostWindow
                    ? Math.min(680, Math.round((panel.hostWindow.width * 0.62) / Math.max(0.5, Theme.uiScale)))
                    : 680
                var nextDp = Math.max(280, Math.min(maxDp, Math.round(startWidthDp + deltaPx / Math.max(0.5, Theme.uiScale))))
                if (nextDp !== lastWidthDp) {
                    lastWidthDp = nextDp
                    panel.resizeChanged(nextDp)
                }
            }

            onReleased: {
                panel.resizeCommitted(lastWidthDp)
            }

            onCanceled: {
                panel.resizeCommitted(lastWidthDp)
            }

            onDoubleClicked: {
                lastWidthDp = 348
                panel.resizeCommitted(348)
            }
        }

        ToolTip.visible: resizeMa.containsMouse && !resizeMa.pressed
        ToolTip.delay: 500
        ToolTip.text: "拖动调整详情栏宽度（双击恢复默认）"
    }

    component SmallBtn: Rectangle {
        property string label: ""
        property bool active: false
        property bool accentGreen: false
        property bool enabledBtn: true
        signal clicked()

        implicitHeight: Theme.dp(25)
        implicitWidth: sbTxt.implicitWidth + Theme.dp(14)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        color: active ? Theme.accentSoft : (accentGreen ? Theme.greenBg : (sbMa.containsMouse ? Theme.e3 : Theme.e2))
        border.width: Theme.hairline()
        border.color: accentGreen ? Theme.activeGreen : (active ? Theme.accent : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        Text {
            id: sbTxt
            anchors.centerIn: parent
            text: parent.label
            color: parent.accentGreen ? Theme.activeGreen : Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(10)
        }
        MouseArea {
            id: sbMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    Item {
        id: scrollHost
        anchors.fill: parent
        clip: true

        Flickable {
            id: bodyFlick
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: detailCol.implicitHeight + Theme.dp(28)

            ColumnLayout {
                id: detailCol
                x: Theme.dp(14)
                y: Theme.dp(14)
                width: Math.max(Theme.dp(220), bodyFlick.width - Theme.dp(28))
                spacing: Theme.dp(14)

            // Header + Copy Name + Favorite + Close
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                Text {
                    text: panel.familyName
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(16)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.copyText(panel.familyName, "已复制字族名：" + panel.familyName)
                    }
                }

                Rectangle {
                    implicitWidth: Theme.dp(26)
                    implicitHeight: Theme.dp(26)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: favMa.containsMouse ? Theme.e3 : Theme.e1
                    LucideIcon {
                        anchors.centerIn: parent
                        name: "star"
                        size: Theme.dp(13)
                        filled: !!panel.meta.favorite
                        color: panel.meta.favorite ? Theme.starAmber : Theme.textTertiary
                    }
                    MouseArea {
                        id: favMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.toggleFavorite(panel.familyName, !panel.meta.favorite)
                    }
                }

                Rectangle {
                    implicitWidth: Theme.dp(26)
                    implicitHeight: Theme.dp(26)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: closeMouse.containsMouse ? Theme.e3 : Theme.e1
                    LucideIcon {
                        anchors.centerIn: parent
                        name: "x"
                        size: Theme.dp(13)
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.closeRequested()
                    }
                }
            }

            // Star Rating (1..5) + Copyright Pill
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(3)

                Repeater {
                    model: 5
                    delegate: Rectangle {
                        property int starNum: index + 1
                        property bool lit: (panel.meta.rating || 0) >= starNum
                        implicitWidth: Theme.dp(22)
                        implicitHeight: Theme.dp(22)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.dp(4)
                        color: detStarMa.containsMouse ? Theme.e2 : "transparent"
                        LucideIcon {
                            anchors.centerIn: parent
                            name: "star"
                            size: Theme.dp(14)
                            filled: parent.lit
                            color: parent.lit ? Theme.starAmber : Theme.textTertiary
                        }
                        MouseArea {
                            id: detStarMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var next = (panel.meta.rating === starNum) ? 0 : starNum
                                Backend.setRating(panel.familyName, next)
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitHeight: Theme.dp(20)
                    implicitWidth: cpyMetaLbl.implicitWidth + Theme.dp(12)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(4)
                    color: Theme.copyrightBg(panel.meta.copyrightClass || "unknown", !!panel.meta.copyrightExpired)
                    Text {
                        id: cpyMetaLbl
                        anchors.centerIn: parent
                        text: Theme.copyrightBadgeLabel(
                            panel.meta.copyrightClass || "unknown",
                            panel.meta.copyrightOverride || "auto",
                            panel.meta.copyrightExpiry || "",
                            !!panel.meta.copyrightExpired)
                        color: Theme.copyrightFg(panel.meta.copyrightClass || "unknown", !!panel.meta.copyrightExpired)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                    }
                }
            }

            // Quick Utility Actions: Compare, Session Activate, Reveal, Export ZIP, Export Face, PS/AI/CDR
            Flow {
                Layout.fillWidth: true
                spacing: Theme.dp(5)

                SmallBtn {
                    property bool inCmp: { var _c = Backend.compareCount; return Backend.isInCompare(panel.familyName) }
                    label: inCmp ? "✓ 对比中" : "+ 对比"
                    active: inCmp
                    onClicked: {
                        Backend.toggleCompare(panel.familyName)
                        if (Backend.isInCompare(panel.familyName)) panel.openCompare()
                    }
                }

                SmallBtn {
                    visible: { var f = panel.currentFace(); return !!(f && f.source !== "system") }
                    label: panel.meta.sessionActive ? "● 临时启用中" : "启用至关闭"
                    active: !!panel.meta.sessionActive
                    enabledBtn: !Backend.busy
                    onClicked: Backend.activateFamiliesSession([panel.familyName])
                }

                SmallBtn {
                    label: "定位文件"
                    onClicked: {
                        var f = panel.currentFace()
                        if (f && f.path) WinHelper.openPathInExplorer(f.path)
                    }
                }

                SmallBtn {
                    label: "导出 ZIP"
                    enabledBtn: !Backend.busy
                    onClicked: {
                        var dst = WinHelper.pickSaveFile(
                            panel.hostWindow, "导出字体文件夹", panel.familyName + ".zip", "ZIP (*.zip)", "*.zip")
                        if (dst) Backend.exportFamilyZip(panel.familyName, dst)
                    }
                }

                SmallBtn {
                    label: "导出单字重"
                    onClicked: {
                        var f = panel.currentFace()
                        if (!f) return
                        var base = panel.fileNameOf(f.path) || (panel.familyName + "." + f.format)
                        var dst = WinHelper.pickSaveFile(
                            panel.hostWindow, "导出当前字重", base, "Font (*." + f.format + ")", "*." + f.format)
                        if (dst) Backend.exportSingleFace(f.id, dst)
                    }
                }

                SmallBtn {
                    label: "→ PS"
                    accentGreen: Backend.psRunning
                    enabledBtn: !Backend.busy
                    onClicked: { var f = panel.currentFace(); if (f) Backend.applyFaceToApp(f.id, "photoshop") }
                }
                SmallBtn {
                    label: "→ AI"
                    accentGreen: Backend.aiRunning
                    enabledBtn: !Backend.busy
                    onClicked: { var f = panel.currentFace(); if (f) Backend.applyFaceToApp(f.id, "illustrator") }
                }
                SmallBtn {
                    label: "→ CDR"
                    accentGreen: Backend.cdrRunning
                    enabledBtn: !Backend.busy
                    onClicked: { var f = panel.currentFace(); if (f) Backend.applyFaceToApp(f.id, "coreldraw") }
                }
            }

            // Snapshot Quick Toggles (matches original DetailPanel snapshotToggle)
            ColumnLayout {
                visible: Backend.snapshotList.length > 0
                Layout.fillWidth: true
                spacing: Theme.dp(4)

                Text {
                    text: "快照成员开关"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(5)
                    Repeater {
                        model: Backend.snapshotList
                        delegate: SmallBtn {
                            property bool inSnap: (panel.meta.snapshots || []).indexOf(modelData.name) >= 0
                            label: (inSnap ? "✓ " : "+ ") + modelData.name
                            active: inSnap
                            onClicked: Backend.toggleFamilyInSnapshot(modelData.name, panel.familyName)
                        }
                    }
                }
            }

            // Style Picker + Per-Face Toggle
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "字重样式 (" + panel.faces.length + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    SmallBtn {
                        visible: { var f = panel.currentFace(); return !!(f && f.source !== "system") }
                        label: { var f = panel.currentFace(); return (f && f.active) ? "停用当前字重" : "启用当前字重" }
                        accentGreen: { var f = panel.currentFace(); return !!(f && f.active) }
                        onClicked: {
                            var f = panel.currentFace()
                            if (f) Backend.setFaceActive(f.id, panel.familyName, !f.active)
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(5)
                    Repeater {
                        model: panel.faces
                        delegate: Rectangle {
                            property bool activeSel: index === panel.selectedFaceIndex
                            height: Theme.dp(25)
                            width: styleRow.implicitWidth + Theme.dp(12)
                            radius: Theme.radiusSm
                            color: activeSel ? Theme.e4 : Theme.e1
                            border.width: Theme.hairline()
                            border.color: activeSel ? Theme.accent : Theme.border

                            RowLayout {
                                id: styleRow
                                anchors.centerIn: parent
                                spacing: Theme.dp(5)
                                Rectangle {
                                    implicitWidth: Theme.dp(6)
                                    implicitHeight: Theme.dp(6)
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: implicitWidth / 2
                                    color: modelData.active ? Theme.activeGreen : Theme.textDisabled
                                }
                                Text {
                                    text: modelData.style
                                    color: activeSel ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    panel.selectedFaceIndex = index
                                    panel.showAllGlyphs = false
                                    panel.resetAxes()
                                    panel.featureOverrides = ({})
                                    panel.loadCharset()
                                }
                            }
                        }
                    }
                }
            }

            // 1:1 Crisp Multi-Size Waterfall (24 / 32 / 44 / 60 / 80 px)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                Text {
                    text: "字号瀑布流 (1:1 物理像素光栅化)"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }

                Repeater {
                    model: ListModel {
                        ListElement { pxSize: 24 }
                        ListElement { pxSize: 32 }
                        ListElement { pxSize: 44 }
                        ListElement { pxSize: 60 }
                        ListElement { pxSize: 80 }
                    }
                    delegate: ColumnLayout {
                        id: wfRow
                        required property int pxSize
                        Layout.fillWidth: true
                        spacing: Theme.dp(2)
                        Text {
                            text: wfRow.pxSize + " px"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                        }
                        FontPreview {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(wfRow.pxSize * 1.45)
                            faceId: { var f = panel.currentFace(); return f ? f.id : "" }
                            text: panel.effectiveSample
                            fontSize: wfRow.pxSize
                            color: Theme.previewColor
                            variation: panel.variationQuery()
                            features: panel.featuresQuery()
                        }
                    }
                }
            }

            // Variable Font Axes
            ColumnLayout {
                visible: { var f = panel.currentFace(); return !!(f && f.axes && f.axes.length > 0) }
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "可变字体轴"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "重置"
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(4)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.resetAxes()
                        }
                    }
                }

                Repeater {
                    model: { var f = panel.currentFace(); return (f && f.axes) ? f.axes : [] }
                    delegate: RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(8)
                        Text {
                            text: modelData.tag
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(42)
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: modelData.min
                            to: modelData.max
                            value: panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag] : modelData.defaultVal
                            onMoved: {
                                var copy = Object.assign({}, panel.axisValues)
                                copy[modelData.tag] = value
                                panel.axisValues = copy
                            }
                        }
                        Text {
                            text: Math.round(panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag] : modelData.defaultVal).toString()
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(38)
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }

            // Interactive OpenType Feature Toggles (live-shapes waterfall in Rust swash!)
            ColumnLayout {
                visible: { var f = panel.currentFace(); return !!(f && f.features && f.features.length > 0) }
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "OpenType 特性（点击实时切换）"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: Object.keys(panel.featureOverrides).length > 0
                        text: "重置"
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.featureOverrides = ({})
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(5)
                    Repeater {
                        model: { var f = panel.currentFace(); return (f && f.features) ? f.features.slice(0, 24) : [] }
                        delegate: SmallBtn {
                            label: modelData
                            active: { var _o = panel.featureOverrides; return panel.isFeatureOn(modelData) }
                            onClicked: panel.toggleFeature(modelData)
                        }
                    }
                }
            }

            // Manual Copyright Status Override & Expiry Date (Original Parity!)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                Text {
                    text: "版权状态"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(5)
                    Repeater {
                        model: [
                            { key: "auto", text: "自动识别" },
                            { key: "free_commercial", text: "商用免费" },
                            { key: "free_personal", text: "个人免费" },
                            { key: "timelimited", text: "已购买（到期日期）" }
                        ]
                        delegate: SmallBtn {
                            required property var modelData
                            label: modelData.text
                            active: (panel.meta.copyrightOverride || "auto") === modelData.key
                            onClicked: Backend.setCopyrightStatus(panel.familyName, modelData.key)
                        }
                    }
                }

                // Expiry date input when set to timelimited (purchased)
                RowLayout {
                    visible: (panel.meta.copyrightOverride || "auto") === "timelimited"
                    Layout.fillWidth: true
                    spacing: Theme.dp(6)
                    Text {
                        text: "到期日期"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Rectangle {
                        Layout.preferredWidth: Theme.dp(116)
                        implicitHeight: Theme.dp(24)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: expIn.activeFocus ? Theme.accent : (panel.meta.copyrightExpired ? Theme.expiryRed : Theme.border)
                        TextInput {
                            id: expIn
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(6)
                            anchors.rightMargin: Theme.dp(6)
                            verticalAlignment: TextInput.AlignVCenter
                            color: panel.meta.copyrightExpired ? Theme.expiryRed : Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            text: panel.meta.copyrightExpiry || ""
                            onEditingFinished: Backend.setCopyrightExpiry(panel.familyName, text.trim())
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "YYYY-MM-DD"
                                color: Theme.textTertiary
                                font: parent.font
                            }
                        }
                    }
                    Text {
                        visible: !(panel.meta.copyrightExpiry)
                        text: "留空 = 永久"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Rectangle {
                        visible: !!(panel.meta.copyrightExpiry)
                        implicitWidth: Theme.dp(20)
                        implicitHeight: Theme.dp(20)
                        radius: Theme.dp(4)
                        color: clrExpMa.containsMouse ? Theme.e2 : "transparent"
                        Layout.alignment: Qt.AlignVCenter
                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: Theme.dp(11)
                            color: clrExpMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                        }
                        MouseArea {
                            id: clrExpMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.setCopyrightExpiry(panel.familyName, "")
                        }
                        ToolTip.visible: clrExpMa.containsMouse
                        ToolTip.delay: 300
                        ToolTip.text: "清除到期日期"
                    }
                    Item { Layout.fillWidth: true }
                }

                Text {
                    visible: !!panel.meta.copyrightExpired
                    text: "版权已到期"
                    color: Theme.expiryRed
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.DemiBold
                }

                // Original LicenseSection card: manual verdict takes priority + shows auto recognition
                Rectangle {
                    id: licCard
                    property bool hasManual: (panel.meta.copyrightOverride || "auto") !== "auto"
                    property string rawLicText: panel.meta.license || panel.meta.licenseNote || ""
                    visible: hasManual || rawLicText.length > 0 || !!(panel.meta.licenseUrl)
                    Layout.fillWidth: true
                    implicitHeight: licCol.implicitHeight + Theme.dp(18)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    ColumnLayout {
                        id: licCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Theme.dp(9)
                        spacing: Theme.dp(5)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(6)
                            LucideIcon {
                                name: "scale"
                                size: Theme.dp(13)
                                strokeWidth: 1.5
                                color: Theme.copyrightFg(panel.meta.copyrightClass || "unknown", !!panel.meta.copyrightExpired)
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: licCard.hasManual
                                    ? Theme.copyrightBadgeLabel(
                                        panel.meta.copyrightClass || "unknown",
                                        panel.meta.copyrightOverride || "auto",
                                        panel.meta.copyrightExpiry || "",
                                        !!panel.meta.copyrightExpired)
                                    : Theme.autoLicenseLabel(panel.meta.autoCopyrightClass || panel.meta.copyrightClass || "unknown")
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Medium
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Rectangle {
                                visible: !!(panel.meta.licenseUrl)
                                implicitWidth: Theme.dp(22)
                                implicitHeight: Theme.dp(22)
                                radius: Theme.dp(4)
                                color: licLinkMa.containsMouse ? Theme.e2 : "transparent"
                                Layout.alignment: Qt.AlignVCenter
                                LucideIcon {
                                    anchors.centerIn: parent
                                    name: "external-link"
                                    size: Theme.dp(12)
                                    color: licLinkMa.containsMouse ? Theme.blueAccent : Theme.textTertiary
                                }
                                MouseArea {
                                    id: licLinkMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WinHelper.openExternalUrl(panel.meta.licenseUrl)
                                }
                                ToolTip.visible: licLinkMa.containsMouse
                                ToolTip.delay: 300
                                ToolTip.text: "打开许可页面"
                            }
                        }

                        Text {
                            visible: licCard.hasManual && (licCard.rawLicText.length > 0 || !!(panel.meta.licenseUrl))
                            text: "自动识别：" + Theme.autoLicenseLabel(panel.meta.autoCopyrightClass || "unknown")
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            Layout.fillWidth: true
                        }

                        Text {
                            property string fullText: licCard.rawLicText
                            visible: fullText.length > 0
                            text: (panel.licenseExpanded || fullText.length <= 180)
                                ? fullText
                                : (fullText.slice(0, 180) + "… 点击展开")
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                            MouseArea {
                                anchors.fill: parent
                                enabled: parent.fullText.length > 180
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: panel.licenseExpanded = !panel.licenseExpanded
                            }
                        }

                        Text {
                            text: "基于内嵌元数据的尽力解读，不构成法律意见"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            // Conflict Files Warning (Original ConflictFileCard Parity!)
            Rectangle {
                visible: !!(panel.meta.conflictPaths && panel.meta.conflictPaths.length > 0)
                Layout.fillWidth: true
                implicitHeight: confCol.implicitHeight + Theme.dp(16)
                radius: Theme.radiusSm
                color: Theme.amberBg
                border.width: Theme.hairline()
                border.color: Theme.starAmber

                ColumnLayout {
                    id: confCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Theme.dp(8)
                    spacing: Theme.dp(4)
                    Text {
                        text: "⚠ 检测到同名冲突字体文件（" + (panel.meta.conflictPaths ? panel.meta.conflictPaths.length : 0) + " 份）"
                        color: Theme.starAmber
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: panel.meta.conflictPaths || []
                        delegate: Text {
                            text: "▸ " + modelData
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WinHelper.openPathInExplorer(modelData)
                            }
                        }
                    }
                }
            }

            // 4096-Codepoint Crisp Glyph Map
            ColumnLayout {
                visible: !!(panel.charset && panel.charset.length > 0)
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "字符集网格 (" + panel.charset.length + " 码位"
                              + (panel.hoveredGlyphHex ? (" · " + panel.hoveredGlyphHex) : " · 点击复制") + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: panel.charset.length > 96 && !panel.showAllGlyphs
                        text: "展开全部"
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(4)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.showAllGlyphs = true
                        }
                    }
                }

                GridView {
                    id: glyphGrid
                    Layout.fillWidth: true
                    Layout.preferredHeight: panel.showAllGlyphs ? Theme.dp(320) : Theme.dp(176)
                    clip: true
                    cellWidth: Theme.dp(42)
                    cellHeight: Theme.dp(42)
                    model: panel.showAllGlyphs ? panel.charset : panel.charset.slice(0, 96)

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: Theme.dp(5)
                        contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
                    }

                    delegate: Rectangle {
                        width: glyphGrid.cellWidth - Theme.dp(4)
                        height: glyphGrid.cellHeight - Theme.dp(4)
                        radius: Theme.dp(4)
                        color: gHover.containsMouse ? Theme.e3 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: gHover.containsMouse ? Theme.borderHover : Theme.border

                        property string glyphChar: String.fromCodePoint(modelData)
                        property string hexCode: "U+" + modelData.toString(16).toUpperCase().padStart(4, "0")

                        FontPreview {
                            anchors.fill: parent
                            anchors.margins: Theme.dp(2)
                            faceId: { var f = panel.currentFace(); return f ? f.id : "" }
                            text: parent.glyphChar
                            fontSize: 20
                            color: Theme.previewColor
                            variation: panel.variationQuery()
                            centerAlign: true
                        }

                        MouseArea {
                            id: gHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: panel.hoveredGlyphHex = parent.hexCode
                            onExited: if (panel.hoveredGlyphHex === parent.hexCode) panel.hoveredGlyphHex = ""
                            onClicked: Backend.copyText(
                                parent.glyphChar,
                                "已复制字符 " + parent.glyphChar + " (" + parent.hexCode + ")")
                        }
                    }
                }
            }

            // Tags editor
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                Text {
                    text: "标签"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(5)

                    Repeater {
                        model: panel.meta.tags || []
                        delegate: Rectangle {
                            height: Theme.dp(22)
                            width: chipRow.implicitWidth + Theme.dp(10)
                            radius: Theme.dp(4)
                            color: Theme.e2
                            border.width: Theme.hairline()
                            border.color: Theme.border
                            RowLayout {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: Theme.dp(4)
                                Text {
                                    text: "#" + modelData
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                                Text {
                                    text: "×"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -Theme.dp(3)
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var cur = (panel.meta.tags || []).slice()
                                            var next = cur.filter(function(t) { return t !== modelData })
                                            Backend.setFamilyTags(panel.familyName, next)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: Theme.dp(116)
                        height: Theme.dp(22)
                        radius: Theme.dp(4)
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: addTagInput.activeFocus ? Theme.accent : Theme.border

                        TextInput {
                            id: addTagInput
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(6)
                            anchors.rightMargin: Theme.dp(6)
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            onAccepted: {
                                var v = text.trim().toLowerCase()
                                if (v) {
                                    var cur = (panel.meta.tags || []).slice()
                                    if (cur.indexOf(v) < 0) cur.push(v)
                                    Backend.setFamilyTags(panel.familyName, cur)
                                    Backend.playSound("tag-add")
                                    text = ""
                                }
                            }
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "+ 添加标签回车..."
                                color: Theme.textTertiary
                                font: parent.font
                            }
                        }
                    }
                }
            }

            // Persistent Note editor
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(4)
                Text {
                    text: "备注"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(58)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: noteEdit.activeFocus ? Theme.accent : Theme.border

                    TextEdit {
                        id: noteEdit
                        anchors.fill: parent
                        anchors.margins: Theme.dp(8)
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        wrapMode: TextEdit.Wrap
                        text: panel.meta.note || ""
                        onEditingFinished: Backend.setFamilyNote(panel.familyName, text)
                    }
                }
            }

            // Technical, Charset, Info Files & Copyright Metadata
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: metaCol.implicitHeight + Theme.dp(20)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                ColumnLayout {
                    id: metaCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Theme.dp(10)
                    spacing: Theme.dp(5)

                    property var f: panel.currentFace()

                    Text {
                        text: "技术与版权元数据"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                    }
                    Text {
                        text: "PostScript: " + (metaCol.f ? metaCol.f.postscriptName : "-")
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (metaCol.f && metaCol.f.postscriptName)
                                Backend.copyText(metaCol.f.postscriptName, "已复制 PostScript 名")
                        }
                    }
                    Text {
                        text: "格式: " + (metaCol.f ? metaCol.f.format.toUpperCase() : "-")
                              + "  ·  字形: " + (metaCol.f ? metaCol.f.glyphCount : 0)
                              + "  ·  总计: " + Theme.formatBytes(panel.meta.totalSize || (metaCol.f ? metaCol.f.fileSize : 0))
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        visible: (panel.meta.charsetTotal || 0) > 0
                        text: "字符集: " + (panel.meta.charsetTotal || 0) + " 字符（含汉字 " + (panel.meta.hanCount || 0) + " 字）"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        visible: !!(panel.meta.foundry)
                        text: "厂商: " + (panel.meta.foundry || "")
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!(metaCol.f && metaCol.f.scripts && metaCol.f.scripts.length > 0)
                        text: "支持文字: " + ((metaCol.f && metaCol.f.scripts) ? metaCol.f.scripts.join(" · ") : "")
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    // Clickable Info / License files inside font folder!
                    ColumnLayout {
                        visible: !!(panel.meta.infoFiles && panel.meta.infoFiles.length > 0)
                        Layout.fillWidth: true
                        spacing: Theme.dp(3)
                        Text {
                            text: "目录内授权 / 说明文件（点击打开）:"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: Theme.dp(4)
                            Repeater {
                                model: panel.meta.infoFiles || []
                                delegate: SmallBtn {
                                    label: panel.fileNameOf(modelData)
                                    onClicked: WinHelper.openLocalFile(modelData)
                                }
                            }
                        }
                    }
                    Text {
                        visible: !!(panel.meta.licenseNote || panel.meta.license || panel.meta.copyright)
                        text: panel.meta.licenseNote || panel.meta.license || panel.meta.copyright || ""
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!(panel.meta.licenseUrl)
                        text: "打开授权链接 ↗ " + (panel.meta.licenseUrl || "")
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WinHelper.openExternalUrl(panel.meta.licenseUrl)
                        }
                    }
                    Text {
                        text: metaCol.f ? metaCol.f.path : ""
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(9)
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (metaCol.f && metaCol.f.path) WinHelper.openPathInExplorer(metaCol.f.path)
                        }
                    }
                }
            }

            // Move to Trash (confirmed!)
            Rectangle {
                visible: { var f = panel.currentFace(); return !!(f && f.source !== "system") }
                Layout.fillWidth: true
                height: Theme.dp(32)
                radius: Theme.radiusSm
                color: trashMa.containsMouse ? Theme.redBg : Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.expiryRed

                Text {
                    anchors.centerIn: parent
                    text: "将此字族移入回收站"
                    color: Theme.expiryRed
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    id: trashMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var target = panel.familyName
                        panel.requestConfirm(
                            "移入回收站",
                            "确定将字族「" + target + "」的所有字体文件移入回收站吗？随时可在回收站还原。",
                            "移入回收站",
                            function() {
                                panel.closeRequested()
                                Backend.trashFamilies([target])
                                Backend.playSound("trash")
                            })
                    }
                }
            }
            }
        }

        // Flush-right 4dp ScrollBar (padding: 0 avoids Basic style 1px squeeze)
        ScrollBar {
            id: detailVScroll
            orientation: Qt.Vertical
            policy: ScrollBar.AsNeeded
            hoverEnabled: true
            padding: 0
            width: Theme.dp(4)
            anchors.top: scrollHost.top
            anchors.bottom: scrollHost.bottom
            anchors.right: scrollHost.right
            anchors.topMargin: Theme.dp(4)
            anchors.bottomMargin: Theme.dp(4)
            anchors.rightMargin: Theme.dp(2)
            size: bodyFlick.contentHeight > 0 ? Math.min(1.0, bodyFlick.height / bodyFlick.contentHeight) : 1.0
            position: bodyFlick.contentHeight > bodyFlick.height
                ? (bodyFlick.contentY / bodyFlick.contentHeight) : 0.0
            onPositionChanged: {
                if (pressed && bodyFlick.contentHeight > bodyFlick.height) {
                    bodyFlick.contentY = position * bodyFlick.contentHeight
                }
            }
            background: Item {}
            contentItem: Rectangle {
                implicitWidth: Theme.dp(4)
                radius: Theme.dp(2)
                color: detailVScroll.pressed ? Theme.textTertiary : Theme.borderHover
                opacity: detailVScroll.size < 0.999 ? (detailVScroll.hovered || detailVScroll.pressed ? 0.95 : 0.65) : 0.0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
            }
        }
    }
}
