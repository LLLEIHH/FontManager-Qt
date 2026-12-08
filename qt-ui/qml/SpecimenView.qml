import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 28
    property string selectedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy)
    signal wheelZoom(int delta)

    // Dense 4K multi-column specimen wall (2..5 columns depending on logical width)
    readonly property int columns: {
        var usable = Math.max(300, width - Theme.dp(24))
        var tileMin = Theme.dp(280)
        return Math.max(2, Math.min(5, Math.floor(usable / tileMin)))
    }
    readonly property int tileHeight: Math.max(Theme.dp(116), Theme.dp(58) + Math.round(previewSize * 1.65))

    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: function(event) {
            root.wheelZoom(event.angleDelta.y > 0 ? 4 : -4)
            event.accepted = true
        }
    }

    GridView {
        id: wall
        anchors.fill: parent
        anchors.margins: Theme.dp(12)
        clip: true
        model: Backend.familyModel
        cellWidth: Math.floor(width / root.columns)
        cellHeight: root.tileHeight + Theme.dp(10)
        cacheBuffer: root.tileHeight * 2

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(6)
            contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
        }

        delegate: Item {
            width: wall.cellWidth
            height: wall.cellHeight

            Rectangle {
                id: tile
                anchors.fill: parent
                anchors.rightMargin: Theme.dp(10)
                anchors.bottomMargin: Theme.dp(10)
                radius: Theme.radius
                property bool isSelected: root.selectedFamily === model.familyName
                color: isSelected ? Theme.cardSelected : (tileMouse.containsMouse ? Theme.cardHover : Theme.cardBg)
                border.width: Theme.hairline()
                border.color: isSelected ? Theme.accent : (tileMouse.containsMouse ? Theme.borderHover : Theme.border)

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            var gp = mapToItem(null, mouse.x, mouse.y)
                            root.contextMenuRequested(model.familyName, gp.x, gp.y)
                        } else if (mouse.modifiers & Qt.ControlModifier) {
                            Backend.toggleSelect(model.familyName)
                        } else {
                            Backend.copyText(model.displayName, "已复制字族名：" + model.displayName)
                            root.familySelected(model.familyName)
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.dp(10)
                    spacing: Theme.dp(6)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(5)

                        Rectangle {
                            visible: model.anyActive
                            implicitWidth: Theme.dp(6)
                            implicitHeight: Theme.dp(6)
                            Layout.alignment: Qt.AlignVCenter
                            radius: implicitWidth / 2
                            color: model.sessionActive ? Theme.blueAccent : Theme.activeGreen
                        }

                        Text {
                            text: model.displayName
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }
                        LucideIcon {
                            visible: model.source === "system"
                            name: "lock"
                            size: Theme.dp(11)
                            color: Theme.textTertiary
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Rectangle {
                            implicitHeight: Theme.dp(16)
                            implicitWidth: specCpyTxt.implicitWidth + Theme.dp(8)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.dp(3)
                            color: Theme.copyrightBg(model.copyrightClass, model.copyrightExpired)
                            Text {
                                id: specCpyTxt
                                anchors.centerIn: parent
                                text: Theme.copyrightLabel(model.copyrightClass, model.copyrightExpired)
                                color: Theme.copyrightFg(model.copyrightClass, model.copyrightExpired)
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                            }
                        }
                        Rectangle {
                            implicitWidth: Theme.dp(20)
                            implicitHeight: Theme.dp(20)
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.dp(4)
                            color: specStarMa.containsMouse ? Theme.e3 : "transparent"
                            LucideIcon {
                                anchors.centerIn: parent
                                name: "star"
                                size: Theme.dp(12)
                                filled: model.favorite
                                color: model.favorite ? Theme.starAmber : Theme.textTertiary
                            }
                            MouseArea {
                                id: specStarMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    mouse.accepted = true
                                    Backend.toggleFavorite(model.familyName, !model.favorite)
                                }
                            }
                        }
                    }

                    FontPreview {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        faceId: model.primaryFaceId
                        text: root.sampleText.trim().length > 0 ? root.sampleText : model.displayName
                        fontSize: root.previewSize
                        color: Theme.previewColor
                    }
                }
            }
        }
    }
}
