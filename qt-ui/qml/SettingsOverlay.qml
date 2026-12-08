import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: settingsOverlay
    color: Theme.dark ? "#d008080a" : "#d0f4f4f6"

    required property var hostWindow
    signal closeRequested()

    MouseArea {
        anchors.fill: parent
        onClicked: settingsOverlay.closeRequested()
    }

    component ToggleRow: RowLayout {
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled(bool nextVal)

        Layout.fillWidth: true
        spacing: Theme.dp(12)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(2)
            Text {
                text: title
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: Font.Medium
            }
            Text {
                visible: subtitle !== ""
                text: subtitle
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }

        Rectangle {
            width: Theme.dp(38)
            height: Theme.dp(20)
            radius: height / 2
            color: checked ? Theme.activeGreen : Theme.e3
            border.width: Theme.hairline()
            border.color: Theme.border
            Rectangle {
                width: parent.height - Theme.dp(4)
                height: width
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: checked ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                color: "#ffffff"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: toggled(!checked)
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(740))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(700))
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(20)
            spacing: Theme.dp(14)

            // Title bar
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "设置与字库管理"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(16)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                Rectangle {
                    width: Theme.dp(28)
                    height: Theme.dp(28)
                    radius: Theme.radiusSm
                    color: closeSetMa.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(12)
                    }
                    MouseArea {
                        id: closeSetMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsOverlay.closeRequested()
                    }
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    width: settingsOverlay.width > 0
                        ? Math.min(settingsOverlay.width - Theme.dp(88), Theme.dp(696))
                        : Theme.dp(660)
                    spacing: Theme.dp(16)

                    // Section 1: Library Directories
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: libCol.implicitHeight + Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: libCol
                            anchors.fill: parent
                            anchors.margins: Theme.dp(12)
                            spacing: Theme.dp(10)

                            Text {
                                text: "字体库与扫描目录"
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.DemiBold
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.dp(8)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(2)
                                    Text {
                                        text: "托管字体库目录"
                                        color: Theme.textSecondary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    Text {
                                        text: Backend.libraryDir
                                        color: Theme.textPrimary
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fs(10)
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }
                                }
                                Rectangle {
                                    height: Theme.ctlSmH
                                    width: openLibTxt.implicitWidth + Theme.dp(14)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    Text {
                                        id: openLibTxt
                                        anchors.centerIn: parent
                                        text: "打开目录"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: WinHelper.openPathInExplorer(Backend.libraryDir)
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "额外扫描目录 (" + Backend.extraDirs.length + ")"
                                    color: Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: Theme.ctlSmH
                                    width: addDirTxt.implicitWidth + Theme.dp(14)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    Text {
                                        id: addDirTxt
                                        anchors.centerIn: parent
                                        text: "+ 添加目录"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var dir = WinHelper.pickDirectory(settingsOverlay.hostWindow, "选择额外字体扫描目录")
                                            if (dir) Backend.addExtraDir(dir)
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: Backend.extraDirs
                                delegate: RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(8)
                                    Text {
                                        text: modelData
                                        color: Theme.textSecondary
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fs(10)
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: "移除"
                                        color: Theme.expiryRed
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(10)
                                        MouseArea {
                                            anchors.fill: parent
                                            anchors.margins: -Theme.dp(3)
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Backend.removeExtraDir(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Section 2: Import, Watcher, Online & Affinity switches
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: behCol.implicitHeight + Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: behCol
                            anchors.fill: parent
                            anchors.margins: Theme.dp(12)
                            spacing: Theme.dp(12)

                            Text {
                                text: "导入、监听与集成"
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.DemiBold
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.dp(8)
                                Text {
                                    text: "拖拽导入模式"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(12)
                                    Layout.fillWidth: true
                                }
                                Repeater {
                                    model: ListModel {
                                        ListElement { modeKey: "copy"; label: "复制到字库" }
                                        ListElement { modeKey: "move"; label: "移动到字库" }
                                        ListElement { modeKey: "link"; label: "原位链接" }
                                    }
                                    delegate: Rectangle {
                                        required property string modeKey
                                        required property string label
                                        property bool active: Backend.importMode === modeKey
                                        height: Theme.ctlSmH
                                        width: impLbl.implicitWidth + Theme.dp(14)
                                        radius: Theme.radiusSm
                                        color: active ? Theme.e4 : Theme.e2
                                        border.width: Theme.hairline()
                                        border.color: active ? Theme.accent : Theme.border
                                        Text {
                                            id: impLbl
                                            anchors.centerIn: parent
                                            text: parent.label
                                            color: parent.active ? Theme.textPrimary : Theme.textSecondary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(11)
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Backend.importMode = parent.modeKey
                                        }
                                    }
                                }
                            }

                            ToggleRow {
                                title: "导入后自动启用新字体"
                                subtitle: "单次导入少于 64 个字面时自动激活到系统"
                                checked: Backend.autoActivateImports
                                onToggled: function(v) { Backend.autoActivateImports = v }
                            }

                            ToggleRow {
                                title: "自动监听字库目录变动"
                                subtitle: "向字体库或额外目录增删字体文件时自动防抖重扫"
                                checked: Backend.watchEnabled
                                onToggled: function(v) { Backend.watchEnabled = v }
                            }

                            ToggleRow {
                                title: "允许访问在线字体目录 (Google Fonts / Fontsource)"
                                subtitle: "仅访问白名单开源字体源，不上传任何本地字库信息"
                                checked: Backend.onlineFontsEnabled
                                onToggled: function(v) { Backend.onlineFontsEnabled = v }
                            }

                            ToggleRow {
                                title: "设计软件协同模式 (Affinity / Adobe)"
                                subtitle: "配合 PS / AI / CorelDRAW 一键套用与自动激活缺字"
                                checked: Backend.affinityEnabled
                                onToggled: function(v) { Backend.affinityEnabled = v }
                            }

                            ToggleRow {
                                title: "关闭主窗口时最小化到系统托盘"
                                subtitle: "隐藏到托盘后自动清空光栅缓存与显存，支持全局快捷键 Alt+` 跨软件呼出速览选字"
                                checked: Backend.closeToTray
                                onToggled: function(v) { Backend.closeToTray = v }
                            }
                        }
                    }

                    // Section 3: Library Pack Backup / Restore
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: packCol.implicitHeight + Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: packCol
                            anchors.fill: parent
                            anchors.margins: Theme.dp(12)
                            spacing: Theme.dp(10)

                            Text {
                                text: "字库整包迁移 (.P-FontManager)"
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "打包导出托管字体库与全部收藏/标签/分组/快照元数据（支持 2 GB 自动分卷），用于换机迁移或备份。"
                                color: Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                            RowLayout {
                                spacing: Theme.dp(10)
                                Rectangle {
                                    height: Theme.ctlH
                                    width: expPackTxt.implicitWidth + Theme.dp(20)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    Text {
                                        id: expPackTxt
                                        anchors.centerIn: parent
                                        text: "导出整包 (.P-FontManager)"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !Backend.busy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var dst = WinHelper.pickSaveFile(
                                                settingsOverlay.hostWindow,
                                                "导出字库整包",
                                                "FontManager-Library.P-FontManager",
                                                "FontManager Library Pack (*.P-FontManager)",
                                                "*.P-FontManager")
                                            if (dst) Backend.exportLibraryPack(dst)
                                        }
                                    }
                                }
                                Rectangle {
                                    height: Theme.ctlH
                                    width: impPackTxt.implicitWidth + Theme.dp(20)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    Text {
                                        id: impPackTxt
                                        anchors.centerIn: parent
                                        text: "导入整包 (.P-FontManager)"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !Backend.busy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var src = WinHelper.pickOpenFile(
                                                settingsOverlay.hostWindow,
                                                "导入字库整包",
                                                "FontManager Library Pack (*.P-FontManager)",
                                                "*.P-FontManager")
                                            if (src) Backend.importLibraryPack(src)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Section 4: 4K Display & Memory Cache Budget
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: memCol.implicitHeight + Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: memCol
                            anchors.fill: parent
                            anchors.margins: Theme.dp(12)
                            spacing: Theme.dp(10)

                            Text {
                                text: "4K 渲染与内存预算"
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.DemiBold
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.dp(8)
                                Text {
                                    text: "预览光栅缓存上限"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(12)
                                    Layout.fillWidth: true
                                }
                                Repeater {
                                    model: ListModel {
                                        ListElement { mb: 16; label: "16 MB" }
                                        ListElement { mb: 32; label: "32 MB" }
                                        ListElement { mb: 64; label: "64 MB" }
                                        ListElement { mb: 128; label: "128 MB" }
                                    }
                                    delegate: Rectangle {
                                        required property int mb
                                        required property string label
                                        property bool active: Math.round(Backend.cacheLimitMegabytes) === mb
                                        height: Theme.ctlSmH
                                        width: capTxt.implicitWidth + Theme.dp(12)
                                        radius: Theme.radiusSm
                                        color: active ? Theme.e4 : Theme.e2
                                        border.width: Theme.hairline()
                                        border.color: active ? Theme.accent : Theme.border
                                        Text {
                                            id: capTxt
                                            anchors.centerIn: parent
                                            text: parent.label
                                            color: parent.active ? Theme.textPrimary : Theme.textSecondary
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fs(10)
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Backend.setPreviewCacheLimitMb(parent.mb)
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "实时 RSS " + Backend.rssMegabytes.toFixed(1) + " MB  ·  缓存 "
                                          + Backend.cacheMegabytes.toFixed(1) + " MB  ·  DPR "
                                          + Theme.dpr.toFixed(2) + "x"
                                    color: Theme.textSecondary
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fs(10)
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: Theme.ctlSmH
                                    width: relTxt.implicitWidth + Theme.dp(14)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    Text {
                                        id: relTxt
                                        anchors.centerIn: parent
                                        text: "释放缓存与显存"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Backend.clearPreviewCache()
                                            WinHelper.releaseGpuResources(settingsOverlay.hostWindow)
                                            WinHelper.trimProcessMemory()
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "数据目录: " + Backend.dataRoot
                                color: Theme.textTertiary
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fs(10)
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // Section 5: Version & Update Check
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: updCol.implicitHeight + Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: updCol
                            anchors.fill: parent
                            anchors.margins: Theme.dp(12)
                            spacing: Theme.dp(8)

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "关于与版本更新 (FontManager Qt 6 · v" + Backend.version + ")"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.Medium
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: Theme.ctlSmH
                                    width: chkUpdTxt.implicitWidth + Theme.dp(14)
                                    radius: Theme.radiusSm
                                    color: Theme.e2
                                    border.width: Theme.hairline()
                                    border.color: Theme.borderHover
                                    opacity: Backend.checkingUpdate ? 0.5 : 1.0
                                    Text {
                                        id: chkUpdTxt
                                        anchors.centerIn: parent
                                        text: Backend.checkingUpdate ? "检查中..." : "检查更新"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !Backend.checkingUpdate
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Backend.checkForUpdate(true)
                                    }
                                }
                            }

                            RowLayout {
                                visible: Backend.updateAvailable
                                Layout.fillWidth: true
                                spacing: Theme.dp(8)
                                Text {
                                    text: "发现新版本 v" + Backend.latestVersion
                                    color: Theme.activeGreen
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.DemiBold
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: Theme.ctlSmH
                                    width: openRelTxt.implicitWidth + Theme.dp(14)
                                    radius: Theme.radiusSm
                                    color: Theme.accent
                                    Text {
                                        id: openRelTxt
                                        anchors.centerIn: parent
                                        text: "打开发布页下载"
                                        color: Theme.canvas
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: WinHelper.openExternalUrl(Backend.updateUrl)
                                    }
                                }
                            }

                            Text {
                                visible: Backend.updateNotes !== ""
                                text: Backend.updateNotes
                                color: Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }

                            Text {
                                text: "全局快捷键 Alt+`：" + (TrayManager.hotkeyRegistered ? "已注册（任意软件可呼出速览选字）" : "未注册（可能与其他软件冲突）")
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                            }
                        }
                    }
                }
            }
        }
    }
}
