pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Search.js" as Search

// Search panel for the bundled Latin maxims. Fully offline: the dictionary is
// a local JavaScript module loaded on the first open and searched in memory.
//
// Keys: type to search; Down or Up moves into the results; Enter opens the
// detail; Left, Backspace or Esc goes back from the detail. Esc clears the
// search, and Esc on an empty search closes the panel.
Panel {
    id: root
    moduleName: "io.github.advocu.latin-maxims"
    manageIpc: false

    property var anchorItem: null
    property var hostWidget: null

    readonly property color textColor: root.barForeground
    readonly property color bodyText: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.90)
    readonly property color secondaryText: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.70)
    readonly property color accentColor: Commons.Color.accent
    readonly property color warnColor: Commons.Color.warning
    readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family

    readonly property var store: storeLoader.item
    readonly property bool ready: !!(root.store && root.store.index)
    readonly property string loadError: storeLoader.status === Loader.Error
        ? "The dictionary file (MaximsData.js) is missing from this install."
        : (root.store && root.store.error ? root.store.error : "")

    property string query: ""
    property var results: []
    property int selectedIndex: -1
    property var detail: null
    property int detailFromIndex: -1

    onOpenedChanged: {
        if (root.opened) storeLoader.active = true
        else root.selectedIndex = -1
    }

    function open() {
        storeLoader.active = true
        root.controller.show()
    }

    function close() {
        root.selectedIndex = -1
        root.controller.hide()
    }

    function switchPanel(direction) {
        if (root.bar && typeof root.bar.switchPanelFrom === "function")
            return root.bar.switchPanelFrom(root.hostWidget || root, direction)
        return false
    }

    function runSearch() {
        root.selectedIndex = -1
        root.results = root.ready ? Search.search(root.store.index, root.query) : []
    }

    function select(index) {
        if (index < 0 || root.results.length === 0) {
            root.selectedIndex = -1
            searchField.forceActiveFocus()
            return
        }
        root.selectedIndex = Math.min(index, root.results.length - 1)
        resultsView.forceActiveFocus()
        resultsView.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    }

    function openDetail(entry, fromIndex) {
        if (!entry) return
        root.detail = entry
        root.detailFromIndex = fromIndex
        detailFlick.contentY = 0
        keyCatcher.forceActiveFocus()
    }

    function closeDetail() {
        root.detail = null
        if (root.detailFromIndex >= 0 && root.detailFromIndex < root.results.length) root.select(root.detailFromIndex)
        else searchField.forceActiveFocus()
    }

    function clearOrClose() {
        if (root.query.length > 0) {
            searchField.text = ""
            searchField.forceActiveFocus()
        } else {
            root.close()
        }
    }

    // Typing while the list or the detail has focus goes to the search line.
    function typeIntoSearch(text) {
        root.detail = null
        if (text === "\b") searchField.text = searchField.text.substring(0, Math.max(0, searchField.text.length - 1))
        else searchField.text += text
        searchField.forceActiveFocus()
    }

    function scrollDetail(dy) {
        var step = Style.space(48)
        var maxY = Math.max(0, detailFlick.contentHeight - detailFlick.height)
        detailFlick.contentY = Math.max(0, Math.min(maxY, detailFlick.contentY + dy * step))
    }

    Loader {
        id: storeLoader
        active: false
        source: Qt.resolvedUrl("MaximsStore.qml")
        visible: false
        onLoaded: root.runSearch()
    }

    component SectionLabel: Text {
        width: parent ? parent.width : 0
        textFormat: Text.PlainText
        color: root.secondaryText
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
    }

    component Body: Text {
        width: parent ? parent.width : 0
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: root.bodyText
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
    }

    component LinkList: Column {
        id: linkList
        property var items: []
        width: parent ? parent.width : 0
        spacing: Style.space(2)

        Repeater {
            model: linkList.items
            delegate: Text {
                id: link
                required property var modelData
                width: linkList.width
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: link.modelData.note ? link.modelData.lemma + " \u2014 " + link.modelData.note : link.modelData.lemma
                color: linkMouse.containsMouse ? root.accentColor : root.bodyText
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.italic: true

                MouseArea {
                    id: linkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var target = root.store.index.byId[link.modelData.id]
                        if (target) root.openDetail(target, root.detailFromIndex)
                    }
                }
            }
        }
    }

    KeyboardPanel {
        id: panel
        anchorItem: root.anchorItem
        owner: root.hostWidget || root
        bar: root.bar
        open: root.opened
        focusTarget: searchField
        contentWidth: panel.fittedContentWidth(Style.space(460))
        contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight)

        PanelKeyCatcher {
            id: keyCatcher
            anchors.fill: parent
            blocked: searchField.activeFocus || resultsView.activeFocus
            onCloseRequested: root.detail ? root.closeDetail() : root.clearOrClose()
            onTabRequested: function(direction) { root.switchPanel(direction) }
            onMoveRequested: function(dx, dy) {
                if (!root.detail) return
                if (dx < 0) root.closeDetail()
                else if (dy !== 0) root.scrollDetail(dy)
            }
            onTextKey: function(text, modifiers) {
                if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
                if (text === "\b" && root.detail) root.closeDetail()
                else if (text.charCodeAt(0) >= 32 || text === "\b") root.typeIntoSearch(text)
            }

            Column {
                id: mainColumn
                width: parent.width
                spacing: Style.space(10)

                TextField {
                    id: searchField
                    width: parent.width
                    placeholderText: "Search Latin or English"
                    foreground: root.textColor
                    font.family: root.fontFamily
                    maximumLength: 120
                    onTextChanged: {
                        root.query = text
                        root.detail = null
                        root.runSearch()
                    }
                    Keys.onPressed: function(event) {
                        if (event.key === Qt.Key_Escape) {
                            root.clearOrClose()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                            if (root.results.length > 0) root.select(event.key === Qt.Key_Down ? 0 : root.results.length - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.results.length > 0) root.openDetail(root.results[0].entry, 0)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            root.switchPanel(event.key === Qt.Key_Backtab ? -1 : 1)
                            event.accepted = true
                        }
                    }
                }

                // ---- Status line: load error, empty prompt, or no matches
                Text {
                    width: parent.width
                    visible: !root.detail && (root.loadError !== "" || root.results.length === 0)
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: root.loadError !== "" ? root.loadError
                        : !root.ready ? "Loading\u2026"
                        : root.query.trim() === "" ? "Type a maxim in Latin, or English words such as \u201cburden of proof\u201d."
                        : "No maxims match \u201c" + root.query.trim() + "\u201d."
                    color: root.loadError !== "" ? root.warnColor : root.secondaryText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                }

                // ---- Results
                ListView {
                    id: resultsView
                    width: parent.width
                    visible: !root.detail && root.results.length > 0
                    height: visible ? Math.min(contentHeight, Style.space(360)) : 0
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    spacing: Style.space(2)
                    model: root.results
                    keyNavigationEnabled: false
                    highlightFollowsCurrentItem: false

                    Keys.onPressed: function(event) {
                        if (event.key === Qt.Key_Escape) {
                            root.clearOrClose()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down) {
                            if (root.selectedIndex < root.results.length - 1) root.select(root.selectedIndex + 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up) {
                            root.select(root.selectedIndex - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.selectedIndex >= 0) root.openDetail(root.results[root.selectedIndex].entry, root.selectedIndex)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            root.switchPanel(event.key === Qt.Key_Backtab ? -1 : 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Backspace) {
                            root.typeIntoSearch("\b")
                            event.accepted = true
                        } else if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                                   && event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
                            root.typeIntoSearch(event.text)
                            event.accepted = true
                        }
                    }

                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool selected: root.selectedIndex === row.index
                        width: resultsView.width
                        height: rowColumn.implicitHeight + Style.space(8)
                        radius: Style.cornerRadius
                        color: row.selected || rowMouse.containsMouse
                            ? Style.selectionFillFor(root.textColor, root.accentColor) : "transparent"

                        Column {
                            id: rowColumn
                            x: Style.space(6)
                            y: Style.space(4)
                            width: row.width - Style.space(12)
                            spacing: Style.space(1)

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: row.modelData.entry.lemma
                                color: row.selected ? root.accentColor : root.textColor
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.body
                                font.bold: true
                                font.italic: true
                            }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: row.modelData.line
                                color: root.secondaryText
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.bodySmall
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openDetail(row.modelData.entry, row.index)
                        }
                    }
                }

                // ---- Detail
                Flickable {
                    id: detailFlick
                    width: parent.width
                    visible: !!root.detail
                    height: visible ? Math.min(detailColumn.implicitHeight, Style.space(420)) : 0
                    contentWidth: width
                    contentHeight: detailColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    Column {
                        id: detailColumn
                        width: detailFlick.width
                        spacing: Style.space(6)

                        readonly property var entry: root.detail || ({})
                        readonly property var related: root.detail && root.ready ? Search.links(root.store.index, root.detail.related) : []
                        readonly property var contrary: root.detail && root.ready ? Search.links(root.store.index, root.detail.contrary) : []
                        readonly property var examples: root.detail && root.detail.examples ? root.detail.examples : []

                        Row {
                            width: parent.width
                            spacing: Style.space(8)

                            Button {
                                id: backButton
                                text: "Back"
                                bordered: true
                                foreground: root.textColor
                                fontFamily: root.fontFamily
                                onClicked: root.closeDetail()
                            }

                            Text {
                                width: parent.width - backButton.width - parent.spacing
                                anchors.verticalCenter: backButton.verticalCenter
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                text: detailColumn.entry.lemma || ""
                                color: root.textColor
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.title
                                font.bold: true
                                font.italic: true
                            }
                        }

                        SectionLabel { text: "Literal"; visible: !!detailColumn.entry.literal }
                        Body { text: detailColumn.entry.literal || ""; visible: !!detailColumn.entry.literal }

                        SectionLabel { text: "Meaning"; visible: !!detailColumn.entry.meaning }
                        Body { text: detailColumn.entry.meaning || ""; visible: !!detailColumn.entry.meaning }

                        SectionLabel { text: "Related"; visible: detailColumn.related.length > 0 }
                        LinkList { items: detailColumn.related; visible: detailColumn.related.length > 0 }

                        SectionLabel { text: "Contrary or limiting"; visible: detailColumn.contrary.length > 0 }
                        LinkList { items: detailColumn.contrary; visible: detailColumn.contrary.length > 0 }

                        SectionLabel { text: "Examples"; visible: detailColumn.examples.length > 0 }
                        Repeater {
                            model: detailColumn.examples
                            delegate: Body {
                                id: example
                                required property var modelData
                                text: "\u2022 " + (example.modelData.text || "")
                            }
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            text: "Source: " + Search.sourceLine(root.detail)
                            visible: Search.sourceLine(root.detail) !== ""
                            color: root.secondaryText
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.caption
                        }
                    }
                }

                // ---- Footer
                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: (root.ready ? root.store.entryCount + " maxims, offline. " : "")
                        + "A historical and linguistic reference, not legal advice."
                    color: root.secondaryText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.italic: true
                }
            }
        }
    }
}
