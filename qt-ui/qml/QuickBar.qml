import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: qbOverlay
    color: Theme.dark ? "#a808080a" : "#a8f4f4f6"

    property string sampleText: "永和九年 FontManager"
    signal closeRequested()
    signal openDetail(string familyName)

    Component.onCompleted: qbInput.forceActiveFocus()

    MouseArea {
        anchors.fill: parent
        onClicked: qbOverlay.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(48), Theme.dp(680))
        height: Math.min(parent.height - Theme.dp(64), Theme.dp(560))
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.accent

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(14)
            spacing: Theme.dp(10)

            // QuickBar Header + Search + Running Design App Pills
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                Text {
                    text: "速览选字"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(14)
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.ctlH
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: qbInput.activeFocus ? Theme.accent : Theme.border

                    TextInput {
                        id: qbInput
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(12)
                        text: Backend.searchQuery
                        clip: true
                        onTextChanged: Backend.searchQuery = text
                        Keys.onEscapePressed: qbOverlay.closeRequested()

                        Text {
                            visible: !qbInput.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "快速搜索字族，一键套用到 PS / AI / CorelDRAW 或复制名..."
                            color: Theme.textTertiary
                            font: qbInput.font
                        }
                    }
                }

                // Live design app indicators
                RowLayout {
                    spacing: Theme.dp(4)
                    Rectangle {
                        height: Theme.dp(20)
                        width: Theme.dp(28)
                        radius: Theme.dp(4)
                        color: Backend.psRunning ? Theme.activeGreen : Theme.e2
                        opacity: Backend.psRunning ? 0.9 : 0.45
                        Text {
                            anchors.centerIn: parent
                            text: "PS"
                            color: Backend.psRunning ? "#0b0b0b" : Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(9)
                            font.weight: Font.Bold
                        }
                    }
                    Rectangle {
                        height: Theme.dp(20)
                        width: Theme.dp(26)
                        radius: Theme.dp(4)
                        color: Backend.aiRunning ? Theme.activeGreen : Theme.e2
                        opacity: Backend.aiRunning ? 0.9 : 0.45
                        Text {
                            anchors.centerIn: parent
                            text: "AI"
                            color: Backend.aiRunning ? "#0b0b0b" : Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(9)
                            font.weight: Font.Bold
                        }
                    }
                    Rectangle {
                        height: Theme.dp(20)
                        width: Theme.dp(34)
                        radius: Theme.dp(4)
                        color: Backend.cdrRunning ? Theme.activeGreen : Theme.e2
                        opacity: Backend.cdrRunning ? 0.9 : 0.45
                        Text {
                            anchors.centerIn: parent
                            text: "CDR"
                            color: Backend.cdrRunning ? "#0b0b0b" : Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(9)
                            font.weight: Font.Bold
                        }
                    }
                }

                Rectangle {
                    width: Theme.dp(26)
                    height: Theme.dp(26)
                    radius: Theme.radiusSm
                    color: closeQbMa.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: closeQbMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: qbOverlay.closeRequested()
                    }
                }
            }

            // Fast virtualized preview list
            ListView {
                id: qbList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Theme.dp(5)
                model: Backend.familyModel
                cacheBuffer: Theme.dp(200)

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    width: qbList.width - Theme.dp(6)
                    height: Theme.dp(54)
                    radius: Theme.radiusSm
                    color: qbRowMa.containsMouse ? Theme.e2 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    MouseArea {
                        id: qbRowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Backend.copyText(model.displayName, "已复制字族名：" + model.displayName)
                        }
                        onDoubleClicked: {
                            qbOverlay.closeRequested()
                            qbOverlay.openDetail(model.familyName)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        spacing: Theme.dp(8)

                        ColumnLayout {
                            Layout.preferredWidth: Theme.dp(150)
                            spacing: 0
                            Text {
                                text: model.displayName
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(12)
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (model.anyActive ? "● 已启用" : "○ 未启用") + " · " + model.faceCount + " 样式"
                                color: model.anyActive ? Theme.activeGreen : Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                            }
                        }

                        Item {
                            id: qbPrev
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
                                    if (!model.primaryFaceId || qbPrev.width < 20) return ""
                                    var w = Math.max(100, Math.round(qbPrev.width / 16) * 16)
                                    return "image://fontpreview/" + encodeURIComponent(model.primaryFaceId)
                                        + "?text=" + encodeURIComponent(qbOverlay.sampleText)
                                        + "&size=22"
                                        + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                        + "&w=" + w
                                        + "&color=" + encodeURIComponent(Theme.previewHex)
                                }
                            }
                        }

                        // Quick apply buttons when design apps are running (or always available)
                        Rectangle {
                            visible: Backend.psRunning
                            height: Theme.dp(22)
                            width: Theme.dp(46)
                            radius: Theme.dp(4)
                            color: Theme.e3
                            Text {
                                anchors.centerIn: parent
                                text: "→ PS"
                                color: Theme.activeGreen
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applyFaceToApp(model.primaryFaceId, "photoshop")
                                }
                            }
                        }
                        Rectangle {
                            visible: Backend.aiRunning
                            height: Theme.dp(22)
                            width: Theme.dp(44)
                            radius: Theme.dp(4)
                            color: Theme.e3
                            Text {
                                anchors.centerIn: parent
                                text: "→ AI"
                                color: Theme.activeGreen
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applyFaceToApp(model.primaryFaceId, "illustrator")
                                }
                            }
                        }
                        Rectangle {
                            visible: Backend.cdrRunning
                            height: Theme.dp(22)
                            width: Theme.dp(50)
                            radius: Theme.dp(4)
                            color: Theme.e3
                            Text {
                                anchors.centerIn: parent
                                text: "→ CDR"
                                color: Theme.activeGreen
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fs(10)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applyFaceToApp(model.primaryFaceId, "coreldraw")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
