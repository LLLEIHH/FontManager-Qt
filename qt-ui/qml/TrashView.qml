import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.dp(16)
        spacing: Theme.dp(12)

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: "回收站 (" + Backend.trashList.length + ")"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(16)
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            Rectangle {
                visible: Backend.trashList.length > 0
                implicitHeight: Theme.ctlH
                implicitWidth: emptyTxt.implicitWidth + Theme.dp(20)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.expiryRed

                Text {
                    id: emptyTxt
                    anchors.centerIn: parent
                    text: "清空回收站"
                    color: Theme.expiryRed
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.emptyTrash()
                }
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Theme.dp(6)
            model: Backend.trashList

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
                width: ListView.view.width - Theme.dp(8)
                height: Theme.dp(56)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(12)
                    anchors.rightMargin: Theme.dp(12)
                    spacing: Theme.dp(10)

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(2)
                        Text {
                            text: modelData.family || "未知字族"
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.originalPath
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        implicitHeight: Theme.ctlSmH
                        implicitWidth: resTxt.implicitWidth + Theme.dp(16)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusSm
                        color: Theme.e2
                        border.width: Theme.hairline()
                        border.color: Theme.borderHover
                        Text {
                            id: resTxt
                            anchors.centerIn: parent
                            text: "恢复"
                            color: Theme.activeGreen
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.restoreTrashEntry(modelData.id)
                        }
                    }

                    Rectangle {
                        implicitHeight: Theme.ctlSmH
                        implicitWidth: delTxt.implicitWidth + Theme.dp(16)
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.expiryRed
                        Text {
                            id: delTxt
                            anchors.centerIn: parent
                            text: "彻底删除"
                            color: Theme.expiryRed
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.deleteTrashEntry(modelData.id)
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: Backend.trashList.length === 0
        anchors.centerIn: parent
        text: "回收站为空"
        color: Theme.textTertiary
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(14)
    }
}
