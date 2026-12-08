import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: panel
    color: Theme.panelBg

    property var hostWindow: null
    property string familyName: ""
    property string sampleText: "永和九年 FontManager 0123"
    property var faces: []
    property var meta: ({})
    property int selectedFaceIndex: 0
    property var axisValues: ({})
    property var charset: []
    property bool showAllGlyphs: false

    signal closeRequested()
    signal openCompare()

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
        loadCharset()
    }

    onFamilyNameChanged: {
        selectedFaceIndex = 0
        showAllGlyphs = false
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

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: Theme.hairline()
        color: Theme.border
    }

    ScrollView {
        anchors.fill: parent
        anchors.margins: Theme.dp(16)
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: panel.width - Theme.dp(32)
            spacing: Theme.dp(14)

            // Header + Copy name + Close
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
                    width: Theme.dp(26)
                    height: Theme.dp(26)
                    radius: Theme.radiusSm
                    color: closeMouse.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(12)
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

            // Star Rating (1..5) + Copyright Badge
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(4)

                Repeater {
                    model: 5
                    delegate: Text {
                        property int starNum: index + 1
                        property bool lit: (panel.meta.rating || 0) >= starNum
                        text: lit ? "★" : "☆"
                        color: lit ? Theme.starAmber : Theme.textTertiary
                        font.pixelSize: Theme.fs(16)
                        MouseArea {
                            anchors.fill: parent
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
                    height: Theme.dp(20)
                    width: cpyMetaLbl.implicitWidth + Theme.dp(12)
                    radius: Theme.dp(4)
                    color: Theme.e2
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    Text {
                        id: cpyMetaLbl
                        anchors.centerIn: parent
                        text: panel.meta.copyrightClass === "free" ? "免费可商/开源"
                              : (panel.meta.copyrightClass === "paid" ? "商业收费" : "未知版权")
                        color: panel.meta.copyrightClass === "free" ? Theme.activeGreen : Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                }
            }

            // Quick Utility Actions: Compare, Reveal in Explorer, Export ZIP, Apply to PS/AI/CDR
            Flow {
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                Rectangle {
                    property bool inCmp: {
                        var _c = Backend.compareCount
                        return Backend.isInCompare(panel.familyName)
                    }
                    height: Theme.dp(24)
                    width: dCmpTxt.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: inCmp ? Theme.accentSoft : Theme.e2
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover
                    Text {
                        id: dCmpTxt
                        anchors.centerIn: parent
                        text: parent.inCmp ? "✓ 对比中" : "+ 对比"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Backend.toggleCompare(panel.familyName)
                            if (Backend.isInCompare(panel.familyName)) panel.openCompare()
                        }
                    }
                }

                Rectangle {
                    height: Theme.dp(24)
                    width: revTxt.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: Theme.e2
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    Text {
                        id: revTxt
                        anchors.centerIn: parent
                        text: "定位文件"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = panel.currentFace()
                            if (f && f.path) WinHelper.openPathInExplorer(f.path)
                        }
                    }
                }

                Rectangle {
                    height: Theme.dp(24)
                    width: expZipTxt.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: Theme.e2
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    Text {
                        id: expZipTxt
                        anchors.centerIn: parent
                        text: "导出 ZIP"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !Backend.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var dst = WinHelper.pickSaveFile(
                                panel.hostWindow,
                                "导出字体文件夹",
                                panel.familyName + ".zip",
                                "ZIP Archive (*.zip)",
                                "*.zip")
                            if (dst) Backend.exportFamilyZip(panel.familyName, dst)
                        }
                    }
                }

                Rectangle {
                    height: Theme.dp(24)
                    width: Theme.dp(46)
                    radius: Theme.radiusSm
                    color: Backend.psRunning ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Backend.psRunning ? Theme.activeGreen : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "→ PS"
                        color: Backend.psRunning ? Theme.activeGreen : Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !Backend.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = panel.currentFace()
                            if (f) Backend.applyFaceToApp(f.id, "photoshop")
                        }
                    }
                }

                Rectangle {
                    height: Theme.dp(24)
                    width: Theme.dp(44)
                    radius: Theme.radiusSm
                    color: Backend.aiRunning ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Backend.aiRunning ? Theme.activeGreen : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "→ AI"
                        color: Backend.aiRunning ? Theme.activeGreen : Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !Backend.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = panel.currentFace()
                            if (f) Backend.applyFaceToApp(f.id, "illustrator")
                        }
                    }
                }

                Rectangle {
                    height: Theme.dp(24)
                    width: Theme.dp(50)
                    radius: Theme.radiusSm
                    color: Backend.cdrRunning ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Backend.cdrRunning ? Theme.activeGreen : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "→ CDR"
                        color: Backend.cdrRunning ? Theme.activeGreen : Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !Backend.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = panel.currentFace()
                            if (f) Backend.applyFaceToApp(f.id, "coreldraw")
                        }
                    }
                }
            }

            // Style picker with per-face active indicator
            Flow {
                Layout.fillWidth: true
                spacing: Theme.dp(6)
                Repeater {
                    model: panel.faces
                    delegate: Rectangle {
                        property bool activeSel: index === panel.selectedFaceIndex
                        height: Theme.dp(26)
                        width: styleRow.implicitWidth + Theme.dp(14)
                        radius: Theme.radiusSm
                        color: activeSel ? Theme.e4 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: activeSel ? Theme.accent : Theme.border

                        RowLayout {
                            id: styleRow
                            anchors.centerIn: parent
                            spacing: Theme.dp(5)
                            Rectangle {
                                width: Theme.dp(6)
                                height: Theme.dp(6)
                                radius: width / 2
                                color: modelData.active ? Theme.activeGreen : Theme.textDisabled
                            }
                            Text {
                                text: modelData.style
                                color: activeSel ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                panel.selectedFaceIndex = index
                                panel.showAllGlyphs = false
                                panel.resetAxes()
                                panel.loadCharset()
                            }
                        }
                    }
                }
            }

            // Per-face toggle button
            RowLayout {
                visible: {
                    var f = panel.currentFace()
                    return f && f.source !== "system"
                }
                Layout.fillWidth: true
                Text {
                    text: {
                        var f = panel.currentFace()
                        return f ? ("当前字重状态：" + (f.active ? "已启用" : "未启用")) : ""
                    }
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    Layout.fillWidth: true
                }
                Rectangle {
                    height: Theme.dp(24)
                    width: faceActTxt.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: Theme.e2
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover
                    Text {
                        id: faceActTxt
                        anchors.centerIn: parent
                        text: {
                            var f = panel.currentFace()
                            return (f && f.active) ? "停用此字重" : "启用此字重"
                        }
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = panel.currentFace()
                            if (f) Backend.setFaceActive(f.id, panel.familyName, !f.active)
                        }
                    }
                }
            }

            // Variable Font Axes
            ColumnLayout {
                visible: {
                    var f = panel.currentFace()
                    return f && f.axes && f.axes.length > 0
                }
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "可变字体轴"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "重置"
                        color: Theme.textSecondary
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
                    model: {
                        var f = panel.currentFace()
                        return (f && f.axes) ? f.axes : []
                    }
                    delegate: RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(8)
                        Text {
                            text: modelData.tag
                            color: Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(42)
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: modelData.min
                            to: modelData.max
                            value: panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag]
                                : modelData.defaultVal
                            onMoved: {
                                var copy = Object.assign({}, panel.axisValues)
                                copy[modelData.tag] = value
                                panel.axisValues = copy
                            }
                        }
                        Text {
                            text: Math.round(panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag]
                                : modelData.defaultVal).toString()
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(40)
                            horizontalAlignment: Text.AlignRight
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
                    font.pixelSize: Theme.fs(11)
                    font.weight: Font.Medium
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.dp(6)

                    Repeater {
                        model: panel.meta.tags || []
                        delegate: Rectangle {
                            height: Theme.dp(22)
                            width: chipRow.implicitWidth + Theme.dp(12)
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
                                    font.pixelSize: Theme.fs(11)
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
                        width: Theme.dp(110)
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
                                    text = ""
                                }
                            }
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "+ 添加标签..."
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
                    font.pixelSize: Theme.fs(11)
                    font.weight: Font.Medium
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(56)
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

            // Multi-size Waterfall (24 / 32 / 44 / 60 / 80 px)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                Text {
                    text: "字号瀑布流 (4K 原生光栅化)"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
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
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                        }
                        Item {
                            Layout.fillWidth: true
                            height: Math.round(wfRow.pxSize * 1.4)
                            clip: true
                            Image {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                asynchronous: true
                                cache: false
                                smooth: false
                                source: {
                                    var f = panel.currentFace()
                                    if (!f) return ""
                                    var w = Math.max(160, Math.round(panel.width - Theme.dp(40)))
                                    return "image://fontpreview/" + encodeURIComponent(f.id)
                                        + "?text=" + encodeURIComponent(panel.sampleText)
                                        + "&size=" + wfRow.pxSize
                                        + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                        + "&w=" + w
                                        + "&color=" + encodeURIComponent(Theme.previewHex)
                                        + "&var=" + encodeURIComponent(panel.variationQuery())
                                }
                            }
                        }
                    }
                }
            }

            // 4096-Codepoint Glyph Map (click any glyph to copy)
            ColumnLayout {
                visible: panel.charset && panel.charset.length > 0
                Layout.fillWidth: true
                spacing: Theme.dp(6)

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "字符集网格 (" + panel.charset.length + " 码位 · 点击复制)"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: panel.charset.length > 96 && !panel.showAllGlyphs
                        text: "展开全部"
                        color: Theme.accent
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
                    Layout.preferredHeight: panel.showAllGlyphs ? Theme.dp(340) : Theme.dp(190)
                    clip: true
                    cellWidth: Theme.dp(42)
                    cellHeight: Theme.dp(42)
                    model: panel.showAllGlyphs
                        ? panel.charset
                        : panel.charset.slice(0, 96)

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Rectangle {
                        width: glyphGrid.cellWidth - Theme.dp(4)
                        height: glyphGrid.cellHeight - Theme.dp(4)
                        radius: Theme.dp(4)
                        color: gHover.containsMouse ? Theme.e3 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        property string glyphChar: String.fromCodePoint(modelData)
                        property string hexCode: "U+" + modelData.toString(16).toUpperCase().padStart(4, "0")

                        Image {
                            anchors.centerIn: parent
                            asynchronous: true
                            cache: false
                            smooth: false
                            source: {
                                var f = panel.currentFace()
                                if (!f) return ""
                                return "image://fontpreview/" + encodeURIComponent(f.id)
                                    + "?text=" + encodeURIComponent(parent.glyphChar)
                                    + "&size=20"
                                    + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                    + "&w=36"
                                    + "&color=" + encodeURIComponent(Theme.previewHex)
                                    + "&var=" + encodeURIComponent(panel.variationQuery())
                            }
                        }

                        MouseArea {
                            id: gHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.copyText(
                                parent.glyphChar,
                                "已复制字符 " + parent.glyphChar + " (" + parent.hexCode + ")")
                        }
                    }
                }
            }

            // Technical & Copyright Metadata
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: metaCol.implicitHeight + Theme.dp(20)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                ColumnLayout {
                    id: metaCol
                    anchors.fill: parent
                    anchors.margins: Theme.dp(10)
                    spacing: Theme.dp(5)

                    property var f: panel.currentFace()

                    Text {
                        text: "技术与版权信息"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                    }
                    Text {
                        text: "PostScript: " + (metaCol.f ? metaCol.f.postscriptName : "-")
                        color: Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(11)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "格式: " + (metaCol.f ? metaCol.f.format.toUpperCase() : "-")
                              + "  ·  字形数: " + (metaCol.f ? metaCol.f.glyphCount : 0)
                              + "  ·  体积: " + (metaCol.f ? (metaCol.f.fileSize / 1024).toFixed(1) + " KB" : "-")
                        color: Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(11)
                    }
                    Text {
                        visible: !!(panel.meta.foundry)
                        text: "厂商: " + (panel.meta.foundry || "")
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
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
                        visible: !!(metaCol.f && metaCol.f.scripts && metaCol.f.scripts.length > 0)
                        text: "支持文字: " + ((metaCol.f && metaCol.f.scripts) ? metaCol.f.scripts.join(" · ") : "")
                        color: Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!(metaCol.f && metaCol.f.features && metaCol.f.features.length > 0)
                        text: "OpenType 特性: " + ((metaCol.f && metaCol.f.features) ? metaCol.f.features.slice(0, 18).join(", ") : "")
                        color: Theme.textTertiary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: metaCol.f ? metaCol.f.path : ""
                        color: Theme.textTertiary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }
                }
            }

            // Move to Trash (non-system fonts only)
            Rectangle {
                visible: {
                    var f = panel.currentFace()
                    return f && f.source !== "system"
                }
                Layout.fillWidth: true
                height: Theme.dp(32)
                radius: Theme.radiusSm
                color: Theme.e1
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
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var target = panel.familyName
                        panel.closeRequested()
                        Backend.trashFamilies([target])
                    }
                }
            }
        }
    }
}
