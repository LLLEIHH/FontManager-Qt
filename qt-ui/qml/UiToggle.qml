import QtQuick
import QtQuick.Layouts

// Unified pill toggle switch matching original FontManager switches.
Rectangle {
    id: pill
    property bool checked: false
    property bool enabledCtrl: true
    property color onColor: Theme.blueAccent
    property int pillW: 34
    property int pillH: 19
    signal toggled(bool next)

    implicitWidth: Theme.dp(pillW)
    implicitHeight: Theme.dp(pillH)
    Layout.alignment: Qt.AlignVCenter
    radius: implicitHeight / 2
    color: checked ? onColor : (Theme.dark ? "#28ffffff" : "#240f172a")
    border.width: Theme.hairline()
    border.color: checked ? onColor : Theme.border
    opacity: enabledCtrl ? 1.0 : 0.45
    Behavior on color { ColorAnimation { duration: Theme.animMs(110) } }

    Rectangle {
        width: pill.height - Theme.dp(4)
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: pill.checked ? (pill.width - width - Theme.dp(2)) : Theme.dp(2)
        color: "#ffffff"
        border.width: Theme.hairline()
        border.color: Theme.dark ? "transparent" : "#180f172a"
        Behavior on x { NumberAnimation { duration: Theme.animMs(110); easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        enabled: pill.enabledCtrl
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.toggled(!pill.checked)
    }
}
