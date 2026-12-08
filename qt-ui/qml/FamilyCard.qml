import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Rectangle {
    id: card

    property string familyName: ""
    property string displayName: ""
    property string format: ""
    property string copyrightClass: ""
    property string source: ""
    property int faceCount: 0
    property int activeCount: 0
    property bool allActive: false
    property bool anyActive: false
    property bool favorite: false
    property int rating: 0
    property bool isVariable: false
    property string primaryFaceId: ""
    property var tags: []
    property bool sessionActive: false
    property bool hasConflict: false
    property int brokenFaces: 0
    property bool copyrightExpired: false

    property string sampleText: ""
    property int previewSize: 32
    property bool selected: false
    property bool allowInlineExpand: true

    property bool expanded: false
    property var expandedFaces: []
    property string hoveredFaceId: ""

    readonly property bool partialActive: activeCount > 0 && activeCount < faceCount
    readonly property string effectiveSample: sampleText.trim().length > 0 ? sampleText : displayName
    readonly property string activePreviewFaceId: hoveredFaceId.length > 0 ? hoveredFaceId : primaryFaceId

    property bool multiChecked: {
        var _c = Backend.selectionCount
        return Backend.isSelected(card.familyName)
    }

    signal clickedFamily(string name, int modifiers)
    signal contextMenuRequested(string name, real gx, real gy)

    function toggleExpand() {
        if (card.faceCount <= 1) return
        if (!card.expanded) {
            card.expandedFaces = Backend.familyFaces(card.familyName)
            card.expanded = true
        } else {
            card.expanded = false
            card.hoveredFaceId = ""
        }
    }

    function tagColorFor(tagName) {
        var list = Backend.tagList
        for (var i = 0; i < list.length; ++i) {
            if (list[i].name === tagName && list[i].color) {
                return Theme.tagColorHex(list[i].color)
            }
        }
        return ""
    }

    implicitHeight: mainCol.implicitHeight + Theme.dp(24)

    radius: Theme.radius
    color: selected ? Theme.cardSelected : (multiChecked ? Theme.accentSoft : (hoverArea.containsMouse ? Theme.cardHover : Theme.cardBg))
    border.width: selected ? Math.max(Theme.hairline() * 1.5, 1.0) : Theme.hairline()
    border.color: selected ? Theme.accent : (multiChecked ? Theme.borderHover : (hoverArea.containsMouse ? Theme.borderHover : Theme.border))
    opacity: (anyActive || source === "system") ? 1.0 : 0.92

    Behavior on color { ColorAnimation { duration: Theme.animMs(110); easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Theme.animMs(110); easing.type: Easing.OutCubic } }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                var gp = mapToItem(null, mouse.x, mouse.y)
                card.contextMenuRequested(card.familyName, gp.x, gp.y)
            } else {
                card.clickedFamily(card.familyName, mouse.modifiers)
            }
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.dp(12)
        spacing: Theme.dp(8)

        // Card Header Row
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(7)

            // Multi-select checkbox
            Rectangle {
                implicitWidth: Theme.dp(15)
                implicitHeight: Theme.dp(15)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(3)
                color: card.multiChecked ? Theme.accent : "transparent"
                border.width: Theme.hairline()
                border.color: card.multiChecked ? Theme.accent : Theme.borderHover
                opacity: (card.multiChecked || hoverArea.containsMouse || Backend.selectionCount > 0) ? 1.0 : 0.3

                LucideIcon {
                    visible: card.multiChecked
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
                        Backend.toggleSelect(card.familyName)
                    }
                }
            }

            // Format / VAR pill
            Rectangle {
                implicitHeight: Theme.dp(18)
                implicitWidth: fmtLbl.implicitWidth + Theme.dp(10)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(4)
                color: card.isVariable ? Theme.accentSoft : Theme.e2
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: fmtLbl
                    anchors.centerIn: parent
                    text: card.isVariable ? "VAR" : card.format.toUpperCase()
                    color: card.isVariable ? Theme.textPrimary : Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    font.weight: card.isVariable ? Font.DemiBold : Font.Normal
                }
            }

            // Active status dot (green = active, blue = session-only)
            Rectangle {
                visible: card.anyActive
                implicitWidth: Theme.dp(6)
                implicitHeight: Theme.dp(6)
                Layout.alignment: Qt.AlignVCenter
                radius: implicitWidth / 2
                color: card.sessionActive ? Theme.blueAccent : Theme.activeGreen
            }

            // Family display name
            Text {
                text: card.displayName
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(13)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            // Broken faces indicator (text pill only when broken)
            Rectangle {
                visible: card.brokenFaces > 0
                implicitHeight: Theme.dp(18)
                implicitWidth: brkTxt.implicitWidth + Theme.dp(8)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(4)
                color: Theme.amberBg
                Text {
                    id: brkTxt
                    anchors.centerIn: parent
                    text: "损坏 " + card.brokenFaces
                    color: Theme.starAmber
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }
            }

            // Expandable styles button (matches original FamilyCard chevron + count)
            Rectangle {
                visible: card.faceCount > 1
                implicitHeight: Theme.dp(22)
                implicitWidth: stRow.implicitWidth + Theme.dp(10)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(4)
                color: card.expanded ? Theme.e3 : (stMa.containsMouse ? Theme.e2 : "transparent")
                border.width: (card.expanded || stMa.containsMouse) ? Theme.hairline() : 0
                border.color: Theme.border

                RowLayout {
                    id: stRow
                    anchors.centerIn: parent
                    spacing: Theme.dp(3)
                    LucideIcon {
                        name: "chevron-right"
                        size: Theme.dp(12)
                        color: Theme.textTertiary
                        rotation: card.expanded ? 90 : 0
                        Layout.alignment: Qt.AlignVCenter
                        Behavior on rotation { NumberAnimation { duration: Theme.animMs(130); easing.type: Easing.OutCubic } }
                    }
                    Text {
                        text: card.partialActive
                            ? (card.activeCount + "/" + card.faceCount + " 样式")
                            : (card.faceCount + " 样式")
                        color: card.partialActive ? Theme.activeGreen : Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: stMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        if (card.allowInlineExpand) {
                            card.toggleExpand()
                        } else {
                            card.expandedFaces = Backend.familyFaces(card.familyName)
                            facePopover.open()
                        }
                    }
                }
            }

            // Copyright badge pill
            Rectangle {
                implicitHeight: Theme.dp(18)
                implicitWidth: cpyTagTxt.implicitWidth + Theme.dp(10)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(4)
                color: Theme.copyrightBg(card.copyrightClass, card.copyrightExpired)
                Text {
                    id: cpyTagTxt
                    anchors.centerIn: parent
                    text: Theme.copyrightLabel(card.copyrightClass, card.copyrightExpired)
                    color: Theme.copyrightFg(card.copyrightClass, card.copyrightExpired)
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    font.weight: Font.Medium
                }
            }

            // Conflict warning icon (original AlertTriangle icon-only)
            Item {
                visible: card.hasConflict
                implicitWidth: Theme.dp(20)
                implicitHeight: Theme.dp(20)
                Layout.alignment: Qt.AlignVCenter
                LucideIcon {
                    anchors.centerIn: parent
                    name: "alert-triangle"
                    size: Theme.dp(13)
                    color: Theme.starAmber
                }
                MouseArea {
                    id: confTipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
                ToolTip.visible: confTipMa.containsMouse
                ToolTip.delay: 350
                ToolTip.text: "存在同名冲突字体文件"
            }

            // Compact star rating indicator (when rated)
            RowLayout {
                visible: card.rating > 0
                spacing: Theme.dp(2)
                Layout.alignment: Qt.AlignVCenter
                LucideIcon {
                    name: "star"
                    size: Theme.dp(11)
                    filled: true
                    color: Theme.starAmber
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    text: card.rating.toString()
                    color: Theme.starAmber
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // Compare toggle — ICON-ONLY (matches Lucide Columns2, saves space)
            Rectangle {
                property bool inCmp: {
                    var _c = Backend.compareCount
                    return Backend.isInCompare(card.familyName)
                }
                implicitWidth: Theme.dp(22)
                implicitHeight: Theme.dp(22)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(5)
                color: inCmp ? Theme.accentSoft : (cmpCardMa.containsMouse ? Theme.e3 : "transparent")
                border.width: inCmp ? Theme.hairline() : 0
                border.color: Theme.borderHover
                LucideIcon {
                    anchors.centerIn: parent
                    name: "columns-2"
                    size: Theme.dp(13)
                    color: parent.inCmp ? Theme.textPrimary : (cmpCardMa.containsMouse ? Theme.textSecondary : Theme.textTertiary)
                }
                MouseArea {
                    id: cmpCardMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleCompare(card.familyName)
                    }
                }
                ToolTip.visible: cmpCardMa.containsMouse
                ToolTip.delay: 450
                ToolTip.text: inCmp ? "移出对比" : "加入对比"
            }

            // Favorite star icon button
            Rectangle {
                implicitWidth: Theme.dp(22)
                implicitHeight: Theme.dp(22)
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.dp(5)
                color: starMouse.containsMouse ? Theme.e3 : "transparent"
                LucideIcon {
                    anchors.centerIn: parent
                    name: "star"
                    size: Theme.dp(13)
                    filled: card.favorite
                    color: card.favorite ? Theme.starAmber : (starMouse.containsMouse ? Theme.textSecondary : Theme.textTertiary)
                }
                MouseArea {
                    id: starMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleFavorite(card.familyName, !card.favorite)
                        Backend.playSound(!card.favorite ? "star-on" : "star-off")
                    }
                }
                ToolTip.visible: starMouse.containsMouse
                ToolTip.delay: 450
                ToolTip.text: card.favorite ? "取消收藏" : "加入收藏"
            }

            // System lock icon (original Lock icon instead of "系统" text box)
            Item {
                visible: card.source === "system"
                implicitWidth: Theme.dp(22)
                implicitHeight: Theme.dp(22)
                Layout.alignment: Qt.AlignVCenter
                LucideIcon {
                    anchors.centerIn: parent
                    name: "lock"
                    size: Theme.dp(13)
                    color: Theme.textTertiary
                }
                MouseArea {
                    id: lockMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
                ToolTip.visible: lockMa.containsMouse
                ToolTip.delay: 350
                ToolTip.text: "系统内置字体（不可停用）"
            }

            // Activation pill toggle (perfectly aligned with row center)
            Rectangle {
                visible: card.source !== "system"
                implicitWidth: Theme.dp(34)
                implicitHeight: Theme.dp(18)
                Layout.alignment: Qt.AlignVCenter
                radius: implicitHeight / 2
                color: card.anyActive ? (card.sessionActive ? Theme.blueAccent : Theme.activeGreen) : Theme.e3
                border.width: Theme.hairline()
                border.color: Theme.border

                Rectangle {
                    width: parent.height - Theme.dp(4)
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: card.anyActive ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: Theme.animMs(130); easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        var next = !card.anyActive
                        Backend.toggleFamilyActive(card.familyName, next)
                        Backend.playSound(next ? "toggle-on" : "toggle-off")
                    }
                }
            }
        }

        // Crisp 1:1 Physical-Pixel Rust Swash Font Preview
        Item {
            id: previewBox
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(Theme.dp(48), Math.round(card.previewSize * 1.65))
            clip: true

            FontPreview {
                id: previewItem
                anchors.fill: parent
                faceId: card.activePreviewFaceId
                text: card.effectiveSample
                fontSize: card.previewSize
                color: Theme.previewColor
            }

            Rectangle {
                visible: previewItem.loading && !previewItem.ready
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(parent.width * 0.55, Theme.dp(260))
                height: Math.max(Theme.dp(18), card.previewSize * 0.65)
                radius: Theme.dp(4)
                color: Theme.e2
            }
        }

        // Inline tags strip (colored dots matching TagDock)
        Flow {
            visible: !!(card.tags && card.tags.length > 0)
            Layout.fillWidth: true
            spacing: Theme.dp(4)
            Repeater {
                model: card.tags ? card.tags.slice(0, 8) : []
                delegate: Rectangle {
                    property string dotHex: card.tagColorFor(modelData)
                    height: Theme.dp(18)
                    width: tagRow.implicitWidth + Theme.dp(10)
                    radius: Theme.dp(4)
                    color: Theme.e2
                    RowLayout {
                        id: tagRow
                        anchors.centerIn: parent
                        spacing: Theme.dp(4)
                        Rectangle {
                            visible: parent.parent.dotHex.length > 0
                            implicitWidth: Theme.dp(6)
                            implicitHeight: Theme.dp(6)
                            Layout.alignment: Qt.AlignVCenter
                            radius: implicitWidth / 2
                            color: parent.parent.dotHex || "transparent"
                        }
                        Text {
                            text: "#" + modelData
                            color: Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                        }
                    }
                }
            }
        }

        // Inline expanded styles list (single-column mode)
        ColumnLayout {
            visible: card.allowInlineExpand && card.expanded && card.expandedFaces.length > 0
            Layout.fillWidth: true
            Layout.topMargin: Theme.dp(4)
            spacing: Theme.dp(4)

            Rectangle {
                Layout.fillWidth: true
                height: Theme.hairline()
                color: Theme.border
            }

            Repeater {
                model: (card.allowInlineExpand && card.expanded) ? card.expandedFaces : []
                delegate: Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Theme.dp(34)
                    radius: Theme.dp(5)
                    color: faceHover.containsMouse ? Theme.e2 : Theme.e1

                    MouseArea {
                        id: faceHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: card.hoveredFaceId = modelData.id
                        onExited: if (card.hoveredFaceId === modelData.id) card.hoveredFaceId = ""
                        onClicked: function(mouse) {
                            mouse.accepted = true
                            Backend.copyText(
                                card.familyName + " " + modelData.style,
                                "已复制字重名：" + card.familyName + " " + modelData.style)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(10)
                        anchors.rightMargin: Theme.dp(10)
                        spacing: Theme.dp(10)

                        Rectangle {
                            implicitWidth: Theme.dp(6)
                            implicitHeight: Theme.dp(6)
                            Layout.alignment: Qt.AlignVCenter
                            radius: implicitWidth / 2
                            color: modelData.active ? Theme.activeGreen : Theme.textDisabled
                        }

                        Text {
                            text: modelData.style
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(110)
                            Layout.alignment: Qt.AlignVCenter
                            elide: Text.ElideRight
                        }

                        FontPreview {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            faceId: modelData.id
                            text: card.effectiveSample
                            fontSize: Math.min(20, Math.max(14, Math.round(card.previewSize * 0.6)))
                            color: Theme.previewColor
                        }

                        Text {
                            text: modelData.format.toUpperCase()
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Rectangle {
                            visible: modelData.source !== "system"
                            implicitWidth: Theme.dp(28)
                            implicitHeight: Theme.dp(15)
                            Layout.alignment: Qt.AlignVCenter
                            radius: implicitHeight / 2
                            color: modelData.active ? Theme.activeGreen : Theme.e3
                            border.width: Theme.hairline()
                            border.color: Theme.border
                            Rectangle {
                                width: parent.height - Theme.dp(4)
                                height: width
                                radius: width / 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: modelData.active ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                                color: "#ffffff"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true
                                    Backend.setFaceActive(modelData.id, card.familyName, !modelData.active)
                                    card.expandedFaces = Backend.familyFaces(card.familyName)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Anchored face popup for multi-column grid cards
    Popup {
        id: facePopover
        x: Theme.dp(12)
        y: Theme.dp(38)
        width: Math.min(card.width - Theme.dp(24), Theme.dp(380))
        height: Math.min(Theme.dp(280), facePopList.contentHeight + Theme.dp(16))
        padding: Theme.dp(6)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: Theme.radius
            color: Theme.panelBg
            border.width: Theme.hairline()
            border.color: Theme.borderHover
        }

        contentItem: ListView {
            id: facePopList
            clip: true
            spacing: Theme.dp(3)
            model: card.expandedFaces
            delegate: Rectangle {
                width: facePopList.width
                height: Theme.dp(30)
                radius: Theme.dp(4)
                color: popMa.containsMouse ? Theme.e2 : "transparent"
                MouseArea {
                    id: popMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: card.hoveredFaceId = modelData.id
                    onExited: if (card.hoveredFaceId === modelData.id) card.hoveredFaceId = ""
                    onClicked: Backend.copyText(card.familyName + " " + modelData.style, "已复制字重名")
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(8)
                    anchors.rightMargin: Theme.dp(8)
                    spacing: Theme.dp(6)
                    Rectangle {
                        implicitWidth: Theme.dp(6)
                        implicitHeight: Theme.dp(6)
                        Layout.alignment: Qt.AlignVCenter
                        radius: implicitWidth / 2
                        color: modelData.active ? Theme.activeGreen : Theme.textDisabled
                    }
                    Text {
                        text: modelData.style
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: modelData.source !== "system"
                        implicitWidth: Theme.dp(28)
                        implicitHeight: Theme.dp(15)
                        Layout.alignment: Qt.AlignVCenter
                        radius: implicitHeight / 2
                        color: modelData.active ? Theme.activeGreen : Theme.e3
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        Rectangle {
                            width: parent.height - Theme.dp(4)
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: modelData.active ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                            color: "#ffffff"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(m) {
                                m.accepted = true
                                Backend.setFaceActive(modelData.id, card.familyName, !modelData.active)
                                card.expandedFaces = Backend.familyFaces(card.familyName)
                            }
                        }
                    }
                }
            }
        }
    }
}
