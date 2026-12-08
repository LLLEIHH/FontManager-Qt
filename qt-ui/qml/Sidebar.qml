import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: Theme.sidebarBg

    property bool newColOpen: false
    property bool newSnapOpen: false

    signal openSettings()
    signal openCompare()
    signal openDuplicates()

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Theme.hairline()
        color: Theme.border
    }

    component NavItem: Rectangle {
        property string label: ""
        property string modeValue: ""
        property int badgeCount: -1
        property bool active: Backend.navMode === modeValue

        Layout.fillWidth: true
        height: Theme.dp(30)
        radius: Theme.radiusSm
        color: active ? Theme.e3 : (hoverArea.containsMouse ? Theme.e2 : "transparent")
        border.width: active ? Theme.hairline() : 0
        border.color: Theme.borderHover

        Behavior on color { ColorAnimation { duration: 110 } }

        // Crisp left active indicator bar
        Rectangle {
            visible: active
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Theme.dp(2)
            width: Theme.dp(3)
            height: Theme.dp(14)
            radius: Theme.dp(2)
            color: Theme.accent
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.dp(10)
            anchors.rightMargin: Theme.dp(10)
            spacing: Theme.dp(6)

            Text {
                text: label
                color: active ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: active ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                visible: badgeCount >= 0
                text: badgeCount.toString()
                color: Theme.textTertiary
                font.family: Theme.fontMono
                font.pixelSize: Theme.fs(10)
            }
        }

        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Backend.navMode = modeValue
        }
    }

    ScrollView {
        anchors.fill: parent
        anchors.margins: Theme.dp(10)
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(5)
            contentItem: Rectangle {
                radius: width / 2
                color: Theme.borderHover
            }
        }

        ColumnLayout {
            width: root.width - Theme.dp(20)
            spacing: Theme.dp(4)

            // Brand header
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: Theme.dp(8)
                Layout.leftMargin: Theme.dp(6)
                spacing: Theme.dp(8)

                Rectangle {
                    width: Theme.dp(24)
                    height: Theme.dp(24)
                    radius: Theme.dp(6)
                    color: Theme.e3
                    border.width: Theme.hairline()
                    border.color: Theme.borderHover

                    Text {
                        anchors.centerIn: parent
                        text: "F"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(13)
                        font.weight: Font.Bold
                    }
                }

                ColumnLayout {
                    spacing: 0
                    Text {
                        text: "FontManager"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(13)
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: "Qt 6 · v" + Backend.version
                        color: Theme.textTertiary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                    }
                }
            }

            Text {
                text: "字库视图"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                Layout.leftMargin: Theme.dp(8)
                Layout.topMargin: Theme.dp(4)
            }

            NavItem { label: "全部字体"; modeValue: "all"; badgeCount: Backend.totalFamilies }
            NavItem { label: "已启用"; modeValue: "active"; badgeCount: Backend.activeFamilies }
            NavItem { label: "已收藏"; modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
            NavItem { label: "系统字体"; modeValue: "system" }
            NavItem { label: "可变字体"; modeValue: "variable" }
            NavItem { label: "在线字体"; modeValue: "online" }
            NavItem { label: "回收站"; modeValue: "trash"; badgeCount: Backend.trashCount }

            // Classifications
            Text {
                text: "字形分类"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                Layout.leftMargin: Theme.dp(8)
                Layout.topMargin: Theme.dp(12)
                Layout.bottomMargin: Theme.dp(2)
            }

            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.dp(4)
                spacing: Theme.dp(5)

                Repeater {
                    model: ListModel {
                        ListElement { key: ""; label: "全部" }
                        ListElement { key: "sans"; label: "无衬线" }
                        ListElement { key: "serif"; label: "衬线" }
                        ListElement { key: "mono"; label: "等宽" }
                        ListElement { key: "display"; label: "展示" }
                        ListElement { key: "script"; label: "手写" }
                    }
                    delegate: Rectangle {
                        required property string key
                        required property string label
                        property bool selected: Backend.classificationFilter === key
                        height: Theme.dp(22)
                        width: clsTxt.implicitWidth + Theme.dp(12)
                        radius: Theme.radiusSm
                        color: selected ? Theme.e4 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: selected ? Theme.borderHover : Theme.border

                        Text {
                            id: clsTxt
                            anchors.centerIn: parent
                            text: parent.label
                            color: parent.selected ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.classificationFilter = parent.key
                        }
                    }
                }
            }

            // Snapshots section
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.dp(8)
                Layout.rightMargin: Theme.dp(4)
                Layout.topMargin: Theme.dp(14)

                Text {
                    text: "快照 (" + Backend.snapshotList.length + "/5)"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                    Layout.fillWidth: true
                }
                Text {
                    text: "+ 新建"
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.newSnapOpen = !root.newSnapOpen
                            if (root.newSnapOpen) snapInput.forceActiveFocus()
                        }
                    }
                }
            }

            Rectangle {
                visible: root.newSnapOpen
                Layout.fillWidth: true
                height: Theme.dp(26)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.accent

                TextInput {
                    id: snapInput
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(8)
                    anchors.rightMargin: Theme.dp(8)
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    onAccepted: {
                        if (text.trim()) {
                            Backend.createSnapshot(text.trim())
                            text = ""
                            root.newSnapOpen = false
                        }
                    }
                    Text {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "输入快照名回车..."
                        color: Theme.textTertiary
                        font: parent.font
                    }
                }
            }

            Repeater {
                model: Backend.snapshotList
                delegate: Rectangle {
                    property bool active: Backend.navMode === ("snapshot:" + modelData.name)
                    Layout.fillWidth: true
                    height: Theme.dp(30)
                    radius: Theme.radiusSm
                    color: active ? Theme.e3 : (snapRowHover.containsMouse ? Theme.e2 : "transparent")

                    MouseArea {
                        id: snapRowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.navMode = "snapshot:" + modelData.name
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(6)
                        spacing: Theme.dp(4)

                        Text {
                            text: modelData.name
                            color: active ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: "切"
                            color: Theme.activeGreen
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applySnapshot(modelData.name, false)
                                }
                            }
                        }
                        Text {
                            text: "并"
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applySnapshot(modelData.name, true)
                                }
                            }
                        }
                        Text {
                            text: "×"
                            color: Theme.textTertiary
                            font.pixelSize: Theme.fs(11)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.deleteSnapshot(modelData.name)
                                }
                            }
                        }
                    }
                }
            }

            // Collections section
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.dp(8)
                Layout.rightMargin: Theme.dp(4)
                Layout.topMargin: Theme.dp(14)

                Text {
                    text: "分组"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                    Layout.fillWidth: true
                }
                Text {
                    text: "+ 新建"
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.newColOpen = !root.newColOpen
                            if (root.newColOpen) colInput.forceActiveFocus()
                        }
                    }
                }
            }

            Rectangle {
                visible: root.newColOpen
                Layout.fillWidth: true
                height: Theme.dp(26)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.accent

                TextInput {
                    id: colInput
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(8)
                    anchors.rightMargin: Theme.dp(8)
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    onAccepted: {
                        if (text.trim()) {
                            Backend.createCollection(text.trim(), Backend.selectedFamilies)
                            text = ""
                            root.newColOpen = false
                        }
                    }
                    Text {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "输入分组名回车..."
                        color: Theme.textTertiary
                        font: parent.font
                    }
                }
            }

            Repeater {
                model: Backend.collectionList
                delegate: Rectangle {
                    property bool active: Backend.navMode === ("collection:" + modelData.name)
                    Layout.fillWidth: true
                    height: Theme.dp(30)
                    radius: Theme.radiusSm
                    color: active ? Theme.e3 : (colRowHover.containsMouse ? Theme.e2 : "transparent")

                    MouseArea {
                        id: colRowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.navMode = "collection:" + modelData.name
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(6)
                        spacing: Theme.dp(4)

                        Text {
                            text: modelData.name
                            color: active ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.count.toString()
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                        }
                        Text {
                            text: "切"
                            color: Theme.activeGreen
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.applyCollection(modelData.name, false)
                                }
                            }
                        }
                        Text {
                            text: "×"
                            color: Theme.textTertiary
                            font.pixelSize: Theme.fs(11)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -Theme.dp(3)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.deleteCollection(modelData.name)
                                }
                            }
                        }
                    }
                }
            }

            // Tags section
            Text {
                visible: Backend.tagList.length > 0
                text: "标签"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                Layout.leftMargin: Theme.dp(8)
                Layout.topMargin: Theme.dp(14)
                Layout.bottomMargin: Theme.dp(2)
            }

            Repeater {
                model: Backend.tagList
                delegate: NavItem {
                    label: "#" + modelData.name
                    modeValue: "tag:" + modelData.name
                    badgeCount: modelData.count
                }
            }

            // Bottom quick action buttons
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.dp(16)
                spacing: Theme.dp(5)

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(28)
                    radius: Theme.radiusSm
                    color: Backend.compareCount > 0 ? Theme.accentSoft : (cmpSideMa.containsMouse ? Theme.e2 : Theme.e1)
                    border.width: Theme.hairline()
                    border.color: cmpSideMa.containsMouse ? Theme.borderHover : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: Backend.compareCount > 0 ? ("对比 " + Backend.compareCount) : "对比"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: cmpSideMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openCompare()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(28)
                    radius: Theme.radiusSm
                    color: dupSideMa.containsMouse ? Theme.e2 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: dupSideMa.containsMouse ? Theme.borderHover : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "查重"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: dupSideMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openDuplicates()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.dp(28)
                    radius: Theme.radiusSm
                    color: setSideMa.containsMouse ? Theme.e2 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: setSideMa.containsMouse ? Theme.borderHover : Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "设置"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        id: setSideMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openSettings()
                    }
                }
            }
        }
    }
}
