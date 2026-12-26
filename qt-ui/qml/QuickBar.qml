import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: qbOverlay
    color: standalone ? "transparent" : Theme.scrimSubtle

    property bool standalone: false
    property string sampleText: Theme.t("qt.sample.default", "永和九年 FontManager 0123")
    signal closeRequested()
    signal openDetail(string familyName)
    signal dragRequested()

    function focusSearch() { qbInput.forceActiveFocus() }
    Component.onCompleted: if (!standalone) qbInput.forceActiveFocus()

    MouseArea { visible: !qbOverlay.standalone; anchors.fill: parent; onClicked: qbOverlay.closeRequested() }

    Rectangle {
        id: qbCard
        anchors.fill: qbOverlay.standalone ? parent : undefined
        anchors.centerIn: qbOverlay.standalone ? undefined : parent
        width: qbOverlay.standalone ? parent.width : Math.min(parent.width - Theme.dp(48), Theme.dp(680))
        height: qbOverlay.standalone ? parent.height : Math.min(parent.height - Theme.dp(64), Theme.dp(560))
        radius: qbOverlay.standalone ? Theme.radius : Theme.radiusLg; color: Theme.panelBg
        border.width: (qbOverlay.standalone && Backend.frameGlowQuick === "none") ? 0 : Theme.hairline()
        border.color: {
            if (!qbOverlay.standalone) return Theme.borderHover
            var g = (Backend.frameGlowQuick || "subtle").toLowerCase()
            if (g === "subtle" || g === "silver" || g === "#8a8a86" || g === "#cfd2d9") return Theme.borderHover
            if (g === "accent" || g === "blue") return Theme.focusBlue
            if (g === "none") return "transparent"
            return g.indexOf("#") === 0 ? g : Theme.borderHover
        }

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: qbCard.radius; anchors.rightMargin: qbCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark && !qbOverlay.standalone
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(6); anchors.bottomMargin: -Theme.dp(10)
            anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
            radius: qbCard.radius; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark && !qbOverlay.standalone
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: qbCard.radius; color: Theme.shadowDeep
        }

        MouseArea { visible: !qbOverlay.standalone; anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Theme.dp(14); spacing: Theme.dp(10)

            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(8)
                Text {
                    text: qbOverlay.standalone ? (Theme.t("qt.qb.title", "速览选字") + " (" + Backend.quickbarHotkey + ")") : Theme.t("qt.qb.title", "速览选字")
                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(qbOverlay.standalone ? 13 : 14); font.weight: Font.DemiBold
                    MouseArea { visible: qbOverlay.standalone; anchors.fill: parent; onPressed: qbOverlay.dragRequested() }
                }
                Rectangle {
                    Layout.fillWidth: true; height: Theme.ctlH; radius: Theme.radiusSm; color: qbInput.activeFocus ? Theme.surfaceRaised : Theme.e1
                    border.width: Theme.hairline(); border.color: qbInput.activeFocus ? Theme.focusBlue : Theme.border
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(9); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                        LucideIcon { name: "search"; size: Theme.dp(13); color: qbInput.activeFocus ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                        TextInput {
                            id: qbInput; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary
                            font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); text: Backend.searchQuery; clip: true
                            onTextChanged: if (Backend.searchQuery !== text) Backend.searchQuery = text
                            Keys.onEscapePressed: qbOverlay.closeRequested()
                            Connections { target: Backend; function onFilterChanged() { if (qbInput.text !== Backend.searchQuery) qbInput.text = Backend.searchQuery } }
                            Text {
                                visible: !qbInput.text; anchors.verticalCenter: parent.verticalCenter
                                text: Theme.t("qt.qb.placeholder", "快速搜索字族，单击复制名或右侧一键套用到 PS / AI / CDR...")
                                color: Theme.textTertiary; font: qbInput.font
                            }
                        }
                    }
                }
                RowLayout {
                    visible: !qbOverlay.standalone; spacing: Theme.dp(4); Layout.alignment: Qt.AlignVCenter
                    Repeater {
                        model: [{ t: "PS", w: 28, k: "ps" }, { t: "AI", w: 26, k: "ai" }, { t: "CDR", w: 34, k: "cdr" }]
                        delegate: Rectangle {
                            id: appDot; required property var modelData
                            property bool on: modelData.k === "ps" ? Backend.psRunning : (modelData.k === "ai" ? Backend.aiRunning : Backend.cdrRunning)
                            implicitHeight: Theme.dp(20); implicitWidth: Theme.dp(modelData.w); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                            color: on ? Theme.greenBg : Theme.e2
                            border.width: Theme.hairline(); border.color: on ? Theme.greenBorder : Theme.borderSubtle
                            opacity: on ? 1.0 : 0.55
                            Text { anchors.centerIn: parent; text: appDot.modelData.t; color: appDot.on ? Theme.activeGreen : Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); font.weight: Font.Bold }
                        }
                    }
                }
                UiBtn { iconName: "x"; ghost: true; btnHeight: qbOverlay.standalone ? 24 : 26; hPad: 0; iconSize: qbOverlay.standalone ? 12 : 13; onClicked: qbOverlay.closeRequested() }
            }

            Item {
                Layout.fillWidth: true; Layout.fillHeight: true

                ListView {
                    id: qbList
                    visible: count > 0
                    anchors.fill: parent; clip: true; spacing: Theme.dp(5)
                    model: Backend.familyModel; cacheBuffer: Theme.dp(200)
                    ScrollBar.vertical: UiScrollBar {}

                    delegate: Rectangle {
                        id: qbRow
                        width: qbList.width - Theme.dp(6); height: Theme.dp(qbOverlay.standalone ? 52 : 54); radius: Theme.radiusSm
                        color: qbRowMa.containsMouse ? Theme.cardHover : Theme.e1
                        border.width: Theme.hairline(); border.color: qbRowMa.containsMouse ? Theme.borderHover : Theme.border
                        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                        MouseArea {
                            id: qbRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.copyText(model.displayName, Theme.t("toast.copied", "已复制{what}", { what: " " + model.displayName }))
                            onDoubleClicked: { qbOverlay.closeRequested(); qbOverlay.openDetail(model.familyName) }
                        }
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                            ColumnLayout {
                                Layout.preferredWidth: Theme.dp(qbOverlay.standalone ? 145 : 150); spacing: Theme.dp(2)
                                Text { text: model.displayName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: Theme.dp(5)
                                    Rectangle {
                                        implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); radius: implicitWidth / 2
                                        color: model.anyActive ? Theme.activeGreen : Theme.textDisabled; Layout.alignment: Qt.AlignVCenter
                                    }
                                    Text {
                                        text: (model.anyActive ? Theme.t("detail.active", "已启用") : Theme.t("detail.inactive", "已停用")) + " · " + Theme.tp("card.stylesCount", model.faceCount, "{count} 种样式")
                                        color: model.anyActive ? Theme.activeGreen : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9.5); elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }
                            FontPreview {
                                Layout.fillWidth: true; Layout.fillHeight: true; faceId: model.primaryFaceId
                                text: qbOverlay.sampleText.trim().length > 0 ? qbOverlay.sampleText : model.displayName; fontSize: 22; color: Theme.previewColor
                            }
                            Repeater {
                                model: [{ lbl: "→ PS", app: "photoshop", k: "ps" }, { lbl: "→ AI", app: "illustrator", k: "ai" }, { lbl: "→ CDR", app: "coreldraw", k: "cdr" }]
                                delegate: UiBtn {
                                    required property var modelData
                                    visible: modelData.k === "ps" ? Backend.psRunning : (modelData.k === "ai" ? Backend.aiRunning : Backend.cdrRunning)
                                    label: modelData.lbl; btnHeight: 22; hPad: 6; fontSize: 10; customFg: Theme.activeGreen
                                    onClicked: Backend.applyFaceToApp(model.primaryFaceId, modelData.app)
                                }
                            }
                        }
                    }
                }

                UiEmptyState {
                    visible: qbList.count === 0
                    anchors.fill: parent; showCard: false; iconName: "search"
                    title: Theme.t("empty.filtered.title", "没有符合筛选条件的字体")
                    subtitle: Theme.t("qt.empty.filteredSub", "尝试调整关键词或清除部分筛选条件以查看更多字族。")
                }
            }
        }
    }
}
