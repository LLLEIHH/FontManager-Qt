import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 28
    property string selectedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy)
    signal wheelZoom(int delta)

    readonly property int columns: Math.max(2, Math.min(5, Math.floor(Math.max(300, width - Theme.dp(24)) / Theme.dp(280))))
    readonly property int tileHeight: Math.max(Theme.dp(116), Theme.dp(58) + Math.round(previewSize * 1.65))

    WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: function(e) { root.wheelZoom(e.angleDelta.y > 0 ? 4 : -4); e.accepted = true } }

    GridView {
        id: wall
        anchors.fill: parent; anchors.margins: Theme.dp(12); clip: true; model: Backend.familyModel
        cellWidth: Math.floor(width / root.columns); cellHeight: root.tileHeight + Theme.dp(10); cacheBuffer: root.tileHeight * 2
        ScrollBar.vertical: UiScrollBar {}

        delegate: Item {
            width: wall.cellWidth; height: wall.cellHeight
            Rectangle {
                id: tile
                anchors.fill: parent; anchors.rightMargin: Theme.dp(10); anchors.bottomMargin: Theme.dp(10); radius: Theme.radius
                property bool isSelected: root.selectedFamily === model.familyName
                property bool multiChecked: { var _c = Backend.selectionCount; return Backend.isSelected(model.familyName) }
                color: isSelected ? Theme.cardSelected : (multiChecked ? Theme.focusBlueSoft : (tileMouse.containsMouse ? Theme.cardHover : Theme.cardBg))
                border.width: isSelected ? Math.max(Theme.hairline() * 1.5, 1.0) : Theme.hairline()
                border.color: isSelected ? Theme.focusBlueBorder : (multiChecked ? Theme.focusBlueBorder : (tileMouse.containsMouse ? Theme.borderHover : Theme.border))
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

                Rectangle {
                    visible: Theme.dark && (tileMouse.containsMouse || tile.isSelected)
                    anchors.top: parent.top; anchors.topMargin: Theme.hairline()
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: tile.radius; anchors.rightMargin: tile.radius
                    height: Theme.hairline(); color: tile.isSelected ? Theme.edgeHighlightStrong : Theme.edgeHighlight
                }
                Rectangle {
                    visible: !Theme.dark
                    z: -1; anchors.fill: parent
                    anchors.topMargin: Theme.dp(1); anchors.bottomMargin: -Theme.dp(2)
                    anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
                    radius: tile.radius; color: tileMouse.containsMouse || tile.isSelected ? Theme.shadowDirect : Theme.shadowSoft
                }
                Rectangle {
                    visible: tile.isSelected
                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                    anchors.topMargin: Theme.dp(8); anchors.bottomMargin: Theme.dp(8); anchors.leftMargin: Theme.dp(2)
                    width: Theme.dp(2.5); radius: Theme.dp(1.25); color: Theme.focusBlue
                }

                MouseArea {
                    id: tileMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                    onClicked: function(m) {
                        if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuRequested(model.familyName, gp.x, gp.y) }
                        else if (m.modifiers & Qt.ControlModifier) Backend.toggleSelect(model.familyName)
                        else { Backend.copyText(model.displayName, Theme.t("toast.copied", "已复制{what}", { what: " " + model.displayName })); root.familySelected(model.familyName) }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent; anchors.margins: Theme.dp(12); spacing: Theme.dp(7)
                    RowLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(5)
                        Rectangle { visible: model.anyActive; implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: model.sessionActive ? Theme.focusBlue : Theme.activeGreen }
                        Text { text: model.displayName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11.5); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                        LucideIcon { visible: model.source === "system"; name: "lock"; size: Theme.dp(11); color: Theme.textTertiary; Layout.alignment: Qt.AlignVCenter }
                        Rectangle {
                            implicitHeight: Theme.dp(16); implicitWidth: specCpyTxt.implicitWidth + Theme.dp(8); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                            color: Theme.copyrightBg(model.copyrightClass, model.copyrightExpired)
                            Text { id: specCpyTxt; anchors.centerIn: parent; text: Theme.copyrightLabel(model.copyrightClass, model.copyrightExpired); color: Theme.copyrightFg(model.copyrightClass, model.copyrightExpired); font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                        }
                        Rectangle {
                            visible: model.favorite || tileMouse.containsMouse
                            implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(20); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs; color: specStarMa.containsMouse ? Theme.e3 : "transparent"
                            LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(12); filled: model.favorite; color: model.favorite ? Theme.starAmber : Theme.textTertiary }
                            MouseArea { id: specStarMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleFavorite(model.familyName, !model.favorite) } }
                        }
                    }
                    FontPreview {
                        Layout.fillWidth: true; Layout.fillHeight: true; faceId: model.primaryFaceId
                        text: root.sampleText.trim().length > 0 ? root.sampleText : model.displayName; fontSize: root.previewSize; color: Theme.previewColor
                    }
                }
            }
        }
    }

    UiEmptyState {
        visible: Backend.familyModel.count === 0
        anchors.fill: parent
        tone: Backend.scanning ? "cobalt" : "neutral"
        spinning: Backend.scanning
        iconName: Backend.scanning ? "refresh-cw" : (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 ? "search" : "columns-3")
        title: Backend.scanning ? Theme.t("scan.finding", "正在查找你的字体…") : Theme.t("empty.filtered.title", "没有符合筛选条件的字体")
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
