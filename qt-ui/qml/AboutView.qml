import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: aboutRoot

    ScrollView {
        anchors.fill: parent; clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: UiScrollBar {}

        ColumnLayout {
            width: Math.min(aboutRoot.width - Theme.dp(48), Theme.dp(740))
            anchors.horizontalCenter: parent.horizontalCenter; spacing: Theme.dp(18)
            Item { height: Theme.dp(16) }

            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter; spacing: Theme.dp(8)
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter; width: Theme.dp(56); height: Theme.dp(56); radius: Theme.dp(14); color: Theme.e3; border.width: Theme.hairline(); border.color: Theme.borderHover
                    Text { anchors.centerIn: parent; text: "F"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(26); font.weight: Font.Bold }
                }
                Text { Layout.alignment: Qt.AlignHCenter; text: "FontManager"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(22); font.weight: Font.Bold }
                Text { Layout.alignment: Qt.AlignHCenter; text: "v" + Backend.version + " · Qt 6 Quick + Rust 原生引擎 · GPL-3.0"; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12) }
                Text {
                    Layout.alignment: Qt.AlignHCenter; Layout.maximumWidth: Theme.dp(540); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; lineHeight: 1.45
                    text: "高性能本地字体管理器：纯 Rust 字体解析与 1:1 物理像素光栅化预览，内置 FreeType 微软雅黑界面渲染，无 WebView2 开销。"
                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12)
                }
            }

            GridLayout {
                Layout.fillWidth: true; columns: 3; columnSpacing: Theme.dp(10); rowSpacing: Theme.dp(10)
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
                        Layout.fillWidth: true; implicitHeight: fCol.implicitHeight + Theme.dp(20); radius: Theme.radius; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border
                        ColumnLayout {
                            id: fCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.dp(10); spacing: Theme.dp(4)
                            Text { text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; Layout.fillWidth: true }
                            Text { text: modelData.d; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); wrapMode: Text.Wrap; lineHeight: 1.35; Layout.fillWidth: true }
                        }
                    }
                }
            }

            Flow {
                Layout.alignment: Qt.AlignHCenter; spacing: Theme.dp(6)
                Repeater {
                    model: ["Qt 6.8 Quick", "Rust Core", "FreeType + HarfBuzz", "Swash 1:1 Raster", "Axum Local API", "CXX FFI"]
                    delegate: Rectangle {
                        required property string modelData
                        height: Theme.dp(24); width: chipT.implicitWidth + Theme.dp(14); radius: Theme.dp(12); color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border
                        Text { id: chipT; anchors.centerIn: parent; text: modelData; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter; spacing: Theme.dp(10)
                UiBtn { label: "GitHub 项目仓库 ↗"; btnHeight: 34; hPad: 12; onClicked: WinHelper.openExternalUrl("https://github.com/LLLEIHH/FontManager") }
                UiBtn { label: "打开数据目录"; btnHeight: 34; hPad: 12; onClicked: WinHelper.openPathInExplorer(Backend.dataRoot) }
            }
            Item { height: Theme.dp(24) }
        }
    }
}
