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
    property string dropMode: "copy" // "copy" | "move" | "link"

    function syncDisplayMetrics() {
        Theme.dark = Backend.themePref !== "light"
        Theme.dpr = WinHelper.monitorScaleFactor(win)
        Theme.uiScale = Backend.uiScalePref > 0.1
            ? Backend.uiScalePref
            : WinHelper.recommendedUiScale(win)
        WinHelper.applyNativeChrome(win, Theme.dark, true)
    }

    Component.onCompleted: syncDisplayMetrics()
    onScreenChanged: syncDisplayMetrics()

    Connections {
        target: Backend
        function onUiScalePrefChanged() { win.syncDisplayMetrics() }
        function onThemePrefChanged() { win.syncDisplayMetrics() }
        function onToast(msg, kind) { toastBanner.show(msg, kind) }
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
                Layout.preferredWidth: Theme.dp(230)
                Layout.fillHeight: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                TopBar {
                    id: topBar
                    visible: Backend.navMode !== "trash"
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Main Content Area: TrashView or Grid / List / Specimen
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        TrashView {
                            anchors.fill: parent
                            visible: Backend.navMode === "trash"
                        }

                        FontGridView {
                            anchors.fill: parent
                            visible: Backend.navMode !== "trash" && topBar.viewMode === "grid"
                            sampleText: topBar.sampleText
                            previewSize: topBar.previewSize
                            multiColumn: topBar.multiColumn
                            selectedFamily: win.selectedFamily
                            onFamilySelected: function(name) {
                                win.selectedFamily = (win.selectedFamily === name) ? "" : name
                            }
                        }

                        FontListView {
                            anchors.fill: parent
                            visible: Backend.navMode !== "trash" && topBar.viewMode === "list"
                            sampleText: topBar.sampleText
                            previewSize: topBar.previewSize
                            selectedFamily: win.selectedFamily
                            onFamilySelected: function(name) {
                                win.selectedFamily = (win.selectedFamily === name) ? "" : name
                            }
                        }

                        SpecimenView {
                            anchors.fill: parent
                            visible: Backend.navMode !== "trash" && topBar.viewMode === "specimen"
                            sampleText: topBar.sampleText
                            previewSize: topBar.previewSize
                            selectedFamily: win.selectedFamily
                            onFamilySelected: function(name) {
                                win.selectedFamily = (win.selectedFamily === name) ? "" : name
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

                    DetailPanel {
                        visible: Backend.navMode !== "trash" && win.selectedFamily !== ""
                        Layout.preferredWidth: Theme.dp(420)
                        Layout.fillHeight: true
                        familyName: win.selectedFamily
                        sampleText: topBar.sampleText
                        onCloseRequested: win.selectedFamily = ""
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

                Text {
                    text: "拖拽字体/ZIP到窗口导入"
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
                Backend.importDroppedUrls(drop.urls, win.dropMode)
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
                        text: "支持 .ttf / .otf / .ttc / .woff / .zip 与字体文件夹（复制模式）"
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(11)
                    }
                }
            }
        }
    }
}
