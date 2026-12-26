import QtQuick
import QtQuick.Layouts

// Data-driven segmented control (`options: [{id, label, icon?}]`).
Rectangle {
    id: seg
    property var options: []
    property string value: ""
    property bool fillWidth: false
    property bool enabledSeg: true
    property int segHeight: 28
    property int fontSize: 11
    signal picked(string id)

    opacity: enabledSeg ? 1.0 : 0.55

    implicitHeight: Theme.dp(segHeight)
    implicitWidth: segRow.implicitWidth + Theme.dp(4)
    Layout.alignment: Qt.AlignVCenter
    radius: Theme.radiusSm
    color: Theme.dark ? Theme.e1 : Theme.surfaceSunken
    border.width: Theme.hairline()
    border.color: Theme.border

    RowLayout {
        id: segRow
        anchors.fill: parent
        anchors.margins: Theme.dp(2)
        spacing: Theme.dp(2)
        Repeater {
            model: seg.options
            delegate: Rectangle {
                id: opt
                required property var modelData
                readonly property bool isOn: seg.value === String(modelData.id)
                Layout.fillHeight: true
                Layout.fillWidth: seg.fillWidth
                implicitWidth: seg.fillWidth ? 0 : (optRow.implicitWidth + Theme.dp(16))
                radius: Theme.radiusXs
                color: isOn ? Theme.surfaceRaised : (oMa.containsMouse ? Theme.e2 : "transparent")
                border.width: isOn ? Theme.hairline() : 0
                border.color: isOn ? Theme.borderHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

                Rectangle {
                    visible: opt.isOn && Theme.dark
                    anchors.top: parent.top; anchors.topMargin: Theme.hairline()
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: opt.radius; anchors.rightMargin: opt.radius
                    height: Theme.hairline(); color: Theme.edgeHighlight
                }
                Rectangle {
                    visible: opt.isOn && !Theme.dark
                    z: -1; anchors.fill: parent
                    anchors.topMargin: Theme.dp(1); anchors.bottomMargin: -Theme.dp(1)
                    radius: opt.radius; color: Theme.shadowSoft
                }
                RowLayout {
                    id: optRow
                    anchors.centerIn: parent
                    spacing: Theme.dp(4)
                    LucideIcon {
                        visible: !!(opt.modelData.icon)
                        name: opt.modelData.icon || ""
                        size: Theme.dp(12)
                        color: opt.isOn ? Theme.textPrimary : Theme.textSecondary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: opt.modelData.label || ""
                        color: opt.isOn ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(seg.fontSize)
                        font.weight: opt.isOn ? Font.Medium : Font.Normal
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: oMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: seg.enabledSeg
                    cursorShape: seg.enabledSeg ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: seg.picked(String(opt.modelData.id))
                }
            }
        }
    }
}
