// Find in page: a field with the match count, previous / next, close. Sits where the bottom bar is, above the
// keyboard.
import QtQuick
import QtWebEngine
import Lomiri.Components

Rectangle {
    id: fb
    property var view
    property int matches: 0
    property int active: 0
    visible: false
    height: units.gu(6.5)
    color: st.surface

    function open() { visible = true; field.text = ""; matches = 0; field.forceActiveFocus() }
    function close() {
        visible = false
        if (view) view.findText("")
        Qt.inputMethod.hide()
    }
    function find(backward) {
        if (!view) return
        view.findText(field.text, backward ? WebEngineView.FindBackward : 0)
    }
    Connections {
        target: fb.view
        function onFindTextFinished(result) { fb.matches = result.numberOfMatches; fb.active = result.activeMatch }
    }

    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: units.dp(1); color: st.line }

    TextField {
        id: field
        anchors { left: parent.left; leftMargin: units.gu(1.5); right: count.left; rightMargin: units.gu(1)
                  verticalCenter: parent.verticalCenter }
        placeholderText: i18n.tr("Find in page")
        inputMethodHints: Qt.ImhNoPredictiveText
        onTextChanged: fb.find(false)
        onAccepted: fb.find(false)
    }
    Label {
        id: count
        anchors { right: prev.left; verticalCenter: parent.verticalCenter; rightMargin: units.gu(0.5) }
        text: field.text === "" ? "" : (fb.matches ? fb.active + "/" + fb.matches : "0/0")
        color: fb.matches || field.text === "" ? st.sub : st.danger
        font.pixelSize: st.small
    }
    FindButton { id: prev; anchors.right: next.left; icon: "go-up"; onClicked: fb.find(true) }
    FindButton { id: next; anchors.right: closeBtn.left; icon: "go-down"; onClicked: fb.find(false) }
    FindButton { id: closeBtn; anchors.right: parent.right; anchors.rightMargin: units.gu(0.5); icon: "close"; onClicked: fb.close() }

    component FindButton: AbstractButton {
        property string icon
        width: units.gu(5); height: parent.height
        Icon { anchors.centerIn: parent; width: units.gu(2.4); height: width; name: parent.icon; color: st.text }
    }
}
