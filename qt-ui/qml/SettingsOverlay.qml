import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: overlay
    color: Theme.dark ? "#6b08080a" : "#2912121a"

    property var hostWindow: null
    property string section: "general" // general | library | integrations | data | appearance | update
    property string searchQuery: ""
    property bool tokenVisible: false
    property bool recordingHotkey: false
    property string flashKey: ""
    property bool resyncDialogOpen: false
    property string allowClientDraft: ""

    signal closeRequested()
    signal openDuplicates()

    readonly property var navItems: [
        { key: "general", label: "通用", icon: "settings", kw: "通用 常用 language 语言 系统 system 托盘 tray 开机 autostart 启动 最小化 速览 quickbar 快捷键 hotkey 恢复" },
        { key: "library", label: "字体库", icon: "folder-sync", kw: "字体库 library 文件夹 folder 目录 监视 watch 自动启用 auto activate 扫描 默认 自定义" },
        { key: "integrations", label: "插件与集成", icon: "puzzle", kw: "插件 plugin 接口 api 端口 token 令牌 危险 亲和 affinity canvas 在线 online 字体浏览器 网络" },
        { key: "data", label: "库数据", icon: "database-backup", kw: "数据 data 导出 export 导入 import 备份 backup 标签 tags 分组 collections 备注 notes 版权 copyright 重复 dedupe 归置 重算 目录名" },
        { key: "appearance", label: "外观", icon: "sun-moon", kw: "外观 appearance 主题 theme 边框 颜色 glow 动效 motion 透明 transparency 缩放 scale 声音 sound 音效 自动标签 auto tag" },
        { key: "update", label: "更新与关于", icon: "refresh-cw", kw: "更新 update 版本 version 关于 about 检查" }
    ]

    readonly property var searchableRows: [
        { section: "general", id: "language", label: "语言", kw: "language 中文 英文 系统" },
        { section: "general", id: "closeToTray", label: "关闭到托盘", kw: "tray 托盘 后台" },
        { section: "general", id: "autostart", label: "开机自动启动", kw: "autostart 启动项" },
        { section: "general", id: "startMinimized", label: "启动时最小化", kw: "minimized 静默 托盘" },
        { section: "general", id: "restoreOnLaunch", label: "启动时恢复上次启用的字体", kw: "restore 恢复 启用" },
        { section: "general", id: "quickbarHotkey", label: "速览快捷键", kw: "hotkey 热键 quickbar 录制" },
        { section: "general", id: "quickbarHotkeyOpens", label: "在完整界面按快捷键唤出速览", kw: "quickbar 唤出 速览" },
        { section: "library", id: "watch", label: "监视新字体", kw: "watch 自动扫描 监听" },
        { section: "library", id: "autoActivate", label: "启用导入的字体", kw: "auto activate 自动启用 导入" },
        { section: "library", id: "watchedFolders", label: "监视的文件夹", kw: "folder 附加目录 添加文件夹" },
        { section: "library", id: "libraryFolder", label: "字体库文件夹", kw: "library 默认 自定义 切换" },
        { section: "integrations", id: "api", label: "开启本地 API", kw: "http api 127.0.0.1 接口" },
        { section: "integrations", id: "apiPort", label: "端口", kw: "port 端口 自动" },
        { section: "integrations", id: "apiToken", label: "访问令牌", kw: "token bearer 密钥 重置" },
        { section: "integrations", id: "apiDangerous", label: "允许危险操作", kw: "dangerous 授权 mcp" },
        { section: "integrations", id: "plugins", label: "插件", kw: "plugin 目录 重新扫描" },
        { section: "integrations", id: "affinity", label: "Affinity by Canva 自动启用", kw: "affinity canva 连接 退出停用" },
        { section: "integrations", id: "online", label: "浏览并下载免费字体", kw: "online google fonts fontsource 在线" },
        { section: "data", id: "curation", label: "标签、分组、备注与版权", kw: "export import 导出 导入 整包 备份" },
        { section: "data", id: "dedupe", label: "与系统重复的字体", kw: "dedupe 去重 归置 还原 查重" },
        { section: "data", id: "labelResync", label: "按证据重算目录名", kw: "resync 版权 后缀 目录名" },
        { section: "appearance", id: "theme", label: "主题", kw: "theme 深色 浅色 系统" },
        { section: "appearance", id: "frameGlowMain", label: "主界面边框颜色", kw: "glow border 边框 宝蓝 墨黑 纸白" },
        { section: "appearance", id: "frameGlowQuick", label: "速览边框颜色", kw: "glow quickbar 速览 边框" },
        { section: "appearance", id: "motion", label: "动态效果", kw: "motion 减弱 动效 动画" },
        { section: "appearance", id: "reduceTransparency", label: "减少透明度", kw: "transparency 透明 毛玻璃" },
        { section: "appearance", id: "uiScale", label: "界面缩放", kw: "scale dpi 缩放 比例" },
        { section: "appearance", id: "sound", label: "界面音效", kw: "sound 声音 提示音" },
        { section: "appearance", id: "autoTag", label: "自动标签", kw: "auto tag 自动 标签" },
        { section: "update", id: "updateAuto", label: "自动检查更新", kw: "update 更新 版本 检查" }
    ]

    readonly property string needle: searchQuery.trim().toLowerCase()

    readonly property var filteredNav: {
        if (!needle) return navItems
        var out = []
        for (var i = 0; i < navItems.length; i++) {
            var it = navItems[i]
            if (it.label.toLowerCase().indexOf(needle) >= 0 || it.kw.toLowerCase().indexOf(needle) >= 0) {
                out.push(it)
            }
        }
        return out
    }

    readonly property var rowHits: {
        if (!needle) return []
        var out = []
        for (var i = 0; i < searchableRows.length; i++) {
            var r = searchableRows[i]
            if (r.label.toLowerCase().indexOf(needle) >= 0 || r.kw.toLowerCase().indexOf(needle) >= 0) {
                out.push(r)
                if (out.length >= 20) break
            }
        }
        return out
    }

    function navLabelFor(secKey) {
        for (var i = 0; i < navItems.length; i++) {
            if (navItems[i].key === secKey) return navItems[i].label
        }
        return "设置"
    }

    function jumpToRow(secKey, rowId) {
        overlay.section = secKey
        overlay.flashKey = rowId
        bodyFlick.contentY = 0
        flashResetTimer.restart()
    }

    function maskToken(tok) {
        if (!tok) return ""
        if (tok.length <= 10) return "••••••••••••"
        return tok.slice(0, 4) + "••••••••••••••••" + tok.slice(-4)
    }

    function todayYmd() {
        var d = new Date()
        var p = function(n) { return n < 10 ? ("0" + n) : String(n) }
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
    }

    function localeLabelFor(code) {
        if (!code || code === "system") return "系统"
        var list = Backend.availableLocales || []
        for (var i = 0; i < list.length; i++) {
            if (list[i].code === code) return list[i].label
        }
        return code
    }

    function localeEnglishHint(code) {
        switch (code) {
        case "zh-CN": return "Simplified Chinese"
        case "zh-TW": return "Traditional Chinese"
        case "en":    return "English"
        case "ja":    return "Japanese"
        case "ko":    return "Korean"
        case "de":    return "German"
        case "fr":    return "French"
        case "es":    return "Spanish"
        case "ru":    return "Russian"
        default:      return code
        }
    }

    function normalizeGlow(val) {
        var v = (val || "accent").trim().toLowerCase()
        if (v === "blue" || v === "") return "accent"
        if (v === "subtle" || v === "silver") return "#8a8a86"
        return v
    }

    function keyToHotkeySpec(event) {
        var key = event.key
        if (key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt
                || key === Qt.Key_Meta || key === Qt.Key_AltGr) {
            return ""
        }
        var mods = []
        if (event.modifiers & Qt.ControlModifier) mods.push("Ctrl")
        if (event.modifiers & Qt.AltModifier) mods.push("Alt")
        if (event.modifiers & Qt.ShiftModifier) mods.push("Shift")
        if (mods.length === 0) return ""
        var mainKey = ""
        if (key === Qt.Key_QuoteLeft || key === Qt.Key_AsciiTilde) mainKey = "`"
        else if (key === Qt.Key_Space) mainKey = "Space"
        else if (key >= Qt.Key_A && key <= Qt.Key_Z) mainKey = String.fromCharCode(key)
        else if (key >= Qt.Key_0 && key <= Qt.Key_9) mainKey = String.fromCharCode(key)
        else if (key >= Qt.Key_F1 && key <= Qt.Key_F12) mainKey = "F" + (key - Qt.Key_F1 + 1)
        else if (key === Qt.Key_Tab) mainKey = "Tab"
        else return ""
        return mods.join("+") + "+" + mainKey
    }

    Timer {
        id: flashResetTimer
        interval: 1200
        onTriggered: overlay.flashKey = ""
    }

    // Backdrop click to dismiss
    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (overlay.resyncDialogOpen) {
                overlay.resyncDialogOpen = false
            } else {
                overlay.recordingHotkey = false
                overlay.closeRequested()
            }
        }
    }

    // ══════════ REUSABLE ORIGINAL-MATCHED PRIMITIVES ══════════

    component SettingHint: Item {
        id: hintRoot
        property string text: ""
        implicitWidth: Theme.dp(16)
        implicitHeight: Theme.dp(16)
        Layout.alignment: Qt.AlignVCenter
        visible: text.length > 0

        LucideIcon {
            anchors.centerIn: parent
            name: "info"
            size: Theme.dp(12)
            strokeWidth: 1.7
            color: hintMa.containsMouse ? Theme.textSecondary : Theme.textTertiary
            opacity: hintMa.containsMouse ? 1.0 : 0.55
            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
        }
        MouseArea {
            id: hintMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.WhatsThisCursor
        }
        ToolTip {
            visible: hintMa.containsMouse && hintRoot.text.length > 0
            delay: 260
            timeout: 12000
            padding: Theme.dp(8)
            contentItem: Text {
                text: hintRoot.text
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                wrapMode: Text.Wrap
                width: Math.min(implicitWidth, Theme.dp(280))
                lineHeight: 1.45
            }
            background: Rectangle {
                radius: Theme.dp(6)
                color: Theme.dark ? "#202026" : "#ffffff"
                border.width: Theme.hairline()
                border.color: Theme.borderHover
            }
        }
    }

    component TogglePill: Rectangle {
        id: pill
        property bool checked: false
        property bool enabledCtrl: true
        signal toggled(bool next)

        implicitWidth: Theme.dp(34)
        implicitHeight: Theme.dp(19)
        Layout.alignment: Qt.AlignVCenter
        radius: implicitHeight / 2
        color: checked ? Theme.blueAccent : (Theme.dark ? "#26ffffff" : "#22161620")
        border.width: Theme.hairline()
        border.color: checked ? Theme.blueAccent : Theme.border
        opacity: enabledCtrl ? 1.0 : 0.45
        Behavior on color { ColorAnimation { duration: Theme.animMs(140) } }

        Rectangle {
            width: parent.height - Theme.dp(4)
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: parent.checked ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
            color: "#ffffff"
            Behavior on x { NumberAnimation { duration: Theme.animMs(130); easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            enabled: pill.enabledCtrl
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.toggled(!pill.checked)
        }
    }

    // Standard 28dp bordered button matching `.settings-data-btn` / `.set-btn`
    component DataBtn: Rectangle {
        id: dBtn
        property string label: ""
        property string iconName: ""
        property string trailingIcon: ""
        property string hintText: ""
        property bool accent: false
        property bool danger: false
        property bool enabledBtn: true
        signal clicked()

        implicitHeight: Theme.dp(28)
        implicitWidth: btnRow.implicitWidth + Theme.dp(20)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.dp(6)
        color: danger
            ? (dMa.containsMouse ? Theme.redBg : Theme.e1)
            : (accent
                ? (dMa.containsMouse ? Theme.e3 : Theme.e2)
                : (dMa.pressed ? Theme.e3 : (dMa.containsMouse ? Theme.e2 : Theme.e1)))
        border.width: Theme.hairline()
        border.color: danger ? Theme.expiryRed : (dMa.containsMouse ? Theme.borderHover : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: Theme.dp(5)
            LucideIcon {
                visible: dBtn.iconName.length > 0
                name: dBtn.iconName
                size: Theme.dp(13)
                strokeWidth: 1.5
                color: dBtn.danger ? Theme.expiryRed : (dBtn.accent || dMa.containsMouse ? Theme.textPrimary : Theme.textSecondary)
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: dBtn.label
                color: dBtn.danger ? Theme.expiryRed : (dBtn.accent || dMa.containsMouse ? Theme.textPrimary : Theme.textSecondary)
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                font.weight: dBtn.accent ? Font.Medium : Font.Normal
                Layout.alignment: Qt.AlignVCenter
            }
            LucideIcon {
                visible: dBtn.trailingIcon.length > 0
                name: dBtn.trailingIcon
                size: Theme.dp(12)
                strokeWidth: 1.5
                color: dMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                Layout.alignment: Qt.AlignVCenter
            }
        }
        MouseArea {
            id: dMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: dBtn.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: dBtn.clicked()
        }
        ToolTip.visible: dMa.containsMouse && dBtn.hintText.length > 0
        ToolTip.delay: 400
        ToolTip.text: dBtn.hintText
    }

    // Dashed button matching `.settings-add-folder`
    component DashedBtn: Rectangle {
        id: dashBtn
        property string label: ""
        property string iconName: "folder-open"
        property bool enabledBtn: true
        property string hintText: ""
        signal clicked()

        implicitHeight: Theme.dp(28)
        implicitWidth: dashRow.implicitWidth + Theme.dp(20)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.dp(5)
        color: dashMa.containsMouse ? Theme.e1 : "transparent"
        opacity: enabledBtn ? 1.0 : 0.48

        Canvas {
            anchors.fill: parent
            property color strokeCol: dashMa.containsMouse ? Theme.borderHover : Theme.border
            onStrokeColChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = strokeCol
                ctx.lineWidth = 1
                ctx.setLineDash([4, 3])
                var r = Theme.dp(5)
                var w = width - 1
                var h = height - 1
                ctx.beginPath()
                ctx.roundedRect(0.5, 0.5, w, h, r, r)
                ctx.stroke()
            }
        }

        RowLayout {
            id: dashRow
            anchors.centerIn: parent
            spacing: Theme.dp(6)
            LucideIcon {
                name: dashBtn.iconName
                size: Theme.dp(13)
                strokeWidth: 1.5
                color: dashMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: dashBtn.label
                color: dashMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: Font.Medium
                Layout.alignment: Qt.AlignVCenter
            }
        }
        MouseArea {
            id: dashMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: dashBtn.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: dashBtn.clicked()
        }
        ToolTip.visible: dashMa.containsMouse && dashBtn.hintText.length > 0
        ToolTip.delay: 350
        ToolTip.text: dashBtn.hintText
    }

    // Segmented control matching `.seg` / `.seg-btn` (30px track, 3px inset)
    component SegControl: Rectangle {
        id: seg
        property var options: [] // [{ value, label }]
        property var currentValue: ""
        property bool fillWidth: false
        signal selected(var value)

        Layout.fillWidth: fillWidth
        Layout.alignment: Qt.AlignVCenter
        implicitHeight: Theme.dp(30)
        implicitWidth: fillWidth ? Theme.dp(200) : (segRow.implicitWidth + Theme.dp(6))
        radius: Theme.dp(6)
        color: Theme.e1
        border.width: Theme.hairline()
        border.color: Theme.border

        RowLayout {
            id: segRow
            anchors.fill: parent
            anchors.margins: Theme.dp(3)
            spacing: Theme.dp(2)

            Repeater {
                model: seg.options
                delegate: Rectangle {
                    required property var modelData
                    property bool on: String(seg.currentValue) === String(modelData.value)
                    Layout.fillWidth: seg.fillWidth
                    Layout.fillHeight: true
                    implicitWidth: seg.fillWidth ? 0 : (segLbl.implicitWidth + Theme.dp(20))
                    radius: Theme.dp(4)
                    color: on ? (Theme.dark ? "#26262e" : "#ffffff") : "transparent"
                    border.width: on ? Theme.hairline() : 0
                    border.color: on ? Theme.border : "transparent"

                    Text {
                        id: segLbl
                        anchors.centerIn: parent
                        text: modelData.label
                        color: on ? Theme.textPrimary : (segMa.containsMouse ? Theme.textSecondary : Theme.textTertiary)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: segMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.selected(modelData.value)
                    }
                }
            }
        }
    }

    // FrameGlow 5-swatch picker matching `.glow-picker` / `.glow-chip`
    component GlowPicker: Row {
        id: gp
        property string value: "accent"
        signal picked(string nextValue)
        spacing: Theme.dp(10)
        Layout.alignment: Qt.AlignVCenter

        readonly property var presets: [
            { val: "accent", label: "宝蓝（默认）", swatch: "#4c8dff", isNone: false },
            { val: "#141412", label: "墨黑", swatch: "#141412", isNone: false },
            { val: "#ffffff", label: "纸白", swatch: "#ffffff", isNone: false },
            { val: "#8a8a86", label: "中灰", swatch: "#8a8a86", isNone: false },
            { val: "none", label: "无边框", swatch: "transparent", isNone: true }
        ]

        Repeater {
            model: gp.presets
            delegate: Item {
                required property var modelData
                property bool on: overlay.normalizeGlow(gp.value) === modelData.val
                width: Theme.dp(24)
                height: Theme.dp(24)

                // Outer selection ring (2px gap + 1.5px accent ring)
                Rectangle {
                    visible: on
                    anchors.centerIn: parent
                    width: Theme.dp(24)
                    height: Theme.dp(24)
                    radius: width / 2
                    color: "transparent"
                    border.width: Math.max(1.5, Theme.dp(1.5))
                    border.color: Theme.blueAccent
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Theme.dp(18)
                    height: Theme.dp(18)
                    radius: width / 2
                    color: modelData.isNone ? "transparent" : modelData.swatch
                    border.width: Theme.hairline()
                    border.color: Theme.dark ? "#40ffffff" : "#38161620"
                    scale: chipMa.containsMouse ? 1.1 : 1.0
                    Behavior on scale { NumberAnimation { duration: Theme.animMs(110) } }

                    // Diagonal slash for "none"
                    Rectangle {
                        visible: modelData.isNone
                        anchors.centerIn: parent
                        width: Theme.dp(11)
                        height: Math.max(1.5, Theme.hairline() * 1.5)
                        radius: 1
                        rotation: -45
                        color: Theme.textSecondary
                    }
                }

                MouseArea {
                    id: chipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: gp.picked(modelData.val)
                }
                ToolTip.visible: chipMa.containsMouse
                ToolTip.delay: 250
                ToolTip.text: modelData.label
            }
        }
    }

    // Section card matching `.settings-panel .settings-section` + `.detail-heading`
    component SetSection: Rectangle {
        id: secCard
        property string heading: ""
        property string headingHint: ""
        default property alias body: secCol.data

        Layout.fillWidth: true
        implicitHeight: secOuter.implicitHeight
        radius: Theme.dp(8)
        color: Theme.dark ? "#131317" : "#fafafa"
        border.width: Theme.hairline()
        border.color: Theme.border
        clip: true

        ColumnLayout {
            id: secOuter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // Card Header
            Item {
                visible: secCard.heading.length > 0
                Layout.fillWidth: true
                implicitHeight: headRow.implicitHeight + Theme.dp(20)

                RowLayout {
                    id: headRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.dp(14)
                    anchors.rightMargin: Theme.dp(14)
                    spacing: Theme.dp(6)

                    Text {
                        text: secCard.heading
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(13)
                        font.weight: Font.DemiBold
                        Layout.alignment: Qt.AlignVCenter
                    }
                    SettingHint { text: secCard.headingHint }
                    Item { Layout.fillWidth: true }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Theme.hairline()
                    color: Theme.border
                }
            }

            ColumnLayout {
                id: secCol
                Layout.fillWidth: true
                spacing: 0
            }
        }
    }

    // Row inside SetSection with hairline top separator and search-jump flash
    component SetRow: Rectangle {
        id: sRow
        property bool first: false
        property string rowId: ""
        property real vPad: Theme.dp(11)
        property real hPad: Theme.dp(14)
        default property alias content: rowContainer.data

        Layout.fillWidth: true
        implicitHeight: rowContainer.implicitHeight + vPad * 2
        color: (rowId.length > 0 && overlay.flashKey === rowId)
            ? (Theme.dark ? "#1e4c8dff" : "#182563eb")
            : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animMs(320) } }

        Rectangle {
            visible: !sRow.first
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Theme.dp(14)
            anchors.rightMargin: Theme.dp(14)
            anchors.top: parent.top
            height: Theme.hairline()
            color: Theme.dark ? "#0effffff" : "#10161620"
        }

        ColumnLayout {
            id: rowContainer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: sRow.hPad
            anchors.rightMargin: sRow.hPad
            anchors.topMargin: sRow.vPad
            spacing: Theme.dp(8)
        }
    }

    // ══════════ MAIN SETTINGS DIALOG PANEL (900 x 760, 2-col grid) ══════════
    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.96, Theme.dp(900))
        height: Math.min(parent.height * 0.94, Theme.dp(760))
        radius: Theme.dp(10)
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
        clip: true

        // Absorb clicks inside panel
        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ────────── LEFT NAVIGATION (.set-nav, 196dp) ──────────
            Rectangle {
                Layout.preferredWidth: Theme.dp(196)
                Layout.fillHeight: true
                color: Theme.sidebarBg

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: Theme.hairline()
                    color: Theme.border
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(10)
                    anchors.rightMargin: Theme.dp(10)
                    anchors.topMargin: Theme.dp(16)
                    anchors.bottomMargin: Theme.dp(14)
                    spacing: Theme.dp(8)

                    // .set-nav-title
                    Text {
                        text: "设置"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(13)
                        font.weight: Font.DemiBold
                        Layout.leftMargin: Theme.dp(8)
                        Layout.bottomMargin: Theme.dp(2)
                    }

                    // .set-search
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.dp(4)
                        Layout.rightMargin: Theme.dp(4)
                        implicitHeight: Theme.dp(28)
                        radius: Theme.dp(6)
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: searchInput.activeFocus ? Theme.borderHover : Theme.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(6)
                            spacing: Theme.dp(6)

                            LucideIcon {
                                name: "search"
                                size: Theme.dp(12)
                                strokeWidth: 1.7
                                color: Theme.textTertiary
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "搜索设置…"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    visible: searchInput.text.length === 0
                                }
                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary
                                    selectionColor: Theme.blueBg
                                    selectedTextColor: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    clip: true
                                    onTextChanged: overlay.searchQuery = text
                                }
                            }

                            Rectangle {
                                visible: searchInput.text.length > 0
                                implicitWidth: Theme.dp(15)
                                implicitHeight: Theme.dp(15)
                                radius: implicitWidth / 2
                                color: clrMa.containsMouse ? Theme.e2 : "transparent"
                                Layout.alignment: Qt.AlignVCenter
                                LucideIcon {
                                    anchors.centerIn: parent
                                    name: "x"
                                    size: Theme.dp(10)
                                    strokeWidth: 1.8
                                    color: clrMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                                }
                                MouseArea {
                                    id: clrMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = ""
                                        overlay.searchQuery = ""
                                    }
                                }
                            }
                        }
                    }

                    // .set-nav-list
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Flickable {
                            id: navFlick
                            anchors.fill: parent
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            contentWidth: width
                            contentHeight: navListCol.implicitHeight

                            ColumnLayout {
                                id: navListCol
                                width: navFlick.width
                                spacing: Theme.dp(1)

                                Repeater {
                                    model: overlay.filteredNav
                                    delegate: Rectangle {
                                        required property var modelData
                                        property bool sel: overlay.section === modelData.key && !overlay.needle
                                        Layout.fillWidth: true
                                        implicitHeight: Theme.dp(30)
                                        radius: Theme.dp(6)
                                        color: sel ? Theme.e2 : (nMa.containsMouse ? Theme.e1 : "transparent")

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.dp(8)
                                            anchors.rightMargin: Theme.dp(8)
                                            spacing: Theme.dp(8)
                                            LucideIcon {
                                                name: modelData.icon
                                                size: Theme.dp(14)
                                                strokeWidth: 1.5
                                                color: sel ? Theme.textPrimary : Theme.textTertiary
                                                Layout.alignment: Qt.AlignVCenter
                                            }
                                            Text {
                                                text: modelData.label
                                                color: sel ? Theme.textPrimary : Theme.textSecondary
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(12)
                                                font.weight: sel ? Font.Medium : Font.Normal
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                            }
                                        }
                                        MouseArea {
                                            id: nMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                searchInput.text = ""
                                                overlay.searchQuery = ""
                                                overlay.section = modelData.key
                                                bodyFlick.contentY = 0
                                            }
                                        }
                                    }
                                }

                                // Secondary search hits (.set-nav-sub)
                                ColumnLayout {
                                    visible: overlay.needle.length > 0 && overlay.rowHits.length > 0
                                    Layout.fillWidth: true
                                    Layout.topMargin: Theme.dp(8)
                                    spacing: Theme.dp(2)

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: Theme.hairline()
                                        color: Theme.border
                                        Layout.bottomMargin: Theme.dp(6)
                                    }

                                    Text {
                                        text: "设置项"
                                        color: Theme.textTertiary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(10)
                                        font.weight: Font.DemiBold
                                        Layout.leftMargin: Theme.dp(8)
                                        Layout.bottomMargin: Theme.dp(2)
                                    }

                                    Repeater {
                                        model: overlay.rowHits
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: hitCol.implicitHeight + Theme.dp(10)
                                            radius: Theme.dp(6)
                                            color: hitMa.containsMouse ? Theme.e1 : "transparent"

                                            ColumnLayout {
                                                id: hitCol
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: Theme.dp(8)
                                                anchors.rightMargin: Theme.dp(8)
                                                spacing: 1
                                                Text {
                                                    text: overlay.navLabelFor(modelData.section)
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(10)
                                                }
                                                Text {
                                                    text: modelData.label
                                                    color: hitMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(12)
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                            MouseArea {
                                                id: hitMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: overlay.jumpToRow(modelData.section, modelData.id)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: overlay.needle.length > 0 && overlay.filteredNav.length === 0 && overlay.rowHits.length === 0
                                    text: "没有匹配的设置页"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    Layout.leftMargin: Theme.dp(8)
                                    Layout.topMargin: Theme.dp(10)
                                }
                            }
                        }
                    }
                }
            }

            // ────────── RIGHT MAIN AREA (.set-main) ──────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Header (.set-head, 48dp fixed height + hairline)
                Item {
                    Layout.fillWidth: true
                    implicitHeight: Theme.dp(48)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(18)
                        anchors.rightMargin: Theme.dp(10)
                        spacing: Theme.dp(12)

                        Text {
                            text: overlay.needle.length > 0
                                ? ("搜索：" + overlay.searchQuery.trim())
                                : overlay.navLabelFor(overlay.section)
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Rectangle {
                            implicitWidth: Theme.dp(28)
                            implicitHeight: Theme.dp(28)
                            radius: Theme.dp(4)
                            color: closeMa.containsMouse ? Theme.e2 : "transparent"
                            Layout.alignment: Qt.AlignVCenter
                            LucideIcon {
                                anchors.centerIn: parent
                                name: "x"
                                size: Theme.dp(15)
                                strokeWidth: 1.5
                                color: closeMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                            }
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    overlay.recordingHotkey = false
                                    overlay.closeRequested()
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Theme.hairline()
                        color: Theme.border
                    }
                }

                // Scrollable Body (.set-body) with clean flush-right 4dp ScrollBar
                Item {
                    id: bodyWrap
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Flickable {
                        id: bodyFlick
                        anchors.fill: parent
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: width
                        contentHeight: bodyCol.implicitHeight + Theme.dp(38)

                        ColumnLayout {
                            id: bodyCol
                            x: Theme.dp(18)
                            y: Theme.dp(16)
                            width: Math.max(Theme.dp(240), bodyFlick.width - Theme.dp(36))
                            spacing: Theme.dp(14)

                            // ══════════════════════════════════════════════════
                            // SECTION 1: 通用 (general)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "general"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                // Card: 语言
                                SetSection {
                                    heading: "语言"

                                    SetRow {
                                        first: true
                                        rowId: "language"

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(12)

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(6)
                                                LucideIcon { name: "languages"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "语言"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "“系统”会跟随你的桌面语言" }
                                                Item { Layout.fillWidth: true }
                                            }

                                            // LanguageSelect dropdown trigger
                                            Rectangle {
                                                id: langTrigger
                                                implicitHeight: Theme.dp(28)
                                                implicitWidth: Math.max(Theme.dp(146), langTrigRow.implicitWidth + Theme.dp(20))
                                                Layout.alignment: Qt.AlignVCenter
                                                radius: Theme.dp(6)
                                                color: langPopup.visible || langMa.containsMouse ? Theme.e2 : Theme.e1
                                                border.width: Theme.hairline()
                                                border.color: langPopup.visible || langMa.containsMouse ? Theme.borderHover : Theme.border

                                                RowLayout {
                                                    id: langTrigRow
                                                    anchors.fill: parent
                                                    anchors.leftMargin: Theme.dp(10)
                                                    anchors.rightMargin: Theme.dp(8)
                                                    spacing: Theme.dp(6)

                                                    Text {
                                                        text: overlay.localeLabelFor(Backend.locale)
                                                        color: Theme.textPrimary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(11)
                                                        font.weight: Font.Medium
                                                        Layout.fillWidth: true
                                                        Layout.alignment: Qt.AlignVCenter
                                                    }
                                                    LucideIcon {
                                                        name: "chevron-down"
                                                        size: Theme.dp(13)
                                                        strokeWidth: 1.5
                                                        color: Theme.textTertiary
                                                        rotation: langPopup.visible ? 180 : 0
                                                        Layout.alignment: Qt.AlignVCenter
                                                        Behavior on rotation { NumberAnimation { duration: Theme.animMs(130) } }
                                                    }
                                                }

                                                MouseArea {
                                                    id: langMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: langPopup.visible ? langPopup.close() : langPopup.open()
                                                }

                                                Popup {
                                                    id: langPopup
                                                    x: langTrigger.width - width
                                                    y: langTrigger.height + Theme.dp(6)
                                                    width: Math.max(langTrigger.width, Theme.dp(236))
                                                    padding: Theme.dp(5)
                                                    modal: false
                                                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                                                    background: Rectangle {
                                                        radius: Theme.dp(8)
                                                        color: Theme.dark ? "#1b1b20" : "#ffffff"
                                                        border.width: Theme.hairline()
                                                        border.color: Theme.borderHover
                                                    }
                                                    contentItem: ColumnLayout {
                                                        spacing: Theme.dp(2)
                                                        Repeater {
                                                            model: Backend.availableLocales
                                                            delegate: Rectangle {
                                                                required property var modelData
                                                                property bool isCur: Backend.locale === modelData.code
                                                                Layout.fillWidth: true
                                                                implicitHeight: Theme.dp(30)
                                                                radius: Theme.dp(5)
                                                                color: isCur ? Theme.e2 : (loMa.containsMouse ? Theme.e1 : "transparent")

                                                                RowLayout {
                                                                    anchors.fill: parent
                                                                    anchors.leftMargin: Theme.dp(9)
                                                                    anchors.rightMargin: Theme.dp(9)
                                                                    spacing: Theme.dp(6)
                                                                    Text {
                                                                        text: modelData.label
                                                                        color: isCur ? Theme.textPrimary : Theme.textSecondary
                                                                        font.family: Theme.fontUi
                                                                        font.pixelSize: Theme.fs(12)
                                                                        font.weight: isCur ? Font.Medium : Font.Normal
                                                                        Layout.alignment: Qt.AlignVCenter
                                                                    }
                                                                    Text {
                                                                        text: overlay.localeEnglishHint(modelData.code)
                                                                        color: Theme.textTertiary
                                                                        font.family: Theme.fontUi
                                                                        font.pixelSize: Theme.fs(10)
                                                                        Layout.fillWidth: true
                                                                        elide: Text.ElideRight
                                                                        Layout.alignment: Qt.AlignVCenter
                                                                    }
                                                                    LucideIcon {
                                                                        visible: isCur
                                                                        name: "check"
                                                                        size: Theme.dp(13)
                                                                        strokeWidth: 2.2
                                                                        color: Theme.blueAccent
                                                                        Layout.alignment: Qt.AlignVCenter
                                                                    }
                                                                }
                                                                MouseArea {
                                                                    id: loMa
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: {
                                                                        Backend.locale = modelData.code
                                                                        langPopup.close()
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // .settings-translate block
                                    SetRow {
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(5)
                                                Text {
                                                    text: "没有你的语言？"
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: Font.Medium
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                SettingHint { text: "你可以提一个小的 Pull Request 自己加上——或者直接告诉我，我来加。" }
                                                Item { Layout.fillWidth: true }
                                            }

                                            DataBtn {
                                                label: "翻译指南"
                                                iconName: "book-open"
                                                trailingIcon: "arrow-up-right"
                                                onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager/blob/main/docs/TRANSLATING.md")
                                            }
                                            DataBtn {
                                                label: "申请添加语言"
                                                iconName: "message-square-plus"
                                                trailingIcon: "arrow-up-right"
                                                onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager/issues/new")
                                            }
                                        }
                                    }
                                }

                                // Card: 系统
                                SetSection {
                                    heading: "系统"

                                    SetRow {
                                        first: true
                                        rowId: "closeToTray"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "关闭到托盘"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "关闭窗口后 FontManager 继续在托盘中运行。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.closeToTray; onToggled: function(n) { Backend.closeToTray = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "autostart"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "power"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "开机自动启动"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "登录时启动 FontManager。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.autostart; onToggled: function(n) { Backend.autostart = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "startMinimized"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "minimize-2"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "启动时最小化"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "在托盘中启动，不打开窗口。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.startMinimized; onToggled: function(n) { Backend.startMinimized = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "restoreOnLaunch"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "启动时恢复上次启用的字体"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "打开 FontManager 时，自动启用上次关闭时处于启用状态的字体" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.restoreOnLaunch; onToggled: function(n) { Backend.restoreOnLaunch = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "quickbarHotkey"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)

                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "keyboard"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "速览快捷键"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "系统级快捷键，别的软件在前台也能用；点一下可以重新录制" }
                                                Item { Layout.fillWidth: true }
                                            }

                                            RowLayout {
                                                spacing: Theme.dp(8)
                                                Layout.alignment: Qt.AlignVCenter

                                                // .hotkey-field
                                                Rectangle {
                                                    id: hotkeyField
                                                    implicitWidth: Math.max(Theme.dp(132), hkTxt.implicitWidth + Theme.dp(24))
                                                    implicitHeight: Theme.dp(30)
                                                    radius: Theme.dp(6)
                                                    color: overlay.recordingHotkey ? Theme.e2 : Theme.e1
                                                    border.width: Theme.hairline()
                                                    border.color: overlay.recordingHotkey ? Theme.blueAccent : (hkMa.containsMouse ? Theme.borderHover : Theme.border)
                                                    focus: overlay.recordingHotkey

                                                    Keys.onPressed: function(event) {
                                                        if (!overlay.recordingHotkey) return
                                                        event.accepted = true
                                                        if (event.key === Qt.Key_Escape) {
                                                            overlay.recordingHotkey = false
                                                            return
                                                        }
                                                        var spec = overlay.keyToHotkeySpec(event)
                                                        if (spec.length > 0) {
                                                            overlay.recordingHotkey = false
                                                            Backend.quickbarHotkey = spec
                                                        }
                                                    }

                                                    Text {
                                                        id: hkTxt
                                                        anchors.centerIn: parent
                                                        text: overlay.recordingHotkey
                                                            ? "请按下新的组合键…（Esc 取消）"
                                                            : Backend.quickbarHotkey
                                                        color: overlay.recordingHotkey || hkMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(11)
                                                    }
                                                    MouseArea {
                                                        id: hkMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            overlay.recordingHotkey = !overlay.recordingHotkey
                                                            if (overlay.recordingHotkey) hotkeyField.forceActiveFocus()
                                                        }
                                                    }
                                                }

                                                // .hotkey-reset
                                                Text {
                                                    visible: Backend.quickbarHotkey !== "Alt+`" && !overlay.recordingHotkey
                                                    text: "恢复默认"
                                                    color: rstMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    font.underline: true
                                                    Layout.alignment: Qt.AlignVCenter
                                                    MouseArea {
                                                        id: rstMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Backend.quickbarHotkey = "Alt+`"
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    SetRow {
                                        rowId: "quickbarHotkeyOpens"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "在完整界面按快捷键唤出速览"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "关闭后，在完整界面按快捷键不再跳转到速览，只在速览内响应展开 / 收起" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.quickbarHotkeyOpens; onToggled: function(n) { Backend.quickbarHotkeyOpens = n } }
                                        }
                                    }
                                }
                            }

                            // ══════════════════════════════════════════════════
                            // SECTION 2: 字体库 (library)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "library"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                // Card: 字体库
                                SetSection {
                                    heading: "字体库"

                                    SetRow {
                                        first: true
                                        rowId: "watch"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "folder-sync"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "监视新字体"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "被扫描的文件夹里新增或删掉字体文件时，自动重新扫描；关掉后要手动重新扫描才看得到变化。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.watchEnabled; onToggled: function(n) { Backend.watchEnabled = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "autoActivate"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "启用导入的字体"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "新导入的字体会立刻启用。超过 64 个的批量导入不自动启用——一次注册几千个字体要很久，界面会像卡住。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.autoActivateImports; onToggled: function(n) { Backend.autoActivateImports = n } }
                                        }
                                    }

                                    SetRow {
                                        rowId: "watchedFolders"
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: Theme.dp(6)
                                            Text { text: "监视的文件夹"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                            SettingHint { text: "这些文件夹里的字体会被扫描进来，但文件留在原地，不复制也不移动；原文件删掉后，这里也就看不到了。" }
                                            Item { Layout.fillWidth: true }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(6)

                                            Repeater {
                                                model: Backend.extraDirs
                                                delegate: Rectangle {
                                                    Layout.fillWidth: true
                                                    implicitHeight: Theme.dp(32)
                                                    radius: Theme.dp(5)
                                                    color: Theme.e1
                                                    border.width: Theme.hairline()
                                                    border.color: Theme.border

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: Theme.dp(10)
                                                        anchors.rightMargin: Theme.dp(8)
                                                        spacing: Theme.dp(8)
                                                        LucideIcon { name: "folder-open"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                                        Text {
                                                            text: modelData
                                                            color: Theme.textSecondary
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: Theme.fs(11)
                                                            elide: Text.ElideMiddle
                                                            Layout.fillWidth: true
                                                            Layout.alignment: Qt.AlignVCenter
                                                        }
                                                        Rectangle {
                                                            implicitWidth: Theme.dp(22)
                                                            implicitHeight: Theme.dp(22)
                                                            radius: Theme.dp(4)
                                                            color: rmExMa.containsMouse ? Theme.redBg : "transparent"
                                                            Layout.alignment: Qt.AlignVCenter
                                                            LucideIcon {
                                                                anchors.centerIn: parent
                                                                name: "x"
                                                                size: Theme.dp(12)
                                                                strokeWidth: 1.5
                                                                color: rmExMa.containsMouse ? Theme.expiryRed : Theme.textTertiary
                                                            }
                                                            MouseArea {
                                                                id: rmExMa
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: Backend.removeExtraDir(modelData)
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            DashedBtn {
                                                Layout.fillWidth: true
                                                label: "添加文件夹…"
                                                enabledBtn: !Backend.scanning
                                                onClicked: {
                                                    var d = WinHelper.pickDirectory(overlay.hostWindow, "添加要扫描的文件夹")
                                                    if (d) Backend.addExtraDir(d)
                                                }
                                            }

                                            Text {
                                                visible: Backend.scanning
                                                text: "正在索引字体…"
                                                color: Theme.textTertiary
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(11)
                                            }
                                        }
                                    }
                                }

                                // Card: 字体库文件夹
                                SetSection {
                                    heading: "字体库文件夹"

                                    SetRow {
                                        id: libFolderRow
                                        first: true
                                        rowId: "libraryFolder"
                                        property bool customActive: Backend.libraryDirEnabled && Backend.libraryDirs.length > 0

                                        RowLayout {
                                            Layout.fillWidth: true; spacing: Theme.dp(6)
                                            LucideIcon { name: "folder-open"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                            Text { text: "字体库文件夹"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                            SettingHint { text: "复制进字库的字体存放在这个文件夹；「监视的文件夹」里的字体只被扫描，不会被复制到这里。" }
                                            Item { Layout.fillWidth: true }
                                        }

                                        // Default Library Row
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: Theme.dp(34)
                                            radius: Theme.dp(5)
                                            color: Theme.e1
                                            border.width: Theme.hairline()
                                            border.color: Theme.border
                                            opacity: libFolderRow.customActive ? 0.45 : 1.0

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.dp(10)
                                                anchors.rightMargin: Theme.dp(10)
                                                spacing: Theme.dp(8)
                                                Text {
                                                    text: "默认"
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                LucideIcon {
                                                    name: "folder-open"
                                                    size: Theme.dp(13)
                                                    strokeWidth: 1.5
                                                    color: defDirMa.containsMouse ? Theme.blueAccent : Theme.textTertiary
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                Text {
                                                    text: Backend.defaultLibraryDir
                                                    color: defDirMa.containsMouse ? Theme.blueAccent : Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                            }
                                            MouseArea {
                                                id: defDirMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: WinHelper.openPathInExplorer(Backend.defaultLibraryDir)
                                            }
                                            ToolTip.visible: defDirMa.containsMouse
                                            ToolTip.delay: 350
                                            ToolTip.text: Backend.defaultLibraryDir
                                        }

                                        // Custom Library Toggle + Add Button Row
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: Theme.dp(46)
                                            radius: Theme.dp(8)
                                            color: Theme.e1
                                            border.width: Theme.hairline()
                                            border.color: Theme.border
                                            opacity: Backend.libraryDirEnabled ? 1.0 : 0.65

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.dp(12)
                                                anchors.rightMargin: Theme.dp(12)
                                                spacing: Theme.dp(8)

                                                TogglePill {
                                                    checked: Backend.libraryDirEnabled
                                                    onToggled: function(n) { Backend.libraryDirEnabled = n }
                                                }
                                                Text {
                                                    text: "使用自定义文件夹"
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.Medium
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                SettingHint { text: "开启后使用下方选定的字体库地址，最多可保存 3 个并在之间快速切换。" }
                                                Item { Layout.fillWidth: true }

                                                DashedBtn {
                                                    label: "添加文件夹..."
                                                    enabledBtn: Backend.libraryDirs.length < 3
                                                    hintText: Backend.libraryDirs.length >= 3 ? "最多保存 3 个字体库地址" : ""
                                                    onClicked: {
                                                        var dir = WinHelper.pickDirectory(overlay.hostWindow, "选择字体库文件夹")
                                                        if (dir) Backend.addLibraryDir(dir)
                                                    }
                                                }
                                            }
                                        }

                                        // Saved Custom Library Directories List (max 3)
                                        ColumnLayout {
                                            visible: Backend.libraryDirs.length > 0
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(6)

                                            Repeater {
                                                model: Backend.libraryDirs
                                                delegate: Rectangle {
                                                    property bool isCurrent: Backend.libraryDirEnabled && Backend.libraryDir === modelData
                                                    Layout.fillWidth: true
                                                    implicitHeight: Theme.dp(36)
                                                    radius: Theme.dp(5)
                                                    color: isCurrent ? Theme.blueBg : Theme.e1
                                                    border.width: Theme.hairline()
                                                    border.color: isCurrent ? Theme.blueAccent : Theme.border
                                                    opacity: Backend.libraryDirEnabled ? 1.0 : 0.45

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: Theme.dp(10)
                                                        anchors.rightMargin: Theme.dp(8)
                                                        spacing: Theme.dp(6)

                                                        // Clickable path to change directory (matches original changeLibraryDir)
                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true
                                                            RowLayout {
                                                                anchors.fill: parent
                                                                spacing: Theme.dp(7)
                                                                LucideIcon {
                                                                    name: "folder-open"
                                                                    size: Theme.dp(13)
                                                                    strokeWidth: 1.5
                                                                    color: pathChMa.containsMouse ? Theme.blueAccent : Theme.textTertiary
                                                                    Layout.alignment: Qt.AlignVCenter
                                                                }
                                                                Text {
                                                                    text: modelData
                                                                    color: pathChMa.containsMouse ? Theme.blueAccent : Theme.textSecondary
                                                                    font.family: Theme.fontUi
                                                                    font.pixelSize: Theme.fs(11)
                                                                    elide: Text.ElideMiddle
                                                                    Layout.fillWidth: true
                                                                    Layout.alignment: Qt.AlignVCenter
                                                                }
                                                            }
                                                            MouseArea {
                                                                id: pathChMa
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    var picked = WinHelper.pickDirectory(overlay.hostWindow, "选择新的字体库文件夹")
                                                                    if (picked && picked !== modelData) {
                                                                        Backend.changeLibraryDir(modelData, picked)
                                                                    }
                                                                }
                                                            }
                                                            ToolTip.visible: pathChMa.containsMouse
                                                            ToolTip.delay: 350
                                                            ToolTip.text: "点击更换这个字体库的地址"
                                                        }

                                                        // Current badge OR Switch button
                                                        Rectangle {
                                                            visible: isCurrent
                                                            implicitHeight: Theme.dp(20)
                                                            implicitWidth: curBadgeTxt.implicitWidth + Theme.dp(14)
                                                            radius: implicitHeight / 2
                                                            color: "transparent"
                                                            border.width: Theme.hairline()
                                                            border.color: Theme.blueAccent
                                                            Layout.alignment: Qt.AlignVCenter
                                                            Text {
                                                                id: curBadgeTxt
                                                                anchors.centerIn: parent
                                                                text: "当前"
                                                                color: Theme.blueAccent
                                                                font.family: Theme.fontUi
                                                                font.pixelSize: Theme.fs(10)
                                                            }
                                                        }

                                                        DataBtn {
                                                            visible: !isCurrent
                                                            label: "切换"
                                                            hintText: "点击切换到该字体库"
                                                            onClicked: Backend.switchLibraryDir(modelData)
                                                        }

                                                        // Reveal folder icon
                                                        Rectangle {
                                                            implicitWidth: Theme.dp(24)
                                                            implicitHeight: Theme.dp(24)
                                                            radius: Theme.dp(4)
                                                            color: openLibMa.containsMouse ? Theme.e2 : "transparent"
                                                            Layout.alignment: Qt.AlignVCenter
                                                            LucideIcon {
                                                                anchors.centerIn: parent
                                                                name: "folder-open"
                                                                size: Theme.dp(13)
                                                                strokeWidth: 1.5
                                                                color: openLibMa.containsMouse ? Theme.blueAccent : Theme.textTertiary
                                                            }
                                                            MouseArea {
                                                                id: openLibMa
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: WinHelper.openPathInExplorer(modelData)
                                                            }
                                                            ToolTip.visible: openLibMa.containsMouse
                                                            ToolTip.delay: 350
                                                            ToolTip.text: "打开这个文件夹"
                                                        }

                                                        // Remove icon
                                                        Rectangle {
                                                            implicitWidth: Theme.dp(24)
                                                            implicitHeight: Theme.dp(24)
                                                            radius: Theme.dp(4)
                                                            color: rmLibMa.containsMouse ? Theme.redBg : "transparent"
                                                            Layout.alignment: Qt.AlignVCenter
                                                            LucideIcon {
                                                                anchors.centerIn: parent
                                                                name: "x"
                                                                size: Theme.dp(12)
                                                                strokeWidth: 1.5
                                                                color: rmLibMa.containsMouse ? Theme.expiryRed : Theme.textTertiary
                                                            }
                                                            MouseArea {
                                                                id: rmLibMa
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: Backend.removeLibraryDir(modelData)
                                                            }
                                                            ToolTip.visible: rmLibMa.containsMouse
                                                            ToolTip.delay: 350
                                                            ToolTip.text: "从列表移除（不删除文件）"
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ══════════════════════════════════════════════════
                            // SECTION 3: 插件与集成 (integrations)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "integrations"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                // Card: 本地 API
                                SetSection {
                                    heading: "本地 API"
                                    headingHint: "给脚本、其他程序或 AI 智能体开一扇门：只监听本机 127.0.0.1，默认关闭。"

                                    SetRow {
                                        first: true
                                        rowId: "api"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)
                                            TogglePill { checked: Backend.apiEnabled; onToggled: function(n) { Backend.apiEnabled = n } }
                                            Text { text: "开启本地 API"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                            Text {
                                                text: Backend.apiRunning ? "127.0.0.1" : "未开启：外部程序连不进来"
                                                color: Backend.apiRunning ? Theme.textSecondary : Theme.textTertiary
                                                opacity: Backend.apiRunning ? 1.0 : 0.65
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(11)
                                                Layout.alignment: Qt.AlignVCenter
                                            }
                                        }
                                        Text {
                                            visible: Backend.apiRunning && Backend.apiRequestedPort > 0 && Backend.apiPort !== Backend.apiRequestedPort
                                            text: Backend.apiRequestedPort + " 被占用，已改用随机端口 (" + Backend.apiPort + ")"
                                            color: Theme.starAmber
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(11)
                                        }
                                    }

                                    SetRow {
                                        rowId: "apiPort"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(12)
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(2)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    LucideIcon { name: "plug"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                    Text { text: "端口"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                }
                                                Text {
                                                    text: "留空则自动挑一个空闲端口；改完立即生效"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                }
                                            }

                                            Rectangle {
                                                implicitWidth: Theme.dp(92)
                                                implicitHeight: Theme.dp(28)
                                                Layout.alignment: Qt.AlignVCenter
                                                radius: Theme.dp(6)
                                                color: Theme.e1
                                                border.width: Theme.hairline()
                                                border.color: portInput.activeFocus ? Theme.blueAccent : Theme.border

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "自动"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    visible: portInput.text.length === 0
                                                }
                                                TextInput {
                                                    id: portInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: Theme.dp(8)
                                                    anchors.rightMargin: Theme.dp(8)
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    horizontalAlignment: TextInput.AlignHCenter
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    validator: IntValidator { bottom: 0; top: 65535 }
                                                    text: (Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort) > 0
                                                        ? String(Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort)
                                                        : ""
                                                    function commitPort() {
                                                        var raw = text.trim()
                                                        var want = raw === "" ? 0 : parseInt(raw)
                                                        var cur = Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort
                                                        if (want === cur) return
                                                        Backend.setApiPort(want)
                                                    }
                                                    onAccepted: commitPort()
                                                    onActiveFocusChanged: { if (!activeFocus) commitPort() }
                                                }
                                            }
                                        }
                                    }

                                    // Token row (visible when apiEnabled && token)
                                    SetRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0
                                        rowId: "apiToken"
                                        RowLayout {
                                            spacing: Theme.dp(6)
                                            LucideIcon { name: "key-round"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                            Text { text: "访问令牌"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: Theme.dp(40)
                                            radius: Theme.dp(8)
                                            color: Theme.e1
                                            border.width: Theme.hairline()
                                            border.color: Theme.border

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.dp(12)
                                                anchors.rightMargin: Theme.dp(8)
                                                spacing: Theme.dp(6)

                                                Text {
                                                    text: overlay.tokenVisible ? Backend.apiToken : overlay.maskToken(Backend.apiToken)
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                DataBtn { label: overlay.tokenVisible ? "隐藏" : "显示"; onClicked: overlay.tokenVisible = !overlay.tokenVisible }
                                                DataBtn { label: "复制"; onClicked: Backend.copyText(Backend.apiToken, "已复制访问令牌") }
                                                DataBtn { label: "重置令牌"; onClicked: Backend.resetApiToken() }
                                            }
                                        }
                                    }

                                    // Dangerous switch row
                                    SetRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0
                                        rowId: "apiDangerous"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(8)
                                            TogglePill { checked: Backend.apiDangerous; onToggled: function(n) { Backend.apiDangerous = n } }
                                            Text { text: "允许危险操作"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                            SettingHint { text: "启用 / 停用 / 重扫、导入字体包、应用快照这类会改字体库或系统字体状态的操作，默认一律拒绝。打开后还要在下面单独勾选「谁能做」。" }
                                            Item { Layout.fillWidth: true }
                                        }
                                    }

                                    // Dangerous allowlist
                                    SetRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0 && Backend.apiDangerous
                                        Text {
                                            text: "允许谁做重大操作"
                                            color: Theme.textPrimary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(13)
                                            font.weight: Font.Medium
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(6)

                                            Repeater {
                                                model: {
                                                    var list = [
                                                        { id: "api", name: "本地 API（脚本）" },
                                                        { id: "mcp", name: "MCP" }
                                                    ]
                                                    var allow = Backend.apiDangerousAllow || []
                                                    for (var i = 0; i < allow.length; i++) {
                                                        var low = String(allow[i]).trim().toLowerCase()
                                                        if (low.indexOf("api:") === 0 || low.indexOf("mcp:") === 0) {
                                                            list.push({ id: low, name: low })
                                                        }
                                                    }
                                                    return list
                                                }
                                                delegate: RowLayout {
                                                    required property var modelData
                                                    property bool allowed: {
                                                        var arr = Backend.apiDangerousAllow || []
                                                        var target = modelData.id.toLowerCase()
                                                        for (var j = 0; j < arr.length; j++) {
                                                            if (String(arr[j]).toLowerCase() === target) return true
                                                        }
                                                        return false
                                                    }
                                                    Layout.fillWidth: true
                                                    spacing: Theme.dp(8)

                                                    Rectangle {
                                                        implicitWidth: Theme.dp(15)
                                                        implicitHeight: Theme.dp(15)
                                                        radius: Theme.dp(3)
                                                        color: allowed ? Theme.blueAccent : "transparent"
                                                        border.width: Theme.hairline()
                                                        border.color: allowed ? Theme.blueAccent : Theme.borderHover
                                                        Layout.alignment: Qt.AlignVCenter
                                                        LucideIcon {
                                                            visible: allowed
                                                            anchors.centerIn: parent
                                                            name: "check"
                                                            size: Theme.dp(11)
                                                            strokeWidth: 2.5
                                                            color: "#ffffff"
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Backend.setApiDangerousAllow(modelData.id, !allowed)
                                                        }
                                                    }
                                                    Text {
                                                        text: modelData.name
                                                        color: Theme.textPrimary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(12)
                                                        Layout.alignment: Qt.AlignVCenter
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Backend.setApiDangerousAllow(modelData.id, !allowed)
                                                        }
                                                    }
                                                    Text {
                                                        text: modelData.id
                                                        color: Theme.textTertiary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(10)
                                                        Layout.alignment: Qt.AlignVCenter
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(8)
                                            Rectangle {
                                                Layout.fillWidth: true
                                                implicitHeight: Theme.dp(28)
                                                radius: Theme.dp(6)
                                                color: Theme.e1
                                                border.width: Theme.hairline()
                                                border.color: allowIn.activeFocus ? Theme.blueAccent : Theme.border
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: Theme.dp(9)
                                                    text: "mcp:claude"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    visible: allowIn.text.length === 0
                                                }
                                                TextInput {
                                                    id: allowIn
                                                    anchors.fill: parent
                                                    anchors.leftMargin: Theme.dp(9)
                                                    anchors.rightMargin: Theme.dp(9)
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    onAccepted: addClientBtn.clicked()
                                                }
                                            }
                                            DataBtn {
                                                id: addClientBtn
                                                label: "添加"
                                                onClicked: {
                                                    var cid = allowIn.text.trim().toLowerCase()
                                                    if (!/^[a-z0-9._-]+:[a-z0-9._-]+$/.test(cid)) return
                                                    Backend.setApiDangerousAllow(cid, true)
                                                    allowIn.text = ""
                                                }
                                            }
                                        }

                                        Text {
                                            text: "勾 api / mcp = 这一类全部允许（含带名字的）；想只放行某一个，就按 mcp:名字 单独添加。"
                                            color: Theme.textTertiary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(10)
                                            wrapMode: Text.Wrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                }

                                // Card: 插件
                                SetSection {
                                    heading: "插件"
                                    headingHint: "插件是独立程序，崩了不影响本软件；通信只走本地 API 与标准输入输出。"

                                    SetRow {
                                        first: true
                                        rowId: "plugins"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(6)
                                            LucideIcon { name: "info"; size: Theme.dp(12); strokeWidth: 1.5; color: Theme.textTertiary; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(2) }
                                            Text {
                                                text: "插件以你的用户权限在独立进程中运行，可以读写你有权访问的所有文件。请只安装你信任的插件。"
                                                color: Theme.textTertiary
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(11)
                                                wrapMode: Text.Wrap
                                                Layout.fillWidth: true
                                            }
                                        }

                                        // Plugin head box
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: plugHeadRow.implicitHeight + Theme.dp(16)
                                            radius: Theme.dp(8)
                                            color: Theme.e1
                                            border.width: Theme.hairline()
                                            border.color: Theme.border

                                            RowLayout {
                                                id: plugHeadRow
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: Theme.dp(12)
                                                anchors.rightMargin: Theme.dp(10)
                                                spacing: Theme.dp(8)

                                                Text {
                                                    text: Backend.installedPlugins.length === 0
                                                        ? "还没有插件。点右侧按钮打开插件目录，把插件文件夹放进去即可。"
                                                        : ("已安装 " + Backend.installedPlugins.length + " 个插件")
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                    wrapMode: Text.Wrap
                                                    Layout.fillWidth: true
                                                    Layout.alignment: Qt.AlignVCenter
                                                }
                                                DashedBtn {
                                                    label: "重新扫描"
                                                    iconName: "refresh-cw"
                                                    onClicked: Backend.refreshPlugins()
                                                }
                                                DashedBtn {
                                                    label: "打开插件目录"
                                                    iconName: "folder-open"
                                                    onClicked: WinHelper.openPathInExplorer(Backend.pluginsDir)
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: Backend.installedPlugins
                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: plugItemRow.implicitHeight + Theme.dp(16)
                                                radius: Theme.dp(7)
                                                color: Theme.e1
                                                border.width: Theme.hairline()
                                                border.color: Theme.border
                                                RowLayout {
                                                    id: plugItemRow
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.leftMargin: Theme.dp(12)
                                                    anchors.rightMargin: Theme.dp(10)
                                                    spacing: Theme.dp(8)
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: Theme.dp(2)
                                                        RowLayout {
                                                            spacing: Theme.dp(6)
                                                            Text { text: modelData.name || modelData.id; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium }
                                                            Text { text: "v" + (modelData.version || "0.0.0"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                                        }
                                                        Text {
                                                            visible: !!(modelData.description && modelData.description.length > 0)
                                                            text: modelData.description || ""
                                                            color: Theme.textTertiary
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: Theme.fs(10)
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }
                                                    }
                                                    Rectangle {
                                                        implicitWidth: Theme.dp(24); implicitHeight: Theme.dp(24); radius: Theme.dp(4)
                                                        color: pDirMa.containsMouse ? Theme.e2 : "transparent"
                                                        LucideIcon { anchors.centerIn: parent; name: "folder-open"; size: Theme.dp(13); color: pDirMa.containsMouse ? Theme.blueAccent : Theme.textTertiary }
                                                        MouseArea { id: pDirMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: WinHelper.openPathInExplorer(modelData.dir) }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Plugin Center block (aligned to .settings-plugins-more)
                                    SetRow {
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(2)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    LucideIcon { name: "puzzle"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                    Text { text: "插件中心"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                    SettingHint { text: "Qt 原生轻量版不含 WebView2，因此不内嵌网页版插件中心；你仍可从 GitHub 下载社区插件并放入插件目录或通过本地 HTTP API 接入。" }
                                                }
                                                Text {
                                                    text: "github.com/706972745/Manager-Workshop"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(10)
                                                }
                                            }
                                            DataBtn {
                                                label: "访问社区仓库"
                                                iconName: "puzzle"
                                                trailingIcon: "arrow-up-right"
                                                onClicked: WinHelper.openExternalUrl("https://github.com/706972745/Manager-Workshop")
                                            }
                                        }
                                    }
                                }

                                // Card: Affinity by Canva 自动启用
                                SetSection {
                                    heading: "Affinity by Canva 自动启用"
                                    headingHint: "需要 Affinity 3.2+，并在“设置 > Model Context Protocol”中启用（之后请重启）。"

                                    SetRow {
                                        first: true
                                        rowId: "affinity"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(2)
                                                Text { text: "连接"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                                                Text {
                                                    text: !Backend.affinityEnabled
                                                        ? "已停用"
                                                        : (Backend.affinityStatus && Backend.affinityStatus.reachable
                                                            ? ("在线" + (Backend.affinityStatus.version ? (" · " + Backend.affinityStatus.version) : "") + " · " + (Backend.affinityStatus.docCount || 0) + " 个打开的文档")
                                                            : ((Backend.affinityStatus && Backend.affinityStatus.error) ? ("离线 · " + Backend.affinityStatus.error) : "离线"))
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                }
                                            }
                                            Rectangle {
                                                implicitWidth: Theme.dp(9)
                                                implicitHeight: Theme.dp(9)
                                                radius: implicitWidth / 2
                                                Layout.alignment: Qt.AlignVCenter
                                                color: !Backend.affinityEnabled
                                                    ? Theme.expiryRed
                                                    : ((Backend.affinityStatus && Backend.affinityStatus.reachable) ? Theme.activeGreen : Theme.expiryRed)
                                            }
                                        }
                                    }

                                    SetRow {
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "启用"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "为打开的文档自动启用字体" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.affinityEnabled; onToggled: function(n) { Backend.affinityEnabled = n } }
                                        }
                                    }

                                    SetRow {
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "退出时停用"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "Affinity 关闭时关闭会话字体" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.affinityDeactivateOnQuit; onToggled: function(n) { Backend.affinityDeactivateOnQuit = n } }
                                        }
                                    }
                                }

                                // Card: 在线字体浏览器
                                SetSection {
                                    heading: "在线字体浏览器"
                                    headingHint: "在你打开“在线”栏目之前不会发送任何内容。你的字体库永远不会被上传。字体来自 google/fonts 仓库，并附带许可证文本。\n仅在你搜索或下载时连接 api.fontsource.org 和 raw.githubusercontent.com"

                                    SetRow {
                                        first: true
                                        rowId: "online"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "cloud"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "浏览并下载免费字体"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "搜索开放许可字体目录，并将字体添加到你的字体库" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.onlineFontsEnabled; onToggled: function(n) { Backend.onlineFontsEnabled = n } }
                                        }
                                    }
                                }
                            }

                            // ══════════════════════════════════════════════════
                            // SECTION 4: 库数据 (data)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "data"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                SetSection {
                                    heading: "库数据"

                                    // Row 1: 标签、分组、备注与版权 + 同时导出字体文件 checkbox
                                    SetRow {
                                        first: true
                                        rowId: "curation"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(12)

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(7)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    LucideIcon { name: "database-backup"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                    Text { text: "标签、分组、备注与版权"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                    SettingHint { text: "导出内容：标签（含颜色、标签分组、标签到期日）、字体分组（含单字重成员）、收藏与评分、备注、手动版权与到期日期。只含当前字体库里的字体，机器上其它字体库与监视文件夹的数据不会混进来；快照不在这里，它单独导入导出" }
                                                }

                                                RowLayout {
                                                    spacing: Theme.dp(7)
                                                    Rectangle {
                                                        implicitWidth: Theme.dp(14)
                                                        implicitHeight: Theme.dp(14)
                                                        radius: Theme.dp(3)
                                                        color: Backend.exportFonts ? Theme.blueAccent : "transparent"
                                                        border.width: Theme.hairline()
                                                        border.color: Backend.exportFonts ? Theme.blueAccent : Theme.borderHover
                                                        Layout.alignment: Qt.AlignVCenter
                                                        LucideIcon {
                                                            visible: Backend.exportFonts
                                                            anchors.centerIn: parent
                                                            name: "check"
                                                            size: Theme.dp(10)
                                                            strokeWidth: 2.5
                                                            color: "#ffffff"
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Backend.exportFonts = !Backend.exportFonts
                                                        }
                                                    }
                                                    Text {
                                                        text: "同时导出字体文件"
                                                        color: Theme.textSecondary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(12)
                                                        font.weight: Font.Medium
                                                        Layout.alignment: Qt.AlignVCenter
                                                        MouseArea {
                                                            id: expChkMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Backend.exportFonts = !Backend.exportFonts
                                                        }
                                                        ToolTip.visible: expChkMa.containsMouse
                                                        ToolTip.delay: 350
                                                        ToolTip.text: "勾选后导出 .P-FontManager 整包：整理数据 + 字库里的字体（不含系统字体），换台电脑导入即可连字体一起恢复。"
                                                    }
                                                    Text {
                                                        visible: Backend.exportFonts && Backend.lastPackAt.length > 0
                                                        text: "最近导出字体文件：" + Backend.lastPackAt
                                                        color: Theme.textTertiary
                                                        font.family: Theme.fontUi
                                                        font.pixelSize: Theme.fs(10)
                                                        Layout.alignment: Qt.AlignVCenter
                                                    }
                                                }
                                            }

                                            RowLayout {
                                                spacing: Theme.dp(6)
                                                Layout.alignment: Qt.AlignVCenter
                                                DataBtn {
                                                    label: "导出…"
                                                    iconName: "file-up"
                                                    enabledBtn: !Backend.busy
                                                    onClicked: {
                                                        if (Backend.exportFonts) {
                                                            var dstPack = WinHelper.pickSaveFile(
                                                                overlay.hostWindow,
                                                                "导出整包",
                                                                "ZFonts-" + overlay.todayYmd() + ".P-FontManager",
                                                                "FontManager (*.P-FontManager)",
                                                                "*.P-FontManager")
                                                            if (dstPack) {
                                                                Backend.recordExportPackNow()
                                                                Backend.exportLibraryPack(dstPack)
                                                            }
                                                        } else {
                                                            var dstData = WinHelper.pickSaveFile(
                                                                overlay.hostWindow,
                                                                "导出库数据",
                                                                "fontmanager-library.D-FontManager",
                                                                "FontManager (*.D-FontManager);;JSON (*.json)",
                                                                "*.D-FontManager")
                                                            if (dstData) Backend.exportCurationJson(dstData)
                                                        }
                                                    }
                                                }
                                                DataBtn {
                                                    label: "导入…"
                                                    iconName: "folder-open"
                                                    enabledBtn: !Backend.busy
                                                    onClicked: {
                                                        var src = WinHelper.pickOpenFile(
                                                            overlay.hostWindow,
                                                            "导入库数据",
                                                            "FontManager (*.P-FontManager *.S-FontManager *.D-FontManager *.L-FontManager *.json)",
                                                            "*.P-FontManager;*.S-FontManager;*.D-FontManager;*.L-FontManager;*.json")
                                                        if (src) Backend.importLibraryAuto(src)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Row 2: 与系统重复的字体
                                    SetRow {
                                        rowId: "dedupe"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text { text: "与系统重复的字体"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "系统里已经装好的字体，字体库又收了一份时，列表里会出现两个同名字族、样式数也会翻倍。\n归置只挪位置、不删文件：移到「_重复字体」目录后不再扫描和显示，需要时去那个目录就能拿回来。\n判定标准：文件里每个字重系统都有、且与系统那份逐字节完全相同，才会被挪走；同名但版本不同的会保留。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            RowLayout {
                                                spacing: Theme.dp(6)
                                                Layout.alignment: Qt.AlignVCenter
                                                DataBtn { label: "预览"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(true) }
                                                DataBtn { label: "立即归置"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(false) }
                                                DataBtn { label: "还原归置"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.restoreSystemDeduped() }
                                                DataBtn { label: "全库查重…"; hintText: "打开 SHA-256 重复字体检测与清理面板"; onClicked: overlay.openDuplicates() }
                                            }
                                        }
                                    }

                                    // Row 3: 按证据重算目录名
                                    SetRow {
                                        rowId: "labelResync"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(10)
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "folder-sync"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "按证据重算目录名"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "按字体自带的版权信息，重新核对字族目录名里的（商用免费 / 商用需授权）后缀。先预演，确认后才改名。\n目录名不再当证据用：以前写进去的结论会被读回来，一次误判就永远改不掉。" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            DataBtn {
                                                label: "检查并重算"
                                                enabledBtn: !Backend.scanning && !Backend.labelResyncBusy
                                                onClicked: {
                                                    overlay.resyncDialogOpen = true
                                                    Backend.runLabelResync(true)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ══════════════════════════════════════════════════
                            // SECTION 5: 外观 (appearance)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "appearance"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                // Card: 外观
                                SetSection {
                                    heading: "外观"

                                    // Row 1: 主题 (浅色 / 深色 / 系统)
                                    SetRow {
                                        first: true
                                        rowId: "theme"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "sun-moon"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "主题"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "同样的质感，不同的光线——“系统”跟随你的桌面设置" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            SegControl {
                                                currentValue: Backend.themePref
                                                options: [
                                                    { value: "light", label: "浅色" },
                                                    { value: "dark", label: "深色" },
                                                    { value: "system", label: "系统" }
                                                ]
                                                onSelected: function(v) { Backend.themePref = v }
                                            }
                                        }
                                    }

                                    // Row 2: 主界面边框颜色
                                    SetRow {
                                        rowId: "frameGlowMain"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "palette"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "主界面边框颜色"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "主界面和速览四周那圈 1px 边框的颜色，宝蓝是软件的默认色" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            GlowPicker {
                                                value: Backend.frameGlow
                                                onPicked: function(v) { Backend.frameGlow = v }
                                            }
                                        }
                                    }

                                    // Row 3: 速览边框颜色
                                    SetRow {
                                        rowId: "frameGlowQuick"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "palette"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "速览边框颜色"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                Item { Layout.fillWidth: true }
                                            }
                                            GlowPicker {
                                                value: Backend.frameGlowQuick
                                                onPicked: function(v) { Backend.frameGlowQuick = v }
                                            }
                                        }
                                    }

                                    // Row 4: 动态效果
                                    SetRow {
                                        rowId: "motion"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "eye"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "动态效果"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "无论系统设置如何，都用快速淡入淡出代替弹性动画" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            SegControl {
                                                currentValue: Backend.reduceMotion ? "reduced" : "system"
                                                options: [
                                                    { value: "system", label: "跟随系统" },
                                                    { value: "reduced", label: "减少" }
                                                ]
                                                onSelected: function(v) { Backend.reduceMotion = (v === "reduced") }
                                            }
                                        }
                                    }

                                    // Row 5: 减少透明度
                                    SetRow {
                                        rowId: "reduceTransparency"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "eye"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "减少透明度"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "用不透明面板取代毛玻璃效果——更易阅读，对老显卡的负担也小得多" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            TogglePill { checked: Backend.reduceTransparency; onToggled: function(n) { Backend.reduceTransparency = n } }
                                        }
                                    }

                                    // Row 6: 界面缩放 (.settings-col + .seg.seg-fill)
                                    SetRow {
                                        rowId: "uiScale"
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.dp(2)
                                            RowLayout {
                                                spacing: Theme.dp(6)
                                                LucideIcon { name: "scaling"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "界面缩放"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                            }
                                            Text {
                                                text: Backend.uiScalePref <= 0.1
                                                    ? ("已根据你的屏幕调整——当前为 " + Math.round(Theme.uiScale * 100) + "%")
                                                    : "整体界面的绘制大小"
                                                color: Theme.textTertiary
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(11)
                                            }
                                        }

                                        SegControl {
                                            fillWidth: true
                                            currentValue: Backend.uiScalePref <= 0.1 ? "auto" : String(Math.round(Backend.uiScalePref * 100))
                                            options: [
                                                { value: "auto", label: "自动" },
                                                { value: "80", label: "80%" },
                                                { value: "90", label: "90%" },
                                                { value: "100", label: "100%" },
                                                { value: "110", label: "110%" },
                                                { value: "125", label: "125%" }
                                            ]
                                            onSelected: function(v) {
                                                Backend.uiScalePref = (v === "auto") ? 0.0 : (parseInt(v) / 100.0)
                                            }
                                        }
                                    }
                                }

                                // Card: 声音
                                SetSection {
                                    heading: "声音"

                                    SetRow {
                                        first: true
                                        rowId: "sound"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                LucideIcon { name: "volume-2"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: "界面音效"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                SettingHint { text: "为开关和通知提供轻柔的合成音效" }
                                                Item { Layout.fillWidth: true }
                                            }
                                            SegControl {
                                                currentValue: Backend.soundLevel
                                                options: [
                                                    { value: "off", label: "关闭" },
                                                    { value: "subtle", label: "轻微" },
                                                    { value: "on", label: "开启" }
                                                ]
                                                onSelected: function(v) { Backend.soundLevel = v }
                                            }
                                        }
                                    }
                                }

                                // Card: 自动标签
                                SetSection {
                                    heading: "自动标签"

                                    SetRow {
                                        first: true
                                        rowId: "autoTag"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(2)
                                                RowLayout {
                                                    spacing: Theme.dp(6)
                                                    LucideIcon { name: "sparkles"; size: Theme.dp(13); strokeWidth: 1.5; color: Theme.textSecondary; Layout.alignment: Qt.AlignVCenter }
                                                    Text { text: "自动标签"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                                                    SettingHint { text: "按字族名、PANOSE 与 OS/2 分类推导。绝不写进你自己的标签；你删掉或否决过的也不会再出现。" }
                                                }
                                                Text {
                                                    text: Backend.autoTagEnabled
                                                        ? ("已启用 · 当前字库共 " + Backend.totalFamilies + " 个字族")
                                                        : "已关闭 —— 只用你自己打的标签"
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: Theme.fs(11)
                                                }
                                            }
                                            TogglePill { checked: Backend.autoTagEnabled; onToggled: function(n) { Backend.autoTagEnabled = n } }
                                        }
                                    }
                                }
                            }

                            // ══════════════════════════════════════════════════
                            // SECTION 6: 更新与关于 (update)
                            // ══════════════════════════════════════════════════
                            ColumnLayout {
                                visible: overlay.section === "update"
                                Layout.fillWidth: true
                                spacing: Theme.dp(14)

                                SetSection {
                                    heading: "更新"

                                    SetRow {
                                        first: true
                                        rowId: "updateAuto"
                                        RowLayout {
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.dp(2)
                                                Text { text: "自动检查更新"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                                                Text { text: "当前版本 · " + Backend.version; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            }
                                            TogglePill { checked: Backend.updateCheckAuto; onToggled: function(n) { Backend.updateCheckAuto = n } }
                                        }

                                        Text {
                                            text: "每天最多向 GitHub 发一次匿名请求，不含任何字体或本机信息。"
                                            color: Theme.textTertiary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(11)
                                            wrapMode: Text.Wrap
                                            Layout.fillWidth: true
                                        }

                                        RowLayout {
                                            spacing: Theme.dp(8)
                                            Layout.topMargin: Theme.dp(2)
                                            DataBtn {
                                                label: Backend.checkingUpdate ? "正在检查…" : "检查更新"
                                                iconName: "refresh-cw"
                                                enabledBtn: !Backend.checkingUpdate
                                                hintText: "只向 GitHub 询问最新版本号；不会自动下载或执行远端文件。"
                                                onClicked: Backend.checkForUpdate(true)
                                            }
                                            DataBtn {
                                                label: "打开发布页"
                                                trailingIcon: "arrow-up-right"
                                                onClicked: WinHelper.openExternalUrl(
                                                    Backend.updateUrl.length > 0
                                                        ? Backend.updateUrl
                                                        : "https://github.com/706972745/FontManager/releases")
                                            }
                                        }

                                        Text {
                                            visible: Backend.updateAvailable || Backend.latestVersion.length > 0
                                            text: Backend.updateAvailable
                                                ? ("有新版本 " + Backend.latestVersion)
                                                : "已是最新版本"
                                            color: Backend.updateAvailable ? Theme.activeGreen : Theme.textTertiary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(11)
                                        }

                                        Rectangle {
                                            visible: Backend.updateNotes.length > 0
                                            Layout.fillWidth: true
                                            implicitHeight: notesTxt.implicitHeight + Theme.dp(16)
                                            radius: Theme.dp(6)
                                            color: Theme.e1
                                            border.width: Theme.hairline()
                                            border.color: Theme.border
                                            Text {
                                                id: notesTxt
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: Theme.dp(8)
                                                text: Backend.updateNotes
                                                color: Theme.textSecondary
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.fs(11)
                                                wrapMode: Text.Wrap
                                                lineHeight: 1.45
                                            }
                                        }
                                    }
                                }

                                // .settings-footer
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Theme.dp(4)
                                    spacing: Theme.dp(6)
                                    Text {
                                        text: "FontManager v" + Backend.version + " · GPL-3.0 · 字体始终留在你的电脑上"
                                        color: Theme.textTertiary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    Item { Layout.fillWidth: true }
                                }
                            }
                        }
                    }

                    // Flush-right 4dp ScrollBar (padding: 0 avoids Qt Basic style squeeze)
                    ScrollBar {
                        id: bodyVScroll
                        orientation: Qt.Vertical
                        policy: ScrollBar.AsNeeded
                        hoverEnabled: true
                        padding: 0
                        width: Theme.dp(4)
                        anchors.top: bodyWrap.top
                        anchors.bottom: bodyWrap.bottom
                        anchors.right: bodyWrap.right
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
                            color: bodyVScroll.pressed ? Theme.textTertiary : Theme.borderHover
                            opacity: bodyVScroll.size < 0.999 ? (bodyVScroll.hovered || bodyVScroll.pressed ? 0.95 : 0.65) : 0.0
                            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
                        }
                    }
                }

                // Footer (.set-foot)
                Item {
                    Layout.fillWidth: true
                    implicitHeight: Theme.dp(52)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: Theme.hairline()
                        color: Theme.border
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(18)
                        anchors.rightMargin: Theme.dp(18)
                        spacing: Theme.dp(10)

                        Text {
                            text: "所有改动即时生效，不需要点保存"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }

                        DataBtn {
                            label: "完成"
                            accent: true
                            onClicked: {
                                overlay.recordingHotkey = false
                                overlay.closeRequested()
                            }
                        }
                    }
                }
            }
        }
    }

    // ══════════ LABEL RESYNC SUB-DIALOG (matching original LabelResyncDialog.tsx) ══════════
    Rectangle {
        visible: overlay.resyncDialogOpen
        anchors.fill: parent
        color: Theme.dark ? "#8008080a" : "#3012121a"
        z: 10

        MouseArea {
            anchors.fill: parent
            onClicked: { if (!Backend.labelResyncBusy) overlay.resyncDialogOpen = false }
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - Theme.dp(48), Theme.dp(460))
            implicitHeight: resyncCol.implicitHeight + Theme.dp(32)
            radius: Theme.dp(10)
            color: Theme.panelBg
            border.width: Theme.hairline()
            border.color: Theme.borderHover

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: resyncCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.dp(16)
                spacing: Theme.dp(12)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(8)
                    LucideIcon { name: "folder-sync"; size: Theme.dp(15); color: Theme.textPrimary; Layout.alignment: Qt.AlignVCenter }
                    Text {
                        text: "按证据重算目录名"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(14)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                }

                Text {
                    text: Backend.labelResyncBusy
                        ? "正在根据字体内嵌版权元数据预演目录名变更…"
                        : (Backend.labelResyncReport && Backend.labelResyncReport.checked !== undefined
                            ? ((Backend.labelResyncReport.dryRun ? "预演结果：" : "执行完成：")
                                + "已检查 " + (Backend.labelResyncReport.checked || 0)
                                + " 个目录 · 变更 " + (Backend.labelResyncReport.changed || 0)
                                + " · 不变 " + (Backend.labelResyncReport.unchanged || 0)
                                + " · 无明确证据 " + (Backend.labelResyncReport.noEvidence || 0))
                            : "点击预演开始核对字体库目录后缀。")
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                Rectangle {
                    visible: !!(Backend.labelResyncReport && Backend.labelResyncReport.samples && Backend.labelResyncReport.samples.length > 0)
                    Layout.fillWidth: true
                    implicitHeight: Math.min(Theme.dp(140), sampleCol.implicitHeight + Theme.dp(12))
                    radius: Theme.dp(6)
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: Theme.dp(6)
                        contentWidth: width
                        contentHeight: sampleCol.implicitHeight
                        clip: true
                        ColumnLayout {
                            id: sampleCol
                            width: parent.width
                            spacing: Theme.dp(4)
                            Repeater {
                                model: (Backend.labelResyncReport && Backend.labelResyncReport.samples) ? Backend.labelResyncReport.samples : []
                                delegate: Text {
                                    text: modelData
                                    color: Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(8)
                    Item { Layout.fillWidth: true }
                    DataBtn {
                        label: "取消"
                        enabledBtn: !Backend.labelResyncBusy
                        onClicked: overlay.resyncDialogOpen = false
                    }
                    DataBtn {
                        label: "应用重命名"
                        accent: true
                        enabledBtn: !Backend.labelResyncBusy && !!(Backend.labelResyncReport && Backend.labelResyncReport.changed > 0)
                        onClicked: Backend.runLabelResync(false)
                    }
                }
            }
        }
    }
}
