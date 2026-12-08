import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 28
    property string selectedFamily: ""

    signal familySelected(string name)

    // Dense 4K multi-column specimen wall (2..5 columns depending on logical width)
    readonly property int columns: {
        var usable = Math.max(300, width - Theme.dp(24))
        var tileMin = Theme.dp(290)
        return Math.max(2, Math.min(5, Math.floor(usable / tileMin)))
    }
    readonly property int tileHeight: Math.max(Theme.dp(120), Theme.dp(62) + Math.round(previewSize * 1.65))

    GridView {
        id: wall
        anchors.fill: parent
        anchors.margins: Theme.dp(12)
        clip: true
        model: Backend.familyModel
        cellWidth: Math.floor(width / root.columns)
        cellHeight: root.tileHeight + Theme.dp(10)
        cacheBuffer: root.tileHeight * 2

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Item {
            width: wall.cellWidth
            height: wall.cellHeight

            Rectangle {
                id: tile
                anchors.fill: parent
                anchors.rightMargin: Theme.dp(10)
                anchors.bottomMargin: Theme.dp(10)
                radius: Theme.radiusSm
                property bool isSelected: root.selectedFamily === model.familyName
                color: isSelected ? Theme.e3 : (tileMouse.containsMouse ? Theme.e2 : Theme.e1)
                border.width: Theme.hairline()
                border.color: isSelected ? Theme.accent : Theme.border

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (mouse.modifiers & Qt.ControlModifier) {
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
                        spacing: Theme.dp(4)

                        Text {
                            text: model.displayName
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: model.source === "system"
                            text: "SYS"
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(9)
                        }
                        Text {
                            text: model.copyrightClass === "free" ? "免费"
                                  : (model.copyrightClass === "paid" ? "收费" : "未知")
                            color: model.copyrightClass === "free" ? Theme.activeGreen : Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                        }
                        Text {
                            text: model.favorite ? "★" : "☆"
                            color: model.favorite ? Theme.starAmber : Theme.textTertiary
                            font.pixelSize: Theme.fs(11)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    mouse.accepted = true
                                    Backend.toggleFavorite(model.familyName, !model.favorite)
                                }
                            }
                        }
                    }

                    Item {
                        id: specBox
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
                                if (!model.primaryFaceId || specBox.width < 16) return ""
                                var w = Math.max(96, Math.round(specBox.width / 16) * 16)
                                return "image://fontpreview/" + encodeURIComponent(model.primaryFaceId)
                                    + "?text=" + encodeURIComponent(root.sampleText)
                                    + "&size=" + root.previewSize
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
