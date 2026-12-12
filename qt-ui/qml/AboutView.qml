import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: aboutRoot

    readonly property var featureItems: {
        var _r = Theme.localeRev
        return [
            { t: Theme.t("qt.about.f1.t", "1:1 物理像素预览"), d: Theme.t("qt.about.f1.d", "纯 Rust swash 引擎按屏幕 DPR 精确光栅化，4K 与多屏缩放零模糊。") },
            { t: Theme.t("qt.about.f2.t", "按需启停 / 会话启用"), d: Theme.t("qt.about.f2.d", "支持整族与单字重启停，以及关闭软件自动卸载的临时启用。") },
            { t: Theme.t("qt.about.f3.t", "一键套用设计软件"), d: Theme.t("qt.about.f3.d", "自动检测并直接套用到 Photoshop / Illustrator / CorelDRAW。") },
            { t: Theme.t("qt.about.f4.t", "分组 · 快照 · 标签"), d: Theme.t("qt.about.f4.d", "10 色标签、标签分组，以及可导入导出的 .S-FontManager 快照。") },
            { t: Theme.t("qt.about.f5.t", "多字族并排对比"), d: Theme.t("qt.about.f5.d", "最多 6 个字族同屏实时对比，支持可变轴与 OpenType 特性。") },
            { t: Theme.t("qt.about.f6.t", "多字体库与查重清理"), d: Theme.t("qt.about.f6.d", "最多 3 个自定义库一键切换，支持 SHA-256 查重与系统字体去重。") },
            { t: Theme.t("qt.about.f7.t", "本地 HTTP API"), d: Theme.t("qt.about.f7.d", "127.0.0.1 独立受保护 REST 接口，支持外部脚本与 MCP 工具。") },
            { t: Theme.t("qt.about.f8.t", "在线字库浏览"), d: Theme.t("qt.about.f8.d", "直连 Google Fonts / Fontsource 检索并一键下载入库。") },
            { t: Theme.t("qt.about.f9.t", "离线优先 · 极低占用"), d: Theme.t("qt.about.f9.d", "零 WebView2 与零云端追踪，托盘驻留自动释放缓存与显存。") }
        ]
    }

    Flickable {
        id: aboutFlick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, aboutCol.implicitHeight + Theme.dp(56))
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: UiScrollBar {}

        Item {
            width: aboutFlick.width
            height: aboutFlick.contentHeight

            ColumnLayout {
                id: aboutCol
                readonly property int gridCols: width >= Theme.dp(580) ? 3 : (width >= Theme.dp(380) ? 2 : 1)
                readonly property int gridGap: Theme.dp(10)
                readonly property real cellWidth: Math.floor((width - gridGap * (gridCols - 1)) / gridCols)

                width: Math.max(Theme.dp(280), Math.min(parent.width - Theme.dp(56), Theme.dp(740)))
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(Theme.dp(28), Math.round((parent.height - implicitHeight) / 2))
                spacing: Theme.dp(20)

                // Hero Header (centered symmetrically)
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
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                        text: "FontManager-Qt"
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(22); font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: Theme.t("qt.about.subtitle", "v{version} · Qt 6 Quick + Rust 原生引擎 · GNU GPL v3.0", { version: Backend.version })
                        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                    }
                    Text {
                        Layout.fillWidth: true; Layout.maximumWidth: Theme.dp(560); Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; lineHeight: 1.48
                        text: Theme.t("qt.about.lead", "高性能本地字体管理器：纯 Rust 字体解析与 1:1 物理像素光栅化预览，内置 FreeType 界面渲染，无 WebView2 内存开销。")
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                    }
                }

                // Feature Cards Grid (flush left/right with equal column widths and equal row heights)
                GridLayout {
                    Layout.fillWidth: true
                    columns: aboutCol.gridCols
                    uniformCellWidths: true
                    uniformCellHeights: true
                    columnSpacing: aboutCol.gridGap
                    rowSpacing: aboutCol.gridGap

                    Repeater {
                        model: aboutRoot.featureItems
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: aboutCol.cellWidth
                            implicitHeight: fCol.implicitHeight + Theme.dp(24)
                            radius: Theme.radius
                            color: Theme.cardBg
                            border.width: Theme.hairline()
                            border.color: Theme.border

                            ColumnLayout {
                                id: fCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.margins: Theme.dp(12)
                                spacing: Theme.dp(5)
                                Text {
                                    text: modelData.t
                                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold
                                    wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.d
                                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10.5)
                                    wrapMode: Text.Wrap; lineHeight: 1.4; Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // Centered Tech Stack Pills (single centered Row when wide, clean Flow on narrow)
                Item {
                    Layout.fillWidth: true
                    implicitHeight: techRow.visible ? techRow.implicitHeight : techFlow.implicitHeight

                    Row {
                        id: techRow
                        visible: aboutCol.width >= Theme.dp(540)
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.dp(6)
                        Repeater {
                            model: ["Qt 6.8 Quick", "Rust Core", "FreeType + HarfBuzz", "Swash 1:1 Raster", "Axum Local API", "CXX FFI"]
                            delegate: Rectangle {
                                required property string modelData
                                height: Theme.dp(24); width: chipT1.implicitWidth + Theme.dp(16); radius: Theme.dp(12)
                                color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border
                                Text { id: chipT1; anchors.centerIn: parent; text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                            }
                        }
                    }

                    Flow {
                        id: techFlow
                        visible: !techRow.visible
                        width: parent.width
                        spacing: Theme.dp(6)
                        Repeater {
                            model: ["Qt 6.8 Quick", "Rust Core", "FreeType + HarfBuzz", "Swash 1:1 Raster", "Axum Local API", "CXX FFI"]
                            delegate: Rectangle {
                                required property string modelData
                                height: Theme.dp(24); width: chipT2.implicitWidth + Theme.dp(16); radius: Theme.dp(12)
                                color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border
                                Text { id: chipT2; anchors.centerIn: parent; text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                            }
                        }
                    }
                }

                // Full-width GPL Attribution Card (flush left/right with grid above)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: legalCol.implicitHeight + Theme.dp(24)
                    radius: Theme.radius; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border
                    ColumnLayout {
                        id: legalCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: Theme.dp(12); spacing: Theme.dp(5)
                        Text {
                            text: Theme.t("qt.about.legalTitle", "开源协议与致谢（GNU GPL v3.0）")
                            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11.5); font.weight: Font.DemiBold
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.45
                            text: Theme.t("qt.about.legalBody", "本项目基于 IIEOzo 创作的 FontManager（Copyright © 2026 IIEOzo）进行 Qt 6 Quick + Rust FFI 独立重写与持续修改（Copyright © 2026 LLLEIHH）。本软件遵循 GNU General Public License v3.0 协议发布，按“现状”提供且不附带任何明示或默示担保（NO WARRANTY）。")
                            color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10.5)
                        }
                    }
                }

                // Centered / Responsive Action Buttons
                Item {
                    Layout.fillWidth: true
                    implicitHeight: btnFlow.implicitHeight
                    Flow {
                        id: btnFlow
                        width: parent.width
                        x: Math.max(0, Math.round((parent.width - childrenRect.width) / 2))
                        spacing: Theme.dp(10)
                        UiBtn {
                            label: Theme.t("qt.about.repoBtn", "FontManager-Qt 仓库")
                            trailingIcon: "arrow-up-right"; btnHeight: 34; hPad: 14
                            onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager-Qt")
                        }
                        UiBtn {
                            label: Theme.t("qt.about.upstreamBtn", "原项目 (IIEOzo)")
                            trailingIcon: "arrow-up-right"; btnHeight: 34; hPad: 14
                            onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager")
                        }
                        UiBtn {
                            label: Theme.t("qt.about.openDataDir", "打开数据目录")
                            iconName: "folder-open"; btnHeight: 34; hPad: 14
                            onClicked: WinHelper.openPathInExplorer(Backend.dataRoot)
                        }
                    }
                }
            }
        }
    }
}
