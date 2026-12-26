import QtQuick
import QtQuick.Controls

// Refined custom pure-QML slider replacing unstyled Qt Basic sliders across TopBar, DetailPanel, and CompareOverlay.
Slider {
    id: sld
    implicitHeight: Theme.dp(22)
    leftPadding: Theme.dp(6)
    rightPadding: Theme.dp(6)
    hoverEnabled: true

    background: Rectangle {
        x: sld.leftPadding
        y: sld.topPadding + sld.availableHeight / 2 - height / 2
        width: sld.availableWidth
        height: Theme.dp(4)
        radius: height / 2
        color: Theme.dark ? Theme.e3 : Theme.surfaceSunken
        border.width: Theme.hairline()
        border.color: Theme.borderSubtle

        Rectangle {
            width: Math.max(0, Math.min(parent.width, sld.visualPosition * parent.width))
            height: parent.height
            radius: height / 2
            color: Theme.focusBlue
        }
    }

    handle: Item {
        x: sld.leftPadding + sld.visualPosition * (sld.availableWidth - width)
        y: sld.topPadding + sld.availableHeight / 2 - height / 2
        width: Theme.dp(14)
        height: Theme.dp(14)

        // Subtle interactive focus/hover halo
        Rectangle {
            anchors.centerIn: parent
            width: Theme.dp(22)
            height: Theme.dp(22)
            radius: width / 2
            color: Theme.focusBlueSoft
            opacity: sld.pressed ? 0.95 : (sld.hovered ? 0.55 : 0.0)
            scale: sld.pressed ? 1.0 : 0.85
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            anchors.centerIn: parent
            width: Theme.dp(13)
            height: Theme.dp(13)
            radius: width / 2
            color: Theme.dark ? Theme.textPrimary : "#ffffff"
            border.width: Math.max(Theme.dp(1.5), Theme.hairline() * 1.6)
            border.color: (sld.pressed || sld.hovered) ? Theme.focusBlue : Theme.borderHover
            scale: sld.pressed ? 1.08 : 1.0
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on scale { NumberAnimation { duration: Theme.motionInstant; easing.type: Easing.OutCubic } }
        }
    }
}
