import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: overlay
    color: Theme.dark ? "#d908080a" : "#d9f4f4f6"

    property string sampleText: "永和九年，岁在癸丑 FontManager 4K 0123"
    property int previewSize: 38

    signal closeRequested()
    signal openDetail(string familyName)

    MouseArea {
        anchors.fill: parent
        onClicked: overlay.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(1280))
        height: Math.min(parent.height - Theme.dp(48), Theme.dp(800))
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover

        // Block backdrop click-through
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(18)
            spacing: Theme.dp(12)

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(10)

                Text {
                    text: "多字族并排对比 (" + Backend.compareCount + "/6)"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(16)
                    font.weight: Font.DemiBold
                }

                // Shared sample text input
                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.ctlH
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: cmpSample.activeFocus ? Theme.accent : Theme.border
                    TextInput {
                        id: cmpSample
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(12)
                        text: overlay.sampleText
                        clip: true
                        onTextChanged: overlay.sampleText = text
                    }
                }

                Text {
                    text: overlay.previewSize + "px"
                    color: Theme.textSecondary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(11)
                    Layout.preferredWidth: Theme.dp(36)
                    horizontalAlignment: Text.AlignRight
                }

                Slider {
                    from: 14
                    to: 96
                    stepSize: 2
                    value: overlay.previewSize
                    implicitWidth: Theme.dp(110)
                    onMoved: overlay.previewSize = Math.round(value)
                }

                Rectangle {
                    visible: Backend.compareCount > 0
                    height: Theme.ctlSmH
                    width: clrTxt.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    Text {
                        id: clrTxt
                        anchors.centerIn: parent
                        text: "清空"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.clearCompare()
                    }
                }

                Rectangle {
                    width: Theme.dp(28)
                    height: Theme.dp(28)
                    radius: Theme.radiusSm
                    color: closeCmpMouse.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(12)
                    }
                    MouseArea {
                        id: closeCmpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: overlay.closeRequested()
                    }
                }
            }

            // Empty placeholder
            Item {
                visible: Backend.compareCount === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: "尚未添加对比字族。在卡片或详情页点击「对比」即可加入（最多 6 个）"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(13)
                }
            }

            // Side-by-side comparison rows
            ListView {
                visible: Backend.compareCount > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Theme.dp(10)
                model: Backend.compareFamilies

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    id: cmpRow
                    width: ListView.view.width - Theme.dp(6)
                    height: Math.max(Theme.dp(118), Theme.dp(64) + Math.round(overlay.previewSize * 1.6))
                    radius: Theme.radius
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    property string famName: modelData
                    property var faces: Backend.familyFaces(famName)
                    property int faceIdx: 0
                    property var curFace: (faces && faces.length > 0)
                        ? faces[Math.max(0, Math.min(faceIdx, faces.length - 1))]
                        : null

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Theme.dp(12)
                        spacing: Theme.dp(8)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(8)

                            Text {
                                text: cmpRow.famName
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(13)
                                font.weight: Font.DemiBold
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        overlay.closeRequested()
                                        overlay.openDetail(cmpRow.famName)
                                    }
                                }
                            }

                            // Style switcher pills
                            RowLayout {
                                spacing: Theme.dp(4)
                                Repeater {
                                    model: cmpRow.faces
                                    delegate: Rectangle {
                                        property bool sel: index === cmpRow.faceIdx
                                        height: Theme.dp(20)
                                        width: stTxt.implicitWidth + Theme.dp(10)
                                        radius: Theme.dp(4)
                                        color: sel ? Theme.e4 : Theme.e2
                                        border.width: Theme.hairline()
                                        border.color: sel ? Theme.accent : Theme.border
                                        Text {
                                            id: stTxt
                                            anchors.centerIn: parent
                                            text: modelData.style
                                            color: sel ? Theme.textPrimary : Theme.textSecondary
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fs(10)
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: cmpRow.faceIdx = index
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: cmpRow.curFace
                                    ? (cmpRow.curFace.format.toUpperCase() + " · " + cmpRow.curFace.glyphCount + " 字形")
                                    : ""
                                color: Theme.textTertiary
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fs(10)
                            }

                            Text {
                                text: "复制名"
                                color: Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -Theme.dp(3)
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.copyText(cmpRow.famName, "已复制字族名：" + cmpRow.famName)
                                }
                            }

                            Text {
                                text: "移除"
                                color: Theme.expiryRed
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(10)
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -Theme.dp(3)
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.toggleCompare(cmpRow.famName)
                                }
                            }
                        }

                        Item {
                            id: cmpPreview
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            Image {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                asynchronous: true
                                cache: false
                                smooth: false
                                source: {
                                    if (!cmpRow.curFace || cmpPreview.width < 20) return ""
                                    var w = Math.max(160, Math.round(cmpPreview.width / 16) * 16)
                                    return "image://fontpreview/" + encodeURIComponent(cmpRow.curFace.id)
                                        + "?text=" + encodeURIComponent(overlay.sampleText)
                                        + "&size=" + overlay.previewSize
                                        + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                        + "&w=" + w
                                        + "&color=" + encodeURIComponent(Theme.previewHex)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
