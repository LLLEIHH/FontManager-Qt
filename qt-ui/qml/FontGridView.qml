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
    Text {
        visible: Backend.familyModel.count === 0
        anchors.centerIn: parent
        text: Backend.scanning ? "正在扫描本地字体库..." : "当前筛选条件下没有匹配的字体"
        color: Theme.textTertiary
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(14)
    }
}
