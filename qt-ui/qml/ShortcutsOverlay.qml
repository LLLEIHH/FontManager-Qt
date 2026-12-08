import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: scOverlay
    color: Theme.scrim

    signal closeRequested()

    MouseArea {
        anchors.fill: parent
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

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: scCol
            anchors.fill: parent
            anchors.margins: Theme.dp(18)
            spacing: Theme.dp(10)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "快捷键一览"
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
                model: ListModel {
                    ListElement { keys: "Ctrl + K"; desc: "打开命令面板（快捷跳转 / 搜索字族）" }
                    ListElement { keys: "Ctrl + Shift + C"; desc: "打开多字族并排对比" }
                    ListElement { keys: "Ctrl + Shift + D"; desc: "打开字体重复检测与清理" }
                    ListElement { keys: "Ctrl + Shift + Q"; desc: "打开速览选字浮窗 (QuickBar)" }
                    ListElement { keys: "Alt + `"; desc: "全局跨软件呼出速览选字浮窗" }
                    ListElement { keys: "Ctrl + ,"; desc: "打开设置与字库管理" }
                    ListElement { keys: "Ctrl + A"; desc: "全选当前筛选结果" }
                    ListElement { keys: "Ctrl + Click"; desc: "多选 / 取消勾选字族卡片" }
                    ListElement { keys: "F5"; desc: "重新扫描本地字体库" }
                    ListElement { keys: "F1"; desc: "显示 / 关闭快捷键说明" }
                    ListElement { keys: "Esc"; desc: "关闭浮层 / 详情页 / 清空多选" }
                }
                delegate: RowLayout {
                    id: scRow
                    required property string keys
                    required property string desc
                    Layout.fillWidth: true
                    spacing: Theme.dp(10)

                    Rectangle {
                        implicitHeight: Theme.dp(22)
                        implicitWidth: Theme.dp(116)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.dp(4)
                        color: Theme.e2
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        Text {
                            anchors.centerIn: parent
                            text: scRow.keys
                            color: Theme.textPrimary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                        }
                    }

                    Text {
                        text: parent.desc
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
