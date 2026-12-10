// Uploads: a page's file input (<input type=file>) picks through Content Hub (Gallery, Camera, File Manager, ...).
// The picked files arrive as local copies, which go back to the page.
import QtQuick
import QtWebEngine
import Lomiri.Components
import Lomiri.Content

Rectangle {
    id: fp
    anchors.fill: parent
    visible: false
    z: 40
    color: theme.palette.normal.background

    property var request: null
    property var transfer: null
    function pick(r) { request = r; visible = true }
    function finish(urls) {
        if (request) {
            if (urls && urls.length) request.dialogAccept(urls)
            else request.dialogReject()
        }
        request = null
        visible = false
    }

    readonly property string accepts: request ? String(request.acceptedMimeTypes || "") : ""
    readonly property var type: /^image\/|\.(jpe?g|png|gif|webp)/i.test(accepts) && !/video/i.test(accepts) ? ContentType.Pictures
                              : /^video\//i.test(accepts) ? ContentType.Videos
                              : /^audio\//i.test(accepts) ? ContentType.Music
                              : ContentType.All

    MouseArea { anchors.fill: parent }

    ContentPeerPicker {
        anchors.fill: parent
        visible: fp.visible
        showTitle: true
        contentType: fp.type
        handler: ContentHandler.Source
        onPeerSelected: {
            peer.selectionType = fp.request && fp.request.mode === FileDialogRequest.FileModeOpenMultiple
                               ? ContentTransfer.Multiple : ContentTransfer.Single
            fp.transfer = peer.request()
            fp.visible = false
        }
        onCancelPressed: fp.finish([])
    }
    Connections {
        target: fp.transfer
        function onStateChanged() {
            var t = fp.transfer
            if (t.state === ContentTransfer.Charged) {
                var urls = []
                for (var i = 0; i < t.items.length; i++) urls.push(String(t.items[i].url))
                fp.finish(urls)                  // no finalize(): it would delete the copies before the page uploads
                fp.transfer = null
            } else if (t.state === ContentTransfer.Aborted || t.state === ContentTransfer.Finalized) {
                if (fp.request) fp.finish([])
                fp.transfer = null
            }
        }
    }
}
