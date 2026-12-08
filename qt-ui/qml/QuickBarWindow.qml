import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: qbWin
    width: Theme.dp(660)
    height: Theme.dp(500)
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property string sampleText: "永和九年 FontManager"
    signal closeRequested()
    signal openDetailInMain(string familyName)

    function summon() {
        WinHelper.positionWindowAtCursorScreen(qbWin)
        WinHelper.applyNativeChrome(qbWin, Theme.dark, false)
        qbWin.show()
        qbWin.raise()
        qbWin.requestActivate()
        qbSearch.forceActiveFocus()
    }

    onActiveChanged: {
        if (!active && visible) {
            qbWin.closeRequested()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.accent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.dp(14)
            spacing: Theme.dp(10)

            // Header bar (draggable)
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                Text {
                    text: "速览选字 (Alt+`)"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(13)
                    font.weight: Font.DemiBold
                    MouseArea {
                        anchors.fill: parent
                        onPressed: qbWin.startSystemMove()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.ctlH
                    radius: Theme.radiusSm
                    color: Theme.e1
                    border.width: Theme.hairline()
                    border.color: qbSearch.activeFocus ? Theme.accent : Theme.border

                    TextInput {
                        id: qbSearch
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
                        Keys.onEscapePressed: qbWin.closeRequested()

                        Text {
                            visible: !qbSearch.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "搜索字体 · 单击复制名 · 右侧直达 PS / AI / CDR..."
                            color: Theme.textTertiary
                            font: qbSearch.font
                        }
                    }
                }

                Rectangle {
                    width: Theme.dp(24)
                    height: Theme.dp(24)
                    radius: Theme.radiusSm
                    color: closeMa.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: qbWin.closeRequested()
                    }
                }
            }

            ListView {
                id: qbListView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Theme.dp(5)
                model: Backend.familyModel
                cacheBuffer: Theme.dp(180)

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    width: qbListView.width - Theme.dp(6)
                    height: Theme.dp(52)
                    radius: Theme.radiusSm
                    color: rowHover.containsMouse ? Theme.e2 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: Theme.border

                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.copyText(model.displayName, "已复制字族名：" + model.displayName)
                        onDoubleClicked: {
                            qbWin.closeRequested()
                            qbWin.openDetailInMain(model.familyName)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        spacing: Theme.dp(8)

                        ColumnLayout {
                            Layout.preferredWidth: Theme.dp(145)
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
                            id: prevWrap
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
                                    if (!model.primaryFaceId || prevWrap.width < 20) return ""
                                    var w = Math.max(100, Math.round(prevWrap.width / 16) * 16)
                                    return "image://fontpreview/" + encodeURIComponent(model.primaryFaceId)
                                        + "?text=" + encodeURIComponent(qbWin.sampleText)
                                        + "&size=22"
                                        + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                        + "&w=" + w
                                        + "&color=" + encodeURIComponent(Theme.previewHex)
                                }
                            }
                        }

                        Rectangle {
                            visible: Backend.psRunning
                            height: Theme.dp(22)
                            width: Theme.dp(44)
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
                            width: Theme.dp(42)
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
                            width: Theme.dp(48)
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
