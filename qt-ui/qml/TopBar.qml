import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    height: Theme.dp(48)
    color: Theme.canvas

    property var hostWindow: null
    property string sampleText: ""
    property int previewSize: 32
    property string viewMode: "grid" // "grid" | "list" | "specimen"
    property bool multiColumn: false

    signal openCompare()
    signal openQuickBar()
    signal openPalette()
    signal openSettings()
    signal openDuplicates()

    function t(key, fallback) {
        var _rev = Backend.localeRev
        return Backend.trKey(key, fallback)
    }

    function sortLabel(code) {
        switch (code) {
        case "styles":    return "样式数"
        case "size":      return "体积"
        case "glyphs":    return "字形数"
        case "added":
        case "recent":    return "入库时间"
        case "activated": return "启用时间"
        default:          return "名称"
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    component BarPillBtn: Rectangle {
        property string label: ""
        property bool active: false
        property int badge: 0
        property bool enabledBtn: true
        signal clicked()

        height: Theme.ctlH
        width: pillRow.implicitWidth + Theme.dp(14)
        radius: Theme.radiusSm
        color: active ? Theme.accentSoft : (pMa.containsMouse ? Theme.e2 : Theme.e1)
        border.width: Theme.hairline()
        border.color: active ? Theme.borderHover : (pMa.containsMouse ? Theme.borderHover : Theme.border)
        opacity: enabledBtn ? 1.0 : 0.45

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: Theme.dp(4)
            Text {
                text: parent.parent.label
                color: parent.parent.active ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
                font.weight: parent.parent.active ? Font.DemiBold : Font.Normal
            }
            Rectangle {
                visible: parent.parent.badge > 0
                height: Theme.dp(15)
                width: Math.max(Theme.dp(15), bdgTxt.implicitWidth + Theme.dp(6))
                radius: height / 2
                color: Theme.accent
                Text {
                    id: bdgTxt
                    anchors.centerIn: parent
                    text: parent.parent.parent.badge.toString()
                    color: Theme.canvas
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    font.weight: Font.Bold
                }
            }
        }
        MouseArea {
            id: pMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.enabledBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        spacing: Theme.dp(8)

        // Search box with instant clear button
        Rectangle {
            Layout.preferredWidth: Theme.dp(200)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: searchInput.activeFocus ? Theme.accent : Theme.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(9)
                anchors.rightMargin: Theme.dp(6)
                spacing: Theme.dp(4)

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    selectionColor: Theme.accentSoft
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    text: Backend.searchQuery
                    clip: true
                    onTextChanged: if (Backend.searchQuery !== text) Backend.searchQuery = text

                    Text {
                        visible: !searchInput.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.t("top.searchPlaceholder", "搜索字族 / 标签 / 备注...")
                        color: Theme.textTertiary
                        font: searchInput.font
                    }
                }

                Text {
                    visible: searchInput.text.length > 0
                    text: "✕"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { searchInput.text = ""; Backend.searchQuery = "" }
                    }
                }
            }
        }

        // Custom sample text input (empty = previews each font's own family name!)
        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: Theme.dp(150)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: sampleInput.activeFocus ? Theme.accent : Theme.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(9)
                anchors.rightMargin: Theme.dp(6)
                spacing: Theme.dp(4)

                TextInput {
                    id: sampleInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary
                    selectionColor: Theme.accentSoft
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(12)
                    text: root.sampleText
                    clip: true
                    onTextChanged: root.sampleText = text

                    Text {
                        visible: !sampleInput.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "输入预览文案（留空显示字体名）..."
                        color: Theme.textTertiary
                        font: sampleInput.font
                    }
                }

                Text {
                    visible: sampleInput.text.length > 0
                    text: "✕"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { sampleInput.text = ""; root.sampleText = "" }
                    }
                }
            }
        }

        // Preview font size slider (8..96px)
        RowLayout {
            spacing: Theme.dp(4)
            Text {
                text: root.previewSize + "px"
                color: Theme.textSecondary
                font.family: Theme.fontUi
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
                implicitWidth: Theme.dp(88)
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

        // Sort Menu trigger
        BarPillBtn {
            id: sortBtn
            label: "⇅ " + root.sortLabel(Backend.sortBy)
            active: sortMenuPopup.visible
            onClicked: sortMenuPopup.visible ? sortMenuPopup.close() : sortMenuPopup.open()
        }

        // Comprehensive Filter Menu trigger (with live active filter count badge!)
        BarPillBtn {
            id: filterBtn
            label: "筛选"
            active: filterMenuPopup.visible || Backend.activeFilterCount > 0
            badge: Backend.activeFilterCount
            onClicked: filterMenuPopup.visible ? filterMenuPopup.close() : filterMenuPopup.open()
        }

        // Compare trigger
        BarPillBtn {
            label: Backend.compareCount > 0 ? ("对比 " + Backend.compareCount) : "对比"
            active: Backend.compareCount > 0
            onClicked: root.openCompare()
        }

        // View Mode Segmented Control: Wide Card / Multi-Col Grid / List / Specimen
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
                        ListElement { modeKey: "card"; label: "卡片" }
                        ListElement { modeKey: "grid"; label: "多列" }
                        ListElement { modeKey: "list"; label: "列表" }
                        ListElement { modeKey: "specimen"; label: "样张" }
                    }
                    delegate: Rectangle {
                        required property string modeKey
                        required property string label
                        property bool active:
                            (modeKey === "card" && root.viewMode === "grid" && !root.multiColumn) ||
                            (modeKey === "grid" && root.viewMode === "grid" && root.multiColumn) ||
                            (modeKey === "list" && root.viewMode === "list") ||
                            (modeKey === "specimen" && root.viewMode === "specimen")
                        height: Theme.ctlH - Theme.dp(4)
                        width: vTxt.implicitWidth + Theme.dp(12)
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
                            onClicked: {
                                if (modeKey === "card") { root.viewMode = "grid"; root.multiColumn = false }
                                else if (modeKey === "grid") { root.viewMode = "grid"; root.multiColumn = true }
                                else { root.viewMode = modeKey }
                            }
                        }
                    }
                }
            }
        }

        // Import Folder action (matches original Titlebar ImportFolderButton)
        BarPillBtn {
            label: "导入"
            onClicked: {
                var dir = WinHelper.pickDirectory(root.hostWindow, "选择要导入的字体文件夹")
                if (dir) Backend.importDroppedUrls(["file:///" + dir.replace(/\\/g, "/")], Backend.importMode)
            }
        }

        // QuickBar trigger
        BarPillBtn {
            label: "速览"
            onClicked: root.openQuickBar()
        }

        // Rescan trigger
        BarPillBtn {
            label: Backend.scanning ? "扫描中" : "刷新"
            enabledBtn: !Backend.scanning
            onClicked: Backend.startScan()
        }
    }

    // ── 6-Mode Sort Popover Menu ─────────────────────────────────────────────
    Popup {
        id: sortMenuPopup
        x: Math.max(Theme.dp(8), sortBtn.x + Theme.dp(14))
        y: root.height + Theme.dp(2)
        width: Theme.dp(150)
        padding: Theme.dp(5)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: Theme.radius
            color: Theme.panelBg
            border.width: Theme.hairline()
            border.color: Theme.borderHover
        }

        contentItem: Column {
            spacing: Theme.dp(2)
            Repeater {
                model: ListModel {
                    ListElement { key: "name"; label: "按名称" }
                    ListElement { key: "styles"; label: "按样式数" }
                    ListElement { key: "size"; label: "按文件体积" }
                    ListElement { key: "glyphs"; label: "按字形数量" }
                    ListElement { key: "added"; label: "按最近入库" }
                    ListElement { key: "activated"; label: "按启用时间" }
                }
                delegate: Rectangle {
                    required property string key
                    required property string label
                    property bool sel: Backend.sortBy === key || (key === "added" && Backend.sortBy === "recent")
                    width: sortMenuPopup.availableWidth
                    height: Theme.dp(28)
                    radius: Theme.dp(4)
                    color: sel ? Theme.e3 : (sMa.containsMouse ? Theme.e2 : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.dp(8)
                        anchors.rightMargin: Theme.dp(8)
                        Text {
                            text: label
                            color: sel ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: sel
                            text: "✓"
                            color: Theme.activeGreen
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                    }
                    MouseArea {
                        id: sMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { Backend.sortBy = key; sortMenuPopup.close() }
                    }
                }
            }
        }
    }

    // ── Comprehensive Original Filter Popover Menu ───────────────────────────
    Popup {
        id: filterMenuPopup
        x: Math.max(Theme.dp(8), Math.min(filterBtn.x, root.width - width - Theme.dp(14)))
        y: root.height + Theme.dp(2)
        width: Theme.dp(320)
        height: Math.min(Theme.dp(540), (root.hostWindow ? root.hostWindow.height - Theme.dp(120) : Theme.dp(540)))
        padding: Theme.dp(10)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: Theme.radius
            color: Theme.panelBg
            border.width: Theme.hairline()
            border.color: Theme.borderHover
        }

        component FilterChip: Rectangle {
            property string label: ""
            property bool active: false
            signal clicked()
            height: Theme.dp(23)
            width: fcTxt.implicitWidth + Theme.dp(12)
            radius: Theme.dp(4)
            color: active ? Theme.accentSoft : (fcMa.containsMouse ? Theme.e2 : Theme.e1)
            border.width: Theme.hairline()
            border.color: active ? Theme.accent : Theme.border
            Text {
                id: fcTxt
                anchors.centerIn: parent
                text: parent.label
                color: parent.active ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
            }
            MouseArea {
                id: fcMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: parent.clicked()
            }
        }

        contentItem: ScrollView {
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: Theme.dp(5)
                contentItem: Rectangle { radius: width / 2; color: Theme.borderHover }
            }

            ColumnLayout {
                width: filterMenuPopup.availableWidth - Theme.dp(6)
                spacing: Theme.dp(10)

                // Header + Reset
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "筛选条件"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(12)
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: Backend.activeFilterCount > 0
                        text: "重置全部 (" + Backend.activeFilterCount + ")"
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.resetAllFilters()
                        }
                    }
                }

                // Rating filter
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "最低评分"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    RowLayout {
                        spacing: Theme.dp(4)
                        FilterChip { label: "不限"; active: Backend.ratingFilter === 0; onClicked: Backend.ratingFilter = 0 }
                        Repeater {
                            model: 5
                            delegate: FilterChip {
                                property int n: index + 1
                                label: "★" + n + "+"
                                active: Backend.ratingFilter === n
                                onClicked: Backend.ratingFilter = (Backend.ratingFilter === n ? 0 : n)
                            }
                        }
                    }
                }

                // Source filter
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "字体来源"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    RowLayout {
                        spacing: Theme.dp(4)
                        FilterChip { label: "全部"; active: Backend.sourceFilter === "" || Backend.sourceFilter === "all"; onClicked: Backend.sourceFilter = "" }
                        FilterChip { label: "用户字体库"; active: Backend.sourceFilter === "user"; onClicked: Backend.sourceFilter = "user" }
                        FilterChip { label: "系统字体"; active: Backend.sourceFilter === "system"; onClicked: Backend.sourceFilter = "system" }
                    }
                }

                // Copyright filter (all 5 original classes)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "版权状态"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Theme.dp(4)
                        Repeater {
                            model: ListModel {
                                ListElement { key: ""; label: "全部" }
                                ListElement { key: "free_commercial"; label: "商用免费" }
                                ListElement { key: "free_personal"; label: "个人免费" }
                                ListElement { key: "paid"; label: "商业收费" }
                                ListElement { key: "timelimited"; label: "限时/已购" }
                                ListElement { key: "unknown"; label: "未知" }
                            }
                            delegate: FilterChip {
                                required property string key
                                required property string label
                                active: Backend.copyrightFilter === key
                                onClicked: Backend.copyrightFilter = key
                            }
                        }
                    }
                }

                // Classification
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "字形分类"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Theme.dp(4)
                        Repeater {
                            model: ListModel {
                                ListElement { key: ""; label: "全部" }
                                ListElement { key: "sans"; label: "无衬线" }
                                ListElement { key: "serif"; label: "衬线" }
                                ListElement { key: "mono"; label: "等宽" }
                                ListElement { key: "display"; label: "展示" }
                                ListElement { key: "script"; label: "手写" }
                            }
                            delegate: FilterChip {
                                required property string key
                                required property string label
                                active: Backend.classificationFilter === key
                                onClicked: Backend.classificationFilter = key
                            }
                        }
                    }
                }

                // Language / Script support
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "文字 / 语言支持"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Theme.dp(4)
                        Repeater {
                            model: ListModel {
                                ListElement { key: ""; label: "全部" }
                                ListElement { key: "han"; label: "中文汉字" }
                                ListElement { key: "latin"; label: "拉丁字母" }
                                ListElement { key: "kana"; label: "日文假名" }
                                ListElement { key: "korean"; label: "韩文" }
                                ListElement { key: "cyrillic"; label: "西里尔" }
                                ListElement { key: "greek"; label: "希腊" }
                                ListElement { key: "arabic"; label: "阿拉伯" }
                                ListElement { key: "thai"; label: "泰文" }
                                ListElement { key: "vietnamese"; label: "越南文" }
                            }
                            delegate: FilterChip {
                                required property string key
                                required property string label
                                active: Backend.scriptFilter === key
                                onClicked: Backend.scriptFilter = key
                            }
                        }
                    }
                }

                // File format
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "文件格式"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    RowLayout {
                        spacing: Theme.dp(4)
                        Repeater {
                            model: ListModel {
                                ListElement { key: ""; label: "全部" }
                                ListElement { key: "otf"; label: "OTF" }
                                ListElement { key: "ttf"; label: "TTF" }
                                ListElement { key: "woff"; label: "WOFF" }
                                ListElement { key: "woff2"; label: "WOFF2" }
                            }
                            delegate: FilterChip {
                                required property string key
                                required property string label
                                active: Backend.formatFilter === key
                                onClicked: Backend.formatFilter = key
                            }
                        }
                    }
                }

                // OpenType Typography Features
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "OpenType 排版特性"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Theme.dp(4)
                        Repeater {
                            model: ListModel {
                                ListElement { key: ""; label: "全部" }
                                ListElement { key: "swsh"; label: "花体 swsh" }
                                ListElement { key: "salt"; label: "替选 salt" }
                                ListElement { key: "dlig"; label: "连字 dlig" }
                                ListElement { key: "smcp"; label: "小大写 smcp" }
                                ListElement { key: "onum"; label: "旧式数字 onum" }
                                ListElement { key: "frac"; label: "分数 frac" }
                            }
                            delegate: FilterChip {
                                required property string key
                                required property string label
                                active: Backend.featureFilter === key
                                onClicked: Backend.featureFilter = key
                            }
                        }
                    }
                }

                // Contains Character (live codepoint filter!)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "包含指定字符（输入单个汉字或符号）"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(6)
                        Rectangle {
                            Layout.preferredWidth: Theme.dp(56)
                            height: Theme.ctlSmH
                            radius: Theme.radiusSm
                            color: Theme.e1
                            border.width: Theme.hairline()
                            border.color: charIn.activeFocus ? Theme.accent : Theme.border
                            TextInput {
                                id: charIn
                                anchors.fill: parent
                                horizontalAlignment: TextInput.AlignHCenter
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(12)
                                maximumLength: 2
                                text: Backend.charFilter
                                onTextChanged: if (Backend.charFilter !== text) Backend.charFilter = text
                            }
                        }
                        Text {
                            text: Backend.charFilter.length > 0
                                ? ("U+" + Backend.charFilter.codePointAt(0).toString(16).toUpperCase().padStart(4, "0"))
                                : "输入任意字形查支持该字的字体"
                            color: Theme.textTertiary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: Backend.charFilter.length > 0
                            text: "清除"
                            color: Theme.expiryRed
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(10)
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { charIn.text = ""; Backend.charFilter = "" }
                            }
                        }
                    }
                }

                // Boolean trait switches
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.dp(4)
                    Text { text: "状态限定"; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10) }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Theme.dp(4)
                        FilterChip { label: "仅可变字体"; active: Backend.variableOnly; onClicked: Backend.variableOnly = !Backend.variableOnly }
                        FilterChip { label: "仅可启停字体"; active: Backend.toggleableOnly; onClicked: Backend.toggleableOnly = !Backend.toggleableOnly }
                        FilterChip { label: "仅损坏/不完整"; active: Backend.incompleteOnly; onClicked: Backend.incompleteOnly = !Backend.incompleteOnly }
                    }
                }
            }
        }
    }
}
