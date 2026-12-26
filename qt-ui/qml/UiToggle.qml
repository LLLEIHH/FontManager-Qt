import QtQuick
import QtQuick.Layouts

// Unified pill toggle switch reused across cards, list rows, detail header, and settings.
Rectangle {
    id: pill
    property bool checked: false
    property bool enabledCtrl: true
    property color onColor: Theme.focusBlue
    property int pillW: 34
    property int pillH: 19
    signal toggled(bool next)

    implicitWidth: Theme.dp(pillW)
    implicitHeight: Theme.dp(pillH)
    Layout.alignment: Qt.AlignVCenter
    radius: implicitHeight / 2
    color: checked ? onColor : (tMa.containsMouse ? (Theme.dark ? "#34ffffff" : "#300f172a") : (Theme.dark ? "#26ffffff" : "#220f172a"))
    border.width: Theme.hairline()
    border.color: checked ? onColor : (tMa.containsMouse ? Theme.borderHover : Theme.border)
    opacity: enabledCtrl ? 1.0 : 0.45
    Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

    Rectangle {
        id: knob
        readonly property real baseSize: pill.height - Theme.dp(4)
        readonly property real stretchW: (tMa.pressed && pill.enabledCtrl) ? (baseSize + Theme.dp(2)) : baseSize
        width: stretchW
        height: baseSize
        radius: baseSize / 2
        anchors.verticalCenter: parent.verticalCenter
        x: pill.checked ? (pill.width - width - Theme.dp(2)) : Theme.dp(2)
        color: "#ffffff"
        border.width: Theme.hairline()
        border.color: Theme.dark ? "transparent" : "#1a0f172a"
        Behavior on x { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: tMa
        anchors.fill: parent
        hoverEnabled: true
        enabled: pill.enabledCtrl
        cursorShape: Qt.PointingHandCursor
        onClicked: function(m) { m.accepted = true; pill.toggled(!pill.checked) }
    }
}
