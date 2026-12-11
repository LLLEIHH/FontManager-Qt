import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: aboutRoot

    Flickable {
        id: aboutFlick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: aboutWrap.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: UiScrollBar {}

        Item {
            id: aboutWrap
            width: aboutFlick.width
            height: Math.max(aboutFlick.height, aboutCol.implicitHeight + Theme.dp(48))

            ColumnLayout {
                id: aboutCol
                width: Math.max(Theme.dp(280), Math.min(parent.width - Theme.dp(48), Theme.dp(740)))
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(Theme.dp(24), Math.round((aboutWrap.height - aboutCol.implicitHeight) / 2))
                spacing: Theme.dp(20)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(8)
                    Image {
                        source: "qrc:/qt/qml/FontManager/resources/app-icon.png"
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Theme.dp(64); Layout.preferredHeight: Theme.dp(64)
                        sourceSize: Qt.size(Math.round(Theme.dp(64) * Math.max(1.0, Theme.dpr)), Math.round(Theme.dp(64) * Math.max(1.0, Theme.dpr)))
                        fillMode: Image.PreserveAspectFit
                        smooth: true; mipmap: true
                    }
                    Text { Layout.alignment: Qt.AlignHCenter; text: "FontManager-Qt"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(22); font.weight: Font.Bold }
                    Text { Layout.alignment: Qt.AlignHCenter; text: "v" + Backend.version + " · Qt 6 Quick + Rust 原生引擎 · GNU GPL v3.0"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12) }
                    Text {
                        Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: Math.min(aboutCol.width, Theme.dp(540))
                        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; lineHeight: 1.45
                        text: "高性能本地字体管理器：纯 Rust 字体解析与 1:1 物理像素光栅化预览，内置 FreeType 微软雅黑界面渲染，无 WebView2 开销。"
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: aboutCol.width >= Theme.dp(580) ? 3 : (aboutCol.width >= Theme.dp(380) ? 2 : 1)
                    uniformCellWidths: true
                    columnSpacing: Theme.dp(10); rowSpacing: Theme.dp(10)
                    Repeater {
                        model: [
                            { t: "1:1 物理像素预览", d: "纯 Rust swash 引擎按屏幕 DPR 精确光栅化，4K 零模糊" },
                            { t: "按需启停 / 会话启用", d: "支持整族、单字重启停，以及关闭软件自动卸载的临时启用" },
                            { t: "一键套用设计软件", d: "自动检测并直接套用到 Photoshop / Illustrator / CorelDRAW" },
                            { t: "分组 · 快照 · 标签", d: "10 色标签、标签分组、可导入导出的 .S-FontManager 快照" },
                            { t: "多字族并排对比", d: "最多 6 个字族同屏实时对比，支持可变轴与 OpenType 特性" },
                            { t: "多字体库与查重清理", d: "最多 3 个自定义库一键切换，SHA-256 查重与系统字体去重" },
                            { t: "本地 HTTP API", d: "127.0.0.1 独立受保护 REST 接口，支持外部脚本与 MCP 工具" },
                            { t: "在线字库浏览", d: "直连 Google Fonts / Fontsource 检索并一键下载入库" },
                            { t: "离线优先 · 极低占用", d: "零 WebView2 / 零云端追踪，托盘驻留自动释放缓存与显存" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true; Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Layout.minimumHeight: fCol.implicitHeight + Theme.dp(20)
                            implicitHeight: fCol.implicitHeight + Theme.dp(20)
                            radius: Theme.radius; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border
                            ColumnLayout {
                                id: fCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(10); spacing: Theme.dp(4)
                                Text { text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                Text { text: modelData.d; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; lineHeight: 1.35; Layout.fillWidth: true }
                            }
                        }
                    }
                }

                Flow {
                    Layout.alignment: Qt.AlignHCenter; Layout.maximumWidth: aboutCol.width; spacing: Theme.dp(6)
                    Repeater {
                        model: ["Qt 6.8 Quick", "Rust Core", "FreeType + HarfBuzz", "Swash 1:1 Raster", "Axum Local API", "CXX FFI"]
                        delegate: Rectangle {
                            required property string modelData
                            height: Theme.dp(24); width: chipT.implicitWidth + Theme.dp(16); radius: Theme.dp(12); color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border
                            Text { id: chipT; anchors.centerIn: parent; text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: legalCol.implicitHeight + Theme.dp(20)
                    radius: Theme.radius; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border
                    ColumnLayout {
                        id: legalCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(10); spacing: Theme.dp(4)
                        Text {
                            text: "开源协议与致谢（GNU GPL v3.0）"
                            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.4
                            text: "本项目基于 IIEOzo 创作的 FontManager（Copyright © 2026 IIEOzo）进行 Qt 6 Quick + Rust FFI 独立重写与持续修改（Copyright © 2026 LLLEIHH）。本软件遵循 GNU General Public License v3.0 协议发布，按“现状”提供且不附带任何明示或默示担保（NO WARRANTY）。"
                            color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter; spacing: Theme.dp(10)
                    UiBtn { label: "FontManager-Qt 仓库 ↗"; btnHeight: 34; hPad: 14; onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager-Qt") }
                    UiBtn { label: "原项目 (IIEOzo) ↗"; btnHeight: 34; hPad: 14; onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager") }
                    UiBtn { label: "打开数据目录"; btnHeight: 34; hPad: 14; onClicked: WinHelper.openPathInExplorer(Backend.dataRoot) }
                }
            }
        }
    }
}
