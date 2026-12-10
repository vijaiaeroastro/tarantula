// A faint spider web drawn behind the start and error pages: spokes and rings around a centre point.
import QtQuick

Canvas {
    id: web
    property real centreX: width / 2
    property real centreY: height / 2
    property real strength: 0.07
    property color ink: st.dark ? "#FFFFFF" : st.purple
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onInkChanged: requestPaint()
    onPaint: {
        var c = getContext("2d")
        c.reset()
        c.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, strength)
        c.lineWidth = Math.max(1, width / 360)
        var spokes = 14, R = Math.sqrt(width * width + height * height)
        for (var k = 0; k < spokes; k++) {
            var a = 2 * Math.PI * k / spokes + 0.2
            c.beginPath(); c.moveTo(centreX, centreY)
            c.lineTo(centreX + R * Math.cos(a), centreY + R * Math.sin(a)); c.stroke()
        }
        // rings sag a little between spokes, like real silk
        var step = width / 5.5
        for (var r = step * 0.6; r < R; r += step) {
            c.beginPath()
            for (var j = 0; j <= spokes; j++) {
                var a0 = 2 * Math.PI * j / spokes + 0.2
                var x = centreX + r * Math.cos(a0), y = centreY + r * Math.sin(a0)
                if (j === 0) { c.moveTo(x, y); continue }
                var am = a0 - Math.PI / spokes, rm = r * 0.9
                c.quadraticCurveTo(centreX + rm * Math.cos(am), centreY + rm * Math.sin(am), x, y)
            }
            c.stroke()
            step *= 1.12
        }
    }
}
