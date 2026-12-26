import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Unified button primitive replacing SmallBtn / DataBtn / ActionBtn / PillBtn / DashedBtn.
Rectangle {
    id: btn
    property string label: ""
    property string iconName: ""
    property string trailingIcon: ""
    property string hintText: ""
    property int btnHeight: 28
    property int hPad: 10
    property int fontSize: 11
    property int iconSize: 13
    property int radiusDp: 6
    property bool accent: false
    property bool primary: false
    property bool active: false
    property bool danger: false
    property bool dangerSolid: false
    property bool ghost: false
    property bool dashed: false
    property bool enabledBtn: true
    property color customFg: "transparent"
    signal clicked()

    readonly property bool isHot: bMa.containsMouse && enabledBtn
    readonly property color fgColor: customFg.a > 0 ? customFg
        : primary ? Theme.onPrimary
        : dangerSolid ? Theme.onDanger
        : danger ? Theme.expiryRed
        : active ? Theme.focusBlue
        : (accent || isHot) ? Theme.textPrimary : Theme.textSecondary

    implicitHeight: Theme.dp(btnHeight)
    implicitWidth: Math.max(Theme.dp(btnHeight), bRow.implicitWidth + Theme.dp(hPad * 2))
    Layout.alignment: Qt.AlignVCenter
    radius: Theme.dp(radiusDp)
    color: dashed ? (isHot ? Theme.e1 : "transparent")
        : primary ? (bMa.pressed ? Theme.focusBluePressed : (isHot ? Theme.focusBlueHover : Theme.focusBlue))
        : dangerSolid ? (bMa.pressed ? Theme.dangerPressed : (isHot ? Theme.dangerHover : Theme.expiryRed))
        : danger ? (bMa.pressed ? Theme.redBg : (isHot ? Theme.redBg : (ghost ? "transparent" : Theme.e1)))
        : active ? (bMa.pressed ? Theme.focusBlueSoftHover : (isHot ? Theme.focusBlueSoftHover : Theme.focusBlueSoft))
        : accent ? (bMa.pressed ? Theme.e3 : (isHot ? Theme.e3 : Theme.surfaceRaised))
        : ghost ? (bMa.pressed ? Theme.e3 : (isHot ? Theme.e2 : "transparent"))
        : (bMa.pressed ? Theme.e3 : (isHot ? Theme.e2 : Theme.surfaceRaised))
    border.width: (ghost || dashed || primary || dangerSolid) ? 0 : Theme.hairline()
    border.color: danger ? (isHot ? Theme.expiryRed : Theme.redBorder)
        : active ? Theme.focusBlueBorder
        : (isHot ? Theme.borderHover : Theme.border)
    opacity: enabledBtn ? 1.0 : 0.45
    scale: (bMa.pressed && enabledBtn) ? 0.975 : 1.0
    Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }

    // Subtle dark-mode top-edge glint on elevated/filled buttons
    Rectangle {
        visible: Theme.dark && !btn.ghost && !btn.dashed
        anchors.top: parent.top; anchors.topMargin: Theme.hairline()
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: btn.radius; anchors.rightMargin: btn.radius
        height: Theme.hairline()
        color: (btn.primary || btn.dangerSolid) ? Theme.edgeHighlightStrong : Theme.edgeHighlight
    }

    Loader {
        anchors.fill: parent
        active: btn.dashed
        sourceComponent: Component {
            Canvas {
                id: dashCanvas
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = btn.isHot ? Theme.borderHover : Theme.border
                    ctx.lineWidth = Math.max(1, Theme.hairline())
                    ctx.setLineDash([4, 3])
                    var r = Theme.dp(btn.radiusDp), x = 0.5, y = 0.5, w = width - 1, h = height - 1
                    ctx.beginPath()
                    ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y); ctx.quadraticCurveTo(x + w, y, x + w, y + r)
                    ctx.lineTo(x + w, y + h - r); ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
                    ctx.lineTo(x + r, y + h); ctx.quadraticCurveTo(x, y + h, x, y + h - r)
                    ctx.lineTo(x, y + r); ctx.quadraticCurveTo(x, y, x + r, y)
                    ctx.closePath(); ctx.stroke()
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                Connections { target: btn; function onIsHotChanged() { dashCanvas.requestPaint() } }
                Connections { target: Theme; function onDarkChanged() { dashCanvas.requestPaint() } }
            }
        }
    }

    RowLayout {
        id: bRow
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: (btn.iconName.length > 0 && btn.label.length > 0 && btn.trailingIcon.length === 0) ? -Theme.dp(1) : 0
        spacing: Theme.dp(5)
        LucideIcon {
            visible: btn.iconName.length > 0
            name: btn.iconName
            size: Theme.dp(btn.iconSize)
            strokeWidth: 1.5
            color: btn.fgColor
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            visible: btn.label.length > 0
            text: btn.label
            color: btn.fgColor
            font.family: Theme.fontUi
            font.pixelSize: Theme.fs(btn.fontSize)
            font.weight: (btn.primary || btn.dangerSolid || btn.accent || btn.active) ? Font.Medium : Font.Normal
            Layout.alignment: Qt.AlignVCenter
        }
        LucideIcon {
            visible: btn.trailingIcon.length > 0
            name: btn.trailingIcon
            size: Theme.dp(12)
            strokeWidth: 1.5
            color: btn.isHot ? Theme.textPrimary : Theme.textTertiary
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: bMa
        anchors.fill: parent
        hoverEnabled: true
        enabled: btn.enabledBtn
        cursorShape: Qt.PointingHandCursor
        onClicked: function(m) { m.accepted = true; btn.clicked() }
    }
    ToolTip.visible: bMa.containsMouse && btn.hintText.length > 0
    ToolTip.delay: 400
    ToolTip.text: btn.hintText
}
