import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Faithful vertical filter popover matching original FontManager's FilterMenu.
Popup {
    id: popup
    property var hostWindow: null
    property string activeSubKind: "" // "" | "tag" | "collection" | "snapshot"

    width: Theme.dp(188)
    height: Math.min(Theme.dp(480), Math.max(Theme.dp(240), (hostWindow ? hostWindow.height - Theme.dp(130) : Theme.dp(480))))
    topPadding: Theme.dp(4); bottomPadding: Theme.dp(4); leftPadding: Theme.dp(4); rightPadding: Theme.dp(2)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onVisibleChanged: if (!visible) activeSubKind = ""

    background: Rectangle { radius: Theme.radius; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover }

    component MenuSep: Rectangle { width: menuCol.width - Theme.dp(12); x: Theme.dp(6); height: Theme.hairline(); color: Theme.border }
    component SectionHeading: Item {
        property string title: ""
        width: menuCol.width; height: Theme.dp(22)
        Text { anchors.left: parent.left; anchors.leftMargin: Theme.dp(10); anchors.bottom: parent.bottom; anchors.bottomMargin: Theme.dp(2); text: parent.title; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); font.weight: Font.DemiBold }
    }
    component OptionRow: Rectangle {
        id: optRow
        property string label: ""
        property bool checked: false
        signal triggered()
        width: menuCol.width; height: Theme.dp(28); radius: Theme.dp(4); color: rMa.containsMouse ? Theme.e2 : "transparent"
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
            Text { text: optRow.label; color: optRow.checked ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: optRow.checked ? Font.Medium : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true }
            LucideIcon { visible: optRow.checked; name: "check"; size: Theme.dp(13); strokeWidth: 2.0; color: Theme.accent }
        }
        MouseArea { id: rMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: optRow.triggered() }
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
        width: menuCol.width; spacing: Theme.dp(1)

        Rectangle {
            width: acc.width; height: Theme.dp(28); radius: Theme.dp(4); color: (acc.open || hMa.containsMouse) ? Theme.e2 : "transparent"
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                Text { text: acc.title; color: acc.open ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); Layout.fillWidth: true }
                Rectangle {
                    visible: acc.badge > 0; implicitWidth: Theme.dp(16); implicitHeight: Theme.dp(16); radius: implicitHeight / 2; color: Theme.e3
                    Text { anchors.centerIn: parent; text: acc.badge.toString(); color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                }
                LucideIcon { name: acc.open ? "chevron-down" : "chevron-right"; size: Theme.dp(12); color: Theme.textTertiary }
            }
            MouseArea { id: hMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: popup.activeSubKind = acc.open ? "" : acc.kind }
        }
        Repeater {
            model: acc.open ? acc.items : []
            delegate: Rectangle {
                id: subRow; required property var modelData
                readonly property bool isOn: Backend.navMode === (acc.kind + ":" + modelData.name)
                width: acc.width - Theme.dp(10); x: Theme.dp(10); height: Theme.dp(26); radius: Theme.dp(4); color: sMa.containsMouse ? Theme.e2 : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(8); spacing: Theme.dp(6)
                    LucideIcon { name: acc.iconName; size: Theme.dp(11); color: (acc.kind === "tag" && subRow.modelData.color) ? Theme.tagColorHex(subRow.modelData.color) : Theme.textTertiary }
                    Text { text: subRow.modelData.name; color: subRow.isOn ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { text: String(subRow.modelData.count); color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                    LucideIcon { visible: subRow.isOn; name: "check"; size: Theme.dp(12); strokeWidth: 2.0; color: Theme.accent }
                }
                MouseArea { id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.navMode = subRow.isOn ? "all" : (acc.kind + ":" + subRow.modelData.name) }
            }
        }
    }

    contentItem: Item {
        id: popBody
        Flickable {
            id: flick
            anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
            anchors.rightMargin: vScroll.visible ? (vScroll.width + Theme.dp(2)) : Theme.dp(2)
            clip: true; contentWidth: width; contentHeight: menuCol.implicitHeight + Theme.dp(2); boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: vScroll

            Column {
                id: menuCol; width: flick.width; spacing: Theme.dp(1)

                Rectangle {
                    visible: Backend.activeFilterCount > 0; width: menuCol.width; height: Theme.dp(28); radius: Theme.dp(4); color: rstMa.containsMouse ? Theme.e2 : Theme.e1
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(10); anchors.rightMargin: Theme.dp(10); spacing: Theme.dp(6)
                        LucideIcon { name: "rotate-ccw"; size: Theme.dp(12); color: Theme.blueAccent }
                        Text { text: "清除全部筛选 (" + Backend.activeFilterCount + ")"; color: Theme.blueAccent; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium; Layout.fillWidth: true }
                    }
                    MouseArea { id: rstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.resetAllFilters() }
                }

                SectionHeading { title: "评分" }
                Item {
                    width: menuCol.width; height: Theme.dp(30)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(6); anchors.rightMargin: Theme.dp(4); spacing: Theme.dp(2)
                        UiBtn { label: "不限"; btnHeight: 22; hPad: 6; fontSize: 11; active: Backend.ratingFilter === 0; ghost: Backend.ratingFilter !== 0; onClicked: Backend.ratingFilter = 0 }
                        Item { Layout.fillWidth: true }
                        Repeater {
                            model: 5
                            delegate: Rectangle {
                                id: stBtn; readonly property int starN: index + 1; readonly property bool lit: starN <= Backend.ratingFilter
                                implicitWidth: Theme.dp(20); implicitHeight: Theme.dp(22); radius: Theme.dp(4); color: stMa.containsMouse ? Theme.e2 : "transparent"
                                LucideIcon { anchors.centerIn: parent; name: "star"; size: Theme.dp(13); filled: stBtn.lit; color: stBtn.lit ? Theme.starAmber : Theme.textTertiary }
                                MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.ratingFilter = (Backend.ratingFilter === stBtn.starN ? 0 : stBtn.starN) }
                            }
                        }
                    }
                }

                MenuSep { visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0 }
                SectionHeading { visible: Backend.tagList.length > 0 || Backend.collectionList.length > 0 || Backend.snapshotList.length > 0; title: "范围" }
                ScopeAccordion { title: "标签"; kind: "tag"; iconName: "tag"; items: Backend.tagList }
                ScopeAccordion { title: "分组"; kind: "collection"; iconName: "folder-open"; items: Backend.collectionList }
                ScopeAccordion { title: "快照"; kind: "snapshot"; iconName: "camera"; items: Backend.snapshotList }

                MenuSep {}
                SectionHeading { title: "显示" }
                OptionRow { label: "全部字体"; checked: Backend.activeFilterCount === 0; onTriggered: Backend.resetAllFilters() }
                OptionRow { label: "仅系统字体"; checked: Backend.sourceFilter === "system"; onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "system" ? "" : "system") }
                OptionRow { label: "仅用户字体"; checked: Backend.sourceFilter === "user"; onTriggered: Backend.sourceFilter = (Backend.sourceFilter === "user" ? "" : "user") }

                MenuSep {}
                SectionHeading { title: "版权" }
                Repeater {
                    model: [{ k: "free_commercial", l: "商用免费" }, { k: "free_personal", l: "个人免费" }, { k: "paid", l: "商业收费" }, { k: "timelimited", l: "限时 / 已购" }, { k: "unknown", l: "版权未知" }]
                    delegate: OptionRow { required property var modelData; label: modelData.l; checked: Backend.copyrightFilter === modelData.k; onTriggered: Backend.copyrightFilter = (Backend.copyrightFilter === modelData.k ? "" : modelData.k) }
                }

                MenuSep {}
                SectionHeading { title: "语言 / 文字支持" }
                Repeater {
                    model: [{ k: "han", l: "中文（汉字）" }, { k: "latin", l: "拉丁字母" }, { k: "kana", l: "日文（假名）" }, { k: "korean", l: "韩文" }, { k: "cyrillic", l: "西里尔字母" }, { k: "greek", l: "希腊字母" }, { k: "arabic", l: "阿拉伯文" }, { k: "hebrew", l: "希伯来文" }, { k: "devanagari", l: "天城文" }, { k: "thai", l: "泰文" }, { k: "vietnamese", l: "越南文" }]
                    delegate: OptionRow { required property var modelData; label: modelData.l; checked: Backend.scriptFilter === modelData.k; onTriggered: Backend.scriptFilter = (Backend.scriptFilter === modelData.k ? "" : modelData.k) }
                }

                MenuSep {}
                SectionHeading { title: "文件格式" }
                Repeater {
                    model: [{ k: "otf", l: "OpenType (.otf)" }, { k: "ttf", l: "TrueType (.ttf)" }, { k: "woff", l: "WOFF (.woff)" }, { k: "woff2", l: "WOFF2 (.woff2)" }]
                    delegate: OptionRow { required property var modelData; label: modelData.l; checked: Backend.formatFilter === modelData.k; onTriggered: Backend.formatFilter = (Backend.formatFilter === modelData.k ? "" : modelData.k) }
                }

                MenuSep {}
                SectionHeading { title: "排版特性" }
                Repeater {
                    model: [{ k: "swsh", l: "花体装饰 (swsh)" }, { k: "salt", l: "风格替换 (salt)" }, { k: "dlig", l: "可选连字 (dlig)" }, { k: "smcp", l: "小型大写 (smcp)" }, { k: "onum", l: "旧式数字 (onum)" }, { k: "frac", l: "斜杠分数 (frac)" }]
                    delegate: OptionRow { required property var modelData; label: modelData.l; checked: Backend.featureFilter === modelData.k; onTriggered: Backend.featureFilter = (Backend.featureFilter === modelData.k ? "" : modelData.k) }
                }

                MenuSep {}
                SectionHeading { title: "包含字符" }
                Item {
                    width: menuCol.width; height: Theme.dp(36)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(8); anchors.rightMargin: Theme.dp(6); spacing: Theme.dp(6)
                        Rectangle {
                            implicitWidth: Theme.dp(36); implicitHeight: Theme.dp(26); radius: Theme.dp(5); color: Theme.e1; border.width: Theme.hairline(); border.color: charIn.activeFocus ? Theme.accent : Theme.borderHover
                            TextInput {
                                id: charIn; anchors.fill: parent; horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); maximumLength: 2
                                text: Backend.charFilter; onTextChanged: if (Backend.charFilter !== text) Backend.charFilter = text
                                Text { visible: !charIn.text; anchors.centerIn: parent; text: "字"; color: Theme.textDisabled; font: charIn.font }
                            }
                        }
                        Text {
                            text: Backend.charFilter.length > 0 ? ("U+" + Backend.charFilter.codePointAt(0).toString(16).toUpperCase().padStart(4, "0")) : "输入单个字符"
                            color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(10); elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        UiBtn { visible: Backend.charFilter.length > 0; iconName: "x"; iconSize: 12; btnHeight: 20; hPad: 2; ghost: true; onClicked: { charIn.text = ""; Backend.charFilter = "" } }
                    }
                }

                MenuSep {}
                OptionRow { label: "仅可变字体"; checked: Backend.variableOnly; onTriggered: Backend.variableOnly = !Backend.variableOnly }
                OptionRow { label: "仅可启停字体"; checked: Backend.toggleableOnly; onTriggered: Backend.toggleableOnly = !Backend.toggleableOnly }
                OptionRow { label: "仅损坏 / 不完整字体"; checked: Backend.incompleteOnly; onTriggered: Backend.incompleteOnly = !Backend.incompleteOnly }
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
