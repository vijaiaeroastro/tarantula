// Pill-shaped button: primary = the ember gradient, otherwise a quiet surface pill.
import QtQuick
import Lomiri.Components

AbstractButton {
    id: pb
    property string text: ""
    property bool primary: false
    property bool danger: false
    implicitWidth: lbl.implicitWidth + units.gu(4.5)
    implicitHeight: units.gu(4.8)
    scale: pressed ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: st.fast } }
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: pb.primary ? "transparent" : st.surface2
        gradient: pb.primary ? ember : null
        Gradient {
            id: ember
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: st.a1 }
            GradientStop { position: 1; color: st.a2 }
        }
    }
    Label {
        id: lbl
        anchors.centerIn: parent
        text: pb.text
        font.pixelSize: st.body
        font.weight: Font.DemiBold
        color: pb.primary ? st.inkOnAccent : (pb.danger ? st.danger : st.text)
    }
}
