import QtQuick
import "MaximsData.js" as MaximsData
import "Search.js" as Search

// Holds the bundled dictionary and its search index. Panel.qml creates this
// through a Loader on the first panel open, so MaximsData.js is read then and
// not at shell startup. It stays in memory while the panel exists.
Item {
    id: root

    property var index: null
    property int entryCount: 0
    property real loadMs: 0
    property string error: ""

    Component.onCompleted: {
        var started = Date.now()
        var data = MaximsData.DATA
        if (!data || data.schemaVersion !== 1 || !data.entries || data.entries.length === 0) {
            root.error = "The dictionary data is missing or has an unknown format."
            return
        }
        root.index = Search.buildIndex(data.entries)
        root.entryCount = data.entries.length
        root.loadMs = Date.now() - started
        console.info("latin-maxims: indexed " + root.entryCount + " entries in " + root.loadMs + " ms")
    }
}
