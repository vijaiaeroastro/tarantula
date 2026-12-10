// A page's dialogs, drawn in Lomiri style instead of Qt's desktop ones: alert / confirm / prompt / "leave this
// page?", HTTP sign-in, certificate problems. open({ title, message, fields: [{ placeholder, text, password }],
// buttons: [{ text, primary, run: function(values) }], dismiss: function }). values = the fields' texts in order.
// Tapping outside runs dismiss (the page's "cancel").
import QtQuick
import Lomiri.Components

Item {
    id: dlg
    anchors.fill: parent
    visible: shown
    z: 50

    property bool shown: false
    property var spec: ({})
    property var values: []
    function open(s) {
        spec = s
        values = (s.fields || []).map(function(f) { return f.text || "" })
        shown = true
        if ((s.fields || []).length) focusTimer.start()
    }
    function finish(button) {
        shown = false
        Qt.inputMethod.hide()
        if (button) button.run(values)
        else if (spec.dismiss) spec.dismiss()
    }
    Timer { id: focusTimer; interval: 50; onTriggered: { var f = fieldRep.itemAt(0); if (f) f.forceActiveFocus() } }

    Rectangle {
        anchors.fill: parent
        color: st.scrim
        opacity: dlg.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: st.fast } }
        MouseArea { anchors.fill: parent; onClicked: dlg.finish(null) }
    }

    Shadow { anchors.fill: box; radius: box.radius }
    Rectangle {
        id: box
        anchors.centerIn: parent
        scale: dlg.shown ? 1 : 0.9
        Behavior on scale { NumberAnimation { duration: st.med; easing.type: Easing.OutBack } }
        anchors.verticalCenterOffset: -root.keyboardHeight / 2
        width: Math.min(parent.width - units.gu(4), units.gu(50))
        height: col.height + units.gu(4)
        radius: units.gu(2.5)
        color: st.surface
        border { width: units.dp(1); color: st.line }
        MouseArea { anchors.fill: parent }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(2.5) }
            spacing: units.gu(1.6)

            Label {
                width: parent.width
                visible: text !== ""
                text: dlg.spec.title || ""
                font.pixelSize: st.big
                font.weight: Font.DemiBold
                color: st.text
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            Label {
                width: parent.width
                visible: text !== ""
                text: dlg.spec.message || ""
                wrapMode: Text.Wrap
                maximumLineCount: 14
                elide: Text.ElideRight
                font.pixelSize: st.body
                color: st.sub
            }
            Repeater {
                id: fieldRep
                model: dlg.spec.fields || []
                delegate: TextField {
                    width: col.width
                    placeholderText: modelData.placeholder || ""
                    text: modelData.text || ""
                    echoMode: modelData.password ? TextInput.Password : TextInput.Normal
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    onTextChanged: { var v = dlg.values.slice(); v[index] = text; dlg.values = v }
                    onAccepted: {
                        var next = fieldRep.itemAt(index + 1)
                        if (next) next.forceActiveFocus()
                        else dlg.finish((dlg.spec.buttons || []).filter(function(b) { return b.primary })[0] || null)
                    }
                }
            }
            Row {
                anchors.right: parent.right
                spacing: units.gu(1)
                Repeater {
                    model: dlg.spec.buttons || []
                    delegate: PillButton {
                        text: modelData.text
                        primary: !!modelData.primary
                        onClicked: dlg.finish(modelData)
                    }
                }
            }
        }
    }
}
