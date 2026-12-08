import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: overlay
    color: Theme.scrim

    property var hostWindow: null
    property string section: "general" // general | library | integrations | data | appearance | update
    property bool tokenVisible: false

    signal closeRequested()
    signal openDuplicates()

    MouseArea {
        anchors.fill: parent
        onClicked: overlay.closeRequested()
    }

    component TogglePill: Rectangle {
        property bool checked: false
        signal toggled(bool next)

        implicitWidth: Theme.dp(38)
        implicitHeight: Theme.dp(20)
        Layout.alignment: Qt.AlignVCenter
        radius: implicitHeight / 2
        color: checked ? Theme.activeGreen : Theme.e3
        border.width: Theme.hairline()
        border.color: Theme.border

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
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.toggled(!parent.checked)
        }
    }

    component SetBtn: Rectangle {
        property string label: ""
        property bool active: false
        property bool danger: false
        property bool enabledBtn: true
        signal clicked()

        implicitHeight: Theme.ctlSmH
        implicitWidth: sTxt.implicitWidth + Theme.dp(16)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        color: danger
            ? (sMa.containsMouse ? Theme.redBg : Theme.e1)
            : (active ? Theme.accentSoft : (sMa.containsMouse ? Theme.e3 : Theme.e2))
        border.width: Theme.hairline()
        border.color: danger ? Theme.expiryRed : (active ? Theme.accent : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        Text {
            id: sTxt
            anchors.centerIn: parent
            text: parent.label
            color: parent.danger ? Theme.expiryRed : Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(10)
            font.weight: parent.active ? Font.DemiBold : Font.Normal
        }
        MouseArea {
            id: sMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    component SetCard: Rectangle {
        default property alias body: innerCol.data
        Layout.fillWidth: true
        implicitHeight: innerCol.implicitHeight + Theme.dp(24)
        radius: Theme.radius
        color: Theme.e1
        border.width: Theme.hairline()
        border.color: Theme.border
        ColumnLayout {
            id: innerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.dp(12)
            spacing: Theme.dp(10)
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(880))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(680))
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
        clip: true

        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Left 6-Section Settings Nav (matches original SettingsOverlay 2.3.0!)
            Rectangle {
                Layout.preferredWidth: Theme.dp(180)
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
                    anchors.margins: Theme.dp(12)
                    spacing: Theme.dp(4)

                    Text {
                        text: "偏好设置"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(15)
                        font.weight: Font.DemiBold
                        Layout.leftMargin: Theme.dp(6)
                        Layout.bottomMargin: Theme.dp(8)
                    }

                    Repeater {
                        model: ListModel {
                            ListElement { key: "general"; label: "通用与系统" }
                            ListElement { key: "library"; label: "字体库与目录" }
                            ListElement { key: "integrations"; label: "插件与集成" }
                            ListElement { key: "data"; label: "库数据与清理" }
                            ListElement { key: "appearance"; label: "外观与渲染" }
                            ListElement { key: "update"; label: "更新与版本" }
                        }
                        delegate: Rectangle {
                            required property string key
                            required property string label
                            property bool active: overlay.section === key
                            Layout.fillWidth: true
                            implicitHeight: Theme.dp(32)
                            radius: Theme.radiusSm
                            color: active ? Theme.e3 : (navMa.containsMouse ? Theme.e2 : "transparent")
                            border.width: active ? Theme.hairline() : 0
                            border.color: Theme.borderHover

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: Theme.dp(10)
                                text: label
                                color: active ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(12)
                                font.weight: active ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                id: navMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: overlay.section = key
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: "所有设置即时生效"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        Layout.leftMargin: Theme.dp(6)
                    }
                }
            }

            // Right Content Area
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Top Close Header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: Theme.dp(14)
                    Text {
                        text: {
                            switch (overlay.section) {
                            case "library": return "字体库与目录"
                            case "integrations": return "插件、本地 API 与集成"
                            case "data": return "库数据备份、查重与缓存"
                            case "appearance": return "外观、内置字体渲染与声音"
                            case "update": return "更新与版本"
                            default: return "通用与系统"
                            }
                        }
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(14)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        implicitWidth: Theme.dp(26)
                        implicitHeight: Theme.dp(26)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusSm
                        color: clMa.containsMouse ? Theme.e3 : Theme.e1
                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: Theme.dp(13)
                            color: Theme.textSecondary
                        }
                        MouseArea {
                            id: clMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: overlay.closeRequested()
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: Theme.dp(6)
                        contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
                    }

                    ColumnLayout {
                        width: overlay.width > 0 ? (Math.min(overlay.width - Theme.dp(48), Theme.dp(880)) - Theme.dp(212)) : Theme.dp(620)
                        x: Theme.dp(14)
                        spacing: Theme.dp(12)

                        Item { height: Theme.dp(2) }

                        // ══════════ SECTION 1: GENERAL ══════════
                        ColumnLayout {
                            visible: overlay.section === "general"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            SetCard {
                                Text { text: "界面语言（9 国语言）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(5)
                                    Repeater {
                                        model: Backend.availableLocales
                                        delegate: SetBtn {
                                            label: modelData.label
                                            active: Backend.locale === modelData.code
                                            onClicked: Backend.locale = modelData.code
                                        }
                                    }
                                }
                            }

                            SetCard {
                                Text { text: "系统与托盘"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "关闭主窗口时最小化到系统托盘"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "自动清空预览缓存并释放显存，保持极低后台占用"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    TogglePill { checked: Backend.closeToTray; onToggled: function(n) { Backend.closeToTray = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "开机自动启动"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "写入当前用户 HKCU 启动项"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    TogglePill { checked: Backend.autostart; onToggled: function(n) { Backend.autostart = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "启动时最小化到托盘"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "配合开机自启可静默常驻后台"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    TogglePill { checked: Backend.startMinimized; onToggled: function(n) { Backend.startMinimized = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "全局速览选字热键"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "当前状态：" + Backend.quickbarHotkey + (TrayManager.hotkeyRegistered ? " (已注册)" : " (被其他程序占用)"); color: TrayManager.hotkeyRegistered ? Theme.activeGreen : Theme.starAmber; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    RowLayout {
                                        spacing: Theme.dp(4)
                                        Repeater {
                                            model: ListModel {
                                                ListElement { hk: "Alt+`" }
                                                ListElement { hk: "Alt+Space" }
                                                ListElement { hk: "Ctrl+Alt+F" }
                                                ListElement { hk: "Alt+Q" }
                                            }
                                            delegate: SetBtn {
                                                required property string hk
                                                label: hk
                                                active: Backend.quickbarHotkey === hk
                                                onClicked: Backend.quickbarHotkey = hk
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ══════════ SECTION 2: LIBRARY ══════════
                        ColumnLayout {
                            visible: overlay.section === "library"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            SetCard {
                                Text { text: "导入与监视"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "拖拽 / 选择导入模式"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { k: "copy"; lbl: "复制" }
                                            ListElement { k: "move"; lbl: "移动" }
                                            ListElement { k: "link"; lbl: "链接" }
                                        }
                                        delegate: SetBtn {
                                            required property string k
                                            required property string lbl
                                            label: lbl
                                            active: Backend.importMode === k
                                            onClicked: Backend.importMode = k
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "导入新字体后自动启用"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.autoActivateImports; onToggled: function(n) { Backend.autoActivateImports = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "自动监视字体库目录变动"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.watchEnabled; onToggled: function(n) { Backend.watchEnabled = n } }
                                }
                            }

                            // Multi-Library Directories (up to 3 custom libraries!)
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "主字体库与多库切换（最多 3 个自定义库）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; Layout.fillWidth: true }
                                    SetBtn {
                                        label: "+ 添加字体库"
                                        enabledBtn: Backend.libraryDirs.length < 3
                                        onClicked: {
                                            var dir = WinHelper.pickDirectory(overlay.hostWindow, "添加自定义字体库目录")
                                            if (dir) Backend.addLibraryDir(dir)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "默认库：" + Backend.defaultLibraryDir; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                    SetBtn { label: "打开"; onClicked: WinHelper.openPathInExplorer(Backend.defaultLibraryDir) }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "启用自定义字体库目录"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.libraryDirEnabled; onToggled: function(n) { Backend.libraryDirEnabled = n } }
                                }

                                Repeater {
                                    model: Backend.libraryDirs
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.dp(6)
                                        property bool isCurrent: Backend.libraryDirEnabled && Backend.libraryDir === modelData
                                        Text {
                                            text: (isCurrent ? "● " : "○ ") + modelData
                                            color: isCurrent ? Theme.activeGreen : Theme.textSecondary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(10)
                                            elide: Text.ElideMiddle
                                            Layout.fillWidth: true
                                        }
                                        SetBtn { visible: !isCurrent; label: "切换"; onClicked: Backend.switchLibraryDir(modelData) }
                                        SetBtn { label: "打开"; onClicked: WinHelper.openPathInExplorer(modelData) }
                                        SetBtn { label: "移除"; danger: true; onClicked: Backend.removeLibraryDir(modelData) }
                                    }
                                }
                            }

                            // Extra watched directories
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "附加扫描目录"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; Layout.fillWidth: true }
                                    SetBtn {
                                        label: "+ 添加目录"
                                        onClicked: {
                                            var d = WinHelper.pickDirectory(overlay.hostWindow, "添加附加字体扫描目录")
                                            if (d) Backend.addExtraDir(d)
                                        }
                                    }
                                }
                                Text { visible: Backend.extraDirs.length === 0; text: "尚未添加附加目录"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                Repeater {
                                    model: Backend.extraDirs
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true }
                                        SetBtn { label: "移除"; danger: true; onClicked: Backend.removeExtraDir(modelData) }
                                    }
                                }
                            }

                            // Library Copyright Label Resync (Original v7 migration tool!)
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "重算字体库目录版权后缀"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                        Text { text: "仅依据授权文件与字体元数据重命名目录后缀，无证据则保持原名"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    SetBtn { label: "预演"; enabledBtn: !Backend.labelResyncBusy; onClicked: Backend.runLabelResync(true) }
                                    SetBtn { label: "执行重命名"; enabledBtn: !Backend.labelResyncBusy; onClicked: Backend.runLabelResync(false) }
                                }
                                Text {
                                    visible: !!(Backend.labelResyncReport && Backend.labelResyncReport.checked !== undefined)
                                    text: (Backend.labelResyncReport.dryRun ? "[预演] " : "[已执行] ")
                                        + "检查 " + (Backend.labelResyncReport.checked || 0)
                                        + " · 变更 " + (Backend.labelResyncReport.changed || 0)
                                        + " · 不变 " + (Backend.labelResyncReport.unchanged || 0)
                                        + " · 无证据 " + (Backend.labelResyncReport.noEvidence || 0)
                                    color: Theme.activeGreen
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                            }
                        }

                        // ══════════ SECTION 3: INTEGRATIONS & API ══════════
                        ColumnLayout {
                            visible: overlay.section === "integrations"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            // Local HTTP API
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "本地 HTTP API (127.0.0.1)"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; Layout.fillWidth: true }
                                    Text {
                                        text: Backend.apiRunning ? ("运行中 :" + Backend.apiPort) : "未启动"
                                        color: Backend.apiRunning ? Theme.activeGreen : Theme.textTertiary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(10)
                                    }
                                    TogglePill { checked: Backend.apiEnabled; onToggled: function(n) { Backend.apiEnabled = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "监听端口 (0 = 自动)"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Rectangle {
                                        implicitWidth: Theme.dp(80); implicitHeight: Theme.ctlSmH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm
                                        color: Theme.e1; border.width: Theme.hairline(); border.color: portIn.activeFocus ? Theme.accent : Theme.border
                                        TextInput {
                                            id: portIn
                                            anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6)
                                            verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary
                                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                            text: Backend.apiRequestedPort > 0 ? Backend.apiRequestedPort.toString() : ""
                                            onAccepted: Backend.setApiPort(parseInt(text) || 0)
                                        }
                                    }
                                    SetBtn { label: "应用端口"; onClicked: Backend.setApiPort(parseInt(portIn.text) || 0) }
                                }

                                ColumnLayout {
                                    visible: Backend.apiEnabled && Backend.apiToken.length > 0
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(6)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "Token: " + (overlay.tokenVisible ? Backend.apiToken : (Backend.apiToken.slice(0, 6) + "••••••••••••" + Backend.apiToken.slice(-4)))
                                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideMiddle; Layout.fillWidth: true
                                        }
                                        SetBtn { label: overlay.tokenVisible ? "隐藏" : "显示"; onClicked: overlay.tokenVisible = !overlay.tokenVisible }
                                        SetBtn { label: "复制"; onClicked: Backend.copyText(Backend.apiToken, "已复制 API Bearer Token") }
                                        SetBtn { label: "重置"; onClicked: Backend.resetApiToken() }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "允许危险操作（删除 / 清空回收站 / 去重）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                        TogglePill { checked: Backend.apiDangerous; onToggled: function(n) { Backend.apiDangerous = n } }
                                    }
                                    // Dangerous Client Allowlist
                                    RowLayout {
                                        visible: Backend.apiDangerous
                                        Layout.fillWidth: true
                                        spacing: Theme.dp(5)
                                        Text { text: "危险操作授权客户端:"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                        Repeater {
                                            model: ListModel {
                                                ListElement { cid: "api"; label: "HTTP API" }
                                                ListElement { cid: "mcp"; label: "MCP" }
                                            }
                                            delegate: SetBtn {
                                                required property string cid
                                                required property string label
                                                property bool allowed: Backend.apiDangerousAllow.indexOf(cid) >= 0
                                                label: (allowed ? "✓ " : "") + label
                                                active: allowed
                                                onClicked: Backend.setApiDangerousAllow(cid, !allowed)
                                            }
                                        }
                                    }
                                }
                            }

                            // Affinity Live Link
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "Affinity 软件实时联动"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                        Text {
                                            text: !Backend.affinityEnabled ? "未启用"
                                                : (Backend.affinityStatus.reachable
                                                    ? ("已连接" + (Backend.affinityStatus.version ? (" · " + Backend.affinityStatus.version) : "") + " · 打开文档 " + (Backend.affinityStatus.docCount || 0))
                                                    : "等待 Affinity 运行...")
                                            color: Backend.affinityStatus.reachable ? Theme.activeGreen : Theme.textTertiary
                                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                        }
                                    }
                                    TogglePill { checked: Backend.affinityEnabled; onToggled: function(n) { Backend.affinityEnabled = n } }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "退出时自动停用 Affinity 联动启用的字体"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.affinityDeactivateOnQuit; onToggled: function(n) { Backend.affinityDeactivateOnQuit = n } }
                                }
                            }

                            // Online Fonts + Plugins Directory
                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "允许联网浏览 Google Fonts / Fontsource 在线字库"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.onlineFontsEnabled; onToggled: function(n) { Backend.onlineFontsEnabled = n } }
                                }
                                Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "插件目录与清单（已扫描 " + Backend.installedPlugins.length + " 个）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "Qt 原生版不含 WebView2，因此不内嵌网页版插件中心 (workshop.html)；外部脚本/插件可通过本地 HTTP API 接入。"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    }
                                    SetBtn { label: "刷新"; onClicked: Backend.refreshPlugins() }
                                    SetBtn { label: "打开插件目录"; onClicked: WinHelper.openPathInExplorer(Backend.pluginsDir) }
                                }
                            }
                        }

                        // ══════════ SECTION 4: DATA & CLEANUP ══════════
                        ColumnLayout {
                            visible: overlay.section === "data"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            SetCard {
                                Text { text: "迁移与备份"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "仅导出 / 导入整理数据 (JSON)"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "包含标签、颜色、分组、快照、收藏、备注、评分与版权标记（轻量秒级）"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    SetBtn {
                                        label: "导出 JSON"
                                        onClicked: {
                                            var dst = WinHelper.pickSaveFile(overlay.hostWindow, "导出整理数据", "FontManager-curation.json", "JSON (*.json)", "*.json")
                                            if (dst) Backend.exportCurationJson(dst)
                                        }
                                    }
                                    SetBtn {
                                        label: "导入 JSON"
                                        onClicked: {
                                            var src = WinHelper.pickOpenFile(overlay.hostWindow, "导入整理数据", "JSON (*.json)", "*.json")
                                            if (src) Backend.importCurationJson(src)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "完整字体库整包搬家 (.P-FontManager)"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11) }
                                        Text { text: "打包全部字体文件与整理数据用于换机迁移"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    SetBtn {
                                        label: "导出整包"
                                        enabledBtn: !Backend.busy
                                        onClicked: {
                                            var dst = WinHelper.pickSaveFile(overlay.hostWindow, "导出完整字体库包", "ZFonts-backup.P-FontManager", "FontManager Pack (*.P-FontManager)", "*.P-FontManager")
                                            if (dst) Backend.exportLibraryPack(dst)
                                        }
                                    }
                                    SetBtn {
                                        label: "导入整包"
                                        enabledBtn: !Backend.busy
                                        onClicked: {
                                            var src = WinHelper.pickOpenFile(overlay.hostWindow, "导入字体库包", "FontManager Pack (*.P-FontManager)", "*.P-FontManager")
                                            if (src) Backend.importLibraryPack(src)
                                        }
                                    }
                                }
                            }

                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "重复字体检测与系统字体去重"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                        Text { text: "SHA-256 精确文件查重、同名同字重检测，以及一键清理与系统重复的副本"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                                    }
                                    SetBtn { label: "打开查重清理"; onClicked: overlay.openDuplicates() }
                                }
                            }

                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "预览光栅缓存（已用 " + Backend.cacheMegabytes.toFixed(1) + " / " + Backend.cacheLimitMegabytes.toFixed(0) + " MB）"
                                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true
                                    }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { mb: 16 }
                                            ListElement { mb: 32 }
                                            ListElement { mb: 64 }
                                            ListElement { mb: 128 }
                                        }
                                        delegate: SetBtn {
                                            required property int mb
                                            label: mb + " MB"
                                            active: Math.round(Backend.cacheLimitMegabytes) === mb
                                            onClicked: Backend.setPreviewCacheLimitMb(mb)
                                        }
                                    }
                                    SetBtn {
                                        label: "立即清理"
                                        onClicked: {
                                            Backend.clearPreviewCache()
                                            if (overlay.hostWindow) WinHelper.releaseGpuResources(overlay.hostWindow)
                                            WinHelper.trimProcessMemory()
                                        }
                                    }
                                }
                            }
                        }

                        // ══════════ SECTION 5: APPEARANCE & FONT ENGINE ══════════
                        ColumnLayout {
                            visible: overlay.section === "appearance"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            SetCard {
                                Text { text: "主题与窗口边框光晕"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "界面主题"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { k: "dark"; lbl: "深色" }
                                            ListElement { k: "light"; lbl: "浅色" }
                                            ListElement { k: "system"; lbl: "跟随系统" }
                                        }
                                        delegate: SetBtn {
                                            required property string k
                                            required property string lbl
                                            label: lbl
                                            active: Backend.themePref === k
                                            onClicked: Backend.themePref = k
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Win11 窗口边框光晕"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { k: "none"; lbl: "默认" }
                                            ListElement { k: "subtle"; lbl: "极简灰" }
                                            ListElement { k: "blue"; lbl: "蔚蓝" }
                                            ListElement { k: "green"; lbl: "翠绿" }
                                            ListElement { k: "amber"; lbl: "琥珀" }
                                            ListElement { k: "violet"; lbl: "紫罗兰" }
                                        }
                                        delegate: SetBtn {
                                            required property string k
                                            required property string lbl
                                            label: lbl
                                            active: Backend.frameGlow === k
                                            onClicked: Backend.frameGlow = k
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "界面缩放比例"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { v: 0.0; lbl: "自动" }
                                            ListElement { v: 0.85; lbl: "85%" }
                                            ListElement { v: 1.0; lbl: "100%" }
                                            ListElement { v: 1.1; lbl: "110%" }
                                            ListElement { v: 1.25; lbl: "125%" }
                                            ListElement { v: 1.5; lbl: "150%" }
                                        }
                                        delegate: SetBtn {
                                            required property real v
                                            required property string lbl
                                            label: lbl
                                            active: Math.abs(Backend.uiScalePref - v) < 0.02
                                            onClicked: Backend.uiScalePref = v
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "减弱动效"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    TogglePill { checked: Backend.reduceMotion; onToggled: function(n) { Backend.reduceMotion = n } }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "界面反馈音效"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { k: "off"; lbl: "关闭" }
                                            ListElement { k: "subtle"; lbl: "轻柔" }
                                            ListElement { k: "on"; lbl: "开启" }
                                        }
                                        delegate: SetBtn {
                                            required property string k
                                            required property string lbl
                                            label: lbl
                                            active: Backend.soundLevel === k
                                            onClicked: Backend.soundLevel = k
                                        }
                                    }
                                }
                            }

                            // Built-in Font Rendering Info & Mode
                            SetCard {
                                Text { text: "内置字体渲染引擎（不使用 Windows GDI / DirectWrite）"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                Text {
                                    text: "界面统一使用「微软雅黑 (Microsoft YaHei)」，由 Qt 内置 FreeType 2 + HarfBuzz 独立渲染；字体预览由纯 Rust Swash 以 1:1 物理像素光栅化输出，完全不受 Windows ClearType / MacType 影响。"
                                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Qt 内置文本渲染管线（重启生效）"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); Layout.fillWidth: true }
                                    Repeater {
                                        model: ListModel {
                                            ListElement { k: "freetype"; lbl: "FreeType 像素级 (推荐)" }
                                            ListElement { k: "curve"; lbl: "GPU 矢量曲线" }
                                            ListElement { k: "sdf"; lbl: "Qt 距离场" }
                                        }
                                        delegate: SetBtn {
                                            required property string k
                                            required property string lbl
                                            label: lbl
                                            active: Backend.textRenderMode === k
                                            onClicked: Backend.textRenderMode = k
                                        }
                                    }
                                }
                            }
                        }

                        // ══════════ SECTION 6: UPDATE ══════════
                        ColumnLayout {
                            visible: overlay.section === "update"
                            Layout.fillWidth: true
                            spacing: Theme.dp(12)

                            SetCard {
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 2
                                        Text { text: "当前版本：FontManager v" + Backend.version + " (Qt 6 + Rust)"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                                        Text {
                                            text: Backend.checkingUpdate ? "正在检查 GitHub 发布..."
                                                : (Backend.updateAvailable ? ("发现新版本：v" + Backend.latestVersion) : "点击右侧检查最新发行版本")
                                            color: Backend.updateAvailable ? Theme.activeGreen : Theme.textTertiary
                                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                        }
                                    }
                                    SetBtn { label: Backend.checkingUpdate ? "检查中..." : "检查更新"; enabledBtn: !Backend.checkingUpdate; onClicked: Backend.checkForUpdate(true) }
                                    SetBtn { visible: Backend.updateAvailable && Backend.updateUrl.length > 0; label: "打开发布页 ↗"; onClicked: WinHelper.openExternalUrl(Backend.updateUrl) }
                                }
                                Text {
                                    visible: Backend.updateNotes.length > 0
                                    text: Backend.updateNotes
                                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                    wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                        }

                        Item { height: Theme.dp(16) }
                    }
                }
            }
        }
    }
}
