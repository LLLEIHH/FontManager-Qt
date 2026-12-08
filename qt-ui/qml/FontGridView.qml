import QtQuick
import QtQuick.Controls

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 32
    property bool multiColumn: true
    property string selectedFamily: ""

    signal familySelected(string name)

    // Responsive 4K column calculation: utilizes wide 4K screens cleanly
    readonly property int columns: {
        if (!multiColumn) return 1
        var usable = Math.max(360, width - Theme.dp(28))
        var minCard = Theme.dp(420)
        return Math.max(1, Math.min(4, Math.floor(usable / minCard)))
    }

    readonly property int rowHeight: Math.max(Theme.dp(146), Theme.dp(74) + Math.round(previewSize * 1.6))

    GridView {
        id: grid
        anchors.fill: parent
        anchors.margins: Theme.dp(14)
        clip: true
        model: Backend.familyModel
        cellWidth: Math.floor(width / root.columns)
        cellHeight: root.rowHeight + Theme.dp(12)
        // Small cacheBuffer keeps offscreen texture memory tight on 4K displays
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
                anchors.rightMargin: Theme.dp(12)
                anchors.bottomMargin: Theme.dp(12)

                familyName: model.familyName
                displayName: model.displayName
                format: model.format
                copyrightClass: model.copyrightClass
                source: model.source
                faceCount: model.faceCount
                allActive: model.allActive
                anyActive: model.anyActive
                favorite: model.favorite
                isVariable: model.isVariable
                primaryFaceId: model.primaryFaceId
                tags: model.tags

                sampleText: root.sampleText
                previewSize: root.previewSize
                selected: root.selectedFamily === model.familyName

                onClickedFamily: function(name) {
                    root.familySelected(name)
                }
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
            visible: !Backend.scanning && (Backend.searchQuery !== "" || Backend.classificationFilter !== "" || Backend.copyrightFilter !== "" || Backend.navMode !== "all")
            anchors.horizontalCenter: parent.horizontalCenter
            height: Theme.ctlSmH
            width: rstGridTxt.implicitWidth + Theme.dp(18)
            radius: Theme.radiusSm
            color: Theme.e2
            border.width: Theme.hairline()
            border.color: Theme.borderHover
            Text {
                id: rstGridTxt
                anchors.centerIn: parent
                text: "重置全部筛选"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Backend.searchQuery = ""
                    Backend.classificationFilter = ""
                    Backend.copyrightFilter = ""
                    Backend.navMode = "all"
                }
            }
        }
    }
}
