import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    Component.onCompleted: if (Backend.onlineFontsEnabled && Backend.onlineTotalCount === 0 && !Backend.onlineLoading) Backend.fetchOnlineCatalogue(false)

    function categoryLabel(cat) {
        if (cat === "sans-serif") return Theme.t("online.cat.sans-serif", "无衬线")
        if (cat === "serif") return Theme.t("online.cat.serif", "衬线")
        if (cat === "monospace") return Theme.t("online.cat.monospace", "等宽")
        if (cat === "display") return Theme.t("online.cat.display", "展示")
        if (cat === "handwriting") return Theme.t("online.cat.handwriting", "手写")
        if (cat === "icons") return Theme.t("online.cat.icons", "图标")
        if (cat === "other") return Theme.t("online.cat.other", "其他")
        return cat || ""
    }

    // Opt-in privacy gate
    Item {
        visible: !Backend.onlineFontsEnabled; anchors.fill: parent
        Rectangle {
            anchors.centerIn: parent; width: Math.min(parent.width - Theme.dp(48), Theme.dp(440)); implicitHeight: gateCol.implicitHeight + Theme.dp(36)
            radius: Theme.radius; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.borderHover
            ColumnLayout {
                id: gateCol; anchors.fill: parent; anchors.margins: Theme.dp(18); spacing: Theme.dp(12)
                Text { text: Theme.t("settings.online", "在线字体浏览器"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold }
                Text {
                    text: Theme.t("online.offBody", "在设置中开启在线字体浏览器，即可搜索并下载免费的开放许可字体。在此之前不会连接任何服务器。")
                    color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Rectangle {
                    implicitHeight: Theme.ctlH; implicitWidth: enTxt.implicitWidth + Theme.dp(24); radius: Theme.radiusSm; color: Theme.accent
                    Text { id: enTxt; anchors.centerIn: parent; text: Theme.t("qt.settings.onlineEnableBtn", "开启在线字体并加载目录"); color: Theme.canvas; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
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
            Text { text: Theme.t("side.online", "在线") + " (" + Backend.onlineTotalCount + ")"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold }
            Rectangle {
                Layout.fillWidth: true; Layout.maximumWidth: Theme.dp(280); Layout.minimumWidth: Theme.dp(140)
                implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: Theme.e1
                border.width: Theme.hairline(); border.color: onlSearch.activeFocus ? Theme.accent : Theme.border
                TextInput {
                    id: onlSearch; anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); text: Backend.onlineQuery; clip: true
                    onTextChanged: Backend.onlineQuery = text
                    Text { visible: !onlSearch.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("online.searchPlaceholder", "搜索免费字体"); color: Theme.textTertiary; font: onlSearch.font }
                }
            }
            Item { Layout.fillWidth: true }
            UiBtn { label: Backend.onlineLoading ? Theme.t("online.loadingDetail", "加载中…") : Theme.t("online.refresh", "刷新"); btnHeight: 26; hPad: 8; accent: true; enabledBtn: !Backend.onlineLoading; onClicked: Backend.fetchOnlineCatalogue(true) }
        }

        Flow {
            Layout.fillWidth: true; spacing: Theme.dp(6)
            Repeater {
                model: {
                    var _r = Theme.localeRev
                    return [
                        { k: "", l: Theme.t("qt.settings.onlineAll", "全部") },
                        { k: "sans-serif", l: Theme.t("online.cat.sans-serif", "无衬线") },
                        { k: "serif", l: Theme.t("online.cat.serif", "衬线") },
                        { k: "monospace", l: Theme.t("online.cat.monospace", "等宽") },
                        { k: "display", l: Theme.t("online.cat.display", "展示") },
                        { k: "handwriting", l: Theme.t("online.cat.handwriting", "手写") }
                    ]
                }
                delegate: UiBtn {
                    required property var modelData
                    label: modelData.l; btnHeight: 26; hPad: 8; active: Backend.onlineCategory === modelData.k
                    onClicked: Backend.onlineCategory = modelData.k
                }
            }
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
                        Text { text: root.categoryLabel(modelData.category) + " · " + Theme.tp("online.styleCount", modelData.weightCount, "{count} 种样式") + " · " + modelData.subsets; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    UiBtn {
                        label: modelData.installed ? Theme.t("qt.settings.onlineImported", "✓ 已入库") : Theme.t("qt.settings.onlineImport", "下载并导入"); btnHeight: 26; hPad: 9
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
        text: Backend.onlineTotalCount === 0 ? Theme.t("online.loadingTitle", "正在获取目录…") : Theme.t("online.noMatchTitle", "没有匹配的字体")
    }
}
