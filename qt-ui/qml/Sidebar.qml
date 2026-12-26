import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: Theme.sidebarBg

    property var hostWindow: null
    property bool browseOpen: true
    property bool moreBrowseOpen: false
    property bool snapOpen: true
    property bool colOpen: true
    property bool tagOpen: true
    property bool newColOpen: false
    property bool newSnapOpen: false
    property bool newTagGroupOpen: false
    property string colFilter: ""
    property string tagFilter: ""

    // External drag-and-drop state driven by Main.qml
    property bool dragActive: false
    property string dropTargetKind: "" // "" | "collection" | "tag" | "trash"
    property string dropTargetName: ""

    readonly property bool isSecondaryBrowseActive:
        Backend.navMode === "session" || Backend.navMode === "deactivated"
        || Backend.navMode === "system" || Backend.navMode === "variable"
    readonly property bool showMoreBrowse: moreBrowseOpen || isSecondaryBrowseActive
    readonly property bool hasInlineInput: newColOpen || newSnapOpen || newTagGroupOpen
    function cancelInlineInputs() { newColOpen = false; newSnapOpen = false; newTagGroupOpen = false }

    function hitTestDropTarget(gx, gy) {
        if (!root.visible || root.width < 20) return null
        var lp = root.mapFromItem(null, gx, gy)
        if (lp.x < 0 || lp.x > root.width || lp.y < 0 || lp.y > root.height) return null

        // 1. Check Trash drop target in footer
        if (trashNav && trashNav.visible) {
            var tp = trashNav.mapFromItem(null, gx, gy)
            if (tp.x >= 0 && tp.x <= trashNav.width && tp.y >= 0 && tp.y <= trashNav.height) {
                return { kind: "trash", name: "" }
            }
        }

        // 2. Check items inside the scrollable sidebar viewport
        var fp = sideFlick.mapFromItem(null, gx, gy)
        if (fp.x < 0 || fp.x > sideFlick.width || fp.y < 0 || fp.y > sideFlick.height) return null

        if (root.colOpen) {
            for (var i = 0; i < colRepeater.count; ++i) {
                var cItem = colRepeater.itemAt(i)
                if (!cItem || !cItem.visible || cItem.height <= 0) continue
                var cp = cItem.mapFromItem(null, gx, gy)
                if (cp.x >= 0 && cp.x <= cItem.width && cp.y >= 0 && cp.y <= cItem.height) {
                    return { kind: "collection", name: cItem.colName }
                }
            }
        }

        if (root.tagOpen) {
            for (var j = 0; j < tagRepeater.count; ++j) {
                var tItem = tagRepeater.itemAt(j)
                if (!tItem || !tItem.visible || tItem.height <= 0) continue
                var tgp = tItem.mapFromItem(null, gx, gy)
                if (tgp.x >= 0 && tgp.x <= tItem.width && tgp.y >= 0 && tgp.y <= tItem.height) {
                    return { kind: "tag", name: tItem.tagName }
                }
            }
        }

        return null
    }

    signal openSettings()
    signal openCompare()
    signal openDuplicates()
    signal openDocFonts()
    signal openShortcuts()
    signal contextMenuForSnapshot(string name, real gx, real gy)
    signal contextMenuForCollection(string name, real gx, real gy)
    signal contextMenuForTag(string name, string colorKey, string groupName, real gx, real gy)
    signal resizeStarted()
    signal resizeChanged(int widthDp)
    signal resizeCommitted(int widthDp)

    UiResizeHandle {
        targetPanel: root; hostWindow: root.hostWindow; leftEdge: false
        minDp: 184; maxDp: 420; defaultDp: 236; maxWinRatio: 0.42
        tipText: Theme.t("qt.side.resizeTip", "拖动调整左侧栏宽度（双击恢复默认）")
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
        Layout.fillWidth: true; Layout.leftMargin: Theme.dp(6); Layout.rightMargin: Theme.dp(2); Layout.topMargin: Theme.dp(topGap ? 14 : 4); Layout.bottomMargin: Theme.dp(2); spacing: Theme.dp(4)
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
        Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.radiusSm; color: Theme.surfaceRaised; border.width: Theme.hairline(); border.color: Theme.focusBlue
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
            LucideIcon { name: ab.iconName; size: Theme.dp(13); color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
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
        Layout.fillWidth: true; implicitHeight: Theme.dp(25); radius: Theme.radiusSm
        color: fbIn.activeFocus ? Theme.surfaceRaised : Theme.e1
        border.width: Theme.hairline(); border.color: fbIn.activeFocus ? Theme.focusBlue : Theme.border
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
        property bool compact: false
        property bool dropHot: false
        property bool dangerDrop: false
        property bool active: Backend.navMode === modeValue
        Layout.fillWidth: true; implicitHeight: Theme.dp(compact ? 26 : 29); radius: Theme.radiusSm
        color: dropHot ? (dangerDrop ? Theme.redBg : Theme.focusBlueSoft)
             : (active ? Theme.focusBlueSoft : (hoverArea.containsMouse ? Theme.e2 : "transparent"))
        border.width: dropHot ? Math.max(Theme.hairline() * 1.6, 1.2) : (active ? Theme.hairline() : 0)
        border.color: dropHot ? (dangerDrop ? Theme.expiryRed : Theme.focusBlue) : Theme.focusBlueBorder
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Rectangle { visible: ni.active && !ni.dropHot; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(14); radius: Theme.dp(1.5); color: Theme.focusBlue }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(ni.compact ? 14 : 10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
            LucideIcon {
                visible: ni.iconName.length > 0; name: ni.iconName; size: Theme.dp(ni.compact ? 13 : 14)
                color: ni.dropHot ? (ni.dangerDrop ? Theme.expiryRed : Theme.focusBlue)
                     : (ni.active ? Theme.focusBlue : Theme.textTertiary)
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: ni.label
                color: ni.dropHot ? (ni.dangerDrop ? Theme.expiryRed : Theme.focusBlue)
                     : (ni.active ? Theme.textPrimary : Theme.textSecondary)
                font.family: Theme.fontUi; font.pixelSize: Theme.fs(ni.compact ? 11 : 12)
                font.weight: (ni.active || ni.dropHot) ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
            }
            Text { visible: ni.badgeCount >= 0; text: ni.badgeCount.toString(); color: ni.active ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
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
                width: sideFlick.width - Theme.dp(18); x: Theme.dp(9); y: Theme.dp(6); spacing: Theme.dp(3)

                // Browse Section (top 4 core views always visible; 4 secondary state views neatly collapsible)
                SecHdr { title: Theme.t("side.browse", "浏览"); expanded: root.browseOpen; topGap: false; onToggle: root.browseOpen = !root.browseOpen }
                ColumnLayout {
                    visible: root.browseOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    NavItem { iconName: "library"; label: Theme.t("side.library", "字体库"); modeValue: "all"; badgeCount: Backend.totalFamilies }
                    NavItem { iconName: "star"; label: Theme.t("side.favorites", "收藏"); modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
                    NavItem { iconName: "power"; label: Theme.t("side.activated", "已启用"); modeValue: "active"; badgeCount: Backend.activeFamilies }
                    NavItem { iconName: "history"; label: Theme.t("side.lastImported", "最近导入"); modeValue: "lastImported"; badgeCount: Backend.lastImportedFamilies }

                    // Collapsible secondary state views
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: Theme.dp(24); radius: Theme.radiusSm
                        color: moreMa.containsMouse ? Theme.e2 : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(6)
                            LucideIcon { name: root.showMoreBrowse ? "chevron-down" : "chevron-right"; size: Theme.dp(11); color: Theme.textTertiary }
                            Text {
                                text: root.showMoreBrowse
                                    ? Theme.t("qt.side.lessViews", "收起状态视图")
                                    : Theme.t("qt.side.moreViews", "更多状态视图")
                                color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); Layout.fillWidth: true
                            }
                            Text {
                                visible: !root.showMoreBrowse
                                text: String(Backend.systemFamilies + Backend.variableFamilies)
                                color: Theme.textDisabled; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9)
                            }
                        }
                        MouseArea {
                            id: moreMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.moreBrowseOpen = !root.showMoreBrowse
                        }
                    }

                    ColumnLayout {
                        visible: root.showMoreBrowse; Layout.fillWidth: true; spacing: Theme.dp(1)
                        NavItem { compact: true; iconName: "clock"; label: Theme.t("side.activatedUntilClose", "启用至关闭"); modeValue: "session"; badgeCount: Backend.sessionFamilies }
                        NavItem { compact: true; iconName: "power-off"; label: Theme.t("side.deactivated", "已停用"); modeValue: "deactivated"; badgeCount: Backend.deactivatedFamilies }
                        NavItem { compact: true; iconName: "monitor"; label: Theme.t("side.system", "系统字体"); modeValue: "system"; badgeCount: Backend.systemFamilies }
                        NavItem { compact: true; iconName: "sliders"; label: Theme.t("qt.side.variable", "可变字体"); modeValue: "variable"; badgeCount: Backend.variableFamilies }
                    }
                }

                // Collections Section (promoted right below Browse for first-screen reach + drag-and-drop target)
                SecHdr {
                    title: Theme.t("side.collections", "分组") + " (" + Backend.collectionList.length + ")"; expanded: root.colOpen; onToggle: root.colOpen = !root.colOpen
                    UiBtn {
                        iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: Theme.t("side.newCollection", "新建分组")
                        onClicked: { root.colOpen = true; root.newColOpen = !root.newColOpen; if (root.newColOpen) colAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.colOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: colAddBox; visible: root.newColOpen; iconName: "folder-open"; placeholder: Theme.t("side.collectionPlaceholder", "分组名称…")
                        onSubmitted: function(v) { Backend.createCollection(v, Backend.selectedFamilies); root.newColOpen = false }
                        onCanceled: root.newColOpen = false
                    }
                    FilterBox { visible: Backend.collectionList.length > 5; placeholder: Theme.t("side.collectionSearch", "搜索分组…"); value: root.colFilter; onEdited: function(t) { root.colFilter = t } }
                    Repeater {
                        id: colRepeater
                        model: root.colOpen ? Backend.collectionList : []
                        delegate: Rectangle {
                            id: colRow
                            readonly property string colName: modelData.name || ""
                            property bool matches: !root.colFilter.trim() || colName.toLowerCase().indexOf(root.colFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("collection:" + colName)
                            property bool dropHot: root.dragActive && root.dropTargetKind === "collection" && root.dropTargetName === colName
                            visible: matches; Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(28) : 0; radius: Theme.radiusSm
                            color: dropHot ? Theme.focusBlueSoft : (active ? Theme.focusBlueSoft : (colMa.containsMouse ? Theme.e2 : "transparent"))
                            border.width: dropHot ? Math.max(Theme.hairline() * 1.6, 1.2) : (active ? Theme.hairline() : 0)
                            border.color: dropHot ? Theme.focusBlue : Theme.focusBlueBorder
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            Rectangle { visible: colRow.active && !colRow.dropHot; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(13); radius: Theme.dp(1.5); color: Theme.focusBlue }
                            MouseArea {
                                id: colMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForCollection(colRow.colName, gp.x, gp.y) }
                                    else Backend.navMode = "collection:" + colRow.colName
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(7)
                                LucideIcon { name: "folder-open"; size: Theme.dp(13); color: (colRow.active || colRow.dropHot) ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: colRow.colName; color: colRow.dropHot ? Theme.focusBlue : (colRow.active ? Theme.textPrimary : Theme.textSecondary); font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: (colRow.active || colRow.dropHot) ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                LucideIcon { visible: colRow.dropHot; name: "plus"; size: Theme.dp(11); color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
                                Text { visible: !colRow.dropHot; text: modelData.count.toString(); color: colRow.active ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }

                // Tags Section (drag-and-drop target)
                SecHdr {
                    title: Theme.t("side.tags", "标签") + " (" + Backend.tagList.length + ")"; expanded: root.tagOpen; onToggle: root.tagOpen = !root.tagOpen
                    UiBtn {
                        iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: Theme.t("tag.newGroup", "新建分组")
                        onClicked: { root.tagOpen = true; root.newTagGroupOpen = !root.newTagGroupOpen; if (root.newTagGroupOpen) tgAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.tagOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: tgAddBox; visible: root.newTagGroupOpen; iconName: "tag"; placeholder: Theme.t("tag.newGroupPlaceholder", "新分组名，回车建立")
                        onSubmitted: function(v) { Backend.createTagGroup(v, "blue"); root.newTagGroupOpen = false }
                        onCanceled: root.newTagGroupOpen = false
                    }
                    FilterBox { visible: Backend.tagList.length > 6; placeholder: Theme.t("tag.filterPlaceholder", "过滤标签…"); value: root.tagFilter; onEdited: function(t) { root.tagFilter = t } }
                    Repeater {
                        id: tagRepeater
                        model: root.tagOpen ? Backend.tagList : []
                        delegate: Rectangle {
                            id: tagRow
                            readonly property string tagName: modelData.name || ""
                            property bool matches: !root.tagFilter.trim() || tagName.toLowerCase().indexOf(root.tagFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("tag:" + tagName)
                            property bool dropHot: root.dragActive && root.dropTargetKind === "tag" && root.dropTargetName === tagName
                            visible: matches; Layout.fillWidth: true; implicitHeight: matches ? Theme.dp(27) : 0; radius: Theme.radiusSm
                            color: dropHot ? Theme.focusBlueSoft : (active ? Theme.focusBlueSoft : (tagMa.containsMouse ? Theme.e2 : "transparent"))
                            border.width: dropHot ? Math.max(Theme.hairline() * 1.6, 1.2) : (active ? Theme.hairline() : 0)
                            border.color: dropHot ? Theme.focusBlue : Theme.focusBlueBorder
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            Rectangle { visible: tagRow.active && !tagRow.dropHot; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(13); radius: Theme.dp(1.5); color: Theme.focusBlue }
                            MouseArea {
                                id: tagMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForTag(tagRow.tagName, modelData.color || "", modelData.group || "", gp.x, gp.y) }
                                    else Backend.navMode = tagRow.active ? "all" : ("tag:" + tagRow.tagName)
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(7)
                                Rectangle { implicitWidth: Theme.dp(7); implicitHeight: Theme.dp(7); radius: implicitWidth / 2; color: modelData.color ? Theme.tagColorHex(modelData.color) : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: tagRow.tagName; color: tagRow.dropHot ? Theme.focusBlue : (tagRow.active ? Theme.textPrimary : Theme.textSecondary); font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: (tagRow.active || tagRow.dropHot) ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                Text { visible: !!modelData.group && !tagRow.dropHot; text: modelData.group || ""; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); Layout.alignment: Qt.AlignVCenter }
                                LucideIcon { visible: tagRow.dropHot; name: "plus"; size: Theme.dp(11); color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
                                Text { visible: !tagRow.dropHot; text: modelData.count.toString(); color: tagRow.active ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }

                // Snapshots Section
                SecHdr {
                    title: Theme.t("side.snapshots", "快照") + " (" + Backend.snapshotList.length + "/5)"; expanded: root.snapOpen; onToggle: root.snapOpen = !root.snapOpen
                    UiBtn {
                        iconName: "file-up"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: Theme.t("side.importSnapshots", "导入快照")
                        onClicked: {
                            var src = WinHelper.pickOpenFile(root.hostWindow, Theme.t("side.importSnapshots", "导入快照"), "FontManager Snapshot (*.S-FontManager;*.json)", "*.S-FontManager;*.json")
                            if (src) Backend.importSnapshotFile(src, "none")
                        }
                    }
                    UiBtn {
                        visible: Backend.snapshotList.length < 5; iconName: "plus"; ghost: true; btnHeight: 22; hPad: 0; iconSize: 12; hintText: Theme.t("side.newSnapshot", "新建快照")
                        onClicked: { root.snapOpen = true; root.newSnapOpen = !root.newSnapOpen; if (root.newSnapOpen) snapAddBox.focusInput() }
                    }
                }
                ColumnLayout {
                    visible: root.snapOpen; Layout.fillWidth: true; spacing: Theme.dp(2)
                    InlineAddBox {
                        id: snapAddBox; visible: root.newSnapOpen; iconName: "camera"; placeholder: Theme.t("side.snapshotPlaceholder", "快照名称")
                        onSubmitted: function(v) { Backend.createSnapshot(v); root.newSnapOpen = false }
                        onCanceled: root.newSnapOpen = false
                    }
                    Repeater {
                        model: root.snapOpen ? Backend.snapshotList : []
                        delegate: Rectangle {
                            id: snapRow
                            property bool active: Backend.navMode === ("snapshot:" + modelData.name)
                            Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.radiusSm
                            color: active ? Theme.focusBlueSoft : (snapMa.containsMouse ? Theme.e2 : "transparent")
                            border.width: active ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            Rectangle { visible: snapRow.active; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2); width: Theme.dp(2.5); height: Theme.dp(13); radius: Theme.dp(1.5); color: Theme.focusBlue }
                            MouseArea {
                                id: snapMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuForSnapshot(modelData.name, gp.x, gp.y) }
                                    else Backend.navMode = "snapshot:" + modelData.name
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(6)
                                LucideIcon { name: "camera"; size: Theme.dp(13); color: snapRow.active ? Theme.focusBlue : Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                                Text { text: (index + 1).toString(); color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.name; color: snapRow.active ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: snapRow.active ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                                Text { text: modelData.count.toString(); color: snapRow.active ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); Layout.alignment: Qt.AlignVCenter }
                            }
                        }
                    }
                }
            }
        }

        // Elevated Bottom Tools & Secondary Navigation Footer
        Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.border }
        ColumnLayout {
            Layout.fillWidth: true; Layout.margins: Theme.dp(8); spacing: Theme.dp(3)

            // Calm utility rows for core design workflows (never compete with active nav highlight)
            Rectangle {
                Layout.fillWidth: true; implicitHeight: Theme.dp(29); radius: Theme.radiusSm
                color: docToolMa.containsMouse ? Theme.e2 : (Backend.psRunning ? Theme.e1 : "transparent")
                border.width: Backend.psRunning ? Theme.hairline() : 0
                border.color: Backend.psRunning ? Theme.greenBorder : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(8)
                    LucideIcon { name: "file-search"; size: Theme.dp(14); color: Backend.psRunning ? Theme.activeGreen : Theme.textTertiary }
                    Text { text: Theme.t("qt.side.docFontsLabel", "文档字体检测"); color: (Backend.psRunning || docToolMa.containsMouse) ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11.5); font.weight: Backend.psRunning ? Font.Medium : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true }
                    Rectangle {
                        visible: Backend.psRunning
                        implicitHeight: Theme.dp(16); implicitWidth: psTagTxt.implicitWidth + Theme.dp(8); radius: Theme.radiusXs
                        color: Theme.greenBg
                        Text { id: psTagTxt; anchors.centerIn: parent; text: "PS"; color: Theme.activeGreen; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); font.weight: Font.Bold }
                    }
                }
                MouseArea { id: docToolMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDocFonts() }
                ToolTip.visible: docToolMa.containsMouse; ToolTip.delay: 420; ToolTip.text: Theme.t("qt.side.docFontsTip", "设计文档字体检测与替换 (Ctrl+Shift+P)")
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: Theme.dp(28); radius: Theme.radiusSm
                color: dupToolMa.containsMouse ? Theme.e2 : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(8)
                    LucideIcon { name: "layers"; size: Theme.dp(13); color: Theme.textTertiary }
                    Text { text: Theme.t("qt.side.dupLabel", "重复字体清理"); color: dupToolMa.containsMouse ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11.5); elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { visible: Backend.duplicateGroupCount > 0; text: Backend.duplicateGroupCount.toString(); color: Theme.starAmber; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }
                }
                MouseArea { id: dupToolMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDuplicates() }
                ToolTip.visible: dupToolMa.containsMouse; ToolTip.delay: 420; ToolTip.text: Theme.t("qt.side.dupTip", "重复字体检测与清理 (Ctrl+Shift+D)")
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: Theme.hairline(); color: Theme.borderSubtle; Layout.topMargin: Theme.dp(2); Layout.bottomMargin: Theme.dp(2) }

            NavItem { iconName: "globe"; label: Theme.t("side.online", "在线"); modeValue: "online" }
            NavItem {
                id: trashNav
                iconName: "trash-2"; label: Theme.t("side.trash", "回收站"); modeValue: "trash"; badgeCount: Backend.trashCount
                dropHot: root.dragActive && root.dropTargetKind === "trash"
                dangerDrop: true
            }
            NavItem { iconName: "info"; label: Theme.t("side.about", "关于"); modeValue: "about" }

            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: Theme.dp(3); spacing: Theme.dp(5)
                UiBtn {
                    Layout.fillWidth: true; btnHeight: 26; hPad: 6; iconSize: 13; fontSize: 10
                    iconName: "keyboard"; label: Theme.t("shortcuts.title", "快捷键")
                    hintText: Theme.t("qt.side.scTip", "快捷键说明 (F1)")
                    onClicked: root.openShortcuts()
                }
                UiBtn {
                    Layout.fillWidth: true; btnHeight: 26; hPad: 6; iconSize: 13; fontSize: 10
                    iconName: "settings"; label: Theme.t("settings.title", "设置")
                    hintText: Theme.t("qt.tb.settings", "设置 (Ctrl+,)")
                    onClicked: root.openSettings()
                }
            }
        }
    }
}
