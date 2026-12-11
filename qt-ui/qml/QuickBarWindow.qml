import QtQuick

Window {
    id: qbWin
    width: Theme.dp(660)
    height: Theme.dp(500)
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property string sampleText: Theme.t("qt.sample.default", "永和九年 FontManager 0123")
    signal closeRequested()
    signal openDetailInMain(string familyName)

    function summon() {
        WinHelper.positionWindowAtCursorScreen(qbWin)
        WinHelper.applyNativeChrome(qbWin, Theme.dark, false)
        qbWin.show(); qbWin.raise(); qbWin.requestActivate()
        qbBody.focusSearch()
    }

    onActiveChanged: if (!active && visible) qbWin.closeRequested()

    QuickBar {
        id: qbBody
        anchors.fill: parent
        standalone: true
        sampleText: qbWin.sampleText
        onCloseRequested: qbWin.closeRequested()
        onOpenDetail: function(f) { qbWin.openDetailInMain(f) }
        onDragRequested: qbWin.startSystemMove()
    }
}
