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

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Theme.hairline()
        color: Theme.border
    }

    component NavItem: Rectangle {
        property string label: ""
        property string iconGlyph: ""
        property string modeValue: ""
        property int badgeCount: -1
        property color accentDot: "transparent"
        property bool active: Backend.navMode === modeValue

        Layout.fillWidth: true
        height: Theme.dp(29)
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
            height: Theme.dp(13)
            radius: Theme.dp(2)
            color: Theme.accent
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.dp(10)
            anchors.rightMargin: Theme.dp(10)
            spacing: Theme.dp(6)

            Rectangle {
                visible: accentDot !== Qt.rgba(0, 0, 0, 0) && accentDot.a > 0
                width: Theme.dp(7)
                height: Theme.dp(7)
                radius: width / 2
                color: accentDot
            }

            Text {
                visible: iconGlyph.length > 0
                text: iconGlyph
                color: active ? Theme.textPrimary : Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                Layout.preferredWidth: Theme.dp(14)
                horizontalAlignment: Text.AlignHCenter
            }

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
                font.family: Theme.fontUi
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Scrollable top navigation sections
        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: Theme.dp(5)
                contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
            }

            ColumnLayout {
                width: root.width - Theme.dp(18)
                x: Theme.dp(9)
                spacing: Theme.dp(3)

                Item { height: Theme.dp(6) }

                // Brand header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Theme.dp(6)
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
                            text: "v" + Backend.version + " · FreeType"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(9)
                        }
                    }
                }

                // ── Browse Section (Matches Original 7+ Views) ───────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.topMargin: Theme.dp(2)
                    Text {
                        text: (root.browseOpen ? "▾ " : "▸ ") + "浏览"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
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

                    NavItem { iconGlyph: "▤"; label: "字体库"; modeValue: "all"; badgeCount: Backend.totalFamilies }
                    NavItem { iconGlyph: "★"; label: "已收藏"; modeValue: "favorites"; badgeCount: Backend.favoriteFamilies }
                    NavItem { iconGlyph: "↺"; label: "最近导入"; modeValue: "lastImported"; badgeCount: Backend.lastImportedFamilies }
                    NavItem { iconGlyph: "●"; label: "已启用"; modeValue: "active"; badgeCount: Backend.activeFamilies }
                    NavItem { iconGlyph: "◷"; label: "启用至关闭"; modeValue: "session"; badgeCount: Backend.sessionFamilies }
                    NavItem { iconGlyph: "○"; label: "已停用"; modeValue: "deactivated"; badgeCount: Backend.deactivatedFamilies }
                    NavItem { iconGlyph: "⊞"; label: "系统字体"; modeValue: "system"; badgeCount: Backend.systemFamilies }
                    NavItem { iconGlyph: "◈"; label: "可变字体"; modeValue: "variable"; badgeCount: Backend.variableFamilies }
                }

                // ── Snapshots Section ────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(4)
                    Layout.topMargin: Theme.dp(10)
                    spacing: Theme.dp(6)

                    Text {
                        text: (root.snapOpen ? "▾ " : "▸ ") + "快照 (" + Backend.snapshotList.length + "/5)"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.snapOpen = !root.snapOpen
                        }
                    }
                    Text {
                        text: "导入"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(3)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var src = WinHelper.pickOpenFile(
                                    root.hostWindow,
                                    "导入快照 (.S-FontManager)",
                                    "FontManager Snapshot (*.S-FontManager;*.json)",
                                    "*.S-FontManager;*.json")
                                if (src) Backend.importSnapshotFile(src, "none")
                            }
                        }
                    }
                    Text {
                        visible: Backend.snapshotList.length < 5
                        text: "+ 新建"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(3)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.snapOpen = true
                                root.newSnapOpen = !root.newSnapOpen
                                if (root.newSnapOpen) snapInput.forceActiveFocus()
                            }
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
                            Keys.onEscapePressed: root.newSnapOpen = false
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "快照名，回车保存当前启用..."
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
                            height: Theme.dp(28)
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
                                anchors.rightMargin: Theme.dp(8)
                                spacing: Theme.dp(5)
                                Text {
                                    text: (index + 1).toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(9)
                                }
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
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                            }
                        }
                    }
                }

                // ── Collections Section ──────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(4)
                    Layout.topMargin: Theme.dp(10)

                    Text {
                        text: (root.colOpen ? "▾ " : "▸ ") + "分组 (" + Backend.collectionList.length + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.colOpen = !root.colOpen
                        }
                    }
                    Text {
                        text: "+ 新建"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(3)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.colOpen = true
                                root.newColOpen = !root.newColOpen
                                if (root.newColOpen) colInput.forceActiveFocus()
                            }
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

                    Rectangle {
                        visible: Backend.collectionList.length > 5
                        Layout.fillWidth: true
                        height: Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(7)
                            anchors.rightMargin: Theme.dp(7)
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
                            height: matches ? Theme.dp(28) : 0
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
                                anchors.rightMargin: Theme.dp(8)
                                spacing: Theme.dp(6)
                                Text {
                                    text: "▤"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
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
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                            }
                        }
                    }
                }

                // ── Tags Section (with 10-color dots, groups & right-click menu) ─
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.dp(6)
                    Layout.rightMargin: Theme.dp(4)
                    Layout.topMargin: Theme.dp(10)

                    Text {
                        text: (root.tagOpen ? "▾ " : "▸ ") + "标签 (" + Backend.tagList.length + ")"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.tagOpen = !root.tagOpen
                        }
                    }
                    Text {
                        text: "+ 标签组"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Theme.dp(3)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.tagOpen = true
                                root.newTagGroupOpen = !root.newTagGroupOpen
                                if (root.newTagGroupOpen) tgInput.forceActiveFocus()
                            }
                        }
                    }
                }

                ColumnLayout {
                    visible: root.tagOpen
                    Layout.fillWidth: true
                    spacing: Theme.dp(3)

                    Rectangle {
                        visible: root.newTagGroupOpen
                        Layout.fillWidth: true
                        height: Theme.dp(26)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.accent
                        TextInput {
                            id: tgInput
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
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
                                text: "输入标签分组名回车..."
                                color: Theme.textTertiary
                                font: parent.font
                            }
                        }
                    }

                    Rectangle {
                        visible: Backend.tagList.length > 6
                        Layout.fillWidth: true
                        height: Theme.dp(24)
                        radius: Theme.radiusSm
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: Theme.border
                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(7)
                            anchors.rightMargin: Theme.dp(7)
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            text: root.tagFilter
                            onTextChanged: root.tagFilter = text
                            Text {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "过滤标签（右键可改色/分组）..."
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
                            height: matches ? Theme.dp(27) : 0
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
                                anchors.rightMargin: Theme.dp(8)
                                spacing: Theme.dp(6)

                                Rectangle {
                                    width: Theme.dp(7)
                                    height: Theme.dp(7)
                                    radius: width / 2
                                    color: modelData.color ? Theme.tagColorHex(modelData.color) : Theme.textTertiary
                                }

                                Text {
                                    text: modelData.name
                                    color: active ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(11)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: !!(modelData.group)
                                    text: modelData.group || ""
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(9)
                                }

                                Text {
                                    text: modelData.count.toString()
                                    color: Theme.textTertiary
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fs(10)
                                }
                            }
                        }
                    }
                }

                Item { height: Theme.dp(12) }
            }
        }

        // Fixed Bottom Navigation Footer (Online, Trash, About, Duplicates, Shortcuts, Settings)
        Rectangle {
            Layout.fillWidth: true
            height: Theme.hairline()
            color: Theme.border
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Theme.dp(8)
            spacing: Theme.dp(3)

            NavItem { iconGlyph: "◎"; label: "在线字体"; modeValue: "online" }
            NavItem { iconGlyph: "⌫"; label: "回收站"; modeValue: "trash"; badgeCount: Backend.trashCount }
            NavItem { iconGlyph: "ⓘ"; label: "关于"; modeValue: "about" }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.dp(4)
                spacing: Theme.dp(4)

                Repeater {
                    model: ListModel {
                        ListElement { act: "duplicates"; label: "查重" }
                        ListElement { act: "shortcuts"; label: "快捷键" }
                        ListElement { act: "settings"; label: "设置" }
                    }
                    delegate: Rectangle {
                        required property string act
                        required property string label
                        Layout.fillWidth: true
                        height: Theme.dp(27)
                        radius: Theme.radiusSm
                        color: footMa.containsMouse ? Theme.e3 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: footMa.containsMouse ? Theme.borderHover : Theme.border

                        Text {
                            anchors.centerIn: parent
                            text: label
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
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
                    }
                }
            }
        }
    }
}
