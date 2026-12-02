pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Search.js" as Search

// Search panel for the bundled Latin maxims. Fully offline: the dictionary is
// a local JavaScript module loaded on the first open and searched in memory.
//
// Keys: type to search; Down or Up moves through a list; Enter opens the
// detail; Left, Backspace or Esc goes back. Esc clears the search, and Esc
// on an empty search closes the panel. Ctrl+Left or Ctrl+Right moves between
// tabs (plain Tab still switches bar panels).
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

    property var store: null
    property var dataImporter: null
    property bool storeFailed: false
    property var clock: null
    property var todayMaxim: null

    readonly property bool ready: !!(root.store && root.store.index)
    readonly property string loadError: root.storeFailed
        ? "The dictionary file (MaximsData.js) is missing from this install."
        : (root.store && root.store.error ? root.store.error : "")

    property string query: ""
    property var results: []
    property int selectedIndex: -1
    property var detail: null
    property int detailFromIndex: -1

    property string tab: "home"
    property string themeFilter: ""
    property string azLetter: ""
    property string lookupWord: ""
    property var shuffled: null
    property var playQ: null
    property int playScore: 0
    property int playAsked: 0
    property int playPicked: -1
    property string copyFlash: ""

    readonly property bool browsing: root.query.trim() === "" && !root.detail && root.lookupWord === ""
    readonly property bool showThemesTab: root.ready && Search.hasThemes(root.store.entries)
    readonly property bool showFamousTab: root.ready && Search.hasFamous(root.store.entries, root.store.bundle)
    readonly property bool showPlayTab: root.ready && Search.playAvailable(root.store.entries)
    readonly property var tabNames: {
        var t = ["home"]
        if (root.showThemesTab) t.push("themes")
        if (root.showFamousTab) t.push("famous")
        t.push("az")
        if (root.showPlayTab) t.push("play")
        return t
    }

    onOpenedChanged: {
        if (root.opened) {
            root.requestStore()
            root.refreshTodayMaxim()
        } else {
            root.selectedIndex = -1
        }
    }

    onClockChanged: root.refreshTodayMaxim()

    function open() {
        root.requestStore()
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

    function visibleTabNames() {
        return root.tabNames
    }

    function selectTab(name) {
        var tabs = root.tabNames
        var ok = false
        for (var i = 0; i < tabs.length; i++) if (tabs[i] === name) ok = true
        if (!ok) name = "home"
        root.tab = name
        root.detail = null
        root.lookupWord = ""
        root.selectedIndex = -1
        if (name !== "themes") root.themeFilter = ""
        if (name !== "az") root.azLetter = ""
        if (name === "play" && !root.playQ) root.startPlay()
        root.refreshBrowse()
    }

    function cycleTab(dir) {
        var tabs = root.tabNames
        var i = 0
        for (var k = 0; k < tabs.length; k++) if (tabs[k] === root.tab) i = k
        var n = tabs.length
        root.selectTab(tabs[((i + dir) % n + n) % n])
    }

    function runSearch() {
        root.selectedIndex = -1
        if (root.ready && root.query.trim() !== "") {
            root.lookupWord = ""
            root.results = Search.search(root.store.index, root.query)
        } else {
            root.refreshBrowse()
        }
        root.refreshTodayMaxim()
    }

    function refreshBrowse() {
        if (!root.ready || root.query.trim() !== "") return
        if (root.lookupWord !== "") {
            root.results = Search.asResults(Search.entriesContainingWord(root.store.entries, root.lookupWord))
            return
        }
        if (root.tab === "famous")
            root.results = Search.asResults(Search.famousEntries(root.store.entries, root.store.bundle))
        else if (root.tab === "themes" && root.themeFilter)
            root.results = Search.asResults(Search.entriesWithTheme(root.store.entries, root.themeFilter))
        else if (root.tab === "az" && root.azLetter)
            root.results = Search.asResults(Search.entriesWithLetter(root.store.entries, root.azLetter))
        else
            root.results = []
    }

    function dateNow() {
        return root.clock ? root.clock : new Date()
    }

    function refreshTodayMaxim() {
        root.todayMaxim = (root.ready && root.store && root.store.entries && root.query.trim() === "")
            ? Search.maximOfTheDay(root.store.entries, root.dateNow())
            : null
    }

    function requestStore() {
        if (root.store || root.storeFailed) return
        var importer = null
        try {
            importer = Qt.createQmlObject(
                'import QtQuick; import "MaximsData.js" as MD; QtObject { readonly property var data: MD.DATA }',
                root,
                Qt.resolvedUrl("Panel.qml").toString()
            )
        } catch (e) {
            root.storeFailed = true
            return
        }
        if (!importer) {
            root.storeFailed = true
            return
        }
        root.dataImporter = importer
        var started = Date.now()
        var data = importer.data
        if (!data || data.schemaVersion !== 1 || !data.entries || data.entries.length === 0) {
            storeHolder.error = "The dictionary data is missing or has an unknown format."
            root.store = storeHolder
            return
        }
        storeHolder.bundle = data
        storeHolder.entries = data.entries
        storeHolder.index = Search.buildIndex(data.entries)
        storeHolder.entryCount = data.entries.length
        storeHolder.loadMs = Date.now() - started
        console.info("latin-maxims: indexed " + storeHolder.entryCount + " entries in " + storeHolder.loadMs + " ms")
        root.store = storeHolder
        if (root.tab !== "home" && root.tabNames.indexOf(root.tab) < 0) root.tab = "home"
        root.runSearch()
        root.refreshTodayMaxim()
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

    function openLookup(word) {
        var w = word || ""
        if (!w) return
        root.detail = null
        root.lookupWord = w
        if (searchField.text !== "") searchField.text = ""
        else root.refreshBrowse()
        root.selectedIndex = -1
        searchField.forceActiveFocus()
    }

    function closeLookup() {
        root.lookupWord = ""
        root.refreshBrowse()
        searchField.forceActiveFocus()
    }

    function clearOrClose() {
        if (root.detail) {
            root.closeDetail()
        } else if (root.lookupWord !== "") {
            root.closeLookup()
        } else if (root.query.length > 0) {
            searchField.text = ""
            searchField.forceActiveFocus()
        } else {
            root.close()
        }
    }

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

    function handleCtrlTab(event) {
        if (!(event.modifiers & Qt.ControlModifier)) return false
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
            root.cycleTab(-1); event.accepted = true; return true
        }
        if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
            root.cycleTab(1); event.accepted = true; return true
        }
        return false
    }

    function shuffleMaxim() {
        if (!root.ready) return
        root.shuffled = Search.pickRandom(root.store.entries)
    }

    function startPlay() {
        if (!root.ready) return
        root.playQ = Search.playQuestion(root.store.entries)
        root.playPicked = -1
    }

    function pickPlay(index) {
        if (!root.playQ || root.playPicked >= 0) return
        root.playPicked = index
        root.playAsked = root.playAsked + 1
        if (root.playQ.choices[index] && root.playQ.choices[index].correct)
            root.playScore = root.playScore + 1
    }

    function copyDetail() {
        if (!root.detail) return
        var parts = [root.detail.lemma || ""]
        if (root.detail.meaning) parts.push(root.detail.meaning)
        clipper.text = parts.join("\n")
        clipper.selectAll()
        clipper.copy()
        root.copyFlash = "Copied"
        copyTimer.restart()
    }

    Item {
        id: storeHolder
        visible: false
        property var bundle: null
        property var index: null
        property var entries: null
        property int entryCount: 0
        property real loadMs: 0
        property string error: ""
    }

    TextEdit {
        id: clipper
        width: 1
        height: 1
        visible: true
        opacity: 0
        readOnly: true
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.NoWrap
    }

    Timer {
        id: copyTimer
        interval: 1200
        repeat: false
        onTriggered: root.copyFlash = ""
    }

    component QuietLabel: Text {
        width: parent ? parent.width : 0
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: root.secondaryText
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
    }

    component BodyText: Text {
        width: parent ? parent.width : 0
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: root.bodyText
        font.family: root.fontFamily
        font.pixelSize: Style.font.title
    }

    // Desired panel size (about double the earlier 560×~400 body). The
    // KeyboardPanel fittedContent* helpers clamp to the screen area the
    // shell exposes (availableCardWidth / availableCardHeight).
    readonly property int desiredWidth: Style.space(1120)
    readonly property int desiredInnerHeight: Style.space(880)
    readonly property int desiredBodyHeight: Style.space(800)
    readonly property int bodyMaxHeight: {
        var avail = panel.availableCardHeight
        var inset = panel.verticalContentInset || 0
        var pad = Style.space(20) * 2
        var chrome = (searchField.implicitHeight || 0) + (tabRow.visible ? tabRow.implicitHeight : 0) + (creditLine.implicitHeight || 0) + Style.space(12) * 3
        var want = root.desiredBodyHeight
        var inner = avail > 0 ? (avail - inset - pad - chrome) : want
        return Math.max(Style.space(160), Math.min(want, Math.floor(inner)))
    }
    readonly property int browseChromeHeight: {
        var h = 0
        if (themeFlow.visible) h += themeFlow.height + Style.space(12)
        if (azFlow.visible) h += azFlow.height + Style.space(12)
        return h
    }
    readonly property int listHeight: Math.max(0, root.bodyMaxHeight - root.browseChromeHeight)
    readonly property int panelContentWidth: panel.contentWidth
    readonly property int panelContentHeight: panel.contentHeight

    KeyboardPanel {
        id: panel
        anchorItem: root.anchorItem
        owner: root.hostWidget || root
        bar: root.bar
        open: root.opened
        focusTarget: searchField
        contentWidth: panel.fittedContentWidth(root.desiredWidth)
        contentHeight: panel.fittedContentHeight(root.desiredInnerHeight)

        PanelKeyCatcher {
            id: keyCatcher
            anchors.fill: parent
            blocked: searchField.activeFocus || resultsView.activeFocus
            onCloseRequested: root.clearOrClose()
            onTabRequested: function(direction) { root.switchPanel(direction) }
            onMoveRequested: function(dx, dy) {
                if (root.detail) {
                    if (dx < 0) root.closeDetail()
                    else if (dy !== 0) root.scrollDetail(dy)
                }
            }
            onTextKey: function(text, modifiers) {
                if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
                if (text === "\b" && root.detail) root.closeDetail()
                else if (text.charCodeAt(0) >= 32 || text === "\b") root.typeIntoSearch(text)
            }
        }

        Item {
            anchors.fill: parent
            anchors.margins: Style.space(20)

            Column {
                id: mainColumn
                width: parent.width
                spacing: Style.space(12)

                TextField {
                    id: searchField
                    width: parent.width
                    placeholderText: "Search Latin or English"
                    foreground: root.textColor
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    maximumLength: 120
                    onTextChanged: {
                        root.query = text
                        root.detail = null
                        root.runSearch()
                    }
                    Keys.onPressed: function(event) {
                        if (root.handleCtrlTab(event)) return
                        if (event.key === Qt.Key_Escape) {
                            root.clearOrClose()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                            if (root.results.length > 0) root.select(event.key === Qt.Key_Down ? 0 : root.results.length - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.results.length > 0) root.openDetail(root.results[0].entry, 0)
                            else if (root.todayMaxim && root.tab === "home") root.openDetail(root.todayMaxim, -1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            root.switchPanel(event.key === Qt.Key_Backtab ? -1 : 1)
                            event.accepted = true
                        }
                    }
                }

                // ---- Tabs (always under the search box when the dictionary is ready)
                Row {
                    id: tabRow
                    width: parent.width
                    spacing: Style.space(8)
                    visible: root.ready && root.loadError === ""

                    Repeater {
                        model: root.tabNames
                        delegate: Button {
                            id: tabBtn
                            required property var modelData
                            text: tabBtn.modelData === "az" ? "A-Z" : tabBtn.modelData.charAt(0).toUpperCase() + tabBtn.modelData.slice(1)
                            bordered: root.tab === tabBtn.modelData
                            foreground: root.tab === tabBtn.modelData ? root.accentColor : root.textColor
                            fontFamily: root.fontFamily
                            fontSize: Style.font.title
                            onClicked: root.selectTab(tabBtn.modelData)
                        }
                    }
                }

                QuietLabel {
                    visible: !root.detail && (root.loadError !== "" || (!root.ready && root.loadError === "") || (root.query.trim() !== "" && root.results.length === 0))
                    text: root.loadError !== "" ? root.loadError
                        : !root.ready ? "Loading\u2026"
                        : "No maxims match \u201c" + root.query.trim() + "\u201d."
                    color: root.loadError !== "" ? root.warnColor : root.secondaryText
                    font.pixelSize: Style.font.body
                }

                QuietLabel {
                    visible: root.lookupWord !== "" && !root.detail && root.query.trim() === ""
                    text: "Lemmas containing \u201c" + root.lookupWord + "\u201d."
                }

                // ---- Home
                Column {
                    id: homeCol
                    width: parent.width
                    spacing: Style.space(10)
                    visible: root.ready && root.browsing && root.tab === "home"

                    QuietLabel {
                        text: "Type a maxim in Latin, or English words such as \u201cburden of proof\u201d. Open a result to read the Latin and its meaning. Ctrl+Left or Ctrl+Right moves between the tabs."
                    }

                    QuietLabel {
                        visible: !!root.todayMaxim
                        text: "Maxim of the day"
                        font.bold: true
                    }

                    Text {
                        width: parent.width
                        visible: !!root.todayMaxim
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: root.todayMaxim ? (root.todayMaxim.lemma || "") : ""
                        color: root.textColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.heading
                        font.bold: true
                        font.italic: true
                    }

                    BodyText {
                        visible: !!root.todayMaxim
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        text: root.todayMaxim ? (root.todayMaxim.meaning || "") : ""
                    }

                    MouseArea {
                        width: parent.width
                        height: root.todayMaxim ? Style.space(8) : 0
                        onClicked: if (root.todayMaxim) root.openDetail(root.todayMaxim, -1)
                    }

                    Row {
                        spacing: Style.space(8)
                        Button {
                            text: "Shuffle"
                            bordered: true
                            foreground: root.textColor
                            fontFamily: root.fontFamily
                            fontSize: Style.font.title
                            onClicked: root.shuffleMaxim()
                        }
                    }

                    Text {
                        width: parent.width
                        visible: !!root.shuffled
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        text: root.shuffled ? (root.shuffled.lemma || "") : ""
                        color: root.textColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.heading
                        font.bold: true
                        font.italic: true
                    }

                    BodyText {
                        visible: !!root.shuffled
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        text: root.shuffled ? (root.shuffled.meaning || "") : ""
                    }

                    MouseArea {
                        width: parent.width
                        height: root.shuffled ? Style.space(8) : 0
                        onClicked: if (root.shuffled) root.openDetail(root.shuffled, -1)
                    }
                }

                // ---- Theme chips
                Flow {
                    id: themeFlow
                    width: parent.width
                    spacing: Style.space(8)
                    visible: root.ready && root.browsing && root.tab === "themes"

                    Repeater {
                        model: root.ready ? Search.themeList(root.store.entries) : []
                        delegate: Button {
                            id: themeBtn
                            required property var modelData
                            text: themeBtn.modelData
                            bordered: true
                            foreground: root.themeFilter === themeBtn.modelData ? root.accentColor : root.textColor
                            fontFamily: root.fontFamily
                            fontSize: Style.font.title
                            onClicked: {
                                root.themeFilter = themeBtn.modelData
                                root.refreshBrowse()
                            }
                        }
                    }
                }

                QuietLabel {
                    visible: root.ready && root.browsing && root.tab === "themes" && root.themeFilter === ""
                    text: "Choose a theme."
                }

                // ---- A-Z
                Flow {
                    id: azFlow
                    width: parent.width
                    spacing: Style.space(8)
                    visible: root.ready && root.browsing && root.tab === "az"

                    Repeater {
                        model: ["a","b","c","d","e","f","g","h","i","j","k","l","m","n","o","p","q","r","s","t","u","v","w","x","y","z"]
                        delegate: Button {
                            id: letterBtn
                            required property var modelData
                            property bool has: root.ready && Search.entriesWithLetter(root.store.entries, letterBtn.modelData).length > 0
                            text: letterBtn.modelData.toUpperCase()
                            bordered: root.azLetter === letterBtn.modelData
                            foreground: letterBtn.has ? (root.azLetter === letterBtn.modelData ? root.accentColor : root.textColor) : root.secondaryText
                            fontFamily: root.fontFamily
                            fontSize: Style.font.title
                            onClicked: {
                                if (!letterBtn.has) return
                                root.azLetter = letterBtn.modelData
                                root.refreshBrowse()
                            }
                        }
                    }
                }

                QuietLabel {
                    visible: root.ready && root.browsing && root.tab === "az" && root.azLetter === ""
                    text: "Choose a letter."
                }

                // ---- Play
                Flickable {
                    id: playFlick
                    width: parent.width
                    visible: root.ready && root.browsing && root.tab === "play"
                    height: visible ? Math.min(playCol.implicitHeight, root.bodyMaxHeight) : 0
                    contentHeight: playCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    Column {
                    id: playCol
                    width: parent.width
                    spacing: Style.space(10)

                    QuietLabel {
                        text: root.playQ
                            ? "What does this mean?" + (root.playAsked > 0 ? "  " + root.playScore + " of " + root.playAsked + " so far." : "")
                            : "Not enough entries to make a question."
                    }

                    Text {
                        width: parent.width
                        visible: !!(root.playQ && root.playQ.entry)
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        text: root.playQ && root.playQ.entry ? (root.playQ.entry.lemma || "") : ""
                        color: root.textColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.heading
                        font.bold: true
                        font.italic: true
                    }

                    Repeater {
                        model: root.playQ ? root.playQ.choices : []
                        delegate: Rectangle {
                            id: choiceBtn
                            required property var modelData
                            required property int index
                            width: playCol.width
                            implicitHeight: choiceText.implicitHeight + Style.space(16)
                            color: "transparent"
                            border.width: 1
                            border.color: choiceText.color
                            radius: Style.cornerRadius
                            Text {
                                id: choiceText
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: Style.space(8)
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                text: choiceBtn.modelData ? String(choiceBtn.modelData.text || "") : ""
                                color: {
                                    if (root.playPicked < 0) return root.textColor
                                    if (choiceBtn.modelData && choiceBtn.modelData.correct) return root.accentColor
                                    if (choiceBtn.index === root.playPicked) return root.warnColor
                                    return root.secondaryText
                                }
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.title
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.pickPlay(choiceBtn.index)
                            }
                        }
                    }

                    QuietLabel {
                        visible: root.playPicked >= 0 && !!root.playQ
                        text: (root.playQ && root.playQ.choices[root.playPicked] && root.playQ.choices[root.playPicked].correct)
                            ? "Correct."
                            : "Not quite."
                    }

                    Button {
                        visible: !!root.playQ
                        text: "Next"
                        bordered: true
                        foreground: root.textColor
                        fontFamily: root.fontFamily
                        fontSize: Style.font.title
                        onClicked: root.startPlay()
                    }
                    }
                }

                // ---- Results (search, famous, theme, A-Z, word lookup)
                ListView {
                    id: resultsView
                    width: parent.width
                    visible: !root.detail && root.results.length > 0 && (root.query.trim() !== "" || root.lookupWord !== "" || root.tab === "famous" || root.themeFilter !== "" || root.azLetter !== "")
                    height: visible ? Math.min(contentHeight, root.listHeight) : 0
                    clip: true
                    cacheBuffer: Style.space(800)
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    spacing: Style.space(8)
                    model: root.results
                    keyNavigationEnabled: false
                    highlightFollowsCurrentItem: false

                    Keys.onPressed: function(event) {
                        if (root.handleCtrlTab(event)) return
                        if (event.key === Qt.Key_Escape) {
                            root.clearOrClose()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down) {
                            if (root.selectedIndex < root.results.length - 1) root.select(root.selectedIndex + 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up) {
                            if (root.selectedIndex <= 0) root.select(-1)
                            else root.select(root.selectedIndex - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.selectedIndex >= 0) root.openDetail(root.results[root.selectedIndex].entry, root.selectedIndex)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backspace) {
                            if (root.lookupWord !== "") root.closeLookup()
                            event.accepted = true
                        } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32) {
                            root.typeIntoSearch(event.text)
                            event.accepted = true
                        }
                    }

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        width: resultsView.width
                        height: rowCol.implicitHeight + Style.space(16)
                        property bool selected: resultsView.activeFocus && root.selectedIndex === row.index

                        Rectangle {
                            anchors.fill: parent
                            color: row.selected ? Style.selectionFillFor(root.textColor, root.accentColor) : "transparent"
                            radius: Style.cornerRadius
                        }

                        Column {
                            id: rowCol
                            x: Style.space(10)
                            y: Style.space(8)
                            width: parent.width - Style.space(20)
                            spacing: Style.space(4)

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                text: row.modelData.entry.lemma || ""
                                color: row.selected ? root.accentColor : root.textColor
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.heading
                                font.bold: true
                                font.italic: true
                            }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                wrapMode: Text.NoWrap
                                elide: Text.ElideRight
                                text: row.modelData.line || ""
                                color: root.secondaryText
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.body
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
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
                    height: visible ? Math.min(detailColumn.implicitHeight, root.bodyMaxHeight) : 0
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

                        Row {
                            width: parent.width
                            spacing: Style.space(8)

                            Button {
                                id: backButton
                                text: "Back"
                                bordered: true
                                foreground: root.textColor
                                fontFamily: root.fontFamily
                                fontSize: Style.font.title
                                onClicked: root.closeDetail()
                            }

                            Button {
                                text: root.copyFlash !== "" ? root.copyFlash : "Copy"
                                bordered: true
                                foreground: root.textColor
                                fontFamily: root.fontFamily
                                fontSize: Style.font.title
                                onClicked: root.copyDetail()
                            }
                        }

                        TextEdit {
                            id: lemmaEdit
                            width: parent.width
                            readOnly: true
                            wrapMode: TextEdit.Wrap
                            textFormat: TextEdit.PlainText
                            color: root.textColor
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.heading
                            font.bold: true
                            font.italic: true
                            text: detailColumn.entry.lemma || ""
                            selectByMouse: false
                            persistentSelection: false
                            cursorVisible: false
                            activeFocusOnPress: false

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    var w = Search.wordAt(lemmaEdit.text, lemmaEdit.positionAt(mouse.x, mouse.y))
                                    if (w) root.openLookup(w)
                                }
                            }
                        }

                        BodyText {
                            visible: !!(detailColumn.entry.meaning)
                            text: detailColumn.entry.meaning || ""
                        }
                    }
                }

                Text {
                    id: creditLine
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: (root.ready ? root.store.entryCount + " maxims, offline. " : "")
                        + "A historical and linguistic reference, not legal advice."
                    color: root.secondaryText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.italic: true
                }
            }
        }
    }
}
