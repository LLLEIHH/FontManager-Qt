import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Anti-slop editorial product-craft About view: asymmetric brand header + 2 structured capability groups
// (replaces the repetitive 3x3 9-card grid while preserving every feature item, legal notice, and action CTA).
Item {
    id: aboutRoot

    readonly property var workflowCapabilities: {
        var _r = Theme.localeRev
        return [
            { ico: "type", t: Theme.t("qt.about.f1.t", "1:1 物理像素预览"), d: Theme.t("qt.about.f1.d", "纯 Rust swash 引擎按屏幕 DPR 精确光栅化，4K 与多屏缩放零模糊。") },
            { ico: "power", t: Theme.t("qt.about.f2.t", "按需启停 / 会话启用"), d: Theme.t("qt.about.f2.d", "支持整族与单字重启停，以及关闭软件自动卸载的临时启用。") },
            { ico: "wand-2", t: Theme.t("qt.about.f3.t", "一键套用设计软件"), d: Theme.t("qt.about.f3.d", "自动检测并直接套用到 Photoshop / Illustrator / CorelDRAW。") },
            { ico: "columns-2", t: Theme.t("qt.about.f5.t", "多字族并排对比"), d: Theme.t("qt.about.f5.d", "最多 6 个字族同屏实时对比，支持可变轴与 OpenType 特性。") },
            { ico: "tag", t: Theme.t("qt.about.f4.t", "分组 · 快照 · 标签"), d: Theme.t("qt.about.f4.d", "10 色标签、标签分组，以及可导入导出的 .S-FontManager 快照。") }
        ]
    }

    readonly property var systemCapabilities: {
        var _r = Theme.localeRev
        return [
            { ico: "layers", t: Theme.t("qt.about.f6.t", "多字体库与查重清理"), d: Theme.t("qt.about.f6.d", "最多 3 个自定义库一键切换，支持 SHA-256 查重与系统字体去重。") },
            { ico: "plug", t: Theme.t("qt.about.f7.t", "本地 HTTP API"), d: Theme.t("qt.about.f7.d", "127.0.0.1 独立受保护 REST 接口，支持外部脚本与 MCP 工具。") },
            { ico: "globe", t: Theme.t("qt.about.f8.t", "在线字库浏览"), d: Theme.t("qt.about.f8.d", "直连 Google Fonts / Fontsource 检索并一键下载入库。") },
            { ico: "minimize-2", t: Theme.t("qt.about.f9.t", "离线优先 · 极低占用"), d: Theme.t("qt.about.f9.d", "零 WebView2 与零云端追踪，托盘驻留自动释放缓存与显存。") }
        ]
    }

    component CapabilityGroup: Rectangle {
        id: grp
        property string heading: ""
        property var items: []
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        implicitHeight: grpCol.implicitHeight + Theme.dp(24)
        radius: Theme.radius
        color: Theme.cardBg
        border.width: Theme.hairline()
        border.color: Theme.border

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: grp.radius; anchors.rightMargin: grp.radius
            height: Theme.hairline(); color: Theme.edgeHighlight
        }

        ColumnLayout {
            id: grpCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: Theme.dp(14); spacing: Theme.dp(10)

            Text {
                text: grp.heading
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.DemiBold
            }

            Repeater {
                model: grp.items
                delegate: ColumnLayout {
                    id: capRow
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: Theme.dp(8)

                    Rectangle {
                        visible: capRow.index > 0
                        Layout.fillWidth: true
                        implicitHeight: Theme.hairline()
                        color: Theme.borderSubtle
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(10)

                        Rectangle {
                            implicitWidth: Theme.dp(28); implicitHeight: Theme.dp(28); radius: Theme.radiusSm
                            color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderSubtle
                            Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.dp(1)
                            LucideIcon { anchors.centerIn: parent; name: capRow.modelData.ico; size: Theme.dp(14); color: Theme.focusBlue }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(2)
                            Text {
                                text: capRow.modelData.t
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold
                                wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            Text {
                                text: capRow.modelData.d
                                color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                                wrapMode: Text.Wrap; lineHeight: 1.42; Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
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
                readonly property bool twoCol: width >= Theme.dp(620)

                width: Math.max(Theme.dp(280), Math.min(parent.width - Theme.dp(56), Theme.dp(780)))
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(Theme.dp(26), Math.round((parent.height - implicitHeight) * 0.42))
                spacing: Theme.dp(20)

                // Asymmetric Brand Header (breaks centered-everything template)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(18)

                    Rectangle {
                        Layout.preferredWidth: Theme.dp(68); Layout.preferredHeight: Theme.dp(68)
                        Layout.alignment: Qt.AlignTop
                        radius: Theme.radiusLg
                        color: Theme.cardBg
                        border.width: Theme.hairline()
                        border.color: Theme.dark ? "#1affffff" : "#1a000000"

                        Image {
                            anchors.centerIn: parent
                            width: Theme.dp(54); height: Theme.dp(54)
                            source: "qrc:/qt/qml/FontManager/resources/app-icon.png"
                            sourceSize: Qt.size(Math.round(Theme.dp(54) * Math.max(1.0, Theme.dpr)), Math.round(Theme.dp(54) * Math.max(1.0, Theme.dpr)))
                            fillMode: Image.PreserveAspectFit
                            smooth: true; mipmap: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(6)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(8)
                            Text {
                                text: "FontManager-Qt"
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(22)
                                font.weight: Font.DemiBold
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Rectangle {
                                implicitHeight: Theme.dp(21); implicitWidth: verChip.implicitWidth + Theme.dp(12)
                                radius: Theme.radiusXs; color: Theme.focusBlueSoft
                                border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                                Layout.alignment: Qt.AlignVCenter
                                Text { id: verChip; anchors.centerIn: parent; text: "v" + Backend.version; color: Theme.focusBlue; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }
                            }
                            Item { Layout.fillWidth: true }
                        }

                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: Theme.t("qt.about.subtitle", "v{version} · Qt 6 Quick + Rust 原生引擎 · GNU GPL v3.0", { version: Backend.version })
                            color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(11)
                        }

                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.5
                            text: Theme.t("qt.about.lead", "高性能本地字体管理器：纯 Rust 字体解析与 1:1 物理像素光栅化预览，内置 FreeType 界面渲染，无 WebView2 内存开销。")
                            color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                        }

                        Flow {
                            Layout.fillWidth: true; Layout.topMargin: Theme.dp(4); spacing: Theme.dp(8)
                            UiBtn {
                                label: Theme.t("qt.about.repoBtn", "FontManager-Qt 仓库")
                                trailingIcon: "arrow-up-right"; btnHeight: 30; hPad: 12; primary: true
                                onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager-Qt")
                            }
                            UiBtn {
                                label: Theme.t("qt.about.upstreamBtn", "原项目 (IIEOzo)")
                                trailingIcon: "arrow-up-right"; btnHeight: 30; hPad: 12
                                onClicked: WinHelper.openExternalUrl("https://github.com/706972745/FontManager")
                            }
                            UiBtn {
                                label: Theme.t("qt.about.openDataDir", "打开数据目录")
                                iconName: "folder-open"; btnHeight: 30; hPad: 12
                                onClicked: WinHelper.openPathInExplorer(Backend.dataRoot)
                            }
                        }
                    }
                }

                // Two-column Structured Capability Matrix (replaces repetitive 9-card grid)
                GridLayout {
                    Layout.fillWidth: true
                    columns: aboutCol.twoCol ? 2 : 1
                    columnSpacing: Theme.dp(12)
                    rowSpacing: Theme.dp(12)

                    CapabilityGroup {
                        heading: Theme.t("qt.about.groupWorkflow", "核心渲染与字体工作流")
                        items: aboutRoot.workflowCapabilities
                    }
                    CapabilityGroup {
                        heading: Theme.t("qt.about.groupSystem", "系统集成与数据管理")
                        items: aboutRoot.systemCapabilities
                    }
                }

                // Runtime Architecture Strip + GPL Attribution
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: footCol.implicitHeight + Theme.dp(24)
                    radius: Theme.radius; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border

                    ColumnLayout {
                        id: footCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: Theme.dp(14); spacing: Theme.dp(10)

                        Flow {
                            Layout.fillWidth: true; spacing: Theme.dp(6)
                            Repeater {
                                model: ["Qt 6.8 Quick", "Rust Core", "FreeType + HarfBuzz", "Swash 1:1 Raster", "Axum Local API", "CXX FFI"]
                                delegate: Rectangle {
                                    required property string modelData
                                    height: Theme.dp(22); width: stTxt.implicitWidth + Theme.dp(14); radius: Theme.radiusXs
                                    color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderSubtle
                                    Text { id: stTxt; anchors.centerIn: parent; text: modelData; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.borderSubtle }

                        ColumnLayout {
                            Layout.fillWidth: true; spacing: Theme.dp(4)
                            Text {
                                text: Theme.t("qt.about.legalTitle", "开源协议与致谢（GNU GPL v3.0）")
                                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11.5); font.weight: Font.DemiBold
                                Layout.fillWidth: true; wrapMode: Text.Wrap
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.48
                                text: Theme.t("qt.about.legalBody", "本项目基于 IIEOzo 创作的 FontManager（Copyright © 2026 IIEOzo）进行 Qt 6 Quick + Rust FFI 独立重写与持续修改（Copyright © 2026 LLLEIHH）。本软件遵循 GNU General Public License v3.0 协议发布，按“现状”提供且不附带任何明示或默示担保（NO WARRANTY）。")
                                color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10.5)
                            }
                        }
                    }
                }
            }
        }
    }
}
