import QtQuick
import QtQuick.Controls

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 32
    property bool multiColumn: false // false = Original full-width expandable cards; true = Multi-column grid
    property string selectedFamily: ""
    property string lastClickedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy)
    signal wheelZoom(int delta)

    readonly property int columns: {
        if (!multiColumn) return 1
        var usable = Math.max(360, width - Theme.dp(28))
        var minCard = Theme.dp(410)
        return Math.max(2, Math.min(4, Math.floor(usable / minCard)))
    }

    readonly property int rowHeight: Math.max(Theme.dp(132), Theme.dp(72) + Math.round(previewSize * 1.65))

    function handleCardClick(name, modifiers) {
        if (modifiers & Qt.ShiftModifier && root.lastClickedFamily) {
            Backend.selectRange(root.lastClickedFamily, name)
        } else if (modifiers & Qt.ControlModifier) {
            Backend.toggleSelect(name)
            root.lastClickedFamily = name
        } else {
            root.lastClickedFamily = name
            root.familySelected(name)
        }
    }

    // Ctrl + Mouse Wheel preview size zoom
    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: function(event) {
            root.wheelZoom(event.angleDelta.y > 0 ? 4 : -4)
            event.accepted = true
        }
    }

    // Mode 1: Original full-width expandable FamilyCard stack (supports smooth in-card style expansion)
    ListView {
        id: singleList
        visible: !root.multiColumn
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        anchors.topMargin: Theme.dp(10)
        anchors.bottomMargin: Theme.dp(10)
        clip: true
        spacing: Theme.dp(10)
        model: !root.multiColumn ? Backend.familyModel : null
        cacheBuffer: root.rowHeight * 2

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(6)
            contentItem: Rectangle {
                radius: width / 2
                color: Theme.borderHover
            }
        }

        delegate: Item {
            width: singleList.width - Theme.dp(10)
            height: singleCard.implicitHeight

            FamilyCard {
                id: singleCard
                width: parent.width
                allowInlineExpand: true

                familyName: model.familyName
                displayName: model.displayName
                format: model.format
                copyrightClass: model.copyrightClass
                source: model.source
                faceCount: model.faceCount
                activeCount: model.activeCount
                allActive: model.allActive
                anyActive: model.anyActive
                favorite: model.favorite
                rating: model.rating
                isVariable: model.isVariable
                primaryFaceId: model.primaryFaceId
                tags: model.tags
                sessionActive: model.sessionActive
                hasConflict: model.hasConflict
                brokenFaces: model.brokenFaces
                copyrightExpired: model.copyrightExpired

                sampleText: root.sampleText
                previewSize: root.previewSize
                selected: root.selectedFamily === model.familyName

                onClickedFamily: function(name, mods) { root.handleCardClick(name, mods) }
                onContextMenuRequested: function(name, gx, gy) { root.contextMenuRequested(name, gx, gy) }
            }
        }
    }

    // Mode 2: Multi-column responsive grid (for wide / 4K monitors)
    GridView {
        id: grid
        visible: root.multiColumn
        anchors.fill: parent
        anchors.margins: Theme.dp(14)
        clip: true
        model: root.multiColumn ? Backend.familyModel : null
        cellWidth: Math.floor(width / root.columns)
        cellHeight: root.rowHeight + Theme.dp(10)
        cacheBuffer: root.rowHeight * 2

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: Theme.dp(6)
            contentItem: Rectangle {
                radius: width / 2
                color: Theme.borderHover
            }
        }

        delegate: Item {
            width: grid.cellWidth
            height: grid.cellHeight

            FamilyCard {
                anchors.fill: parent
                anchors.rightMargin: Theme.dp(10)
                anchors.bottomMargin: Theme.dp(10)
                allowInlineExpand: false

                familyName: model.familyName
                displayName: model.displayName
                format: model.format
                copyrightClass: model.copyrightClass
                source: model.source
                faceCount: model.faceCount
                activeCount: model.activeCount
                allActive: model.allActive
                anyActive: model.anyActive
                favorite: model.favorite
                rating: model.rating
                isVariable: model.isVariable
                primaryFaceId: model.primaryFaceId
                tags: model.tags
                sessionActive: model.sessionActive
                hasConflict: model.hasConflict
                brokenFaces: model.brokenFaces
                copyrightExpired: model.copyrightExpired

                sampleText: root.sampleText
                previewSize: root.previewSize
                selected: root.selectedFamily === model.familyName

                onClickedFamily: function(name, mods) { root.handleCardClick(name, mods) }
                onContextMenuRequested: function(name, gx, gy) { root.contextMenuRequested(name, gx, gy) }
            }
        }
    }

    // Empty / initial scanning overlay
    Column {
        visible: Backend.familyModel.count === 0
        anchors.centerIn: parent
        spacing: Theme.dp(10)

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Backend.scanning ? "正在扫描本地字体库..." : "当前筛选条件下没有匹配的字体"
            color: Theme.textSecondary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(14)
            font.weight: Font.Medium
        }

        Rectangle {
            visible: !Backend.scanning && (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 || Backend.navMode !== "all")
            anchors.horizontalCenter: parent.horizontalCenter
            height: Theme.ctlH
            width: rstGridTxt.implicitWidth + Theme.dp(20)
            radius: Theme.radiusSm
            color: rstMa.containsMouse ? Theme.e3 : Theme.e2
            border.width: Theme.hairline()
            border.color: Theme.borderHover
            Text {
                id: rstGridTxt
                anchors.centerIn: parent
                text: "清除全部筛选"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                id: rstMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.resetAllFilters()
            }
        }
    }
}
