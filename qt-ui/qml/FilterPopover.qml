import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Compact, scannable multi-section chip filter popover.
Popup {
    id: popup
    property var hostWindow: null
    property string activeSubKind: "" // "" | "tag" | "collection" | "snapshot"

    width: Theme.dp(376)
    height: Math.min(Theme.dp(560), Math.max(Theme.dp(280), Math.min(menuCol.implicitHeight + Theme.dp(18), (hostWindow ? hostWindow.height - Theme.dp(120) : Theme.dp(560)))))
    padding: Theme.dp(8)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onVisibleChanged: if (!visible) activeSubKind = ""

    background: Rectangle {
        radius: Theme.radiusLg
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: Theme.radiusLg; anchors.rightMargin: Theme.radiusLg
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(4); anchors.bottomMargin: -Theme.dp(6)
            anchors.leftMargin: Theme.dp(2); anchors.rightMargin: Theme.dp(2)
            radius: Theme.radiusLg; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(1); anchors.bottomMargin: -Theme.dp(3)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: Theme.radiusLg; color: Theme.shadowDeep
        }
    }

    component MenuSep: Rectangle { width: menuCol.width; height: Theme.hairline(); color: Theme.borderSubtle }
    component SectionHeading: Text {
        color: Theme.textTertiary
        font.family: Theme.fontUi
        font.pixelSize: Theme.fs(10)
        font.weight: Font.DemiBold
        width: menuCol.width
    }
    component FilterChip: Rectangle {
        id: chip
        property string label: ""
        property bool checked: false
        signal triggered()
        height: Theme.dp(24)
        width: chipLbl.implicitWidth + Theme.dp(16)
        radius: Theme.radiusSm
        color: checked ? (cMa.containsMouse ? Theme.focusBlueSoftHover : Theme.focusBlueSoft) : (cMa.containsMouse ? Theme.e2 : Theme.e1)
        border.width: Theme.hairline()
        border.color: checked ? Theme.focusBlueBorder : (cMa.containsMouse ? Theme.borderHover : Theme.borderSubtle)
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Text {
            id: chipLbl; anchors.centerIn: parent; text: chip.label
            color: chip.checked ? Theme.focusBlue : (cMa.containsMouse ? Theme.textPrimary : Theme.textSecondary)
            font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: chip.checked ? Font.Medium : Font.Normal
        }
        MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.triggered() }
    }
    component ScopeAccordion: Column {
        id: acc
        property string title: ""
        property string kind: ""
        property string iconName: ""
        property var items: []
        readonly property bool open: popup.activeSubKind === kind
        readonly property int badge: Backend.navMode.indexOf(kind + ":") === 0 ? 1 : 0
        visible: items.length > 0
        width: menuCol.width; spacing: Theme.dp(3)

        Rectangle {
            width: acc.width; height: Theme.dp(26); radius: Theme.dp(5); color: (acc.open || hMa.containsMouse) ? Theme.e2 : "transparent"
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                LucideIcon { name: acc.iconName; size: Theme.dp(12); color: acc.badge > 0 ? Theme.focusBlue : Theme.textTertiary }
                Text { text: acc.title; color: acc.open ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                Rectangle {
                    visible: acc.badge > 0; implicitWidth: Theme.dp(15); implicitHeight: Theme.dp(15); radius: implicitHeight / 2; color: Theme.focusBlue
                    Text { anchors.centerIn: parent; text: acc.badge.toString(); color: Theme.onPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9); font.weight: Font.Bold }
                }
                LucideIcon { name: acc.open ? "chevron-down" : "chevron-right"; size: Theme.dp(12); color: Theme.textTertiary }
            }
            MouseArea { id: hMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: popup.activeSubKind = acc.open ? "" : acc.kind }
        }
        Flow {
            visible: acc.open
            width: acc.width - Theme.dp(8); x: Theme.dp(4)
            spacing: Theme.dp(4)
            Repeater {
                model: acc.open ? acc.items : []
                delegate: Rectangle {
                    id: subRow; required property var modelData
                    readonly property bool isOn: Backend.navMode === (acc.kind + ":" + modelData.name)
                    height: Theme.dp(23); width: Math.min(acc.width - Theme.dp(12), srRow.implicitWidth + Theme.dp(12)); radius: Theme.dp(5)
                    color: isOn ? Theme.focusBlueSoft : (sMa.containsMouse ? Theme.e2 : Theme.e1)
                    border.width: Theme.hairline(); border.color: isOn ? Theme.focusBlueBorder : Theme.borderSubtle
                    RowLayout {
                        id: srRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                        Rectangle { visible: acc.kind === "tag" && !!subRow.modelData.color; implicitWidth: Theme.dp(6); implicitHeight: Theme.dp(6); radius: implicitWidth / 2; color: subRow.modelData.color ? Theme.tagColorHex(subRow.modelData.color) : "transparent" }
                        Text { text: subRow.modelData.name; color: subRow.isOn ? Theme.focusBlue : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.maximumWidth: Theme.dp(140) }
                        Text { text: String(subRow.modelData.count); color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
                    }
                    MouseArea { id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.navMode = subRow.isOn ? "all" : (acc.kind + ":" + subRow.modelData.name) }
                }
            }
        }
    }

    contentItem: Item {
        id: popBody
        Flickable {
            id: flick
            anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
            anchors.rightMargin: vScroll.visible ? (vScroll.width + Theme.dp(3)) : 0
            clip: true; contentWidth: width; contentHeight: menuCol.implicitHeight + Theme.dp(2); boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: vScroll

            Column {
                id: menuCol; width: flick.width; spacing: Theme.dp(9)

                // Header Row
                RowLayout {
                    width: menuCol.width; spacing: Theme.dp(6)
                    Text { text: Theme.t("qt.top.filterTip", "筛选条件"); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold; Layout.fillWidth: true }
                    Rectangle {
                        visible: Backend.activeFilterCount > 0
                        implicitHeight: Theme.dp(22); implicitWidth: rstRow.implicitWidth + Theme.dp(10); radius: Theme.dp(5)
                        color: rstMa.containsMouse ? Theme.focusBlueSoft : "transparent"
                        RowLayout {
                            id: rstRow; anchors.centerIn: parent; spacing: Theme.dp(4)
                            LucideIcon { name: "rotate-ccw"; size: Theme.dp(11); color: Theme.focusBlue }
                            Text { text: Theme.t("qt.filter.clearAll", "清除全部筛选 ({count})", { count: Backend.activeFilterCount }); color: Theme.focusBlue; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.Medium }
                        }
                        MouseArea { id: rstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.resetAllFilters() }
                    }
                }

                MenuSep {}

                // Rating & Source Row
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    RowLayout {
                        width: menuCol.width; spacing: Theme.dp(6)
                        SectionHeading { text: Theme.t("filter.rating", "星级（至少）"); width: undefined; Layout.fillWidth: true }
                        UiBtn { label: Theme.t("filter.ratingAll", "不限"); btnHeight: 22; hPad: 7; fontSize: 10; active: Backend.ratingFilter === 0; ghost: Backend.ratingFilter !== 0; onClicked: Backend.ratingFilter = 0 }
                        Row {
                            spacing: Theme.dp(2)
                            Repeater {
                                model: 5
                                delegate: Rectangle {
                                    id: stBtn; readonly property int starN: index + 1; readonly property bool lit: starN <= Backend.ratingFilter
                                    width: Theme.dp(22); height: Theme.dp(22); radius: Theme.dp(4); color: stMa.containsMouse ? Theme.e2 : "transparent"
                                    LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: stBtn.lit; color: stBtn.lit ? Theme.starAmber : Theme.textTertiary }
                                    MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.ratingFilter = (Backend.ratingFilter === stBtn.starN ? 0 : stBtn.starN) }
                                }
                            }
                        }
                    }
                }

                MenuSep {}

                // Source & Quick Toggles
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    SectionHeading { text: Theme.t("filter.show", "显示") }
                    Flow {
                        width: menuCol.width; spacing: Theme.dp(5)
                        FilterChip { label: Theme.t("source.system", "系统字体"); checked: Backend.sourceFilter === "system"; onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "system" ? "" : "system") }
                        FilterChip { label: Theme.t("source.user", "用户安装的字体"); checked: Backend.sourceFilter === "user"; onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "user" ? "" : "user") }
                        FilterChip { label: Theme.t("filter.variableOnly", "仅可变字体"); checked: Backend.variableOnly; onTriggered: Backend.variableOnly = !Backend.variableOnly }
                        FilterChip { label: Theme.t("filter.toggleableOnly", "隐藏不允许停用的字体"); checked: Backend.toggleableOnly; onTriggered: Backend.toggleableOnly = !Backend.toggleableOnly }
                        FilterChip { label: Theme.t("filter.incompleteOnly", "只看无法预览 / 损坏"); checked: Backend.incompleteOnly; onTriggered: Backend.incompleteOnly = !Backend.incompleteOnly }
                    }
                }

                MenuSep {}

                // Copyright Chips
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    SectionHeading { text: Theme.t("filter.copyright", "版权") }
                    Flow {
                        width: menuCol.width; spacing: Theme.dp(5)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { k: "free_commercial", l: Theme.t("copyright.free_commercial", "商用免费") },
                                    { k: "free_personal", l: Theme.t("copyright.free_personal", "个人免费") },
                                    { k: "paid", l: Theme.t("copyright.paid", "收费") },
                                    { k: "timelimited", l: Theme.t("copyright.timelimited", "有时间限制") },
                                    { k: "unknown", l: Theme.t("copyright.unknown", "未知") }
                                ]
                            }
                            delegate: FilterChip { required property var modelData; label: modelData.l; checked: Backend.copyrightFilter === modelData.k; onTriggered: Backend.copyrightFilter = (Backend.copyrightFilter === modelData.k ? "" : modelData.k) }
                        }
                    }
                }

                MenuSep {}

                // Language Support Chips
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    SectionHeading { text: Theme.t("filter.languageSupport", "语言支持") }
                    Flow {
                        width: menuCol.width; spacing: Theme.dp(5)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { k: "han", l: Theme.t("script.han", "中文") },
                                    { k: "latin", l: Theme.t("script.latin", "拉丁文") },
                                    { k: "kana", l: Theme.t("script.kana", "日文") },
                                    { k: "korean", l: Theme.t("script.korean", "韩文") },
                                    { k: "cyrillic", l: Theme.t("script.cyrillic", "西里尔文") },
                                    { k: "greek", l: Theme.t("script.greek", "希腊文") },
                                    { k: "arabic", l: Theme.t("script.arabic", "阿拉伯文") },
                                    { k: "hebrew", l: Theme.t("script.hebrew", "希伯来文") },
                                    { k: "devanagari", l: Theme.t("script.devanagari", "天城文") },
                                    { k: "thai", l: Theme.t("script.thai", "泰文") },
                                    { k: "vietnamese", l: Theme.t("script.vietnamese", "越南文") }
                                ]
                            }
                            delegate: FilterChip { required property var modelData; label: modelData.l; checked: Backend.scriptFilter === modelData.k; onTriggered: Backend.scriptFilter = (Backend.scriptFilter === modelData.k ? "" : modelData.k) }
                        }
                    }
                }

                MenuSep {}

                // File Format & Contains Char
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    SectionHeading { text: Theme.t("filter.fileFormat", "文件格式") }
                    Flow {
                        width: menuCol.width; spacing: Theme.dp(5)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { k: "otf", l: Theme.t("format.otf", "OpenType (.otf)") },
                                    { k: "ttf", l: Theme.t("format.ttf", "TrueType (.ttf)") },
                                    { k: "woff", l: Theme.t("format.woff", "WOFF (.woff)") },
                                    { k: "woff2", l: Theme.t("format.woff2", "WOFF2 (.woff2)") }
                                ]
                            }
                            delegate: FilterChip { required property var modelData; label: modelData.l; checked: Backend.formatFilter === modelData.k; onTriggered: Backend.formatFilter = (Backend.formatFilter === modelData.k ? "" : modelData.k) }
                        }
                    }
                }

                MenuSep {}

                // OpenType Features
                Column {
                    width: menuCol.width; spacing: Theme.dp(5)
                    SectionHeading { text: Theme.t("filter.typography", "排版特性") }
                    Flow {
                        width: menuCol.width; spacing: Theme.dp(5)
                        Repeater {
                            model: {
                                var _r = Theme.localeRev
                                return [
                                    { k: "swsh", l: Theme.t("feat.swsh", "花饰字形") + " (swsh)" },
                                    { k: "salt", l: Theme.t("feat.salt", "风格替代字形") + " (salt)" },
                                    { k: "dlig", l: Theme.t("feat.dlig", "自由连字") + " (dlig)" },
                                    { k: "smcp", l: Theme.t("feat.smcp", "小型大写字母") + " (smcp)" },
                                    { k: "onum", l: Theme.t("feat.onum", "旧式数字") + " (onum)" },
                                    { k: "frac", l: Theme.t("feat.frac", "分数") + " (frac)" }
                                ]
                            }
                            delegate: FilterChip { required property var modelData; label: modelData.l; checked: Backend.featureFilter === modelData.k; onTriggered: Backend.featureFilter = (Backend.featureFilter === modelData.k ? "" : modelData.k) }
                        }
                    }
                }

                MenuSep {}

                // Contains Character
                RowLayout {
                    width: menuCol.width; spacing: Theme.dp(8)
                    SectionHeading { text: Theme.t("filter.containsChar", "包含此字符"); width: undefined }
                    Rectangle {
                        implicitWidth: Theme.dp(38); implicitHeight: Theme.dp(26); radius: Theme.dp(5); color: charIn.activeFocus ? Theme.surfaceRaised : Theme.e1
                        border.width: Theme.hairline(); border.color: charIn.activeFocus ? Theme.focusBlue : Theme.borderHover
                        TextInput {
                            id: charIn; anchors.fill: parent; horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(13); maximumLength: 2
                            Component.onCompleted: text = Backend.charFilter
                            onTextChanged: if (Backend.charFilter !== text) Backend.charFilter = text
                            Connections { target: Backend; function onFilterChanged() { if (charIn.text !== Backend.charFilter) charIn.text = Backend.charFilter } }
                            Text { visible: !charIn.text; anchors.centerIn: parent; text: Theme.t("filter.containsCharPlaceholder", "Aa"); color: Theme.textDisabled; font: charIn.font }
                        }
                    }
                    Text {
                        text: Backend.charFilter.length > 0 ? ("U+" + Backend.charFilter.codePointAt(0).toString(16).toUpperCase().padStart(4, "0")) : Theme.t("filter.containsCharHint", "输入一个字符")
                        color: Theme.textTertiary; font.family: Backend.charFilter.length > 0 ? Theme.fontMono : Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    UiBtn { visible: Backend.charFilter.length > 0; iconName: "x"; iconSize: 12; btnHeight: 22; hPad: 2; ghost: true; onClicked: { charIn.text = ""; Backend.charFilter = "" } }
                }

                MenuSep { visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0 }
                Column {
                    visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0
                    width: menuCol.width; spacing: Theme.dp(3)
                    SectionHeading { text: Theme.t("filter.scope", "范围") }
                    ScopeAccordion { title: Theme.t("side.collections", "分组"); kind: "collection"; iconName: "folder-open"; items: Backend.collectionList }
                    ScopeAccordion { title: Theme.t("side.tags", "标签"); kind: "tag"; iconName: "tag"; items: Backend.tagList }
                    ScopeAccordion { title: Theme.t("side.snapshots", "快照"); kind: "snapshot"; iconName: "camera"; items: Backend.snapshotList }
                }
            }
        }

        UiScrollBar {
            id: vScroll; parent: popBody
            anchors.top: popBody.top; anchors.bottom: popBody.bottom; anchors.right: popBody.right
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: Theme.dp(2)
            visible: flick.contentHeight > flick.height + 1
        }
    }
}
