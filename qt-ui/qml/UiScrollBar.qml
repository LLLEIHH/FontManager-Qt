import QtQuick
import QtQuick.Controls

// Thin 4dp flush-edge ScrollBar (padding: 0 prevents Qt6 Basic style squeezing to 1px).
ScrollBar {
    id: sb
    policy: ScrollBar.AsNeeded
    padding: 0
    width: Theme.dp(4)
    background: Item {}
    contentItem: Rectangle {
        implicitWidth: Theme.dp(4)
        radius: Theme.dp(2)
        color: sb.pressed ? Theme.textSecondary : (sb.hovered ? Theme.textTertiary : Theme.borderHover)
        opacity: (sb.active || sb.hovered || sb.pressed) ? 0.85 : 0.35
        Behavior on opacity { NumberAnimation { duration: Theme.animMs(120) } }
    }
}
