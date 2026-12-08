import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    height: Theme.dp(54)
    color: Theme.canvas

    property string sampleText: "永和九年，岁在癸丑 FontManager 0123"
    property int previewSize: 32
    property bool multiColumn: true

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.hairline()
        color: Theme.border
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.dp(14)
        anchors.rightMargin: Theme.dp(14)
        spacing: Theme.dp(10)

        // Search input
        Rectangle {
            Layout.preferredWidth: Theme.dp(210)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: searchInput.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: searchInput
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(10)
                anchors.rightMargin: Theme.dp(10)
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                selectionColor: Theme.accentSoft
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                clip: true
                onTextChanged: Backend.searchQuery = text

                Text {
                    visible: !searchInput.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: "搜索字族 / 标签..."
                    color: Theme.textTertiary
                    font: searchInput.font
                }
            }
        }

        // Custom preview sample text input
        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: Theme.dp(180)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: sampleInput.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: sampleInput
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(10)
                anchors.rightMargin: Theme.dp(10)
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                selectionColor: Theme.accentSoft
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(12)
                text: root.sampleText
                clip: true
                onTextChanged: root.sampleText = text
            }
        }

        // Preview font size slider (8..96px)
        RowLayout {
            spacing: Theme.dp(6)
            Text {
                text: root.previewSize + "px"
                color: Theme.textSecondary
                font.family: Theme.fontMono
                font.pixelSize: Theme.fs(11)
                Layout.preferredWidth: Theme.dp(34)
                horizontalAlignment: Text.AlignRight
            }
            Slider {
                id: sizeSlider
                from: 14
                to: 96
                stepSize: 2
                value: root.previewSize
                implicitWidth: Theme.dp(100)
                onMoved: root.previewSize = Math.round(value)
            }
        }

        // 4K UI Density Scale Selector (Auto / 80% .. 200%)
        ComboBox {
            id: scaleBox
            implicitWidth: Theme.dp(88)
            implicitHeight: Theme.ctlH
            font.family: Theme.fontMono
            font.pixelSize: Theme.fs(11)
            model: [
                { label: "自动", val: 0.0 },
                { label: "90%", val: 0.9 },
                { label: "100%", val: 1.0 },
                { label: "110%", val: 1.1 },
                { label: "125%", val: 1.25 },
                { label: "150%", val: 1.5 },
                { label: "175%", val: 1.75 },
                { label: "200%", val: 2.0 }
            ]
            textRole: "label"
            currentIndex: {
                for (var i = 0; i < model.length; ++i) {
                    if (Math.abs(model[i].val - Backend.uiScalePref) < 0.02) return i
                }
                return 0
            }
            onActivated: function(idx) {
                Backend.uiScalePref = model[idx].val
            }
        }

        // 4K Multi-column / Single-column layout toggle
        Rectangle {
            width: Theme.dp(56)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: root.multiColumn ? Theme.e3 : Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border

            Text {
                anchors.centerIn: parent
                text: root.multiColumn ? "多列" : "单列"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.multiColumn = !root.multiColumn
            }
        }

        // Theme toggle
        Rectangle {
            width: Theme.dp(48)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e1
            border.width: Theme.hairline()
            border.color: Theme.border

            Text {
                anchors.centerIn: parent
                text: Theme.dark ? "深色" : "浅色"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.themePref = Theme.dark ? "light" : "dark"
            }
        }

        // Rescan button
        Rectangle {
            width: Theme.dp(56)
            height: Theme.ctlH
            radius: Theme.radiusSm
            color: Theme.e2
            border.width: Theme.hairline()
            border.color: Theme.borderHover
            opacity: Backend.scanning ? 0.5 : 1.0

            Text {
                anchors.centerIn: parent
                text: Backend.scanning ? "扫描中" : "重扫"
                color: Theme.textPrimary
                font.family: Theme.fontUi
                font.pixelSize: Theme.fs(11)
            }
            MouseArea {
                anchors.fill: parent
                enabled: !Backend.scanning
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.startScan()
            }
        }
    }
}
