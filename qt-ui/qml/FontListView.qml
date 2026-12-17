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
            Behavior on color { ColorAnimation { duration: Theme.animMs(90) } }
            Behavior on border.color { ColorAnimation { duration: Theme.animMs(90) } }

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
                    implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4)
                    color: row.checked ? Theme.focusBlue : "transparent"; border.width: Theme.hairline(); border.color: row.checked ? Theme.focusBlue : Theme.borderHover
                    opacity: (row.checked || rowHoverHandler.hovered || Backend.selectionCount > 0) ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: Theme.animMs(85) } }
                    LucideIcon { visible: row.checked; anchors.centerIn: parent; name: "check"; size: Theme.dp(10); strokeWidth: 2.4; color: "#ffffff" }
                    MouseArea { anchors.fill: parent; anchors.margins: -Theme.dp(4); cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleSelect(model.familyName) } }
                }
                Rectangle {
                    implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2
                    color: model.anyActive ? (model.sessionActive ? Theme.blueAccent : Theme.activeGreen) : Theme.textDisabled
                }
                ColumnLayout {
                    Layout.preferredWidth: Theme.dp(200); spacing: 0
                    Text { text: model.displayName; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text {
                        text: (model.presetCount > 0 && model.faceCount <= 2
                                ? Theme.tp("card.presetsCount", model.presetCount, "{count} 个预设字重")
                                : Theme.tp("card.stylesCount", model.faceCount, "{count} 种样式"))
                            + " · " + model.format.toUpperCase()
                            + (model.isVariable ? " · VAR" : "")
                            + (model.hasConflict ? (" · ⚠ " + Theme.t("detail.conflictTitle", "名称冲突")) : "")
                        color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true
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
                Rectangle {
                    visible: model.source !== "system"; implicitWidth: Theme.dp(32); implicitHeight: Theme.dp(17); Layout.alignment: Qt.AlignVCenter; radius: implicitHeight / 2
                    color: model.anyActive ? (model.sessionActive ? Theme.blueAccent : Theme.activeGreen) : (Theme.dark ? "#28ffffff" : "#220f172a")
                    border.width: Theme.hairline(); border.color: model.anyActive ? color : Theme.border
                    Behavior on color { ColorAnimation { duration: Theme.animMs(100) } }
                    Rectangle {
                        width: parent.height - Theme.dp(4); height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter
                        x: model.anyActive ? (parent.width - width - Theme.dp(2)) : Theme.dp(2); color: "#ffffff"
                        border.width: Theme.hairline(); border.color: Theme.dark ? "transparent" : "#180f172a"
                        Behavior on x { NumberAnimation { duration: Theme.animMs(110); easing.type: Easing.OutCubic } }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { m.accepted = true; Backend.toggleFamilyActive(model.familyName, !model.anyActive) } }
                }
            }
        }
    }

    Rectangle {
        visible: Backend.familyModel.count === 0
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.dp(40), Theme.dp(360))
        height: listEmptyCol.implicitHeight + Theme.dp(40)
        radius: Theme.radiusLg; color: Theme.cardBg; border.width: Theme.hairline(); border.color: Theme.border
        Column {
            id: listEmptyCol; anchors.centerIn: parent; width: parent.width - Theme.dp(40); spacing: Theme.dp(10)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; width: Theme.dp(42); height: Theme.dp(42); radius: Theme.dp(10)
                color: Backend.scanning ? Theme.focusBlueSoft : Theme.e1; border.width: Theme.hairline(); border.color: Backend.scanning ? Theme.focusBlueBorder : Theme.border
                LucideIcon { anchors.centerIn: parent; name: Backend.scanning ? "refresh-cw" : "search"; size: Theme.dp(18); color: Backend.scanning ? Theme.focusBlue : Theme.textSecondary }
            }
            Text {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: Backend.scanning ? Theme.t("scan.finding", "正在查找你的字体…") : Theme.t("empty.filtered.title", "没有符合筛选条件的字体")
                color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); font.weight: Font.DemiBold
            }
            UiBtn {
                visible: !Backend.scanning && (Backend.searchQuery !== "" || Backend.activeFilterCount > 0 || Backend.navMode !== "all")
                anchors.horizontalCenter: parent.horizontalCenter; iconName: "rotate-ccw"
                label: Theme.t("empty.action.clearFilters", "清除筛选"); btnHeight: 30; hPad: 14; primary: true
                onClicked: Backend.resetAllFilters()
            }
        }
    }
}
