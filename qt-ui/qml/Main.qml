import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: !Backend.startMinimized
    width: 1400
    height: 880
    minimumWidth: 820
    minimumHeight: 600
    title: "FontManager"
    color: Theme.canvas

    property string selectedFamily: ""
    property bool compareOpen: false
    property bool paletteOpen: false
    property bool settingsOpen: false
    property bool quickBarOpen: false
    property bool shortcutsOpen: false
    property bool duplicateOpen: false
    property bool standaloneQuickBarOpen: false
    property bool quitting: false
    property int detailWidthDp: Backend.detailPanelWidth
    property bool detailResizing: false
    property int sidebarWidthDp: Backend.sidebarWidth
    property bool sidebarResizing: false
    property bool trayHintShown: false

    readonly property bool isBrowsableNav:
        Backend.navMode !== "trash" && Backend.navMode !== "online" && Backend.navMode !== "about"

    onClosing: function(close) {
        if (!win.quitting && Backend.closeToTray) {
            close.accepted = false
            win.closeAllOverlays()
            win.hide()
            Backend.clearPreviewCache()
            WinHelper.releaseGpuResources(win)
            WinHelper.trimProcessMemory()
            if (!win.trayHintShown) {
                win.trayHintShown = true
                TrayManager.showTrayNotice(
                    "FontManager 已最小化到托盘",
                    "按 " + Backend.quickbarHotkey + " 可随时在任意软件中呼出速览选字。")
            }
        } else {
            win.standaloneQuickBarOpen = false
            Qt.quit()
        }
    }

    function closeAllOverlays() {
        compareOpen = false
        paletteOpen = false
        settingsOpen = false
        quickBarOpen = false
        shortcutsOpen = false
        duplicateOpen = false
    }

    function adjustPreviewSize(delta) {
        var minSz = topBar.viewMode === "specimen" ? 8 : 14
        topBar.previewSize = Math.max(minSz, Math.min(96, topBar.previewSize + delta))
    }

    function openFamilyContextMenu(famName, gx, gy) {
        var meta = Backend.familyDetailMeta(famName)
        var faces = Backend.familyFaces(famName)
        var lead = (faces && faces.length > 0) ? faces[0] : null
        var isSys = lead && lead.source === "system"
        var anyAct = false
        for (var i = 0; i < faces.length; ++i) {
            if (faces[i].active) { anyAct = true; break }
        }
        var inCmp = Backend.isInCompare(famName)
        var items = [
            { kind: "heading", label: famName },
            { label: anyAct ? "停用字族" : "启用字族", actionId: "fam:toggleActive", arg: { name: famName, next: !anyAct }, disabled: isSys },
            { label: "临时启用（关闭软件自动停用）", actionId: "fam:session", arg: famName, disabled: isSys },
            { kind: "separator" },
            { label: meta.favorite ? "取消收藏" : "加入收藏", actionId: "fam:fav", arg: { name: famName, next: !meta.favorite } },
            { label: inCmp ? "移出对比" : "加入多字族对比", actionId: "fam:compare", arg: famName },
            { kind: "separator" },
            { label: "套用到 Photoshop", actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "photoshop" }, disabled: !lead },
            { label: "套用到 Illustrator", actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "illustrator" }, disabled: !lead },
            { label: "套用到 CorelDRAW", actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "coreldraw" }, disabled: !lead },
            { kind: "separator" },
            { label: "复制字族名", actionId: "fam:copyName", arg: famName },
            { label: "复制 PostScript 名", actionId: "fam:copyPs", arg: lead ? lead.postscriptName : "", disabled: !lead || !lead.postscriptName },
            { label: "在资源管理器中定位", actionId: "fam:reveal", arg: lead ? lead.path : "", disabled: !lead },
            { label: "导出字体包 (ZIP)...", actionId: "fam:exportZip", arg: famName },
            { kind: "separator" },
            { label: "移入回收站", actionId: "fam:trash", arg: famName, danger: true, disabled: isSys }
        ]
        ctxMenu.openAt(gx, gy, items)
    }

    function openSnapshotContextMenu(name, gx, gy) {
        ctxMenu.openAt(gx, gy, [
            { kind: "heading", label: "快照 · " + name },
            { label: "切换到此快照", actionId: "snap:switch", arg: name },
            { label: "合并到当前启用", actionId: "snap:merge", arg: name },
            { label: "+ 补入当前启用的字体", actionId: "snap:addActive", arg: name },
            { label: "导出快照 (.S-FontManager)...", actionId: "snap:export", arg: name },
            { kind: "separator" },
            { label: "清空快照", actionId: "snap:clear", arg: name, danger: true },
            { label: "删除快照", actionId: "snap:delete", arg: name, danger: true }
        ])
    }

    function openCollectionContextMenu(name, gx, gy) {
        ctxMenu.openAt(gx, gy, [
            { kind: "heading", label: "分组 · " + name },
            { label: "切换到此分组", actionId: "col:switch", arg: name },
            { label: "合并到当前启用", actionId: "col:merge", arg: name },
            { label: "从分组创建快照", actionId: "col:toSnap", arg: name },
            { kind: "separator" },
            { label: "删除分组", actionId: "col:delete", arg: name, danger: true }
        ])
    }

    function openTagContextMenu(tagName, colorKey, groupName, gx, gy) {
        var palette = [
            { k: "gray", l: "高级灰" }, { k: "red", l: "绯红" }, { k: "orange", l: "橙橘" },
            { k: "amber", l: "琥珀" }, { k: "green", l: "翠绿" }, { k: "teal", l: "青碧" },
            { k: "blue", l: "蔚蓝" }, { k: "indigo", l: "靛青" }, { k: "violet", l: "紫罗兰" },
            { k: "pink", l: "粉玫" }
        ]
        var items = [{ kind: "heading", label: "标签 · #" + tagName }]
        for (var i = 0; i < palette.length; ++i) {
            items.push({
                label: "颜色：" + palette[i].l,
                dotColor: Theme.tagColorHex(palette[i].k),
                checked: colorKey === palette[i].k,
                actionId: "tag:color",
                arg: { tag: tagName, color: palette[i].k }
            })
        }
        items.push({ kind: "separator" })
        items.push({ label: "从所有字体移除此标签", actionId: "tag:delete", arg: tagName, danger: true })
        ctxMenu.openAt(gx, gy, items)
    }

    function handleContextAction(actionId, arg) {
        if (actionId === "fam:toggleActive") Backend.toggleFamilyActive(arg.name, arg.next)
        else if (actionId === "fam:session") Backend.activateFamiliesSession([arg])
        else if (actionId === "fam:fav") Backend.toggleFavorite(arg.name, arg.next)
        else if (actionId === "fam:compare") Backend.toggleCompare(arg)
        else if (actionId === "fam:applyApp") Backend.applyFaceToApp(arg.faceId, arg.app)
        else if (actionId === "fam:copyName") Backend.copyText(arg, "已复制字族名：" + arg)
        else if (actionId === "fam:copyPs") Backend.copyText(arg, "已复制 PostScript 名：" + arg)
        else if (actionId === "fam:reveal") WinHelper.openPathInExplorer(arg)
        else if (actionId === "fam:exportZip") {
            var dst = WinHelper.pickSaveFile(win, "导出字体包", arg + ".zip", "ZIP (*.zip)", "*.zip")
            if (dst) Backend.exportFamilyZip(arg, dst)
        }
        else if (actionId === "fam:trash") {
            confirmDlg.ask("移入回收站", "确定将字族「" + arg + "」移入回收站吗？", "移入回收站", true, function() {
                if (win.selectedFamily === arg) win.selectedFamily = ""
                Backend.trashFamilies([arg])
            })
        }
        else if (actionId === "snap:switch") Backend.applySnapshot(arg, false)
        else if (actionId === "snap:merge") Backend.applySnapshot(arg, true)
        else if (actionId === "snap:addActive") Backend.addActiveToSnapshot(arg)
        else if (actionId === "snap:export") {
            var sdst = WinHelper.pickSaveFile(win, "导出快照", "FontManager_" + arg + ".S-FontManager", "Snapshot (*.S-FontManager)", "*.S-FontManager")
            if (sdst) Backend.exportSnapshotFile(arg, sdst)
        }
        else if (actionId === "snap:clear") {
            confirmDlg.ask("清空快照", "确定清空快照「" + arg + "」吗？", "清空", true, function() { Backend.clearSnapshot(arg) })
        }
        else if (actionId === "snap:delete") {
            confirmDlg.ask("删除快照", "确定删除快照「" + arg + "」吗？", "删除", true, function() {
                Backend.deleteSnapshot(arg)
                if (Backend.navMode === "snapshot:" + arg) Backend.navMode = "all"
            })
        }
        else if (actionId === "col:switch") Backend.applyCollection(arg, false)
        else if (actionId === "col:merge") Backend.applyCollection(arg, true)
        else if (actionId === "col:toSnap") Backend.createSnapshotFromCollection(arg, arg)
        else if (actionId === "col:delete") {
            confirmDlg.ask("删除分组", "确定删除分组「" + arg + "」吗？字体文件本身不会被删除。", "删除", true, function() {
                Backend.deleteCollection(arg)
                if (Backend.navMode === "collection:" + arg) Backend.navMode = "all"
            })
        }
        else if (actionId === "tag:color") Backend.setTagColor(arg.tag, arg.color)
        else if (actionId === "tag:delete") {
            confirmDlg.ask("删除标签", "确定从所有字体中移除标签「#" + arg + "」吗？", "全部移除", true, function() {
                Backend.deleteTag(arg)
            })
        }
    }

    function dispatchCommand(cmdId, arg) {
        if (cmdId === "view:grid") { Backend.navMode = "all"; topBar.viewMode = "grid"; topBar.multiColumn = false }
        else if (cmdId === "view:list") { Backend.navMode = "all"; topBar.viewMode = "list" }
        else if (cmdId === "view:specimen") { Backend.navMode = "all"; topBar.viewMode = "specimen" }
        else if (cmdId.indexOf("nav:") === 0) { Backend.navMode = cmdId.slice(4) }
        else if (cmdId === "open:compare") { closeAllOverlays(); compareOpen = true }
        else if (cmdId === "open:quickbar") { closeAllOverlays(); quickBarOpen = true }
        else if (cmdId === "open:settings") { closeAllOverlays(); settingsOpen = true }
        else if (cmdId === "open:shortcuts") { closeAllOverlays(); shortcutsOpen = true }
        else if (cmdId === "open:duplicates") { closeAllOverlays(); duplicateOpen = true }
        else if (cmdId === "action:rescan") { Backend.startScan() }
        else if (cmdId === "action:theme") { Backend.themePref = Theme.dark ? "light" : "dark" }
        else if (cmdId === "action:openLibrary") { WinHelper.openPathInExplorer(Backend.libraryDir) }
        else if (cmdId === "action:clearCache") {
            Backend.clearPreviewCache()
            WinHelper.releaseGpuResources(win)
        }
        else if (cmdId === "family:open" && arg) {
            if (!win.isBrowsableNav) Backend.navMode = "all"
            win.selectedFamily = arg
        }
    }

    // Global Keyboard Shortcuts
    Shortcut { sequence: "Ctrl+K"; onActivated: { var next = !win.paletteOpen; win.closeAllOverlays(); win.paletteOpen = next } }
    Shortcut { sequence: "Ctrl+Shift+C"; onActivated: { var next = !win.compareOpen; win.closeAllOverlays(); win.compareOpen = next } }
    Shortcut { sequence: "Ctrl+Shift+Q"; onActivated: { var next = !win.quickBarOpen; win.closeAllOverlays(); win.quickBarOpen = next } }
    Shortcut { sequence: "Ctrl+Shift+D"; onActivated: { var next = !win.duplicateOpen; win.closeAllOverlays(); win.duplicateOpen = next } }
    Shortcut { sequence: "Ctrl+,"; onActivated: { var next = !win.settingsOpen; win.closeAllOverlays(); win.settingsOpen = next } }
    Shortcut { sequence: "F5"; onActivated: Backend.startScan() }
    Shortcut { sequence: "F1"; onActivated: { var next = !win.shortcutsOpen; win.closeAllOverlays(); win.shortcutsOpen = next } }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: win.isBrowsableNav && !win.compareOpen && !win.paletteOpen && !win.settingsOpen && !win.quickBarOpen && !win.shortcutsOpen && !win.duplicateOpen && !confirmDlg.visible
        onActivated: Backend.selectAllFiltered()
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (confirmDlg.visible) confirmDlg.dismiss()
            else if (win.compareOpen || win.paletteOpen || win.settingsOpen || win.quickBarOpen || win.shortcutsOpen || win.duplicateOpen)
                win.closeAllOverlays()
            else if (win.selectedFamily !== "")
                win.selectedFamily = ""
            else if (Backend.selectionCount > 0)
                Backend.clearSelection()
        }
    }

    function syncDisplayMetrics() {
        if (Backend.themePref === "system") {
            Theme.dark = WinHelper.isSystemDarkTheme()
        } else {
            Theme.dark = Backend.themePref !== "light"
        }
        Theme.reduceMotion = Backend.reduceMotion
        Theme.dpr = WinHelper.monitorScaleFactor(win)
        Theme.uiScale = Backend.uiScalePref > 0.1
            ? Backend.uiScalePref
            : WinHelper.recommendedUiScale(win)
        WinHelper.applyNativeChrome(win, Theme.dark, true)
        WinHelper.applyFrameGlow(win, Backend.frameGlow, Theme.dark)
    }

    Component.onCompleted: Qt.callLater(syncDisplayMetrics)
    onScreenChanged: Qt.callLater(syncDisplayMetrics)

    Connections {
        target: Backend
        function onUiScalePrefChanged() { win.syncDisplayMetrics() }
        function onThemePrefChanged() { win.syncDisplayMetrics() }
        function onSettingsChanged() {
            win.syncDisplayMetrics()
            if (!win.detailResizing) win.detailWidthDp = Backend.detailPanelWidth
            if (!win.sidebarResizing) win.sidebarWidthDp = Backend.sidebarWidth
        }
        function onToast(msg, kind) { toastBanner.show(msg, kind) }
    }

    Connections {
        target: TrayManager
        function onShowMainWindowRequested() {
            win.show()
            win.raise()
            win.requestActivate()
        }
        function onToggleQuickBarRequested() {
            if (!Backend.quickbarHotkeyOpens && win.active && !win.standaloneQuickBarOpen) {
                return
            }
            win.standaloneQuickBarOpen = !win.standaloneQuickBarOpen
        }
        function onRescanRequested() { Backend.startScan() }
        function onTrimMemoryRequested() {
            Backend.clearPreviewCache()
            WinHelper.releaseGpuResources(win)
            WinHelper.trimProcessMemory()
        }
        function onQuitRequested() {
            win.quitting = true
            win.standaloneQuickBarOpen = false
            Qt.quit()
        }
    }

    // Root Layout
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Sidebar {
                hostWindow: win
                Layout.preferredWidth: Math.max(
                    Theme.dp(176),
                    Math.min(Theme.dp(win.sidebarWidthDp), Math.round(win.width * 0.42)))
                Layout.fillHeight: true
                onOpenSettings: { win.closeAllOverlays(); win.settingsOpen = true }
                onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
                onOpenShortcuts: { win.closeAllOverlays(); win.shortcutsOpen = true }
                onContextMenuForSnapshot: function(n, x, y) { win.openSnapshotContextMenu(n, x, y) }
                onContextMenuForCollection: function(n, x, y) { win.openCollectionContextMenu(n, x, y) }
                onContextMenuForTag: function(n, c, g, x, y) { win.openTagContextMenu(n, c, g, x, y) }
                onResizeStarted: win.sidebarResizing = true
                onResizeChanged: function(widthDp) { win.sidebarWidthDp = widthDp }
                onResizeCommitted: function(widthDp) {
                    win.sidebarResizing = false
                    win.sidebarWidthDp = widthDp
                    Backend.sidebarWidth = widthDp
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                TopBar {
                    id: topBar
                    hostWindow: win
                    visible: win.isBrowsableNav
                    Layout.fillWidth: true
                    onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                    onOpenQuickBar: { win.closeAllOverlays(); win.quickBarOpen = true }
                    onOpenPalette: { win.closeAllOverlays(); win.paletteOpen = true }
                    onOpenSettings: { win.closeAllOverlays(); win.settingsOpen = true }
                    onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
                }

                // Collection / Snapshot Contextual Action Bar
                CollectionSnapshotBar {
                    hostWindow: win
                    Layout.fillWidth: true
                    onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Loader {
                            id: mainViewLoader
                            anchors.fill: parent
                            sourceComponent: {
                                if (Backend.navMode === "trash") return trashComp
                                if (Backend.navMode === "online") return onlineComp
                                if (Backend.navMode === "about") return aboutComp
                                if (topBar.viewMode === "list") return listComp
                                if (topBar.viewMode === "specimen") return specimenComp
                                return gridComp
                            }
                        }

                        Component { id: trashComp; TrashView {} }
                        Component { id: onlineComp; OnlineView {} }
                        Component { id: aboutComp; AboutView {} }

                        Component {
                            id: gridComp
                            FontGridView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                multiColumn: topBar.multiColumn
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) { win.selectedFamily = (win.selectedFamily === name) ? "" : name }
                                onContextMenuRequested: function(name, gx, gy) { win.openFamilyContextMenu(name, gx, gy) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                            }
                        }

                        Component {
                            id: listComp
                            FontListView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) { win.selectedFamily = (win.selectedFamily === name) ? "" : name }
                                onContextMenuRequested: function(name, gx, gy) { win.openFamilyContextMenu(name, gx, gy) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                            }
                        }

                        Component {
                            id: specimenComp
                            SpecimenView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) { win.selectedFamily = (win.selectedFamily === name) ? "" : name }
                                onContextMenuRequested: function(name, gx, gy) { win.openFamilyContextMenu(name, gx, gy) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                            }
                        }

                        SelectionBar {
                            hostWindow: win
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Theme.dp(16)
                            z: 10
                            onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                        }
                    }

                    Loader {
                        id: detailLoader
                        active: win.isBrowsableNav && win.selectedFamily !== ""
                        visible: active
                        Layout.preferredWidth: active
                            ? Math.max(Theme.dp(280), Math.min(Theme.dp(win.detailWidthDp), Math.round(win.width * 0.62)))
                            : 0
                        Layout.fillHeight: true
                        sourceComponent: DetailPanel {
                            hostWindow: win
                            familyName: win.selectedFamily
                            sampleText: topBar.sampleText
                            onCloseRequested: win.selectedFamily = ""
                            onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                            onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                            onResizeStarted: win.detailResizing = true
                            onResizeChanged: function(widthDp) { win.detailWidthDp = widthDp }
                            onResizeCommitted: function(widthDp) {
                                win.detailResizing = false
                                win.detailWidthDp = widthDp
                                Backend.detailPanelWidth = widthDp
                            }
                        }
                    }
                }
            }
        }

        // Clean Bottom Status Bar
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Theme.dp(26)
            color: Theme.sidebarBg

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Theme.hairline()
                color: Theme.border
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(12)
                anchors.rightMargin: Theme.dp(12)
                spacing: Theme.dp(12)

                Text {
                    text: "显示 " + Backend.filteredFamilies + " / " + Backend.totalFamilies
                          + " 字族 (" + Backend.totalFaces + " 字面) · 已启用 " + Backend.activeFamilies
                          + (Backend.sessionFamilies > 0 ? (" · 临时 " + Backend.sessionFamilies) : "")
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                }

                Text {
                    visible: Backend.busy || Backend.scanning
                    text: Backend.scanning ? "正在扫描..." : "正在处理..."
                    color: Theme.starAmber
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: Backend.apiRunning
                    implicitHeight: Theme.dp(17)
                    implicitWidth: apiStatRow.implicitWidth + Theme.dp(10)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(4)
                    color: Theme.greenBg
                    RowLayout {
                        id: apiStatRow
                        anchors.centerIn: parent
                        spacing: Theme.dp(4)
                        Rectangle { implicitWidth: Theme.dp(5); implicitHeight: Theme.dp(5); Layout.alignment: Qt.AlignVCenter; radius: implicitWidth / 2; color: Theme.activeGreen }
                        Text { text: "API :" + Backend.apiPort; color: Theme.activeGreen; font.family: Theme.fontUi; font.pixelSize: Theme.fs(9); font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.closeAllOverlays(); win.settingsOpen = true } }
                }

                Rectangle {
                    visible: Backend.psRunning || Backend.aiRunning || Backend.cdrRunning
                    implicitHeight: Theme.dp(17)
                    implicitWidth: appsStatTxt.implicitWidth + Theme.dp(10)
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.dp(4)
                    color: Theme.blueBg
                    Text {
                        id: appsStatTxt
                        anchors.centerIn: parent
                        text: "就绪 " + (Backend.psRunning ? "PS " : "") + (Backend.aiRunning ? "AI " : "") + (Backend.cdrRunning ? "CDR" : "")
                        color: Theme.blueAccent
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(9)
                        font.weight: Font.Medium
                    }
                }

                Text {
                    text: "FreeType 微软雅黑 · DPR " + Theme.dpr.toFixed(2) + "x"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }

                Text {
                    text: "缓存 " + Backend.cacheMegabytes.toFixed(1) + " MB"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }

                Text {
                    text: "RSS " + Backend.rssMegabytes.toFixed(1) + " MB"
                    color: Theme.activeGreen
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }

                Text {
                    text: "清缓存"
                    color: clearMouse.containsMouse ? Theme.textPrimary : Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Backend.clearPreviewCache()
                            WinHelper.releaseGpuResources(win)
                            WinHelper.trimProcessMemory()
                        }
                    }
                }
            }
        }
    }

    // Floating Context Menu (Families / Snapshots / Collections / Tags)
    ContextMenuPopup {
        id: ctxMenu
        parent: win.contentItem
        z: 90
        onTriggered: function(actionId, arg) { win.handleContextAction(actionId, arg) }
    }

    // Destructive Action Confirmation Dialog
    ConfirmDialog {
        id: confirmDlg
        anchors.fill: parent
        z: 95
    }

    // Floating Toast Banner
    ToastBanner {
        id: toastBanner
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Theme.dp(14)
        z: 80
    }

    // Full-Window Drag-and-Drop Font Import
    DropArea {
        id: dropArea
        anchors.fill: parent
        z: 40
        onEntered: function(drag) { if (drag.hasUrls) drag.accept(Qt.CopyAction) }
        onDropped: function(drop) {
            if (drop.hasUrls) {
                Backend.importDroppedUrls(drop.urls, Backend.importMode)
                drop.acceptProposedAction()
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: dropArea.containsDrag
            color: Theme.scrim

            Rectangle {
                anchors.centerIn: parent
                width: Theme.dp(380)
                height: Theme.dp(136)
                radius: Theme.radiusLg
                color: Theme.panelBg
                border.width: 2
                border.color: Theme.accent

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Theme.dp(8)
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "松开以导入字体到字体库"
                        color: Theme.textPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(15)
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "支持 .ttf / .otf / .ttc / .woff / .zip 与字体文件夹（模式：" + Backend.importMode + "）"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                }
            }
        }
    }

    // Lazy-loaded Modal Overlays
    Loader {
        anchors.fill: parent; z: 50; active: win.compareOpen
        sourceComponent: CompareOverlay {
            sampleText: topBar.sampleText
            previewSize: Math.max(24, topBar.previewSize)
            onCloseRequested: win.compareOpen = false
            onOpenDetail: function(fam) { win.selectedFamily = fam }
        }
    }

    Loader {
        anchors.fill: parent; z: 55; active: win.quickBarOpen
        sourceComponent: QuickBar {
            sampleText: topBar.sampleText
            onCloseRequested: win.quickBarOpen = false
            onOpenDetail: function(fam) { win.selectedFamily = fam }
        }
    }

    Loader {
        anchors.fill: parent; z: 60; active: win.settingsOpen
        sourceComponent: SettingsOverlay {
            hostWindow: win
            onCloseRequested: win.settingsOpen = false
            onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
        }
    }

    Loader {
        anchors.fill: parent; z: 62; active: win.duplicateOpen
        sourceComponent: DuplicateOverlay {
            onCloseRequested: win.duplicateOpen = false
        }
    }

    Loader {
        anchors.fill: parent; z: 65; active: win.paletteOpen
        sourceComponent: CommandPalette {
            onCloseRequested: win.paletteOpen = false
            onRunAction: function(cmdId, arg) { win.dispatchCommand(cmdId, arg) }
        }
    }

    Loader {
        anchors.fill: parent; z: 70; active: win.shortcutsOpen
        sourceComponent: ShortcutsOverlay {
            onCloseRequested: win.shortcutsOpen = false
        }
    }

    // Standalone Cross-App QuickBar Window (summoned globally via custom hotkey or Tray)
    Loader {
        id: standaloneQuickBarLoader
        active: win.standaloneQuickBarOpen
        sourceComponent: QuickBarWindow {
            sampleText: topBar.sampleText
            onCloseRequested: win.standaloneQuickBarOpen = false
            onOpenDetailInMain: function(fam) {
                win.show()
                win.raise()
                win.requestActivate()
                if (!win.isBrowsableNav) Backend.navMode = "all"
                win.selectedFamily = fam
            }
        }
        onLoaded: { if (item) item.summon() }
    }
}
