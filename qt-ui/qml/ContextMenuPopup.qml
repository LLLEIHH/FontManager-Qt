import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: menuPopup
    padding: Theme.dp(5)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    modal: false

    // Store JS arg payloads out-of-band by index so ListModel only holds primitive roles.
    property var _argStore: []
    signal triggered(string actionId, var arg)

    ListModel {
        id: menuModel
    }

    function openAt(px, py, menuItems) {
        menuModel.clear()
        var args = []
        var src = menuItems || []
        for (var i = 0; i < src.length; ++i) {
            var it = src[i]
            args.push(it.arg !== undefined ? it.arg : null)
            menuModel.append({
                itemKind: it.kind || "item",
                itemLabel: it.label || "",
                itemActionId: it.actionId || "",
                itemArgIdx: i,
                itemDanger: !!it.danger,
                itemChecked: !!it.checked,
                itemDisabled: !!it.disabled,
                itemDotColor: it.dotColor || ""
            })
        }
        _argStore = args
        var estH = Theme.dp(12)
        for (var j = 0; j < src.length; ++j) {
            var k = src[j].kind || "item"
            estH += (k === "separator" ? Theme.dp(9) : (k === "heading" ? Theme.dp(22) : Theme.dp(28))) + Theme.dp(2)
        }
        var maxX = parent ? (parent.width - width - Theme.dp(8)) : px
        var maxY = parent ? (parent.height - estH - Theme.dp(8)) : py
        x = Math.max(Theme.dp(6), Math.min(px, maxX))
        y = Math.max(Theme.dp(6), Math.min(py, maxY))
        open()
    }

    width: Theme.dp(220)

    background: Rectangle {
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
    }

    contentItem: Column {
        id: col
        width: menuPopup.availableWidth
        spacing: Theme.dp(2)

        Repeater {
            model: menuModel
            delegate: Item {
                required property string itemKind
                required property string itemLabel
                required property string itemActionId
                required property int itemArgIdx
                required property bool itemDanger
                required property bool itemChecked
                required property bool itemDisabled
                required property string itemDotColor

                width: col.width
                height: itemKind === "separator"
                    ? Theme.dp(9)
                    : (itemKind === "heading" ? Theme.dp(22) : Theme.dp(28))

                // Separator
                Rectangle {
                    visible: parent.itemKind === "separator"
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Theme.dp(6)
                    anchors.rightMargin: Theme.dp(6)
                    height: Theme.hairline()
                    color: Theme.border
                }

                // Section Heading
                Text {
                    visible: parent.itemKind === "heading"
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Theme.dp(8)
                    anchors.rightMargin: Theme.dp(8)
                    text: parent.itemLabel
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                // Action Row
                Rectangle {
                    visible: parent.itemKind !== "separator" && parent.itemKind !== "heading"
                    anchors.fill: parent
                    radius: Theme.dp(4)
                    color: (!parent.itemDisabled && rowMa.containsMouse)
                        ? (parent.itemDanger ? Theme.redBg : Theme.e2)
                        : "transparent"
                    opacity: parent.itemDisabled ? 0.42 : 1.0

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(8)
                        anchors.rightMargin: Theme.dp(8)
                        spacing: Theme.dp(6)

                        Rectangle {
                            visible: parent.parent.parent.itemDotColor.length > 0
                            width: Theme.dp(8)
                            height: Theme.dp(8)
                            radius: width / 2
                            color: parent.parent.parent.itemDotColor || "transparent"
                        }

                        Text {
                            text: parent.parent.parent.itemLabel
                            color: parent.parent.parent.itemDanger ? Theme.expiryRed : Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: parent.parent.parent.itemChecked
                            text: "✓"
                            color: Theme.activeGreen
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.Bold
                        }
                    }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !parent.parent.itemDisabled
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var aid = parent.parent.itemActionId
                            var idx = parent.parent.itemArgIdx
                            var aarg = (idx >= 0 && idx < menuPopup._argStore.length) ? menuPopup._argStore[idx] : null
                            menuPopup.close()
                            if (aid) menuPopup.triggered(aid, aarg)
                        }
                    }
                }
            }
        }
    }
}
