import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 22
    property string selectedFamily: ""

    signal familySelected(string name)

    readonly property int rowH: Math.max(Theme.dp(46), Math.round(Math.min(previewSize, 42) * 1.45) + Theme.dp(16))

    ListView {
        id: listView
        anchors.fill: parent
        anchors.margins: Theme.dp(10)
        clip: true
        spacing: Theme.dp(4)
        model: Backend.familyModel
        cacheBuffer: root.rowH * 4

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(6)
            contentItem: Rectangle {
                radius: width / 2
                color: Theme.borderHover
            }
        }

        delegate: Rectangle {
            id: row
            width: listView.width - Theme.dp(10)
            height: root.rowH
            radius: Theme.radiusSm
            property bool isDetail: root.selectedFamily === model.familyName
            property bool checked: {
                var _c = Backend.selectionCount
                return Backend.isSelected(model.familyName)
            }
            color: isDetail ? Theme.cardSelected : (checked ? Theme.accentSoft : (rowHover.containsMouse ? Theme.cardHover : Theme.cardBg))
            border.width: Theme.hairline()
            border.color: isDetail ? Theme.accent : (rowHover.containsMouse ? Theme.borderHover : Theme.border)

            Behavior on color { ColorAnimation { duration: 110 } }

            MouseArea {
                id: rowHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.modifiers & Qt.ControlModifier) {
                        Backend.toggleSelect(model.familyName)
                    } else {
                        root.familySelected(model.familyName)
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(10)
                anchors.rightMargin: Theme.dp(10)
                spacing: Theme.dp(10)

                // Multi-select checkbox
                Rectangle {
                    width: Theme.dp(16)
                    height: Theme.dp(16)
                    radius: Theme.dp(3)
                    color: row.checked ? Theme.accent : "transparent"
                    border.width: Theme.hairline()
                    border.color: row.checked ? Theme.accent : Theme.borderHover

                    Text {
                        visible: row.checked
                        anchors.centerIn: parent
                        text: "✓"
                        color: Theme.canvas
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Bold
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            mouse.accepted = true
                            Backend.toggleSelect(model.familyName)
                        }
                    }
                }

                // Family name + style count
                ColumnLayout {
                    Layout.preferredWidth: Theme.dp(200)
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
                        text: model.faceCount + " 样式 · " + model.format.toUpperCase()
                              + (model.isVariable ? " · VAR" : "")
                        color: Theme.textTertiary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                    }
                }

                // Inline 4K rasterized preview
                Item {
                    id: previewSlot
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
                            if (!model.primaryFaceId || previewSlot.width < 20) return ""
                            var w = Math.max(120, Math.round(previewSlot.width / 16) * 16)
                            var sz = Math.min(root.previewSize, 40)
                            return "image://fontpreview/" + encodeURIComponent(model.primaryFaceId)
                                + "?text=" + encodeURIComponent(root.sampleText)
                                + "&size=" + sz
                                + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                + "&w=" + w
                                + "&color=" + encodeURIComponent(Theme.previewHex)
                        }
                    }
                }

                // Copyright pill
                Rectangle {
                    height: Theme.dp(18)
                    width: Theme.dp(34)
                    radius: Theme.dp(4)
                    color: model.copyrightClass === "free" ? Theme.greenBg
                         : (model.copyrightClass === "paid" ? Theme.amberBg : Theme.e2)
                    Text {
                        anchors.centerIn: parent
                        text: model.copyrightClass === "free" ? "免费"
                              : (model.copyrightClass === "paid" ? "收费" : "未知")
                        color: model.copyrightClass === "free" ? Theme.activeGreen
                             : (model.copyrightClass === "paid" ? Theme.starAmber : Theme.textTertiary)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(9)
                    }
                }

                // Favorite star
                Text {
                    text: model.favorite ? "★" : "☆"
                    color: model.favorite ? Theme.starAmber : Theme.textTertiary
                    font.pixelSize: Theme.fs(13)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            mouse.accepted = true
                            Backend.toggleFavorite(model.familyName, !model.favorite)
                        }
                    }
                }

                // Active toggle
                Rectangle {
                    visible: model.source !== "system"
                    width: Theme.dp(30)
                    height: Theme.dp(16)
                    radius: height / 2
                    color: model.anyActive ? Theme.activeGreen : Theme.e3
                    Rectangle {
                        width: parent.height - Theme.dp(4)
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: model.anyActive ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                        color: "#ffffff"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            mouse.accepted = true
                            Backend.toggleFamilyActive(model.familyName, !model.anyActive)
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: Backend.familyModel.count === 0
        anchors.centerIn: parent
        text: Backend.scanning ? "正在扫描本地字体库..." : "当前筛选条件下没有匹配的字体"
        color: Theme.textTertiary
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(14)
    }
}
