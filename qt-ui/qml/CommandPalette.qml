import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: palette
    color: Theme.scrim

    signal closeRequested()
    signal runAction(string actionId, string arg)

    property string query: ""
    property int currentIdx: 0
    property var filteredItems: []

    readonly property var allCommands: {
        var _r = Theme.localeRev
        var cView = Theme.t("qt.pal.catView", "视图")
        var cNav = Theme.t("qt.pal.catNav", "导航")
        var cTools = Theme.t("qt.pal.catTools", "工具")
        var cSet = Theme.t("settings.title", "设置")
        var cLib = Theme.t("side.library", "字体库")
        var cApp = Theme.t("settings.appearance", "外观")
        var cPerf = Theme.t("qt.pal.catPerf", "性能")
        return [
            { cmdId: "view:grid", title: Theme.t("palette.viewGrid", "以网格视图显示"), hint: "", category: cView },
            { cmdId: "view:list", title: Theme.t("palette.viewList", "以列表视图显示"), hint: "", category: cView },
            { cmdId: "view:specimen", title: Theme.t("palette.viewSpecimen", "以样张视图显示"), hint: "", category: cView },
            { cmdId: "nav:all", title: Theme.t("palette.goLibrary", "前往字体库"), hint: "", category: cNav },
            { cmdId: "nav:active", title: Theme.t("palette.goActivated", "转到已启用"), hint: "", category: cNav },
            { cmdId: "nav:favorites", title: Theme.t("palette.goFavorites", "前往收藏"), hint: "", category: cNav },
            { cmdId: "nav:variable", title: Theme.t("qt.side.variable", "可变字体"), hint: "", category: cNav },
            { cmdId: "nav:online", title: Theme.t("settings.online", "在线字体浏览器"), hint: "", category: cNav },
            { cmdId: "nav:trash", title: Theme.t("palette.goTrash", "前往回收站"), hint: "", category: cNav },
            { cmdId: "open:compare", title: Theme.t("qt.sc.compare", "打开多字族并排对比"), hint: "Ctrl+Shift+C", category: cTools },
            { cmdId: "open:duplicates", title: Theme.t("qt.dup.title", "字体重复检测与清理"), hint: "Ctrl+Shift+D", category: cTools },
            { cmdId: "open:docFonts", title: Theme.t("qt.doc.title", "设计文档字体检测与替换"), hint: "Ctrl+Shift+P", category: cTools },
            { cmdId: "open:quickbar", title: Theme.t("qt.sc.quickbar", "打开速览选字浮窗 (QuickBar)"), hint: Backend.quickbarHotkey, category: cTools },
            { cmdId: "open:settings", title: Theme.t("palette.settings", "打开设置"), hint: "Ctrl+,", category: cSet },
            { cmdId: "open:shortcuts", title: Theme.t("palette.shortcuts", "键盘快捷键"), hint: "F1", category: cTools },
            { cmdId: "action:rescan", title: Theme.t("palette.rescan", "重新扫描字体文件夹"), hint: "F5", category: cLib },
            { cmdId: "action:theme", title: Theme.t("qt.pal.toggleTheme", "切换深色 / 浅色外观"), hint: "", category: cApp },
            { cmdId: "action:openLibrary", title: Theme.t("qt.pal.openLibDir", "在资源管理器中打开字体库目录"), hint: "", category: cLib },
            { cmdId: "action:clearCache", title: Theme.t("qt.pal.clearCache", "清理预览缓存并释放 GPU 显存"), hint: "", category: cPerf }
        ]
    }
    onAllCommandsChanged: rebuildFiltered()

    function rebuildFiltered() {
        var q = query.trim().toLowerCase(), out = []
        for (var i = 0; i < allCommands.length; ++i) {
            var it = allCommands[i]
            if (!q || it.title.toLowerCase().indexOf(q) >= 0 || it.category.toLowerCase().indexOf(q) >= 0 || it.cmdId.toLowerCase().indexOf(q) >= 0)
                out.push({ cmdId: it.cmdId, title: it.title, hint: it.hint, category: it.category, arg: "" })
        }
        if (q.length >= 1) {
            var names = Backend.filteredFamilyNames(), added = 0
            for (var j = 0; j < names.length && added < 10; ++j)
                if (names[j].toLowerCase().indexOf(q) >= 0) { out.push({ cmdId: "family:open", title: names[j], hint: "", category: Theme.t("search.kind.family", "字体"), arg: names[j] }); added += 1 }
        }
        filteredItems = out; currentIdx = 0
    }
    function executeCurrent() {
        if (filteredItems.length === 0) return
        var it = filteredItems[Math.max(0, Math.min(currentIdx, filteredItems.length - 1))]
        palette.closeRequested(); palette.runAction(it.cmdId, it.arg)
    }

    Component.onCompleted: { rebuildFiltered(); cmdInput.forceActiveFocus() }
    MouseArea { anchors.fill: parent; onClicked: palette.closeRequested() }

    Rectangle {
        id: palCard
        anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: Theme.dp(76)
        width: Math.min(parent.width - Theme.dp(40), Theme.dp(560)); height: Math.min(parent.height - Theme.dp(136), Theme.dp(460))
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent }

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: palCard.radius; anchors.rightMargin: palCard.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(6); anchors.bottomMargin: -Theme.dp(12)
            anchors.leftMargin: Theme.dp(4); anchors.rightMargin: Theme.dp(4)
            radius: palCard.radius; color: Theme.shadowSoft
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(5)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: palCard.radius; color: Theme.shadowDeep
        }

        ColumnLayout {
            anchors.fill: parent; spacing: 0

            Item {
                Layout.fillWidth: true; height: Theme.dp(46)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                    LucideIcon { name: "search"; size: Theme.dp(15); color: Theme.focusBlue; Layout.alignment: Qt.AlignVCenter }
                    TextInput {
                        id: cmdInput; Layout.fillWidth: true; Layout.fillHeight: true; verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary; selectionColor: Theme.focusBlueSoft; selectedTextColor: Theme.textPrimary
                        font.family: Theme.fontUi; font.pixelSize: Theme.fs(13.5); clip: true
                        onTextChanged: { palette.query = text; palette.rebuildFiltered() }
                        Keys.onEscapePressed: palette.closeRequested()
                        Keys.onReturnPressed: palette.executeCurrent()
                        Keys.onEnterPressed: palette.executeCurrent()
                        Keys.onDownPressed: if (palette.filteredItems.length > 0) palette.currentIdx = (palette.currentIdx + 1) % palette.filteredItems.length
                        Keys.onUpPressed: if (palette.filteredItems.length > 0) palette.currentIdx = (palette.currentIdx - 1 + palette.filteredItems.length) % palette.filteredItems.length
                        Text { visible: !cmdInput.text; anchors.verticalCenter: parent.verticalCenter; text: Theme.t("qt.pal.placeholder", "输入命令或字族名... (↑↓ 选择 · Enter 执行 · Esc 关闭)"); color: Theme.textTertiary; font: cmdInput.font }
                    }
                    Rectangle {
                        implicitHeight: Theme.dp(20); implicitWidth: escCapTxt.implicitWidth + Theme.dp(10); radius: Theme.radiusXs
                        color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.border; Layout.alignment: Qt.AlignVCenter
                        Text { id: escCapTxt; anchors.centerIn: parent; text: "ESC"; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9) }
                    }
                }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }
            }

            ListView {
                id: cmdList; Layout.fillWidth: true; Layout.fillHeight: true; Layout.margins: Theme.dp(6); clip: true; spacing: Theme.dp(2)
                model: palette.filteredItems; currentIndex: palette.currentIdx
                ScrollBar.vertical: UiScrollBar {}
                delegate: Rectangle {
                    id: cmdRow; required property int index; required property var modelData
                    readonly property bool isCur: index === palette.currentIdx
                    width: cmdList.width; height: Theme.dp(36); radius: Theme.radiusSm
                    color: isCur ? Theme.focusBlueSoft : (rowMa.containsMouse ? Theme.e2 : "transparent")
                    border.width: isCur ? Theme.hairline() : 0; border.color: Theme.focusBlueBorder
                    Rectangle {
                        visible: cmdRow.isCur
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Theme.dp(2)
                        width: Theme.dp(2.5); height: Theme.dp(16); radius: Theme.dp(1.25); color: Theme.focusBlue
                    }
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(12); anchors.rightMargin: Theme.dp(12); spacing: Theme.dp(10)
                        Rectangle {
                            implicitHeight: Theme.dp(19); implicitWidth: catTxt.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                            color: cmdRow.isCur ? Theme.focusBlueSoftHover : Theme.e2
                            Text { id: catTxt; anchors.centerIn: parent; text: cmdRow.modelData.category; color: cmdRow.isCur ? Theme.focusBlue : Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9.5); font.weight: Font.Medium }
                        }
                        Text { text: cmdRow.modelData.title; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); font.weight: cmdRow.isCur ? Font.Medium : Font.Normal; elide: Text.ElideRight; Layout.fillWidth: true }
                        Rectangle {
                            visible: cmdRow.modelData.hint !== ""
                            implicitHeight: Theme.dp(20); implicitWidth: hintCapTxt.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.radiusXs
                            color: Theme.e2; border.width: Theme.hairline(); border.color: Theme.borderSubtle
                            Text { id: hintCapTxt; anchors.centerIn: parent; text: cmdRow.modelData.hint; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(9.5) }
                        }
                    }
                    MouseArea {
                        id: rowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: palette.currentIdx = cmdRow.index
                        onClicked: { palette.currentIdx = cmdRow.index; palette.executeCurrent() }
                    }
                }
            }
        }
    }
}
