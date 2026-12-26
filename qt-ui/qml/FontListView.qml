import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import FontManager 2.9

Item {
    id: root

    property string sampleText: ""
    property int previewSize: 22
    property string selectedFamily: ""
    property string lastClickedFamily: ""

    signal familySelected(string name)
    signal contextMenuRequested(string name, real gx, real gy)
    signal wheelZoom(int delta)
    signal dragStarted(string name, real gx, real gy)
    signal dragMoved(real gx, real gy)
    signal dragEnded(real gx, real gy, bool canceled)

    function ensureIndexVisible(idx) {
        if (idx >= 0) listView.positionViewAtIndex(idx, ListView.Contain)
    }

    readonly property int rowH: Math.max(Theme.dp(46), Math.round(Math.min(previewSize, 42) * 1.5) + Theme.dp(14))

    WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: function(e) { root.wheelZoom(e.angleDelta.y > 0 ? 4 : -4); e.accepted = true } }

    ListView {
        id: listView
        anchors.fill: parent; anchors.margins: Theme.dp(10); clip: true; spacing: Theme.dp(4)
        model: Backend.familyModel; cacheBuffer: root.rowH * 4
        ScrollBar.vertical: UiScrollBar {}

        delegate: Rectangle {
            id: row
            width: listView.width - Theme.dp(10); height: root.rowH; radius: Theme.radiusSm
            property bool isDetail: root.selectedFamily === model.familyName
            property bool checked: { var _c = Backend.selectionCount; return Backend.isSelected(model.familyName) }
            color: isDetail ? Theme.cardSelected : (checked ? Theme.focusBlueSoft : (rowHoverHandler.hovered ? Theme.cardHover : Theme.cardBg))
            border.width: Theme.hairline(); border.color: isDetail ? Theme.focusBlueBorder : (checked ? Theme.focusBlueBorder : (rowHoverHandler.hovered ? Theme.borderHover : Theme.border))
            Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

            Rectangle {
                visible: Theme.dark && (rowHoverHandler.hovered || row.isDetail)
                anchors.top: parent.top; anchors.topMargin: Theme.hairline()
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: row.radius; anchors.rightMargin: row.radius
                height: Theme.hairline(); color: row.isDetail ? Theme.edgeHighlightStrong : Theme.edgeHighlight
            }

            Rectangle {
                visible: row.isDetail
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                anchors.topMargin: Theme.dp(6); anchors.bottomMargin: Theme.dp(6); anchors.leftMargin: Theme.dp(2)
                width: Theme.dp(2.5); radius: Theme.dp(1.25); color: Theme.focusBlue
            }

            HoverHandler { id: rowHoverHandler }
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: isDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                property real pressGx: 0
                property real pressGy: 0
                property bool isDragging: false
                property bool suppressNextClick: false
                onPressed: function(m) {
                    if (m.button === Qt.LeftButton) {
                        var gp = mapToItem(null, m.x, m.y)
                        pressGx = gp.x; pressGy = gp.y; isDragging = false; suppressNextClick = false
                    }
                }
                onPositionChanged: function(m) {
                    if (!(m.buttons & Qt.LeftButton)) return
                    var gp = mapToItem(null, m.x, m.y)
                    if (!isDragging) {
                        var dx = gp.x - pressGx, dy = gp.y - pressGy
                        if (Math.abs(dx) >= Theme.dp(10) || (dx * dx + dy * dy) >= Theme.dp(14) * Theme.dp(14)) {
                            isDragging = true; preventStealing = true; suppressNextClick = true
                            root.dragStarted(model.familyName, gp.x, gp.y)
                        }
                    } else {
                        root.dragMoved(gp.x, gp.y)
                    }
                }
                onReleased: function(m) {
                    if (isDragging) {
                        var gp = mapToItem(null, m.x, m.y)
                        isDragging = false; preventStealing = false
                        root.dragEnded(gp.x, gp.y, false)
                    }
                }
                onCanceled: {
                    if (isDragging) {
                        isDragging = false; preventStealing = false
                        root.dragEnded(0, 0, true)
                    }
                }
                onClicked: function(m) {
                    if (suppressNextClick) { suppressNextClick = false; return }
                    if (m.button === Qt.RightButton) { var gp = mapToItem(null, m.x, m.y); root.contextMenuRequested(model.familyName, gp.x, gp.y) }
                    else if (m.modifiers & Qt.ShiftModifier && root.lastClickedFamily) Backend.selectRange(root.lastClickedFamily, model.familyName)
                    else if (m.modifiers & Qt.ControlModifier) { Backend.toggleSelect(model.familyName); root.lastClickedFamily = model.familyName }
                    else { root.lastClickedFamily = model.familyName; root.familySelected(model.familyName) }
                }
            }

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(10)
                Rectangle {
                    implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                    color: row.checked ? Theme.focusBlue : "transparent"; border.width: Theme.hairline(); border.color: row.checked ? Theme.focusBlue : Theme.borderHover
                    opacity: (row.checked || rowHoverHandler.hovered || Backend.selectionCount > 0) ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                    LucideIcon { visible: row.checked; anchors.centerIn: parent; name: "check"; size: Theme.dp(10); strokeWidth: 2.4; color: Theme.onPrimary }
                    MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(4); cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleSelect(model.familyName) } }
                }
                Rectangle {
                    implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2
                    color: model.anyActive ? (model.sessionActive ? Theme.focusBlue : Theme.activeGreen) : Theme.textDisabled
                }
                ColumnLayout {
                    Layout.preferredWidth: Theme.dp(200); spacing: Theme.dp(1)
                    Text { text: model.displayName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                    RowLayout {
                        Layout.fillWidth: true; spacing: Theme.dp(4)
                        Text {
                            text: (model.presetCount > 0 && model.faceCount <= 2
                                    ? Theme.tp("card.presetsCount", model.presetCount, "{count} 个预设字重")
                                    : Theme.tp("card.stylesCount", model.faceCount, "{count} 种样式"))
                                + " · " + model.format.toUpperCase()
                                + (model.isVariable ? " · VAR" : "")
                            color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5); elide: Text.ElideRight; Layout.fillWidth: !model.hasConflict
                        }
                        LucideIcon { visible: model.hasConflict; name: "alert-triangle"; size: Theme.dp(11); color: Theme.starAmber; Layout.alignment: Qt.AlignVCenter }
                        Text {
                            visible: model.hasConflict; text: Theme.t("detail.conflictTitle", "名称冲突")
                            color: Theme.starAmber; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9.5); elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }
                }
                FontPreview {
                    Layout.fillWidth: true; Layout.fillHeight: true; faceId: model.primaryFaceId
                    text: root.sampleText.trim().length > 0 ? root.sampleText : model.displayName; fontSize: Math.min(root.previewSize, 40); color: Theme.previewColor
                }
                RowLayout {
                    visible: rowHoverHandler.hovered && (Backend.psRunning || Backend.aiRunning || Backend.cdrRunning) && model.primaryFaceId.length > 0
                    spacing: Theme.dp(3); Layout.alignment: Qt.AlignVCenter
                    Repeater {
                        model: [{ lbl: "PS", app: "photoshop" }, { lbl: "AI", app: "illustrator" }, { lbl: "CDR", app: "coreldraw" }]
                        delegate: Rectangle {
                            id: lAppBtn; required property var modelData
                            readonly property bool isRun: modelData.app === "photoshop" ? Backend.psRunning : (modelData.app === "illustrator" ? Backend.aiRunning : Backend.cdrRunning)
                            visible: isRun
                            implicitWidth: lAppLbl.implicitWidth + Theme.dp(9); implicitHeight: Theme.dp(20); radius: Theme.dp(4)
                            color: lAppMa.containsMouse ? Theme.activeGreen : Theme.greenBg
                            border.width: Theme.hairline(); border.color: Theme.activeGreen
                            Text { id: lAppLbl; anchors.centerIn: parent; text: lAppBtn.modelData.lbl; color: lAppMa.containsMouse ? (Theme.dark ? "#0b0b0b" : "#ffffff") : Theme.activeGreen; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.DemiBold }
                            MouseArea { id: lAppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; if (!Backend.busy && model.primaryFaceId) Backend.applyFaceToApp(model.primaryFaceId, lAppBtn.modelData.app) } }
                        }
                    }
                }
                Rectangle {
                    implicitHeight: Theme.dp(18); implicitWidth: cpyListTxt.implicitWidth + Theme.dp(9); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                    color: Theme.copyrightBg(model.copyrightClass, model.copyrightExpired)
                    Text { id: cpyListTxt; anchors.centerIn: parent; text: Theme.copyrightLabel(model.copyrightClass, model.copyrightExpired); color: Theme.copyrightFg(model.copyrightClass, model.copyrightExpired); font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.Medium }
                }
                Rectangle {
                    visible: model.favorite || rowHoverHandler.hovered
                    implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(5); color: listStarMa.containsMouse ? Theme.e2 : "transparent"
                    LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: model.favorite; color: model.favorite ? Theme.starAmber : Theme.textTertiary }
                    MouseArea { id: listStarMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleFavorite(model.familyName, !model.favorite) } }
                }
                Item {
                    visible: model.source === "system"; implicitWidth: Theme.dp(22); implicitHeight: Theme.dp(22); Layout.alignment: Qt.AlignVCenter
                    LucideIcon { anchors.centerIn: parent; name: "lock"; size: Theme.dp(13); color: Theme.textTertiary }
                }
                UiToggle {
                    visible: model.source !== "system"
                    pillW: 32; pillH: 17
                    checked: model.anyActive
                    onColor: model.sessionActive ? Theme.focusBlue : Theme.activeGreen
                    onToggled: function(next) {
                        Backend.toggleFamilyActive(model.familyName, next)
                        Backend.playSound(next ? "toggle-on" : "toggle-off")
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
        iconName: Backend.scanning ? "refresh-cw" : (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 ? "search" : "library")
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
