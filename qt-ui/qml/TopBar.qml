import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    height: Theme.dp(88)
    color: Theme.canvas

    property string sampleText: "永和九年，岁在癸丑 FontManager 0123"
    property int previewSize: 32
    property string viewMode: "grid" // "grid" | "list" | "specimen"
    property bool multiColumn: true

    signal openCompare()
    signal openQuickBar()
    signal openPalette()
    signal openSettings()
    signal openDuplicates()

    component StyledCombo: ComboBox {
        id: cb
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(11)
        leftPadding: Theme.dp(8)
        rightPadding: Theme.dp(20)
        background: Rectangle {
            radius: Theme.radiusSm
            color: cb.hovered ? Theme.e2 : Theme.e1
            border.width: Theme.hairline()
            border.color: cb.activeFocus || cb.hovered ? Theme.borderHover : Theme.border
        }
        contentItem: Text {
            text: cb.displayText
            color: Theme.textPrimary
            font: cb.font
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        indicator: Text {
            anchors.right: parent.right
            anchors.rightMargin: Theme.dp(6)
            anchors.verticalCenter: parent.verticalCenter
            text: "▾"
            color: Theme.textTertiary
            font.pixelSize: Theme.fs(9)
        }
        popup: Popup {
            y: cb.height + Theme.dp(3)
            width: Math.max(cb.width, Theme.dp(100))
            implicitHeight: Math.min(contentItem.implicitHeight + Theme.dp(8), Theme.dp(260))
            padding: Theme.dp(4)
            background: Rectangle {
                radius: Theme.radiusSm
                color: Theme.panelBg
                border.width: Theme.hairline()
                border.color: Theme.borderHover
            }
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: cb.popup.visible ? cb.delegateModel : null
                currentIndex: cb.highlightedIndex
            }
        }
        delegate: ItemDelegate {
            width: ListView.view ? ListView.view.width : cb.width
            height: Theme.dp(26)
            highlighted: cb.highlightedIndex === index
            background: Rectangle {
                radius: Theme.dp(4)
                color: parent.highlighted ? Theme.e3 : (parent.hovered ? Theme.e2 : "transparent")
            }
            contentItem: Text {
                text: {
                    if (!cb.textRole) return String(modelData)
                    if (typeof modelData === "object" && modelData !== null && modelData[cb.textRole] !== undefined)
                        return String(modelData[cb.textRole])
                    if (typeof model !== "undefined" && model !== null && model[cb.textRole] !== undefined)
                        return String(model[cb.textRole])
                    return String(modelData)
                }
                color: parent.highlighted ? Theme.textPrimary : Theme.textSecondary
                font: cb.font
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }
    }

    function t(key, fallback) {
        var _rev = Backend.localeRev
        return Backend.trKey(key, fallback)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        anchors.topMargin: Theme.dp(8)
        anchors.bottomMargin: Theme.dp(8)
        spacing: Theme.dp(6)

        // Row 1: Search, Sample Text, Preview Size, View Switcher
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(8)

            // Search input
            Rectangle {
                Layout.preferredWidth: Theme.dp(200)
                height: Theme.ctlH
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: searchInput.activeFocus ? Theme.accent : Theme.border

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(10)
                    anchors.rightMargin: Theme.dp(10)
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    selectionColor: Theme.accentSoft
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    clip: true
                    onTextChanged: Backend.searchQuery = text

                    Text {
                        visible: !searchInput.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.t("top.searchPlaceholder", "搜索字族 / 标签...")
                        color: Theme.textTertiary
                        font: searchInput.font
                    }
                }
            }

            // Custom preview sample text input
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: Theme.dp(160)
                height: Theme.ctlH
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: sampleInput.activeFocus ? Theme.accent : Theme.border

                TextInput {
                    id: sampleInput
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(10)
                    anchors.rightMargin: Theme.dp(10)
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    selectionColor: Theme.accentSoft
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    text: root.sampleText
                    clip: true
                    onTextChanged: root.sampleText = text
                }
            }

            // Preview font size slider (8..96px)
            RowLayout {
                spacing: Theme.dp(4)
                Text {
                    text: root.previewSize + "px"
                    color: Theme.textSecondary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(11)
                    Layout.preferredWidth: Theme.dp(34)
                    horizontalAlignment: Text.AlignRight
                }
                Slider {
                    id: sizeSlider
                    from: root.viewMode === "specimen" ? 8 : 14
                    to: 96
                    stepSize: 2
                    value: root.previewSize
                    implicitWidth: Theme.dp(96)
                    implicitHeight: Theme.dp(20)
                    onMoved: root.previewSize = Math.round(value)

                    background: Rectangle {
                        x: sizeSlider.leftPadding
                        y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: sizeSlider.availableWidth
                        height: Theme.dp(3)
                        radius: height / 2
                        color: Theme.e3

                        Rectangle {
                            width: sizeSlider.visualPosition * parent.width
                            height: parent.height
                            radius: height / 2
                            color: Theme.accent
                        }
                    }

                    handle: Rectangle {
                        x: sizeSlider.leftPadding + sizeSlider.visualPosition * (sizeSlider.availableWidth - width)
                        y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                        width: Theme.dp(12)
                        height: Theme.dp(12)
                        radius: width / 2
                        color: sizeSlider.pressed ? Theme.textPrimary : Theme.accent
                        border.width: Theme.hairline()
                        border.color: Theme.canvas
                    }
                }
            }

            // 3-View Mode Segmented Control: Grid / List / Specimen
            Rectangle {
                height: Theme.ctlH
                width: viewRow.implicitWidth + Theme.dp(4)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                RowLayout {
                    id: viewRow
                    anchors.centerIn: parent
                    spacing: Theme.dp(2)

                    Repeater {
                        model: ListModel {
                            ListElement { modeId: "grid"; label: "卡片" }
                            ListElement { modeId: "list"; label: "列表" }
                            ListElement { modeId: "specimen"; label: "样张墙" }
                        }
                        delegate: Rectangle {
                            required property string modeId
                            required property string label
                            property bool active: root.viewMode === modeId
                            height: Theme.ctlH - Theme.dp(4)
                            width: vTxt.implicitWidth + Theme.dp(14)
                            radius: Theme.dp(4)
                            color: active ? Theme.e3 : "transparent"

                            Text {
                                id: vTxt
                                anchors.centerIn: parent
                                text: parent.label
                                color: parent.active ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                font.weight: parent.active ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.viewMode = parent.modeId
                            }
                        }
                    }
                }
            }

            // Rescan button
            Rectangle {
                width: Theme.dp(56)
                height: Theme.ctlH
                radius: Theme.radiusSm
                color: Theme.e2
                border.width: Theme.hairline()
                border.color: Theme.borderHover
                opacity: Backend.scanning ? 0.5 : 1.0

                Text {
                    anchors.centerIn: parent
                    text: Backend.scanning ? "扫描中" : "重扫"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !Backend.scanning
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.startScan()
                }
            }
        }

        // Row 2: Copyright filter, Sort, Multi-select All, 4K Scale, 9-Locale selector, Theme
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(8)

            // Copyright filter pills
            Repeater {
                model: ListModel {
                    ListElement { key: ""; label: "全部版权" }
                    ListElement { key: "free"; label: "免费" }
                    ListElement { key: "paid"; label: "收费" }
                    ListElement { key: "unknown"; label: "未知" }
                }
                delegate: Rectangle {
                    required property string key
                    required property string label
                    property bool active: Backend.copyrightFilter === key
                    height: Theme.ctlSmH
                    width: cpyLbl.implicitWidth + Theme.dp(14)
                    radius: Theme.radiusSm
                    color: active ? Theme.e3 : Theme.e1
                    border.width: Theme.hairline()
                    border.color: active ? Theme.borderHover : Theme.border

                    Text {
                        id: cpyLbl
                        anchors.centerIn: parent
                        text: parent.label
                        color: parent.active ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.copyrightFilter = parent.key
                    }
                }
            }

            // Sort selector
            StyledCombo {
                id: sortCombo
                implicitWidth: Theme.dp(94)
                implicitHeight: Theme.ctlSmH
                model: ListModel {
                    ListElement { key: "name"; label: "按名称" }
                    ListElement { key: "styles"; label: "按样式数" }
                    ListElement { key: "recent"; label: "按最近入库" }
                }
                textRole: "label"
                currentIndex: Backend.sortBy === "styles" ? 1 : (Backend.sortBy === "recent" ? 2 : 0)
                onActivated: function(idx) {
                    if (idx >= 0 && idx < sortCombo.model.count) {
                        Backend.sortBy = sortCombo.model.get(idx).key
                    }
                }
            }

            // Select All filtered button
            Rectangle {
                height: Theme.ctlSmH
                width: selAllTxt.implicitWidth + Theme.dp(14)
                radius: Theme.radiusSm
                color: Backend.selectionCount > 0 ? Theme.accentSoft : Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: selAllTxt
                    anchors.centerIn: parent
                    text: Backend.selectionCount > 0
                        ? ("已选 " + Backend.selectionCount)
                        : "全选当前"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (Backend.selectionCount > 0) Backend.clearSelection()
                        else Backend.selectAllFiltered()
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Duplicate check button
            Rectangle {
                height: Theme.ctlSmH
                width: dupBtnTxt.implicitWidth + Theme.dp(12)
                radius: Theme.radiusSm
                color: dupBtnMa.containsMouse ? Theme.e2 : Theme.e1
                border.width: Theme.hairline()
                border.color: dupBtnMa.containsMouse ? Theme.borderHover : Theme.border
                Text {
                    id: dupBtnTxt
                    anchors.centerIn: parent
                    text: "查重"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    id: dupBtnMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openDuplicates()
                }
            }

            // Compare button
            Rectangle {
                height: Theme.ctlSmH
                width: cmpBtnTxt.implicitWidth + Theme.dp(12)
                radius: Theme.radiusSm
                color: Backend.compareCount > 0 ? Theme.accentSoft : Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: cmpBtnTxt
                    anchors.centerIn: parent
                    text: Backend.compareCount > 0 ? ("对比 " + Backend.compareCount) : "对比"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openCompare()
                }
            }

            // QuickBar launcher
            Rectangle {
                height: Theme.ctlSmH
                width: qbBtnTxt.implicitWidth + Theme.dp(12)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: qbBtnTxt
                    anchors.centerIn: parent
                    text: "速览"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openQuickBar()
                }
            }

            // Command Palette button
            Rectangle {
                height: Theme.ctlSmH
                width: cmdBtnTxt.implicitWidth + Theme.dp(12)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: cmdBtnTxt
                    anchors.centerIn: parent
                    text: "Ctrl+K"
                    color: Theme.textSecondary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(10)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openPalette()
                }
            }

            // Multi-column toggle (Grid mode)
            Rectangle {
                visible: root.viewMode === "grid"
                width: Theme.dp(54)
                height: Theme.ctlSmH
                radius: Theme.radiusSm
                color: root.multiColumn ? Theme.e3 : Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    anchors.centerIn: parent
                    text: root.multiColumn ? "多列" : "单列"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.multiColumn = !root.multiColumn
                }
            }

            // 4K UI Scale Selector (Auto / 90% .. 200%)
            StyledCombo {
                id: scaleCombo
                implicitWidth: Theme.dp(74)
                implicitHeight: Theme.ctlSmH
                font.family: Theme.fontMono
                model: ListModel {
                    ListElement { label: "自动"; val: 0.0 }
                    ListElement { label: "90%"; val: 0.9 }
                    ListElement { label: "100%"; val: 1.0 }
                    ListElement { label: "110%"; val: 1.1 }
                    ListElement { label: "125%"; val: 1.25 }
                    ListElement { label: "150%"; val: 1.5 }
                    ListElement { label: "175%"; val: 1.75 }
                    ListElement { label: "200%"; val: 2.0 }
                }
                textRole: "label"
                currentIndex: {
                    for (var i = 0; i < scaleCombo.model.count; ++i) {
                        if (Math.abs(scaleCombo.model.get(i).val - Backend.uiScalePref) < 0.02) return i
                    }
                    return 0
                }
                onActivated: function(idx) {
                    if (idx >= 0 && idx < scaleCombo.model.count) {
                        Backend.uiScalePref = scaleCombo.model.get(idx).val
                    }
                }
            }

            // 9-Language Switcher (directly backed by src/locales/*.json)
            StyledCombo {
                implicitWidth: Theme.dp(106)
                implicitHeight: Theme.ctlSmH
                model: Backend.availableLocales
                textRole: "label"
                currentIndex: {
                    for (var i = 0; i < Backend.availableLocales.length; ++i) {
                        if (Backend.availableLocales[i].code === Backend.locale) return i
                    }
                    return 0
                }
                onActivated: function(idx) {
                    Backend.locale = Backend.availableLocales[idx].code
                }
            }

            // Theme toggle
            Rectangle {
                width: Theme.dp(48)
                height: Theme.ctlSmH
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                Text {
                    anchors.centerIn: parent
                    text: Theme.dark ? "深色" : "浅色"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.themePref = Theme.dark ? "light" : "dark"
                }
            }
        }
    }
}
