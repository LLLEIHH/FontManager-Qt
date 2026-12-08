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

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Theme.hairline()
        color: sideResizeMa.containsMouse || sideResizeMa.pressed ? Theme.blueAccent : Theme.border
        z: 19
    }

    // Right-edge drag handle to resize Sidebar width (double-click resets to 236dp)
    Item {
        id: sideResizeHandle
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Theme.dp(8)
        z: 20

        Rectangle {
            anchors.fill: parent
            opacity: sideResizeMa.pressed ? 0.24 : (sideResizeMa.containsMouse ? 0.14 : 0.0)
            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: Theme.blueAccent }
            }
        }

        LucideIcon {
            anchors.centerIn: parent
            name: "grip-vertical"
            size: Theme.dp(12)
            strokeWidth: 1.5
            color: sideResizeMa.pressed ? Theme.textPrimary : Theme.textTertiary
            opacity: sideResizeMa.containsMouse || sideResizeMa.pressed ? 0.95 : 0.0
            Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
        }

        MouseArea {
            id: sideResizeMa
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeHorCursor

            property real startSceneX: 0
            property real startWidthDp: 236
            property int lastWidthDp: 236

            onPressed: function(mouse) {
                startSceneX = mapToItem(null, mouse.x, 0).x
                startWidthDp = root.width / Math.max(0.5, Theme.uiScale)
                lastWidthDp = Math.round(startWidthDp)
                root.resizeStarted()
            }

            onPositionChanged: function(mouse) {
                if (!pressed) return
                var curSceneX = mapToItem(null, mouse.x, 0).x
                var deltaPx = curSceneX - startSceneX
                var maxDp = root.hostWindow
                    ? Math.min(420, Math.round((root.hostWindow.width * 0.42) / Math.max(0.5, Theme.uiScale)))
                    : 420
                var nextDp = Math.max(176, Math.min(maxDp, Math.round(startWidthDp + deltaPx / Math.max(0.5, Theme.uiScale))))
                if (nextDp !== lastWidthDp) {
                    lastWidthDp = nextDp
                    root.resizeChanged(nextDp)
                }
            }

            onReleased: root.resizeCommitted(lastWidthDp)
            onCanceled: root.resizeCommitted(lastWidthDp)

            onDoubleClicked: {
                lastWidthDp = 236
                root.resizeCommitted(236)
            }
        }

        ToolTip.visible: sideResizeMa.containsMouse && !sideResizeMa.pressed
        ToolTip.delay: 500
        ToolTip.text: "拖动调整左侧栏宽度（双击恢复默认）"
    }

    // Small section header icon-only button (+, import) matching original Sidebar
    component SectionIconBtn: Rectangle {
        property string iconName: ""
        property string tip: ""
        signal clicked()

        implicitWidth: Theme.dp(22)
        implicitHeight: Theme.dp(22)
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.dp(4)
        color: siMa.containsMouse ? Theme.e2 : "transparent"

        LucideIcon {
            anchors.centerIn: parent
            name: parent.iconName
            size: Theme.dp(12)
            color: siMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
        }
        MouseArea {
            id: siMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
        ToolTip.visible: siMa.containsMouse && tip.length > 0
        ToolTip.delay: 450
        ToolTip.text: tip
    }

    component NavItem: Rectangle {
        property string label: ""
        property string iconName: ""
        property string modeValue: ""
        property int badgeCount: -1
        property bool active: Backend.navMode === modeValue

        Layout.fillWidth: true
        implicitHeight: Theme.dp(30)
        radius: Theme.radiusSm
        color: active ? Theme.e3 : (hoverArea.containsMouse ? Theme.e2 : "transparent")
        border.width: active ? Theme.hairline() : 0
        border.color: Theme.borderHover

        Behavior on color { ColorAnimation { duration: Theme.animMs(100) } }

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
            spacing: Theme.dp(8)

            LucideIcon {
                visible: iconName.length > 0
                name: iconName
                size: Theme.dp(14)
                color: active ? Theme.textPrimary : Theme.textTertiary
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: label
                color: active ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: active ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                visible: badgeCount >= 0
                text: badgeCount.toString()
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
                Layout.alignment: Qt.AlignVCenter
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Scrollable top navigation sections
        Flickable {
            id: sideFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: sideCol.implicitHeight + Theme.dp(12)
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                id: sideVScroll
                policy: ScrollBar.AsNeeded
                hoverEnabled: true
                padding: 0
                width: Theme.dp(4)
                anchors.rightMargin: Theme.dp(3)
                background: Item {}
                contentItem: Rectangle {
                    implicitWidth: Theme.dp(4)
                    radius: Theme.dp(2)
                    color: sideVScroll.pressed ? Theme.textTertiary : Theme.borderHover
                    opacity: sideVScroll.size < 0.999 ? (sideVScroll.hovered || sideVScroll.pressed ? 0.95 : 0.6) : 0.0
                    Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
                }
            }

            ColumnLayout {
                id: sideCol
                width: sideFlick.width - Theme.dp(18)
                x: Theme.dp(9)
                y: Theme.dp(8)
                spacing: Theme.dp(3)

                // Brand header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Theme.dp(6)
                    Layout.leftMargin: Theme.dp(6)
                    spacing: Theme.dp(8)

                    Rectangle {
                        implicitWidth: Theme.dp(24)
                        implicitHeight: Theme.dp(24)
                        Layout.alignment: Qt.AlignVCenter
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
                        Layout.alignment: Qt.AlignVCenter
                        Text {
                            text: "FontManager"
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "v" + Backend.version
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                        }
                    }
                }

                // ── Browse Section (Matches Original 8 Views with exact Lucide icons) ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(2)
                    Layout.topMargin: Theme.dp(2)
                    spacing: Theme.dp(4)

                    LucideIcon {
                        name: root.browseOpen ? "chevron-down" : "chevron-right"
                        size: Theme.dp(11)
                        color: Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "浏览"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.browseOpen = !root.browseOpen
                        }
                    }
                }

                ColumnLayout {
                    visible: root.browseOpen
                    Layout.fillWidth: true
                    spacing: Theme.dp(2)

                    NavItem { iconName: "library"; label: "字体库"; modeValue: "all"; badgeCount: Backend.totalFamilies }
                    NavItem { iconName: "star"; label: "已收藏"; modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
                    NavItem { iconName: "history"; label: "最近导入"; modeValue: "lastImported"; badgeCount: Backend.lastImportedFamilies }
                    NavItem { iconName: "power"; label: "已启用"; modeValue: "active"; badgeCount: Backend.activeFamilies }
                    NavItem { iconName: "clock"; label: "启用至关闭"; modeValue: "session"; badgeCount: Backend.sessionFamilies }
                    NavItem { iconName: "power-off"; label: "已停用"; modeValue: "deactivated"; badgeCount: Backend.deactivatedFamilies }
                    NavItem { iconName: "monitor"; label: "系统字体"; modeValue: "system"; badgeCount: Backend.systemFamilies }
                    NavItem { iconName: "sliders"; label: "可变字体"; modeValue: "variable"; badgeCount: Backend.variableFamilies }
                }

                // ── Snapshots Section (icon-only FileUp & Plus) ──────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(2)
                    Layout.topMargin: Theme.dp(10)
                    spacing: Theme.dp(4)

                    LucideIcon {
                        name: root.snapOpen ? "chevron-down" : "chevron-right"
                        size: Theme.dp(11)
                        color: Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "快照 (" + Backend.snapshotList.length + "/5)"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.snapOpen = !root.snapOpen
                        }
                    }
                    SectionIconBtn {
                        iconName: "file-up"
                        tip: "导入快照 (.S-FontManager)"
                        onClicked: {
                            var src = WinHelper.pickOpenFile(
                                root.hostWindow,
                                "导入快照 (.S-FontManager)",
                                "FontManager Snapshot (*.S-FontManager;*.json)",
                                "*.S-FontManager;*.json")
                            if (src) Backend.importSnapshotFile(src, "none")
                        }
                    }
                    SectionIconBtn {
                        visible: Backend.snapshotList.length < 5
                        iconName: "plus"
                        tip: "新建快照"
                        onClicked: {
                            root.snapOpen = true
                            root.newSnapOpen = !root.newSnapOpen
                            if (root.newSnapOpen) snapInput.forceActiveFocus()
                        }
                    }
                }

                ColumnLayout {
                    visible: root.snapOpen
                    Layout.fillWidth: true
                    spacing: Theme.dp(2)

                    Rectangle {
                        visible: root.newSnapOpen
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(28)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.accent
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon { name: "camera"; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                            TextInput {
                                id: snapInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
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
                                Keys.onEscapePressed: root.newSnapOpen = false
                                Text {
                                    visible: !parent.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "快照名回车保存..."
                                    color: Theme.textTertiary
                                    font: parent.font
                                }
                            }
                        }
                    }

                    Repeater {
                        model: Backend.snapshotList
                        delegate: Rectangle {
                            property bool active: Backend.navMode === ("snapshot:" + modelData.name)
                            Layout.fillWidth: true
                            implicitHeight: Theme.dp(28)
                            radius: Theme.radiusSm
                            color: active ? Theme.e3 : (snapMa.containsMouse ? Theme.e2 : "transparent")

                            MouseArea {
                                id: snapMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) {
                                        var gp = mapToItem(null, m.x, m.y)
                                        root.contextMenuForSnapshot(modelData.name, gp.x, gp.y)
                                    } else {
                                        Backend.navMode = "snapshot:" + modelData.name
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(10)
                                anchors.rightMargin: Theme.dp(10)
                                spacing: Theme.dp(6)

                                LucideIcon {
                                    name: "camera"
                                    size: Theme.dp(13)
                                    color: active ? Theme.textPrimary : Theme.textTertiary
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: (index + 1).toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(9)
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: modelData.name
                                    color: active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: modelData.count.toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                        }
                    }
                }

                // ── Collections Section (icon-only Plus) ─────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(2)
                    Layout.topMargin: Theme.dp(10)
                    spacing: Theme.dp(4)

                    LucideIcon {
                        name: root.colOpen ? "chevron-down" : "chevron-right"
                        size: Theme.dp(11)
                        color: Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "分组 (" + Backend.collectionList.length + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.colOpen = !root.colOpen
                        }
                    }
                    SectionIconBtn {
                        iconName: "plus"
                        tip: "新建分组"
                        onClicked: {
                            root.colOpen = true
                            root.newColOpen = !root.newColOpen
                            if (root.newColOpen) colInput.forceActiveFocus()
                        }
                    }
                }

                ColumnLayout {
                    visible: root.colOpen
                    Layout.fillWidth: true
                    spacing: Theme.dp(2)

                    Rectangle {
                        visible: root.newColOpen
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(28)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.accent
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon { name: "folder-open"; size: Theme.dp(13); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                            TextInput {
                                id: colInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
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
                                Keys.onEscapePressed: root.newColOpen = false
                                Text {
                                    visible: !parent.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "输入分组名回车..."
                                    color: Theme.textTertiary
                                    font: parent.font
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: Backend.collectionList.length > 5
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(25)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            text: root.colFilter
                            onTextChanged: root.colFilter = text
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "过滤分组..."
                                color: Theme.textTertiary
                                font: parent.font
                            }
                        }
                    }

                    Repeater {
                        model: Backend.collectionList
                        delegate: Rectangle {
                            property bool matches: !root.colFilter.trim() || modelData.name.toLowerCase().indexOf(root.colFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("collection:" + modelData.name)
                            visible: matches
                            Layout.fillWidth: true
                            implicitHeight: matches ? Theme.dp(28) : 0
                            radius: Theme.radiusSm
                            color: active ? Theme.e3 : (colMa.containsMouse ? Theme.e2 : "transparent")

                            MouseArea {
                                id: colMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) {
                                        var gp = mapToItem(null, m.x, m.y)
                                        root.contextMenuForCollection(modelData.name, gp.x, gp.y)
                                    } else {
                                        Backend.navMode = "collection:" + modelData.name
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(10)
                                anchors.rightMargin: Theme.dp(10)
                                spacing: Theme.dp(7)

                                LucideIcon {
                                    name: "folder-open"
                                    size: Theme.dp(13)
                                    color: active ? Theme.textPrimary : Theme.textTertiary
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: modelData.name
                                    color: active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: modelData.count.toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                        }
                    }
                }

                // ── Tags Section (10-color dots, groups & icon-only Plus) ────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(2)
                    Layout.topMargin: Theme.dp(10)
                    spacing: Theme.dp(4)

                    LucideIcon {
                        name: root.tagOpen ? "chevron-down" : "chevron-right"
                        size: Theme.dp(11)
                        color: Theme.textTertiary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "标签 (" + Backend.tagList.length + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.tagOpen = !root.tagOpen
                        }
                    }
                    SectionIconBtn {
                        iconName: "plus"
                        tip: "新建标签组"
                        onClicked: {
                            root.tagOpen = true
                            root.newTagGroupOpen = !root.newTagGroupOpen
                            if (root.newTagGroupOpen) tgInput.forceActiveFocus()
                        }
                    }
                }

                ColumnLayout {
                    visible: root.tagOpen
                    Layout.fillWidth: true
                    spacing: Theme.dp(2)

                    Rectangle {
                        visible: root.newTagGroupOpen
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(28)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.accent
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon { name: "tag"; size: Theme.dp(12); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                            TextInput {
                                id: tgInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                onAccepted: {
                                    if (text.trim()) {
                                        Backend.createTagGroup(text.trim(), "blue")
                                        text = ""
                                        root.newTagGroupOpen = false
                                    }
                                }
                                Keys.onEscapePressed: root.newTagGroupOpen = false
                                Text {
                                    visible: !parent.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "标签分组名回车..."
                                    color: Theme.textTertiary
                                    font: parent.font
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: Backend.tagList.length > 6
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(25)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            text: root.tagFilter
                            onTextChanged: root.tagFilter = text
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "过滤标签（右键改色）..."
                                color: Theme.textTertiary
                                font: parent.font
                            }
                        }
                    }

                    Repeater {
                        model: Backend.tagList
                        delegate: Rectangle {
                            property bool matches: !root.tagFilter.trim() || modelData.name.toLowerCase().indexOf(root.tagFilter.trim().toLowerCase()) >= 0
                            property bool active: Backend.navMode === ("tag:" + modelData.name)
                            visible: matches
                            Layout.fillWidth: true
                            implicitHeight: matches ? Theme.dp(27) : 0
                            radius: Theme.radiusSm
                            color: active ? Theme.e3 : (tagMa.containsMouse ? Theme.e2 : "transparent")

                            MouseArea {
                                id: tagMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    if (m.button === Qt.RightButton) {
                                        var gp = mapToItem(null, m.x, m.y)
                                        root.contextMenuForTag(modelData.name, modelData.color || "", modelData.group || "", gp.x, gp.y)
                                    } else {
                                        Backend.navMode = active ? "all" : ("tag:" + modelData.name)
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.dp(10)
                                anchors.rightMargin: Theme.dp(10)
                                spacing: Theme.dp(7)

                                Rectangle {
                                    implicitWidth: Theme.dp(7)
                                    implicitHeight: Theme.dp(7)
                                    radius: implicitWidth / 2
                                    color: modelData.color ? Theme.tagColorHex(modelData.color) : Theme.textTertiary
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text: modelData.name
                                    color: active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    visible: !!(modelData.group)
                                    text: modelData.group || ""
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(9)
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text: modelData.count.toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                        }
                    }
                }
            }
        }

        // Fixed Bottom Navigation Footer
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Theme.hairline()
            color: Theme.border
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Theme.dp(8)
            spacing: Theme.dp(2)

            NavItem { iconName: "globe"; label: "在线字体"; modeValue: "online" }
            NavItem { iconName: "trash-2"; label: "回收站"; modeValue: "trash"; badgeCount: Backend.trashCount }
            NavItem { iconName: "info"; label: "关于"; modeValue: "about" }

            // Compact bottom utility row (icon-only with tooltips to stay airy)
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.dp(4)
                spacing: Theme.dp(4)

                Repeater {
                    model: ListModel {
                        ListElement { act: "duplicates"; ico: "layers"; tip: "重复字体检测与清理 (Ctrl+Shift+D)" }
                        ListElement { act: "shortcuts"; ico: "keyboard"; tip: "快捷键说明 (F1)" }
                        ListElement { act: "settings"; ico: "settings"; tip: "偏好设置 (Ctrl+,)" }
                    }
                    delegate: Rectangle {
                        required property string act
                        required property string ico
                        required property string tip
                        Layout.fillWidth: true
                        implicitHeight: Theme.dp(28)
                        radius: Theme.radiusSm
                        color: footMa.containsMouse ? Theme.e2 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: footMa.containsMouse ? Theme.borderHover : Theme.border

                        LucideIcon {
                            anchors.centerIn: parent
                            name: ico
                            size: Theme.dp(14)
                            color: footMa.containsMouse ? Theme.textPrimary : Theme.textSecondary
                        }
                        MouseArea {
                            id: footMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (act === "duplicates") root.openDuplicates()
                                else if (act === "shortcuts") root.openShortcuts()
                                else root.openSettings()
                            }
                        }
                        ToolTip.visible: footMa.containsMouse
                        ToolTip.delay: 450
                        ToolTip.text: tip
                    }
                }
            }
        }
    }
}
