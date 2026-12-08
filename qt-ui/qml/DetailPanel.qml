import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: panel
    color: Theme.panelBg

    property string familyName: ""
    property string sampleText: "永和九年 FontManager 0123"
    property var faces: []
    property int selectedFaceIndex: 0
    property var axisValues: ({})

    signal closeRequested()

    onFamilyNameChanged: {
        if (!familyName) {
            faces = []
            return
        }
        faces = Backend.familyFaces(familyName)
        selectedFaceIndex = 0
        resetAxes()
    }

    function currentFace() {
        if (!faces || faces.length === 0) return null
        var idx = Math.max(0, Math.min(selectedFaceIndex, faces.length - 1))
        return faces[idx]
    }

    function resetAxes() {
        var f = currentFace()
        var next = {}
        if (f && f.axes) {
            for (var i = 0; i < f.axes.length; ++i) {
                next[f.axes[i].tag] = f.axes[i].defaultVal
            }
        }
        axisValues = next
    }

    function variationQuery() {
        var parts = []
        for (var k in axisValues) {
            parts.push(k + ":" + Number(axisValues[k]).toFixed(1))
        }
        return parts.join(",")
    }

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: Theme.hairline()
        color: Theme.border
    }

    ScrollView {
        anchors.fill: parent
        anchors.margins: Theme.dp(16)
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: panel.width - Theme.dp(32)
            spacing: Theme.dp(14)

            // Header
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: panel.familyName
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(16)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Rectangle {
                    width: Theme.dp(26)
                    height: Theme.dp(26)
                    radius: Theme.radiusSm
                    color: closeMouse.containsMouse ? Theme.e3 : Theme.e1
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fs(12)
                    }
                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.closeRequested()
                    }
                }
            }

            // Style picker
            Flow {
                Layout.fillWidth: true
                spacing: Theme.dp(6)
                Repeater {
                    model: panel.faces
                    delegate: Rectangle {
                        property bool active: index === panel.selectedFaceIndex
                        height: Theme.dp(26)
                        width: styleTxt.implicitWidth + Theme.dp(16)
                        radius: Theme.radiusSm
                        color: active ? Theme.e4 : Theme.e1
                        border.width: Theme.hairline()
                        border.color: active ? Theme.accent : Theme.border

                        Text {
                            id: styleTxt
                            anchors.centerIn: parent
                            text: modelData.style
                            color: active ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fs(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                panel.selectedFaceIndex = index
                                panel.resetAxes()
                            }
                        }
                    }
                }
            }

            // Variable Font Axes
            ColumnLayout {
                visible: {
                    var f = panel.currentFace()
                    return f && f.axes && f.axes.length > 0
                }
                Layout.fillWidth: true
                spacing: Theme.dp(8)

                Text {
                    text: "可变字体轴"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    font.weight: Font.Medium
                }

                Repeater {
                    model: {
                        var f = panel.currentFace()
                        return (f && f.axes) ? f.axes : []
                    }
                    delegate: RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(8)
                        Text {
                            text: modelData.tag
                            color: Theme.textSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(42)
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: modelData.min
                            to: modelData.max
                            value: panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag]
                                : modelData.defaultVal
                            onMoved: {
                                var copy = Object.assign({}, panel.axisValues)
                                copy[modelData.tag] = value
                                panel.axisValues = copy
                            }
                        }
                        Text {
                            text: Math.round(panel.axisValues[modelData.tag] !== undefined
                                ? panel.axisValues[modelData.tag]
                                : modelData.defaultVal).toString()
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(11)
                            Layout.preferredWidth: Theme.dp(40)
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }

            // Multi-size Waterfall (24 / 32 / 44 / 60 px)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.dp(10)

                Text {
                    text: "字号瀑布流 (4K 原生光栅化)"
                    color: Theme.textTertiary
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fs(11)
                    font.weight: Font.Medium
                }

                Repeater {
                    model: [24, 32, 44, 60]
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(2)
                        Text {
                            text: modelData + " px"
                            color: Theme.textTertiary
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fs(10)
                        }
                        Item {
                            Layout.fillWidth: true
                            height: Math.round(modelData * 1.45)
                            clip: true
                            Image {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                asynchronous: true
                                cache: false
                                smooth: false
                                source: {
                                    var f = panel.currentFace()
                                    if (!f) return ""
                                    var w = Math.max(160, Math.round(panel.width - Theme.dp(40)))
                                    return "image://fontpreview/" + encodeURIComponent(f.id)
                                        + "?text=" + encodeURIComponent(panel.sampleText)
                                        + "&size=" + modelData
                                        + "&dpr=" + Math.max(1.0, Theme.dpr).toFixed(2)
                                        + "&w=" + w
                                        + "&color=" + encodeURIComponent(Theme.previewHex)
                                        + "&var=" + encodeURIComponent(panel.variationQuery())
                                }
                            }
                        }
                    }
                }
            }

            // Technical Metadata
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: metaCol.implicitHeight + Theme.dp(20)
                radius: Theme.radiusSm
                color: Theme.e1
                border.width: Theme.hairline()
                border.color: Theme.border

                ColumnLayout {
                    id: metaCol
                    anchors.fill: parent
                    anchors.margins: Theme.dp(10)
                    spacing: Theme.dp(6)

                    property var f: panel.currentFace()

                    Text {
                        text: "技术元数据"
                        color: Theme.textTertiary
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Medium
                    }
                    Text {
                        text: "PostScript: " + (metaCol.f ? metaCol.f.postscriptName : "-")
                        color: Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(11)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "格式: " + (metaCol.f ? metaCol.f.format.toUpperCase() : "-")
                              + "  ·  字形数: " + (metaCol.f ? metaCol.f.glyphCount : 0)
                              + "  ·  体积: " + (metaCol.f ? (metaCol.f.fileSize / 1024).toFixed(1) + " KB" : "-")
                        color: Theme.textSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(11)
                    }
                    Text {
                        text: metaCol.f ? metaCol.f.path : ""
                        color: Theme.textTertiary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fs(10)
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
