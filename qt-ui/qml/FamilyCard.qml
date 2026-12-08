import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card

    required property string familyName
    required property string displayName
    required property string format
    required property string copyrightClass
    required property string source
    required property int faceCount
    required property bool allActive
    required property bool anyActive
    required property bool favorite
    required property bool isVariable
    required property string primaryFaceId
    required property var tags

    property string sampleText: ""
    property int previewSize: 32
    property bool selected: false

    property bool multiChecked: {
        var _c = Backend.selectionCount
        return Backend.isSelected(card.familyName)
    }

    signal clickedFamily(string name)

    radius: Theme.radius
    color: selected ? Theme.cardSelected : (multiChecked ? Theme.accentSoft : (hoverArea.containsMouse ? Theme.cardHover : Theme.cardBg))
    border.width: selected ? Math.max(Theme.hairline() * 1.5, 1.0) : Theme.hairline()
    border.color: selected ? Theme.accent : (multiChecked ? Theme.borderHover : (hoverArea.containsMouse ? Theme.borderHover : Theme.border))

    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
            if (mouse.modifiers & Qt.ControlModifier) {
                Backend.toggleSelect(card.familyName)
            } else {
                card.clickedFamily(card.familyName)
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.dp(14)
        spacing: Theme.dp(8)

        // Card Header
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(6)

            // Multi-select checkbox
            Rectangle {
                width: Theme.dp(16)
                height: Theme.dp(16)
                radius: Theme.dp(3)
                color: card.multiChecked ? Theme.accent : "transparent"
                border.width: Theme.hairline()
                border.color: card.multiChecked ? Theme.accent : Theme.borderHover
                opacity: (card.multiChecked || hoverArea.containsMouse || Backend.selectionCount > 0) ? 1.0 : 0.35

                Text {
                    visible: card.multiChecked
                    anchors.centerIn: parent
                    text: "✓"
                    color: Theme.canvas
                    font.pixelSize: Theme.fs(10)
                    font.weight: Font.Bold
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Theme.dp(4)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleSelect(card.familyName)
                    }
                }
            }

            // Active status dot
            Rectangle {
                visible: card.anyActive
                width: Theme.dp(6)
                height: Theme.dp(6)
                radius: width / 2
                color: Theme.activeGreen
            }

            Text {
                text: card.displayName
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(13)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            // Format badge
            Rectangle {
                height: Theme.dp(18)
                width: fmtLbl.implicitWidth + Theme.dp(10)
                radius: Theme.dp(4)
                color: Theme.e2
                border.width: Theme.hairline()
                border.color: Theme.border
                Text {
                    id: fmtLbl
                    anchors.centerIn: parent
                    text: card.format.toUpperCase()
                    color: Theme.textSecondary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(9)
                }
            }

            // Variable badge
            Rectangle {
                visible: card.isVariable
                height: Theme.dp(18)
                width: varLbl.implicitWidth + Theme.dp(10)
                radius: Theme.dp(4)
                color: Theme.accentSoft
                Text {
                    id: varLbl
                    anchors.centerIn: parent
                    text: "VAR"
                    color: Theme.textPrimary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fs(9)
                    font.weight: Font.DemiBold
                }
            }

            // Copyright badge pill
            Rectangle {
                height: Theme.dp(18)
                width: cpyTagTxt.implicitWidth + Theme.dp(10)
                radius: Theme.dp(4)
                color: card.copyrightClass === "free" ? Theme.greenBg
                     : (card.copyrightClass === "paid" ? Theme.amberBg : Theme.e2)
                Text {
                    id: cpyTagTxt
                    anchors.centerIn: parent
                    text: card.copyrightClass === "free" ? "免费"
                          : (card.copyrightClass === "paid" ? "收费" : "未知")
                    color: card.copyrightClass === "free" ? Theme.activeGreen
                         : (card.copyrightClass === "paid" ? Theme.starAmber : Theme.textTertiary)
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                    font.weight: Font.Medium
                }
            }

            // Style count
            Text {
                text: card.faceCount + " 样式"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
            }

            // Compare toggle pill
            Rectangle {
                property bool inCmp: {
                    var _c = Backend.compareCount
                    return Backend.isInCompare(card.familyName)
                }
                height: Theme.dp(20)
                width: cmpCardTxt.implicitWidth + Theme.dp(10)
                radius: Theme.dp(4)
                color: inCmp ? Theme.accentSoft : (cmpCardMa.containsMouse ? Theme.e3 : "transparent")
                border.width: inCmp ? Theme.hairline() : 0
                border.color: Theme.borderHover
                Text {
                    id: cmpCardTxt
                    anchors.centerIn: parent
                    text: parent.inCmp ? "已对比" : "对比"
                    color: parent.inCmp ? Theme.textPrimary : Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(9)
                }
                MouseArea {
                    id: cmpCardMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleCompare(card.familyName)
                    }
                }
            }

            // Favorite star button
            Rectangle {
                width: Theme.dp(24)
                height: Theme.dp(24)
                radius: Theme.dp(5)
                color: starMouse.containsMouse ? Theme.e3 : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: card.favorite ? "★" : "☆"
                    color: card.favorite ? Theme.starAmber : Theme.textTertiary
                    font.pixelSize: Theme.fs(13)
                }
                MouseArea {
                    id: starMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleFavorite(card.familyName, !card.favorite)
                    }
                }
            }

            // Activation pill toggle
            Rectangle {
                visible: card.source !== "system"
                width: Theme.dp(34)
                height: Theme.dp(18)
                radius: height / 2
                color: card.anyActive ? Theme.activeGreen : Theme.e3
                border.width: Theme.hairline()
                border.color: Theme.border

                Rectangle {
                    width: parent.height - Theme.dp(4)
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: card.anyActive ? (parent.width - width - Theme.dp(2)) : Theme.dp(2)
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        Backend.toggleFamilyActive(card.familyName, !card.anyActive)
                    }
                }
            }
        }

        // Rust 4K DPR-aware rasterized font preview
        Item {
            id: previewBox
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Image {
                id: previewImg
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                asynchronous: true
                cache: false
                fillMode: Image.Pad
                smooth: false
                source: {
                    if (!card.primaryFaceId || previewBox.width < 16) return ""
                    var w = Math.max(120, Math.round(previewBox.width / 16) * 16)
                    var dpr = Math.max(1.0, Theme.dpr).toFixed(2)
                    return "image://fontpreview/" + encodeURIComponent(card.primaryFaceId)
                        + "?text=" + encodeURIComponent(card.sampleText)
                        + "&size=" + card.previewSize
                        + "&dpr=" + dpr
                        + "&w=" + w
                        + "&color=" + encodeURIComponent(Theme.previewHex)
                }
            }

            Rectangle {
                visible: previewImg.status === Image.Loading
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(parent.width * 0.65, Theme.dp(260))
                height: Math.max(Theme.dp(18), card.previewSize * 0.65)
                radius: Theme.dp(4)
                color: Theme.e2
            }
        }

        // Inline tags strip (if any)
        Flow {
            visible: card.tags && card.tags.length > 0
            Layout.fillWidth: true
            spacing: Theme.dp(4)
            Repeater {
                model: card.tags ? card.tags.slice(0, 6) : []
                delegate: Rectangle {
                    height: Theme.dp(17)
                    width: tLbl.implicitWidth + Theme.dp(10)
                    radius: Theme.dp(4)
                    color: Theme.e2
                    Text {
                        id: tLbl
                        anchors.centerIn: parent
                        text: "#" + modelData
                        color: Theme.textSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(9)
                    }
                }
            }
        }
    }
}
