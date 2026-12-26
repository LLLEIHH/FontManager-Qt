import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: !Backend.startMinimized
    width: 1400; height: 880; minimumWidth: 820; minimumHeight: 600
    title: "FontManager"
    color: Theme.canvas

    property string selectedFamily: ""
    property bool compareOpen: false
    property bool paletteOpen: false
    property bool settingsOpen: false
    property string settingsInitialSection: "general"
    property bool quickBarOpen: false
    property bool shortcutsOpen: false
    property bool duplicateOpen: false
    property bool docFontsOpen: false
    property bool standaloneQuickBarOpen: false
    property bool quitting: false
    property int detailWidthDp: Backend.detailPanelWidth
    property bool detailResizing: false
    property int sidebarWidthDp: Backend.sidebarWidth
    property bool sidebarResizing: false
    property bool sidebarCollapsed: false
    property bool trayHintShown: false

    // Font card drag-and-drop state
    property bool fontDragActive: false
    property var fontDragFamilies: []
    property real fontDragX: 0
    property real fontDragY: 0
    property string fontDragTargetKind: ""
    property string fontDragTargetName: ""

    readonly property bool isBrowsableNav: Backend.navMode !== "trash" && Backend.navMode !== "online" && Backend.navMode !== "about"
    readonly property bool anyOverlayOpen: compareOpen || paletteOpen || settingsOpen || quickBarOpen || shortcutsOpen || duplicateOpen || docFontsOpen
    readonly property bool settingsBusySubModal: !!(settingsLoader.item && (settingsLoader.item.recordingHotkey || settingsLoader.item.resyncDialogOpen))
    readonly property bool textInputFocused: !!(activeFocusItem && activeFocusItem.hasOwnProperty("cursorPosition"))
    readonly property int clampedSidebarW: win.sidebarCollapsed ? 0 : Math.max(Theme.dp(184), Math.min(Theme.dp(win.sidebarWidthDp), Math.round(win.width * 0.42)))
    readonly property int clampedDetailW: (win.isBrowsableNav && win.selectedFamily !== "")
        ? Math.max(Theme.dp(280), Math.min(Theme.dp(win.detailWidthDp), Math.max(Theme.dp(280), win.width - clampedSidebarW - Theme.dp(240))))
        : 0

    function closeAllOverlays() { compareOpen = paletteOpen = settingsOpen = quickBarOpen = shortcutsOpen = duplicateOpen = docFontsOpen = false }
    function toggleOverlay(prop) { var next = !win[prop]; closeAllOverlays(); win[prop] = next }
    function openOverlay(prop) { closeAllOverlays(); win[prop] = true }
    function openSettingsAt(sec) { win.settingsInitialSection = sec || "general"; openOverlay("settingsOpen") }
    function trimMemory() { Backend.clearPreviewCache(); WinHelper.releaseGpuResources(win); WinHelper.trimProcessMemory() }
    function adjustPreviewSize(d) { topBar.previewSize = Math.max(topBar.viewMode === "specimen" ? 8 : 14, Math.min(96, topBar.previewSize + d)) }
    function toggleFamilySelected(name) { win.selectedFamily = (win.selectedFamily === name) ? "" : name }

    onClosing: function(close) {
        if (!win.quitting && Backend.closeToTray) {
            close.accepted = false; win.closeAllOverlays(); win.hide(); win.trimMemory()
            if (!win.trayHintShown) {
                win.trayHintShown = true
                TrayManager.showTrayNotice(Theme.t("qt.tray.minTitle", "FontManager 已最小化到托盘"), Theme.t("qt.tray.minBody", "按 {hotkey} 可随时在任意软件中呼出速览选字。", { hotkey: Backend.quickbarHotkey }))
            }
        } else { win.standaloneQuickBarOpen = false; Qt.quit() }
    }

    function openFamilyContextMenu(famName, gx, gy, faceId) {
        var meta = Backend.familyDetailMeta(famName), faces = Backend.familyFaces(famName)
        var lead = null, explicitFace = false
        if (faceId && faces) {
            for (var i = 0; i < faces.length; ++i) {
                if (faces[i] && faces[i].id === faceId) { lead = faces[i]; explicitFace = true; break }
            }
        }
        if (!lead && faces && faces.length > 0) lead = faces[0]
        var isSys = lead && lead.source === "system"
        var anyAct = faces.some(function(f) { return f.active })
        var headingText = (explicitFace && lead && lead.style) ? (famName + " · " + lead.style) : famName
        var curCols = meta.collections || []
        var inCol = {}
        for (var ci = 0; ci < curCols.length; ++ci) inCol[curCols[ci]] = true
        var allCols = Backend.collectionList || []
        var colSubItems = [
            {
                kind: "inlinePrompt",
                label: Theme.t("menu.newCollection", "新建分组…"),
                placeholder: Theme.t("side.collectionPlaceholder", "分组名称…"),
                actionId: "fam:newCol",
                arg: famName
            },
            { kind: "separator" }
        ]
        for (var cj = 0; cj < allCols.length; ++cj) {
            var c = allCols[cj]
            var already = !!inCol[c.name]
            colSubItems.push({
                label: c.name,
                iconName: "folder-open",
                hint: String(c.count || 0),
                checked: already,
                actionId: already ? "fam:removeCol" : "fam:addCol",
                arg: { name: famName, col: c.name }
            })
        }
        if (allCols.length === 0) {
            colSubItems.push({ label: Theme.t("qt.menu.noCollections", "暂无分组"), disabled: true })
        }
        ctxMenu.openAt(gx, gy, [
            { kind: "heading", label: headingText },
            { label: anyAct ? Theme.t("menu.deactivate", "停用") : Theme.t("menu.activate", "启用"), actionId: "fam:toggleActive", arg: { name: famName, next: !anyAct }, disabled: isSys },
            { label: Theme.t("menu.activateUntilClose", "启用至退出"), actionId: "fam:session", arg: famName, disabled: isSys },
            { kind: "separator" },
            { label: meta.favorite ? Theme.t("menu.removeFromFavorites", "从收藏中移除") : Theme.t("menu.addToFavorites", "加入收藏"), actionId: "fam:fav", arg: { name: famName, next: !meta.favorite } },
            { label: Backend.isInCompare(famName) ? Theme.t("qt.card.removeCompare", "移出对比") : Theme.t("qt.card.addCompare", "加入对比"), actionId: "fam:compare", arg: famName },
            { label: Theme.t("menu.addToCollection", "添加到分组"), hasSubmenu: true, subItems: colSubItems },
            { kind: "separator" },
            { label: Theme.t("menu.applyInApp", "在 {app} 中应用…", { app: "Photoshop" }), actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "photoshop" }, disabled: !lead },
            { label: Theme.t("menu.applyInApp", "在 {app} 中应用…", { app: "Illustrator" }), actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "illustrator" }, disabled: !lead },
            { label: Theme.t("menu.applyInApp", "在 {app} 中应用…", { app: "CorelDRAW" }), actionId: "fam:applyApp", arg: { faceId: lead ? lead.id : "", app: "coreldraw" }, disabled: !lead },
            { kind: "separator" },
            { label: Theme.t("menu.copyFamilyName", "复制字体家族名"), actionId: "fam:copyName", arg: famName },
            { label: Theme.t("copy.postscriptName", "PostScript 名称"), actionId: "fam:copyPs", arg: lead ? lead.postscriptName : "", disabled: !lead || !lead.postscriptName },
            { label: Theme.t("menu.showInFileManager", "在文件管理器中显示"), actionId: "fam:reveal", arg: lead ? lead.path : "", disabled: !lead },
            { label: Theme.t("menu.exportFamily", "导出字体家族…"), actionId: "fam:exportZip", arg: famName },
            { kind: "separator" },
            { label: Theme.t("menu.moveToTrash", "移到回收站"), actionId: "fam:trash", arg: famName, danger: true, disabled: isSys }
        ])
    }

    function openSnapshotContextMenu(name, gx, gy) {
        ctxMenu.openAt(gx, gy, [
            { kind: "heading", label: Theme.t("side.snapshots", "快照") + " · " + name },
            { label: Theme.t("snap.applySwitch", "切换到此快照"), actionId: "snap:switch", arg: name },
            { label: Theme.t("snap.applyMerge", "合并到当前启用"), actionId: "snap:merge", arg: name },
            { label: "+ " + Theme.t("snap.addActive", "加入当前启用的字体"), actionId: "snap:addActive", arg: name },
            { label: Theme.t("menu.exportSnapshot", "导出") + " (.S-FontManager)...", actionId: "snap:export", arg: name },
            { kind: "separator" },
            { label: Theme.t("menu.clearSnapshot", "清除快照内所有字体"), actionId: "snap:clear", arg: name, danger: true },
            { label: Theme.t("menu.deleteSnapshot", "删除快照"), actionId: "snap:delete", arg: name, danger: true }
        ])
    }

    function openCollectionContextMenu(name, gx, gy) {
        ctxMenu.openAt(gx, gy, [
            { kind: "heading", label: Theme.t("side.collections", "分组") + " · " + name },
            { label: Theme.t("coll.applySwitch", "切换到此分组"), actionId: "col:switch", arg: name },
            { label: Theme.t("menu.applyMerge", "合并到当前启用"), actionId: "col:merge", arg: name },
            { label: Theme.t("menu.snapshotFromCollection", "用分组内容新建快照"), actionId: "col:toSnap", arg: name },
            { kind: "separator" },
            { label: Theme.t("menu.deleteCollection", "删除分组"), actionId: "col:delete", arg: name, danger: true }
        ])
    }

    function openTagContextMenu(tagName, colorKey, groupName, gx, gy) {
        var palette = [
            { k: "gray", l: Theme.t("qt.color.gray", "灰") },
            { k: "red", l: Theme.t("qt.color.red", "红") },
            { k: "orange", l: Theme.t("qt.color.orange", "橙") },
            { k: "amber", l: Theme.t("qt.color.amber", "琥珀") },
            { k: "green", l: Theme.t("qt.color.green", "绿") },
            { k: "teal", l: Theme.t("qt.color.teal", "青") },
            { k: "blue", l: Theme.t("qt.color.blue", "蓝") },
            { k: "indigo", l: Theme.t("qt.color.indigo", "靛蓝") },
            { k: "violet", l: Theme.t("qt.color.violet", "紫") },
            { k: "pink", l: Theme.t("qt.color.pink", "粉") }
        ]
        var items = [{ kind: "heading", label: Theme.t("side.tags", "标签") + " · #" + tagName }]
        for (var i = 0; i < palette.length; ++i)
            items.push({ label: Theme.t("tag.color", "颜色") + ": " + palette[i].l, dotColor: Theme.tagColorHex(palette[i].k), checked: colorKey === palette[i].k, actionId: "tag:color", arg: { tag: tagName, color: palette[i].k } })
        items.push({ kind: "separator" }, { label: Theme.t("menu.removeTagEverywhere", "在所有字体上移除标签“{tag}”", { tag: tagName }), actionId: "tag:delete", arg: tagName, danger: true })
        ctxMenu.openAt(gx, gy, items)
    }

    function handleContextAction(actionId, arg) {
        var handlers = {
            "fam:toggleActive": function() { Backend.toggleFamilyActive(arg.name, arg.next) },
            "fam:session":      function() { Backend.activateFamiliesSession([arg]) },
            "fam:fav":          function() { Backend.toggleFavorite(arg.name, arg.next) },
            "fam:compare":      function() { Backend.toggleCompare(arg) },
            "fam:addCol":       function() { Backend.addFamiliesToCollection(arg.col, [arg.name]) },
            "fam:removeCol":    function() { Backend.removeFamiliesFromCollection(arg.col, [arg.name]) },
            "fam:newCol":       function() { Backend.addFamiliesToCollection(arg.text, [arg.target]) },
            "fam:applyApp":     function() { Backend.applyFaceToApp(arg.faceId, arg.app) },
            "fam:copyName":     function() { Backend.copyText(arg, Theme.t("toast.copied", "已复制{what}", { what: " " + arg })) },
            "fam:copyPs":       function() { Backend.copyText(arg, Theme.t("toast.copied", "已复制{what}", { what: " PostScript" })) },
            "fam:reveal":       function() { WinHelper.openPathInExplorer(arg) },
            "fam:exportZip":    function() { var dst = WinHelper.pickSaveFile(win, Theme.t("menu.exportFamilyTitle", "导出 {name} —— 保存为 ZIP 文件", { name: arg }), arg + ".zip", "ZIP (*.zip)", "*.zip"); if (dst) Backend.exportFamilyZip(arg, dst) },
            "fam:trash":        function() { confirmDlg.ask(Theme.t("menu.moveToTrash", "移到回收站"), Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。"), Theme.t("trashConfirm.confirm", "移到回收站"), true, function() { if (win.selectedFamily === arg) win.selectedFamily = ""; Backend.trashFamilies([arg]) }) },
            "snap:switch":      function() { Backend.applySnapshot(arg, false) },
            "snap:merge":       function() { Backend.applySnapshot(arg, true) },
            "snap:addActive":   function() { Backend.addActiveToSnapshot(arg) },
            "snap:export":      function() { var d = WinHelper.pickSaveFile(win, Theme.t("menu.exportSnapshotTitle", "导出快照“{name}”", { name: arg }), "FontManager_" + arg + ".S-FontManager", "Snapshot (*.S-FontManager)", "*.S-FontManager"); if (d) Backend.exportSnapshotFile(arg, d) },
            "snap:clear":       function() { confirmDlg.ask(Theme.t("confirmDestructive.snapshotTitle", "清除快照「{name}」内的所有字体？", { name: arg }), Theme.t("hint.clearSnapshot", "清空快照里的所有字体记录（字体本身不删）"), Theme.t("confirmDestructive.clear", "清除"), true, function() { Backend.clearSnapshot(arg) }) },
            "snap:delete":      function() { confirmDlg.ask(Theme.t("confirmDestructive.snapshotDeleteTitle", "删除快照“{name}”？", { name: arg }), Theme.t("hint.deleteSnapshot", "删除这个快照——字体本身仍留在字体库里"), Theme.t("menu.deleteSnapshot", "删除快照"), true, function() { Backend.deleteSnapshot(arg); if (Backend.navMode === "snapshot:" + arg) Backend.navMode = "all" }) },
            "col:switch":       function() { Backend.applyCollection(arg, false) },
            "col:merge":        function() { Backend.applyCollection(arg, true) },
            "col:toSnap":       function() { Backend.createSnapshotFromCollection(arg, arg) },
            "col:delete":       function() { confirmDlg.ask(Theme.t("confirmDestructive.collectionTitle", "删除分组「{name}」？", { name: arg }), Theme.t("hint.collDelete", "删除这个分组——字体本身还留在字体库里"), Theme.t("confirmDestructive.delete", "删除分组"), true, function() { Backend.deleteCollection(arg); if (Backend.navMode === "collection:" + arg) Backend.navMode = "all" }) },
            "tag:color":        function() { Backend.setTagColor(arg.tag, arg.color) },
            "tag:delete":       function() { confirmDlg.ask(Theme.t("confirmDestructive.tagTitle", "删除标签“{name}”？", { name: arg }), Theme.t("menu.removeTagEverywhere", "在所有字体上移除标签“{tag}”", { tag: arg }), Theme.t("tag.delete", "删除标签"), true, function() { Backend.deleteTag(arg) }) }
        }
        if (handlers[actionId]) handlers[actionId]()
    }

    function dispatchCommand(cmdId, arg) {
        if (cmdId === "view:grid") { Backend.navMode = "all"; topBar.viewMode = "grid"; topBar.multiColumn = false }
        else if (cmdId === "view:list") { Backend.navMode = "all"; topBar.viewMode = "list" }
        else if (cmdId === "view:specimen") { Backend.navMode = "all"; topBar.viewMode = "specimen" }
        else if (cmdId.indexOf("nav:") === 0) Backend.navMode = cmdId.slice(4)
        else if (cmdId === "open:compare") openOverlay("compareOpen")
        else if (cmdId === "open:quickbar") openOverlay("quickBarOpen")
        else if (cmdId === "open:settings") openOverlay("settingsOpen")
        else if (cmdId === "open:shortcuts") openOverlay("shortcutsOpen")
        else if (cmdId === "open:duplicates") openOverlay("duplicateOpen")
        else if (cmdId === "open:docFonts") openOverlay("docFontsOpen")
        else if (cmdId === "action:rescan") Backend.startScan()
        else if (cmdId === "action:theme") Backend.themePref = Theme.dark ? "light" : "dark"
        else if (cmdId === "action:openLibrary") WinHelper.openPathInExplorer(Backend.libraryDir)
        else if (cmdId === "action:clearCache") { Backend.clearPreviewCache(); WinHelper.releaseGpuResources(win) }
        else if (cmdId === "family:open" && arg) { if (!win.isBrowsableNav) Backend.navMode = "all"; win.selectedFamily = arg }
    }

    function stepSelectedFamily(delta) {
        var list = Backend.filteredFamilyNames()
        if (!list || list.length === 0) return
        var idx = win.selectedFamily ? list.indexOf(win.selectedFamily) : -1
        var next = idx < 0 ? (delta > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, idx + delta))
        win.selectedFamily = list[next]
        if (mainViewLoader.item && typeof mainViewLoader.item.ensureIndexVisible === "function") {
            mainViewLoader.item.ensureIndexVisible(next)
        }
    }
    function toggleSelectedActive() {
        if (!win.selectedFamily || Backend.busy) return
        var faces = Backend.familyFaces(win.selectedFamily)
        if (!faces || faces.length === 0) return
        if (faces[0] && faces[0].source === "system") return
        var anyOn = false
        for (var i = 0; i < faces.length; ++i) if (faces[i] && faces[i].active) { anyOn = true; break }
        Backend.toggleFamilyActive(win.selectedFamily, !anyOn)
        Backend.playSound(!anyOn ? "toggle-on" : "toggle-off")
    }
    function toggleSelectedFavorite() {
        if (!win.selectedFamily) return
        var meta = Backend.familyDetailMeta(win.selectedFamily)
        var nextFav = !(meta && meta.favorite)
        Backend.toggleFavorite(win.selectedFamily, nextFav)
        Backend.playSound(nextFav ? "star-on" : "star-off")
    }
    function startFontDrag(famName, gx, gy) {
        if (!famName) return
        if (Backend.selectionCount > 1 && Backend.isSelected(famName)) {
            win.fontDragFamilies = Backend.selectedFamilies.slice()
        } else {
            win.fontDragFamilies = [famName]
        }
        win.fontDragActive = true
        win.updateFontDragTarget(gx, gy)
    }
    function updateFontDragTarget(gx, gy) {
        win.fontDragX = gx
        win.fontDragY = gy
        var hit = sidebar ? sidebar.hitTestDropTarget(gx, gy) : null
        win.fontDragTargetKind = hit ? hit.kind : ""
        win.fontDragTargetName = hit ? hit.name : ""
    }
    function finishFontDrag(gx, gy, canceled) {
        var fams = win.fontDragFamilies ? win.fontDragFamilies.slice() : []
        var hit = (!canceled && sidebar) ? sidebar.hitTestDropTarget(gx, gy) : null
        win.fontDragActive = false
        win.fontDragFamilies = []
        win.fontDragTargetKind = ""
        win.fontDragTargetName = ""
        if (!hit || fams.length === 0) return
        if (hit.kind === "collection" && hit.name) {
            Backend.addFamiliesToCollection(hit.name, fams)
        } else if (hit.kind === "tag" && hit.name) {
            for (var i = 0; i < fams.length; ++i) {
                var meta = Backend.familyDetailMeta(fams[i])
                var tags = (meta && meta.tags) ? meta.tags.slice() : []
                if (tags.indexOf(hit.name) < 0) {
                    tags.push(hit.name)
                    Backend.setFamilyTags(fams[i], tags)
                }
            }
            Backend.playSound("tag-add")
            toastBanner.show(Theme.t("qt.drag.tagged", "已为 {count} 个字族添加标签 #{tag}", { count: fams.length, tag: hit.name }), "success")
        } else if (hit.kind === "trash") {
            confirmDlg.ask(
                Theme.t("trashConfirm.title", "将 {count} 个字族移到回收站？", { count: fams.length }),
                Theme.t("trashConfirm.note", "字体文件会挪进应用内的回收站，随时可以还原；从库里移出的族也会同时从分组里移除。"),
                Theme.t("trashConfirm.confirm", "移到回收站"),
                true,
                function() {
                    if (fams.indexOf(win.selectedFamily) >= 0) win.selectedFamily = ""
                    Backend.trashFamilies(fams)
                    Backend.playSound("trash")
                })
        }
    }

    // Global Keyboard Shortcuts (gated against confirm dialogs, hotkey recording, and focused text inputs)
    readonly property bool globalShortcutAllowed: !confirmDlg.visible && !win.settingsBusySubModal
    readonly property bool browseShortcutAllowed: win.isBrowsableNav && !win.anyOverlayOpen && !confirmDlg.visible && !ctxMenu.visible && !win.textInputFocused
    Shortcut { sequence: "Ctrl+K"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("paletteOpen") }
    Shortcut { sequence: "Ctrl+F"; enabled: win.globalShortcutAllowed && !win.anyOverlayOpen; onActivated: { if (!win.isBrowsableNav) Backend.navMode = "all"; topBar.focusSearch() } }
    Shortcut { sequence: "Ctrl+\\"; enabled: win.globalShortcutAllowed; onActivated: win.sidebarCollapsed = !win.sidebarCollapsed }
    Shortcut { sequence: "Ctrl+Shift+C"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("compareOpen") }
    Shortcut { sequence: "Ctrl+Shift+Q"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("quickBarOpen") }
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("duplicateOpen") }
    Shortcut { sequence: "Ctrl+Shift+P"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("docFontsOpen") }
    Shortcut { sequence: "Ctrl+,"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("settingsOpen") }
    Shortcut { sequence: "F5"; enabled: win.globalShortcutAllowed; onActivated: Backend.startScan() }
    Shortcut { sequence: "F1"; enabled: win.globalShortcutAllowed; onActivated: win.toggleOverlay("shortcutsOpen") }
    Shortcut { sequence: "Ctrl+A"; enabled: win.browseShortcutAllowed; onActivated: Backend.selectAllFiltered() }
    Shortcut { sequence: "Up"; enabled: win.browseShortcutAllowed; onActivated: win.stepSelectedFamily(-1) }
    Shortcut { sequence: "Down"; enabled: win.browseShortcutAllowed; onActivated: win.stepSelectedFamily(1) }
    Shortcut { sequence: "Space"; enabled: win.browseShortcutAllowed && win.selectedFamily !== ""; onActivated: win.toggleSelectedActive() }
    Shortcut { sequence: "F"; enabled: win.browseShortcutAllowed && win.selectedFamily !== ""; onActivated: win.toggleSelectedFavorite() }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (win.fontDragActive) win.finishFontDrag(0, 0, true)
            else if (ctxMenu.visible) ctxMenu.close()
            else if (confirmDlg.visible) confirmDlg.dismiss()
            else if (settingsLoader.item && settingsLoader.item.recordingHotkey) settingsLoader.item.recordingHotkey = false
            else if (settingsLoader.item && settingsLoader.item.resyncDialogOpen) { if (!Backend.labelResyncBusy) settingsLoader.item.resyncDialogOpen = false }
            else if (colSnapBar && colSnapBar.renaming) colSnapBar.renaming = false
            else if (sidebar && sidebar.hasInlineInput) sidebar.cancelInlineInputs()
            else if (win.anyOverlayOpen) win.closeAllOverlays()
            else if (win.selectedFamily !== "") win.selectedFamily = ""
            else if (Backend.selectionCount > 0) Backend.clearSelection()
        }
    }

    function syncDisplayMetrics() {
        Theme.dark = Backend.themePref === "system" ? WinHelper.isSystemDarkTheme() : (Backend.themePref !== "light")
        Theme.reduceMotion = Backend.reduceMotion
        Theme.dpr = WinHelper.monitorScaleFactor(win)
        Theme.uiScale = Backend.uiScalePref > 0.1 ? Backend.uiScalePref : WinHelper.recommendedUiScale(win)
        WinHelper.installFramelessChrome(win)
        WinHelper.applyNativeChrome(win, Theme.dark, !Backend.reduceTransparency)
        WinHelper.applyFrameGlow(win, Backend.frameGlow, Theme.dark)
        syncTitleBarHitTest()
    }
    function syncTitleBarHitTest() {
        if (!titleBar) return
        var dragOk = !(win.anyOverlayOpen || confirmDlg.visible || ctxMenu.visible)
        WinHelper.setFramelessHitTest(Math.round(titleBar.height), Math.round(titleBar.rightControlsWidth), dragOk)
    }

    Component.onCompleted: {
        Theme.dark = Backend.themePref === "system" ? WinHelper.isSystemDarkTheme() : (Backend.themePref !== "light")
        Backend.setWindowVisible(win.visible || win.standaloneQuickBarOpen)
        Qt.callLater(syncDisplayMetrics)
    }
    onScreenChanged: Qt.callLater(syncDisplayMetrics)
    onVisibleChanged: {
        Backend.setWindowVisible(visible || win.standaloneQuickBarOpen)
        if (visible) Qt.callLater(syncDisplayMetrics)
    }
    onStandaloneQuickBarOpenChanged: Backend.setWindowVisible(win.visible || win.standaloneQuickBarOpen)
    onAnyOverlayOpenChanged: syncTitleBarHitTest()

    Connections {
        target: WinHelper
        function onSystemThemeChanged() { if (Backend.themePref === "system") win.syncDisplayMetrics() }
    }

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
        function onUpdateQuitRequested() { win.quitting = true; win.standaloneQuickBarOpen = false; Qt.quit() }
    }
    Connections {
        target: TrayManager
        function onShowMainWindowRequested() { WinHelper.restoreAndActivate(win) }
        function onToggleQuickBarRequested() {
            if (!Backend.quickbarHotkeyOpens && win.active && !win.standaloneQuickBarOpen) return
            win.standaloneQuickBarOpen = !win.standaloneQuickBarOpen
        }
        function onRescanRequested() { Backend.startScan() }
        function onTrimMemoryRequested() { win.trimMemory() }
        function onQuitRequested() { win.quitting = true; win.standaloneQuickBarOpen = false; Qt.quit() }
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 0

        TitleBar {
            id: titleBar
            hostWindow: win
            sidebarCollapsed: win.sidebarCollapsed
            Layout.fillWidth: true
            onToggleSidebar: win.sidebarCollapsed = !win.sidebarCollapsed
            onOpenQuickBar: win.openOverlay("quickBarOpen")
            onOpenDocFonts: win.openOverlay("docFontsOpen")
            onOpenSettings: win.openSettingsAt("general")
            onOpenUpdateSettings: win.openSettingsAt("update")
            onHeightChanged: win.syncTitleBarHitTest()
            onRightControlsWidthChanged: win.syncTitleBarHitTest()
        }

        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

            Sidebar {
                id: sidebar
                hostWindow: win
                visible: !win.sidebarCollapsed
                dragActive: win.fontDragActive
                dropTargetKind: win.fontDragTargetKind
                dropTargetName: win.fontDragTargetName
                Layout.preferredWidth: win.clampedSidebarW
                Layout.fillHeight: true
                onOpenSettings: win.openOverlay("settingsOpen")
                onOpenCompare: win.openOverlay("compareOpen")
                onOpenDuplicates: win.openOverlay("duplicateOpen")
                onOpenDocFonts: win.openOverlay("docFontsOpen")
                onOpenShortcuts: win.openOverlay("shortcutsOpen")
                onContextMenuForSnapshot: function(n, x, y) { win.openSnapshotContextMenu(n, x, y) }
                onContextMenuForCollection: function(n, x, y) { win.openCollectionContextMenu(n, x, y) }
                onContextMenuForTag: function(n, c, g, x, y) { win.openTagContextMenu(n, c, g, x, y) }
                onResizeStarted: win.sidebarResizing = true
                onResizeChanged: function(w) { win.sidebarWidthDp = w }
                onResizeCommitted: function(w) { win.sidebarResizing = false; win.sidebarWidthDp = w; Backend.sidebarWidth = w }
            }

            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

                TopBar {
                    id: topBar; hostWindow: win; visible: win.isBrowsableNav; Layout.fillWidth: true
                    onOpenCompare: win.openOverlay("compareOpen")
                    onOpenQuickBar: win.openOverlay("quickBarOpen")
                    onOpenPalette: win.openOverlay("paletteOpen")
                    onOpenSettings: win.openOverlay("settingsOpen")
                    onOpenDuplicates: win.openOverlay("duplicateOpen")
                }

                CollectionSnapshotBar {
                    id: colSnapBar
                    hostWindow: win; Layout.fillWidth: true
                    onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                }

                RowLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Loader {
                            id: mainViewLoader; anchors.fill: parent
                            sourceComponent: Backend.navMode === "trash" ? trashComp
                                : Backend.navMode === "online" ? onlineComp
                                : Backend.navMode === "about" ? aboutComp
                                : topBar.viewMode === "list" ? listComp
                                : topBar.viewMode === "specimen" ? specimenComp : gridComp
                        }
                        Component {
                            id: trashComp
                            TrashView {
                                onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                            }
                        }
                        Component { id: onlineComp; OnlineView {} }
                        Component { id: aboutComp; AboutView {} }
                        Component {
                            id: gridComp
                            FontGridView {
                                sampleText: topBar.sampleText; previewSize: topBar.previewSize; multiColumn: topBar.multiColumn; selectedFamily: win.selectedFamily
                                onFamilySelected: function(n) { win.toggleFamilySelected(n) }
                                onContextMenuRequested: function(n, x, y, fid) { win.openFamilyContextMenu(n, x, y, fid) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                                onDragStarted: function(n, x, y) { win.startFontDrag(n, x, y) }
                                onDragMoved: function(x, y) { win.updateFontDragTarget(x, y) }
                                onDragEnded: function(x, y, c) { win.finishFontDrag(x, y, c) }
                            }
                        }
                        Component {
                            id: listComp
                            FontListView {
                                sampleText: topBar.sampleText; previewSize: topBar.previewSize; selectedFamily: win.selectedFamily
                                onFamilySelected: function(n) { win.toggleFamilySelected(n) }
                                onContextMenuRequested: function(n, x, y) { win.openFamilyContextMenu(n, x, y) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                                onDragStarted: function(n, x, y) { win.startFontDrag(n, x, y) }
                                onDragMoved: function(x, y) { win.updateFontDragTarget(x, y) }
                                onDragEnded: function(x, y, c) { win.finishFontDrag(x, y, c) }
                            }
                        }
                        Component {
                            id: specimenComp
                            SpecimenView {
                                sampleText: topBar.sampleText; previewSize: topBar.previewSize; selectedFamily: win.selectedFamily
                                onFamilySelected: function(n) { win.toggleFamilySelected(n) }
                                onContextMenuRequested: function(n, x, y) { win.openFamilyContextMenu(n, x, y) }
                                onWheelZoom: function(d) { win.adjustPreviewSize(d) }
                            }
                        }
                        SelectionBar {
                            hostWindow: win; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Theme.dp(16); z: 10
                            onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                        }
                    }

                    Loader {
                        active: win.isBrowsableNav && win.selectedFamily !== ""; visible: active
                        Layout.preferredWidth: win.clampedDetailW
                        Layout.fillHeight: true
                        sourceComponent: DetailPanel {
                            hostWindow: win; familyName: win.selectedFamily; sampleText: topBar.sampleText
                            onCloseRequested: win.selectedFamily = ""
                            onOpenCompare: win.openOverlay("compareOpen")
                            onContextMenuRequested: function(n, x, y, fid) { win.openFamilyContextMenu(n, x, y, fid) }
                            onRequestConfirm: function(t, m, b, cb) { confirmDlg.ask(t, m, b, true, cb) }
                            onResizeStarted: win.detailResizing = true
                            onResizeChanged: function(w) { win.detailWidthDp = w }
                            onResizeCommitted: function(w) { win.detailResizing = false; win.detailWidthDp = w; Backend.detailPanelWidth = w }
                        }
                    }
                }
            }
        }
    }

    ContextMenuPopup { id: ctxMenu; parent: win.contentItem; z: 90; onVisibleChanged: win.syncTitleBarHitTest(); onTriggered: function(id, arg) { win.handleContextAction(id, arg) } }
    ConfirmDialog { id: confirmDlg; anchors.fill: parent; z: 95; onVisibleChanged: win.syncTitleBarHitTest() }
    ToastBanner { id: toastBanner; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: Theme.dp(14); z: 80 }

    // Floating Font Drag Ghost Pill
    Rectangle {
        id: dragGhost
        visible: win.fontDragActive
        z: 96
        x: Math.max(Theme.dp(8), Math.min(win.width - width - Theme.dp(12), win.fontDragX + Theme.dp(14)))
        y: Math.max(Theme.dp(8), Math.min(win.height - height - Theme.dp(12), win.fontDragY + Theme.dp(14)))
        width: Math.min(Theme.dp(320), dragGhostRow.implicitWidth + Theme.dp(22))
        height: Theme.dp(34)
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Math.max(Theme.hairline() * 1.5, 1.0)
        border.color: win.fontDragTargetKind === "trash" ? Theme.expiryRed
                    : (win.fontDragTargetKind !== "" ? Theme.focusBlue : Theme.borderHover)

        Rectangle {
            visible: Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: dragGhost.radius; anchors.rightMargin: dragGhost.radius
            height: Theme.hairline(); color: Theme.edgeHighlightStrong
        }
        Rectangle {
            visible: !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(4)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: dragGhost.radius; color: Theme.shadowDeep
        }

        RowLayout {
            id: dragGhostRow
            anchors.centerIn: parent
            spacing: Theme.dp(7)

            LucideIcon {
                name: win.fontDragTargetKind === "trash" ? "trash-2"
                    : (win.fontDragTargetKind === "collection" ? "folder-open"
                    : (win.fontDragTargetKind === "tag" ? "tag" : "type"))
                size: Theme.dp(13)
                color: win.fontDragTargetKind === "trash" ? Theme.expiryRed
                     : (win.fontDragTargetKind !== "" ? Theme.focusBlue : Theme.textSecondary)
            }
            Text {
                text: {
                    var cnt = win.fontDragFamilies ? win.fontDragFamilies.length : 0
                    var head = cnt > 1
                        ? Theme.t("qt.drag.multiCount", "{count} 个字族", { count: cnt })
                        : (cnt === 1 ? win.fontDragFamilies[0] : "")
                    if (win.fontDragTargetKind === "collection")
                        return head + " → " + Theme.t("qt.drag.toCol", "分组「{name}」", { name: win.fontDragTargetName })
                    if (win.fontDragTargetKind === "tag")
                        return head + " → #" + win.fontDragTargetName
                    if (win.fontDragTargetKind === "trash")
                        return head + " → " + Theme.t("side.trash", "回收站")
                    return head
                }
                color: win.fontDragTargetKind === "trash" ? Theme.expiryRed
                     : (win.fontDragTargetKind !== "" ? Theme.focusBlue : Theme.textPrimary)
                font.family: Theme.fontUi; font.pixelSize: Theme.fs(11); font.weight: Font.Medium
                elide: Text.ElideRight; Layout.maximumWidth: Theme.dp(270)
            }
        }
    }

    DropArea {
        id: dropArea; anchors.fill: parent; z: 40; enabled: !win.anyOverlayOpen && !confirmDlg.visible
        onEntered: function(drag) { if (drag.hasUrls) drag.accept(Qt.CopyAction) }
        onDropped: function(drop) { if (drop.hasUrls) { Backend.importDroppedUrls(drop.urls, Backend.importMode); drop.acceptProposedAction() } }
        Rectangle {
            anchors.fill: parent; visible: dropArea.containsDrag; color: Theme.scrim
            Rectangle {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -Theme.dp(12)
                width: Math.min(parent.width - Theme.dp(48), Theme.dp(440))
                height: dropCol.implicitHeight + Theme.dp(48)
                radius: Theme.radiusLg; color: Theme.panelBg; border.width: Theme.dp(1.5); border.color: Theme.focusBlue
                Rectangle {
                    visible: Theme.dark
                    anchors.top: parent.top; anchors.topMargin: Theme.dp(1.5)
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
                    height: Theme.hairline(); color: Theme.edgeHighlightStrong
                }
                ColumnLayout {
                    id: dropCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.dp(24); anchors.rightMargin: Theme.dp(24); spacing: Theme.dp(10)
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: Theme.dp(44); height: Theme.dp(44); radius: Theme.radius
                        color: Theme.focusBlueSoft; border.width: Theme.hairline(); border.color: Theme.focusBlueBorder
                        LucideIcon { anchors.centerIn: parent; name: "import-folder"; size: Theme.dp(20); color: Theme.focusBlue; cutoutColor: Theme.panelBg }
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: Theme.t("qt.drop.title", "松开以导入字体到字体库")
                        color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; lineHeight: 1.4
                        text: Theme.t("qt.drop.sub", "支持 .ttf / .otf / .ttc / .woff / .zip 与字体文件夹（模式：{mode}）", {
                            mode: Backend.importMode === "move" ? Theme.t("qt.importMode.move", "移动")
                                : (Backend.importMode === "link" ? Theme.t("qt.importMode.link", "链接")
                                : Theme.t("qt.importMode.copy", "复制"))
                        })
                        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: Theme.fs(11)
                    }
                }
            }
        }
    }

    // Block wheel, hover, and click events from leaking to the underlying font list whenever any modal is open
    MouseArea {
        anchors.fill: parent
        z: 45
        visible: win.anyOverlayOpen || confirmDlg.visible
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: function(w) { w.accepted = true }
    }

    // Lazy-loaded Modal Overlays
    Loader { anchors.fill: parent; z: 50; active: win.compareOpen; onLoaded: if (item) item.forceActiveFocus(); sourceComponent: CompareOverlay { sampleText: topBar.sampleText; previewSize: Math.max(24, topBar.previewSize); onCloseRequested: win.compareOpen = false; onOpenDetail: function(f) { win.selectedFamily = f } } }
    Loader { anchors.fill: parent; z: 55; active: win.quickBarOpen; sourceComponent: QuickBar { sampleText: topBar.sampleText; onCloseRequested: win.quickBarOpen = false; onOpenDetail: function(f) { win.selectedFamily = f } } }
    Loader { id: settingsLoader; anchors.fill: parent; z: 60; active: win.settingsOpen; onLoaded: if (item) item.forceActiveFocus(); sourceComponent: SettingsOverlay { hostWindow: win; section: win.settingsInitialSection; onCloseRequested: { win.settingsOpen = false; win.settingsInitialSection = "general" } onOpenDuplicates: win.openOverlay("duplicateOpen") } }
    Loader { anchors.fill: parent; z: 62; active: win.duplicateOpen; onLoaded: if (item) item.forceActiveFocus(); sourceComponent: DuplicateOverlay { onCloseRequested: win.duplicateOpen = false } }
    Loader { anchors.fill: parent; z: 63; active: win.docFontsOpen; onLoaded: if (item) item.forceActiveFocus(); sourceComponent: DocFontsOverlay { onCloseRequested: win.docFontsOpen = false } }
    Loader { anchors.fill: parent; z: 65; active: win.paletteOpen; sourceComponent: CommandPalette { onCloseRequested: win.paletteOpen = false; onRunAction: function(id, arg) { win.dispatchCommand(id, arg) } } }
    Loader { anchors.fill: parent; z: 70; active: win.shortcutsOpen; onLoaded: if (item) item.forceActiveFocus(); sourceComponent: ShortcutsOverlay { onCloseRequested: win.shortcutsOpen = false } }

    Loader {
        active: win.standaloneQuickBarOpen
        sourceComponent: QuickBarWindow {
            sampleText: topBar.sampleText; onCloseRequested: win.standaloneQuickBarOpen = false
            onOpenDetailInMain: function(fam) { WinHelper.restoreAndActivate(win); if (!win.isBrowsableNav) Backend.navMode = "all"; win.selectedFamily = fam }
        }
        onLoaded: if (item) item.summon()
    }
}
