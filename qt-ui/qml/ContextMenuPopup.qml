import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: menuPopup
    anchors.fill: parent
    visible: false

    property var menuItems: []
    property real menuX: 0
    property real menuY: 0
    property int activeSubIndex: -1
    property var subItems: []
    property real subX: 0
    property real subY: 0
    property real subMaxH: Theme.dp(340)
    property bool inlineEditing: false
    readonly property real menuWidth: Theme.dp(196)
    readonly property real subWidth: Theme.dp(176)

    signal triggered(string actionId, var arg)

    function estimateHeight(items) {
        var src = items || []
        var estH = Theme.dp(8)
        for (var j = 0; j < src.length; ++j) {
            var k = src[j].kind || "item"
            estH += (k === "separator" ? Theme.dp(7) : (k === "heading" ? Theme.dp(19) : Theme.dp(24))) + Theme.dp(1)
        }
        return estH
    }

    function openAt(px, py, items) {
        subCloseTimer.stop()
        inlineEditing = false
        activeSubIndex = -1
        subItems = []
        var src = items || []
        menuItems = src
        var pw = width > 0 ? width : (parent ? parent.width : 1200)
        var ph = height > 0 ? height : (parent ? parent.height : 800)
        var maxH = Math.max(Theme.dp(120), ph - Theme.dp(12))
        var estH = Math.min(estimateHeight(src), maxH)
        menuX = Math.max(Theme.dp(6), Math.min(px, pw - menuWidth - Theme.dp(8)))
        menuY = Math.max(Theme.dp(6), Math.min(py, ph - estH - Theme.dp(8)))
        visible = true
    }

    function close() {
        subCloseTimer.stop()
        inlineEditing = false
        activeSubIndex = -1
        subItems = []
        visible = false
    }

    function openSubmenu(idx, rowItem, items) {
        subCloseTimer.stop()
        if (activeSubIndex === idx && subItems && subItems.length > 0) return
        inlineEditing = false
        activeSubIndex = idx
        subItems = items || []
        var pw = width > 0 ? width : (parent ? parent.width : 1200)
        var ph = height > 0 ? height : (parent ? parent.height : 800)
        var maxH = Math.max(Theme.dp(120), ph - Theme.dp(16))
        subMaxH = maxH
        var estSubH = Math.min(estimateHeight(subItems), maxH)
        var rightX = menuX + menuWidth - Theme.dp(2)
        if (rightX + subWidth > pw - Theme.dp(6) && menuX - subWidth + Theme.dp(2) >= Theme.dp(6)) {
            subX = menuX - subWidth + Theme.dp(2)
        } else {
            subX = Math.max(Theme.dp(6), Math.min(rightX, pw - subWidth - Theme.dp(6)))
        }
        var rowTop = menuY + (rowItem ? rowItem.y : 0)
        subY = Math.max(Theme.dp(6), Math.min(rowTop, ph - estSubH - Theme.dp(6)))
    }

    Timer {
        id: subCloseTimer
        interval: 180
        onTriggered: {
            if (!menuPopup.inlineEditing) {
                menuPopup.activeSubIndex = -1
                menuPopup.subItems = []
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: function(m) {
            menuPopup.close()
            m.accepted = true
        }
        onWheel: function(w) { w.accepted = true }
    }

    Rectangle {
        id: mainCard
        x: menuPopup.menuX
        y: menuPopup.menuY
        width: menuPopup.menuWidth
        height: Math.min(col.implicitHeight + Theme.dp(8), Math.max(Theme.dp(120), menuPopup.height - Theme.dp(12)))
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
        z: 1

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: mainCard.radius; anchors.rightMargin: mainCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: mainCard.radius; color: Theme.shadowDeep
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: function(w) { w.accepted = true }
        }

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.dp(4)
            spacing: Theme.dp(1)

            Repeater {
                model: menuPopup.menuItems
                delegate: Item {
                    id: menuRow
                    required property var modelData
                    required property int index
                    readonly property string kind: (modelData && modelData.kind) ? modelData.kind : "item"
                    readonly property bool disabled: !!(modelData && modelData.disabled)
                    readonly property bool hasSubmenu: !!(modelData && modelData.hasSubmenu)
                    readonly property bool subOpen: hasSubmenu && menuPopup.activeSubIndex === index
                    width: col.width
                    height: kind === "separator" ? Theme.dp(7) : (kind === "heading" ? Theme.dp(19) : Theme.dp(24))

                    Rectangle {
                        visible: menuRow.kind === "separator"
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Theme.dp(6)
                        anchors.rightMargin: Theme.dp(6)
                        height: Theme.hairline()
                        color: Theme.border
                    }
                    Text {
                        visible: menuRow.kind === "heading"
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Theme.dp(7)
                        anchors.rightMargin: Theme.dp(7)
                        text: (menuRow.modelData && menuRow.modelData.label) ? menuRow.modelData.label : ""
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: menuRow.kind !== "separator" && menuRow.kind !== "heading"
                        anchors.fill: parent
                        radius: Theme.dp(4)
                        color: (!menuRow.disabled && (rowMa.containsMouse || menuRow.subOpen))
                            ? (menuRow.modelData.danger ? Theme.redBg : Theme.e2)
                            : "transparent"
                        opacity: menuRow.disabled ? 0.42 : 1.0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(7)
                            anchors.rightMargin: Theme.dp(7)
                            spacing: Theme.dp(5)
                            Rectangle {
                                visible: !!(menuRow.modelData && menuRow.modelData.dotColor)
                                width: Theme.dp(8)
                                height: Theme.dp(8)
                                radius: width / 2
                                color: (menuRow.modelData && menuRow.modelData.dotColor) ? menuRow.modelData.dotColor : "transparent"
                            }
                            Text {
                                text: (menuRow.modelData && menuRow.modelData.label) ? menuRow.modelData.label : ""
                                color: (menuRow.modelData && menuRow.modelData.danger) ? Theme.expiryRed : Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            LucideIcon {
                                visible: !menuRow.hasSubmenu && !!(menuRow.modelData && menuRow.modelData.checked)
                                name: "check"
                                size: Theme.dp(12)
                                strokeWidth: 2.2
                                color: Theme.activeGreen
                            }
                            LucideIcon {
                                visible: menuRow.hasSubmenu
                                name: "chevron-right"
                                size: Theme.dp(12)
                                color: Theme.textTertiary
                            }
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !menuRow.disabled
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (menuRow.hasSubmenu) {
                                    menuPopup.openSubmenu(menuRow.index, menuRow, menuRow.modelData.subItems)
                                } else if (menuPopup.activeSubIndex >= 0 && !menuPopup.inlineEditing) {
                                    subCloseTimer.restart()
                                }
                            }
                            onClicked: {
                                if (menuRow.hasSubmenu) {
                                    menuPopup.openSubmenu(menuRow.index, menuRow, menuRow.modelData.subItems)
                                    return
                                }
                                var aid = (menuRow.modelData && menuRow.modelData.actionId) ? menuRow.modelData.actionId : ""
                                var aarg = (menuRow.modelData && menuRow.modelData.arg !== undefined) ? menuRow.modelData.arg : null
                                menuPopup.close()
                                if (aid) menuPopup.triggered(aid, aarg)
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: subCard
        visible: menuPopup.activeSubIndex >= 0 && menuPopup.subItems && menuPopup.subItems.length > 0
        x: menuPopup.subX
        y: menuPopup.subY
        width: menuPopup.subWidth
        height: Math.min(subCol.implicitHeight + Theme.dp(8), menuPopup.subMaxH)
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
        z: 2

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: subCard.radius; anchors.rightMargin: subCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: subCard.radius; color: Theme.shadowDeep
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onEntered: subCloseTimer.stop()
            onWheel: function(w) { w.accepted = false }
        }

        Flickable {
            id: subFlick
            anchors.fill: parent
            anchors.margins: Theme.dp(4)
            contentWidth: width
            contentHeight: subCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: UiScrollBar {}

            Column {
                id: subCol
                width: subFlick.width
                spacing: Theme.dp(1)

                Repeater {
                    model: menuPopup.subItems
                    delegate: Item {
                        id: subRow
                        required property var modelData
                        readonly property string kind: (modelData && modelData.kind) ? modelData.kind : "item"
                        readonly property bool disabled: !!(modelData && modelData.disabled)
                        property bool editing: false
                        width: subCol.width
                        height: kind === "separator" ? Theme.dp(7) : (kind === "heading" ? Theme.dp(19) : Theme.dp(24))

                        Rectangle {
                            visible: subRow.kind === "separator"
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: Theme.dp(6)
                            anchors.rightMargin: Theme.dp(6)
                            height: Theme.hairline()
                            color: Theme.border
                        }
                        Text {
                            visible: subRow.kind === "heading"
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            text: (subRow.modelData && subRow.modelData.label) ? subRow.modelData.label : ""
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        // Inline new-item prompt row (e.g. "+ 新建分组…")
                        Rectangle {
                            visible: subRow.kind === "inlinePrompt"
                            anchors.fill: parent
                            radius: Theme.dp(4)
                            color: subRow.editing ? Theme.surfaceRaised : (promptMa.containsMouse ? Theme.e2 : "transparent")
                            border.width: subRow.editing ? Theme.hairline() : 0
                            border.color: subRow.editing ? Theme.focusBlue : "transparent"

                            RowLayout {
                                visible: !subRow.editing
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(7)
                                anchors.rightMargin: Theme.dp(7)
                                spacing: Theme.dp(5)
                                LucideIcon {
                                    name: "plus"
                                    size: Theme.dp(12)
                                    color: Theme.focusBlue
                                }
                                Text {
                                    text: (subRow.modelData && subRow.modelData.label) ? subRow.modelData.label : ""
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            MouseArea {
                                id: promptMa
                                visible: !subRow.editing
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: subCloseTimer.stop()
                                onClicked: {
                                    subCloseTimer.stop()
                                    subRow.editing = true
                                    menuPopup.inlineEditing = true
                                    promptInput.text = ""
                                    promptInput.forceActiveFocus()
                                }
                            }

                            RowLayout {
                                id: promptEditRow
                                visible: subRow.editing
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(7)
                                anchors.rightMargin: Theme.dp(4)
                                spacing: Theme.dp(4)

                                function submitValue() {
                                    var val = promptInput.text.trim()
                                    if (!val) return
                                    var aid = (subRow.modelData && subRow.modelData.actionId) ? subRow.modelData.actionId : ""
                                    var baseArg = (subRow.modelData && subRow.modelData.arg !== undefined) ? subRow.modelData.arg : null
                                    subRow.editing = false
                                    menuPopup.close()
                                    if (aid) menuPopup.triggered(aid, { target: baseArg, text: val })
                                }

                                TextInput {
                                    id: promptInput
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    selectByMouse: true
                                    clip: true
                                    onAccepted: promptEditRow.submitValue()
                                    Keys.onEscapePressed: {
                                        subRow.editing = false
                                        menuPopup.inlineEditing = false
                                    }
                                    Text {
                                        visible: !promptInput.text
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (subRow.modelData && subRow.modelData.placeholder) ? subRow.modelData.placeholder : ""
                                        color: Theme.textTertiary
                                        font: promptInput.font
                                    }
                                }

                                Rectangle {
                                    width: Theme.dp(18)
                                    height: Theme.dp(18)
                                    radius: Theme.radiusXs
                                    color: confirmPromptMa.containsMouse ? Theme.focusBlueHover : (promptInput.text.trim().length > 0 ? Theme.focusBlue : Theme.e2)
                                    opacity: promptInput.text.trim().length > 0 ? 1.0 : 0.45
                                    LucideIcon {
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: Theme.dp(11)
                                        strokeWidth: 2.2
                                        color: promptInput.text.trim().length > 0 ? Theme.onPrimary : Theme.textPrimary
                                    }
                                    MouseArea {
                                        id: confirmPromptMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: promptInput.text.trim().length > 0
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: subCloseTimer.stop()
                                        onClicked: promptEditRow.submitValue()
                                    }
                                }
                            }
                        }

                        // Standard submenu item
                        Rectangle {
                            visible: subRow.kind !== "separator" && subRow.kind !== "heading" && subRow.kind !== "inlinePrompt"
                            anchors.fill: parent
                            radius: Theme.dp(4)
                            color: (!subRow.disabled && subMa.containsMouse)
                                ? (subRow.modelData.danger ? Theme.redBg : Theme.e2)
                                : "transparent"
                            opacity: subRow.disabled ? 0.5 : 1.0

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(7)
                                anchors.rightMargin: Theme.dp(7)
                                spacing: Theme.dp(5)
                                Rectangle {
                                    visible: !!(subRow.modelData && subRow.modelData.dotColor)
                                    width: Theme.dp(8)
                                    height: Theme.dp(8)
                                    radius: width / 2
                                    color: (subRow.modelData && subRow.modelData.dotColor) ? subRow.modelData.dotColor : "transparent"
                                }
                                LucideIcon {
                                    visible: !!(subRow.modelData && subRow.modelData.iconName)
                                    name: (subRow.modelData && subRow.modelData.iconName) ? subRow.modelData.iconName : "folder-open"
                                    size: Theme.dp(12)
                                    color: (subRow.modelData && subRow.modelData.checked) ? Theme.activeGreen : Theme.textTertiary
                                }
                                Text {
                                    text: (subRow.modelData && subRow.modelData.label) ? subRow.modelData.label : ""
                                    color: (subRow.modelData && subRow.modelData.danger) ? Theme.expiryRed : Theme.textPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    visible: !!(subRow.modelData && subRow.modelData.hint)
                                    text: (subRow.modelData && subRow.modelData.hint) ? subRow.modelData.hint : ""
                                    color: Theme.textTertiary
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fs(9.5)
                                }
                                LucideIcon {
                                    visible: !!(subRow.modelData && subRow.modelData.checked)
                                    name: "check"
                                    size: Theme.dp(12)
                                    strokeWidth: 2.2
                                    color: Theme.activeGreen
                                }
                            }

                            MouseArea {
                                id: subMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !subRow.disabled
                                cursorShape: Qt.PointingHandCursor
                                onEntered: subCloseTimer.stop()
                                onClicked: {
                                    var aid = (subRow.modelData && subRow.modelData.actionId) ? subRow.modelData.actionId : ""
                                    var aarg = (subRow.modelData && subRow.modelData.arg !== undefined) ? subRow.modelData.arg : null
                                    menuPopup.close()
                                    if (aid) menuPopup.triggered(aid, aarg)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
