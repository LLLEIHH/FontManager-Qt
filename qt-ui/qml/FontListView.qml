import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 22
    property string selectedFamily: ""
    property string lastClickedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy)
    signal wheelZoom(int delta)

    readonly property int rowH: Math.max(Theme.dp(46), Math.round(Math.min(previewSize, 42) * 1.5) + Theme.dp(14))

    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: function(event) {
            root.wheelZoom(event.angleDelta.y > 0 ? 4 : -4)
            event.accepted = true
        }
    }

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
            color: isDetail ? Theme.cardSelected : (checked ? Theme.accentSoft : (rowHoverHandler.hovered ? Theme.cardHover : Theme.cardBg))
            border.width: Theme.hairline()
            border.color: isDetail ? Theme.accent : (rowHoverHandler.hovered ? Theme.borderHover : Theme.border)

            Behavior on color { ColorAnimation { duration: Theme.animMs(100) } }

            HoverHandler {
                id: rowHoverHandler
            }

            MouseArea {
                id: rowHover
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        var gp = mapToItem(null, mouse.x, mouse.y)
                        root.contextMenuRequested(model.familyName, gp.x, gp.y)
                    } else if (mouse.modifiers & Qt.ShiftModifier && root.lastClickedFamily) {
                        Backend.selectRange(root.lastClickedFamily, model.familyName)
                    } else if (mouse.modifiers & Qt.ControlModifier) {
                        Backend.toggleSelect(model.familyName)
                        root.lastClickedFamily = model.familyName
                    } else {
                        root.lastClickedFamily = model.familyName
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
                    implicitWidth: Theme.dp(15)
                    implicitHeight: Theme.dp(15)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(3)
                    color: row.checked ? Theme.accent : "transparent"
                    border.width: Theme.hairline()
                    border.color: row.checked ? Theme.accent : Theme.borderHover

                    LucideIcon {
                        visible: row.checked
                        anchors.centerIn: parent
                        name: "check"
                        size: Theme.dp(10)
                        strokeWidth: 2.4
                        color: Theme.canvas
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

                // Active status dot
                Rectangle {
                    implicitWidth: Theme.dp(6)
                    implicitHeight: Theme.dp(6)
                    Layout.alignment: Qt.AlignVCenter
                    radius: implicitWidth / 2
                    color: model.anyActive
                        ? (model.sessionActive ? Theme.blueAccent : Theme.activeGreen)
                        : Theme.textDisabled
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
                              + (model.hasConflict ? " · ⚠冲突" : "")
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                    }
                }

                // Inline 1:1 physical-pixel preview
                FontPreview {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    faceId: model.primaryFaceId
                    text: root.sampleText.trim().length > 0 ? root.sampleText : model.displayName
                    fontSize: Math.min(root.previewSize, 40)
                    color: Theme.previewColor
                }

                // Copyright pill
                Rectangle {
                    implicitHeight: Theme.dp(18)
                    implicitWidth: cpyListTxt.implicitWidth + Theme.dp(10)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(4)
                    color: Theme.copyrightBg(model.copyrightClass, model.copyrightExpired)
                    Text {
                        id: cpyListTxt
                        anchors.centerIn: parent
                        text: Theme.copyrightLabel(model.copyrightClass, model.copyrightExpired)
                        color: Theme.copyrightFg(model.copyrightClass, model.copyrightExpired)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(9)
                    }
                }

                // Favorite star
                Rectangle {
                    implicitWidth: Theme.dp(22)
                    implicitHeight: Theme.dp(22)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(5)
                    color: listStarMa.containsMouse ? Theme.e3 : "transparent"
                    LucideIcon {
                        anchors.centerIn: parent
                        name: "star"
                        size: Theme.dp(13)
                        filled: model.favorite
                        color: model.favorite ? Theme.starAmber : Theme.textTertiary
                    }
                    MouseArea {
                        id: listStarMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            mouse.accepted = true
                            Backend.toggleFavorite(model.familyName, !model.favorite)
                        }
                    }
                }

                // System lock or Active toggle
                Item {
                    visible: model.source === "system"
                    implicitWidth: Theme.dp(22)
                    implicitHeight: Theme.dp(22)
                    Layout.alignment: Qt.AlignVCenter
                    LucideIcon {
                        anchors.centerIn: parent
                        name: "lock"
                        size: Theme.dp(13)
                        color: Theme.textTertiary
                    }
                }

                Rectangle {
                    visible: model.source !== "system"
                    implicitWidth: Theme.dp(32)
                    implicitHeight: Theme.dp(17)
                    Layout.alignment: Qt.AlignVCenter
                    radius: implicitHeight / 2
                    color: model.anyActive ? (model.sessionActive ? Theme.blueAccent : Theme.activeGreen) : Theme.e3
                    border.width: Theme.hairline()
                    border.color: Theme.border
                    Rectangle {
                        width: parent.height - Theme.dp(4)
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: model.anyActive ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                        color: "#ffffff"
                        Behavior on x { NumberAnimation { duration: Theme.animMs(130); easing.type: Easing.OutCubic } }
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
