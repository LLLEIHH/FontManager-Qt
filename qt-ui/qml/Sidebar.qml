import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: Theme.sidebarBg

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
        height: Theme.dp(32)
        radius: Theme.radiusSm
        color: active ? Theme.e3 : (hoverArea.containsMouse ? Theme.e2 : "transparent")
        border.width: active ? Theme.hairline() : 0
        border.color: Theme.borderHover

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.dp(10)
            anchors.rightMargin: Theme.dp(10)
            spacing: Theme.dp(8)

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
                font.pixelSize: Theme.fs(11)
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

        ColumnLayout {
            width: root.width - Theme.dp(20)
            spacing: Theme.dp(4)

            // Brand header
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: Theme.dp(10)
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
                Layout.bottomMargin: Theme.dp(2)
            }

            NavItem { label: "全部字体"; modeValue: "all"; badgeCount: Backend.totalFamilies }
            NavItem { label: "已启用"; modeValue: "active"; badgeCount: Backend.activeFamilies }
            NavItem { label: "已收藏"; modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
            NavItem { label: "系统字体"; modeValue: "system" }
            NavItem { label: "可变字体"; modeValue: "variable" }

            // Classifications
            Text {
                text: "字形分类"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                Layout.leftMargin: Theme.dp(8)
                Layout.topMargin: Theme.dp(14)
                Layout.bottomMargin: Theme.dp(4)
            }

            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.dp(4)
                spacing: Theme.dp(6)

                Repeater {
                    model: [
                        { key: "", label: "全部" },
                        { key: "sans", label: "无衬线" },
                        { key: "serif", label: "衬线" },
                        { key: "mono", label: "等宽" },
                        { key: "display", label: "展示" },
                        { key: "script", label: "手写" }
                    ]
                    delegate: Rectangle {
                        property bool selected: Backend.classificationFilter === modelData.key
                        height: Theme.dp(24)
                        width: clsTxt.implicitWidth + Theme.dp(16)
                        radius: Theme.radiusSm
                        color: selected ? Theme.e4 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: selected ? Theme.borderHover : Theme.border

                        Text {
                            id: clsTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: selected ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.classificationFilter = modelData.key
                        }
                    }
                }
            }

            // Collections
            Text {
                visible: Backend.collectionList.length > 0
                text: "分组"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                Layout.leftMargin: Theme.dp(8)
                Layout.topMargin: Theme.dp(14)
                Layout.bottomMargin: Theme.dp(2)
            }

            Repeater {
                model: Backend.collectionList
                delegate: NavItem {
                    label: modelData.name
                    modeValue: "collection:" + modelData.name
                    badgeCount: modelData.count
                }
            }

            // Tags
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
        }
    }
}
