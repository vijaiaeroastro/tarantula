// A short message floating above the bar ("Link copied", "Opened in a new tab"); fades after two seconds.
// With an action ("Downloaded x.pdf" + Open) it stays five seconds and the action is a button on the right.
import QtQuick
import Lomiri.Components

Item {
    id: toast
    anchors.fill: parent
    z: 70
    property string text: ""
    property string actionText: ""
    property var action: null
    function show(t, actText, act) {
        text = t; actionText = actText || ""; action = act || null
        hide.interval = action ? 5000 : 2200
        card.shown = true; hide.restart()
    }
    Timer { id: hide; interval: 2200; onTriggered: card.shown = false }

    Rectangle {
        id: card
        property bool shown: false
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                  bottomMargin: root.keyboardHeight + bar.space + units.gu(2) + (shown ? 0 : -units.gu(2)) }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
        width: Math.min(toast.width - units.gu(6), msg.implicitWidth + units.gu(4) + (act.visible ? act.width + units.gu(1) : 0))
        height: units.gu(5)
        radius: height / 2
        color: st.dark ? st.surface3 : "#2A2233"
        opacity: shown ? 0.97 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: st.fast } }
        Label {
            id: msg
            anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: units.gu(2) }
            width: Math.min(implicitWidth, card.width - units.gu(4) - (act.visible ? act.width + units.gu(1) : 0))
            text: toast.text
            font.pixelSize: st.small
            font.weight: Font.DemiBold
            color: st.dark ? st.text : "#FFFFFF"
            elide: Text.ElideRight
        }
        AbstractButton {
            id: act
            visible: toast.action !== null && toast.actionText !== ""
            anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: units.gu(0.5) }
            width: actLabel.implicitWidth + units.gu(3); height: units.gu(4)
            onClicked: { var a = toast.action; card.shown = false; toast.action = null; if (a) a() }
            Rectangle { anchors.fill: parent; radius: height / 2; color: st.accent; opacity: act.pressed ? 0.75 : 1 }
            Label {
                id: actLabel
                anchors.centerIn: parent
                text: toast.actionText
                font.pixelSize: st.small
                font.weight: Font.DemiBold
                color: "#FFFFFF"
            }
        }
    }
}
