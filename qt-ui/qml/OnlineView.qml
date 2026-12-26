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
    UiEmptyState {
        visible: !Backend.onlineFontsEnabled
        anchors.fill: parent
        tone: "cobalt"; iconName: "globe"; maxCardWidth: 440
        title: Theme.t("settings.online", "在线字体浏览器")
        subtitle: Theme.t("online.offBody", "在设置中开启在线字体浏览器，即可搜索并下载免费的开放许可字体。在此之前不会连接任何服务器。")
        actionLabel: Theme.t("qt.settings.onlineEnableBtn", "开启在线字体并加载目录")
        actionIcon: "cloud"
        onActionTriggered: { Backend.onlineFontsEnabled = true; Backend.fetchOnlineCatalogue(false) }
    }

    // Online catalog browser
    ColumnLayout {
        visible: Backend.onlineFontsEnabled; anchors.fill: parent; anchors.margins: Theme.dp(16); spacing: Theme.dp(10)

        RowLayout {
            Layout.fillWidth: true; spacing: Theme.dp(8)
            Text { text: Theme.t("side.online", "在线"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold }
            Rectangle {
                implicitHeight: Theme.dp(20); implicitWidth: onlCnt.implicitWidth + Theme.dp(10); radius: Theme.radiusXs; color: Theme.e2
                Text { id: onlCnt; anchors.centerIn: parent; text: String(Backend.onlineTotalCount); color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); font.weight: Font.Medium }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.maximumWidth: Theme.dp(280); Layout.minimumWidth: Theme.dp(140)
                implicitHeight: Theme.ctlH; Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusSm; color: onlSearch.activeFocus ? Theme.surfaceRaised : Theme.e1
                border.width: Theme.hairline(); border.color: onlSearch.activeFocus ? Theme.focusBlue : Theme.border
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                    LucideIcon { name: "search"; size: Theme.dp(13); color: onlSearch.activeFocus ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                    TextInput {
                        id: onlSearch; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary
                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); text: Backend.onlineQuery; clip: true
                        onTextChanged: Backend.onlineQuery = text
                        Text { visible: !onlSearch.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("online.searchPlaceholder", "搜索免费字体"); color: Theme.textTertiary; font: onlSearch.font }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            UiBtn { iconName: "refresh-cw"; label: Backend.onlineLoading ? Theme.t("online.loadingDetail", "加载中…") : Theme.t("online.refresh", "刷新"); btnHeight: 28; hPad: 9; accent: true; enabledBtn: !Backend.onlineLoading; onClicked: Backend.fetchOnlineCatalogue(true) }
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
                    label: modelData.l; btnHeight: 26; hPad: 9; active: Backend.onlineCategory === modelData.k
                    onClicked: Backend.onlineCategory = modelData.k
                }
            }
        }

        ListView {
            visible: Backend.onlineFiltered.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: Theme.dp(6); model: Backend.onlineFiltered
            ScrollBar.vertical: UiScrollBar {}
            delegate: Rectangle {
                id: onlRow
                width: ListView.view.width - Theme.dp(8); height: Theme.dp(58); radius: Theme.radiusSm
                color: onlHover.hovered ? Theme.cardHover : Theme.cardBg
                border.width: Theme.hairline(); border.color: onlHover.hovered ? Theme.borderHover : Theme.border
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                HoverHandler { id: onlHover }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(2)
                        RowLayout {
                            spacing: Theme.dp(6)
                            Text { text: modelData.family; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Medium }
                            Rectangle {
                                visible: !!modelData.variable; implicitHeight: Theme.dp(16); implicitWidth: Theme.dp(30); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                                color: Theme.focusBlueSoft; border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                                Text { anchors.centerIn: parent; text: "VAR"; color: Theme.focusBlue; font.family: Theme.fontMono; font.pixelSize: Theme.fs(8.5); font.weight: Font.DemiBold }
                            }
                            Text { text: modelData.license; color: Theme.activeGreen; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                        }
                        Text { text: root.categoryLabel(modelData.category) + " · " + Theme.tp("online.styleCount", modelData.weightCount, "{count} 种样式") + " · " + modelData.subsets; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    UiBtn {
                        iconName: modelData.installed ? "check" : "download"
                        label: modelData.installed ? Theme.t("qt.settings.onlineImported", "已入库").replace(/^✓\s*/, "") : Theme.t("qt.settings.onlineImport", "下载并导入"); btnHeight: 26; hPad: 10
                        customFg: modelData.installed ? Theme.activeGreen : "transparent"; accent: !modelData.installed
                        enabledBtn: !modelData.installed && !Backend.busy
                        onClicked: Backend.installOnlineFamily(modelData.id)
                    }
                }
            }
        }
    }

    UiEmptyState {
        visible: Backend.onlineFontsEnabled && (Backend.onlineLoading || Backend.onlineFiltered.length === 0)
        anchors.fill: parent; showCard: false
        tone: Backend.onlineLoading ? "cobalt" : "neutral"
        spinning: Backend.onlineLoading
        iconName: Backend.onlineLoading ? "refresh-cw" : "search"
        title: (Backend.onlineLoading || Backend.onlineTotalCount === 0) ? Theme.t("online.loadingTitle", "正在获取目录…") : Theme.t("online.noMatchTitle", "没有匹配的字体")
    }
}
