import QtQuick
import qs.Ui

BarWidget {
    id: root
    moduleName: "io.github.advocu.latin-maxims"

    readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
    readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

    function open() {
        if (panelLoader.item) panelLoader.item.open()
    }

    function close() {
        if (panelLoader.item) panelLoader.item.close()
    }

    function toggle() {
        if (panelLoader.item) panelLoader.item.toggle()
    }

    function closeForPopoutSwitch() {
        if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
    }

    function injectPanel() {
        if (!panelLoader.item) return
        panelLoader.item.bar = root.bar
        panelLoader.item.anchorItem = button
        panelLoader.item.hostWidget = root
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    onBarChanged: injectPanel()

    Loader {
        id: panelLoader
        active: true
        source: Qt.resolvedUrl("Panel.qml")
        visible: false
        onLoaded: {
            root.injectPanel()
            Qt.callLater(root.injectPanel)
        }
    }

    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: ""
        labelVisible: false
        hasVisualContent: true
        fixedWidth: Math.max(20, Math.round(button.barSize * 0.84))
        tooltipText: "Latin Maxims"
        onPressed: function(buttonCode) {
            if (buttonCode === Qt.LeftButton) root.toggle()
        }

        // A Roman portico: pediment, architrave, three columns, base.
        Canvas {
            id: iconCanvas
            anchors.centerIn: parent
            width: Math.max(14, Math.round(button.barSize * 0.56))
            height: width
            scale: button.pressScale
            antialiasing: true

            readonly property color strokeColor: button.active && button.useActiveColor
                ? button.activeColor : button.foreground

            onStrokeColorChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.scale(width / 24, height / 24)
                ctx.strokeStyle = strokeColor
                ctx.fillStyle = strokeColor
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.lineWidth = 1.8

                // Pediment
                ctx.beginPath()
                ctx.moveTo(2.5, 7.5)
                ctx.lineTo(12, 2.5)
                ctx.lineTo(21.5, 7.5)
                ctx.closePath()
                ctx.stroke()

                // Architrave and base
                ctx.beginPath()
                ctx.moveTo(3.5, 9.5)
                ctx.lineTo(20.5, 9.5)
                ctx.moveTo(2.5, 21)
                ctx.lineTo(21.5, 21)
                ctx.stroke()

                // Three columns
                ctx.lineWidth = 2.2
                ctx.beginPath()
                ctx.moveTo(6, 11.5); ctx.lineTo(6, 18.5)
                ctx.moveTo(12, 11.5); ctx.lineTo(12, 18.5)
                ctx.moveTo(18, 11.5); ctx.lineTo(18, 18.5)
                ctx.stroke()
            }
        }
    }
}
