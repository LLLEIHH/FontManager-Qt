import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1360
    height: 860
    minimumWidth: 920
    minimumHeight: 620
    title: "FontManager"
    color: Theme.canvas

    property string selectedFamily: ""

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
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Sidebar {
                Layout.preferredWidth: Theme.dp(220)
                Layout.fillHeight: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                TopBar {
                    id: topBar
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    FontGridView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        sampleText: topBar.sampleText
                        previewSize: topBar.previewSize
                        multiColumn: topBar.multiColumn
                        selectedFamily: win.selectedFamily
                        onFamilySelected: function(name) {
                            win.selectedFamily = (win.selectedFamily === name) ? "" : name
                        }
                    }

                    DetailPanel {
                        visible: win.selectedFamily !== ""
                        Layout.preferredWidth: Theme.dp(400)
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

                Item { Layout.fillWidth: true }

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
}
