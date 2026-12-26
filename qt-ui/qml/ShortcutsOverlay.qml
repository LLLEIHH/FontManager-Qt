import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: scOverlay
    color: Theme.scrim

    signal closeRequested()

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true; acceptedButtons: Qt.AllButtons
        onWheel: function(w) { w.accepted = true }
        onClicked: scOverlay.closeRequested()
    }

    Rectangle {
        id: scCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Theme.dp(12)
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(500))
        height: Math.min(parent.height - Theme.dp(56), scCol.implicitHeight + Theme.dp(74))
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: scCard.radius; anchors.rightMargin: scCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(6); anchors.bottomMargin: -Theme.dp(10)
            anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
            radius: scCard.radius; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: scCard.radius; color: Theme.shadowDeep
        }

        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Sticky Header
            Item {
                Layout.fillWidth: true; implicitHeight: Theme.dp(48)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(18); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(8)
                    LucideIcon { name: "keyboard"; size: Theme.dp(15); color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
                    Text {
                        text: Theme.t("shortcuts.title", "快捷键")
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold
                        Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
                    }
                    UiBtn { iconName: "x"; ghost: true; btnHeight: 26; hPad: 0; iconSize: 13; onClicked: scOverlay.closeRequested() }
                }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }
            }

            // Scrollable Grouped Shortcuts List
            Flickable {
                id: scFlick
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; boundsBehavior: Flickable.StopAtBounds
                contentWidth: width; contentHeight: scCol.implicitHeight + Theme.dp(28)
                ScrollBar.vertical: UiScrollBar {}

                ColumnLayout {
                    id: scCol
                    x: Theme.dp(18); y: Theme.dp(14)
                    width: scFlick.width - Theme.dp(36)
                    spacing: Theme.dp(14)

                    Repeater {
                        model: {
                            var _r = Theme.localeRev
                            return [
                                {
                                    group: Theme.t("qt.pal.catNav", "导航"),
                                    items: [
                                        { keys: "Ctrl + K", desc: Theme.t("qt.sc.cmdPalette", "打开命令面板（快捷跳转 / 搜索字族）") },
                                        { keys: "Ctrl + F", desc: Theme.t("qt.sc.focusSearch", "聚焦顶部搜索框") },
                                        { keys: "Ctrl + \\", desc: Theme.t("qt.sc.toggleSidebar", "折叠 / 展开左侧导航栏") },
                                        { keys: "↑ / ↓", desc: Theme.t("qt.sc.navList", "上下切换选中的字体并联动详情预览") },
                                        { keys: "Esc", desc: Theme.t("qt.sc.esc", "关闭浮层 / 详情页 / 清空多选") }
                                    ]
                                },
                                {
                                    group: Theme.t("side.library", "字体库"),
                                    items: [
                                        { keys: "Space", desc: Theme.t("qt.sc.toggleActive", "快速启用 / 停用当前选中的字体") },
                                        { keys: "F", desc: Theme.t("qt.sc.toggleFav", "收藏 / 取消收藏当前选中的字体") },
                                        { keys: "Ctrl + A", desc: Theme.t("qt.sc.selectAll", "全选当前筛选结果") },
                                        { keys: "Ctrl + Click", desc: Theme.t("qt.sc.multiSelect", "多选 / 取消勾选字族卡片") },
                                        { keys: "F5", desc: Theme.t("qt.sc.rescan", "重新扫描本地字体库") }
                                    ]
                                },
                                {
                                    group: Theme.t("qt.pal.catTools", "工具"),
                                    items: [
                                        { keys: "Ctrl + Shift + C", desc: Theme.t("qt.sc.compare", "打开多字族并排对比") },
                                        { keys: "Ctrl + Shift + D", desc: Theme.t("qt.sc.duplicates", "打开字体重复检测与清理") },
                                        { keys: "Ctrl + Shift + P", desc: Theme.t("qt.sc.docFonts", "检测与替换 Photoshop 文档缺失字体") },
                                        { keys: "Ctrl + Shift + Q", desc: Theme.t("qt.sc.quickbar", "打开速览选字浮窗 (QuickBar)") },
                                        { keys: Backend.quickbarHotkey, desc: Theme.t("qt.sc.globalQuickbar", "全局跨软件呼出速览选字浮窗") },
                                        { keys: "Ctrl + ,", desc: Theme.t("qt.sc.settings", "打开设置与字库管理") },
                                        { keys: "F1", desc: Theme.t("qt.sc.help", "显示 / 关闭快捷键说明") }
                                    ]
                                }
                            ]
                        }
                        delegate: ColumnLayout {
                            id: grpBlock
                            required property var modelData
                            Layout.fillWidth: true; spacing: Theme.dp(6)

                            Text {
                                text: grpBlock.modelData.group
                                color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold
                            }

                            Repeater {
                                model: grpBlock.modelData.items
                                delegate: RowLayout {
                                    id: scRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: Theme.dp(12)

                                    Rectangle {
                                        implicitHeight: Theme.dp(23)
                                        implicitWidth: Math.max(Theme.dp(118), keyTxt.implicitWidth + Theme.dp(16))
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: Theme.radiusXs
                                        color: Theme.dark ? Theme.e2 : Theme.surfaceSunken
                                        border.width: Theme.hairline()
                                        border.color: Theme.border
                                        Text {
                                            id: keyTxt
                                            anchors.centerIn: parent
                                            text: scRow.modelData.keys
                                            color: Theme.textPrimary
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fs(10)
                                        }
                                    }

                                    Text {
                                        text: scRow.modelData.desc
                                        color: Theme.textSecondary
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fs(11.5)
                                        wrapMode: Text.Wrap
                                        Layout.fillWidth: true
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
