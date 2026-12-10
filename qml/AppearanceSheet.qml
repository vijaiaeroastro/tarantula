// "Look": System / Light / Dark, six themes
// shown as swatches (the theme's accent gradient on its own background), and "Dark websites" (Chromium darkens
// pages that have no dark mode of their own; only while the app is dark). Changes apply as you tap.
import QtQuick
import Lomiri.Components

Item {
    id: look
    anchors.fill: parent
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: st.fast } }

    property bool shown: false
    property string mode: "system"
    property string themeName: "ember"
    property bool darkPages: false
    signal modePicked(string m)
    signal themePicked(string t)
    signal darkPagesPicked(bool on)
    function open() { shown = true }
    function close() { shown = false }

    Rectangle {
        anchors.fill: parent
        color: st.scrim
        MouseArea { anchors.fill: parent; onClicked: look.close() }
    }

    Shadow { anchors.fill: card; radius: card.radius }
    Rectangle {
        id: card
        anchors { left: parent.left; right: parent.right; margins: st.gap }
        y: look.shown ? parent.height - height - st.gap : parent.height + units.gu(2)
        Behavior on y { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
        height: col.height + units.gu(4)
        radius: st.radius
        color: st.surface
        border { width: units.dp(1); color: st.line }
        Behavior on color { ColorAnimation { duration: st.med } }
        MouseArea { anchors.fill: parent }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(2) }
            spacing: units.gu(2)

            Label {
                text: i18n.tr("Look")
                font.pixelSize: st.big
                font.weight: Font.DemiBold
                color: st.text
            }

            // System / Light / Dark: a segmented pill with a sliding highlight
            Rectangle {
                id: seg
                width: parent.width; height: units.gu(5)
                radius: height / 2
                color: st.surface2
                readonly property var modes: [{ k: "system", t: i18n.tr("System") }, { k: "light", t: i18n.tr("Light") },
                                              { k: "dark", t: i18n.tr("Dark") }]
                readonly property int current: Math.max(0, modes.map(function(m) { return m.k }).indexOf(look.mode))
                Rectangle {
                    x: units.gu(0.4) + seg.current * (seg.width - units.gu(0.8)) / 3
                    y: units.gu(0.4)
                    width: (seg.width - units.gu(0.8)) / 3; height: seg.height - units.gu(0.8)
                    radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: st.a1 }
                        GradientStop { position: 1; color: st.a2 }
                    }
                    Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 1 } }
                }
                Row {
                    anchors { fill: parent; margins: units.gu(0.4) }
                    Repeater {
                        model: seg.modes
                        delegate: AbstractButton {
                            width: parent.width / 3; height: parent.height
                            onClicked: look.modePicked(modelData.k)
                            Label {
                                anchors.centerIn: parent
                                text: modelData.t
                                font.pixelSize: st.small
                                font.weight: Font.DemiBold
                                color: index === seg.current ? st.inkOnAccent : st.sub
                                Behavior on color { ColorAnimation { duration: st.fast } }
                            }
                        }
                    }
                }
            }

            // themes
            Grid {
                id: swatches
                width: parent.width
                columns: 3
                rowSpacing: units.gu(1.5)
                readonly property real cell: width / 3
                Repeater {
                    model: st.order
                    delegate: AbstractButton {
                        readonly property var th: st.themes[modelData]
                        readonly property bool picked: look.themeName === modelData
                        width: swatches.cell; height: units.gu(11)
                        onClicked: look.themePicked(modelData)
                        Rectangle {                              // the theme's own background, with its gradient
                            id: tile
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top }
                            width: units.gu(8); height: width; radius: units.gu(2.2)
                            color: st.dark ? th.d[1] : th.l[1]
                            border { width: picked ? units.dp(3) : units.dp(1); color: picked ? st.accent : st.line }
                            scale: parent.pressed ? 0.92 : (picked ? 1.04 : 1)
                            Behavior on scale { NumberAnimation { duration: st.fast } }
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.55; height: width; radius: width / 2
                                gradient: Gradient {
                                    GradientStop { position: 0; color: th.a1 }
                                    GradientStop { position: 1; color: th.a2 }
                                }
                            }
                            Rectangle {                          // a sliver of its surface colour, like a bar
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: units.gu(1.1) }
                                height: units.dp(4); radius: height / 2
                                color: st.dark ? th.d[3] : th.l[3]
                            }
                        }
                        Label {
                            anchors { top: tile.bottom; topMargin: units.gu(0.8); horizontalCenter: parent.horizontalCenter }
                            text: th.name
                            font.pixelSize: st.tiny
                            font.weight: picked ? Font.DemiBold : Font.Normal
                            color: picked ? st.text : st.sub
                        }
                    }
                }
            }

            // dark websites
            AbstractButton {
                width: parent.width; height: units.gu(6)
                enabled: st.dark
                opacity: enabled ? 1 : 0.45
                onClicked: look.darkPagesPicked(!look.darkPages)
                Column {
                    anchors { left: parent.left; right: toggle.left; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                    Label { text: i18n.tr("Dark websites"); font.pixelSize: st.body; color: st.text }
                    Label {
                        width: parent.width
                        text: st.dark ? i18n.tr("Darken sites that are only light") : i18n.tr("Only in dark mode")
                        font.pixelSize: st.tiny; color: st.sub; elide: Text.ElideRight
                    }
                }
                Rectangle {
                    id: toggle
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: units.gu(6); height: units.gu(3.4); radius: height / 2
                    color: look.darkPages ? "transparent" : st.surface3
                    gradient: look.darkPages ? onGrad : null
                    Gradient {
                        id: onGrad
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: st.a1 }
                        GradientStop { position: 1; color: st.a2 }
                    }
                    Rectangle {
                        width: parent.height - units.gu(0.8); height: width; radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: look.darkPages ? parent.width - width - units.gu(0.4) : units.gu(0.4)
                        Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutBack } }
                        color: look.darkPages ? st.inkOnAccent : st.surface
                    }
                }
            }
        }
    }
}
