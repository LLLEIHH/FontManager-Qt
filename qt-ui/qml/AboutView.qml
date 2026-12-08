import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: aboutRoot

    ScrollView {
        anchors.fill: parent
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(6)
            contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
        }

        ColumnLayout {
            width: Math.min(aboutRoot.width - Theme.dp(48), Theme.dp(740))
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.dp(18)

            Item { height: Theme.dp(16) }

            // App identity hero
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.dp(8)

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: Theme.dp(56)
                    height: Theme.dp(56)
                    radius: Theme.dp(14)
                    color: Theme.e3
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover
                    Text {
                        anchors.centerIn: parent
                        text: "F"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(26)
                        font.weight: Font.Bold
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "FontManager"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(22)
                    font.weight: Font.Bold
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "v" + Backend.version + " · Qt 6 Quick + Rust 原生引擎 · GPL-3.0"
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: Theme.dp(540)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: "高性能本地字体管理器：纯 Rust 字体解析与 1:1 物理像素光栅化预览，内置 FreeType 微软雅黑界面渲染，无 WebView2 开销。"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    lineHeight: 1.45
                }
            }

            // 3x3 Feature Grid matching original AboutView
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Theme.dp(10)
                rowSpacing: Theme.dp(10)

                Repeater {
                    model: ListModel {
                        ListElement { title: "1:1 物理像素预览"; desc: "纯 Rust swash 引擎按屏幕 DPR 精确光栅化，4K 零模糊" }
                        ListElement { title: "按需启停 / 会话启用"; desc: "支持整族、单字重启停，以及关闭软件自动卸载的临时启用" }
                        ListElement { title: "一键套用设计软件"; desc: "自动检测并直接套用到 Photoshop / Illustrator / CorelDRAW" }
                        ListElement { title: "分组 · 快照 · 标签"; desc: "10 色标签、标签分组、可导入导出的 .S-FontManager 快照" }
                        ListElement { title: "多字族并排对比"; desc: "最多 6 个字族同屏实时对比，支持可变轴与 OpenType 特性" }
                        ListElement { title: "多字体库与查重清理"; desc: "最多 3 个自定义库一键切换，SHA-256 查重与系统字体去重" }
                        ListElement { title: "本地 HTTP API"; desc: "127.0.0.1 独立受保护 REST 接口，支持外部脚本与 MCP 工具" }
                        ListElement { title: "在线字库浏览"; desc: "直连 Google Fonts / Fontsource 检索并一键下载入库" }
                        ListElement { title: "离线优先 · 极低占用"; desc: "零 WebView2 / 零云端追踪，托盘驻留自动释放缓存与显存" }
                    }
                    delegate: Rectangle {
                        required property string title
                        required property string desc
                        Layout.fillWidth: true
                        implicitHeight: fCol.implicitHeight + Theme.dp(20)
                        radius: Theme.radius
                        color: Theme.cardBg
                        border.width: Theme.hairline()
                        border.color: Theme.border

                        ColumnLayout {
                            id: fCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Theme.dp(10)
                            spacing: Theme.dp(4)
                            Text {
                                text: title
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(12)
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            Text {
                                text: desc
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                                wrapMode: Text.Wrap
                                lineHeight: 1.35
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }

            // Tech Stack Chips
            Flow {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.dp(6)
                Repeater {
                    model: ListModel {
                        ListElement { label: "Qt 6.8 Quick" }
                        ListElement { label: "Rust Core" }
                        ListElement { label: "FreeType + HarfBuzz" }
                        ListElement { label: "Swash 1:1 Raster" }
                        ListElement { label: "Axum Local API" }
                        ListElement { label: "CXX FFI" }
                    }
                    delegate: Rectangle {
                        required property string label
                        height: Theme.dp(24)
                        width: chipT.implicitWidth + Theme.dp(14)
                        radius: Theme.dp(12)
                        color: Theme.e2
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        Text {
                            id: chipT
                            anchors.centerIn: parent
                            text: label
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                        }
                    }
                }
            }

            // Links
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.dp(10)

                Rectangle {
                    implicitHeight: Theme.dp(34)
                    implicitWidth: repoTxt.implicitWidth + Theme.dp(24)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: repoMa.containsMouse ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover
                    Text {
                        id: repoTxt
                        anchors.centerIn: parent
                        text: "GitHub 项目仓库 ↗"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: repoMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager")
                    }
                }

                Rectangle {
                    implicitHeight: Theme.dp(34)
                    implicitWidth: libTxt.implicitWidth + Theme.dp(24)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.radiusSm
                    color: libMa.containsMouse ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover
                    Text {
                        id: libTxt
                        anchors.centerIn: parent
                        text: "打开数据目录"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: libMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WinHelper.openPathInExplorer(Backend.dataRoot)
                    }
                }
            }

            Item { height: Theme.dp(24) }
        }
    }
}
