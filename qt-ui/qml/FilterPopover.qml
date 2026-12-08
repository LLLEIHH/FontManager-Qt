import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Faithful vertical popover matching original FontManager's FilterMenu (src/components/TopBar.tsx + .filter-menu).
// Single-column menu rows with muted uppercase section headings, thin dividers, right-aligned Check icons,
// 5-star rating bar, collapsible/flyout scope (tags/collections/snapshots), and compact contains-char input.
Popup {
    id: popup

    property var hostWindow: null
    property string activeSubKind: "" // "" | "tag" | "collection" | "snapshot"

    readonly property bool showAllSource: Backend.activeFilterCount === 0

    width: Theme.dp(188)
    height: Math.min(Theme.dp(480), Math.max(Theme.dp(240), (hostWindow ? hostWindow.height - Theme.dp(130) : Theme.dp(480))))
    topPadding: Theme.dp(4)
    bottomPadding: Theme.dp(4)
    leftPadding: Theme.dp(4)
    rightPadding: Theme.dp(2)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    onVisibleChanged: {
        if (!visible) activeSubKind = ""
    }

    background: Rectangle {
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.hairline()
        border.color: Theme.borderHover
    }

    component MenuSep: Rectangle {
        width: menuCol.width - Theme.dp(12)
        x: Theme.dp(6)
        height: Theme.hairline()
        color: Theme.border
    }

    component SectionHeading: Item {
        property string title: ""
        width: menuCol.width
        height: Theme.dp(22)
        Text {
            anchors.left: parent.left
            anchors.leftMargin: Theme.dp(10)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.dp(2)
            text: parent.title
            color: Theme.textTertiary
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(10)
            font.weight: Font.DemiBold
        }
    }

    component FilterOptionRow: Rectangle {
        property string label: ""
        property bool checked: false
        signal triggered()

        width: menuCol.width
        height: Theme.dp(28)
        radius: Theme.dp(4)
        color: rowMa.containsMouse ? Theme.e2 : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.dp(8)
            anchors.rightMargin: Theme.dp(8)
            spacing: Theme.dp(6)

            Text {
                text: parent.parent.label
                color: parent.parent.checked ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                font.weight: parent.parent.checked ? Font.Medium : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            LucideIcon {
                visible: parent.parent.checked
                name: "check"
                size: Theme.dp(13)
                strokeWidth: 2.0
                color: Theme.accent
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.triggered()
        }
    }

    component ScopeExpandRow: Rectangle {
        property string label: ""
        property string subKind: ""
        property int badgeCount: 0
        property bool open: popup.activeSubKind === subKind

        width: menuCol.width
        height: Theme.dp(28)
        radius: Theme.dp(4)
        color: (open || scopeMa.containsMouse) ? Theme.e2 : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.dp(8)
            anchors.rightMargin: Theme.dp(6)
            spacing: Theme.dp(6)

            Text {
                text: parent.parent.label
                color: parent.parent.open ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            Rectangle {
                visible: parent.parent.badgeCount > 0
                implicitWidth: Math.max(Theme.dp(16), scCnt.implicitWidth + Theme.dp(6))
                implicitHeight: Theme.dp(16)
                radius: implicitHeight / 2
                color: Theme.e3
                Layout.alignment: Qt.AlignVCenter
                Text {
                    id: scCnt
                    anchors.centerIn: parent
                    text: parent.parent.parent.badgeCount.toString()
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }
            }

            LucideIcon {
                name: parent.parent.open ? "chevron-down" : "chevron-right"
                size: Theme.dp(12)
                color: Theme.textTertiary
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: scopeMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: popup.activeSubKind = (popup.activeSubKind === parent.subKind) ? "" : parent.subKind
        }
    }

    contentItem: Item {
        id: popBody

        Flickable {
            id: flick
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: vScroll.visible ? (vScroll.width + Theme.dp(2)) : Theme.dp(2)
            clip: true
            contentWidth: width
            contentHeight: menuCol.implicitHeight + Theme.dp(2)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: vScroll

            Column {
                id: menuCol
                width: flick.width
                spacing: Theme.dp(1)

            // Active filter reset strip (only visible when filters active)
            Rectangle {
                visible: Backend.activeFilterCount > 0
                width: menuCol.width
                height: Theme.dp(28)
                radius: Theme.dp(4)
                color: rstMa.containsMouse ? Theme.e2 : Theme.e1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(10)
                    anchors.rightMargin: Theme.dp(10)
                    spacing: Theme.dp(6)

                    LucideIcon {
                        name: "rotate-ccw"
                        size: Theme.dp(12)
                        color: Theme.blueAccent
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "清除全部筛选 (" + Backend.activeFilterCount + ")"
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: rstMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.resetAllFilters()
                }
            }

            // ── 评分 (Original filter-ratingrow: "不限" + 5 stars) ──────────
            SectionHeading { title: "评分" }

            Item {
                width: menuCol.width
                height: Theme.dp(30)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(6)
                    anchors.rightMargin: Theme.dp(4)
                    spacing: Theme.dp(2)

                    Rectangle {
                        implicitWidth: anyTxt.implicitWidth + Theme.dp(10)
                        implicitHeight: Theme.dp(22)
                        radius: Theme.dp(4)
                        color: Backend.ratingFilter === 0 ? Theme.e3 : (anyMa.containsMouse ? Theme.e2 : "transparent")
                        border.width: Backend.ratingFilter === 0 ? Theme.hairline() : 0
                        border.color: Theme.borderHover
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            id: anyTxt
                            anchors.centerIn: parent
                            text: "不限"
                            color: Backend.ratingFilter === 0 ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            id: anyMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.ratingFilter = 0
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Repeater {
                        model: 5
                        delegate: Rectangle {
                            property int starN: index + 1
                            property bool lit: starN <= Backend.ratingFilter
                            implicitWidth: Theme.dp(20)
                            implicitHeight: Theme.dp(22)
                            radius: Theme.dp(4)
                            color: stMa.containsMouse ? Theme.e2 : "transparent"
                            Layout.alignment: Qt.AlignVCenter

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "star"
                                size: Theme.dp(13)
                                filled: parent.lit
                                color: parent.lit ? Theme.starAmber : Theme.textTertiary
                            }
                            MouseArea {
                                id: stMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Backend.ratingFilter = (Backend.ratingFilter === parent.starN ? 0 : parent.starN)
                            }
                        }
                    }
                }
            }

            // ── 范围 (Tags / Collections / Snapshots inline accordion) ──────
            MenuSep {
                visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0
            }
            SectionHeading {
                visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0
                title: "范围"
            }

            ScopeExpandRow {
                visible: Backend.tagList.length > 0
                label: "标签"
                subKind: "tag"
                badgeCount: Backend.navMode.indexOf("tag:") === 0 ? 1 : 0
            }
            Column {
                visible: popup.activeSubKind === "tag" && Backend.tagList.length > 0
                width: menuCol.width
                spacing: Theme.dp(1)
                Repeater {
                    model: Backend.tagList
                    delegate: Rectangle {
                        property bool active: Backend.navMode === ("tag:" + modelData.name)
                        width: menuCol.width - Theme.dp(10)
                        x: Theme.dp(10)
                        height: Theme.dp(26)
                        radius: Theme.dp(4)
                        color: subTagMa.containsMouse ? Theme.e2 : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon {
                                name: "tag"
                                size: Theme.dp(11)
                                color: modelData.color ? Theme.tagColorHex(modelData.color) : Theme.textTertiary
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.name
                                color: parent.parent.active ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.count.toString()
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                                Layout.alignment: Qt.AlignVCenter
                            }
                            LucideIcon {
                                visible: parent.parent.active
                                name: "check"
                                size: Theme.dp(12)
                                strokeWidth: 2.0
                                color: Theme.accent
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                        MouseArea {
                            id: subTagMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.navMode = parent.active ? "all" : ("tag:" + modelData.name)
                        }
                    }
                }
            }

            ScopeExpandRow {
                visible: Backend.collectionList.length > 0
                label: "分组"
                subKind: "collection"
                badgeCount: Backend.navMode.indexOf("collection:") === 0 ? 1 : 0
            }
            Column {
                visible: popup.activeSubKind === "collection" && Backend.collectionList.length > 0
                width: menuCol.width
                spacing: Theme.dp(1)
                Repeater {
                    model: Backend.collectionList
                    delegate: Rectangle {
                        property bool active: Backend.navMode === ("collection:" + modelData.name)
                        width: menuCol.width - Theme.dp(10)
                        x: Theme.dp(10)
                        height: Theme.dp(26)
                        radius: Theme.dp(4)
                        color: subColMa.containsMouse ? Theme.e2 : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon {
                                name: "folder-open"
                                size: Theme.dp(11)
                                color: Theme.textTertiary
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.name
                                color: parent.parent.active ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.count.toString()
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                                Layout.alignment: Qt.AlignVCenter
                            }
                            LucideIcon {
                                visible: parent.parent.active
                                name: "check"
                                size: Theme.dp(12)
                                strokeWidth: 2.0
                                color: Theme.accent
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                        MouseArea {
                            id: subColMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.navMode = parent.active ? "all" : ("collection:" + modelData.name)
                        }
                    }
                }
            }

            ScopeExpandRow {
                visible: Backend.snapshotList.length > 0
                label: "快照"
                subKind: "snapshot"
                badgeCount: Backend.navMode.indexOf("snapshot:") === 0 ? 1 : 0
            }
            Column {
                visible: popup.activeSubKind === "snapshot" && Backend.snapshotList.length > 0
                width: menuCol.width
                spacing: Theme.dp(1)
                Repeater {
                    model: Backend.snapshotList
                    delegate: Rectangle {
                        property bool active: Backend.navMode === ("snapshot:" + modelData.name)
                        width: menuCol.width - Theme.dp(10)
                        x: Theme.dp(10)
                        height: Theme.dp(26)
                        radius: Theme.dp(4)
                        color: subSnapMa.containsMouse ? Theme.e2 : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.dp(8)
                            anchors.rightMargin: Theme.dp(8)
                            spacing: Theme.dp(6)
                            LucideIcon {
                                name: "camera"
                                size: Theme.dp(11)
                                color: Theme.textTertiary
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.name
                                color: parent.parent.active ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(11)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: modelData.count.toString()
                                color: Theme.textTertiary
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fs(9)
                                Layout.alignment: Qt.AlignVCenter
                            }
                            LucideIcon {
                                visible: parent.parent.active
                                name: "check"
                                size: Theme.dp(12)
                                strokeWidth: 2.0
                                color: Theme.accent
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                        MouseArea {
                            id: subSnapMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.navMode = parent.active ? "all" : ("snapshot:" + modelData.name)
                        }
                    }
                }
            }

            // ── 显示 / 来源 (Original SOURCE_FILTERS) ──────────────────────
            MenuSep {}
            SectionHeading { title: "显示" }

            FilterOptionRow {
                label: "全部字体"
                checked: popup.showAllSource
                onTriggered: Backend.resetAllFilters()
            }
            FilterOptionRow {
                label: "仅系统字体"
                checked: Backend.sourceFilter === "system"
                onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "system" ? "" : "system")
            }
            FilterOptionRow {
                label: "仅用户字体"
                checked: Backend.sourceFilter === "user"
                onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "user" ? "" : "user")
            }

            // ── 版权 (Original 5 COPYRIGHT_FILTERS) ────────────────────────
            MenuSep {}
            SectionHeading { title: "版权" }

            Repeater {
                model: ListModel {
                    ListElement { fKey: "free_commercial"; fLabel: "商用免费" }
                    ListElement { fKey: "free_personal"; fLabel: "个人免费" }
                    ListElement { fKey: "paid"; fLabel: "商业收费" }
                    ListElement { fKey: "timelimited"; fLabel: "限时 / 已购" }
                    ListElement { fKey: "unknown"; fLabel: "版权未知" }
                }
                delegate: FilterOptionRow {
                    required property string fKey
                    required property string fLabel
                    label: fLabel
                    checked: Backend.copyrightFilter === fKey
                    onTriggered: Backend.copyrightFilter = (Backend.copyrightFilter === fKey ? "" : fKey)
                }
            }

            // ── 文字支持 (Original 11 SCRIPT_FILTERS) ──────────────────────
            MenuSep {}
            SectionHeading { title: "语言 / 文字支持" }

            Repeater {
                model: ListModel {
                    ListElement { fKey: "han"; fLabel: "中文（汉字）" }
                    ListElement { fKey: "latin"; fLabel: "拉丁字母" }
                    ListElement { fKey: "kana"; fLabel: "日文（假名）" }
                    ListElement { fKey: "korean"; fLabel: "韩文" }
                    ListElement { fKey: "cyrillic"; fLabel: "西里尔字母" }
                    ListElement { fKey: "greek"; fLabel: "希腊字母" }
                    ListElement { fKey: "arabic"; fLabel: "阿拉伯文" }
                    ListElement { fKey: "hebrew"; fLabel: "希伯来文" }
                    ListElement { fKey: "devanagari"; fLabel: "天城文" }
                    ListElement { fKey: "thai"; fLabel: "泰文" }
                    ListElement { fKey: "vietnamese"; fLabel: "越南文" }
                }
                delegate: FilterOptionRow {
                    required property string fKey
                    required property string fLabel
                    label: fLabel
                    checked: Backend.scriptFilter === fKey
                    onTriggered: Backend.scriptFilter = (Backend.scriptFilter === fKey ? "" : fKey)
                }
            }

            // ── 文件格式 (Original FORMAT_FILTERS) ─────────────────────────
            MenuSep {}
            SectionHeading { title: "文件格式" }

            Repeater {
                model: ListModel {
                    ListElement { fKey: "otf"; fLabel: "OpenType (.otf)" }
                    ListElement { fKey: "ttf"; fLabel: "TrueType (.ttf)" }
                    ListElement { fKey: "woff"; fLabel: "WOFF (.woff)" }
                    ListElement { fKey: "woff2"; fLabel: "WOFF2 (.woff2)" }
                }
                delegate: FilterOptionRow {
                    required property string fKey
                    required property string fLabel
                    label: fLabel
                    checked: Backend.formatFilter === fKey
                    onTriggered: Backend.formatFilter = (Backend.formatFilter === fKey ? "" : fKey)
                }
            }

            // ── 排版特性 (Original FEATURE_FILTERS) ────────────────────────
            MenuSep {}
            SectionHeading { title: "排版特性" }

            Repeater {
                model: ListModel {
                    ListElement { fKey: "swsh"; fLabel: "花体装饰 (swsh)" }
                    ListElement { fKey: "salt"; fLabel: "风格替换 (salt)" }
                    ListElement { fKey: "dlig"; fLabel: "可选连字 (dlig)" }
                    ListElement { fKey: "smcp"; fLabel: "小型大写 (smcp)" }
                    ListElement { fKey: "onum"; fLabel: "旧式数字 (onum)" }
                    ListElement { fKey: "frac"; fLabel: "斜杠分数 (frac)" }
                }
                delegate: FilterOptionRow {
                    required property string fKey
                    required property string fLabel
                    label: fLabel
                    checked: Backend.featureFilter === fKey
                    onTriggered: Backend.featureFilter = (Backend.featureFilter === fKey ? "" : fKey)
                }
            }

            // ── 包含字符 (Original filter-charrow) ─────────────────────────
            MenuSep {}
            SectionHeading { title: "包含字符" }

            Item {
                width: menuCol.width
                height: Theme.dp(36)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.dp(8)
                    anchors.rightMargin: Theme.dp(6)
                    spacing: Theme.dp(6)

                    Rectangle {
                        implicitWidth: Theme.dp(36)
                        implicitHeight: Theme.dp(26)
                        radius: Theme.dp(5)
                        color: Theme.e1
                        border.width: Theme.hairline()
                        border.color: charIn.activeFocus ? Theme.accent : Theme.borderHover
                        Layout.alignment: Qt.AlignVCenter

                        TextInput {
                            id: charIn
                            anchors.fill: parent
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(14)
                            maximumLength: 2
                            text: Backend.charFilter
                            onTextChanged: if (Backend.charFilter !== text) Backend.charFilter = text

                            Text {
                                visible: !charIn.text
                                anchors.centerIn: parent
                                text: "字"
                                color: Theme.textDisabled
                                font: charIn.font
                            }
                        }
                    }

                    Text {
                        text: Backend.charFilter.length > 0
                            ? ("U+" + Backend.charFilter.codePointAt(0).toString(16).toUpperCase().padStart(4, "0"))
                            : "输入单个字符"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Rectangle {
                        visible: Backend.charFilter.length > 0
                        implicitWidth: Theme.dp(20)
                        implicitHeight: Theme.dp(20)
                        radius: implicitWidth / 2
                        color: clrCharMa.containsMouse ? Theme.e2 : "transparent"
                        Layout.alignment: Qt.AlignVCenter

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: Theme.dp(12)
                            strokeWidth: 2.0
                            color: Theme.textSecondary
                        }
                        MouseArea {
                            id: clrCharMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { charIn.text = ""; Backend.charFilter = "" }
                        }
                    }
                }
            }

            // ── 专项开关 (Original bottom 3 rows) ──────────────────────────
            MenuSep {}

            FilterOptionRow {
                label: "仅可变字体"
                checked: Backend.variableOnly
                onTriggered: Backend.variableOnly = !Backend.variableOnly
            }
            FilterOptionRow {
                label: "仅可启停字体"
                checked: Backend.toggleableOnly
                onTriggered: Backend.toggleableOnly = !Backend.toggleableOnly
            }
            FilterOptionRow {
                label: "仅损坏 / 不完整字体"
                checked: Backend.incompleteOnly
                onTriggered: Backend.incompleteOnly = !Backend.incompleteOnly
            }
        }
        }

        ScrollBar {
            id: vScroll
            parent: popBody
            anchors.top: popBody.top
            anchors.bottom: popBody.bottom
            anchors.right: popBody.right
            anchors.topMargin: Theme.dp(2)
            anchors.bottomMargin: Theme.dp(2)
            width: Theme.dp(4)
            padding: 0
            policy: ScrollBar.AsNeeded
            visible: flick.contentHeight > flick.height + 1

            contentItem: Rectangle {
                implicitWidth: Theme.dp(4)
                radius: width / 2
                color: vScroll.pressed ? Theme.textSecondary : Theme.borderHover
            }
            background: Item {}
        }
    }
}
