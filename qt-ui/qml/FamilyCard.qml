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

    signal clickedFamily(string name)

    radius: Theme.radius
    color: selected ? Theme.e3 : (hoverArea.containsMouse ? Theme.e2 : Theme.e1)
    border.width: Theme.hairline()
    border.color: selected ? Theme.accent : (hoverArea.containsMouse ? Theme.borderHover : Theme.border)

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clickedFamily(card.familyName)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.dp(14)
        spacing: Theme.dp(10)

        // Card Header
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.dp(6)

            Text {
                text: card.displayName
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(13)
                font.weight: Font.Medium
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

            // Style count
            Text {
                text: card.faceCount + " 样式"
                color: Theme.textTertiary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(10)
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
                // Rust maintains the strictly byte-capped LRU cache; disable duplicate QML cache.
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

            // Subtle loading skeleton while async Rust rasterizer renders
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
    }
}
