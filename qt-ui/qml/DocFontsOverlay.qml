import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: docOverlay
    color: Theme.scrim

    signal closeRequested()

    property string activeApp: "photoshop" // "photoshop" | "illustrator"
    property string viewTab: "missing"     // "missing" | "all"
    property bool includeHidden: true
    property bool unlockLocked: true

    // normKey -> { faceId, family, displayName, style, postscriptName, instanceName, instancePostscript, variation, weight, italic, active, copyrightClass, fromMemory }
    property var mappingMap: ({})
    property int mappingRev: 0
    property var expandedMap: ({})
    property int expandedRev: 0

    // Inline font picker modal state
    property bool pickerOpen: false
    property var pickerSourceItem: null
    property string pickerQuery: ""
    property string pickerScope: "" // "" | "favorites" | "active" | "collection:<name>" | "tag:<name>"
    property string pickerColFilter: ""
    property string pickerTagFilter: ""
    property var pickerResults: []

    // Contextual smart same-family weight auto-match banner state
    property var familySuggestion: null

    readonly property var report: Backend.docFontsReport || ({})
    readonly property bool reportOk: !!report.ok
    readonly property string reportCode: report.code || ""
    readonly property string docName: report.docName || ""
    readonly property int textLayerCount: Number(report.textLayerCount || 0)
    readonly property int smartObjectCount: Number(report.smartObjectCount || 0)
    readonly property int missingCount: Number(report.missingCount || 0)
    readonly property int totalFontCount: Number(report.totalFontCount || 0)
    readonly property var allFonts: report.fonts || []
    readonly property var activatableMissingIds: report.activatableMissingFaceIds || []

    readonly property var visibleFonts: {
        var list = allFonts
        if (viewTab === "all") return list
        var out = []
        for (var i = 0; i < list.length; ++i) {
            if (list[i].missing) out.push(list[i])
        }
        return out
    }

    readonly property int mappedCount: {
        var _r = mappingRev
        var cnt = 0
        for (var i = 0; i < allFonts.length; ++i) {
            var it = allFonts[i]
            if (mappingMap[it.normKey]) cnt += 1
        }
        return cnt
    }

    readonly property int mappedLayerSum: {
        var _r = mappingRev
        var sum = 0
        for (var i = 0; i < allFonts.length; ++i) {
            var it = allFonts[i]
            if (mappingMap[it.normKey]) sum += Number(it.layerCount || 0)
        }
        return sum
    }

    function normKeySimple(s) {
        return String(s || "").replace(/[\s\-_]/g, "").toLowerCase()
    }

    function inferWeight(styleName) {
        var raw = String(styleName || "")
        var low = raw.toLowerCase()
        if (low.indexOf("thin") >= 0 || low.indexOf("hairline") >= 0 || raw.indexOf("极细") >= 0) return 100
        if (low.indexOf("extralight") >= 0 || low.indexOf("extra light") >= 0 || low.indexOf("ultralight") >= 0 || raw.indexOf("特细") >= 0) return 200
        if (low.indexOf("light") >= 0 || raw.indexOf("细") >= 0) return 300
        if (low.indexOf("medium") >= 0 || raw.indexOf("中等") >= 0 || raw.indexOf("中黑") >= 0) return 500
        if (low.indexOf("semibold") >= 0 || low.indexOf("semi bold") >= 0 || low.indexOf("demibold") >= 0 || raw.indexOf("半粗") >= 0 || raw.indexOf("中粗") >= 0) return 600
        if (low.indexOf("extrabold") >= 0 || low.indexOf("extra bold") >= 0 || low.indexOf("ultrabold") >= 0 || raw.indexOf("特粗") >= 0) return 800
        if (low.indexOf("black") >= 0 || low.indexOf("heavy") >= 0 || raw.indexOf("极粗") >= 0 || raw.indexOf("超粗") >= 0 || raw.indexOf("特黑") >= 0) return 900
        if (low.indexOf("bold") >= 0 || raw.indexOf("粗") >= 0) return 700
        return 400
    }

    // 部分静态字体把字重写在 PostScript / 族名里（如 AlibabaPuHuiTi_2_85_Bold），而 styleName 标成 Regular；
    // 此时综合 styleName + postscriptName + fontName 推断真实字重，让选字器高亮最准确的字重。
    function inferSourceWeight(item) {
        if (!item) return 400
        var sty = String(item.styleName || "")
        var w = inferWeight(sty)
        if (w !== 400) return w
        var styLo = sty.toLowerCase().trim()
        if (styLo === "" || styLo === "regular" || styLo === "normal") {
            var psW = inferWeight(item.postscriptName || "")
            if (psW !== 400) return psW
            var fnW = inferWeight(item.fontName || "")
            if (fnW !== 400) return fnW
        }
        return 400
    }

    function inferItalic(styleName) {
        var raw = String(styleName || "")
        var low = raw.toLowerCase()
        return low.indexOf("italic") >= 0 || low.indexOf("oblique") >= 0 || raw.indexOf("斜") >= 0
    }

    function copyrightLabel(cls, expired) {
        if (expired) return Theme.t("copyright.expired", "已到期")
        if (cls === "free_commercial") return Theme.t("copyright.free_commercial", "商用免费")
        if (cls === "free_personal") return Theme.t("copyright.free_personal", "个人免费")
        if (cls === "paid") return Theme.t("copyright.paid", "需授权")
        if (cls === "timelimited") return Theme.t("copyright.timelimited", "限时")
        return Theme.t("copyright.unknown", "未知")
    }
    function copyrightFg(cls, expired) {
        if (expired || cls === "paid") return Theme.expiryRed
        if (cls === "free_commercial") return Theme.activeGreen
        if (cls === "free_personal" || cls === "timelimited") return Theme.starAmber
        return Theme.textTertiary
    }
    function copyrightBg(cls, expired) {
        if (expired || cls === "paid") return Theme.redBg
        if (cls === "free_commercial") return Theme.greenBg
        if (cls === "free_personal" || cls === "timelimited") return Theme.amberBg
        return Theme.e2
    }

    function getMapping(normKey) {
        var _r = mappingRev
        return mappingMap[normKey] || null
    }

    function setMapping(normKey, choice, fromMemory) {
        var next = Object.assign({}, mappingMap)
        if (choice) {
            var copy = Object.assign({}, choice)
            copy.fromMemory = !!fromMemory
            next[normKey] = copy
        } else {
            delete next[normKey]
        }
        mappingMap = next
        mappingRev += 1
    }

    function clearAllMappings() {
        mappingMap = ({})
        mappingRev += 1
        familySuggestion = null
    }

    function isExpanded(normKey) {
        var _r = expandedRev
        return !!expandedMap[normKey]
    }
    function toggleExpanded(normKey) {
        var next = Object.assign({}, expandedMap)
        if (next[normKey]) delete next[normKey]
        else next[normKey] = true
        expandedMap = next
        expandedRev += 1
    }

    function applyRememberedFromReport() {
        var list = Backend.docFontsReport ? (Backend.docFontsReport.fonts || []) : []
        var next = {}
        var validKeys = {}
        for (var i = 0; i < list.length; ++i) {
            var it = list[i]
            validKeys[it.normKey] = true
            // 保留本次会话中用户手动挑过且仍在文档里的映射
            if (mappingMap[it.normKey] && !mappingMap[it.normKey].fromMemory) {
                next[it.normKey] = mappingMap[it.normKey]
            } else if (it.missing && it.rememberedTarget) {
                var copy = Object.assign({}, it.rememberedTarget)
                copy.fromMemory = true
                next[it.normKey] = copy
            }
        }
        mappingMap = next
        mappingRev += 1
        familySuggestion = null
    }

    function openPickerFor(item) {
        pickerSourceItem = item
        pickerQuery = ""
        pickerScope = ""
        pickerColFilter = ""
        pickerTagFilter = ""
        pickerResults = Backend.searchReplacementFonts("", "", 60)
        pickerOpen = true
        Qt.callLater(function() { if (pickerSearchIn) pickerSearchIn.forceActiveFocus() })
    }

    function refreshPickerResults(q) {
        pickerQuery = q
        pickerResults = Backend.searchReplacementFonts(pickerQuery, pickerScope, 60)
    }

    function setPickerScope(sc) {
        pickerScope = (pickerScope === sc && sc !== "") ? "" : sc
        pickerResults = Backend.searchReplacementFonts(pickerQuery, pickerScope, 60)
    }

    function pickerScopeLabel() {
        if (!pickerScope) return ""
        if (pickerScope === "favorites") return Theme.t("side.favorites", "收藏")
        if (pickerScope === "active") return Theme.t("side.activated", "已启用")
        if (pickerScope.indexOf("collection:") === 0) return pickerScope.slice("collection:".length)
        if (pickerScope.indexOf("tag:") === 0) return "#" + pickerScope.slice("tag:".length)
        return pickerScope
    }

    function pickTargetChoice(familyObj, styleObj) {
        if (!pickerSourceItem || !styleObj) return
        var src = pickerSourceItem
        setMapping(src.normKey, styleObj, false)
        pickerOpen = false

        // 检查同文档内是否有同字族的其他缺失字重可以一键自动匹配
        var srcFamNorm = normKeySimple(src.fontName)
        var siblings = []
        if (srcFamNorm && familyObj && familyObj.styles && familyObj.styles.length > 0) {
            for (var i = 0; i < allFonts.length; ++i) {
                var f = allFonts[i]
                if (f.normKey === src.normKey) continue
                if (!f.missing && viewTab === "missing") continue
                if (normKeySimple(f.fontName) !== srcFamNorm) continue
                var existing = mappingMap[f.normKey]
                if (existing && !existing.fromMemory) continue
                siblings.push(f)
            }
        }
        if (siblings.length > 0) {
            familySuggestion = {
                srcFamily: src.fontName,
                targetFamily: familyObj.displayName || familyObj.family,
                targetStyles: familyObj.styles,
                siblings: siblings
            }
        } else {
            familySuggestion = null
        }
    }

    function bestStyleMatch(srcStyleName, styles) {
        if (!styles || styles.length === 0) return null
        var wantNorm = normKeySimple(srcStyleName)
        if (wantNorm) {
            for (var i = 0; i < styles.length; ++i) {
                if (normKeySimple(styles[i].style) === wantNorm) return styles[i]
            }
        }
        var wantW = inferWeight(srcStyleName)
        var wantIt = inferItalic(srcStyleName)
        var best = styles[0]
        var bestScore = 999999
        for (var j = 0; j < styles.length; ++j) {
            var s = styles[j]
            var w = Number(s.weight || inferWeight(s.style))
            var it = !!s.italic
            var score = Math.abs(w - wantW) + (it === wantIt ? 0 : 120)
            if (score < bestScore) {
                bestScore = score
                best = s
            }
        }
        return best
    }

    function applyFamilySuggestion() {
        if (!familySuggestion) return
        var sug = familySuggestion
        var next = Object.assign({}, mappingMap)
        var applied = 0
        for (var i = 0; i < sug.siblings.length; ++i) {
            var sib = sug.siblings[i]
            var matched = bestStyleMatch(sib.styleName || sib.postscriptName, sug.targetStyles)
            if (matched) {
                var copy = Object.assign({}, matched)
                copy.fromMemory = false
                next[sib.normKey] = copy
                applied += 1
            }
        }
        mappingMap = next
        mappingRev += 1
        familySuggestion = null
    }

    function executeReplace() {
        var reqMappings = []
        for (var i = 0; i < allFonts.length; ++i) {
            var f = allFonts[i]
            var tgt = mappingMap[f.normKey]
            if (!tgt) continue
            reqMappings.push({
                fromKey: f.key,
                fromPs: f.postscriptName || "",
                fromFamily: f.fontName || "",
                fromStyle: f.styleName || "",
                faceId: tgt.faceId,
                instanceName: tgt.instanceName || "",
                instancePostscript: tgt.instancePostscript || ""
            })
        }
        if (reqMappings.length === 0) return
        Backend.replaceAppDocFonts(activeApp, {
            includeHidden: includeHidden,
            unlockLocked: unlockLocked,
            remember: true,
            mappings: reqMappings
        })
    }

    function friendlyErrorTitle() {
        if (reportCode === "not-running") return Theme.t("qt.doc.errNotRunningTitle", "未检测到正在运行的 Photoshop")
        if (reportCode === "no-document") return Theme.t("qt.doc.errNoDocTitle", "Photoshop 中没有打开的文档")
        if (reportCode === "app-busy") return Theme.t("qt.doc.errBusyTitle", "Photoshop 当前正忙或被弹窗阻塞")
        if (reportCode === "com-unavailable") return Theme.t("qt.doc.errComTitle", "无法连接到 Photoshop 进程")
        if (reportCode === "unsupported-app") return Theme.t("qt.doc.errUnsupportedTitle", "Illustrator 支持开发中")
        return Theme.t("qt.doc.errGenericTitle", "扫描文档失败")
    }

    function friendlyErrorDetail() {
        if (reportCode === "not-running") return Theme.t("qt.doc.errNotRunningDesc", "请先启动 Photoshop 并打开需要检查的 PSD 文档，再点击重新扫描。")
        if (reportCode === "no-document") return Theme.t("qt.doc.errNoDocDesc", "请先在 Photoshop 中打开一份 PSD / PSB 文档，再点击重新扫描。")
        if (reportCode === "app-busy") return Theme.t("qt.doc.errBusyDesc", "如果 Photoshop 正弹出「某些文本图层包含缺失的字体」或其它模态对话框，请先关闭弹窗后再重试。")
        if (reportCode === "com-unavailable") return Theme.t("qt.doc.errComDesc", "Photoshop 正在运行，但 COM 权限可能不一致（例如其中一个程序以管理员身份运行）。请使用相同权限启动后再试。")
        if (reportCode === "unsupported-app") return Theme.t("qt.doc.errUnsupportedDesc", "当前版本已完整支持 Photoshop 文档检测与混排精确替换；Illustrator 支持将在后续版本接入。")
        return report.error || Theme.t("qt.doc.errGenericDesc", "请确认 Photoshop 响应正常后重试。")
    }

    Component.onCompleted: Backend.scanAppDocFonts(activeApp)

    Connections {
        target: Backend
        function onDocFontsScanCompleted() {
            docOverlay.applyRememberedFromReport()
        }
    }

    Keys.onEscapePressed: {
        if (docOverlay.pickerOpen) docOverlay.pickerOpen = false
        else docOverlay.closeRequested()
    }

    component Pill: Rectangle {
        id: pl
        property string text: ""
        property color fg: Theme.textPrimary
        property color bg: Theme.e2
        property color borderCol: "transparent"
        property bool bold: false
        implicitHeight: Theme.dp(18)
        implicitWidth: pTxt.implicitWidth + Theme.dp(10)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.dp(4)
        color: bg
        border.width: borderCol.a > 0 ? Theme.hairline() : 0
        border.color: borderCol
        Text {
            id: pTxt
            anchors.centerIn: parent
            text: pl.text
            color: pl.fg
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(9)
            font.weight: pl.bold ? Font.DemiBold : Font.Normal
        }
    }

    component CheckToggle: Rectangle {
        id: chk
        property bool checked: true
        property string label: ""
        signal toggled(bool next)
        implicitHeight: Theme.dp(24)
        implicitWidth: cRow.implicitWidth + Theme.dp(10)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.dp(5)
        color: cMa.containsMouse ? Theme.e2 : "transparent"
        RowLayout {
            id: cRow
            anchors.centerIn: parent
            spacing: Theme.dp(6)
            Rectangle {
                implicitWidth: Theme.dp(14); implicitHeight: Theme.dp(14); radius: Theme.radiusXs
                color: chk.checked ? Theme.focusBlue : Theme.e1
                border.width: Theme.hairline(); border.color: chk.checked ? Theme.focusBlue : Theme.borderHover
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                LucideIcon { visible: chk.checked; anchors.centerIn: parent; name: "check"; size: Theme.dp(10); strokeWidth: 2.3; color: Theme.onPrimary }
            }
            Text { text: chk.label; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
        }
        MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chk.toggled(!chk.checked) }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: function(w) { w.accepted = true }
        onClicked: {
            if (docOverlay.pickerOpen) docOverlay.pickerOpen = false
            else docOverlay.closeRequested()
        }
    }

    Rectangle {
        id: modalCard
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(44), Theme.dp(960))
        height: Math.min(parent.height - Theme.dp(44), Theme.dp(740))
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: modalCard.radius; anchors.rightMargin: modalCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(6); anchors.bottomMargin: -Theme.dp(12)
            anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
            radius: modalCard.radius; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: modalCard.radius; color: Theme.shadowDeep
        }

        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(20)
            spacing: Theme.dp(12)

            // ── Header Bar ──
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(12)
                ColumnLayout {
                    spacing: Theme.dp(2)
                    Layout.fillWidth: true
                    Text {
                        text: Theme.t("qt.doc.title", "设计文档字体检测与替换")
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(16)
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: Theme.t("qt.doc.subtitle", "检测当前活动文档的缺失字体与字重，支持本地一键启用、按字重批量替换（保留混排样式，单步 Ctrl+Z 撤回）。")
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                UiSeg {
                    value: docOverlay.activeApp
                    segHeight: 30
                    options: [
                        { id: "photoshop", label: "Photoshop" },
                        { id: "illustrator", label: "Illustrator" }
                    ]
                    onPicked: function(k) {
                        if (docOverlay.activeApp !== k) {
                            docOverlay.activeApp = k
                            docOverlay.clearAllMappings()
                            Backend.scanAppDocFonts(k)
                        }
                    }
                }
                UiBtn { iconName: "x"; btnHeight: 28; hPad: 0; iconSize: 13; onClicked: docOverlay.closeRequested() }
            }

            // ── Document Status & Filter Toolbar ──
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statusBarRow.implicitHeight + Theme.dp(16)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                RowLayout {
                    id: statusBarRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12)
                    spacing: Theme.dp(10)

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(3)
                        RowLayout {
                            spacing: Theme.dp(8)
                            LucideIcon {
                                name: docOverlay.reportOk ? "file-search" : "alert-triangle"
                                size: Theme.dp(14)
                                color: docOverlay.reportOk ? Theme.textPrimary : Theme.starAmber
                            }
                            Text {
                                text: Backend.docFontsScanning
                                    ? Theme.t("qt.doc.scanningDoc", "正在扫描活动文档…")
                                    : (docOverlay.reportOk
                                        ? (docOverlay.docName || Theme.t("qt.doc.untitled", "未命名文档"))
                                        : docOverlay.friendlyErrorTitle())
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(12)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.maximumWidth: Theme.dp(280)
                            }
                            Pill {
                                visible: docOverlay.reportOk && docOverlay.missingCount > 0
                                text: Theme.t("qt.doc.missingBadge", "{count} 项缺失", { count: docOverlay.missingCount })
                                fg: Theme.expiryRed; bg: Theme.redBg; bold: true
                            }
                            Pill {
                                visible: docOverlay.reportOk && docOverlay.missingCount === 0
                                text: Theme.t("qt.doc.noMissingBadge", "无缺失字体")
                                fg: Theme.activeGreen; bg: Theme.greenBg; bold: true
                            }
                        }
                        RowLayout {
                            visible: docOverlay.reportOk && !Backend.docFontsScanning
                            spacing: Theme.dp(10)
                            Text {
                                text: Theme.t("qt.doc.statsLine", "共 {layers} 个文字图层 · {fonts} 项字重", {
                                    layers: docOverlay.textLayerCount,
                                    fonts: docOverlay.totalFontCount
                                })
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                            Text {
                                visible: docOverlay.smartObjectCount > 0
                                text: Theme.t("qt.doc.smartObjHint", "含 {count} 个智能对象（暂未扫描内部文字）", { count: docOverlay.smartObjectCount })
                                color: Theme.starAmber
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                        }
                    }

                    UiBtn {
                        visible: docOverlay.reportOk && docOverlay.activatableMissingIds.length > 0
                        iconName: "power"
                        label: Theme.t("qt.doc.activateAllLocal", "启用本地已有 ({count})", { count: docOverlay.activatableMissingIds.length })
                        btnHeight: 28; hPad: 9; fontSize: 11
                        customFg: Theme.activeGreen
                        enabledBtn: !Backend.docFontsReplacing && !Backend.docFontsScanning
                        onClicked: Backend.activateDocMissingFonts(docOverlay.activatableMissingIds, docOverlay.activeApp)
                    }

                    UiSeg {
                        visible: docOverlay.reportOk
                        value: docOverlay.viewTab
                        segHeight: 28
                        options: {
                            var _r = Theme.localeRev
                            return [
                                { id: "missing", label: Theme.t("qt.doc.tabMissing", "缺失 ({count})", { count: docOverlay.missingCount }) },
                                { id: "all", label: Theme.t("qt.doc.tabAll", "全部已用 ({count})", { count: docOverlay.totalFontCount }) }
                            ]
                        }
                        onPicked: function(k) { docOverlay.viewTab = k }
                    }

                    UiBtn {
                        iconName: "refresh-cw"
                        btnHeight: 28; hPad: 0; iconSize: 13
                        hintText: Theme.t("qt.doc.rescan", "重新扫描当前文档")
                        enabledBtn: !Backend.docFontsScanning && !Backend.docFontsReplacing
                        onClicked: Backend.scanAppDocFonts(docOverlay.activeApp)
                    }
                }
            }

            // ── Contextual Smart Same-Family Auto-Match Banner ──
            Rectangle {
                visible: !!docOverlay.familySuggestion && docOverlay.reportOk
                Layout.fillWidth: true
                implicitHeight: sugRow.implicitHeight + Theme.dp(14)
                radius: Theme.radiusSm
                color: Theme.blueBg
                border.width: Theme.hairline()
                border.color: Theme.blueAccent

                RowLayout {
                    id: sugRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(10)
                    spacing: Theme.dp(8)
                    LucideIcon { name: "wand-2"; size: Theme.dp(14); color: Theme.blueAccent }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: docOverlay.familySuggestion
                            ? Theme.t("qt.doc.smartMatchPrompt", "文档中还有 {count} 个「{src}」字重未配置，是否按字重自动匹配到「{dst}」？", {
                                count: docOverlay.familySuggestion.siblings.length,
                                src: docOverlay.familySuggestion.srcFamily,
                                dst: docOverlay.familySuggestion.targetFamily
                            })
                            : ""
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    UiBtn {
                        label: Theme.t("qt.doc.smartMatchBtn", "自动匹配同族字重")
                        btnHeight: 24; hPad: 9; fontSize: 10; accent: true
                        customFg: Theme.blueAccent
                        onClicked: docOverlay.applyFamilySuggestion()
                    }
                    UiBtn {
                        iconName: "x"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 11
                        onClicked: docOverlay.familySuggestion = null
                    }
                }
            }

            // ── Main Content Body ──
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Loading State
                ColumnLayout {
                    visible: Backend.docFontsScanning && !docOverlay.reportOk
                    anchors.centerIn: parent
                    spacing: Theme.dp(10)
                    LucideIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: "refresh-cw"; size: Theme.dp(24); color: Theme.textTertiary
                        RotationAnimation on rotation { running: Backend.docFontsScanning && !Theme.reduceMotion; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Theme.t("qt.doc.scanningHint", "正在读取 Photoshop 活动文档文字图层…")
                        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13)
                    }
                }

                // Error / Not-Running / Busy State
                ColumnLayout {
                    visible: !Backend.docFontsScanning && !docOverlay.reportOk
                    anchors.centerIn: parent
                    width: Math.min(parent.width - Theme.dp(60), Theme.dp(460))
                    spacing: Theme.dp(10)
                    LucideIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: docOverlay.reportCode === "unsupported-app" ? "sparkles" : "alert-triangle"
                        size: Theme.dp(28)
                        color: docOverlay.reportCode === "unsupported-app" ? Theme.blueAccent : Theme.starAmber
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: docOverlay.friendlyErrorTitle()
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: docOverlay.friendlyErrorDetail()
                        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                    }
                    UiBtn {
                        visible: docOverlay.reportCode !== "unsupported-app"
                        Layout.alignment: Qt.AlignHCenter
                        iconName: "refresh-cw"
                        label: Theme.t("qt.doc.retryScan", "重新扫描")
                        btnHeight: 30; hPad: 14; accent: true
                        onClicked: Backend.scanAppDocFonts(docOverlay.activeApp)
                    }
                }

                // Clean / Empty State when reportOk && visibleFonts.length === 0
                ColumnLayout {
                    visible: docOverlay.reportOk && docOverlay.visibleFonts.length === 0
                    anchors.centerIn: parent
                    width: Math.min(parent.width - Theme.dp(60), Theme.dp(440))
                    spacing: Theme.dp(10)
                    LucideIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: "check-circle"; size: Theme.dp(30); color: Theme.activeGreen
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: docOverlay.totalFontCount === 0
                            ? Theme.t("qt.doc.noTextLayers", "当前文档中没有文字图层")
                            : Theme.t("qt.doc.allFontsPresent", "当前文档所有字体均已就绪，没有缺失字体！")
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold
                    }
                    Text {
                        visible: docOverlay.totalFontCount > 0
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: Theme.t("qt.doc.switchToAllHint", "你也可以切换到「全部已用」查看文档版权状态，或对任意已用字体执行全局批量替换。")
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                    }
                    UiBtn {
                        visible: docOverlay.totalFontCount > 0 && docOverlay.viewTab === "missing"
                        Layout.alignment: Qt.AlignHCenter
                        label: Theme.t("qt.doc.viewAllUsed", "查看全部 {count} 项已用字体", { count: docOverlay.totalFontCount })
                        btnHeight: 28; hPad: 12
                        onClicked: docOverlay.viewTab = "all"
                    }
                }

                // Main Font Usage List
                ListView {
                    id: docFontList
                    visible: docOverlay.reportOk && docOverlay.visibleFonts.length > 0
                    anchors.fill: parent
                    clip: true
                    spacing: Theme.dp(8)
                    model: docOverlay.visibleFonts
                    ScrollBar.vertical: UiScrollBar {}

                    delegate: Rectangle {
                        id: fontCard
                        required property var modelData
                        required property int index

                        readonly property var chosen: docOverlay.getMapping(modelData.normKey)
                        readonly property bool expanded: docOverlay.isExpanded(modelData.normKey)
                        readonly property var layersList: modelData.layers || []
                        readonly property bool isLocalInactive: modelData.missing && modelData.localStatus === "inactive_in_library" && !!modelData.localMatch

                        width: docFontList.width - Theme.dp(6)
                        implicitHeight: cardCol.implicitHeight + Theme.dp(20)
                        radius: Theme.radius
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: chosen ? Theme.blueAccent : (modelData.missing ? Theme.borderHover : Theme.border)

                        ColumnLayout {
                            id: cardCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.margins: Theme.dp(10)
                            spacing: Theme.dp(8)

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.dp(8)

                                // Expand chevron
                                Rectangle {
                                    implicitWidth: Theme.dp(24); implicitHeight: Theme.dp(24); radius: Theme.dp(5)
                                    color: expMa.containsMouse ? Theme.e2 : "transparent"
                                    Layout.alignment: Qt.AlignVCenter
                                    LucideIcon {
                                        anchors.centerIn: parent
                                        name: fontCard.expanded ? "chevron-down" : "chevron-right"
                                        size: Theme.dp(13)
                                        color: Theme.textTertiary
                                    }
                                    MouseArea {
                                        id: expMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: docOverlay.toggleExpanded(fontCard.modelData.normKey)
                                    }
                                    ToolTip.visible: expMa.containsMouse; ToolTip.delay: 400
                                    ToolTip.text: Theme.t("qt.doc.expandLayersTip", "展开查看受影响的图层并定位")
                                }

                                // Source Font Info
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(3)

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.dp(6)
                                        Text {
                                            text: fontCard.modelData.fontName || fontCard.modelData.postscriptName || fontCard.modelData.key
                                            color: Theme.textPrimary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(13)
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            Layout.maximumWidth: Theme.dp(220)
                                        }
                                        Pill {
                                            visible: !!(fontCard.modelData.styleName)
                                            text: fontCard.modelData.styleName || ""
                                            fg: Theme.textSecondary; bg: Theme.e2
                                        }
                                        Pill {
                                            visible: !!fontCard.modelData.missing
                                            text: Theme.t("qt.doc.badgeMissing", "缺失")
                                            fg: Theme.expiryRed; bg: Theme.redBg; bold: true
                                        }
                                        Pill {
                                            visible: !fontCard.modelData.missing
                                            text: Theme.t("qt.doc.badgePresent", "已就绪")
                                            fg: Theme.activeGreen; bg: Theme.greenBg
                                        }
                                        Pill {
                                            visible: fontCard.isLocalInactive
                                            text: Theme.t("qt.doc.badgeLocalInactive", "本地已有 · 未启用")
                                            fg: Theme.activeGreen; bg: Theme.greenBg; borderCol: Theme.activeGreen
                                        }
                                        Pill {
                                            visible: fontCard.modelData.missing && fontCard.modelData.localStatus === "active_in_library"
                                            text: Theme.t("qt.doc.badgeLocalActive", "本地已启用")
                                            fg: Theme.starAmber; bg: Theme.amberBg
                                        }
                                        Pill {
                                            visible: !fontCard.modelData.missing || fontCard.modelData.localStatus !== "not_in_library"
                                            text: docOverlay.copyrightLabel(fontCard.modelData.copyrightClass, !!fontCard.modelData.copyrightExpired)
                                            fg: docOverlay.copyrightFg(fontCard.modelData.copyrightClass, !!fontCard.modelData.copyrightExpired)
                                            bg: docOverlay.copyrightBg(fontCard.modelData.copyrightClass, !!fontCard.modelData.copyrightExpired)
                                        }
                                    }

                                    RowLayout {
                                        spacing: Theme.dp(8)
                                        Text {
                                            visible: !!(fontCard.modelData.postscriptName)
                                            text: fontCard.modelData.postscriptName || ""
                                            color: Theme.textTertiary
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fs(10)
                                            elide: Text.ElideRight
                                            Layout.maximumWidth: Theme.dp(220)
                                        }
                                        Text {
                                            text: Theme.t("qt.doc.usageCount", "{layers} 个图层 · {ranges} 处", {
                                                layers: fontCard.modelData.layerCount,
                                                ranges: fontCard.modelData.rangeCount
                                            })
                                            color: Theme.textTertiary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(10)
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: docOverlay.toggleExpanded(fontCard.modelData.normKey)
                                            }
                                        }
                                    }
                                }

                                // Quick Activate Local Original Font Button
                                UiBtn {
                                    visible: fontCard.isLocalInactive
                                    iconName: "power"
                                    label: Theme.t("qt.doc.activateOriginal", "启用原字")
                                    btnHeight: 28; hPad: 8; fontSize: 10
                                    customFg: Theme.activeGreen
                                    enabledBtn: !Backend.docFontsReplacing && !Backend.docFontsScanning
                                    onClicked: Backend.activateDocMissingFonts([fontCard.modelData.localMatch.faceId], docOverlay.activeApp)
                                }

                                LucideIcon { name: "arrow-right"; size: Theme.dp(13); color: fontCard.chosen ? Theme.blueAccent : Theme.textTertiary }

                                // Replacement Target Selector
                                RowLayout {
                                    spacing: Theme.dp(4)

                                    Rectangle {
                                        id: targetBtn
                                        implicitHeight: Theme.dp(32)
                                        implicitWidth: Math.max(Theme.dp(190), Math.min(Theme.dp(270), tgtRow.implicitWidth + Theme.dp(18)))
                                        radius: Theme.radiusSm
                                        color: fontCard.chosen
                                            ? (tMa.containsMouse ? Theme.e3 : Theme.e2)
                                            : (tMa.containsMouse ? Theme.e2 : "transparent")
                                        border.width: Theme.hairline()
                                        border.color: fontCard.chosen ? Theme.blueAccent : (tMa.containsMouse ? Theme.borderHover : Theme.border)

                                        RowLayout {
                                            id: tgtRow
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8)
                                            spacing: Theme.dp(6)

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: fontCard.chosen
                                                        ? ((fontCard.chosen.displayName || fontCard.chosen.family) + (fontCard.chosen.style ? (" · " + fontCard.chosen.style) : ""))
                                                        : Theme.t("qt.doc.pickTarget", "选择替换字体…")
                                                    color: fontCard.chosen ? Theme.textPrimary : Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: fontCard.chosen ? Font.Medium : Font.Normal
                                                }
                                                RowLayout {
                                                    visible: !!fontCard.chosen && (fontCard.chosen.fromMemory || !fontCard.chosen.active)
                                                    spacing: Theme.dp(5)
                                                    Text {
                                                        visible: !!(fontCard.chosen && fontCard.chosen.fromMemory)
                                                        text: Theme.t("qt.doc.fromMemoryTag", "上次替换")
                                                        color: Theme.blueAccent
                                                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(9)
                                                    }
                                                    Text {
                                                        visible: !!(fontCard.chosen && !fontCard.chosen.active)
                                                        text: Theme.t("qt.doc.willAutoActivate", "将自动启用")
                                                        color: Theme.starAmber
                                                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(9)
                                                    }
                                                }
                                            }
                                            LucideIcon { name: "chevron-down"; size: Theme.dp(11); color: Theme.textTertiary }
                                        }

                                        MouseArea {
                                            id: tMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: docOverlay.openPickerFor(fontCard.modelData)
                                        }
                                    }

                                    UiBtn {
                                        visible: !!fontCard.chosen
                                        iconName: "x"; ghost: true; btnHeight: 26; hPad: 0; iconSize: 11
                                        hintText: Theme.t("qt.doc.clearMapping", "取消此项替换")
                                        onClicked: docOverlay.setMapping(fontCard.modelData.normKey, null, false)
                                    }
                                }
                            }

                            // Expandable Layers Detail List
                            Rectangle {
                                visible: fontCard.expanded && fontCard.layersList.length > 0
                                Layout.fillWidth: true
                                Layout.leftMargin: Theme.dp(28)
                                implicitHeight: layerListCol.implicitHeight + Theme.dp(12)
                                radius: Theme.radiusSm
                                color: Theme.canvas
                                border.width: Theme.hairline()
                                border.color: Theme.border

                                ColumnLayout {
                                    id: layerListCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: Theme.dp(6)
                                    spacing: Theme.dp(3)

                                    Repeater {
                                        model: fontCard.expanded ? fontCard.layersList : []
                                        delegate: Rectangle {
                                            id: lyrRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: Theme.dp(28)
                                            radius: Theme.dp(4)
                                            color: lyrMa.containsMouse ? Theme.e2 : "transparent"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(6)
                                                spacing: Theme.dp(6)

                                                LucideIcon {
                                                    visible: !lyrRow.modelData.visible
                                                    name: "eye-off"; size: Theme.dp(11); color: Theme.textTertiary
                                                }
                                                LucideIcon {
                                                    visible: !!lyrRow.modelData.locked
                                                    name: "lock"; size: Theme.dp(11); color: Theme.starAmber
                                                }
                                                Text {
                                                    text: lyrRow.modelData.layerName || ("#" + lyrRow.modelData.layerId)
                                                    color: lyrRow.modelData.visible ? Theme.textPrimary : Theme.textTertiary
                                                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                    Layout.maximumWidth: Theme.dp(200)
                                                }
                                                Text {
                                                    visible: !!(lyrRow.modelData.textSnippet)
                                                    text: "“" + (lyrRow.modelData.textSnippet || "") + "”"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Item { visible: !(lyrRow.modelData.textSnippet); Layout.fillWidth: true }
                                                Pill {
                                                    visible: Number(lyrRow.modelData.rangeCount || 1) > 1
                                                    text: Theme.t("qt.doc.rangeCount", "{count} 处", { count: lyrRow.modelData.rangeCount })
                                                    fg: Theme.textTertiary; bg: Theme.e2
                                                }
                                                UiBtn {
                                                    iconName: "crosshair"
                                                    label: Theme.t("qt.doc.locateLayer", "定位")
                                                    ghost: true; btnHeight: 22; hPad: 6; fontSize: 10; iconSize: 11
                                                    hintText: Theme.t("qt.doc.locateLayerTip", "在 Photoshop 中选中此图层")
                                                    onClicked: Backend.locateAppDocLayer(docOverlay.activeApp, Number(lyrRow.modelData.layerId))
                                                }
                                            }
                                            MouseArea {
                                                id: lyrMa; anchors.fill: parent; hoverEnabled: true; z: -1
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Backend.locateAppDocLayer(docOverlay.activeApp, Number(lyrRow.modelData.layerId))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Footer Action Bar ──
            Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(10)

                CheckToggle {
                    checked: docOverlay.includeHidden
                    label: Theme.t("qt.doc.optHidden", "包含隐藏图层")
                    onToggled: function(v) { docOverlay.includeHidden = v }
                }
                CheckToggle {
                    checked: docOverlay.unlockLocked
                    label: Theme.t("qt.doc.optUnlock", "临时解锁锁定图层（替换后恢复）")
                    onToggled: function(v) { docOverlay.unlockLocked = v }
                }

                Item { Layout.fillWidth: true }

                UiBtn {
                    visible: docOverlay.mappedCount > 0
                    label: Theme.t("qt.doc.clearAll", "清空已选")
                    ghost: true; btnHeight: 30; hPad: 10
                    onClicked: docOverlay.clearAllMappings()
                }
                UiBtn {
                    iconName: Backend.docFontsReplacing ? "refresh-cw" : "check"
                    label: Backend.docFontsReplacing
                        ? Theme.t("qt.doc.replacing", "正在替换…")
                        : (docOverlay.mappedCount > 0
                            ? Theme.t("qt.doc.applyReplaceCount", "一键替换（{items} 项 · {layers} 个图层）", {
                                items: docOverlay.mappedCount,
                                layers: docOverlay.mappedLayerSum
                            })
                            : Theme.t("qt.doc.applyReplaceEmpty", "请选择替换字体"))
                    btnHeight: 32; hPad: 14; fontSize: 12
                    primary: docOverlay.mappedCount > 0
                    enabledBtn: docOverlay.reportOk && docOverlay.mappedCount > 0 && !Backend.docFontsReplacing && !Backend.docFontsScanning
                    onClicked: docOverlay.executeReplace()
                }
            }
        }

        // ── Inline Searchable Replacement Font & Weight Picker Modal ──
        Rectangle {
            visible: docOverlay.pickerOpen
            anchors.fill: parent
            radius: Theme.radiusLg
            color: Theme.scrim
            z: 20

            MouseArea {
                anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons
                onWheel: function(w) { w.accepted = true }
                onClicked: docOverlay.pickerOpen = false
            }

            Rectangle {
                id: pickerCard
                anchors.centerIn: parent
                width: Math.min(parent.width - Theme.dp(32), Theme.dp(880))
                height: Math.min(parent.height - Theme.dp(36), Theme.dp(620))
                radius: Theme.radiusLg
                color: Theme.panelBg
                border.width: Theme.hairline()
                border.color: Theme.borderHover
                clip: true

                Rectangle {
                    visible: Theme.dark; z: 5
                    anchors.top: parent.top; anchors.topMargin: Theme.hairline()
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: pickerCard.radius; anchors.rightMargin: pickerCard.radius
                    height: Theme.hairline(); color: Theme.edgeHighlightStrong
                }

                MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Picker Header
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: Theme.dp(14)
                        Layout.bottomMargin: Theme.dp(10)
                        spacing: Theme.dp(8)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(2)
                            Text {
                                text: docOverlay.pickerSourceItem
                                    ? Theme.t("qt.doc.pickerTitle", "为「{font}」选择替换字体与字重", {
                                        font: (docOverlay.pickerSourceItem.fontName || docOverlay.pickerSourceItem.key)
                                            + (docOverlay.pickerSourceItem.styleName ? (" " + docOverlay.pickerSourceItem.styleName) : "")
                                    })
                                    : Theme.t("qt.doc.pickTarget", "选择替换字体…")
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                            Text {
                                text: Theme.t("qt.doc.pickerSubtitle", "支持中文名、英文族名与 PostScript 检索，点击下方具体字重即可选定（未启用字体会在替换时自动启用）。")
                                color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                        }
                        UiBtn { iconName: "x"; btnHeight: 26; hPad: 0; iconSize: 12; onClicked: docOverlay.pickerOpen = false }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }

                    // Two-column Picker Body: Left Collections & Tags Sidebar + Right Search & Font List
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // ── Left Sidebar: Quick Scopes + Collections + Tags ──
                        Rectangle {
                            Layout.preferredWidth: Theme.dp(196)
                            Layout.fillHeight: true
                            color: Theme.sidebarBg

                            Flickable {
                                id: pickSideFlick
                                anchors.fill: parent
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                contentWidth: width
                                contentHeight: pickSideCol.implicitHeight + Theme.dp(16)
                                ScrollBar.vertical: UiScrollBar {}

                                ColumnLayout {
                                    id: pickSideCol
                                    width: pickSideFlick.width - Theme.dp(16)
                                    x: Theme.dp(8); y: Theme.dp(8)
                                    spacing: Theme.dp(3)

                                    // Quick scopes: All / Favorites / Active
                                    Repeater {
                                        model: {
                                            var _r = Theme.localeRev
                                            return [
                                                { sc: "", ico: "library", lbl: Theme.t("side.library", "字体库"), cnt: Backend.totalFamilies },
                                                { sc: "favorites", ico: "star", lbl: Theme.t("side.favorites", "收藏"), cnt: Backend.favoriteFamilies },
                                                { sc: "active", ico: "power", lbl: Theme.t("side.activated", "已启用"), cnt: Backend.activeFamilies }
                                            ]
                                        }
                                        delegate: Rectangle {
                                            id: qScopeRow
                                            required property var modelData
                                            readonly property bool isSel: docOverlay.pickerScope === modelData.sc
                                            Layout.fillWidth: true; implicitHeight: Theme.dp(27); radius: Theme.radiusSm
                                            color: isSel ? Theme.focusBlueSoft : (qsMa.containsMouse ? Theme.e2 : "transparent")
                                            border.width: isSel ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                            Rectangle { visible: qScopeRow.isSel; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(13); radius: Theme.dp(1.25); color: Theme.focusBlue }
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(7)
                                                LucideIcon { name: qScopeRow.modelData.ico; size: Theme.dp(12); color: qScopeRow.isSel ? Theme.focusBlue : Theme.textTertiary }
                                                Text {
                                                    text: qScopeRow.modelData.lbl
                                                    color: qScopeRow.isSel ? Theme.textPrimary : Theme.textSecondary
                                                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: qScopeRow.isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                Text { text: String(qScopeRow.modelData.cnt); color: qScopeRow.isSel ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                            }
                                            MouseArea {
                                                id: qsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: docOverlay.setPickerScope(qScopeRow.modelData.sc)
                                            }
                                        }
                                    }

                                    // Collections Section
                                    Text {
                                        Layout.topMargin: Theme.dp(8); Layout.leftMargin: Theme.dp(6)
                                        text: Theme.t("side.collections", "分组") + " (" + Backend.collectionList.length + ")"
                                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        visible: Backend.collectionList.length > 6
                                        Layout.fillWidth: true; implicitHeight: Theme.dp(24); radius: Theme.radiusSm
                                        color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                        TextInput {
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); clip: true
                                            text: docOverlay.pickerColFilter
                                            onTextChanged: docOverlay.pickerColFilter = text
                                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("side.collectionSearch", "搜索分组…"); color: Theme.textTertiary; font: parent.font }
                                        }
                                    }
                                    Repeater {
                                        model: docOverlay.pickerOpen ? Backend.collectionList : []
                                        delegate: Rectangle {
                                            id: pColRow
                                            required property var modelData
                                            readonly property bool matches: !docOverlay.pickerColFilter.trim()
                                                || String(modelData.name || "").toLowerCase().indexOf(docOverlay.pickerColFilter.trim().toLowerCase()) >= 0
                                            readonly property string scKey: "collection:" + modelData.name
                                            readonly property bool isSel: docOverlay.pickerScope === scKey
                                            visible: matches
                                            Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(26) : 0; radius: Theme.radiusSm
                                            color: isSel ? Theme.focusBlueSoft : (pcMa.containsMouse ? Theme.e2 : "transparent")
                                            border.width: isSel ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                            Rectangle { visible: pColRow.isSel; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(12); radius: Theme.dp(1.25); color: Theme.focusBlue }
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                                                LucideIcon { name: "folder-open"; size: Theme.dp(12); color: pColRow.isSel ? Theme.focusBlue : Theme.textTertiary }
                                                Text {
                                                    text: pColRow.modelData.name
                                                    color: pColRow.isSel ? Theme.textPrimary : Theme.textSecondary
                                                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: pColRow.isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                Text { text: String(pColRow.modelData.count); color: pColRow.isSel ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                            }
                                            MouseArea {
                                                id: pcMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: docOverlay.setPickerScope(pColRow.scKey)
                                            }
                                        }
                                    }

                                    // Tags Section
                                    Text {
                                        Layout.topMargin: Theme.dp(8); Layout.leftMargin: Theme.dp(6)
                                        text: Theme.t("side.tags", "标签") + " (" + Backend.tagList.length + ")"
                                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        visible: Backend.tagList.length > 8
                                        Layout.fillWidth: true; implicitHeight: Theme.dp(24); radius: Theme.radiusSm
                                        color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                        TextInput {
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); clip: true
                                            text: docOverlay.pickerTagFilter
                                            onTextChanged: docOverlay.pickerTagFilter = text
                                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("tag.filterPlaceholder", "过滤标签…"); color: Theme.textTertiary; font: parent.font }
                                        }
                                    }
                                    Repeater {
                                        model: docOverlay.pickerOpen ? Backend.tagList : []
                                        delegate: Rectangle {
                                            id: pTagRow
                                            required property var modelData
                                            readonly property bool matches: !docOverlay.pickerTagFilter.trim()
                                                || String(modelData.name || "").toLowerCase().indexOf(docOverlay.pickerTagFilter.trim().toLowerCase()) >= 0
                                            readonly property string scKey: "tag:" + modelData.name
                                            readonly property bool isSel: docOverlay.pickerScope === scKey
                                            visible: matches
                                            Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(25) : 0; radius: Theme.radiusSm
                                            color: isSel ? Theme.focusBlueSoft : (ptMa.containsMouse ? Theme.e2 : "transparent")
                                            border.width: isSel ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                            Rectangle { visible: pTagRow.isSel; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(12); radius: Theme.dp(1.25); color: Theme.focusBlue }
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(7)
                                                Rectangle {
                                                    implicitWidth: Theme.dp(7); implicitHeight: Theme.dp(7); radius: implicitWidth / 2
                                                    color: pTagRow.modelData.color ? Theme.tagColorHex(pTagRow.modelData.color) : Theme.textTertiary
                                                }
                                                Text {
                                                    text: pTagRow.modelData.name
                                                    color: pTagRow.isSel ? Theme.textPrimary : Theme.textSecondary
                                                    font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: pTagRow.isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                Text { text: String(pTagRow.modelData.count); color: pTagRow.isSel ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                            }
                                            MouseArea {
                                                id: ptMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: docOverlay.setPickerScope(pTagRow.scKey)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillHeight: true; implicitWidth: Theme.hairline(); color: Theme.border }

                        // ── Right Panel: Search Box + Font Cards ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.margins: Theme.dp(12)
                            spacing: Theme.dp(10)

                            // Search box + active scope badge
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: Theme.dp(34)
                                radius: Theme.radiusSm
                                color: pickerSearchIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                                border.width: Theme.hairline()
                                border.color: pickerSearchIn.activeFocus ? Theme.focusBlue : Theme.border
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                                    LucideIcon { name: "search"; size: Theme.dp(14); color: pickerSearchIn.activeFocus ? Theme.focusBlue : Theme.textTertiary }
                                    Rectangle {
                                        visible: docOverlay.pickerScope.length > 0
                                        implicitHeight: Theme.dp(22); implicitWidth: scBadgeRow.implicitWidth + Theme.dp(10)
                                        radius: Theme.radiusXs; color: Theme.focusBlueSoft; border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                                        RowLayout {
                                            id: scBadgeRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                                            Text { text: docOverlay.pickerScopeLabel(); color: Theme.focusBlue; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium }
                                            LucideIcon { name: "x"; size: Theme.dp(10); color: Theme.focusBlue }
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: docOverlay.setPickerScope("") }
                                    }
                                    TextInput {
                                        id: pickerSearchIn
                                        Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary
                                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                                        text: docOverlay.pickerQuery; clip: true
                                        onTextChanged: docOverlay.refreshPickerResults(text)
                                        Keys.onEscapePressed: docOverlay.pickerOpen = false
                                        Text {
                                            visible: !pickerSearchIn.text
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: Theme.t("qt.doc.pickerPlaceholder", "搜索字族名，例如：思源黑体、Source Han Sans、Inter…")
                                            color: Theme.textTertiary; font: pickerSearchIn.font
                                        }
                                    }
                                    UiBtn {
                                        visible: pickerSearchIn.text.length > 0
                                        iconName: "x"; ghost: true; btnHeight: 20; hPad: 0; iconSize: 11
                                        onClicked: { pickerSearchIn.text = ""; docOverlay.refreshPickerResults("") }
                                    }
                                }
                            }

                            // Results list
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    visible: docOverlay.pickerResults.length === 0
                                    anchors.centerIn: parent
                                    text: Theme.t("qt.doc.pickerNoMatch", "字体库中没有匹配的字体")
                                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                                }

                                ListView {
                                    id: pickerList
                                    visible: docOverlay.pickerResults.length > 0
                                    anchors.fill: parent
                                    clip: true
                                    spacing: Theme.dp(8)
                                    model: docOverlay.pickerResults
                                    ScrollBar.vertical: UiScrollBar {}

                                    delegate: Rectangle {
                                        id: famPickCard
                                        required property var modelData
                                        readonly property var stylesArr: modelData.styles || []
                                        readonly property var leadStyle: stylesArr.length > 0 ? stylesArr[0] : null
                                        readonly property int srcWantWeight: docOverlay.inferSourceWeight(docOverlay.pickerSourceItem)

                                        width: pickerList.width - Theme.dp(6)
                                        implicitHeight: famPickCol.implicitHeight + Theme.dp(18)
                                        radius: Theme.radiusSm
                                        color: Theme.e1
                                        border.width: Theme.hairline()
                                        border.color: Theme.border

                                        ColumnLayout {
                                            id: famPickCol
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                            anchors.margins: Theme.dp(9)
                                            spacing: Theme.dp(6)

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(6)
                                                Rectangle {
                                                    implicitWidth: Theme.dp(7); implicitHeight: Theme.dp(7); radius: implicitWidth / 2
                                                    color: famPickCard.modelData.active ? Theme.activeGreen : Theme.textDisabled
                                                }
                                                Text {
                                                    text: famPickCard.modelData.displayName || famPickCard.modelData.family
                                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold
                                                    elide: Text.ElideRight; Layout.maximumWidth: Theme.dp(240)
                                                }
                                                Text {
                                                    visible: famPickCard.modelData.displayName && famPickCard.modelData.displayName !== famPickCard.modelData.family
                                                    text: famPickCard.modelData.family
                                                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                Item { visible: !(famPickCard.modelData.displayName && famPickCard.modelData.displayName !== famPickCard.modelData.family); Layout.fillWidth: true }
                                                Pill {
                                                    visible: !!famPickCard.modelData.isVariable
                                                    text: "VF"; fg: Theme.blueAccent; bg: Theme.blueBg; bold: true
                                                }
                                                Pill {
                                                    text: docOverlay.copyrightLabel(famPickCard.modelData.copyrightClass, !!famPickCard.modelData.copyrightExpired)
                                                    fg: docOverlay.copyrightFg(famPickCard.modelData.copyrightClass, !!famPickCard.modelData.copyrightExpired)
                                                    bg: docOverlay.copyrightBg(famPickCard.modelData.copyrightClass, !!famPickCard.modelData.copyrightExpired)
                                                }
                                            }

                                            // Compact live font preview
                                            FontPreview {
                                                visible: !!famPickCard.leadStyle
                                                Layout.fillWidth: true
                                                implicitHeight: Theme.dp(28)
                                                faceId: famPickCard.leadStyle ? famPickCard.leadStyle.faceId : ""
                                                variation: famPickCard.leadStyle ? (famPickCard.leadStyle.variation || "") : ""
                                                text: (docOverlay.pickerSourceItem && docOverlay.pickerSourceItem.layers && docOverlay.pickerSourceItem.layers.length > 0 && docOverlay.pickerSourceItem.layers[0].textSnippet)
                                                    ? docOverlay.pickerSourceItem.layers[0].textSnippet
                                                    : ((famPickCard.modelData.displayName || famPickCard.modelData.family) + " AaBb 0123")
                                                fontSize: 18
                                                color: Theme.previewColor
                                            }

                                            // Clickable weight / VF preset chips
                                            Flow {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(5)
                                                Repeater {
                                                    model: famPickCard.stylesArr
                                                    delegate: Rectangle {
                                                        id: styChip
                                                        required property var modelData
                                                        readonly property bool isWeightHit: Number(modelData.weight || 400) === famPickCard.srcWantWeight
                                                        implicitHeight: Theme.dp(24)
                                                        implicitWidth: chipRow.implicitWidth + Theme.dp(14)
                                                        radius: Theme.dp(5)
                                                        color: chipMa.containsMouse ? Theme.e3 : (isWeightHit ? Theme.blueBg : Theme.e2)
                                                        border.width: Theme.hairline()
                                                        border.color: (chipMa.containsMouse || isWeightHit) ? Theme.blueAccent : Theme.border

                                                        RowLayout {
                                                            id: chipRow
                                                            anchors.centerIn: parent
                                                            spacing: Theme.dp(4)
                                                            Rectangle {
                                                                implicitWidth: Theme.dp(5); implicitHeight: Theme.dp(5); radius: implicitWidth / 2
                                                                color: styChip.modelData.active ? Theme.activeGreen : Theme.starAmber
                                                            }
                                                            Text {
                                                                text: styChip.modelData.style || "Regular"
                                                                color: styChip.isWeightHit ? Theme.textPrimary : Theme.textSecondary
                                                                font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                                                font.weight: styChip.isWeightHit ? Font.DemiBold : Font.Normal
                                                            }
                                                        }
                                                        MouseArea {
                                                            id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: docOverlay.pickTargetChoice(famPickCard.modelData, styChip.modelData)
                                                        }
                                                        ToolTip.visible: chipMa.containsMouse; ToolTip.delay: 350
                                                        ToolTip.text: (styChip.modelData.postscriptName || styChip.modelData.style)
                                                            + (styChip.modelData.active ? "" : (" · " + Theme.t("qt.doc.willAutoActivate", "将自动启用")))
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
