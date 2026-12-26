import QtQuick
import QtQuick.Controls

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 32
    property bool multiColumn: false
    property string selectedFamily: ""
    property string lastClickedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy, string faceId)
    signal wheelZoom(int delta)
    signal dragStarted(string name, real gx, real gy)
    signal dragMoved(real gx, real gy)
    signal dragEnded(real gx, real gy, bool canceled)

    function ensureIndexVisible(idx) {
        if (idx < 0) return
        if (root.multiColumn) grid.positionViewAtIndex(idx, GridView.Contain)
        else singleList.positionViewAtIndex(idx, ListView.Contain)
    }

    readonly property int columns: multiColumn ? Math.max(2, Math.min(4, Math.floor(Math.max(360, width - Theme.dp(28)) / Theme.dp(410)))) : 1
    readonly property int rowHeight: Math.max(Theme.dp(132), Theme.dp(72) + Math.round(previewSize * 1.65))

    function handleCardClick(name, modifiers) {
        if (modifiers & Qt.ShiftModifier && root.lastClickedFamily) Backend.selectRange(root.lastClickedFamily, name)
        else if (modifiers & Qt.ControlModifier) { Backend.toggleSelect(name); root.lastClickedFamily = name }
        else { root.lastClickedFamily = name; root.familySelected(name) }
    }

    WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: function(e) { root.wheelZoom(e.angleDelta.y > 0 ? 4 : -4); e.accepted = true } }

    component BoundCard: FamilyCard {
        required property var rowModel
        familyName: rowModel.familyName; displayName: rowModel.displayName; format: rowModel.format
        copyrightClass: rowModel.copyrightClass; source: rowModel.source; faceCount: rowModel.faceCount; presetCount: rowModel.presetCount
        activeCount: rowModel.activeCount; allActive: rowModel.allActive; anyActive: rowModel.anyActive
        favorite: rowModel.favorite; rating: rowModel.rating; isVariable: rowModel.isVariable
        primaryFaceId: rowModel.primaryFaceId; tags: rowModel.tags; sessionActive: rowModel.sessionActive
        hasConflict: rowModel.hasConflict; brokenFaces: rowModel.brokenFaces; copyrightExpired: rowModel.copyrightExpired
        sampleText: root.sampleText; previewSize: root.previewSize; selected: root.selectedFamily === rowModel.familyName
        onClickedFamily: function(n, m) { root.handleCardClick(n, m) }
        onContextMenuRequested: function(n, x, y, fid) { root.contextMenuRequested(n, x, y, fid) }
        onDragStarted: function(n, x, y) { root.dragStarted(n, x, y) }
        onDragMoved: function(x, y) { root.dragMoved(x, y) }
        onDragEnded: function(x, y, c) { root.dragEnded(x, y, c) }
    }

    ListView {
        id: singleList
        visible: !root.multiColumn; anchors.fill: parent
        anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); anchors.topMargin: Theme.dp(12); anchors.bottomMargin: Theme.dp(12)
        clip: true; spacing: Theme.dp(11); model: !root.multiColumn ? Backend.familyModel : null; cacheBuffer: root.rowHeight * 2
        ScrollBar.vertical: UiScrollBar {}
        delegate: Item {
            width: singleList.width - Theme.dp(10); height: singleCard.implicitHeight
            BoundCard { id: singleCard; width: parent.width; allowInlineExpand: true; rowModel: model }
        }
    }

    GridView {
        id: grid
        visible: root.multiColumn; anchors.fill: parent; anchors.margins: Theme.dp(14); clip: true
        model: root.multiColumn ? Backend.familyModel : null
        cellWidth: Math.floor(width / root.columns); cellHeight: root.rowHeight + Theme.dp(10); cacheBuffer: root.rowHeight * 2
        ScrollBar.vertical: UiScrollBar {}
        delegate: Item {
            width: grid.cellWidth; height: grid.cellHeight
            BoundCard { anchors.fill: parent; anchors.rightMargin: Theme.dp(10); anchors.bottomMargin: Theme.dp(10); allowInlineExpand: false; rowModel: model }
        }
    }

    UiEmptyState {
        visible: Backend.familyModel.count === 0
        anchors.fill: parent
        tone: Backend.scanning ? "cobalt" : "neutral"
        spinning: Backend.scanning
        iconName: Backend.scanning ? "refresh-cw" : (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 ? "search" : "library")
        title: Backend.scanning
            ? Theme.t("scan.finding", "正在查找你的字体…")
            : Theme.t("empty.filtered.title", "没有符合筛选条件的字体")
        subtitle: Backend.scanning
            ? Theme.t("qt.empty.scanningSub", "正在索引系统与本地字体目录，请稍候…")
            : ((Backend.searchQuery !== "" || Backend.activeFilterCount > 0 || Backend.navMode !== "all")
                ? Theme.t("qt.empty.filteredSub", "尝试调整关键词或清除部分筛选条件以查看更多字族。")
                : Theme.t("qt.empty.librarySub", "可以将字体文件或文件夹直接拖拽到此窗口导入。"))
        actionLabel: (!Backend.scanning && (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 || Backend.navMode !== "all"))
            ? Theme.t("empty.action.clearFilters", "清除筛选") : ""
        actionIcon: "rotate-ccw"
        onActionTriggered: Backend.resetAllFilters()
    }
}
