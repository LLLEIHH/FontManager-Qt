import QtQuick
import QtQuick.Layouts

// Structured, optically centered empty-state component (icon badge + title + concise description + optional single CTA).
Item {
    id: emptyRoot

    property string iconName: "library"
    property string title: ""
    property string subtitle: ""
    property string actionLabel: ""
    property string actionIcon: ""
    property string tone: "neutral" // "neutral" | "cobalt" | "green" | "amber"
    property bool spinning: false
    property bool showCard: true
    property int maxCardWidth: 380

    signal actionTriggered()

    readonly property color toneFg: tone === "cobalt" ? Theme.focusBlue
        : tone === "green" ? Theme.activeGreen
        : tone === "amber" ? Theme.starAmber
        : Theme.textSecondary
    readonly property color toneBg: tone === "cobalt" ? Theme.focusBlueSoft
        : tone === "green" ? Theme.greenBg
        : tone === "amber" ? Theme.amberBg
        : Theme.e1
    readonly property color toneBorder: tone === "cobalt" ? Theme.focusBlueBorder
        : tone === "green" ? Theme.greenBorder
        : tone === "amber" ? Theme.amberBorder
        : Theme.border

    Rectangle {
        id: cardBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Theme.dp(14)
        width: Math.min(parent.width - Theme.dp(40), Theme.dp(emptyRoot.maxCardWidth))
        height: innerCol.implicitHeight + Theme.dp(emptyRoot.showCard ? 44 : 16)
        radius: Theme.radiusLg
        color: emptyRoot.showCard ? Theme.cardBg : "transparent"
        border.width: emptyRoot.showCard ? Theme.hairline() : 0
        border.color: Theme.border

        // Subtle dark-mode top rim / light-mode soft shadow when framed as a card
        Rectangle {
            visible: emptyRoot.showCard && Theme.dark
            anchors.top: parent.top; anchors.topMargin: Theme.hairline()
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
            height: Theme.hairline(); color: Theme.edgeHighlight
        }
        Rectangle {
            visible: emptyRoot.showCard && !Theme.dark
            z: -1; anchors.fill: parent
            anchors.topMargin: Theme.dp(2); anchors.bottomMargin: -Theme.dp(3)
            anchors.leftMargin: Theme.dp(1); anchors.rightMargin: Theme.dp(1)
            radius: cardBox.radius; color: Theme.shadowSoft
        }

        Column {
            id: innerCol
            anchors.centerIn: parent
            width: parent.width - Theme.dp(emptyRoot.showCard ? 44 : 16)
            spacing: Theme.dp(10)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.dp(44); height: Theme.dp(44); radius: Theme.radius
                color: emptyRoot.toneBg
                border.width: Theme.hairline()
                border.color: emptyRoot.toneBorder

                LucideIcon {
                    anchors.centerIn: parent
                    name: emptyRoot.iconName
                    size: Theme.dp(19)
                    color: emptyRoot.toneFg
                    RotationAnimation on rotation {
                        running: emptyRoot.spinning && !Theme.reduceMotion
                        from: 0; to: 360; duration: 1100; loops: Animation.Infinite
                    }
                }
            }

            Text {
                visible: emptyRoot.title.length > 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: emptyRoot.title
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(14)
                font.weight: Font.DemiBold
            }

            Text {
                visible: emptyRoot.subtitle.length > 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                lineHeight: 1.48
                text: emptyRoot.subtitle
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11.5)
            }

            Item {
                visible: emptyRoot.actionLabel.length > 0
                width: 1; height: Theme.dp(2)
            }

            UiBtn {
                visible: emptyRoot.actionLabel.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: emptyRoot.actionIcon
                label: emptyRoot.actionLabel
                btnHeight: 30; hPad: 14; primary: true
                onClicked: emptyRoot.actionTriggered()
            }
        }
    }
}
