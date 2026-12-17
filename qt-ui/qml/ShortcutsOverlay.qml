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
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(460))
        implicitHeight: scCol.implicitHeight + Theme.dp(36)
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            id: scCol
            anchors.fill: parent
            anchors.margins: Theme.dp(18)
            spacing: Theme.dp(10)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: Theme.t("shortcuts.title", "快捷键")
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(15)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                Text {
                    text: "✕"
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fs(13)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: scOverlay.closeRequested()
                    }
                }
            }

            Repeater {
                model: {
                    var _r = Theme.localeRev
                    return [
                        { keys: "Ctrl + K", desc: Theme.t("qt.sc.cmdPalette", "打开命令面板（快捷跳转 / 搜索字族）") },
                        { keys: "Ctrl + F", desc: Theme.t("qt.sc.focusSearch", "聚焦顶部搜索框") },
                        { keys: "Ctrl + \\", desc: Theme.t("qt.sc.toggleSidebar", "折叠 / 展开左侧导航栏") },
                        { keys: "↑ / ↓", desc: Theme.t("qt.sc.navList", "上下切换选中的字体并联动详情预览") },
                        { keys: "Space", desc: Theme.t("qt.sc.toggleActive", "快速启用 / 停用当前选中的字体") },
                        { keys: "F", desc: Theme.t("qt.sc.toggleFav", "收藏 / 取消收藏当前选中的字体") },
                        { keys: "Ctrl + Shift + C", desc: Theme.t("qt.sc.compare", "打开多字族并排对比") },
                        { keys: "Ctrl + Shift + D", desc: Theme.t("qt.sc.duplicates", "打开字体重复检测与清理") },
                        { keys: "Ctrl + Shift + P", desc: Theme.t("qt.sc.docFonts", "检测与替换 Photoshop 文档缺失字体") },
                        { keys: "Ctrl + Shift + Q", desc: Theme.t("qt.sc.quickbar", "打开速览选字浮窗 (QuickBar)") },
                        { keys: Backend.quickbarHotkey, desc: Theme.t("qt.sc.globalQuickbar", "全局跨软件呼出速览选字浮窗") },
                        { keys: "Ctrl + ,", desc: Theme.t("qt.sc.settings", "打开设置与字库管理") },
                        { keys: "Ctrl + A", desc: Theme.t("qt.sc.selectAll", "全选当前筛选结果") },
                        { keys: "Ctrl + Click", desc: Theme.t("qt.sc.multiSelect", "多选 / 取消勾选字族卡片") },
                        { keys: "F5", desc: Theme.t("qt.sc.rescan", "重新扫描本地字体库") },
                        { keys: "F1", desc: Theme.t("qt.sc.help", "显示 / 关闭快捷键说明") },
                        { keys: "Esc", desc: Theme.t("qt.sc.esc", "关闭浮层 / 详情页 / 清空多选") }
                    ]
                }
                delegate: RowLayout {
                    id: scRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Theme.dp(10)

                    Rectangle {
                        implicitHeight: Theme.dp(22)
                        implicitWidth: Math.max(Theme.dp(116), keyTxt.implicitWidth + Theme.dp(16))
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.dp(4)
                        color: Theme.e2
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
                        font.pixelSize: Theme.fs(11)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
