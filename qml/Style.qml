// Tarantula's look: one place for colours, type and motion. Six themes, each an accent gradient with surfaces tinted to
// match, in dark and light; mode = "system" (follows the phone), "light" or "dark". Ember (night purple + amber,
// from the icon) is the default.
import QtQuick
import Lomiri.Components

QtObject {
    property string mode: "system"
    property string themeName: "ember"
    property bool systemDark: true                 // the phone's theme (Main.qml keeps it current)
    property bool lowEnergy: false                 // low energy mode: no motion at all
    readonly property bool dark: mode === "dark" || (mode === "system" && systemDark)

    // name: shown in the picker; a1/a2: the accent gradient; ink: text on the gradient;
    // d / l: dark / light surfaces [bg, surface, surface2, surface3, line] and text [text, sub, faint]
    readonly property var themes: ({
        ember:  { name: "Ember",  a1: "#FFB347", a2: "#F0620C", ink: "#1B0F05", accentDark: "#FF9A2E", accentLight: "#D9530A",
                  d: ["#120D1A", "#1D1628", "#2A2138", "#372B49", "#342A45", "#F3EEF9", "#A79BB8", "#6E6380"],
                  l: ["#F6F3FA", "#FFFFFF", "#EFEAF6", "#E4DCEF", "#E2DAEC", "#1B1424", "#6B5F7B", "#A59BB3"] },
        aurora: { name: "Aurora", a1: "#2DD4BF", a2: "#6366F1", ink: "#FFFFFF", accentDark: "#5EEAD4", accentLight: "#4F46E5",
                  d: ["#0B1016", "#141B24", "#1D2632", "#273241", "#24303D", "#EEF3F8", "#8C9BAE", "#5A6878"],
                  l: ["#F3F6FA", "#FFFFFF", "#EAF0F6", "#DEE6EF", "#DCE4EE", "#111827", "#5B6B7F", "#9AA7B8"] },
        ocean:  { name: "Ocean",  a1: "#38BDF8", a2: "#2563EB", ink: "#FFFFFF", accentDark: "#60C6FA", accentLight: "#1D5FD8",
                  d: ["#09111E", "#111C2D", "#19273C", "#22324B", "#203049", "#ECF3FC", "#8CA0BC", "#566A86"],
                  l: ["#F2F7FD", "#FFFFFF", "#E8F0FA", "#DAE6F5", "#D8E3F2", "#0C1A2E", "#566B87", "#97A8C0"] },
        rose:   { name: "Rose",   a1: "#FB7185", a2: "#C026D3", ink: "#FFFFFF", accentDark: "#FF8FA3", accentLight: "#C0267A",
                  d: ["#170B13", "#22121D", "#311A2A", "#3F2337", "#3A2133", "#FAEEF5", "#B897AC", "#7A5D70"],
                  l: ["#FBF4F8", "#FFFFFF", "#F7EAF2", "#F0DCE9", "#EED9E6", "#2A0F1F", "#7D5D71", "#B59AAB"] },
        forest: { name: "Forest", a1: "#A3E635", a2: "#16A34A", ink: "#08140B", accentDark: "#8EE26B", accentLight: "#15803D",
                  d: ["#0B130E", "#132018", "#1B2D21", "#243A2B", "#22372A", "#EEF7F0", "#8FA898", "#5A7263"],
                  l: ["#F3F8F4", "#FFFFFF", "#E9F2EB", "#DBEADF", "#D9E8DD", "#0E1F14", "#587060", "#97AD9F"] },
        mono:   { name: "Graphite", a1: "#F5F5F5", a2: "#9CA3AF", ink: "#111111", accentDark: "#E5E7EB", accentLight: "#1F2937",
                  d: ["#0E0E10", "#18181B", "#232327", "#2E2E33", "#2C2C31", "#F4F4F5", "#A1A1AA", "#6B6B74"],
                  l: ["#F4F4F5", "#FFFFFF", "#ECECEE", "#E0E0E4", "#DEDEE2", "#111113", "#5F5F68", "#A0A0A8"] }
    })
    readonly property var order: ["ember", "aurora", "ocean", "rose", "forest", "mono"]
    readonly property var t: themes[themeName] || themes.ember
    readonly property var s: dark ? t.d : t.l

    // surfaces
    readonly property color bg:        s[0]
    readonly property color surface:   s[1]
    readonly property color surface2:  s[2]
    readonly property color surface3:  s[3]
    readonly property color line:      s[4]
    readonly property color scrim:     dark ? "#B3000000" : "#66000000"
    // text
    readonly property color text:      s[5]
    readonly property color sub:       s[6]
    readonly property color faint:     s[7]
    // accent
    readonly property color a1:        t.a1
    readonly property color a2:        t.a2
    readonly property color accent:    dark ? t.accentDark : t.accentLight
    readonly property color inkOnAccent: t.ink
    readonly property color purple:    "#4B237F"
    readonly property color priv:      dark ? "#B794F4" : "#6B3FB5"   // private tabs
    readonly property color danger:    dark ? "#FF5C7A" : "#D61F45"
    readonly property color safe:      dark ? "#7FD8A6" : "#1E8E57"
    // type (pixel sizes from grid units, so they follow the device scale)
    readonly property real hero:  units.gu(3.8)
    readonly property real big:   units.gu(2.4)
    readonly property real body:  units.gu(1.95)
    readonly property real small: units.gu(1.6)
    readonly property real tiny:  units.gu(1.35)
    // shape and motion
    readonly property real radius: units.gu(3)
    readonly property real gap: units.gu(1.2)
    readonly property int fast: lowEnergy ? 0 : 140
    readonly property int med: lowEnergy ? 0 : 240
    readonly property int slow: lowEnergy ? 0 : 380
}
