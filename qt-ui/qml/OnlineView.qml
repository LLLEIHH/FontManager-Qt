import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    Component.onCompleted: if (Backend.onlineFontsEnabled && Backend.onlineTotalCount === 0 && !Backend.onlineLoading) Backend.fetchOnlineCatalogue(false)

    // Opt-in privacy gate
    Item {
        visible: !Backend.onlineFontsEnabled; anchors.fill: parent
        Rectangle {
            anchors.centerIn: parent; width: Math.min(parent.width - Theme.dp(48), Theme.dp(440)); implicitHeight: gateCol.implicitHeight + Theme.dp(36)
            radius: Theme.radius; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderHover
            ColumnLayout {
                id: gateCol; anchors.fill: parent; anchors.margins: Theme.dp(18); spacing: Theme.dp(12)
                Text { text: "在线开源字体库 (Google Fonts)"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold }
                Text {
                    text: "默认离线运行。开启后将仅连接白名单开源源（api.fontsource.org / GitHub Google Fonts），一键下载字体与完整 OFL/Apache 授权书到你的本地字体库。"
                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Rectangle {
                    implicitHeight: Theme.ctlH; implicitWidth: enTxt.implicitWidth + Theme.dp(24); radius: Theme.radiusSm; color: Theme.accent
                    Text { id: enTxt; anchors.centerIn: parent; text: "开启在线字体并加载目录"; color: Theme.canvas; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Backend.onlineFontsEnabled = true; Backend.fetchOnlineCatalogue(false) } }
                }
            }
        }
    }

    // Online catalog browser
    ColumnLayout {
        visible: Backend.onlineFontsEnabled; anchors.fill: parent; anchors.margins: Theme.dp(16); spacing: Theme.dp(10)

        RowLayout {
            Layout.fillWidth: true; spacing: Theme.dp(8)
            Text { text: "在线开源字体 (" + Backend.onlineTotalCount + ")"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold }
            Rectangle {
                Layout.preferredWidth: Theme.dp(240); implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: Theme.e1
                border.width: Theme.hairline(); border.color: onlSearch.activeFocus ? Theme.accent : Theme.border
                TextInput {
                    id: onlSearch; anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); text: Backend.onlineQuery; clip: true
                    onTextChanged: Backend.onlineQuery = text
                    Text { visible: !onlSearch.text; anchors.verticalCenter: parent.verticalCenter; text: "搜索字体名 / 字符集 (如 Inter, Noto, chinese)..."; color: Theme.textTertiary; font: onlSearch.font }
                }
            }
            Repeater {
                model: [
                    { k: "", l: "全部" }, { k: "sans-serif", l: "无衬线" }, { k: "serif", l: "衬线" },
                    { k: "monospace", l: "等宽" }, { k: "display", l: "展示" }, { k: "handwriting", l: "手写" }
                ]
                delegate: UiBtn {
                    required property var modelData
                    label: modelData.l; btnHeight: 26; hPad: 6; active: Backend.onlineCategory === modelData.k
                    onClicked: Backend.onlineCategory = modelData.k
                }
            }
            Item { Layout.fillWidth: true }
            UiBtn { label: Backend.onlineLoading ? "加载中..." : "刷新目录"; btnHeight: 26; hPad: 8; accent: true; enabledBtn: !Backend.onlineLoading; onClicked: Backend.fetchOnlineCatalogue(true) }
        }

        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: Theme.dp(6); model: Backend.onlineFiltered
            ScrollBar.vertical: UiScrollBar {}
            delegate: Rectangle {
                width: ListView.view.width - Theme.dp(8); height: Theme.dp(58); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(2)
                        RowLayout {
                            spacing: Theme.dp(6)
                            Text { text: modelData.family; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                            Rectangle {
                                visible: !!modelData.variable; implicitHeight: Theme.dp(16); implicitWidth: Theme.dp(30); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(3); color: Theme.accentSoft
                                Text { anchors.centerIn: parent; text: "VAR"; color: Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(8); font.weight: Font.DemiBold }
                            }
                            Text { text: modelData.license; color: Theme.activeGreen; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                        }
                        Text { text: modelData.category + " · " + modelData.weightCount + " 字重 · " + modelData.subsets; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    UiBtn {
                        label: modelData.installed ? "✓ 已入库" : "下载并导入"; btnHeight: 26; hPad: 9
                        customFg: modelData.installed ? Theme.activeGreen : "transparent"; accent: !modelData.installed
                        enabledBtn: !modelData.installed && !Backend.busy
                        onClicked: Backend.installOnlineFamily(modelData.id)
                    }
                }
            }
        }
    }

    Text {
        visible: Backend.onlineFontsEnabled && !Backend.onlineLoading && Backend.onlineFiltered.length === 0
        anchors.centerIn: parent; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13)
        text: Backend.onlineTotalCount === 0 ? "点击右上角「刷新目录」加载 Google Fonts 开源目录" : "没有匹配的在线字体"
    }
}
