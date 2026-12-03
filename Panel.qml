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
    property var todayMaxims: []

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
        if (root.showPlayTab) t.push("quiz")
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
        if (name === "quiz" && !root.playQ) root.startPlay()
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
        if (!(root.ready && root.store && root.store.entries && root.query.trim() === "")) {
            root.todayMaxim = null
            root.todayMaxims = []
            return
        }
        var list = Search.maximsOfTheDay(root.store.entries, root.dateNow(), root.todayCount)
        root.todayMaxims = list
        root.todayMaxim = list.length ? list[0] : null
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
    // 5 maxims fill the 1120x880 body; fewer on a short screen so they stay readable.
    readonly property int todayCount: {
        var h = bodySlot.height
        if (h >= Style.space(640)) return 5
        if (h >= Style.space(480)) return 4
        return 3
    }
    readonly property int panelContentWidth: panel.contentWidth
    readonly property int panelContentHeight: panel.contentHeight

    onTodayCountChanged: if (root.opened) root.refreshTodayMaxim()

    function scrollListToEnd() {
        if (resultsView.visible) resultsView.positionViewAtEnd()
        else if (playFlick.visible) playFlick.contentY = Math.max(0, playFlick.contentHeight - playFlick.height)
        else if (detailFlick.visible) detailFlick.contentY = Math.max(0, detailFlick.contentHeight - detailFlick.height)
        else if (homeFlick.visible) homeFlick.contentY = Math.max(0, homeFlick.contentHeight - homeFlick.height)
    }

    // How many pixels the active viewport's bottom sits above bodySlot's
    // bottom. Zero or positive means the list ends inside the inner area,
    // above the footer and the panel border.
    function viewportBottomGap() {
        if (!bodySlot) return 0
        var slotBottom = bodySlot.mapToItem(inner, 0, bodySlot.height)
        var vp = null
        if (resultsView.visible) vp = resultsView
        else if (playFlick.visible) vp = playFlick
        else if (detailFlick.visible) vp = detailFlick
        else if (homeFlick.visible) vp = homeFlick
        if (!vp || !slotBottom) return 0
        var vpBottom = vp.mapToItem(inner, 0, vp.height)
        return slotBottom.y - vpBottom.y
    }

    function homeSlotHeight() {
        return bodySlot ? bodySlot.height : 0
    }

    // Pixels the Home credits line's bottom sits above bodySlot's bottom.
    // On a tall panel the Home column is stretched so this should be a
    // small gap (credits near the footer). Negative means overflow.
    function homeCreditsBottomGap() {
        if (!bodySlot || !homeCredits || !homeCredits.visible) return 0
        var slotBottom = bodySlot.mapToItem(inner, 0, bodySlot.height)
        var credBottom = homeCredits.mapToItem(inner, 0, homeCredits.height)
        if (!slotBottom || !credBottom) return 0
        return slotBottom.y - credBottom.y
    }

    // Vertical gaps between the Home label, each maxim row, and Shuffle,
    // mapped in homePage coordinates. Used by the harness to check the
    // leftover is spread between the rows, not piled into two bands.
    function homeContentGaps() {
        var origin = homePage
        if (!origin) return ""
        function box(item) {
            if (!item || !item.visible) return null
            var p = item.mapToItem(origin, 0, 0)
            if (!p) return null
            return { y: p.y, h: item.height }
        }
        var pts = []
        var labelBox = box(homeMotdLabel)
        if (labelBox) pts.push(labelBox)
        if (homeMotd) {
            var kids = homeMotd.children
            for (var i = 0; i < kids.length; i++) {
                var c = kids[i]
                if (c && c.visible && c.height > 1 && c.modelData !== undefined)
                    pts.push(box(c))
            }
        }
        var shuffleBox = box(homeShuffleRow)
        if (shuffleBox) pts.push(shuffleBox)
        var gaps = []
        for (var k = 0; k < pts.length - 1; k++) {
            if (!pts[k] || !pts[k + 1]) continue
            gaps.push(pts[k + 1].y - (pts[k].y + pts[k].h))
        }
        return gaps.join(",")
    }

    // Pixels the Quiz Next button's bottom sits above bodySlot's bottom.
    // On a tall panel the quiz column is stretched so this should be a
    // small gap (Next near the footer). Negative means overflow.
    function quizNextBottomGap() {
        if (!bodySlot || !quizNextBtn || !quizNextBtn.visible) return 0
        var slotBottom = bodySlot.mapToItem(inner, 0, bodySlot.height)
        var nextBottom = quizNextBtn.mapToItem(inner, 0, quizNextBtn.height)
        if (!slotBottom || !nextBottom) return 0
        return slotBottom.y - nextBottom.y
    }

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
            id: inner
            anchors.fill: parent
            anchors.margins: Style.space(20)
            clip: true

            Column {
                id: topChrome
                anchors.top: parent.top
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
            }

            // Body sits between the chrome and the footer and is clipped to
            // the panel's inner area so list rows cannot paint past the border.
            Item {
                id: bodySlot
                anchors.top: topChrome.bottom
                anchors.bottom: creditLine.top
                anchors.topMargin: Style.space(12)
                anchors.bottomMargin: Style.space(12)
                width: parent.width
                clip: true

                // ---- Home
                // The page fills bodySlot: header at the top, credits/Shuffle
                // at the bottom, leftover height split equally between the
                // maxim rows. A normal small gap sits after the label and
                // before Shuffle. If the minimum content is taller than the
                // slot (short screens), the Flickable scrolls.
                Flickable {
                    id: homeFlick
                    anchors.fill: parent
                    visible: root.ready && root.browsing && root.tab === "home"
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    contentWidth: width
                    contentHeight: homePage.height
                    interactive: contentHeight > height

                    readonly property int homeMinGap: Style.space(8)
                    readonly property int homeRowsHeight: {
                        var h = 0
                        if (!homeMotd) return 0
                        var kids = homeMotd.children
                        for (var i = 0; i < kids.length; i++) {
                            var c = kids[i]
                            if (c && c.visible && c.height > 1 && c.modelData !== undefined)
                                h += c.height
                        }
                        return h
                    }
                    readonly property int homeLeftover: {
                        var used = homeHeader.implicitHeight + homeFoot.implicitHeight + homeFlick.homeMinGap * 2 + homeFlick.homeRowsHeight
                        return homeFlick.height - used
                    }
                    // Leftover is shared by the gaps between consecutive
                    // maxim rows only. Do not add a minimum row gap that
                    // would push credits past the slot.
                    readonly property int homeRowGap: {
                        var n = root.todayMaxims ? root.todayMaxims.length : 0
                        if (n < 2) return 0
                        if (homeFlick.homeLeftover > 0)
                            return Math.floor(homeFlick.homeLeftover / (n - 1))
                        return 0
                    }

                    Item {
                        id: homePage
                        width: homeFlick.width
                        height: Math.max(homeFlick.height, homeHeader.implicitHeight + homeFoot.implicitHeight + homeFlick.homeMinGap * 2 + homeFlick.homeRowsHeight + homeFlick.homeRowGap * Math.max(0, (root.todayMaxims ? root.todayMaxims.length : 0) - 1))

                        Column {
                            id: homeStack
                            width: parent.width
                            height: parent.height
                            spacing: homeFlick.homeMinGap

                            Column {
                                id: homeHeader
                                width: parent.width
                                spacing: Style.space(8)

                                QuietLabel {
                                    text: "Type a maxim in Latin, or English words such as \u201cburden of proof\u201d. Open a result to read the Latin and its meaning. Ctrl+Left or Ctrl+Right moves between the tabs."
                                }

                                QuietLabel {
                                    text: "Small Latin sentences, big ideas. Find one by its Latin or by an English word, read what it means, and try the Quiz. A full law dictionary covers everything. This one covers only the Latin maxims."
                                }

                                QuietLabel {
                                    id: homeMotdLabel
                                    visible: root.todayMaxims && root.todayMaxims.length > 0
                                    text: "Maxims of the day"
                                    font.bold: true
                                }
                            }

                            Column {
                                id: homeMotd
                                width: parent.width
                                spacing: homeFlick.homeRowGap

                                Repeater {
                                    model: root.todayMaxims
                                    delegate: Item {
                                        id: motdRow
                                        required property var modelData
                                        width: homeMotd.width
                                        height: motdCol.implicitHeight + Style.space(6)
                                        Column {
                                            id: motdCol
                                            width: parent.width
                                            spacing: Style.space(4)
                                            Text {
                                                width: parent.width
                                                textFormat: Text.PlainText
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                                text: motdRow.modelData ? (motdRow.modelData.lemma || "") : ""
                                                color: root.textColor
                                                font.family: root.fontFamily
                                                font.pixelSize: Style.font.heading
                                                font.bold: true
                                                font.italic: true
                                            }
                                            BodyText {
                                                maximumLineCount: 4
                                                elide: Text.ElideRight
                                                text: motdRow.modelData ? (motdRow.modelData.meaning || "") : ""
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: if (motdRow.modelData) root.openDetail(motdRow.modelData, -1)
                                        }
                                    }
                                }
                            }

                            Column {
                                id: homeFoot
                                width: parent.width
                                spacing: Style.space(8)

                                Row {
                                    id: homeShuffleRow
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

                                QuietLabel {
                                    id: homeCredits
                                    text: "The maxims are from Bouvier, A Law Dictionary (1856); Black, A Law Dictionary (1910); and Trayner, Latin Phrases and Maxims (1861)."
                                }
                            }
                        }
                    }
                }

                // ---- Theme chips
                Flow {
                    id: themeFlow
                    anchors.top: parent.top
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
                    anchors.top: themeFlow.bottom
                    anchors.topMargin: Style.space(8)
                    visible: root.ready && root.browsing && root.tab === "themes" && root.themeFilter === ""
                    text: "Choose a theme."
                }

                // ---- A-Z
                Flow {
                    id: azFlow
                    anchors.top: parent.top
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
                    anchors.top: azFlow.bottom
                    anchors.topMargin: Style.space(8)
                    visible: root.ready && root.browsing && root.tab === "az" && root.azLetter === ""
                    text: "Choose a letter."
                }

                // ---- Quiz
                // The quiz block fills bodySlot: leftover height is split
                // equally between the prompt, maxim, choices, and Next so
                // the lower half is not empty. Type and choice padding are
                // a step larger. If the minimum content is taller than the
                // slot, the clipped Flickable scrolls.
                Flickable {
                    id: playFlick
                    anchors.fill: parent
                    visible: root.ready && root.browsing && root.tab === "quiz"
                    contentWidth: width
                    contentHeight: quizPage.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    readonly property int quizRowsHeight: {
                        var h = 0
                        if (!playCol) return 0
                        var kids = playCol.children
                        for (var i = 0; i < kids.length; i++) {
                            var c = kids[i]
                            if (c && c.visible && c.height > 1)
                                h += c.height
                        }
                        return h
                    }
                    readonly property int quizBlockCount: {
                        var n = 0
                        if (!playCol) return 0
                        var kids = playCol.children
                        for (var i = 0; i < kids.length; i++) {
                            var c = kids[i]
                            if (c && c.visible && c.height > 1)
                                n++
                        }
                        return n
                    }
                    readonly property int quizLeftover: playFlick.height - playFlick.quizRowsHeight
                    readonly property int quizGap: {
                        var n = playFlick.quizBlockCount
                        if (n < 2) return 0
                        if (playFlick.quizLeftover > 0)
                            return Math.floor(playFlick.quizLeftover / (n - 1))
                        return 0
                    }

                    Item {
                        id: quizPage
                        width: playFlick.width
                        height: Math.max(playFlick.height, playFlick.quizRowsHeight + playFlick.quizGap * Math.max(0, playFlick.quizBlockCount - 1))

                        Column {
                            id: playCol
                            width: parent.width
                            height: parent.height
                            spacing: playFlick.quizGap

                            QuietLabel {
                                font.pixelSize: Style.font.heading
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
                                font.pixelSize: Style.font.display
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
                                    implicitHeight: choiceText.implicitHeight + Style.space(28)
                                    color: "transparent"
                                    border.width: 1
                                    border.color: choiceText.color
                                    radius: Style.cornerRadius
                                    Text {
                                        id: choiceText
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: Style.space(12)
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
                                        font.pixelSize: Style.font.heading
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: root.pickPlay(choiceBtn.index)
                                    }
                                }
                            }

                            QuietLabel {
                                visible: root.playPicked >= 0 && !!root.playQ
                                font.pixelSize: Style.font.title
                                text: (root.playQ && root.playQ.choices[root.playPicked] && root.playQ.choices[root.playPicked].correct)
                                    ? "Correct."
                                    : "Not quite."
                            }

                            Button {
                                id: quizNextBtn
                                visible: !!root.playQ
                                text: "Next"
                                bordered: true
                                foreground: root.textColor
                                fontFamily: root.fontFamily
                                fontSize: Style.font.heading
                                onClicked: root.startPlay()
                            }
                        }
                    }
                }

                // ---- Results (search, famous, theme, A-Z, word lookup)
                ListView {
                    id: resultsView
                    width: parent.width
                    anchors.top: themeFlow.visible ? themeFlow.bottom : (azFlow.visible ? azFlow.bottom : parent.top)
                    anchors.topMargin: (themeFlow.visible || azFlow.visible) ? Style.space(8) : 0
                    anchors.bottom: parent.bottom
                    visible: !root.detail && root.results.length > 0 && (root.query.trim() !== "" || root.lookupWord !== "" || root.tab === "famous" || root.themeFilter !== "" || root.azLetter !== "")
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
                    anchors.fill: parent
                    visible: !!root.detail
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

            }

            Text {
                id: creditLine
                anchors.bottom: parent.bottom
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
