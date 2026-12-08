import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1400
    height: 880
    minimumWidth: 960
    minimumHeight: 640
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
    property bool trayHintShown: false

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
                TrayManager.showTrayNotice("FontManager 已最小化到托盘", "按 Alt+` 可随时在任意软件中呼出速览选字，已自动释放预览显存。")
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

    function dispatchCommand(cmdId, arg) {
        if (cmdId === "view:grid") { Backend.navMode = "all"; topBar.viewMode = "grid" }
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
            if (Backend.navMode === "trash" || Backend.navMode === "online") Backend.navMode = "all"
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
        sequence: "Escape"
        onActivated: {
            if (win.compareOpen || win.paletteOpen || win.settingsOpen || win.quickBarOpen || win.shortcutsOpen || win.duplicateOpen) {
                win.closeAllOverlays()
            } else if (win.selectedFamily !== "") {
                win.selectedFamily = ""
            } else if (Backend.selectionCount > 0) {
                Backend.clearSelection()
            }
        }
    }

    function syncDisplayMetrics() {
        Theme.dark = Backend.themePref !== "light"
        Theme.dpr = WinHelper.monitorScaleFactor(win)
        Theme.uiScale = Backend.uiScalePref > 0.1
            ? Backend.uiScalePref
            : WinHelper.recommendedUiScale(win)
        WinHelper.applyNativeChrome(win, Theme.dark, true)
    }

    Component.onCompleted: Qt.callLater(syncDisplayMetrics)
    onScreenChanged: Qt.callLater(syncDisplayMetrics)

    Connections {
        target: Backend
        function onUiScalePrefChanged() { win.syncDisplayMetrics() }
        function onThemePrefChanged() { win.syncDisplayMetrics() }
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
            win.standaloneQuickBarOpen = !win.standaloneQuickBarOpen
        }
        function onRescanRequested() {
            Backend.startScan()
        }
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
                Layout.preferredWidth: Theme.dp(236)
                Layout.fillHeight: true
                onOpenSettings: { win.closeAllOverlays(); win.settingsOpen = true }
                onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                TopBar {
                    id: topBar
                    visible: Backend.navMode !== "trash" && Backend.navMode !== "online"
                    Layout.fillWidth: true
                    onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                    onOpenQuickBar: { win.closeAllOverlays(); win.quickBarOpen = true }
                    onOpenPalette: { win.closeAllOverlays(); win.paletteOpen = true }
                    onOpenSettings: { win.closeAllOverlays(); win.settingsOpen = true }
                    onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Main Content Area: Lazy-loaded TrashView / OnlineView / Grid / List / Specimen
                    // Only the active view is instantiated so off-mode views consume zero RAM/GPU.
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Loader {
                            id: mainViewLoader
                            anchors.fill: parent
                            sourceComponent: {
                                if (Backend.navMode === "trash") return trashComp
                                if (Backend.navMode === "online") return onlineComp
                                if (topBar.viewMode === "list") return listComp
                                if (topBar.viewMode === "specimen") return specimenComp
                                return gridComp
                            }
                        }

                        Component {
                            id: trashComp
                            TrashView {}
                        }

                        Component {
                            id: onlineComp
                            OnlineView {}
                        }

                        Component {
                            id: gridComp
                            FontGridView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                multiColumn: topBar.multiColumn
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) {
                                    win.selectedFamily = (win.selectedFamily === name) ? "" : name
                                }
                            }
                        }

                        Component {
                            id: listComp
                            FontListView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) {
                                    win.selectedFamily = (win.selectedFamily === name) ? "" : name
                                }
                            }
                        }

                        Component {
                            id: specimenComp
                            SpecimenView {
                                sampleText: topBar.sampleText
                                previewSize: topBar.previewSize
                                selectedFamily: win.selectedFamily
                                onFamilySelected: function(name) {
                                    win.selectedFamily = (win.selectedFamily === name) ? "" : name
                                }
                            }
                        }

                        // Floating Multi-Select Action Bar
                        SelectionBar {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Theme.dp(16)
                            z: 10
                        }
                    }

                    Loader {
                        id: detailLoader
                        active: Backend.navMode !== "trash" && Backend.navMode !== "online" && win.selectedFamily !== ""
                        visible: active
                        Layout.preferredWidth: active ? Theme.dp(420) : 0
                        Layout.fillHeight: true
                        sourceComponent: DetailPanel {
                            hostWindow: win
                            familyName: win.selectedFamily
                            sampleText: topBar.sampleText
                            onCloseRequested: win.selectedFamily = ""
                            onOpenCompare: { win.closeAllOverlays(); win.compareOpen = true }
                        }
                    }
                }
            }
        }

        // Bottom Status & Live Memory / 4K Telemetry Bar
        Rectangle {
            Layout.fillWidth: true
            height: Theme.dp(28)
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
                spacing: Theme.dp(14)

                Text {
                    text: "显示 " + Backend.filteredFamilies + " / " + Backend.totalFamilies
                          + " 字族 (" + Backend.totalFaces + " 字面) · 已启用 " + Backend.activeFamilies
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }

                Text {
                    visible: Backend.busy || Backend.scanning
                    text: Backend.scanning ? "正在扫描..." : "正在执行操作..."
                    color: Theme.starAmber
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                }

                Item { Layout.fillWidth: true }

                // Live Local HTTP API pill (clickable to open Settings)
                Rectangle {
                    visible: Backend.apiRunning
                    height: Theme.dp(18)
                    width: apiStatRow.implicitWidth + Theme.dp(10)
                    radius: Theme.dp(4)
                    color: Theme.greenBg
                    RowLayout {
                        id: apiStatRow
                        anchors.centerIn: parent
                        spacing: Theme.dp(4)
                        Rectangle {
                            width: Theme.dp(6)
                            height: Theme.dp(6)
                            radius: width / 2
                            color: Theme.activeGreen
                        }
                        Text {
                            text: "API :" + Backend.apiPort
                            color: Theme.activeGreen
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                            font.weight: Font.Medium
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { win.closeAllOverlays(); win.settingsOpen = true }
                    }
                }

                Rectangle {
                    visible: Backend.psRunning || Backend.aiRunning || Backend.cdrRunning
                    height: Theme.dp(18)
                    width: appsStatTxt.implicitWidth + Theme.dp(10)
                    radius: Theme.dp(4)
                    color: Theme.blueBg
                    Text {
                        id: appsStatTxt
                        anchors.centerIn: parent
                        text: "就绪 "
                              + (Backend.psRunning ? "PS " : "")
                              + (Backend.aiRunning ? "AI " : "")
                              + (Backend.cdrRunning ? "CDR" : "")
                        color: Theme.blueAccent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                    }
                }

                Text {
                    text: "Ctrl+K 命令 · 拖拽导入(" + Backend.importMode + ")"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
                }

                Text {
                    text: "DPR " + Theme.dpr.toFixed(2) + "x · UI " + Math.round(Theme.uiScale * 100) + "%"
                    color: Theme.textTertiary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(10)
                }

                Text {
                    text: "预览缓存 " + Backend.cacheMegabytes.toFixed(1)
                          + " / " + Backend.cacheLimitMegabytes.toFixed(0) + " MB"
                    color: Theme.textTertiary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(10)
                }

                Text {
                    text: "RSS " + Backend.rssMegabytes.toFixed(1) + " MB"
                    color: Theme.activeGreen
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Medium
                }

                Text {
                    text: "清缓存"
                    color: clearMouse.containsMouse ? Theme.textPrimary : Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(10)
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

    // Floating Toast Banner
    ToastBanner {
        id: toastBanner
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Theme.dp(14)
        z: 30
    }

    // Full-Window Drag-and-Drop Font Import
    DropArea {
        id: dropArea
        anchors.fill: parent
        z: 40
        onEntered: function(drag) {
            if (drag.hasUrls) drag.accept(Qt.CopyAction)
        }
        onDropped: function(drop) {
            if (drop.hasUrls) {
                Backend.importDroppedUrls(drop.urls, Backend.importMode)
                drop.acceptProposedAction()
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: dropArea.containsDrag
            color: Theme.dark ? "#cc0e0e0e" : "#ccffffff"

            Rectangle {
                anchors.centerIn: parent
                width: Theme.dp(380)
                height: Theme.dp(140)
                radius: Theme.radius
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
                        text: "支持 .ttf / .otf / .ttc / .woff / .zip 与字体文件夹（当前模式：" + Backend.importMode + "）"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                }
            }
        }
    }

    // Lazy-loaded Phase 3 Modal Overlays (0 bytes RAM when closed)
    Loader {
        anchors.fill: parent
        z: 50
        active: win.compareOpen
        sourceComponent: CompareOverlay {
            sampleText: topBar.sampleText
            previewSize: Math.max(24, topBar.previewSize)
            onCloseRequested: win.compareOpen = false
            onOpenDetail: function(fam) { win.selectedFamily = fam }
        }
    }

    Loader {
        anchors.fill: parent
        z: 55
        active: win.quickBarOpen
        sourceComponent: QuickBar {
            sampleText: topBar.sampleText
            onCloseRequested: win.quickBarOpen = false
            onOpenDetail: function(fam) { win.selectedFamily = fam }
        }
    }

    Loader {
        anchors.fill: parent
        z: 60
        active: win.settingsOpen
        sourceComponent: SettingsOverlay {
            hostWindow: win
            onCloseRequested: win.settingsOpen = false
            onOpenDuplicates: { win.closeAllOverlays(); win.duplicateOpen = true }
        }
    }

    Loader {
        anchors.fill: parent
        z: 62
        active: win.duplicateOpen
        sourceComponent: DuplicateOverlay {
            onCloseRequested: win.duplicateOpen = false
        }
    }

    Loader {
        anchors.fill: parent
        z: 65
        active: win.paletteOpen
        sourceComponent: CommandPalette {
            onCloseRequested: win.paletteOpen = false
            onRunAction: function(cmdId, arg) { win.dispatchCommand(cmdId, arg) }
        }
    }

    Loader {
        anchors.fill: parent
        z: 70
        active: win.shortcutsOpen
        sourceComponent: ShortcutsOverlay {
            onCloseRequested: win.shortcutsOpen = false
        }
    }

    // Standalone Cross-App QuickBar Window (summoned globally via Alt+` or Tray)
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
                if (Backend.navMode === "trash" || Backend.navMode === "online") Backend.navMode = "all"
                win.selectedFamily = fam
            }
        }
        onLoaded: {
            if (item) item.summon()
        }
    }
}
