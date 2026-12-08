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

    readonly property var allCommands: [
        { cmdId: "view:grid", title: "切换到卡片网格视图", hint: "1", category: "视图" },
        { cmdId: "view:list", title: "切换到紧凑列表视图", hint: "2", category: "视图" },
        { cmdId: "view:specimen", title: "切换到 4K 样张墙", hint: "3", category: "视图" },
        { cmdId: "nav:all", title: "浏览全部本地字体", hint: "", category: "导航" },
        { cmdId: "nav:active", title: "仅看已启用字体", hint: "", category: "导航" },
        { cmdId: "nav:favorites", title: "查看收藏字体", hint: "", category: "导航" },
        { cmdId: "nav:variable", title: "筛选可变字体 (Variable)", hint: "", category: "导航" },
        { cmdId: "nav:online", title: "浏览在线字体库 (Google Fonts)", hint: "", category: "导航" },
        { cmdId: "nav:trash", title: "打开回收站", hint: "", category: "导航" },
        { cmdId: "open:compare", title: "打开多字族并排对比", hint: "Ctrl+Shift+C", category: "工具" },
        { cmdId: "open:duplicates", title: "字体重复检测与清理", hint: "Ctrl+Shift+D", category: "工具" },
        { cmdId: "open:quickbar", title: "打开速览选字浮窗 (QuickBar)", hint: "Alt+`", category: "工具" },
        { cmdId: "open:settings", title: "打开设置与字库管理", hint: "Ctrl+,", category: "设置" },
        { cmdId: "open:shortcuts", title: "查看快捷键说明", hint: "?", category: "帮助" },
        { cmdId: "action:rescan", title: "重新扫描本地字体库", hint: "F5", category: "字库" },
        { cmdId: "action:theme", title: "切换深色 / 浅色外观", hint: "", category: "外观" },
        { cmdId: "action:openLibrary", title: "在资源管理器中打开字体库目录", hint: "", category: "字库" },
        { cmdId: "action:clearCache", title: "清理预览缓存并释放 GPU 显存", hint: "", category: "性能" }
    ]

    function rebuildFiltered() {
        var q = query.trim().toLowerCase(), out = []
        for (var i = 0; i < allCommands.length; ++i) {
            var it = allCommands[i]
            if (!q || it.title.toLowerCase().indexOf(q) >= 0 || it.category.toLowerCase().indexOf(q) >= 0 || it.cmdId.toLowerCase().indexOf(q) >= 0)
                out.push({ cmdId: it.cmdId, title: it.title, hint: it.hint, category: it.category, arg: "" })
        }
        if (q.length >= 1) {
            var names = Backend.familyModel.allFilteredNames(), added = 0
            for (var j = 0; j < names.length && added < 10; ++j)
                if (names[j].toLowerCase().indexOf(q) >= 0) { out.push({ cmdId: "family:open", title: names[j], hint: "打开详情", category: "字族", arg: names[j] }); added += 1 }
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
        anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: Theme.dp(84)
        width: Math.min(parent.width - Theme.dp(40), Theme.dp(560)); height: Math.min(parent.height - Theme.dp(140), Theme.dp(460))
        radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.hairline(); border.color: Theme.borderHover
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; spacing: 0

            Item {
                Layout.fillWidth: true; height: Theme.dp(46)
                TextInput {
                    id: cmdInput; anchors.fill: parent; anchors.leftMargin: Theme.dp(16); anchors.rightMargin: Theme.dp(16); verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(14); clip: true
                    onTextChanged: { palette.query = text; palette.rebuildFiltered() }
                    Keys.onEscapePressed: palette.closeRequested()
                    Keys.onReturnPressed: palette.executeCurrent()
                    Keys.onEnterPressed: palette.executeCurrent()
                    Keys.onDownPressed: if (palette.filteredItems.length > 0) palette.currentIdx = (palette.currentIdx + 1) % palette.filteredItems.length
                    Keys.onUpPressed: if (palette.filteredItems.length > 0) palette.currentIdx = (palette.currentIdx - 1 + palette.filteredItems.length) % palette.filteredItems.length
                    Text { visible: !cmdInput.text; anchors.verticalCenter: parent.verticalCenter; text: "输入命令或字族名... (↑↓ 选择 · Enter 执行 · Esc 关闭)"; color: Theme.textTertiary; font: cmdInput.font }
                }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Theme.hairline(); color: Theme.border }
            }

            ListView {
                id: cmdList; Layout.fillWidth: true; Layout.fillHeight: true; anchors.margins: Theme.dp(6); clip: true
                model: palette.filteredItems; currentIndex: palette.currentIdx
                ScrollBar.vertical: UiScrollBar {}
                delegate: Rectangle {
                    id: cmdRow; required property int index; required property var modelData
                    width: cmdList.width; height: Theme.dp(36)
                    color: index === palette.currentIdx ? Theme.e3 : (rowMa.containsMouse ? Theme.e2 : "transparent")
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Theme.dp(14); anchors.rightMargin: Theme.dp(14); spacing: Theme.dp(10)
                        Rectangle {
                            implicitHeight: Theme.dp(18); implicitWidth: catTxt.implicitWidth + Theme.dp(10); Layout.alignment: Qt.AlignVCenter; radius: Theme.dp(4); color: Theme.e2
                            Text { id: catTxt; anchors.centerIn: parent; text: cmdRow.modelData.category; color: Theme.textTertiary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9) }
                        }
                        Text { text: cmdRow.modelData.title; color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(12); elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { visible: cmdRow.modelData.hint !== ""; text: cmdRow.modelData.hint; color: Theme.textTertiary; font.family: Theme.fontMono; font.pixelSize: Theme.fs(10) }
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
