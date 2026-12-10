// Content Hub, outwards: share a link or a piece of text with another app (Telegram, Messages, ...), or hand a
// downloaded file to an app, to open it (Document Viewer, Gallery, Music, ...) or to share it.
import QtQuick
import Lomiri.Components
import Lomiri.Content

Rectangle {
    id: sp
    anchors.fill: parent
    visible: false
    z: 40
    color: theme.palette.normal.background

    property string link: ""
    property string text: ""
    property string file: ""                     // a local path: share or open it
    property string mime: ""
    property bool opening: false                 // open (to an app that shows it) rather than share
    function share(u, t) { link = u || ""; text = t || ""; file = ""; opening = false; visible = true }
    function shareFile(path, m) { link = ""; text = ""; file = path; mime = m || ""; opening = false; visible = true }
    function openFile(path, m) { link = ""; text = ""; file = path; mime = m || ""; opening = true; visible = true }

    function typeFor(m, path) {
        m = String(m || "").toLowerCase()
        var ext = String(path).toLowerCase().replace(/^.*\./, "")
        if (/^image\//.test(m) || /^(jpe?g|png|gif|webp|heic|bmp)$/.test(ext)) return ContentType.Pictures
        if (/^video\//.test(m) || /^(mp4|webm|mkv|mov|3gp)$/.test(ext)) return ContentType.Videos
        if (/^audio\//.test(m) || /^(mp3|ogg|opus|m4a|flac|wav|aac)$/.test(ext)) return ContentType.Music
        if (/vcard/.test(m) || ext === "vcf") return ContentType.Contacts
        if (/^text\/|pdf|document|msword|sheet|presentation|epub/.test(m) || /^(pdf|txt|odt|docx?|xlsx?|pptx?|epub|md|csv)$/.test(ext))
            return ContentType.Documents
        return ContentType.All
    }

    MouseArea { anchors.fill: parent }

    ContentPeerPicker {
        anchors.fill: parent
        visible: sp.visible
        showTitle: true
        contentType: sp.file !== "" ? sp.typeFor(sp.mime, sp.file) : sp.link !== "" ? ContentType.Links : ContentType.Text
        handler: sp.file !== "" && sp.opening ? ContentHandler.Destination : ContentHandler.Share
        onPeerSelected: {
            var transfer = peer.request()
            if (transfer) {
                var props = sp.file !== "" ? { url: "file://" + sp.file }
                          : sp.link !== "" ? { url: sp.link, text: sp.text } : { text: sp.text }
                transfer.items = [itemTpl.createObject(sp, props)]
                transfer.state = ContentTransfer.Charged
            }
            sp.visible = false
        }
        onCancelPressed: sp.visible = false
    }
    Component { id: itemTpl; ContentItem {} }
}
