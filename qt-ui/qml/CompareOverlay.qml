import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: overlay
    color: Theme.dark ? "#d908080a" : "#d9f4f4f6"

    property string sampleText: Theme.t("qt.sample.default", "永和九年 FontManager 0123")
    property int previewSize: 38
    signal closeRequested()
    signal openDetail(string familyName)

    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true }; onClicked: overlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(1280))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(800))
        radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Theme.dp(18); spacing: Theme.dp(12)

            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(10)
                Text { text: Theme.t("qt.cmp.title", "多字族并排对比 ({count}/6)", { count: Backend.compareCount }); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(16); font.weight: Font.DemiBold }
                Rectangle {
                    Layout.fillWidth: true; height: Theme.ctlH; radius: Theme.radiusSm; color: Theme.e1
                    border.width: Theme.hairline(); border.color: cmpSample.activeFocus ? Theme.accent : Theme.border
                    TextInput {
                        id: cmpSample; anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); text: overlay.sampleText; clip: true
                        onTextChanged: overlay.sampleText = text
                    }
                }
                Text { text: overlay.previewSize + "px"; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(11); Layout.preferredWidth: Theme.dp(36); horizontalAlignment: Text.AlignRight }
                Slider {
                    id: cmpSlider; from: 14; to: 96; stepSize: 2; implicitWidth: Theme.dp(110)
                    Binding { target: cmpSlider; property: "value"; value: overlay.previewSize; when: !cmpSlider.pressed; restoreMode: Binding.RestoreNone }
                    onMoved: overlay.previewSize = Math.round(value)
                }
                UiBtn { visible: Backend.compareCount > 0; label: Theme.t("confirmDestructive.clear", "清除"); btnHeight: 26; hPad: 7; onClicked: Backend.clearCompare() }
                UiBtn { iconName: "x"; btnHeight: 28; hPad: 0; iconSize: 13; onClicked: overlay.closeRequested() }
            }

            Item {
                visible: Backend.compareCount === 0; Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent; width: Math.max(Theme.dp(200), parent.width - Theme.dp(48))
                    wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                    text: Theme.t("qt.cmp.empty", "尚未添加对比字族。在卡片或详情页点击「对比」即可加入（最多 6 个）")
                    color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13)
                }
            }

            ListView {
                visible: Backend.compareCount > 0; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: Theme.dp(10); model: Backend.compareFamilies
                ScrollBar.vertical: UiScrollBar {}
                delegate: Rectangle {
                    id: cmpRow
                    width: ListView.view.width - Theme.dp(6)
                    height: Math.max(Theme.dp(118), cmpHeaderCol.implicitHeight + Math.round(overlay.previewSize * 1.6) + Theme.dp(36))
                    radius: Theme.radius; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
                    property string famName: modelData
                    property var faces: Backend.familyFaces(famName)
                    property int faceIdx: 0
                    property string activeVariation: ""
                    property var curFace: (faces && faces.length > 0) ? faces[Math.max(0, Math.min(faceIdx, faces.length - 1))] : null
                    readonly property var curInstances: (curFace && curFace.instances) ? curFace.instances : []

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: Theme.dp(12); spacing: Theme.dp(8)
                        ColumnLayout {
                            id: cmpHeaderCol; Layout.fillWidth: true; spacing: Theme.dp(6)
                            RowLayout {
                                Layout.fillWidth: true; spacing: Theme.dp(8)
                                Text {
                                    text: cmpRow.famName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { overlay.closeRequested(); overlay.openDetail(cmpRow.famName) } }
                                }
                                Text { text: cmpRow.curFace ? (cmpRow.curFace.format.toUpperCase() + " · " + cmpRow.curFace.glyphCount + " " + Theme.t("detail.glyphs", "字形")) : ""; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
                                Text {
                                    text: Theme.t("qt.cmp.copyName", "复制名"); color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                    MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(3); cursorShape: Qt.PointingHandCursor; onClicked: Backend.copyText(cmpRow.famName, Theme.t("toast.copied", "已复制{what}", { what: " " + cmpRow.famName })) }
                                }
                                Text {
                                    text: Theme.t("qt.cmp.remove", "移除"); color: Theme.expiryRed; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10)
                                    MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(3); cursorShape: Qt.PointingHandCursor; onClicked: Backend.toggleCompare(cmpRow.famName) }
                                }
                            }
                            Flow {
                                visible: !!(cmpRow.faces && cmpRow.faces.length > 0 && (cmpRow.faces.length > 1 || cmpRow.curInstances.length === 0))
                                Layout.fillWidth: true; spacing: Theme.dp(4)
                                Repeater {
                                    model: cmpRow.faces
                                    delegate: UiBtn { label: modelData.style; btnHeight: 20; hPad: 5; fontSize: 10; radiusDp: 4; active: index === cmpRow.faceIdx; onClicked: { cmpRow.faceIdx = index; cmpRow.activeVariation = "" } }
                                }
                            }
                            Flow {
                                visible: cmpRow.curInstances.length > 0
                                Layout.fillWidth: true; spacing: Theme.dp(4)
                                Repeater {
                                    model: cmpRow.curInstances
                                    delegate: UiBtn {
                                        required property var modelData
                                        label: modelData.name; btnHeight: 20; hPad: 5; fontSize: 10; radiusDp: 4
                                        active: cmpRow.activeVariation === (modelData.variation || "")
                                        onClicked: cmpRow.activeVariation = modelData.variation || ""
                                    }
                                }
                            }
                        }
                        FontPreview {
                            Layout.fillWidth: true; Layout.fillHeight: true; faceId: cmpRow.curFace ? cmpRow.curFace.id : ""
                            text: overlay.sampleText.trim().length > 0 ? overlay.sampleText : cmpRow.famName; fontSize: overlay.previewSize; color: Theme.previewColor
                            variation: cmpRow.activeVariation
                        }
                    }
                }
            }
        }
    }
}
