import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: overlay
    color: Theme.scrimSubtle

    property var hostWindow: null
    property string section: "general" // general | library | integrations | data | appearance | update
    property string searchQuery: ""
    property bool tokenVisible: false
    property bool recordingHotkey: false
    property string flashKey: ""
    property bool resyncDialogOpen: false

    signal closeRequested()
    signal openDuplicates()

    readonly property var navItems: {
        var _r = Theme.localeRev
        return [
            { key: "general", label: Theme.t("settings.navGeneral", "通用"), icon: "settings", kw: "general 通用 language 语言 system 系统 tray 托盘 autostart 启动 hotkey 快捷键 focus 焦点 switch 切换 photoshop illustrator coreldraw" },
            { key: "library", label: Theme.t("settings.library", "字体库"), icon: "folder-sync", kw: "library 字体库 folder 文件夹 watch 监视 auto activate 自动启用" },
            { key: "integrations", label: Theme.t("settings.navIntegrations", "插件与集成"), icon: "puzzle", kw: "plugin 插件 api 端口 token mcp affinity online 在线" },
            { key: "data", label: Theme.t("settings.libraryData", "库数据"), icon: "database-backup", kw: "data 数据 export 导出 import 导入 backup 备份 dedupe 查重 resync 目录名" },
            { key: "appearance", label: Theme.t("settings.appearance", "外观"), icon: "sun-moon", kw: "appearance 外观 theme 主题 glow 边框 motion 动效 scale 缩放 sound 声音 autoTag 标签" },
            { key: "update", label: Theme.t("settings.navUpdate", "更新与关于"), icon: "refresh-cw", kw: "update 更新 version 版本 about 关于 silent 静默 manual 手动" }
        ]
    }

    readonly property var searchableRows: {
        var _r = Theme.localeRev
        return [
            { section: "general", id: "language", label: Theme.t("settings.language", "语言"), kw: "language 语言 locale 中文 english" },
            { section: "general", id: "closeToTray", label: Theme.t("settings.closeToTray", "关闭到托盘"), kw: "tray 托盘 后台" },
            { section: "general", id: "autostart", label: Theme.t("settings.autostart", "开机自动启动"), kw: "autostart 启动项" },
            { section: "general", id: "startMinimized", label: Theme.t("settings.startMinimized", "启动时最小化"), kw: "minimized 静默 托盘" },
            { section: "general", id: "restoreOnLaunch", label: Theme.t("settings.restoreOnLaunch", "启动时恢复上次启用的字体"), kw: "restore 恢复 启用" },
            { section: "general", id: "focusAppAfterApply", label: Theme.t("settings.focusAppAfterApply", "应用字体后自动切换至目标软件"), kw: "focus 焦点 switch 切换 photoshop illustrator coreldraw ps ai cdr" },
            { section: "general", id: "quickbarHotkey", label: Theme.t("settings.quickbarHotkey", "速览快捷键"), kw: "hotkey 热键 quickbar" },
            { section: "general", id: "quickbarHotkeyOpens", label: Theme.t("settings.quickbarHotkeyOpens", "在完整界面按快捷键唤出速览"), kw: "quickbar 速览" },
            { section: "library", id: "watch", label: Theme.t("settings.watch", "监视新字体"), kw: "watch 监听 自动扫描" },
            { section: "library", id: "autoActivate", label: Theme.t("settings.autoActivate", "启用导入的字体"), kw: "auto activate 导入" },
            { section: "library", id: "watchedFolders", label: Theme.t("settings.watchedFolders", "监视的文件夹"), kw: "folder 文件夹 目录" },
            { section: "library", id: "libraryFolder", label: Theme.t("settings.libraryFolder", "字体库文件夹"), kw: "library 字体库 默认 自定义" },
            { section: "integrations", id: "api", label: Theme.t("settings.apiOn", "开启本地 API"), kw: "http api 127.0.0.1" },
            { section: "integrations", id: "apiPort", label: Theme.t("settings.apiPort", "端口"), kw: "port 端口" },
            { section: "integrations", id: "apiToken", label: Theme.t("settings.apiToken", "访问令牌"), kw: "token bearer 密钥" },
            { section: "integrations", id: "apiDangerous", label: Theme.t("settings.apiDangerous", "允许危险操作"), kw: "dangerous mcp 授权" },
            { section: "integrations", id: "plugins", label: Theme.t("settings.plugins", "插件"), kw: "plugin 插件" },
            { section: "integrations", id: "affinity", label: Theme.t("settings.affinity", "Affinity by Canva 自动启用"), kw: "affinity canva" },
            { section: "integrations", id: "online", label: Theme.t("settings.onlineEnable", "浏览并下载免费字体"), kw: "online google fonts 在线" },
            { section: "data", id: "curation", label: Theme.t("settings.curation", "标签、分组、备注与版权"), kw: "export import 导出 导入" },
            { section: "data", id: "dedupe", label: Theme.t("settings.dedupe", "与系统重复的字体"), kw: "dedupe 去重 查重" },
            { section: "data", id: "labelResync", label: Theme.t("settings.labelResync", "按证据重算目录名"), kw: "resync 目录名 版权" },
            { section: "appearance", id: "theme", label: Theme.t("settings.theme", "主题"), kw: "theme 主题 dark light 深色 浅色" },
            { section: "appearance", id: "frameGlowMain", label: Theme.t("settings.frameGlowMain", "主界面边框颜色"), kw: "glow border 边框" },
            { section: "appearance", id: "frameGlowQuick", label: Theme.t("settings.frameGlowQuick", "速览边框颜色"), kw: "glow quickbar 边框" },
            { section: "appearance", id: "motion", label: Theme.t("settings.motion", "动态效果"), kw: "motion 动效 动画" },
            { section: "appearance", id: "reduceTransparency", label: Theme.t("settings.reduceTransparency", "减少透明度"), kw: "transparency 透明" },
            { section: "appearance", id: "uiScale", label: Theme.t("settings.uiScale", "界面缩放"), kw: "scale dpi 缩放" },
            { section: "appearance", id: "sound", label: Theme.t("settings.interfaceSounds", "界面音效"), kw: "sound 音效" },
            { section: "appearance", id: "autoTag", label: Theme.t("settings.autoTag", "自动标签"), kw: "auto tag 自动标签" },
            { section: "update", id: "updateAuto", label: Theme.t("settings.updateAuto", "自动检查更新"), kw: "update 更新 检查" },
            { section: "update", id: "updateMode", label: Theme.t("qt.update.modeTitle", "更新方式"), kw: "update mode 更新 静默 自动 手动" }
        ]
    }

    function fmtMb(bytes) {
        var b = Number(bytes || 0)
        if (b <= 0) return ""
        return (b / (1024 * 1024)).toFixed(1) + " MB"
    }
    function blockedHint(reason) {
        if (reason === "portable") return Theme.t("qt.update.blkPortable", "当前为便携版运行，不支持后台静默覆盖更新；仍可点击「下载安装包」手动安装，或前往发布页下载新版便携包。")
        if (reason === "system") return Theme.t("qt.update.blkSystem", "当前安装于系统受保护目录，静默更新需要管理员权限；请点击「下载安装包」手动运行安装向导。")
        if (reason === "offline") return Theme.t("qt.update.blkOffline", "未能直连 GitHub Releases API（仅通过备用镜像获取到版本号），无法获取安装包校验值，请打开发布页手动下载。")
        if (reason === "no-asset") return Theme.t("qt.update.blkNoAsset", "该版本发布中未附带可直接安装的安装包，请打开发布页查看。")
        if (reason === "no-digest") return Theme.t("qt.update.blkNoDigest", "该版本安装包缺少 SHA-256 校验值，出于安全考虑已禁止自动安装，请打开发布页手动下载。")
        return ""
    }

    readonly property string needle: searchQuery.trim().toLowerCase()
    readonly property var filteredNav: needle ? navItems.filter(function(it) { return it.label.toLowerCase().indexOf(needle) >= 0 || it.kw.toLowerCase().indexOf(needle) >= 0 }) : navItems
    readonly property var rowHits: needle ? searchableRows.filter(function(r) { return r.label.toLowerCase().indexOf(needle) >= 0 || r.kw.toLowerCase().indexOf(needle) >= 0 }).slice(0, 20) : []

    function navLabelFor(secKey) {
        for (var i = 0; i < navItems.length; i++) if (navItems[i].key === secKey) return navItems[i].label
        return Theme.t("settings.title", "设置")
    }
    function findFlashedItem(item) {
        if (!item || !item.visible) return null
        if (item.flashed === true) return item
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) {
            var hit = findFlashedItem(kids[i])
            if (hit) return hit
        }
        return null
    }
    function scrollToFlashed() {
        var hit = findFlashedItem(bodyCol)
        if (!hit) return
        var pos = hit.mapToItem(bodyCol, 0, 0)
        var maxY = Math.max(0, bodyFlick.contentHeight - bodyFlick.height)
        bodyFlick.contentY = Math.max(0, Math.min(maxY, pos.y - Theme.dp(16)))
    }
    function jumpToRow(secKey, rowId) {
        overlay.section = secKey; overlay.flashKey = rowId; bodyFlick.contentY = 0; flashResetTimer.restart(); scrollFlashTimer.restart()
    }
    function maskToken(tok) { return !tok ? "" : (tok.length <= 10 ? "••••••••••••" : (tok.slice(0, 4) + "••••••••••••••••" + tok.slice(-4))) }
    function todayYmd() { var d = new Date(), p = function(n) { return n < 10 ? ("0" + n) : String(n) }; return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) }
    function localeLabelFor(code) {
        if (!code || code === "system") return Theme.t("settings.languageSystem", "系统")
        var list = Backend.availableLocales || []
        for (var i = 0; i < list.length; i++) if (list[i].code === code) return list[i].label
        return code
    }
    function localeEnglishHint(code) {
        var map = { "zh-CN": "Simplified Chinese", "zh-TW": "Traditional Chinese", "en": "English", "ja": "Japanese", "ko": "Korean", "de": "German", "fr": "French", "es": "Spanish", "pt-BR": "Portuguese (Brazil)", "ru": "Russian" }
        return map[code] || code
    }
    function normalizeGlow(val) {
        var v = (val || "subtle").trim().toLowerCase()
        if (v === "" || v === "subtle" || v === "silver" || v === "#8a8a86" || v === "#cfd2d9") return "subtle"
        if (v === "blue") return "accent"
        return v
    }
    function keyToHotkeySpec(event) {
        var key = event.key
        if (key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt || key === Qt.Key_Meta || key === Qt.Key_AltGr) return ""
        var mods = []
        if (event.modifiers & Qt.ControlModifier) mods.push("Ctrl")
        if (event.modifiers & Qt.AltModifier) mods.push("Alt")
        if (event.modifiers & Qt.ShiftModifier) mods.push("Shift")
        if (mods.length === 0) return ""
        var k = ""
        if (key === Qt.Key_QuoteLeft || key === Qt.Key_AsciiTilde) k = "`"
        else if (key === Qt.Key_Space) k = "Space"
        else if ((key >= Qt.Key_A && key <= Qt.Key_Z) || (key >= Qt.Key_0 && key <= Qt.Key_9)) k = String.fromCharCode(key)
        else if (key >= Qt.Key_F1 && key <= Qt.Key_F12) k = "F" + (key - Qt.Key_F1 + 1)
        else if (key === Qt.Key_Tab) k = "Tab"
        else return ""
        return mods.join("+") + "+" + k
    }

    Timer { id: flashResetTimer; interval: 1200; onTriggered: overlay.flashKey = "" }
    Timer { id: scrollFlashTimer; interval: 25; onTriggered: overlay.scrollToFlashed() }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (overlay.resyncDialogOpen) overlay.resyncDialogOpen = false
            else { overlay.recordingHotkey = false; overlay.closeRequested() }
        }
    }

    // Section card container (`.set-section`)
    component SetCard: ColumnLayout {
        id: card
        property string heading: ""
        property string headingHint: ""
        default property alias body: innerCol.data
        Layout.fillWidth: true
        spacing: Theme.dp(6)

        RowLayout {
            visible: card.heading.length > 0
            Layout.fillWidth: true; Layout.leftMargin: Theme.dp(2); spacing: Theme.dp(5)
            Text { text: card.heading; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold; Layout.alignment: Qt.AlignVCenter }
            Item {
                visible: card.headingHint.length > 0
                implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); Layout.alignment: Qt.AlignVCenter
                LucideIcon { anchors.centerIn: parent; name: "info"; size: Theme.dp(12); strokeWidth: 1.7; color: chMa.containsMouse ? Theme.textSecondary : Theme.textTertiary; opacity: chMa.containsMouse ? 1.0 : 0.55 }
                MouseArea { id: chMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.WhatsThisCursor }
                ToolTip {
                    visible: chMa.containsMouse && card.headingHint.length > 0; delay: 260; timeout: 12000; padding: Theme.dp(8)
                    contentItem: Text { text: card.headingHint; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); wrapMode: Text.Wrap; width: Math.min(implicitWidth, Theme.dp(280)); lineHeight: 1.45 }
                    background: Rectangle { radius: Theme.radiusSm; color: Theme.surfaceRaised; border.width: Theme.hairline(); border.color: Theme.borderHover }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: innerCol.implicitHeight + Theme.dp(12)
            radius: Theme.radius
            color: Theme.cardBg
            border.width: Theme.hairline()
            border.color: Theme.border
            ColumnLayout {
                id: innerCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12)
                anchors.topMargin: Theme.dp(6); anchors.bottomMargin: Theme.dp(6)
                spacing: Theme.dp(2)
            }
        }
    }

    // 5-chip frame glow picker matching original `.glow-picker`
    component GlowPicker: RowLayout {
        id: gp
        property string value: "subtle"
        signal picked(string val)
        readonly property string cur: overlay.normalizeGlow(value)
        readonly property var chips: {
            var _r = Theme.localeRev
            return [
                { val: "subtle", label: Theme.t("qt.settings.glowSubtle", "浅灰"), swatch: "#cfd2d9" },
                { val: "accent", label: Theme.t("qt.settings.glowBlue", "宝蓝"), swatch: "#3b82f6" },
                { val: "#141412", label: Theme.t("settings.glowInk", "墨黑"), swatch: "#141412" },
                { val: "#ffffff", label: Theme.t("settings.glowPaper", "纸白"), swatch: "#ffffff" },
                { val: "none", label: Theme.t("settings.glowNone", "无边框"), swatch: "" }
            ]
        }
        spacing: Theme.dp(5)
        Layout.alignment: Qt.AlignVCenter
        Repeater {
            model: gp.chips
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool isOn: gp.cur === modelData.val
                implicitHeight: Theme.dp(26)
                implicitWidth: cRow.implicitWidth + Theme.dp(14)
                radius: Theme.dp(5)
                color: isOn ? Theme.e3 : (cMa.containsMouse ? Theme.e2 : Theme.e1)
                border.width: Theme.hairline()
                border.color: isOn ? Theme.blueAccent : Theme.border
                RowLayout {
                    id: cRow; anchors.centerIn: parent; spacing: Theme.dp(5)
                    Rectangle {
                        visible: chip.modelData.swatch.length > 0
                        implicitWidth: Theme.dp(10); implicitHeight: Theme.dp(10); radius: width / 2
                        color: chip.modelData.swatch || "transparent"
                        border.width: Theme.hairline(); border.color: Theme.borderHover; Layout.alignment: Qt.AlignVCenter
                    }
                    Text { text: chip.modelData.label; color: chip.isOn ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.alignment: Qt.AlignVCenter }
                }
                MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: gp.picked(chip.modelData.val) }
            }
        }
    }

    // ══════════ MAIN TWO-COLUMN MODAL (900x760dp) ══════════
    Rectangle {
        id: modalCard
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(900))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(760))
        radius: Theme.radiusLg
        color: Theme.panelBg
        MouseArea { anchors.fill: parent }

        Rectangle {
            visible: Theme.dark; z: 6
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

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ── LEFT NAV (196dp) ──
            Rectangle {
                Layout.preferredWidth: Theme.dp(196)
                Layout.fillHeight: true
                radius: modalCard.radius
                color: Theme.sidebarBg

                // Square off only the inner right edge while preserving rounded top-left & bottom-left corners
                Rectangle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right; width: parent.radius; color: parent.color }
                Rectangle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right; width: Theme.hairline(); color: Theme.border }

                ColumnLayout {
                    anchors.fill: parent; anchors.margins: Theme.dp(12); spacing: Theme.dp(8)

                    // Search box
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: Theme.dp(30); radius: Theme.radiusSm
                        color: searchIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                        border.width: Theme.hairline(); border.color: searchIn.activeFocus ? Theme.focusBlue : Theme.border
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                            LucideIcon { name: "search"; size: Theme.dp(13); color: searchIn.activeFocus ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                            TextInput {
                                id: searchIn; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
                                color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary
                                font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); selectByMouse: true
                                text: overlay.searchQuery; onTextChanged: overlay.searchQuery = text
                                Text { visible: !searchIn.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("settings.searchPlaceholder", "搜索设置…"); color: Theme.textDisabled; font: searchIn.font }
                            }
                            UiBtn { visible: overlay.searchQuery.length > 0; iconName: "x"; iconSize: 11; btnHeight: 18; hPad: 2; ghost: true; onClicked: { searchIn.text = ""; overlay.searchQuery = "" } }
                        }
                    }

                    // Primary nav buttons (consistent cobalt rail with main Sidebar)
                    Repeater {
                        model: overlay.filteredNav
                        delegate: Rectangle {
                            id: navBtn
                            required property var modelData
                            readonly property bool sel: overlay.section === modelData.key && !overlay.needle
                            Layout.fillWidth: true; implicitHeight: Theme.dp(32); radius: Theme.radiusSm
                            color: sel ? Theme.focusBlueSoft : (nMa.containsMouse ? Theme.e2 : "transparent")
                            border.width: sel ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            Rectangle {
                                visible: navBtn.sel
                                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2)
                                width: Theme.dp(2.5); height: Theme.dp(15); radius: Theme.dp(1.25); color: Theme.focusBlue
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                                LucideIcon { name: navBtn.modelData.icon; size: Theme.dp(14); color: navBtn.sel ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: navBtn.modelData.label; color: navBtn.sel ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: navBtn.sel ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                            }
                            MouseArea {
                                id: nMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { overlay.section = navBtn.modelData.key; overlay.searchQuery = ""; searchIn.text = ""; bodyFlick.contentY = 0 }
                            }
                        }
                    }

                    // Secondary search hits
                    Rectangle { visible: overlay.rowHits.length > 0; Layout.fillWidth: true; height: Theme.hairline(); color: Theme.border }
                    Flickable {
                        visible: overlay.rowHits.length > 0
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                        contentWidth: width; contentHeight: hitCol.implicitHeight
                        ColumnLayout {
                            id: hitCol; width: parent.width; spacing: Theme.dp(2)
                            Repeater {
                                model: overlay.rowHits
                                delegate: Rectangle {
                                    id: hitRow
                                    required property var modelData
                                    Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.dp(5)
                                    color: hRowMa.containsMouse ? Theme.e2 : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                                        Text { text: hitRow.modelData.label; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: overlay.navLabelFor(hitRow.modelData.section); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                                    }
                                    MouseArea { id: hRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.jumpToRow(hitRow.modelData.section, hitRow.modelData.id) }
                                }
                            }
                        }
                    }
                    Item { visible: overlay.rowHits.length === 0; Layout.fillHeight: true }
                }
            }

            // ── RIGHT CONTENT COLUMN ──
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

                // Header (48dp)
                Item {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(48)
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(20); anchors.rightMargin: Theme.dp(14)
                        Text { text: overlay.navLabelFor(overlay.section); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                        UiBtn { iconName: "x"; iconSize: 14; btnHeight: 26; hPad: 4; ghost: true; onClicked: { overlay.recordingHotkey = false; overlay.closeRequested() } }
                    }
                }

                // Scrollable Body + flush-right UiScrollBar
                Item {
                    id: bodyWrap
                    Layout.fillWidth: true; Layout.fillHeight: true

                    Flickable {
                        id: bodyFlick
                        anchors.fill: parent
                        anchors.rightMargin: Theme.dp(8)
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        contentWidth: width; contentHeight: bodyCol.implicitHeight + Theme.dp(36)
                        ScrollBar.vertical: UiScrollBar { parent: bodyWrap; anchors.top: bodyWrap.top; anchors.bottom: bodyWrap.bottom; anchors.right: bodyWrap.right; anchors.margins: Theme.dp(3) }

                        ColumnLayout {
                            id: bodyCol
                            width: bodyFlick.width - Theme.dp(36)
                            x: Theme.dp(20); y: Theme.dp(16)
                            spacing: Theme.dp(16)

                            // ═══ SECTION 1: 通用 ═══
                            ColumnLayout {
                                visible: overlay.section === "general"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.language", "语言")
                                    UiRow {
                                        title: Theme.t("settings.language", "语言"); iconName: "languages"; hint: Theme.t("settings.languageSub", "“系统”会跟随你的桌面语言"); flashed: overlay.flashKey === "language"
                                        Rectangle {
                                            id: langTrigger; implicitHeight: Theme.dp(28); implicitWidth: Math.max(Theme.dp(146), langTrigRow.implicitWidth + Theme.dp(20))
                                            radius: Theme.dp(6); color: langPopup.visible || langMa.containsMouse ? Theme.e2 : Theme.e1
                                            border.width: Theme.hairline(); border.color: langPopup.visible || langMa.containsMouse ? Theme.borderHover : Theme.border
                                            RowLayout {
                                                id: langTrigRow; anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                                                Text { text: overlay.localeLabelFor(Backend.locale); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                                LucideIcon { name: "chevron-down"; size: Theme.dp(13); color: Theme.textTertiary; rotation: langPopup.visible ? 180 : 0; Layout.alignment: Qt.AlignVCenter; Behavior on rotation { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } } }
                                            }
                                            MouseArea { id: langMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: langPopup.visible ? langPopup.close() : langPopup.open() }
                                            Popup {
                                                id: langPopup; x: langTrigger.width - width; y: langTrigger.height + Theme.dp(6); width: Math.max(langTrigger.width, Theme.dp(236)); padding: Theme.dp(5)
                                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                                                background: Rectangle {
                                                    radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
                                                    Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
                                                    Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
                                                }
                                                contentItem: ColumnLayout {
                                                    spacing: Theme.dp(2)
                                                    Repeater {
                                                        model: Backend.availableLocales
                                                        delegate: Rectangle {
                                                            id: locItem; required property var modelData; readonly property bool isCur: Backend.locale === modelData.code
                                                            Layout.fillWidth: true; implicitHeight: Theme.dp(30); radius: Theme.dp(5)
                                                            color: isCur ? Theme.e2 : (loMa.containsMouse ? Theme.e1 : "transparent")
                                                            RowLayout {
                                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(9); spacing: Theme.dp(6)
                                                                Text { text: locItem.modelData.label; color: locItem.isCur ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: locItem.isCur ? Font.Medium : Font.Normal }
                                                                Text { text: overlay.localeEnglishHint(locItem.modelData.code); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.fillWidth: true; elide: Text.ElideRight }
                                                                LucideIcon { visible: locItem.isCur; name: "check"; size: Theme.dp(13); strokeWidth: 2.2; color: Theme.blueAccent }
                                                            }
                                                            MouseArea { id: loMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Backend.locale = locItem.modelData.code; langPopup.close() } }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.translateTitle", "没有你的语言？"); hint: Theme.t("settings.translateSub", "你可以提一个小的 Pull Request 自己加上——或者直接告诉我，我来加。")
                                        UiBtn { label: Theme.t("settings.translateGuide", "翻译指南"); iconName: "book-open"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager-Qt/blob/main/docs/TRANSLATING.md") }
                                        UiBtn { label: Theme.t("settings.requestLanguage", "申请添加语言"); iconName: "message-square-plus"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager-Qt/issues/new") }
                                    }
                                }

                                SetCard {
                                    heading: Theme.t("settings.system", "系统")
                                    UiRow { title: Theme.t("settings.closeToTray", "关闭到托盘"); hint: Theme.t("settings.closeToTraySub", "关闭窗口后 FontManager 继续在托盘中运行。"); flashed: overlay.flashKey === "closeToTray"; UiToggle { checked: Backend.closeToTray; onToggled: function(n) { Backend.closeToTray = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.autostart", "开机自动启动"); iconName: "power"; hint: Theme.t("settings.autostartSub", "登录时启动 FontManager。"); flashed: overlay.flashKey === "autostart"; UiToggle { checked: Backend.autostart; onToggled: function(n) { Backend.autostart = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.startMinimized", "启动时最小化"); iconName: "minimize-2"; hint: Theme.t("settings.startMinimizedSub", "在托盘中启动，不打开窗口。"); flashed: overlay.flashKey === "startMinimized"; UiToggle { checked: Backend.startMinimized; onToggled: function(n) { Backend.startMinimized = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.restoreOnLaunch", "启动时恢复上次启用的字体"); hint: Theme.t("settings.restoreOnLaunchSub", "打开 FontManager 时，自动启用上次关闭时处于启用状态的字体"); flashed: overlay.flashKey === "restoreOnLaunch"; UiToggle { checked: Backend.restoreOnLaunch; onToggled: function(n) { Backend.restoreOnLaunch = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.focusAppAfterApply", "应用字体后自动切换至目标软件"); iconName: "external-link"; hint: Theme.t("settings.focusAppAfterApplySub", "将字体应用到 Photoshop、Illustrator 或 CorelDRAW 成功后，自动把窗口焦点切换到对应软件。"); flashed: overlay.flashKey === "focusAppAfterApply"; UiToggle { checked: Backend.focusAppAfterApply; onToggled: function(n) { Backend.focusAppAfterApply = n } } }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.quickbarHotkey", "速览快捷键"); iconName: "keyboard"; hint: Theme.t("settings.quickbarHotkeySub", "系统级快捷键，别的软件在前台也能用；点一下可以重新录制"); flashed: overlay.flashKey === "quickbarHotkey"
                                        Rectangle {
                                            id: hotkeyField; implicitWidth: Math.max(Theme.dp(132), hkTxt.implicitWidth + Theme.dp(24)); implicitHeight: Theme.dp(30); radius: Theme.dp(6)
                                            color: overlay.recordingHotkey ? Theme.e2 : Theme.e1; border.width: Theme.hairline(); border.color: overlay.recordingHotkey ? Theme.blueAccent : (hkMa.containsMouse ? Theme.borderHover : Theme.border)
                                            focus: overlay.recordingHotkey
                                            Keys.onPressed: function(event) {
                                                if (!overlay.recordingHotkey) return
                                                event.accepted = true
                                                if (event.key === Qt.Key_Escape) { overlay.recordingHotkey = false; return }
                                                var spec = overlay.keyToHotkeySpec(event)
                                                if (spec.length > 0) { overlay.recordingHotkey = false; Backend.quickbarHotkey = spec }
                                            }
                                            Text { id: hkTxt; anchors.centerIn: parent; text: overlay.recordingHotkey ? Theme.t("settings.quickbarHotkeyRecording", "请按下新的组合键…（Esc 取消）") : Backend.quickbarHotkey; color: overlay.recordingHotkey || hkMa.containsMouse ? Theme.textPrimary : Theme.textSecondary; font.family: overlay.recordingHotkey ? Theme.fontUi : Theme.fontMono; font.pixelSize: Theme.fs(11) }
                                            MouseArea { id: hkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { overlay.recordingHotkey = !overlay.recordingHotkey; if (overlay.recordingHotkey) hotkeyField.forceActiveFocus() } }
                                        }
                                        Text {
                                            visible: Backend.quickbarHotkey !== "Alt+`" && !overlay.recordingHotkey; text: Theme.t("settings.quickbarHotkeyReset", "恢复默认"); color: rstMa.containsMouse ? Theme.textPrimary : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.underline: true
                                            MouseArea { id: rstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.quickbarHotkey = "Alt+`" }
                                        }
                                    }
                                    UiRow { showDivider: true; title: Theme.t("settings.quickbarHotkeyOpens", "在完整界面按快捷键唤出速览"); hint: Theme.t("settings.quickbarHotkeyOpensSub", "关闭后，在完整界面按快捷键不再跳转到速览，只在速览内响应展开 / 收起"); flashed: overlay.flashKey === "quickbarHotkeyOpens"; UiToggle { checked: Backend.quickbarHotkeyOpens; onToggled: function(n) { Backend.quickbarHotkeyOpens = n } } }
                                }
                            }

                            // ═══ SECTION 2: 字体库 ═══
                            ColumnLayout {
                                visible: overlay.section === "library"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.library", "字体库")
                                    UiRow { title: Theme.t("settings.watch", "监视新字体"); iconName: "folder-sync"; hint: Theme.t("settings.watchSub", "被扫描的文件夹里新增或删掉字体文件时，自动重新扫描；关掉后要手动重新扫描才看得到变化。"); flashed: overlay.flashKey === "watch"; UiToggle { checked: Backend.watchEnabled; onToggled: function(n) { Backend.watchEnabled = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.autoActivate", "启用导入的字体"); hint: Theme.t("settings.autoActivateSub", "新导入的字体会立刻启用。超过 64 个的批量导入不自动启用——一次注册几千个字体要很久，界面会像卡住。"); flashed: overlay.flashKey === "autoActivate"; UiToggle { checked: Backend.autoActivateImports; onToggled: function(n) { Backend.autoActivateImports = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.watchedFolders", "监视的文件夹"); hint: Theme.t("settings.watchedFoldersSub", "这些文件夹里的字体会被扫描进来，但文件留在原地，不复制也不移动；原文件删掉后，这里也就看不到了。"); flashed: overlay.flashKey === "watchedFolders" }
                                    Repeater {
                                        model: Backend.extraDirs
                                        delegate: Rectangle {
                                            Layout.fillWidth: true; implicitHeight: Theme.dp(32); radius: Theme.dp(5); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(8)
                                                LucideIcon { name: "folder-open"; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: modelData; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10.5); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                UiBtn { iconName: "x"; iconSize: 12; btnHeight: 22; hPad: 3; ghost: true; danger: true; onClicked: Backend.removeExtraDir(modelData) }
                                            }
                                        }
                                    }
                                    UiBtn {
                                        Layout.fillWidth: true; dashed: true; iconName: "folder-open"; label: Theme.t("settings.addFolder", "添加文件夹…"); enabledBtn: !Backend.scanning
                                        onClicked: { var d = WinHelper.pickDirectory(overlay.hostWindow, Theme.t("settings.addFolderTitle", "添加要扫描的文件夹")); if (d) Backend.addExtraDir(d) }
                                    }
                                    Text { visible: Backend.scanning; text: Theme.t("settings.scanningFolders", "正在索引字体…"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                }

                                SetCard {
                                    id: libFolderCard
                                    heading: Theme.t("settings.libraryFolder", "字体库文件夹")
                                    readonly property bool customActive: Backend.libraryDirEnabled && Backend.libraryDirs.length > 0

                                    UiRow { title: Theme.t("settings.libraryFolder", "字体库文件夹"); iconName: "folder-open"; hint: Theme.t("settings.libraryFolderSub", "复制进字库的字体存放在这个文件夹；「监视的文件夹」里的字体只被扫描，不会被复制到这里。"); flashed: overlay.flashKey === "libraryFolder" }

                                    Rectangle {
                                        Layout.fillWidth: true; implicitHeight: Theme.dp(34); radius: Theme.dp(5); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border; opacity: libFolderCard.customActive ? 0.45 : 1.0
                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                                            Text { text: Theme.t("settings.libraryDefault", "默认"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            LucideIcon { name: "folder-open"; size: Theme.dp(13); color: defDirMa.containsMouse ? Theme.blueAccent : Theme.textTertiary }
                                            Text { text: Backend.defaultLibraryDir; color: defDirMa.containsMouse ? Theme.focusBlue : Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10.5); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                        }
                                        MouseArea { id: defDirMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: WinHelper.openPathInExplorer(Backend.defaultLibraryDir) }
                                        ToolTip.visible: defDirMa.containsMouse; ToolTip.delay: 350; ToolTip.text: Backend.defaultLibraryDir
                                    }

                                    UiRow {
                                        title: Theme.t("settings.libraryCustom", "使用自定义文件夹"); hint: Theme.t("settings.libraryCustomSub", "把字库放到别的盘或已有目录；切换后自动扫描新位置。")
                                        UiToggle { checked: Backend.libraryDirEnabled; onToggled: function(n) { Backend.libraryDirEnabled = n } }
                                        UiBtn {
                                            dashed: true; iconName: "folder-open"; label: Theme.t("settings.libraryAddFolder", "添加文件夹..."); enabledBtn: Backend.libraryDirs.length < 3
                                            hintText: Backend.libraryDirs.length >= 3 ? Theme.t("settings.libraryLimit", "最多保存 {count} 个字体库地址", { count: 3 }) : ""
                                            onClicked: { var dir = WinHelper.pickDirectory(overlay.hostWindow, Theme.t("settings.libraryFolderTitle", "选择字体库文件夹")); if (dir) Backend.addLibraryDir(dir) }
                                        }
                                    }

                                    Repeater {
                                        model: Backend.libraryDirs
                                        delegate: Rectangle {
                                            id: libRow; required property var modelData
                                            readonly property bool isCur: Backend.libraryDirEnabled && Backend.libraryDir === modelData
                                            Layout.fillWidth: true; implicitHeight: Theme.dp(36); radius: Theme.dp(5)
                                            color: isCur ? Theme.blueBg : Theme.e1; border.width: Theme.hairline(); border.color: isCur ? Theme.blueAccent : Theme.border; opacity: Backend.libraryDirEnabled ? 1.0 : 0.45
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                                                Item {
                                                    Layout.fillWidth: true; Layout.fillHeight: true
                                                    RowLayout {
                                                        anchors.fill: parent; spacing: Theme.dp(7)
                                                        LucideIcon { name: "folder-open"; size: Theme.dp(13); color: chMa2.containsMouse ? Theme.blueAccent : Theme.textTertiary }
                                                        Text { text: libRow.modelData; color: chMa2.containsMouse ? Theme.focusBlue : Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10.5); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                    }
                                                    MouseArea { id: chMa2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { var p = WinHelper.pickDirectory(overlay.hostWindow, Theme.t("settings.libraryChangeTitle", "选择新的字体库文件夹")); if (p && p !== libRow.modelData) Backend.changeLibraryDir(libRow.modelData, p) } }
                                                    ToolTip.visible: chMa2.containsMouse; ToolTip.delay: 350; ToolTip.text: Theme.t("settings.libraryChangeHint", "点击更换这个字体库的地址")
                                                }
                                                Rectangle {
                                                    visible: libRow.isCur; implicitHeight: Theme.dp(20); implicitWidth: Math.max(Theme.dp(42), curLbl.implicitWidth + Theme.dp(12)); radius: implicitHeight / 2; color: "transparent"; border.width: Theme.hairline(); border.color: Theme.blueAccent
                                                    Text { id: curLbl; anchors.centerIn: parent; text: Theme.t("settings.libraryCurrent", "当前"); color: Theme.blueAccent; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                                }
                                                UiBtn { visible: !libRow.isCur; label: Theme.t("settings.librarySwitch", "切换"); btnHeight: 24; hPad: 8; hintText: Theme.t("settings.librarySwitchHint", "点击切换到该字体库"); onClicked: Backend.switchLibraryDir(libRow.modelData) }
                                                UiBtn { iconName: "folder-open"; iconSize: 13; btnHeight: 24; hPad: 4; ghost: true; hintText: Theme.t("settings.libraryReveal", "打开这个文件夹"); onClicked: WinHelper.openPathInExplorer(libRow.modelData) }
                                                UiBtn { iconName: "x"; iconSize: 12; btnHeight: 24; hPad: 4; ghost: true; danger: true; hintText: Theme.t("settings.libraryRemove", "从列表移除（不删除文件）"); onClicked: Backend.removeLibraryDir(libRow.modelData) }
                                            }
                                        }
                                    }
                                }
                            }

                            // ═══ SECTION 3: 插件与集成 ═══
                            ColumnLayout {
                                visible: overlay.section === "integrations"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.api", "本地 API")
                                    headingHint: Theme.t("settings.apiSub", "给脚本、其他程序或 AI 智能体开一扇门：只监听本机 127.0.0.1，默认关闭。")
                                    UiRow {
                                        title: Theme.t("settings.apiOn", "开启本地 API")
                                        desc: Backend.apiRunning ? (Backend.apiRequestedPort > 0 && Backend.apiPort !== Backend.apiRequestedPort ? (Theme.t("settings.apiPortFallback", "{port} 被占用，已改用随机端口", { port: Backend.apiRequestedPort }) + " (" + Backend.apiPort + ")") : "127.0.0.1:" + Backend.apiPort) : Theme.t("settings.apiOff", "未开启：外部程序连不进来")
                                        flashed: overlay.flashKey === "api"
                                        UiToggle { checked: Backend.apiEnabled; onToggled: function(n) { Backend.apiEnabled = n } }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.apiPort", "端口"); iconName: "plug"; desc: Theme.t("settings.apiPortHint", "留空则自动挑一个空闲端口；改完立即生效"); flashed: overlay.flashKey === "apiPort"
                                        Rectangle {
                                            implicitWidth: Theme.dp(92); implicitHeight: Theme.dp(28); radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: portInput.activeFocus ? Theme.blueAccent : Theme.border
                                            Text { visible: portInput.text.length === 0; anchors.centerIn: parent; text: Theme.t("settings.apiPortAuto", "自动"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            TextInput {
                                                id: portInput; anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8)
                                                verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignHCenter; color: Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(11)
                                                validator: IntValidator { bottom: 0; top: 65535 }
                                                function currentPortText() { var p = Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort; return p > 0 ? String(p) : "" }
                                                Component.onCompleted: text = currentPortText()
                                                Connections { target: Backend; function onApiChanged() { if (!portInput.activeFocus) portInput.text = portInput.currentPortText() } }
                                                function commitPort() { var raw = text.trim(); var want = raw === "" ? 0 : parseInt(raw); var cur = Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort; if (want !== cur) Backend.setApiPort(want) }
                                                onAccepted: commitPort(); onActiveFocusChanged: if (!activeFocus) commitPort()
                                            }
                                        }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: Theme.t("settings.apiToken", "访问令牌"); iconName: "key-round"; desc: overlay.tokenVisible ? Backend.apiToken : overlay.maskToken(Backend.apiToken); flashed: overlay.flashKey === "apiToken"
                                        UiBtn { label: overlay.tokenVisible ? Theme.t("settings.apiHide", "隐藏") : Theme.t("settings.apiReveal", "显示"); onClicked: overlay.tokenVisible = !overlay.tokenVisible }
                                        UiBtn { label: Theme.t("settings.apiCopy", "复制"); onClicked: Backend.copyText(Backend.apiToken, Theme.t("toast.tokenCopied", "令牌已复制")) }
                                        UiBtn { label: Theme.t("settings.apiResetToken", "重置令牌"); onClicked: Backend.resetApiToken() }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: Theme.t("qt.settings.mcpTitle", "AI / MCP 一键接入"); iconName: "plug"
                                        desc: Theme.t("qt.settings.mcpDesc", "让 Claude / Cursor / Antigravity 自动识别版权、打标签与整理分组")
                                        UiBtn {
                                            label: Theme.t("qt.settings.mcpCopy", "复制 MCP 配置"); accent: true
                                            onClicked: {
                                                var cfg = {
                                                    mcpServers: {
                                                        fontmanager: {
                                                            command: "node",
                                                            args: [Backend.mcpScriptPath],
                                                            env: {
                                                                ZFM_API_JSON: Backend.apiJsonPath
                                                            }
                                                        }
                                                    }
                                                }
                                                Backend.copyText(JSON.stringify(cfg, null, 2), Theme.t("qt.settings.mcpCopied", "已复制 MCP 配置 JSON，粘贴到 AI 客户端即可使用"))
                                            }
                                        }
                                        UiBtn { label: Theme.t("qt.settings.revealApiJson", "定位 api.json"); onClicked: WinHelper.openPathInExplorer(Backend.apiJsonPath) }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: Theme.t("settings.apiDangerous", "允许危险操作"); hint: Theme.t("settings.apiDangerousSub", "启用 / 停用 / 重扫、导入字体包、应用快照这类会改字体库或系统字体状态的操作，默认一律拒绝。打开后还要在下面单独勾选「谁能做」。"); flashed: overlay.flashKey === "apiDangerous"
                                        UiToggle { checked: Backend.apiDangerous; onToggled: function(n) { Backend.apiDangerous = n } }
                                    }
                                    ColumnLayout {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0 && Backend.apiDangerous
                                        Layout.fillWidth: true; Layout.leftMargin: Theme.dp(4); Layout.rightMargin: Theme.dp(4); spacing: Theme.dp(6)
                                        Text { text: Theme.t("settings.apiDangerousAllow", "允许谁做重大操作"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium }
                                        Repeater {
                                            model: {
                                                var _r = Theme.localeRev
                                                var list = [{ id: "api", name: Theme.t("settings.apiClientApi", "本地 API（脚本）") }, { id: "mcp", name: Theme.t("settings.apiClientMcp", "MCP") }]
                                                var allow = Backend.apiDangerousAllow || []
                                                for (var i = 0; i < allow.length; i++) { var low = String(allow[i]).trim().toLowerCase(); if (low.indexOf("api:") === 0 || low.indexOf("mcp:") === 0) list.push({ id: low, name: low }) }
                                                return list
                                            }
                                            delegate: RowLayout {
                                                id: allowItem; required property var modelData
                                                readonly property bool allowed: (Backend.apiDangerousAllow || []).some(function(x) { return String(x).toLowerCase() === modelData.id.toLowerCase() })
                                                Layout.fillWidth: true; spacing: Theme.dp(8)
                                                Rectangle {
                                                    implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); radius: Theme.dp(3)
                                                    color: allowItem.allowed ? Theme.blueAccent : "transparent"; border.width: Theme.hairline(); border.color: allowItem.allowed ? Theme.blueAccent : Theme.borderHover
                                                    LucideIcon { visible: allowItem.allowed; anchors.centerIn: parent; name: "check"; size: Theme.dp(11); strokeWidth: 2.5; color: "#ffffff" }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Backend.setApiDangerousAllow(allowItem.modelData.id, !allowItem.allowed) }
                                                }
                                                Text { text: allowItem.modelData.name; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Backend.setApiDangerousAllow(allowItem.modelData.id, !allowItem.allowed) } }
                                                Text { text: allowItem.modelData.id; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                                Item { Layout.fillWidth: true }
                                            }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: Theme.dp(8)
                                            Rectangle {
                                                Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: allowIn.activeFocus ? Theme.blueAccent : Theme.border
                                                Text { visible: allowIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: Theme.dp(9); text: Theme.t("settings.apiClientAddHint", "mcp:claude"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                                TextInput { id: allowIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(9); verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); onAccepted: addClientBtn.clicked() }
                                            }
                                            UiBtn { id: addClientBtn; label: Theme.t("settings.apiClientAdd", "添加"); onClicked: { var cid = allowIn.text.trim().toLowerCase(); if (/^(api|mcp):[a-z0-9._-]+$/.test(cid)) { Backend.setApiDangerousAllow(cid, true); allowIn.text = "" } } }
                                        }
                                        Text { text: Theme.t("settings.apiDangerousAllowHint", "勾 api / mcp = 这一类全部允许（含带名字的）；想只放行某一个，就按 mcp:名字 单独添加。"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    }
                                }

                                SetCard {
                                    heading: Theme.t("settings.plugins", "插件"); headingHint: Theme.t("settings.pluginsSub", "插件是独立程序，崩了不影响本软件；通信只走本地 API 与标准输入输出。")
                                    UiRow {
                                        title: Backend.installedPlugins.length === 0 ? Theme.t("qt.settings.noPlugins", "尚未安装插件") : Theme.t("settings.pluginsCount", "已安装 {count} 个插件", { count: Backend.installedPlugins.length })
                                        desc: Theme.t("settings.pluginsTrust", "插件以你的用户权限在独立进程中运行，可以读写你有权访问的所有文件。请只安装你信任的插件。")
                                        flashed: overlay.flashKey === "plugins"
                                        UiBtn { dashed: true; iconName: "refresh-cw"; label: Theme.t("settings.pluginsRefresh", "重新扫描"); onClicked: Backend.refreshPlugins() }
                                        UiBtn { dashed: true; iconName: "folder-open"; label: Theme.t("settings.pluginsOpenDir", "打开插件目录"); onClicked: WinHelper.openPathInExplorer(Backend.pluginsDir) }
                                    }
                                    Repeater {
                                        model: Backend.installedPlugins
                                        delegate: Rectangle {
                                            id: plugRow; required property var modelData
                                            Layout.fillWidth: true; implicitHeight: Theme.dp(44); radius: Theme.dp(7); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(8)
                                                ColumnLayout {
                                                    Layout.fillWidth: true; spacing: Theme.dp(1)
                                                    RowLayout { spacing: Theme.dp(6); Text { text: plugRow.modelData.name || plugRow.modelData.id; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium } Text { text: "v" + (plugRow.modelData.version || "0.0.0"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) } }
                                                    Text { visible: !!(plugRow.modelData.description); text: plugRow.modelData.description || ""; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true }
                                                }
                                                UiBtn { iconName: "folder-open"; iconSize: 13; btnHeight: 24; hPad: 4; ghost: true; onClicked: WinHelper.openPathInExplorer(plugRow.modelData.dir) }
                                            }
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("side.pluginCenter", "插件中心"); iconName: "puzzle"; desc: "github.com/706972745/Manager-Workshop"
                                        hint: Theme.t("qt.settings.pluginCenterQtHint", "Qt 原生轻量版不含 WebView2，因此不内嵌网页版插件中心；你仍可从 GitHub 下载社区插件并放入插件目录或通过本地 HTTP API 接入。")
                                        UiBtn { label: Theme.t("qt.settings.visitWorkshop", "访问社区仓库"); iconName: "puzzle"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/706972745/Manager-Workshop") }
                                    }
                                }

                                SetCard {
                                    heading: Theme.t("settings.affinity", "Affinity by Canva 自动启用"); headingHint: Theme.t("settings.affinityHelp", "需要 Affinity 3.2+，并在“设置 > Model Context Protocol”中启用（之后请重启）。")
                                    UiRow {
                                        title: Theme.t("settings.affinityConnection", "连接"); flashed: overlay.flashKey === "affinity"
                                        desc: !Backend.affinityEnabled ? Theme.t("settings.affinityDisabled", "已停用") : (Backend.affinityStatus && Backend.affinityStatus.reachable ? (Theme.t("settings.affinityOnline", "在线") + (Backend.affinityStatus.version ? (" · " + Backend.affinityStatus.version) : "") + " · " + Theme.tp("settings.affinityDocs", Backend.affinityStatus.docCount || 0, "{count} 个打开的文档")) : ((Backend.affinityStatus && Backend.affinityStatus.error) ? (Theme.t("settings.affinityOffline", "离线") + " · " + Backend.affinityStatus.error) : Theme.t("settings.affinityOffline", "离线")))
                                        Rectangle { implicitWidth: Theme.dp(9); implicitHeight: Theme.dp(9); radius: width / 2; color: Backend.affinityEnabled && Backend.affinityStatus && Backend.affinityStatus.reachable ? Theme.activeGreen : Theme.expiryRed }
                                    }
                                    UiRow { showDivider: true; title: Theme.t("settings.affinityEnable", "启用"); hint: Theme.t("settings.affinityEnableSub", "为打开的文档自动启用字体"); UiToggle { checked: Backend.affinityEnabled; onToggled: function(n) { Backend.affinityEnabled = n } } }
                                    UiRow { showDivider: true; title: Theme.t("settings.affinityDeactivate", "退出时停用"); hint: Theme.t("settings.affinityDeactivateSub", "Affinity 关闭时关闭会话字体"); UiToggle { checked: Backend.affinityDeactivateOnQuit; onToggled: function(n) { Backend.affinityDeactivateOnQuit = n } } }
                                }

                                SetCard {
                                    heading: Theme.t("settings.online", "在线字体浏览器")
                                    headingHint: Theme.t("settings.onlineHelp", "在你打开“在线”栏目之前不会发送任何内容。你的字体库永远不会被上传。字体来自 google/fonts 仓库，并附带许可证文本。") + "\n" + Theme.t("settings.onlineHosts", "仅在你搜索或下载时连接 api.fontsource.org 和 raw.githubusercontent.com")
                                    UiRow { title: Theme.t("settings.onlineEnable", "浏览并下载免费字体"); iconName: "cloud"; hint: Theme.t("settings.onlineEnableSub", "搜索开放许可字体目录，并将字体添加到你的字体库"); flashed: overlay.flashKey === "online"; UiToggle { checked: Backend.onlineFontsEnabled; onToggled: function(n) { Backend.onlineFontsEnabled = n } } }
                                }
                            }

                            // ═══ SECTION 4: 库数据 ═══
                            ColumnLayout {
                                visible: overlay.section === "data"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.libraryData", "库数据")
                                    UiRow {
                                        title: Theme.t("settings.curation", "标签、分组、备注与版权"); iconName: "database-backup"
                                        hint: Theme.t("settings.curationSub", "导出内容：标签（含颜色、标签分组、标签到期日）、字体分组（含单字重成员）、收藏与评分、备注、手动版权与到期日期。只含当前字体库里的字体，机器上其它字体库与监视文件夹的数据不会混进来；快照不在这里，它单独导入导出").replace(/\*\*/g, "")
                                        desc: Backend.exportFonts && Backend.lastPackAt.length > 0 ? Theme.t("settings.lastPackAt", "最近导出字体文件：{date}", { date: Backend.lastPackAt }) : ""
                                        flashed: overlay.flashKey === "curation"
                                        UiBtn {
                                            label: Theme.t("settings.export", "导出…"); iconName: "file-up"; enabledBtn: !Backend.busy
                                            onClicked: {
                                                if (Backend.exportFonts) {
                                                    var dstPack = WinHelper.pickSaveFile(overlay.hostWindow, Theme.t("settings.exportPackTitle", "导出整包"), "ZFonts-" + overlay.todayYmd() + ".P-FontManager", "FontManager (*.P-FontManager)", "*.P-FontManager")
                                                    if (dstPack) { Backend.recordExportPackNow(); Backend.exportLibraryPack(dstPack) }
                                                } else {
                                                    var dstData = WinHelper.pickSaveFile(overlay.hostWindow, Theme.t("settings.exportDataTitle", "导出库数据"), "fontmanager-library.D-FontManager", "FontManager (*.D-FontManager);;JSON (*.json)", "*.D-FontManager")
                                                    if (dstData) Backend.exportCurationJson(dstData)
                                                }
                                            }
                                        }
                                        UiBtn {
                                            label: Theme.t("settings.import", "导入…"); iconName: "folder-open"; enabledBtn: !Backend.busy
                                            onClicked: {
                                                var src = WinHelper.pickOpenFile(overlay.hostWindow, Theme.t("settings.importDataTitle", "导入库数据"), "FontManager (*.P-FontManager *.S-FontManager *.D-FontManager *.L-FontManager *.json)", "*.P-FontManager;*.S-FontManager;*.D-FontManager;*.L-FontManager;*.json")
                                                if (src) Backend.importLibraryAuto(src)
                                            }
                                        }
                                    }
                                    RowLayout {
                                        Layout.leftMargin: Theme.dp(4); spacing: Theme.dp(7)
                                        Rectangle {
                                            implicitWidth: Theme.dp(14); implicitHeight: Theme.dp(14); radius: Theme.dp(3)
                                            color: Backend.exportFonts ? Theme.blueAccent : "transparent"; border.width: Theme.hairline(); border.color: Backend.exportFonts ? Theme.blueAccent : Theme.borderHover
                                            LucideIcon { visible: Backend.exportFonts; anchors.centerIn: parent; name: "check"; size: Theme.dp(10); strokeWidth: 2.5; color: "#ffffff" }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Backend.exportFonts = !Backend.exportFonts }
                                        }
                                        Text {
                                            text: Theme.t("settings.exportPackToggle", "同时导出字体文件"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium
                                            MouseArea { id: expChkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.exportFonts = !Backend.exportFonts }
                                            ToolTip.visible: expChkMa.containsMouse; ToolTip.delay: 350; ToolTip.text: Theme.t("settings.exportPackHint", "勾选后导出 .P-FontManager 整包：整理数据 + 字库里的字体（不含系统字体），换台电脑导入即可连字体一起恢复。")
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.dedupe", "与系统重复的字体"); flashed: overlay.flashKey === "dedupe"
                                        hint: Theme.t("settings.dedupeSub", "系统里已经装好的字体，字体库又收了一份时，列表里会出现两个同名字族、样式数也会翻倍。") + "\n" + Theme.t("settings.dedupeWhy", "归置只挪位置、不删文件：移到「_重复字体」目录后不再扫描和显示，需要时去那个目录就能拿回来。") + "\n" + Theme.t("settings.dedupeRule", "判定标准：文件里每个字重系统都有、且与系统那份逐字节完全相同，才会被挪走；同名但版本不同的会保留。")
                                    }
                                    Flow {
                                        Layout.fillWidth: true; Layout.leftMargin: Theme.dp(4); Layout.bottomMargin: Theme.dp(6); spacing: Theme.dp(8)
                                        UiBtn { label: Theme.t("settings.dedupePreview", "预览"); enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(true) }
                                        UiBtn { label: Theme.t("settings.dedupeRun", "立即归置"); enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(false) }
                                        UiBtn { label: Theme.t("settings.dedupeRestore", "还原归置"); enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.restoreSystemDeduped() }
                                        UiBtn { label: Theme.t("qt.settings.fullDedupe", "全库查重…"); hintText: Theme.t("qt.dup.title", "字体重复检测与清理"); onClicked: overlay.openDuplicates() }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.labelResync", "按证据重算目录名"); iconName: "folder-sync"; flashed: overlay.flashKey === "labelResync"
                                        hint: Theme.t("settings.labelResyncSub", "按字体自带的版权信息，重新核对字族目录名里的（商用免费 / 商用需授权）后缀。先预演，确认后才改名。") + "\n" + Theme.t("settings.labelResyncWhy", "目录名不再当证据用：以前写进去的结论会被读回来，一次误判就永远改不掉。")
                                        UiBtn { label: Theme.t("settings.labelResyncOpen", "检查并重算"); enabledBtn: !Backend.scanning && !Backend.labelResyncBusy; onClicked: { overlay.resyncDialogOpen = true; Backend.runLabelResync(true) } }
                                    }
                                }
                            }

                            // ═══ SECTION 5: 外观 ═══
                            ColumnLayout {
                                visible: overlay.section === "appearance"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.appearance", "外观")
                                    UiRow {
                                        title: Theme.t("settings.theme", "主题"); iconName: "sun-moon"; hint: Theme.t("settings.themeSub", "同样的质感，不同的光线——“系统”跟随你的桌面设置"); flashed: overlay.flashKey === "theme"
                                        UiSeg {
                                            value: Backend.themePref
                                            options: { var _r = Theme.localeRev; return [{ id: "light", label: Theme.t("theme.light", "浅色") }, { id: "dark", label: Theme.t("theme.dark", "深色") }, { id: "system", label: Theme.t("theme.system", "系统") }] }
                                            onPicked: function(v) { Backend.themePref = v }
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.frameGlowMain", "主界面边框颜色"); iconName: "palette"; hint: Theme.t("settings.frameGlowSub", "主界面和速览四周那圈 1px 边框的颜色，宝蓝是软件的默认色"); flashed: overlay.flashKey === "frameGlowMain"
                                        GlowPicker { value: Backend.frameGlow; onPicked: function(v) { Backend.frameGlow = v } }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.frameGlowQuick", "速览边框颜色"); iconName: "palette"; flashed: overlay.flashKey === "frameGlowQuick"
                                        GlowPicker { value: Backend.frameGlowQuick; onPicked: function(v) { Backend.frameGlowQuick = v } }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.motion", "动态效果"); iconName: "eye"; hint: Theme.t("settings.reduceMotionSub", "无论系统设置如何，都用快速淡入淡出代替弹性动画"); flashed: overlay.flashKey === "motion"
                                        UiSeg {
                                            value: Backend.reduceMotion ? "reduced" : "system"
                                            options: { var _r = Theme.localeRev; return [{ id: "system", label: Theme.t("settings.motionSystem", "跟随系统") }, { id: "reduced", label: Theme.t("settings.motionReduced", "减少") }] }
                                            onPicked: function(v) { Backend.reduceMotion = (v === "reduced") }
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.reduceTransparency", "减少透明度"); iconName: "eye"; hint: Theme.t("settings.reduceTransparencySub", "用不透明面板取代毛玻璃效果——更易阅读，对老显卡的负担也小得多"); flashed: overlay.flashKey === "reduceTransparency"
                                        UiToggle { checked: Backend.reduceTransparency; onToggled: function(n) { Backend.reduceTransparency = n } }
                                    }
                                    UiRow {
                                        showDivider: true; title: Theme.t("settings.uiScale", "界面缩放"); iconName: "scaling"; flashed: overlay.flashKey === "uiScale"
                                        desc: Backend.uiScalePref <= 0.1 ? Theme.t("settings.uiScaleAutoSub", "已根据你的屏幕调整——当前为 {percent}%", { percent: Math.round(Theme.uiScale * 100) }) : Theme.t("settings.uiScaleSub", "整体界面的绘制大小")
                                    }
                                    UiSeg {
                                        Layout.fillWidth: true; fillWidth: true
                                        value: Backend.uiScalePref <= 0.1 ? "auto" : String(Math.round(Backend.uiScalePref * 100))
                                        options: { var _r = Theme.localeRev; return [{ id: "auto", label: Theme.t("settings.uiScaleAuto", "自动") }, { id: "80", label: "80%" }, { id: "90", label: "90%" }, { id: "100", label: "100%" }, { id: "110", label: "110%" }, { id: "125", label: "125%" }] }
                                        onPicked: function(v) { Backend.uiScalePref = (v === "auto") ? 0.0 : (parseInt(v) / 100.0) }
                                    }
                                }

                                SetCard {
                                    heading: Theme.t("settings.sound", "声音")
                                    UiRow {
                                        title: Theme.t("settings.interfaceSounds", "界面音效"); iconName: "volume-2"; hint: Theme.t("settings.interfaceSoundsSub", "为开关和通知提供轻柔的合成音效"); flashed: overlay.flashKey === "sound"
                                        UiSeg {
                                            value: Backend.soundLevel
                                            options: { var _r = Theme.localeRev; return [{ id: "off", label: Theme.t("sound.off", "关闭") }, { id: "subtle", label: Theme.t("sound.subtle", "轻微") }, { id: "on", label: Theme.t("sound.on", "开启") }] }
                                            onPicked: function(v) { Backend.soundLevel = v }
                                        }
                                    }
                                }

                                SetCard {
                                    heading: Theme.t("settings.autoTag", "自动标签")
                                    UiRow {
                                        title: Theme.t("settings.autoTag", "自动标签"); iconName: "sparkles"; hint: Theme.t("settings.autoTagSub", "按字族名、PANOSE 与 OS/2 分类推导。绝不写进你自己的标签；你删掉或否决过的也不会再出现。"); flashed: overlay.flashKey === "autoTag"
                                        desc: Backend.autoTagEnabled ? Theme.t("qt.settings.autoTagOn", "已启用 · 当前字库共 {count} 个字族", { count: Backend.totalFamilies }) : Theme.t("settings.autoTagStatsOff", "已关闭 —— 只用你自己打的标签")
                                        UiToggle { checked: Backend.autoTagEnabled; onToggled: function(n) { Backend.autoTagEnabled = n } }
                                    }
                                }
                            }

                            // ═══ SECTION 6: 更新与关于 ═══
                            ColumnLayout {
                                visible: overlay.section === "update"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: Theme.t("settings.update", "更新")
                                    UiRow {
                                        title: Theme.t("settings.updateAuto", "自动检查更新"); desc: Theme.t("settings.updateCurrent", "当前版本") + " · v" + Backend.version + " · " + Theme.t("settings.updateAutoSub", "每天最多向 GitHub 发一次匿名请求，不含任何字体或本机信息。"); flashed: overlay.flashKey === "updateAuto"
                                        UiToggle { checked: Backend.updateCheckAuto; onToggled: function(n) { Backend.updateCheckAuto = n } }
                                    }
                                    UiRow {
                                        title: Theme.t("qt.update.modeTitle", "更新方式")
                                        desc: Backend.updateMode === "auto"
                                            ? Theme.t("qt.update.modeAutoDesc", "发现新版本后在后台自动下载并校验 SHA-256；可一键重启静默安装，或在退出软件时自动完成更新。")
                                            : Theme.t("qt.update.modeManualDesc", "发现新版本后仅提示，点击「下载安装包」并校验通过后，由你手动运行安装向导完成更新。")
                                        flashed: overlay.flashKey === "updateMode"
                                        UiSeg {
                                            enabledSeg: Backend.updatePhase !== "installing"
                                            options: {
                                                var _r = Theme.localeRev
                                                return [
                                                    { id: "auto", label: Theme.t("qt.update.modeAuto", "后台自动静默更新") },
                                                    { id: "manual", label: Theme.t("qt.update.modeManual", "下载安装包手动更新") }
                                                ]
                                            }
                                            value: Backend.updateMode
                                            onPicked: function(id) { Backend.updateMode = id }
                                        }
                                    }
                                    Flow {
                                        Layout.leftMargin: Theme.dp(4); Layout.fillWidth: true; spacing: Theme.dp(8)
                                        UiBtn {
                                            label: Backend.checkingUpdate ? Theme.t("settings.updateChecking", "正在检查…") : Theme.t("settings.updateCheck", "检查更新")
                                            iconName: "refresh-cw"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: Theme.t("qt.update.checkHint", "向 GitHub 查询最新版本与安装包 SHA-256 校验信息。")
                                            onClicked: Backend.checkForUpdate(true, false)
                                        }
                                        UiBtn {
                                            visible: Backend.updateAvailable && Backend.updateMode === "auto" && Backend.canAutoInstall && Backend.hasSetupAsset
                                            accent: true
                                            label: Backend.updatePhase === "installing" ? Theme.t("qt.update.btnInstalling", "正在安装…")
                                                : Backend.updatePhase === "ready" ? Theme.t("qt.update.btnRestartInstall", "立即静默更新并重启")
                                                : (Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying") ? Theme.t("qt.update.btnBgDownloading", "后台下载中…")
                                                : Theme.t("qt.update.btnDownloadSilent", "下载并静默更新")
                                            iconName: Backend.updatePhase === "ready" ? "refresh-cw" : "download"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: Theme.t("qt.update.silentHint", "通过 SHA-256 校验后静默覆盖更新并自动重启 FontManager。")
                                            onClicked: Backend.installUpdateNow()
                                        }
                                        UiBtn {
                                            visible: Backend.updateAvailable && (Backend.updateMode === "manual" || !Backend.canAutoInstall) && Backend.hasSetupAsset
                                            accent: true
                                            label: Backend.updatePhase === "ready" ? Theme.t("qt.update.btnRunSetup", "运行安装包")
                                                : (Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying") ? Theme.t("qt.update.btnBgDownloading", "后台下载中…")
                                                : Theme.t("qt.update.btnDownloadSetup", "下载安装包")
                                            iconName: "download"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: Backend.updatePhase === "ready" ? Theme.t("qt.update.manualRunHint", "启动已校验的图形化安装向导手动更新。") : Theme.t("qt.update.manualDlHint", "下载官方安装包并自动校验 SHA-256（支持国内备用加速通道）。")
                                            onClicked: {
                                                if (Backend.updatePhase === "ready") Backend.launchDownloadedInstaller()
                                                else Backend.downloadUpdate(false)
                                            }
                                        }
                                        UiBtn {
                                            visible: Backend.updatePhase === "ready" && Backend.updateDownloadedPath.length > 0
                                            label: Theme.t("qt.update.btnOpenFolder", "打开所在目录")
                                            iconName: "folder-open"
                                            enabledBtn: Backend.updatePhase !== "installing"
                                            onClicked: WinHelper.openPathInExplorer(Backend.updateDownloadedPath)
                                        }
                                        UiBtn {
                                            label: Theme.t("settings.updateDownload", "打开发布页")
                                            trailingIcon: "arrow-up-right"
                                            onClicked: WinHelper.openExternalUrl(Backend.updateUrl.length > 0 ? Backend.updateUrl : "https://github.com/LLLEIHH/FontManager-Qt/releases")
                                        }
                                        Text {
                                            visible: Backend.updateAvailable || Backend.latestVersion.length > 0
                                            height: Theme.dp(28); verticalAlignment: Text.AlignVCenter
                                            text: Backend.updateAvailable ? Theme.t("settings.updateAvailable", "有新版本 {latest}", { latest: "v" + Backend.latestVersion }) : Theme.t("settings.updateLatest", "已是最新版本")
                                            color: Backend.updateAvailable ? Theme.activeGreen : Theme.textTertiary
                                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Backend.updateAvailable ? Font.Medium : Font.Normal
                                        }
                                    }

                                    // Download / verify / install progress bar
                                    Rectangle {
                                        visible: Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying" || Backend.updatePhase === "installing"
                                        Layout.fillWidth: true; implicitHeight: progCol.implicitHeight + Theme.dp(16)
                                        radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                        ColumnLayout {
                                            id: progCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(8); spacing: Theme.dp(6)
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: Theme.dp(6)
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: Backend.updatePhase === "verifying" ? Theme.t("qt.update.progVerifying", "正在校验安装包 SHA-256 完整性…")
                                                        : Backend.updatePhase === "installing" ? Theme.t("qt.update.progInstalling", "正在启动静默安装 v{version}，软件将自动重启…", { version: Backend.latestVersion })
                                                        : (Backend.updateTotalBytes > 0
                                                            ? Theme.t("qt.update.progDownloading", "正在下载安装包… {percent}%（{done} / {total}）", { percent: Backend.updateProgressPercent, done: overlay.fmtMb(Backend.updateDownloadedBytes), total: overlay.fmtMb(Backend.updateTotalBytes) })
                                                            : (Backend.updateDownloadedBytes > 0 ? Theme.t("qt.update.progDownloadingUnknown", "正在下载安装包… {done}", { done: overlay.fmtMb(Backend.updateDownloadedBytes) }) : Theme.t("qt.update.progConnect", "正在连接下载通道（支持国内备用镜像）…")))
                                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                                }
                                                Text {
                                                    visible: Backend.updatePhase === "downloading" && Backend.updateTotalBytes > 0
                                                    text: Backend.updateProgressPercent + "%"
                                                    color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(11); font.weight: Font.Medium
                                                }
                                            }
                                            Rectangle {
                                                id: progTrack
                                                Layout.fillWidth: true; implicitHeight: Theme.dp(4); radius: Theme.dp(2); color: Theme.e3; clip: true
                                                readonly property bool indeterminate: Backend.updatePhase === "downloading" && Backend.updateTotalBytes <= 0
                                                Rectangle {
                                                    id: progBar
                                                    height: parent.height; radius: parent.radius
                                                    width: (Backend.updatePhase === "verifying" || Backend.updatePhase === "installing")
                                                        ? progTrack.width
                                                        : (progTrack.indeterminate
                                                            ? Math.max(Theme.dp(48), Math.round(progTrack.width * 0.32))
                                                            : Math.max(Theme.dp(8), Math.round(progTrack.width * Math.max(0, Math.min(100, Backend.updateProgressPercent)) / 100.0)))
                                                    x: progTrack.indeterminate && Theme.reduceMotion ? Math.round((progTrack.width - width) / 2) : 0
                                                    color: Theme.focusBlue
                                                    Behavior on width { enabled: !progTrack.indeterminate; NumberAnimation { duration: Theme.motionBase; easing.type: Easing.OutCubic } }
                                                    SequentialAnimation on x {
                                                        running: progTrack.visible && progTrack.indeterminate && !Theme.reduceMotion
                                                        loops: Animation.Infinite
                                                        NumberAnimation { from: -progBar.width; to: progTrack.width; duration: 1150; easing.type: Easing.InOutQuad }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Ready state notice
                                    Rectangle {
                                        visible: Backend.updatePhase === "ready" && Backend.updateAvailable
                                        Layout.fillWidth: true; implicitHeight: readyRow.implicitHeight + Theme.dp(14)
                                        radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.activeGreen
                                        RowLayout {
                                            id: readyRow; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(7); spacing: Theme.dp(8)
                                            LucideIcon { name: "check"; size: Theme.dp(14); color: Theme.activeGreen; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(1) }
                                            Text {
                                                Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.4
                                                text: Backend.updateAutoSilentPending
                                                    ? Theme.t("qt.update.readyAuto", "新版本 v{version} 已在后台下载并校验通过。点击上方「立即静默更新并重启」可马上更新；若暂不重启，退出 FontManager 时也将自动完成静默安装。", { version: Backend.latestVersion })
                                                    : Theme.t("qt.update.readyManual", "新版本 v{version} 安装包已下载并完成 SHA-256 校验，点击「运行安装包」即可按向导手动更新。", { version: Backend.latestVersion })
                                                color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                            }
                                        }
                                    }

                                    // Auto-install unavailable notice (portable / system / offline)
                                    Rectangle {
                                        visible: Backend.updateAvailable && !Backend.canAutoInstall && overlay.blockedHint(Backend.updateBlockedReason).length > 0
                                        Layout.fillWidth: true; implicitHeight: blkRow.implicitHeight + Theme.dp(14)
                                        radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                        RowLayout {
                                            id: blkRow; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(7); spacing: Theme.dp(8)
                                            LucideIcon { name: "info"; size: Theme.dp(14); color: Theme.textSecondary; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(1) }
                                            Text {
                                                Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.4
                                                text: overlay.blockedHint(Backend.updateBlockedReason)
                                                color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                            }
                                        }
                                    }

                                    // Error notice
                                    Rectangle {
                                        visible: Backend.updateError.length > 0 && Backend.updatePhase !== "downloading" && Backend.updatePhase !== "verifying" && Backend.updatePhase !== "installing"
                                        Layout.fillWidth: true; implicitHeight: errRow.implicitHeight + Theme.dp(14)
                                        radius: Theme.dp(6); color: Theme.redBg; border.width: Theme.hairline(); border.color: Theme.expiryRed
                                        RowLayout {
                                            id: errRow; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(7); spacing: Theme.dp(8)
                                            LucideIcon { name: "alert-triangle"; size: Theme.dp(14); color: Theme.expiryRed; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(1) }
                                            Text {
                                                Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.4
                                                text: Backend.updateError
                                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: Backend.updateNotes.length > 0; Layout.fillWidth: true
                                        implicitHeight: Math.min(Theme.dp(180), notesTxt.implicitHeight + Theme.dp(16))
                                        radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border; clip: true
                                        Flickable {
                                            anchors.fill: parent; anchors.margins: Theme.dp(8)
                                            contentWidth: width; contentHeight: notesTxt.implicitHeight; clip: true
                                            boundsBehavior: Flickable.StopAtBounds
                                            ScrollBar.vertical: UiScrollBar {}
                                            Text { id: notesTxt; width: parent.width; text: Backend.updateNotes; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); wrapMode: Text.Wrap; lineHeight: 1.45 }
                                        }
                                    }
                                }
                                Text { Layout.leftMargin: Theme.dp(4); text: "FontManager v" + Backend.version + " · GPL-3.0 · " + Theme.t("settings.footerNote", "字体始终留在你的电脑上"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                            }
                        }
                    }
                }

                // Footer (`.set-foot`)
                Item {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(52)
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: Theme.hairline(); color: Theme.border }
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(18); anchors.rightMargin: Theme.dp(18); spacing: Theme.dp(10)
                        Text { text: Theme.t("settings.instantApply", "所有改动即时生效，不需要点保存"); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                        UiBtn { label: Theme.t("settings.done", "完成"); primary: true; hPad: 14; onClicked: { overlay.recordingHotkey = false; overlay.closeRequested() } }
                    }
                }
            }
        }

        // Draw crisp rounded perimeter border above both columns so inner fills never obscure corners
        Rectangle {
            anchors.fill: parent
            z: 5
            radius: modalCard.radius
            color: "transparent"
            border.width: Theme.hairline()
            border.color: Theme.borderHover
        }
    }

    // ══════════ LABEL RESYNC SUB-DIALOG ══════════
    Rectangle {
        visible: overlay.resyncDialogOpen; anchors.fill: parent; color: Theme.scrim; z: 10
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onClicked: { if (!Backend.labelResyncBusy) overlay.resyncDialogOpen = false } onWheel: function(w) { w.accepted = true } }
        Rectangle {
            id: resyncCard
            anchors.centerIn: parent; anchors.verticalCenterOffset: -Theme.dp(14)
            width: Math.min(parent.width - Theme.dp(48), Theme.dp(460)); implicitHeight: resyncCol.implicitHeight + Theme.dp(32)
            radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: resyncCard.radius; anchors.rightMargin: resyncCard.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(5); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: resyncCard.radius; color: Theme.shadowDeep }
            MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }
            ColumnLayout {
                id: resyncCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(16); spacing: Theme.dp(12)
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(8)
                    LucideIcon { name: "folder-sync"; size: Theme.dp(15); color: Theme.focusBlue }
                    Text { text: Theme.t("settings.labelResync", "按证据重算目录名"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold; Layout.fillWidth: true }
                    UiBtn { iconName: "x"; ghost: true; btnHeight: 24; hPad: 0; iconSize: 12; enabledBtn: !Backend.labelResyncBusy; onClicked: overlay.resyncDialogOpen = false }
                }
                Text {
                    text: Backend.labelResyncBusy ? Theme.t("labelResync.loading", "正在检查字体库…")
                        : (Backend.labelResyncReport && Backend.labelResyncReport.checked !== undefined
                            ? Theme.t(Backend.labelResyncReport.dryRun ? "qt.settings.resyncPreview" : "qt.settings.resyncDone",
                                "已检查 {checked} 个目录 · 变更 {changed} · 不变 {unchanged} · 无明确证据 {noEvidence}",
                                {
                                    checked: Backend.labelResyncReport.checked || 0,
                                    changed: Backend.labelResyncReport.changed || 0,
                                    unchanged: Backend.labelResyncReport.unchanged || 0,
                                    noEvidence: Backend.labelResyncReport.noEvidence || 0
                                })
                            : Theme.t("labelResync.intro", "只改「证据明确」的目录；判不出来的保持原名不动。"))
                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Rectangle {
                    visible: !!(Backend.labelResyncReport && Backend.labelResyncReport.samples && Backend.labelResyncReport.samples.length > 0)
                    Layout.fillWidth: true; implicitHeight: Math.min(Theme.dp(140), sampleCol.implicitHeight + Theme.dp(12)); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border; clip: true
                    Flickable {
                        anchors.fill: parent; anchors.margins: Theme.dp(6); contentWidth: width; contentHeight: sampleCol.implicitHeight; clip: true
                        ScrollBar.vertical: UiScrollBar {}
                        ColumnLayout { id: sampleCol; width: parent.width; spacing: Theme.dp(4); Repeater { model: (Backend.labelResyncReport && Backend.labelResyncReport.samples) ? Backend.labelResyncReport.samples : []; delegate: Text { text: modelData; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true } } }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(8); Item { Layout.fillWidth: true }
                    UiBtn { label: Theme.t("bulk.cancel", "取消"); enabledBtn: !Backend.labelResyncBusy; onClicked: overlay.resyncDialogOpen = false }
                    UiBtn { label: Theme.t("qt.settings.resyncApply", "应用重命名"); primary: true; hPad: 12; enabledBtn: !Backend.labelResyncBusy && !!(Backend.labelResyncReport && Backend.labelResyncReport.changed > 0); onClicked: Backend.runLabelResync(false) }
                }
            }
        }
    }
}
