import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    visible: opacity > 0.01
    opacity: Backend.selectionCount > 0 ? 1.0 : 0.0
    width: barRow.implicitWidth + Theme.dp(28)
    height: Theme.dp(46)
    radius: Theme.radiusLg
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: Theme.borderHover

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    property var hostWindow: null
    property bool tagPromptOpen: false
    property bool colPromptOpen: false
    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    RowLayout {
        id: barRow
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        spacing: Theme.dp(8)

        Text {
            text: "已选中 " + Backend.selectionCount + " 个字族"
            color: Theme.textPrimary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(12)
            font.weight: Font.DemiBold
        }

        // Bulk Activate
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: actTxt.implicitWidth + Theme.dp(16)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e2
            border.width: Theme.hairline()
            border.color: Theme.borderHover
            Text {
                id: actTxt
                anchors.centerIn: parent
                text: "批量启用"
                color: Theme.activeGreen
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                enabled: !Backend.busy
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.bulkSetSelectedActive(true)
            }
        }

        // Bulk Session Activate ("启用直到关闭")
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: sessTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.blueBg
            border.width: Theme.hairline()
            border.color: Theme.blueAccent
            Text {
                id: sessTxt
                anchors.centerIn: parent
                text: "临时启用"
                color: Theme.blueAccent
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                enabled: !Backend.busy
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.activateSelectedSession()
            }
        }

        // Bulk Deactivate
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: deactTxt.implicitWidth + Theme.dp(16)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e2
            border.width: Theme.hairline()
            border.color: Theme.border
            Text {
                id: deactTxt
                anchors.centerIn: parent
                text: "批量停用"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                enabled: !Backend.busy
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.bulkSetSelectedActive(false)
            }
        }

        // Inline Bulk Tag Input
        Rectangle {
            visible: bar.tagPromptOpen
            implicitWidth: Theme.dp(120)
            implicitHeight: Theme.ctlSmH
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.accent
            TextInput {
                id: bulkTagInput
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(6)
                anchors.rightMargin: Theme.dp(6)
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                onAccepted: {
                    if (text.trim()) {
                        Backend.addTagToSelected(text.trim())
                        text = ""
                        bar.tagPromptOpen = false
                    }
                }
                Text {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: "输入标签回车..."
                    color: Theme.textTertiary
                    font: parent.font
                }
            }
        }

        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: tagBtnTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: bar.tagPromptOpen ? Theme.e3 : Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border
            Text {
                id: tagBtnTxt
                anchors.centerIn: parent
                text: "+ 标签"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    bar.tagPromptOpen = !bar.tagPromptOpen
                    bar.colPromptOpen = false
                    if (bar.tagPromptOpen) bulkTagInput.forceActiveFocus()
                }
            }
        }

        // Inline Add to Collection Input
        Rectangle {
            visible: bar.colPromptOpen
            implicitWidth: Theme.dp(120)
            implicitHeight: Theme.ctlSmH
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.accent
            TextInput {
                id: bulkColInput
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(6)
                anchors.rightMargin: Theme.dp(6)
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                onAccepted: {
                    if (text.trim()) {
                        Backend.addSelectedToCollection(text.trim())
                        text = ""
                        bar.colPromptOpen = false
                    }
                }
                Text {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: "分组名回车..."
                    color: Theme.textTertiary
                    font: parent.font
                }
            }
        }

        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: colBtnTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: bar.colPromptOpen ? Theme.e3 : Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border
            Text {
                id: colBtnTxt
                anchors.centerIn: parent
                text: "+ 分组"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    bar.colPromptOpen = !bar.colPromptOpen
                    bar.tagPromptOpen = false
                    if (bar.colPromptOpen) bulkColInput.forceActiveFocus()
                }
            }
        }

        // Bulk Add to Compare
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: cmpBulkTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border
            Text {
                id: cmpBulkTxt
                anchors.centerIn: parent
                text: "加入对比"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.addSelectedToCompare()
            }
        }

        // Bulk Export to Dir
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: expDirTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border
            Text {
                id: expDirTxt
                anchors.centerIn: parent
                text: "导出文件"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var dir = WinHelper.pickDirectory(bar.hostWindow, "选择批量导出目标文件夹")
                    if (dir) Backend.exportFamiliesToDir(Backend.selectedFamilies, dir)
                }
            }
        }

        // Bulk Trash (confirmed!)
        Rectangle {
            implicitHeight: Theme.ctlSmH
            implicitWidth: trashBtnTxt.implicitWidth + Theme.dp(14)
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.expiryRed
            Text {
                id: trashBtnTxt
                anchors.centerIn: parent
                text: "移入回收站"
                color: Theme.expiryRed
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                enabled: !Backend.busy
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var cnt = Backend.selectionCount
                    bar.requestConfirm(
                        "批量移入回收站",
                        "确定将已选中的 " + cnt + " 个字族移入回收站吗？（系统字体将自动跳过）",
                        "移入回收站",
                        function() { Backend.trashSelected() })
                }
            }
        }

        // Clear selection
        Text {
            text: "取消"
            color: Theme.textSecondary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(11)
            MouseArea {
                anchors.fill: parent
                anchors.margins: -Theme.dp(4)
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.clearSelection()
            }
        }
    }
}
