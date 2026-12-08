import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: menuPopup
    padding: Theme.dp(5)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    modal: false
    width: Theme.dp(220)

    property var menuItems: []
    signal triggered(string actionId, var arg)

    function openAt(px, py, items) {
        var src = items || []
        menuItems = src
        var estH = Theme.dp(12)
        for (var j = 0; j < src.length; ++j) {
            var k = src[j].kind || "item"
            estH += (k === "separator" ? Theme.dp(9) : (k === "heading" ? Theme.dp(22) : Theme.dp(28))) + Theme.dp(2)
        }
        x = Math.max(Theme.dp(6), Math.min(px, parent ? (parent.width - width - Theme.dp(8)) : px))
        y = Math.max(Theme.dp(6), Math.min(py, parent ? (parent.height - estH - Theme.dp(8)) : py))
        open()
    }

    background: Rectangle { radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover }

    contentItem: Column {
        id: col; width: menuPopup.availableWidth; spacing: Theme.dp(2)
        Repeater {
            model: menuPopup.menuItems
            delegate: Item {
                id: menuRow; required property var modelData
                readonly property string kind: modelData.kind || "item"
                readonly property bool disabled: !!modelData.disabled
                width: col.width
                height: kind === "separator" ? Theme.dp(9) : (kind === "heading" ? Theme.dp(22) : Theme.dp(28))

                Rectangle {
                    visible: menuRow.kind === "separator"; anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6)
                    height: Theme.hairline(); color: Theme.border
                }
                Text {
                    visible: menuRow.kind === "heading"; anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8)
                    text: menuRow.modelData.label || ""; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium; elide: Text.ElideRight
                }
                Rectangle {
                    visible: menuRow.kind !== "separator" && menuRow.kind !== "heading"; anchors.fill: parent; radius: Theme.dp(4)
                    color: (!menuRow.disabled && rowMa.containsMouse) ? (menuRow.modelData.danger ? Theme.redBg : Theme.e2) : "transparent"
                    opacity: menuRow.disabled ? 0.42 : 1.0
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                        Rectangle { visible: !!(menuRow.modelData.dotColor); width: Theme.dp(8); height: Theme.dp(8); radius: width / 2; color: menuRow.modelData.dotColor || "transparent" }
                        Text { text: menuRow.modelData.label || ""; color: menuRow.modelData.danger ? Theme.expiryRed : Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { visible: !!menuRow.modelData.checked; text: "✓"; color: Theme.activeGreen; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Bold }
                    }
                    MouseArea {
                        id: rowMa; anchors.fill: parent; hoverEnabled: true; enabled: !menuRow.disabled; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var aid = menuRow.modelData.actionId || "", aarg = menuRow.modelData.arg !== undefined ? menuRow.modelData.arg : null
                            menuPopup.close(); if (aid) menuPopup.triggered(aid, aarg)
                        }
                    }
                }
            }
        }
    }
}
