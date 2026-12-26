import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

// Integrated frameless custom titlebar (matches Theme palette, hosts global actions + native window controls).
Rectangle {
    id: tb
    property var hostWindow: null
    property bool sidebarCollapsed: false

    readonly property bool isMaximized: !!(hostWindow && hostWindow.visibility === Window.Maximized)
    readonly property real rightControlsWidth: rightControls.width

    signal toggleSidebar()
    signal openQuickBar()
    signal openDocFonts()
    signal openSettings()
    signal openUpdateSettings()

    implicitHeight: Theme.dp(36)
    color: Theme.sidebarBg

    // Subtle bottom hairline separator
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    component ActionBtn: Rectangle {
        id: ab
        property string iconName: ""
        property string tip: ""
        property bool enabledBtn: true
        property bool spinning: false
        property bool statusDot: false
        signal clicked()

        implicitWidth: Theme.dp(32)
        implicitHeight: Theme.dp(26)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radiusSm
        opacity: enabledBtn ? 1.0 : 0.45
        color: abMa.pressed ? Theme.e3 : (abMa.containsMouse ? Theme.e2 : "transparent")
        scale: (abMa.pressed && enabledBtn) ? 0.94 : 1.0
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }

        LucideIcon {
            anchors.centerIn: parent
            name: ab.iconName
            size: Theme.dp(14)
            color: abMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
            cutoutColor: abMa.pressed ? Theme.e3 : (abMa.containsMouse ? Theme.e2 : tb.color)
            RotationAnimation on rotation {
                running: ab.spinning && !Theme.reduceMotion
                from: 0; to: 360; duration: 1100; loops: Animation.Infinite
            }
        }
        Rectangle {
            visible: ab.statusDot
            anchors.right: parent.right; anchors.top: parent.top
            anchors.rightMargin: Theme.dp(5); anchors.topMargin: Theme.dp(4)
            width: Theme.dp(5); height: Theme.dp(5); radius: width / 2
            color: Theme.activeGreen
        }
        MouseArea {
            id: abMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: ab.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: ab.clicked()
        }
        ToolTip.visible: abMa.containsMouse && ab.tip.length > 0
        ToolTip.delay: 420
        ToolTip.text: ab.tip
    }

    component WinCtrlBtn: Rectangle {
        id: wc
        property string iconName: ""
        property int iconSize: 12
        property string tip: ""
        property bool isClose: false
        signal clicked()

        implicitWidth: Theme.dp(44)
        Layout.fillHeight: true
        color: wc.isClose
            ? (wcMa.pressed ? "#c50f1f" : (wcMa.containsMouse ? "#e81123" : "transparent"))
            : (wcMa.pressed ? Theme.e3 : (wcMa.containsMouse ? Theme.e2 : "transparent"))
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

        LucideIcon {
            anchors.centerIn: parent
            name: wc.iconName
            size: Theme.dp(wc.iconSize)
            strokeWidth: 1.5
            color: (wc.isClose && wcMa.containsMouse) ? "#ffffff"
                : (wcMa.containsMouse ? Theme.textPrimary : Theme.textSecondary)
        }
        MouseArea {
            id: wcMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.ArrowCursor
            onClicked: wc.clicked()
        }
        ToolTip.visible: wcMa.containsMouse && wc.tip.length > 0
        ToolTip.delay: 500
        ToolTip.text: wc.tip
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Brand mark + single title + version (non-interactive; natively dragged via Win32 HTCAPTION)
        RowLayout {
            Layout.leftMargin: Theme.dp(12)
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.dp(8)

            Image {
                source: "qrc:/qt/qml/FontManager/resources/app-icon.png"
                Layout.preferredWidth: Theme.dp(18)
                Layout.preferredHeight: Theme.dp(18)
                Layout.alignment: Qt.AlignVCenter
                sourceSize: Qt.size(Math.round(Theme.dp(18) * Math.max(1.0, Theme.dpr)), Math.round(Theme.dp(18) * Math.max(1.0, Theme.dpr)))
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
            Text {
                text: "FontManager"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: Font.DemiBold
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: "v" + Backend.version
                color: Theme.textTertiary
                font.family: Theme.fontMono
                font.pixelSize: Theme.fs(10)
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // Drag region spacer
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        // Right interactive controls (excluded from HTCAPTION so all clicks/hovers stay responsive)
        RowLayout {
            id: rightControls
            Layout.fillHeight: true
            spacing: 0

            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: Theme.dp(2)

                Rectangle {
                    id: updPill
                    visible: Backend.updateAvailable || Backend.updatePhase === "downloading" || Backend.updatePhase === "verifying" || Backend.updatePhase === "installing"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: Theme.dp(4)
                    implicitHeight: Theme.dp(22)
                    implicitWidth: updRow.implicitWidth + Theme.dp(14)
                    radius: Theme.dp(11)
                    color: updMa.containsMouse ? Theme.e3 : Theme.e2
                    border.width: Theme.hairline()
                    border.color: Backend.updatePhase === "ready" ? Theme.greenBorder : Theme.focusBlueBorder
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                    RowLayout {
                        id: updRow
                        anchors.centerIn: parent
                        spacing: Theme.dp(5)
                        Rectangle {
                            width: Theme.dp(6); height: Theme.dp(6); radius: Theme.dp(3)
                            color: Backend.updatePhase === "ready" ? Theme.activeGreen : Theme.focusBlue
                        }
                        Text {
                            text: Backend.updatePhase === "installing" ? Theme.t("qt.update.pillInstalling", "正在更新…")
                                : Backend.updatePhase === "verifying" ? Theme.t("qt.update.pillVerifying", "校验更新…")
                                : Backend.updatePhase === "downloading" ? Theme.t("qt.update.pillDownloading", "下载更新 {percent}%", { percent: Backend.updateProgressPercent })
                                : Backend.updatePhase === "ready" ? Theme.t("qt.update.pillReady", "v{version} 已就绪", { version: Backend.latestVersion })
                                : Theme.t("qt.update.pillAvailable", "新版本 v{version}", { version: Backend.latestVersion })
                            color: Theme.textPrimary
                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium
                        }
                    }
                    MouseArea {
                        id: updMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tb.openUpdateSettings()
                    }
                    ToolTip.visible: updMa.containsMouse
                    ToolTip.delay: 350
                    ToolTip.text: Backend.updateAutoSilentPending
                        ? Theme.t("qt.update.pillTipReady", "新版本 v{version} 已下载就绪，点击打开更新设置或立即重启安装（退出时也会自动静默更新）", { version: Backend.latestVersion })
                        : Theme.t("qt.update.pillTipInfo", "点击查看 v{version} 更新详情", { version: Backend.latestVersion })
                }

                ActionBtn {
                    iconName: "panel-left"
                    tip: tb.sidebarCollapsed
                        ? Theme.t("qt.tb.showSidebar", "展开左侧栏 (Ctrl+\\)")
                        : Theme.t("qt.tb.hideSidebar", "折叠左侧栏 (Ctrl+\\)")
                    onClicked: tb.toggleSidebar()
                }
                ActionBtn {
                    iconName: "refresh-cw"
                    tip: Backend.scanning ? Theme.t("qt.tb.scanning", "正在扫描字体库...") : Theme.t("qt.tb.rescan", "重新扫描字体库 (F5)")
                    enabledBtn: !Backend.scanning
                    spinning: Backend.scanning
                    onClicked: Backend.startScan()
                }
                ActionBtn {
                    iconName: "import-folder"
                    tip: Theme.t("qt.tb.importFolder", "导入字体文件夹")
                    onClicked: {
                        var dir = WinHelper.pickDirectory(tb.hostWindow, Theme.t("qt.tb.importFolder", "导入字体文件夹"))
                        if (dir) Backend.importLocalPaths([dir], Backend.importMode)
                    }
                }
                ActionBtn {
                    iconName: "file-search"
                    statusDot: Backend.psRunning
                    tip: Backend.psRunning
                        ? Theme.t("qt.tb.docFontsRunning", "检测与替换 Photoshop 缺失字体（PS 运行中 · Ctrl+Shift+P）")
                        : Theme.t("qt.tb.docFonts", "设计文档字体检测与替换 (Ctrl+Shift+P)")
                    onClicked: tb.openDocFonts()
                }
                ActionBtn {
                    iconName: "panel-top"
                    tip: Theme.t("qt.tb.quickbar", "速览选字 ({hotkey})", { hotkey: Backend.quickbarHotkey })
                    onClicked: tb.openQuickBar()
                }
                ActionBtn {
                    iconName: "settings"
                    tip: Theme.t("qt.tb.settings", "设置 (Ctrl+,)")
                    onClicked: tb.openSettings()
                }
            }

            Rectangle {
                Layout.leftMargin: Theme.dp(6)
                Layout.rightMargin: Theme.dp(4)
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Theme.hairline()
                implicitHeight: Theme.dp(14)
                color: Theme.border
            }

            WinCtrlBtn {
                iconName: "minus"
                iconSize: 13
                tip: Theme.t("titlebar.minimize", "最小化")
                onClicked: WinHelper.minimizeWindow(tb.hostWindow)
            }
            WinCtrlBtn {
                iconName: tb.isMaximized ? "restore" : "square"
                iconSize: 11
                tip: tb.isMaximized ? Theme.t("qt.tb.restore", "还原窗口") : Theme.t("titlebar.maximize", "最大化")
                onClicked: WinHelper.toggleMaximize(tb.hostWindow)
            }
            WinCtrlBtn {
                iconName: "x"
                iconSize: 13
                isClose: true
                tip: Backend.closeToTray ? Theme.t("qt.tb.minToTray", "最小化到托盘") : Theme.t("titlebar.close", "关闭")
                onClicked: if (tb.hostWindow) tb.hostWindow.close()
            }
        }
    }
}
