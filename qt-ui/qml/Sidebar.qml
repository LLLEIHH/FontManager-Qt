import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: Theme.sidebarBg

    property var hostWindow: null
    property bool browseOpen: true
    property bool snapOpen: true
    property bool colOpen: true
    property bool tagOpen: true
    property bool newColOpen: false
    property bool newSnapOpen: false
    property bool newTagGroupOpen: false
    property string colFilter: ""
    property string tagFilter: ""

    signal openSettings()
    signal openCompare()
    signal openDuplicates()
    signal openShortcuts()
    signal contextMenuForSnapshot(string name, real gx, real gy)
    signal contextMenuForCollection(string name, real gx, real gy)
    signal contextMenuForTag(string name, string colorKey, string groupName, real gx, real gy)
    signal resizeStarted()
    signal resizeChanged(int widthDp)
    signal resizeCommitted(int widthDp)

    UiResizeHandle {
        targetPanel: root; hostWindow: root.hostWindow; leftEdge: false
        minDp: 176; maxDp: 420; defaultDp: 236; maxWinRatio: 0.42
        tipText: "拖动调整左侧栏宽度（双击恢复默认）"
        onResizeStarted: root.resizeStarted()
        onResizeChanged: function(w) { root.resizeChanged(w) }
        onResizeCommitted: function(w) { root.resizeCommitted(w) }
    }

    component SecHdr: RowLayout {
        id: sh
        property string title: ""
        property bool expanded: true
        property bool topGap: true
        signal toggle()
        Layout.fillWidth: true; Layout.leftMargin: Theme.dp(6); Layout.rightMargin: Theme.dp(2); Layout.topMargin: Theme.dp(topGap ? 10 : 2); spacing: Theme.dp(4)
        LucideIcon { name: sh.expanded ? "chevron-down" : "chevron-right"; size: Theme.dp(11); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
        Text {
            text: sh.title; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold
            Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sh.toggle() }
        }
    }

    component InlineAddBox: Rectangle {
        id: ab
        property string iconName: "plus"
        property string placeholder: ""
        signal submitted(string value)
        signal canceled()
        function focusInput() { abIn.forceActiveFocus() }
        Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.accent
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
            LucideIcon { name: ab.iconName; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
            TextInput {
                id: abIn; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                onAccepted: { var v = text.trim(); if (v) { ab.submitted(v); text = "" } }
                Keys.onEscapePressed: ab.canceled()
                Text { visible: !abIn.text; anchors.verticalCenter: parent.verticalCenter; text: ab.placeholder; color: Theme.textTertiary; font: abIn.font }
            }
        }
    }

    component FilterBox: Rectangle {
        id: fb
        property string placeholder: ""
        property string value: ""
        signal edited(string text)
        Layout.fillWidth: true; implicitHeight: Theme.dp(25); radius: Theme.radiusSm; color: Theme.e1; border.width: Theme.hairline(); border.color: Theme.border
        TextInput {
            id: fbIn; anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); verticalAlignment: TextInput.AlignVCenter
            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); text: fb.value
            onTextChanged: fb.edited(text)
            Text { visible: !fbIn.text; anchors.verticalCenter: parent.verticalCenter; text: fb.placeholder; color: Theme.textTertiary; font: fbIn.font }
        }
    }

    component NavItem: Rectangle {
        id: ni
        property string label: ""
        property string iconName: ""
        property string modeValue: ""
        property int badgeCount: -1
        property bool active: Backend.navMode === modeValue
        Layout.fillWidth: true; implicitHeight: Theme.dp(30); radius: Theme.radiusSm
        color: active ? Theme.e3 : (hoverArea.containsMouse ? Theme.e2 : "transparent")
        border.width: active ? Theme.hairline() : 0; border.color: Theme.borderHover
        Behavior on color { ColorAnimation { duration: Theme.animMs(100) } }
        Rectangle { visible: ni.active; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(3); height: Theme.dp(14); radius: Theme.dp(2); color: Theme.accent }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
            LucideIcon { visible: ni.iconName.length > 0; name: ni.iconName; size: Theme.dp(14); color: ni.active ? Theme.textPrimary : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
            Text { text: ni.label; color: ni.active ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: ni.active ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
            Text { visible: ni.badgeCount >= 0; text: ni.badgeCount.toString(); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
        }
        MouseArea { id: hoverArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.navMode = ni.modeValue }
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 0

        Flickable {
            id: sideFlick
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; boundsBehavior: Flickable.StopAtBounds
            contentWidth: width; contentHeight: sideCol.implicitHeight + Theme.dp(12)
            ScrollBar.vertical: UiScrollBar {}

            ColumnLayout {
                id: sideCol
                width: sideFlick.width - Theme.dp(18); x: Theme.dp(9); y: Theme.dp(8); spacing: Theme.dp(3)

                // Brand header
                RowLayout {
                    Layout.fillWidth: true; Layout.bottomMargin: Theme.dp(6); Layout.leftMargin: Theme.dp(6); spacing: Theme.dp(8)
                    Rectangle {
                        implicitWidth: Theme.dp(24); implicitHeight: Theme.dp(24); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(6); color: Theme.e3; border.width: Theme.hairline(); border.color: Theme.borderHover
                        Text { anchors.centerIn: parent; text: "F"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.Bold }
                    }
                    ColumnLayout {
                        spacing: 0; Layout.alignment: Qt.AlignVCenter
                        Text { text: "FontManager"; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold }
                        Text { text: "v" + Backend.version; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                    }
                }

                // Browse Section
                SecHdr { title: "浏览"; expanded: root.browseOpen; topGap: false; onToggle: root.browseOpen = !root.browseOpen }
                ColumnLayout {
                    visible: root.browseOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    NavItem { iconName: "library"; label: "字体库"; modeValue: "all"; badgeCount: Backend.totalFamilies }
                    NavItem { iconName: "star"; label: "已收藏"; modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
                    NavItem { iconName: "history"; label: "最近导入"; modeValue: "lastImported"; badgeCount: Backend.lastImportedFamilies }
                    NavItem { iconName: "power"; label: "已启用"; modeValue: "active"; badgeCount: Backend.activeFamilies }
                    NavItem { iconName: "clock"; label: "启用至关闭"; modeValue: "session"; badgeCount: Backend.sessionFamilies }
                    NavItem { iconName: "power-off"; label: "已停用"; modeValue: "deactivated"; badgeCount: Backend.deactivatedFamilies }
                    NavItem { iconName: "monitor"; label: "系统字体"; modeValue: "system"; badgeCount: Backend.systemFamilies }
                    NavItem { iconName: "sliders"; label: "可变字体"; modeValue: "variable"; badgeCount: Backend.variableFamilies }
                }

                // Snapshots Section
                SecHdr {
                    title: "快照 (" + Backend.snapshotList.length + "/5)"; expanded: root.snapOpen; onToggle: root.snapOpen = !root.snapOpen
                    UiBtn {
                        iconName: "file-up"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: "导入快照 (.S-FontManager)"
                        onClicked: {
                            var src = WinHelper.pickOpenFile(root.hostWindow, "导入快照 (.S-FontManager)", "FontManager Snapshot (*.S-FontManager;*.json)", "*.S-FontManager;*.json")
                            if (src) Backend.importSnapshotFile(src, "none")
                        }
                    }
                    UiBtn {
                        visible: Backend.snapshotList.length < 5; iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: "新建快照"
                        onClicked: { root.snapOpen = true; root.newSnapOpen = !root.newSnapOpen; if (root.newSnapOpen) snapAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.snapOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: snapAddBox; visible: root.newSnapOpen; iconName: "camera"; placeholder: "快照名回车保存..."
                        onSubmitted: function(v) { Backend.createSnapshot(v); root.newSnapOpen = false }
                        onCanceled: root.newSnapOpen = false
                    }
                    Repeater {
                        model: Backend.snapshotList
                        delegate: Rectangle {
                            id: snapRow
                            property bool active: Backend.navMode === ("snapshot:" + modelData.name)
                            Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.radiusSm
                            color: active ? Theme.e3 : (snapMa.containsMouse ? Theme.e2 : "transparent")
                            MouseArea {
                                id: snapMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForSnapshot(modelData.name, gp.x, gp.y) }
                                    else Backend.navMode = "snapshot:" + modelData.name
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(6)
                                LucideIcon { name: "camera"; size: Theme.dp(13); color: snapRow.active ? Theme.textPrimary : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: (index + 1).toString(); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.name; color: snapRow.active ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.count.toString(); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }

                // Collections Section
                SecHdr {
                    title: "分组 (" + Backend.collectionList.length + ")"; expanded: root.colOpen; onToggle: root.colOpen = !root.colOpen
                    UiBtn {
                        iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: "新建分组"
                        onClicked: { root.colOpen = true; root.newColOpen = !root.newColOpen; if (root.newColOpen) colAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.colOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: colAddBox; visible: root.newColOpen; iconName: "folder-open"; placeholder: "输入分组名回车..."
                        onSubmitted: function(v) { Backend.createCollection(v, Backend.selectedFamilies); root.newColOpen = false }
                        onCanceled: root.newColOpen = false
                    }
                    FilterBox { visible: Backend.collectionList.length > 5; placeholder: "过滤分组..."; value: root.colFilter; onEdited: function(t) { root.colFilter = t } }
                    Repeater {
                        model: Backend.collectionList
                        delegate: Rectangle {
                            id: colRow
                            property bool matches: !root.colFilter.trim() || modelData.name.toLowerCase().indexOf(root.colFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("collection:" + modelData.name)
                            visible: matches; Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(28) : 0; radius: Theme.radiusSm
                            color: active ? Theme.e3 : (colMa.containsMouse ? Theme.e2 : "transparent")
                            MouseArea {
                                id: colMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForCollection(modelData.name, gp.x, gp.y) }
                                    else Backend.navMode = "collection:" + modelData.name
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(7)
                                LucideIcon { name: "folder-open"; size: Theme.dp(13); color: colRow.active ? Theme.textPrimary : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.name; color: colRow.active ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.count.toString(); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }

                // Tags Section
                SecHdr {
                    title: "标签 (" + Backend.tagList.length + ")"; expanded: root.tagOpen; onToggle: root.tagOpen = !root.tagOpen
                    UiBtn {
                        iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: "新建标签组"
                        onClicked: { root.tagOpen = true; root.newTagGroupOpen = !root.newTagGroupOpen; if (root.newTagGroupOpen) tgAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.tagOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: tgAddBox; visible: root.newTagGroupOpen; iconName: "tag"; placeholder: "标签分组名回车..."
                        onSubmitted: function(v) { Backend.createTagGroup(v, "blue"); root.newTagGroupOpen = false }
                        onCanceled: root.newTagGroupOpen = false
                    }
                    FilterBox { visible: Backend.tagList.length > 6; placeholder: "过滤标签（右键改色）..."; value: root.tagFilter; onEdited: function(t) { root.tagFilter = t } }
                    Repeater {
                        model: Backend.tagList
                        delegate: Rectangle {
                            id: tagRow
                            property bool matches: !root.tagFilter.trim() || modelData.name.toLowerCase().indexOf(root.tagFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("tag:" + modelData.name)
                            visible: matches; Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(27) : 0; radius: Theme.radiusSm
                            color: active ? Theme.e3 : (tagMa.containsMouse ? Theme.e2 : "transparent")
                            MouseArea {
                                id: tagMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForTag(modelData.name, modelData.color || "", modelData.group || "", gp.x, gp.y) }
                                    else Backend.navMode = tagRow.active ? "all" : ("tag:" + modelData.name)
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(7)
                                Rectangle { implicitWidth: Theme.dp(7); implicitHeight: Theme.dp(7); radius: implicitWidth / 2; color: modelData.color ? Theme.tagColorHex(modelData.color) : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.name; color: tagRow.active ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                Text { visible: !!modelData.group; text: modelData.group || ""; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.count.toString(); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }
            }
        }

        // Fixed Bottom Navigation Footer
        Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }
        ColumnLayout {
            Layout.fillWidth: true; Layout.margins: Theme.dp(8); spacing: Theme.dp(2)
            NavItem { iconName: "globe"; label: "在线字体"; modeValue: "online" }
            NavItem { iconName: "trash-2"; label: "回收站"; modeValue: "trash"; badgeCount: Backend.trashCount }
            NavItem { iconName: "info"; label: "关于"; modeValue: "about" }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: Theme.dp(4); spacing: Theme.dp(4)
                Repeater {
                    model: [
                        { act: "duplicates", ico: "layers", tip: "重复字体检测与清理 (Ctrl+Shift+D)" },
                        { act: "shortcuts", ico: "keyboard", tip: "快捷键说明 (F1)" },
                        { act: "settings", ico: "settings", tip: "偏好设置 (Ctrl+,)" }
                    ]
                    delegate: UiBtn {
                        required property var modelData
                        Layout.fillWidth: true; btnHeight: 28; hPad: 0; iconSize: 14
                        iconName: modelData.ico; hintText: modelData.tip
                        onClicked: {
                            if (modelData.act === "duplicates") root.openDuplicates()
                            else if (modelData.act === "shortcuts") root.openShortcuts()
                            else root.openSettings()
                        }
                    }
                }
            }
        }
    }
}
