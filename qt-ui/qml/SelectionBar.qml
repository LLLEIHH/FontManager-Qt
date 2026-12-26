import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    visible: Backend.selectionCount > 0 || opacity > 0.01
    opacity: Backend.selectionCount > 0 ? 1.0 : 0.0
    readonly property real maxW: parent ? Math.max(Theme.dp(280), parent.width - Theme.dp(32)) : Theme.dp(940)
    width: Math.min(maxW, Math.max(Theme.dp(220), barFlow.childrenRect.width) + Theme.dp(28))
    height: barFlow.implicitHeight + Theme.dp(16)
    radius: Theme.radiusLg
    color: Theme.panelBg
    border.width: Theme.hairline()
    border.color: Theme.borderHover
    transform: Translate {
        y: Backend.selectionCount > 0 ? 0 : Theme.dp(10)
        Behavior on y { NumberAnimation { duration: Backend.selectionCount > 0 ? Theme.motionBase : Theme.motionExit; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: Backend.selectionCount > 0 ? Theme.motionBase : Theme.motionExit; easing.type: Easing.OutCubic } }

    // Dark top-edge rim / light layered elevation shadow
    Rectangle {
        visible: Theme.dark
        anchors.top: parent.top; anchors.topMargin: Theme.hairline()
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: bar.radius; anchors.rightMargin: bar.radius
        height: Theme.hairline(); color: Theme.edgeHighlightStrong
    }
    Rectangle {
        visible: !Theme.dark
        z: -1; anchors.fill: parent
        anchors.topMargin: Theme.dp(4); anchors.bottomMargin: -Theme.dp(6)
        anchors.leftMargin: Theme.dp(3); anchors.rightMargin: Theme.dp(3)
        radius: bar.radius; color: Theme.shadowSoft
    }
    Rectangle {
        visible: !Theme.dark
        z: -1; anchors.fill: parent
        anchors.topMargin: Theme.dp(1); anchors.bottomMargin: -Theme.dp(3)
        anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
        radius: bar.radius; color: Theme.shadowDeep
    }

    property var hostWindow: null
    signal requestConfirm(string title, string msg, string btnLabel, var callback)

    onVisibleChanged: {
        if (!visible) {
            colPickerPopup.close()
            tagPickerPopup.close()
        }
    }

    Flow {
        id: barFlow
        x: Theme.dp(14); y: Theme.dp(8)
        width: bar.maxW - Theme.dp(28)
        spacing: Theme.dp(6)

        // Selection count badge
        Rectangle {
            height: Theme.dp(26); width: selCntRow.implicitWidth + Theme.dp(14); radius: Theme.dp(6)
            color: Theme.focusBlueSoft; border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
            RowLayout {
                id: selCntRow; anchors.centerIn: parent; spacing: Theme.dp(5)
                LucideIcon { name: "check"; size: Theme.dp(11); strokeWidth: 2.4; color: Theme.focusBlue }
                Text { text: Theme.t("sel.count", "已选 {count} 个", { count: Backend.selectionCount }); color: Theme.focusBlue; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
            }
        }

        UiBtn { label: Theme.t("qt.sel.activate", "批量启用"); btnHeight: 26; hPad: 8; customFg: Theme.activeGreen; accent: true; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(true) }
        UiBtn { label: Theme.t("qt.sel.session", "临时启用"); btnHeight: 26; hPad: 8; customFg: Theme.blueAccent; enabledBtn: !Backend.busy; onClicked: Backend.activateSelectedSession() }
        UiBtn { label: Theme.t("qt.sel.deactivate", "批量停用"); btnHeight: 26; hPad: 8; enabledBtn: !Backend.busy; onClicked: Backend.bulkSetSelectedActive(false) }

        UiBtn {
            id: bulkColBtn
            iconName: "folder-open"
            label: Theme.t("qt.sel.addCol", "+ 分组")
            btnHeight: 26; hPad: 8
            active: colPickerPopup.visible
            onClicked: {
                tagPickerPopup.close()
                if (colPickerPopup.visible) colPickerPopup.close()
                else colPickerPopup.open()
            }
        }

        UiBtn {
            id: bulkTagBtn
            iconName: "tag"
            label: Theme.t("qt.sel.addTag", "+ 标签")
            btnHeight: 26; hPad: 8
            active: tagPickerPopup.visible
            onClicked: {
                colPickerPopup.close()
                if (tagPickerPopup.visible) tagPickerPopup.close()
                else tagPickerPopup.open()
            }
        }

        UiBtn { iconName: "columns-2"; label: Theme.t("qt.card.addCompare", "加入对比"); btnHeight: 26; hPad: 8; onClicked: Backend.addSelectedToCompare() }
        UiBtn {
            iconName: "download"
            label: Theme.t("qt.sel.exportFiles", "导出文件"); btnHeight: 26; hPad: 8
            onClicked: { var dir = WinHelper.pickDirectory(bar.hostWindow, Theme.t("menu.exportFamiliesTitle", "导出 {count} 个字体家族 —— 选择一个文件夹", { count: Backend.selectionCount })); if (dir) Backend.exportFamiliesToDir(Backend.selectedFamilies, dir) }
        }
        UiBtn {
            iconName: "trash-2"
            label: Theme.t("menu.moveToTrash", "移到回收站"); btnHeight: 26; hPad: 8; danger: true; enabledBtn: !Backend.busy
            onClicked: bar.requestConfirm(Theme.t("trashConfirm.title", "将 {count} 个字族移到回收站？", { count: Backend.selectionCount }), Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。"), Theme.t("trashConfirm.confirm", "移到回收站"), function() { Backend.trashSelected() })
        }
        UiBtn {
            iconName: "x"; label: Theme.t("bulk.cancel", "取消"); btnHeight: 26; hPad: 7; ghost: true
            onClicked: Backend.clearSelection()
        }
    }

    // Upward Collection Picker Popup (pick existing or create new)
    Popup {
        id: colPickerPopup
        width: Theme.dp(220)
        height: Math.min(Theme.dp(260), colPickCol.implicitHeight + Theme.dp(12))
        padding: Theme.dp(6)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            var pt = bulkColBtn.mapToItem(bar, 0, 0)
            x = Math.max(0, Math.min(pt.x, bar.width - width))
            y = -height - Theme.dp(8)
            newColIn.text = ""
        }
        background: Rectangle {
            radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
        }
        contentItem: ColumnLayout {
            id: colPickCol; spacing: Theme.dp(5)
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(4)
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(26); radius: Theme.dp(5)
                    color: newColIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                    border.width: Theme.hairline(); border.color: newColIn.activeFocus ? Theme.focusBlue : Theme.border
                    TextInput {
                        id: newColIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); clip: true
                        onAccepted: {
                            var v = text.trim()
                            if (v) { Backend.addSelectedToCollection(v); colPickerPopup.close() }
                        }
                        Text { visible: !newColIn.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("side.collectionPlaceholder", "分组名称…"); color: Theme.textTertiary; font: newColIn.font }
                    }
                }
                UiBtn {
                    iconName: "plus"; btnHeight: 26; hPad: 0; iconSize: 12; primary: newColIn.text.trim().length > 0
                    enabledBtn: newColIn.text.trim().length > 0
                    onClicked: {
                        var v = newColIn.text.trim()
                        if (v) { Backend.addSelectedToCollection(v); colPickerPopup.close() }
                    }
                }
            }
            Rectangle { visible: Backend.collectionList.length > 0; Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.borderSubtle }
            Flickable {
                visible: Backend.collectionList.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(Theme.dp(190), colListInner.implicitHeight)
                clip: true; contentWidth: width; contentHeight: colListInner.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: UiScrollBar {}
                Column {
                    id: colListInner; width: parent.width; spacing: Theme.dp(1)
                    Repeater {
                        model: Backend.collectionList
                        delegate: Rectangle {
                            id: cItem; required property var modelData
                            width: colListInner.width; height: Theme.dp(26); radius: Theme.dp(5)
                            color: ciMa.containsMouse ? Theme.e2 : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); spacing: Theme.dp(6)
                                LucideIcon { name: "folder-open"; size: Theme.dp(12); color: Theme.textTertiary }
                                Text { text: cItem.modelData.name; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: String(cItem.modelData.count); color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
                            }
                            MouseArea {
                                id: ciMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { Backend.addSelectedToCollection(cItem.modelData.name); colPickerPopup.close() }
                            }
                        }
                    }
                }
            }
        }
    }

    // Upward Tag Picker Popup (pick existing or create new)
    Popup {
        id: tagPickerPopup
        width: Theme.dp(220)
        height: Math.min(Theme.dp(260), tagPickCol.implicitHeight + Theme.dp(12))
        padding: Theme.dp(6)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            var pt = bulkTagBtn.mapToItem(bar, 0, 0)
            x = Math.max(0, Math.min(pt.x, bar.width - width))
            y = -height - Theme.dp(8)
            newTagIn.text = ""
        }
        background: Rectangle {
            radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
            Rectangle { visible: Theme.dark; anchors.top: parent.top; anchors.topMargin: Theme.hairline(); anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: Theme.radius; anchors.rightMargin: Theme.radius; height: Theme.hairline(); color: Theme.edgeHighlightStrong }
            Rectangle { visible: !Theme.dark; z: -1; anchors.fill: parent; anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4); anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1); radius: Theme.radius; color: Theme.shadowDeep }
        }
        contentItem: ColumnLayout {
            id: tagPickCol; spacing: Theme.dp(5)
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.dp(4)
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: Theme.dp(26); radius: Theme.dp(5)
                    color: newTagIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                    border.width: Theme.hairline(); border.color: newTagIn.activeFocus ? Theme.focusBlue : Theme.border
                    TextInput {
                        id: newTagIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); clip: true
                        onAccepted: {
                            var v = text.trim()
                            if (v) { Backend.addTagToSelected(v); tagPickerPopup.close() }
                        }
                        Text { visible: !newTagIn.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("bulk.placeholder", "标签名称…"); color: Theme.textTertiary; font: newTagIn.font }
                    }
                }
                UiBtn {
                    iconName: "plus"; btnHeight: 26; hPad: 0; iconSize: 12; primary: newTagIn.text.trim().length > 0
                    enabledBtn: newTagIn.text.trim().length > 0
                    onClicked: {
                        var v = newTagIn.text.trim()
                        if (v) { Backend.addTagToSelected(v); tagPickerPopup.close() }
                    }
                }
            }
            Rectangle { visible: Backend.tagList.length > 0; Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.borderSubtle }
            Flickable {
                visible: Backend.tagList.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(Theme.dp(190), tagListInner.implicitHeight)
                clip: true; contentWidth: width; contentHeight: tagListInner.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: UiScrollBar {}
                Column {
                    id: tagListInner; width: parent.width; spacing: Theme.dp(1)
                    Repeater {
                        model: Backend.tagList
                        delegate: Rectangle {
                            id: tItem; required property var modelData
                            width: tagListInner.width; height: Theme.dp(26); radius: Theme.dp(5)
                            color: tiMa.containsMouse ? Theme.e2 : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(7); anchors.rightMargin: Theme.dp(7); spacing: Theme.dp(6)
                                Rectangle { implicitWidth: Theme.dp(7); implicitHeight: Theme.dp(7); radius: implicitWidth / 2; color: tItem.modelData.color ? Theme.tagColorHex(tItem.modelData.color) : Theme.textTertiary }
                                Text { text: tItem.modelData.name; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: String(tItem.modelData.count); color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
                            }
                            MouseArea {
                                id: tiMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { Backend.addTagToSelected(tItem.modelData.name); tagPickerPopup.close() }
                            }
                        }
                    }
                }
            }
        }
    }
}
