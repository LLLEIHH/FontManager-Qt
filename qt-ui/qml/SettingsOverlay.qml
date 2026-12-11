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
        { section: "update", id: "updateAuto", label: "自动检查更新", kw: "update 更新 版本 检查" },
        { section: "update", id: "updateMode", label: "更新方式", kw: "update mode 更新 方式 静默 自动 手动 下载 安装包" }
    ]

    function fmtMb(bytes) {
        var b = Number(bytes || 0)
        if (b <= 0) return ""
        return (b / (1024 * 1024)).toFixed(1) + " MB"
    }
    function blockedHint(reason) {
        if (reason === "portable") return "当前为便携版运行，不支持后台静默覆盖更新；仍可点击「下载安装包」手动安装，或前往发布页下载新版便携包。"
        if (reason === "system") return "当前安装于系统受保护目录，静默更新需要管理员权限；请点击「下载安装包」手动运行安装向导。"
        if (reason === "offline") return "未能直连 GitHub Releases API（仅通过备用镜像获取到版本号），无法获取安装包校验值，请打开发布页手动下载。"
        if (reason === "no-asset") return "该版本发布中未附带可直接安装的安装包，请打开发布页查看。"
        if (reason === "no-digest") return "该版本安装包缺少 SHA-256 校验值，出于安全考虑已禁止自动安装，请打开发布页手动下载。"
        return ""
    }

    readonly property string needle: searchQuery.trim().toLowerCase()
    readonly property var filteredNav: needle ? navItems.filter(function(it) { return it.label.toLowerCase().indexOf(needle) >= 0 || it.kw.toLowerCase().indexOf(needle) >= 0 }) : navItems
    readonly property var rowHits: needle ? searchableRows.filter(function(r) { return r.label.toLowerCase().indexOf(needle) >= 0 || r.kw.toLowerCase().indexOf(needle) >= 0 }).slice(0, 20) : []

    function navLabelFor(secKey) {
        for (var i = 0; i < navItems.length; i++) if (navItems[i].key === secKey) return navItems[i].label
        return "设置"
    }
    function jumpToRow(secKey, rowId) {
        overlay.section = secKey; overlay.flashKey = rowId; bodyFlick.contentY = 0; flashResetTimer.restart()
    }
    function maskToken(tok) { return !tok ? "" : (tok.length <= 10 ? "••••••••••••" : (tok.slice(0, 4) + "••••••••••••••••" + tok.slice(-4))) }
    function todayYmd() { var d = new Date(), p = function(n) { return n < 10 ? ("0" + n) : String(n) }; return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) }
    function localeLabelFor(code) {
        if (!code || code === "system") return "系统"
        var list = Backend.availableLocales || []
        for (var i = 0; i < list.length; i++) if (list[i].code === code) return list[i].label
        return code
    }
    function localeEnglishHint(code) {
        var map = { "zh-CN": "Simplified Chinese", "zh-TW": "Traditional Chinese", "en": "English", "ja": "Japanese", "ko": "Korean", "de": "German", "fr": "French", "es": "Spanish", "ru": "Russian" }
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
                    background: Rectangle { radius: Theme.dp(6); color: Theme.dark ? "#202026" : "#ffffff"; border.width: Theme.hairline(); border.color: Theme.borderHover }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: innerCol.implicitHeight + Theme.dp(12)
            radius: Theme.dp(10)
            color: Theme.dark ? "#16161a" : "#ffffff"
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
        readonly property var chips: [
            { val: "subtle", label: "浅灰", swatch: "#cfd2d9" },
            { val: "accent", label: "宝蓝", swatch: "#3b82f6" },
            { val: "#141412", label: "墨黑", swatch: "#141412" },
            { val: "#ffffff", label: "纸白", swatch: "#ffffff" },
            { val: "none", label: "无边框", swatch: "" }
        ]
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
        radius: Theme.dp(12)
        color: Theme.panelBg
        MouseArea { anchors.fill: parent }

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
                        Layout.fillWidth: true; implicitHeight: Theme.dp(30); radius: Theme.dp(6)
                        color: Theme.e1; border.width: Theme.hairline(); border.color: searchIn.activeFocus ? Theme.blueAccent : Theme.border
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                            LucideIcon { name: "search"; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                            TextInput {
                                id: searchIn; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); selectByMouse: true
                                text: overlay.searchQuery; onTextChanged: overlay.searchQuery = text
                                Text { visible: !searchIn.text; anchors.verticalCenter: parent.verticalCenter; text: "搜索设置…"; color: Theme.textDisabled; font: searchIn.font }
                            }
                            UiBtn { visible: overlay.searchQuery.length > 0; iconName: "x"; iconSize: 11; btnHeight: 18; hPad: 2; ghost: true; onClicked: { searchIn.text = ""; overlay.searchQuery = "" } }
                        }
                    }

                    // Primary nav buttons
                    Repeater {
                        model: overlay.filteredNav
                        delegate: Rectangle {
                            id: navBtn
                            required property var modelData
                            readonly property bool sel: overlay.section === modelData.key && !overlay.needle
                            Layout.fillWidth: true; implicitHeight: Theme.dp(32); radius: Theme.dp(6)
                            color: sel ? Theme.e2 : (nMa.containsMouse ? Theme.e1 : "transparent")
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                                LucideIcon { name: navBtn.modelData.icon; size: Theme.dp(14); color: navBtn.sel ? Theme.textPrimary : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: navBtn.modelData.label; color: navBtn.sel ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: navBtn.sel ? Font.Medium : Font.Normal; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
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
                                    heading: "语言"
                                    UiRow {
                                        title: "语言"; iconName: "languages"; hint: "“系统”会跟随你的桌面语言"; flashed: overlay.flashKey === "language"
                                        Rectangle {
                                            id: langTrigger; implicitHeight: Theme.dp(28); implicitWidth: Math.max(Theme.dp(146), langTrigRow.implicitWidth + Theme.dp(20))
                                            radius: Theme.dp(6); color: langPopup.visible || langMa.containsMouse ? Theme.e2 : Theme.e1
                                            border.width: Theme.hairline(); border.color: langPopup.visible || langMa.containsMouse ? Theme.borderHover : Theme.border
                                            RowLayout {
                                                id: langTrigRow; anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                                                Text { text: overlay.localeLabelFor(Backend.locale); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                                LucideIcon { name: "chevron-down"; size: Theme.dp(13); color: Theme.textTertiary; rotation: langPopup.visible ? 180 : 0; Layout.alignment: Qt.AlignVCenter }
                                            }
                                            MouseArea { id: langMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: langPopup.visible ? langPopup.close() : langPopup.open() }
                                            Popup {
                                                id: langPopup; x: langTrigger.width - width; y: langTrigger.height + Theme.dp(6); width: Math.max(langTrigger.width, Theme.dp(236)); padding: Theme.dp(5)
                                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                                                background: Rectangle { radius: Theme.dp(8); color: Theme.dark ? "#1b1b20" : "#ffffff"; border.width: Theme.hairline(); border.color: Theme.borderHover }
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
                                        showDivider: true; title: "没有你的语言？"; hint: "你可以提一个小的 Pull Request 自己加上——或者直接告诉我，我来加。"
                                        UiBtn { label: "翻译指南"; iconName: "book-open"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager/blob/main/docs/TRANSLATING.md") }
                                        UiBtn { label: "申请添加语言"; iconName: "message-square-plus"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager/issues/new") }
                                    }
                                }

                                SetCard {
                                    heading: "系统"
                                    UiRow { title: "关闭到托盘"; hint: "关闭窗口后 FontManager 继续在托盘中运行。"; flashed: overlay.flashKey === "closeToTray"; UiToggle { checked: Backend.closeToTray; onToggled: function(n) { Backend.closeToTray = n } } }
                                    UiRow { showDivider: true; title: "开机自动启动"; iconName: "power"; hint: "登录时启动 FontManager。"; flashed: overlay.flashKey === "autostart"; UiToggle { checked: Backend.autostart; onToggled: function(n) { Backend.autostart = n } } }
                                    UiRow { showDivider: true; title: "启动时最小化"; iconName: "minimize-2"; hint: "在托盘中启动，不打开窗口。"; flashed: overlay.flashKey === "startMinimized"; UiToggle { checked: Backend.startMinimized; onToggled: function(n) { Backend.startMinimized = n } } }
                                    UiRow { showDivider: true; title: "启动时恢复上次启用的字体"; hint: "打开 FontManager 时，自动启用上次关闭时处于启用状态的字体"; flashed: overlay.flashKey === "restoreOnLaunch"; UiToggle { checked: Backend.restoreOnLaunch; onToggled: function(n) { Backend.restoreOnLaunch = n } } }
                                    UiRow {
                                        showDivider: true; title: "速览快捷键"; iconName: "keyboard"; hint: "系统级快捷键，别的软件在前台也能用；点一下可以重新录制"; flashed: overlay.flashKey === "quickbarHotkey"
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
                                            Text { id: hkTxt; anchors.centerIn: parent; text: overlay.recordingHotkey ? "请按下新的组合键…（Esc 取消）" : Backend.quickbarHotkey; color: overlay.recordingHotkey || hkMa.containsMouse ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            MouseArea { id: hkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { overlay.recordingHotkey = !overlay.recordingHotkey; if (overlay.recordingHotkey) hotkeyField.forceActiveFocus() } }
                                        }
                                        Text {
                                            visible: Backend.quickbarHotkey !== "Alt+`" && !overlay.recordingHotkey; text: "恢复默认"; color: rstMa.containsMouse ? Theme.textPrimary : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.underline: true
                                            MouseArea { id: rstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.quickbarHotkey = "Alt+`" }
                                        }
                                    }
                                    UiRow { showDivider: true; title: "在完整界面按快捷键唤出速览"; hint: "关闭后，在完整界面按快捷键不再跳转到速览，只在速览内响应展开 / 收起"; flashed: overlay.flashKey === "quickbarHotkeyOpens"; UiToggle { checked: Backend.quickbarHotkeyOpens; onToggled: function(n) { Backend.quickbarHotkeyOpens = n } } }
                                }
                            }

                            // ═══ SECTION 2: 字体库 ═══
                            ColumnLayout {
                                visible: overlay.section === "library"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: "字体库"
                                    UiRow { title: "监视新字体"; iconName: "folder-sync"; hint: "被扫描的文件夹里新增或删掉字体文件时，自动重新扫描；关掉后要手动重新扫描才看得到变化。"; flashed: overlay.flashKey === "watch"; UiToggle { checked: Backend.watchEnabled; onToggled: function(n) { Backend.watchEnabled = n } } }
                                    UiRow { showDivider: true; title: "启用导入的字体"; hint: "新导入的字体会立刻启用。超过 64 个的批量导入不自动启用——一次注册几千个字体要很久，界面会像卡住。"; flashed: overlay.flashKey === "autoActivate"; UiToggle { checked: Backend.autoActivateImports; onToggled: function(n) { Backend.autoActivateImports = n } } }
                                    UiRow { showDivider: true; title: "监视的文件夹"; hint: "这些文件夹里的字体会被扫描进来，但文件留在原地，不复制也不移动；原文件删掉后，这里也就看不到了。"; flashed: overlay.flashKey === "watchedFolders" }
                                    Repeater {
                                        model: Backend.extraDirs
                                        delegate: Rectangle {
                                            Layout.fillWidth: true; implicitHeight: Theme.dp(32); radius: Theme.dp(5); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(8)
                                                LucideIcon { name: "folder-open"; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                                Text { text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                UiBtn { iconName: "x"; iconSize: 12; btnHeight: 22; hPad: 3; ghost: true; danger: true; onClicked: Backend.removeExtraDir(modelData) }
                                            }
                                        }
                                    }
                                    UiBtn {
                                        Layout.fillWidth: true; dashed: true; iconName: "folder-open"; label: "添加文件夹…"; enabledBtn: !Backend.scanning
                                        onClicked: { var d = WinHelper.pickDirectory(overlay.hostWindow, "添加要扫描的文件夹"); if (d) Backend.addExtraDir(d) }
                                    }
                                    Text { visible: Backend.scanning; text: "正在索引字体…"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                }

                                SetCard {
                                    id: libFolderCard
                                    heading: "字体库文件夹"
                                    readonly property bool customActive: Backend.libraryDirEnabled && Backend.libraryDirs.length > 0

                                    UiRow { title: "字体库文件夹"; iconName: "folder-open"; hint: "复制进字库的字体存放在这个文件夹；「监视的文件夹」里的字体只被扫描，不会被复制到这里。"; flashed: overlay.flashKey === "libraryFolder" }

                                    Rectangle {
                                        Layout.fillWidth: true; implicitHeight: Theme.dp(34); radius: Theme.dp(5); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border; opacity: libFolderCard.customActive ? 0.45 : 1.0
                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                                            Text { text: "默认"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            LucideIcon { name: "folder-open"; size: Theme.dp(13); color: defDirMa.containsMouse ? Theme.blueAccent : Theme.textTertiary }
                                            Text { text: Backend.defaultLibraryDir; color: defDirMa.containsMouse ? Theme.blueAccent : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                        }
                                        MouseArea { id: defDirMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: WinHelper.openPathInExplorer(Backend.defaultLibraryDir) }
                                        ToolTip.visible: defDirMa.containsMouse; ToolTip.delay: 350; ToolTip.text: Backend.defaultLibraryDir
                                    }

                                    UiRow {
                                        title: "使用自定义文件夹"; hint: "开启后使用下方选定的字体库地址，最多可保存 3 个并在之间快速切换。"
                                        UiToggle { checked: Backend.libraryDirEnabled; onToggled: function(n) { Backend.libraryDirEnabled = n } }
                                        UiBtn {
                                            dashed: true; iconName: "folder-open"; label: "添加文件夹..."; enabledBtn: Backend.libraryDirs.length < 3
                                            hintText: Backend.libraryDirs.length >= 3 ? "最多保存 3 个字体库地址" : ""
                                            onClicked: { var dir = WinHelper.pickDirectory(overlay.hostWindow, "选择字体库文件夹"); if (dir) Backend.addLibraryDir(dir) }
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
                                                        Text { text: libRow.modelData; color: chMa2.containsMouse ? Theme.blueAccent : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                    }
                                                    MouseArea { id: chMa2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { var p = WinHelper.pickDirectory(overlay.hostWindow, "选择新的字体库文件夹"); if (p && p !== libRow.modelData) Backend.changeLibraryDir(libRow.modelData, p) } }
                                                    ToolTip.visible: chMa2.containsMouse; ToolTip.delay: 350; ToolTip.text: "点击更换这个字体库的地址"
                                                }
                                                Rectangle {
                                                    visible: libRow.isCur; implicitHeight: Theme.dp(20); implicitWidth: Theme.dp(42); radius: implicitHeight / 2; color: "transparent"; border.width: Theme.hairline(); border.color: Theme.blueAccent
                                                    Text { anchors.centerIn: parent; text: "当前"; color: Theme.blueAccent; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                                }
                                                UiBtn { visible: !libRow.isCur; label: "切换"; btnHeight: 24; hPad: 8; hintText: "点击切换到该字体库"; onClicked: Backend.switchLibraryDir(libRow.modelData) }
                                                UiBtn { iconName: "folder-open"; iconSize: 13; btnHeight: 24; hPad: 4; ghost: true; hintText: "打开这个文件夹"; onClicked: WinHelper.openPathInExplorer(libRow.modelData) }
                                                UiBtn { iconName: "x"; iconSize: 12; btnHeight: 24; hPad: 4; ghost: true; danger: true; hintText: "从列表移除（不删除文件）"; onClicked: Backend.removeLibraryDir(libRow.modelData) }
                                            }
                                        }
                                    }
                                }
                            }

                            // ═══ SECTION 3: 插件与集成 ═══
                            ColumnLayout {
                                visible: overlay.section === "integrations"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: "本地 API"; headingHint: "给脚本、其他程序或 AI 智能体开一扇门：只监听本机 127.0.0.1，默认关闭。"
                                    UiRow {
                                        title: "开启本地 API"
                                        desc: Backend.apiRunning ? (Backend.apiRequestedPort > 0 && Backend.apiPort !== Backend.apiRequestedPort ? (Backend.apiRequestedPort + " 被占用，已改用随机端口 (" + Backend.apiPort + ")") : "127.0.0.1:" + Backend.apiPort) : "未开启：外部程序连不进来"
                                        flashed: overlay.flashKey === "api"
                                        UiToggle { checked: Backend.apiEnabled; onToggled: function(n) { Backend.apiEnabled = n } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "端口"; iconName: "plug"; desc: "留空则自动挑一个空闲端口；改完立即生效"; flashed: overlay.flashKey === "apiPort"
                                        Rectangle {
                                            implicitWidth: Theme.dp(92); implicitHeight: Theme.dp(28); radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: portInput.activeFocus ? Theme.blueAccent : Theme.border
                                            Text { visible: portInput.text.length === 0; anchors.centerIn: parent; text: "自动"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                            TextInput {
                                                id: portInput; anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8)
                                                verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignHCenter; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                                validator: IntValidator { bottom: 0; top: 65535 }
                                                text: (Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort) > 0 ? String(Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort) : ""
                                                function commitPort() { var raw = text.trim(); var want = raw === "" ? 0 : parseInt(raw); var cur = Backend.apiPort > 0 ? Backend.apiPort : Backend.apiRequestedPort; if (want !== cur) Backend.setApiPort(want) }
                                                onAccepted: commitPort(); onActiveFocusChanged: if (!activeFocus) commitPort()
                                            }
                                        }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: "访问令牌"; iconName: "key-round"; desc: overlay.tokenVisible ? Backend.apiToken : overlay.maskToken(Backend.apiToken); flashed: overlay.flashKey === "apiToken"
                                        UiBtn { label: overlay.tokenVisible ? "隐藏" : "显示"; onClicked: overlay.tokenVisible = !overlay.tokenVisible }
                                        UiBtn { label: "复制"; onClicked: Backend.copyText(Backend.apiToken, "已复制访问令牌") }
                                        UiBtn { label: "重置令牌"; onClicked: Backend.resetApiToken() }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: "AI / MCP 一键接入"; iconName: "plug"
                                        desc: "让 Claude / Cursor / Antigravity / WorkBuddy 自动识别版权、打标签与整理分组"
                                        UiBtn {
                                            label: "复制 MCP 配置"; accent: true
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
                                                Backend.copyText(JSON.stringify(cfg, null, 2), "已复制 MCP 配置 JSON，粘贴到 AI 客户端即可使用")
                                            }
                                        }
                                        UiBtn { label: "定位 api.json"; onClicked: WinHelper.openPathInExplorer(Backend.apiJsonPath) }
                                    }
                                    UiRow {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0; showDivider: true
                                        title: "允许危险操作"; hint: "启用 / 停用 / 重扫、导入字体包、应用快照这类会改字体库或系统字体状态的操作，默认一律拒绝。打开后还要在下面单独勾选「谁能做」。"; flashed: overlay.flashKey === "apiDangerous"
                                        UiToggle { checked: Backend.apiDangerous; onToggled: function(n) { Backend.apiDangerous = n } }
                                    }
                                    ColumnLayout {
                                        visible: Backend.apiEnabled && Backend.apiToken.length > 0 && Backend.apiDangerous
                                        Layout.fillWidth: true; Layout.leftMargin: Theme.dp(4); Layout.rightMargin: Theme.dp(4); spacing: Theme.dp(6)
                                        Text { text: "允许谁做重大操作"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium }
                                        Repeater {
                                            model: {
                                                var list = [{ id: "api", name: "本地 API（脚本）" }, { id: "mcp", name: "MCP" }]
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
                                                Text { visible: allowIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: Theme.dp(9); text: "mcp:claude"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                                TextInput { id: allowIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(9); verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); onAccepted: addClientBtn.clicked() }
                                            }
                                            UiBtn { id: addClientBtn; label: "添加"; onClicked: { var cid = allowIn.text.trim().toLowerCase(); if (/^[a-z0-9._-]+:[a-z0-9._-]+$/.test(cid)) { Backend.setApiDangerousAllow(cid, true); allowIn.text = "" } } }
                                        }
                                        Text { text: "勾 api / mcp = 这一类全部允许（含带名字的）；想只放行某一个，就按 mcp:名字 单独添加。"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    }
                                }

                                SetCard {
                                    heading: "插件"; headingHint: "插件是独立程序，崩了不影响本软件；通信只走本地 API 与标准输入输出。"
                                    UiRow {
                                        title: Backend.installedPlugins.length === 0 ? "尚未安装插件" : ("已安装 " + Backend.installedPlugins.length + " 个插件")
                                        desc: "插件以你的用户权限在独立进程中运行，可以读写你有权访问的所有文件。请只安装你信任的插件。"
                                        flashed: overlay.flashKey === "plugins"
                                        UiBtn { dashed: true; iconName: "refresh-cw"; label: "重新扫描"; onClicked: Backend.refreshPlugins() }
                                        UiBtn { dashed: true; iconName: "folder-open"; label: "打开插件目录"; onClicked: WinHelper.openPathInExplorer(Backend.pluginsDir) }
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
                                        showDivider: true; title: "插件中心"; iconName: "puzzle"; desc: "github.com/706972745/Manager-Workshop"
                                        hint: "Qt 原生轻量版不含 WebView2，因此不内嵌网页版插件中心；你仍可从 GitHub 下载社区插件并放入插件目录或通过本地 HTTP API 接入。"
                                        UiBtn { label: "访问社区仓库"; iconName: "puzzle"; trailingIcon: "arrow-up-right"; onClicked: WinHelper.openExternalUrl("https://github.com/706972745/Manager-Workshop") }
                                    }
                                }

                                SetCard {
                                    heading: "Affinity by Canva 自动启用"; headingHint: "需要 Affinity 3.2+，并在“设置 > Model Context Protocol”中启用（之后请重启）。"
                                    UiRow {
                                        title: "连接"; flashed: overlay.flashKey === "affinity"
                                        desc: !Backend.affinityEnabled ? "已停用" : (Backend.affinityStatus && Backend.affinityStatus.reachable ? ("在线" + (Backend.affinityStatus.version ? (" · " + Backend.affinityStatus.version) : "") + " · " + (Backend.affinityStatus.docCount || 0) + " 个打开的文档") : ((Backend.affinityStatus && Backend.affinityStatus.error) ? ("离线 · " + Backend.affinityStatus.error) : "离线"))
                                        Rectangle { implicitWidth: Theme.dp(9); implicitHeight: Theme.dp(9); radius: width / 2; color: Backend.affinityEnabled && Backend.affinityStatus && Backend.affinityStatus.reachable ? Theme.activeGreen : Theme.expiryRed }
                                    }
                                    UiRow { showDivider: true; title: "启用"; hint: "为打开的文档自动启用字体"; UiToggle { checked: Backend.affinityEnabled; onToggled: function(n) { Backend.affinityEnabled = n } } }
                                    UiRow { showDivider: true; title: "退出时停用"; hint: "Affinity 关闭时关闭会话字体"; UiToggle { checked: Backend.affinityDeactivateOnQuit; onToggled: function(n) { Backend.affinityDeactivateOnQuit = n } } }
                                }

                                SetCard {
                                    heading: "在线字体浏览器"; headingHint: "在你打开“在线”栏目之前不会发送任何内容。你的字体库永远不会被上传。字体来自 google/fonts 仓库，并附带许可证文本。\n仅在你搜索或下载时连接 api.fontsource.org 和 raw.githubusercontent.com"
                                    UiRow { title: "浏览并下载免费字体"; iconName: "cloud"; hint: "搜索开放许可字体目录，并将字体添加到你的字体库"; flashed: overlay.flashKey === "online"; UiToggle { checked: Backend.onlineFontsEnabled; onToggled: function(n) { Backend.onlineFontsEnabled = n } } }
                                }
                            }

                            // ═══ SECTION 4: 库数据 ═══
                            ColumnLayout {
                                visible: overlay.section === "data"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: "库数据"
                                    UiRow {
                                        title: "标签、分组、备注与版权"; iconName: "database-backup"
                                        hint: "导出内容：标签（含颜色、标签分组、标签到期日）、字体分组（含单字重成员）、收藏与评分、备注、手动版权与到期日期。只含当前字体库里的字体，机器上其它字体库与监视文件夹的数据不会混进来；快照不在这里，它单独导入导出"
                                        desc: Backend.exportFonts && Backend.lastPackAt.length > 0 ? ("已勾选同时导出字体文件 · 最近导出：" + Backend.lastPackAt) : ""
                                        flashed: overlay.flashKey === "curation"
                                        UiBtn {
                                            label: "导出…"; iconName: "file-up"; enabledBtn: !Backend.busy
                                            onClicked: {
                                                if (Backend.exportFonts) {
                                                    var dstPack = WinHelper.pickSaveFile(overlay.hostWindow, "导出整包", "ZFonts-" + overlay.todayYmd() + ".P-FontManager", "FontManager (*.P-FontManager)", "*.P-FontManager")
                                                    if (dstPack) { Backend.recordExportPackNow(); Backend.exportLibraryPack(dstPack) }
                                                } else {
                                                    var dstData = WinHelper.pickSaveFile(overlay.hostWindow, "导出库数据", "fontmanager-library.D-FontManager", "FontManager (*.D-FontManager);;JSON (*.json)", "*.D-FontManager")
                                                    if (dstData) Backend.exportCurationJson(dstData)
                                                }
                                            }
                                        }
                                        UiBtn {
                                            label: "导入…"; iconName: "folder-open"; enabledBtn: !Backend.busy
                                            onClicked: {
                                                var src = WinHelper.pickOpenFile(overlay.hostWindow, "导入库数据", "FontManager (*.P-FontManager *.S-FontManager *.D-FontManager *.L-FontManager *.json)", "*.P-FontManager;*.S-FontManager;*.D-FontManager;*.L-FontManager;*.json")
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
                                            text: "同时导出字体文件"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium
                                            MouseArea { id: expChkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.exportFonts = !Backend.exportFonts }
                                            ToolTip.visible: expChkMa.containsMouse; ToolTip.delay: 350; ToolTip.text: "勾选后导出 .P-FontManager 整包：整理数据 + 字库里的字体（不含系统字体），换台电脑导入即可连字体一起恢复。"
                                        }
                                    }
                                    UiRow {
                                        showDivider: true; title: "与系统重复的字体"; flashed: overlay.flashKey === "dedupe"
                                        hint: "系统里已经装好的字体，字体库又收了一份时，列表里会出现两个同名字族、样式数也会翻倍。\n归置只挪位置、不删文件：移到「_重复字体」目录后不再扫描和显示，需要时去那个目录就能拿回来。\n判定标准：文件里每个字重系统都有、且与系统那份逐字节完全相同，才会被挪走；同名但版本不同的会保留。"
                                        UiBtn { label: "预览"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(true) }
                                        UiBtn { label: "立即归置"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.runSystemDedupe(false) }
                                        UiBtn { label: "还原归置"; enabledBtn: !Backend.systemDedupeBusy; onClicked: Backend.restoreSystemDeduped() }
                                        UiBtn { label: "全库查重…"; hintText: "打开 SHA-256 重复字体检测与清理面板"; onClicked: overlay.openDuplicates() }
                                    }
                                    UiRow {
                                        showDivider: true; title: "按证据重算目录名"; iconName: "folder-sync"; flashed: overlay.flashKey === "labelResync"
                                        hint: "按字体自带的版权信息，重新核对字族目录名里的（商用免费 / 商用需授权）后缀。先预演，确认后才改名。\n目录名不再当证据用：以前写进去的结论会被读回来，一次误判就永远改不掉。"
                                        UiBtn { label: "检查并重算"; enabledBtn: !Backend.scanning && !Backend.labelResyncBusy; onClicked: { overlay.resyncDialogOpen = true; Backend.runLabelResync(true) } }
                                    }
                                }
                            }

                            // ═══ SECTION 5: 外观 ═══
                            ColumnLayout {
                                visible: overlay.section === "appearance"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: "外观"
                                    UiRow {
                                        title: "主题"; iconName: "sun-moon"; hint: "同样的质感，不同的光线——“系统”跟随你的桌面设置"; flashed: overlay.flashKey === "theme"
                                        UiSeg { value: Backend.themePref; options: [{ id: "light", label: "浅色" }, { id: "dark", label: "深色" }, { id: "system", label: "系统" }]; onPicked: function(v) { Backend.themePref = v } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "主界面边框颜色"; iconName: "palette"; hint: "主界面和速览四周那圈 1px 边框的颜色，浅灰是软件的默认色"; flashed: overlay.flashKey === "frameGlowMain"
                                        GlowPicker { value: Backend.frameGlow; onPicked: function(v) { Backend.frameGlow = v } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "速览边框颜色"; iconName: "palette"; flashed: overlay.flashKey === "frameGlowQuick"
                                        GlowPicker { value: Backend.frameGlowQuick; onPicked: function(v) { Backend.frameGlowQuick = v } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "动态效果"; iconName: "eye"; hint: "无论系统设置如何，都用快速淡入淡出代替弹性动画"; flashed: overlay.flashKey === "motion"
                                        UiSeg { value: Backend.reduceMotion ? "reduced" : "system"; options: [{ id: "system", label: "跟随系统" }, { id: "reduced", label: "减少" }]; onPicked: function(v) { Backend.reduceMotion = (v === "reduced") } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "减少透明度"; iconName: "eye"; hint: "用不透明面板取代毛玻璃效果——更易阅读，对老显卡的负担也小得多"; flashed: overlay.flashKey === "reduceTransparency"
                                        UiToggle { checked: Backend.reduceTransparency; onToggled: function(n) { Backend.reduceTransparency = n } }
                                    }
                                    UiRow {
                                        showDivider: true; title: "界面缩放"; iconName: "scaling"; flashed: overlay.flashKey === "uiScale"
                                        desc: Backend.uiScalePref <= 0.1 ? ("已根据你的屏幕调整——当前为 " + Math.round(Theme.uiScale * 100) + "%") : "整体界面的绘制大小"
                                    }
                                    UiSeg {
                                        Layout.fillWidth: true; fillWidth: true
                                        value: Backend.uiScalePref <= 0.1 ? "auto" : String(Math.round(Backend.uiScalePref * 100))
                                        options: [{ id: "auto", label: "自动" }, { id: "80", label: "80%" }, { id: "90", label: "90%" }, { id: "100", label: "100%" }, { id: "110", label: "110%" }, { id: "125", label: "125%" }]
                                        onPicked: function(v) { Backend.uiScalePref = (v === "auto") ? 0.0 : (parseInt(v) / 100.0) }
                                    }
                                }

                                SetCard {
                                    heading: "声音"
                                    UiRow {
                                        title: "界面音效"; iconName: "volume-2"; hint: "为开关和通知提供轻柔的合成音效"; flashed: overlay.flashKey === "sound"
                                        UiSeg { value: Backend.soundLevel; options: [{ id: "off", label: "关闭" }, { id: "subtle", label: "轻微" }, { id: "on", label: "开启" }]; onPicked: function(v) { Backend.soundLevel = v } }
                                    }
                                }

                                SetCard {
                                    heading: "自动标签"
                                    UiRow {
                                        title: "自动标签"; iconName: "sparkles"; hint: "按字族名、PANOSE 与 OS/2 分类推导。绝不写进你自己的标签；你删掉或否决过的也不会再出现。"; flashed: overlay.flashKey === "autoTag"
                                        desc: Backend.autoTagEnabled ? ("已启用 · 当前字库共 " + Backend.totalFamilies + " 个字族") : "已关闭 —— 只用你自己打的标签"
                                        UiToggle { checked: Backend.autoTagEnabled; onToggled: function(n) { Backend.autoTagEnabled = n } }
                                    }
                                }
                            }

                            // ═══ SECTION 6: 更新与关于 ═══
                            ColumnLayout {
                                visible: overlay.section === "update"; Layout.fillWidth: true; spacing: Theme.dp(14)

                                SetCard {
                                    heading: "更新"
                                    UiRow {
                                        title: "自动检查更新"; desc: "当前版本 · v" + Backend.version + " · 每天最多向 GitHub 发一次匿名请求，不含任何字体或本机信息。"; flashed: overlay.flashKey === "updateAuto"
                                        UiToggle { checked: Backend.updateCheckAuto; onToggled: function(n) { Backend.updateCheckAuto = n } }
                                    }
                                    UiRow {
                                        title: "更新方式"
                                        desc: Backend.updateMode === "auto"
                                            ? "发现新版本后在后台自动下载并校验 SHA-256；可一键重启静默安装，或在退出软件时自动完成更新。"
                                            : "发现新版本后仅提示，点击「下载安装包」并校验通过后，由你手动运行安装向导完成更新。"
                                        flashed: overlay.flashKey === "updateMode"
                                        UiSeg {
                                            options: [
                                                { id: "auto", label: "后台自动静默更新" },
                                                { id: "manual", label: "下载安装包手动更新" }
                                            ]
                                            value: Backend.updateMode
                                            onPicked: function(id) { Backend.updateMode = id }
                                        }
                                    }
                                    RowLayout {
                                        Layout.leftMargin: Theme.dp(4); Layout.fillWidth: true; spacing: Theme.dp(8)
                                        UiBtn {
                                            label: Backend.checkingUpdate ? "正在检查…" : "检查更新"
                                            iconName: "refresh-cw"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: "向 GitHub 查询最新版本与安装包 SHA-256 校验信息。"
                                            onClicked: Backend.checkForUpdate(true, false)
                                        }
                                        UiBtn {
                                            visible: Backend.updateAvailable && Backend.updateMode === "auto" && Backend.canAutoInstall && Backend.hasSetupAsset
                                            accent: true
                                            label: Backend.updatePhase === "installing" ? "正在安装…"
                                                : Backend.updatePhase === "ready" ? "立即静默更新并重启"
                                                : (Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying") ? "后台下载中…"
                                                : "下载并静默更新"
                                            iconName: Backend.updatePhase === "ready" ? "refresh-cw" : "download"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: "通过 SHA-256 校验后静默覆盖更新并自动重启 FontManager。"
                                            onClicked: Backend.installUpdateNow()
                                        }
                                        UiBtn {
                                            visible: Backend.updateAvailable && (Backend.updateMode === "manual" || !Backend.canAutoInstall) && Backend.hasSetupAsset
                                            accent: true
                                            label: Backend.updatePhase === "ready" ? "运行安装包"
                                                : (Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying") ? "正在下载…"
                                                : "下载安装包"
                                            iconName: "download"
                                            enabledBtn: !Backend.updateBusy
                                            hintText: Backend.updatePhase === "ready" ? "启动已校验的图形化安装向导手动更新。" : "下载官方安装包并自动校验 SHA-256（支持国内备用加速通道）。"
                                            onClicked: {
                                                if (Backend.updatePhase === "ready") Backend.launchDownloadedInstaller()
                                                else Backend.downloadUpdate(false)
                                            }
                                        }
                                        UiBtn {
                                            visible: Backend.updatePhase === "ready" && Backend.updateDownloadedPath.length > 0
                                            label: "打开所在目录"
                                            iconName: "folder-open"
                                            enabledBtn: Backend.updatePhase !== "installing"
                                            onClicked: WinHelper.openPathInExplorer(Backend.updateDownloadedPath)
                                        }
                                        UiBtn {
                                            label: "打开发布页"
                                            trailingIcon: "arrow-up-right"
                                            onClicked: WinHelper.openExternalUrl(Backend.updateUrl.length > 0 ? Backend.updateUrl : "https://github.com/LLLEIHH/FontManager-Qt/releases")
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            visible: Backend.updateAvailable || Backend.latestVersion.length > 0
                                            text: Backend.updateAvailable ? ("有新版本 v" + Backend.latestVersion) : "已是最新版本"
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
                                                    text: Backend.updatePhase === "verifying" ? "正在校验安装包 SHA-256 完整性…"
                                                        : Backend.updatePhase === "installing" ? ("正在启动静默安装 v" + Backend.latestVersion + "，软件将自动重启…")
                                                        : (Backend.updateTotalBytes > 0
                                                            ? ("正在下载安装包… " + Backend.updateProgressPercent + "%（" + overlay.fmtMb(Backend.updateDownloadedBytes) + " / " + overlay.fmtMb(Backend.updateTotalBytes) + "）")
                                                            : (Backend.updateDownloadedBytes > 0 ? ("正在下载安装包… " + overlay.fmtMb(Backend.updateDownloadedBytes)) : "正在连接下载通道（支持国内备用镜像）…"))
                                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                                }
                                                Text {
                                                    visible: Backend.updatePhase === "downloading" && Backend.updateTotalBytes > 0
                                                    text: Backend.updateProgressPercent + "%"
                                                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium
                                                }
                                            }
                                            Rectangle {
                                                Layout.fillWidth: true; implicitHeight: Theme.dp(4); radius: Theme.dp(2); color: Theme.e3; clip: true
                                                Rectangle {
                                                    height: parent.height; radius: parent.radius
                                                    width: (Backend.updatePhase === "verifying" || Backend.updatePhase === "installing")
                                                        ? parent.width
                                                        : Math.max(Theme.dp(8), Math.round(parent.width * Math.max(0, Math.min(100, Backend.updateProgressPercent)) / 100.0))
                                                    color: Theme.accent
                                                    Behavior on width { NumberAnimation { duration: Theme.animMs(160) } }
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
                                                    ? ("新版本 v" + Backend.latestVersion + " 已在后台下载并校验通过。点击上方「立即静默更新并重启」可马上更新；若暂不重启，退出 FontManager 时也将自动完成静默安装。")
                                                    : ("新版本 v" + Backend.latestVersion + " 安装包已下载并完成 SHA-256 校验，点击「运行安装包」即可按向导手动更新。")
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
                                        visible: Backend.updatePhase === "error" && Backend.updateError.length > 0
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
                                Text { Layout.leftMargin: Theme.dp(4); text: "FontManager v" + Backend.version + " · GPL-3.0 · 字体始终留在你的电脑上"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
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
                        Text { text: "所有改动即时生效，不需要点保存"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                        UiBtn { label: "完成"; accent: true; onClicked: { overlay.recordingHotkey = false; overlay.closeRequested() } }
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
        visible: overlay.resyncDialogOpen; anchors.fill: parent; color: Theme.dark ? "#8008080a" : "#3012121a"; z: 10
        MouseArea { anchors.fill: parent; onClicked: { if (!Backend.labelResyncBusy) overlay.resyncDialogOpen = false } onWheel: function(w) { w.accepted = true } }
        Rectangle {
            anchors.centerIn: parent; width: Math.min(parent.width - Theme.dp(48), Theme.dp(460)); implicitHeight: resyncCol.implicitHeight + Theme.dp(32)
            radius: Theme.dp(10); color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                id: resyncCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(16); spacing: Theme.dp(12)
                RowLayout { Layout.fillWidth: true; spacing: Theme.dp(8); LucideIcon { name: "folder-sync"; size: Theme.dp(15); color: Theme.textPrimary } Text { text: "按证据重算目录名"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold; Layout.fillWidth: true } }
                Text {
                    text: Backend.labelResyncBusy ? "正在根据字体内嵌版权元数据预演目录名变更…"
                        : (Backend.labelResyncReport && Backend.labelResyncReport.checked !== undefined
                            ? ((Backend.labelResyncReport.dryRun ? "预演结果：" : "执行完成：") + "已检查 " + (Backend.labelResyncReport.checked || 0) + " 个目录 · 变更 " + (Backend.labelResyncReport.changed || 0) + " · 不变 " + (Backend.labelResyncReport.unchanged || 0) + " · 无明确证据 " + (Backend.labelResyncReport.noEvidence || 0))
                            : "点击预演开始核对字体库目录后缀。")
                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Rectangle {
                    visible: !!(Backend.labelResyncReport && Backend.labelResyncReport.samples && Backend.labelResyncReport.samples.length > 0)
                    Layout.fillWidth: true; implicitHeight: Math.min(Theme.dp(140), sampleCol.implicitHeight + Theme.dp(12)); radius: Theme.dp(6); color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border; clip: true
                    Flickable {
                        anchors.fill: parent; anchors.margins: Theme.dp(6); contentWidth: width; contentHeight: sampleCol.implicitHeight; clip: true
                        ColumnLayout { id: sampleCol; width: parent.width; spacing: Theme.dp(4); Repeater { model: (Backend.labelResyncReport && Backend.labelResyncReport.samples) ? Backend.labelResyncReport.samples : []; delegate: Text { text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true } } }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: Theme.dp(8); Item { Layout.fillWidth: true }
                    UiBtn { label: "取消"; enabledBtn: !Backend.labelResyncBusy; onClicked: overlay.resyncDialogOpen = false }
                    UiBtn { label: "应用重命名"; accent: true; enabledBtn: !Backend.labelResyncBusy && !!(Backend.labelResyncReport && Backend.labelResyncReport.changed > 0); onClicked: Backend.runLabelResync(false) }
                }
            }
        }
    }
}
