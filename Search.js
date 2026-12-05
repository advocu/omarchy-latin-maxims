.pragma library

// Offline search for the Latin Maxims bar widget. Pure JavaScript with no QML
// types, so the same file runs in the shell and under node in tests.
//
// buildIndex(entries) folds every searchable field once. search(index, query)
// then runs synchronously on each keystroke. Ranks, best first:
//   0 exact lemma
//   1 lemma prefix
//   2 variant prefix (or exact variant)
//   3 prefix of a later word in the lemma or a variant
//   4 English: prefix of a word or phrase in literal or meaning
//   5 fuzzy lemma or variant (only when the ranks above found few hits)
// Ties sort by lemma A-Z.

var MAX_RESULTS = 50
var FEW_HITS = 5            // fuzzy runs only below this many prefix hits
var FUZZY_MIN_CHARS = 4
var MAX_FUZZY_RESULTS = 20
var MAX_FUZZY_SCAN = 6000   // cap on lemma + variant strings compared
var FUZZY_MAX_CHARS = 32    // longer queries skip fuzzy
var CLIP_CHARS = 90

var RANK_EXACT = 0
var RANK_LEMMA = 1
var RANK_VARIANT = 2
var RANK_TOKEN = 3
var RANK_ENGLISH = 4
var RANK_FUZZY = 5

var MARKS = /[\u0300-\u036f]/g
var HAS_NORMALIZE = typeof "".normalize === "function"
// Used when the engine has no String.prototype.normalize.
var FALLBACK = {
    "ā": "a", "á": "a", "à": "a", "â": "a", "ä": "a", "ă": "a",
    "ē": "e", "é": "e", "è": "e", "ê": "e", "ë": "e", "ĕ": "e",
    "ī": "i", "í": "i", "ì": "i", "î": "i", "ï": "i", "ĭ": "i",
    "ō": "o", "ó": "o", "ò": "o", "ô": "o", "ö": "o", "ŏ": "o",
    "ū": "u", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ŭ": "u",
    "ȳ": "y", "ý": "y", "ÿ": "y", "ç": "c", "ñ": "n"
}

// Most shipped strings are already plain ASCII (see decisions.md, "plain
// spellings only"). Skip normalize and ligature work unless a character
// needs it.
var NEEDS_FOLD = /[^a-z0-9 ]/
var NEEDS_MARKS = /[æœ\u00c0-\u024f\u0300-\u036f\u2018\u2019]/

function fold(s) {
    if (s === undefined || s === null) return ""
    var t = String(s).toLowerCase()
    if (NEEDS_MARKS.test(t)) {
        t = t.replace(/æ/g, "ae").replace(/œ/g, "oe")
        if (HAS_NORMALIZE) t = t.normalize("NFD").replace(MARKS, "")
        else t = t.replace(/[^\u0000-\u007f]/g, function(c) { return FALLBACK[c] || c })
        t = t.replace(/['\u2019\u2018]/g, "")
    }
    if (NEEDS_FOLD.test(t)) t = t.replace(/[^a-z0-9]+/g, " ")
    return t.replace(/^ +| +$/g, "")
}

function clip(s, n) {
    s = String(s || "").replace(/\s+/g, " ").trim()
    if (s.length <= n) return s
    var cut = s.lastIndexOf(" ", n - 1)
    return s.substring(0, cut > n / 2 ? cut : n - 1) + "\u2026"
}

// True when q starts the string or starts a word inside it.
function wordPrefix(hay, q) {
    return hay.indexOf(q) === 0 || hay.indexOf(" " + q) >= 0
}

// A few English phrases people will type for a maxim whose source wording
// does not contain those exact words. Applied only at search time; the
// stored literal and meaning are unchanged. Each pair is [query, haystack
// phrase]; the haystack phrase must itself be a word-prefix of the field.
var ENGLISH_ALIASES = [
    ["burden of proof", "proof lies"],
    ["burden of proof", "burden of proving"]
]

function englishMatch(it, q) {
    if (wordPrefix(it.literal, q) || wordPrefix(it.meaning, q)) return true
    for (var i = 0; i < ENGLISH_ALIASES.length; i++) {
        var a = ENGLISH_ALIASES[i]
        if (q.indexOf(a[0]) !== 0) continue
        if (wordPrefix(it.literal, a[1]) || wordPrefix(it.meaning, a[1])) return true
    }
    return false
}

function buildIndex(entries) {
    var list = entries || []
    var out = new Array(list.length)
    var byId = {}
    for (var i = 0; i < list.length; i++) {
        var e = list[i]
        var variants = e.variants || []
        var vf = []
        for (var v = 0; v < variants.length; v++) {
            var f = fold(variants[v])
            if (f.length > 0) vf.push(f)
        }
        out[i] = {
            entry: e,
            lemmaKey: String(e.lemma || "").toLowerCase(),
            lemma: fold(e.lemma),
            variants: vf,
            literal: fold(e.literal),
            meaning: fold(e.meaning),
            line: e.literal ? clip(e.literal, CLIP_CHARS) : clip(e.meaning, CLIP_CHARS)
        }
        if (e.id) byId[e.id] = e
    }
    return { items: out, byId: byId }
}

function latinRank(it, q, oneChar) {
    if (it.lemma === q) return RANK_EXACT
    if (it.lemma.indexOf(q) === 0) return RANK_LEMMA
    if (oneChar) return -1
    var v
    for (v = 0; v < it.variants.length; v++)
        if (it.variants[v].indexOf(q) === 0) return RANK_VARIANT
    if (it.lemma.indexOf(" " + q) >= 0) return RANK_TOKEN
    for (v = 0; v < it.variants.length; v++)
        if (it.variants[v].indexOf(" " + q) >= 0) return RANK_TOKEN
    return -1
}

// Cheap reject before the DP: a prefix of s of length |q|+k must contain
// all but at most k of the query's characters. Folded strings are ASCII,
// so a reused 128-slot table avoids allocating per call. A first-character
// substitution (xbcde vs zbcde) still passes, which a first-letter window
// would miss.
var FREQ = new Array(128)
var FREQ_GEN = new Array(128)
var freqStamp = 1
for (var _f = 0; _f < 128; _f++) { FREQ[_f] = 0; FREQ_GEN[_f] = 0 }

function couldMatch(q, s, k) {
    if (s.length < q.length - k) return false
    var n = q.length, m = Math.min(s.length, n + k), i, c
    var stamp = ++freqStamp
    if (stamp > 2000000000) {
        for (i = 0; i < 128; i++) FREQ_GEN[i] = 0
        stamp = freqStamp = 1
    }
    for (i = 0; i < m; i++) {
        c = s.charCodeAt(i)
        if (c >= 128) continue
        if (FREQ_GEN[c] !== stamp) { FREQ_GEN[c] = stamp; FREQ[c] = 0 }
        FREQ[c]++
    }
    var missing = 0
    for (i = 0; i < n; i++) {
        c = q.charCodeAt(i)
        if (c < 128 && FREQ_GEN[c] === stamp && FREQ[c] > 0) FREQ[c]--
        else if (++missing > k) return false
    }
    return true
}

// Edit distance (with adjacent swaps) between q and the closest prefix of s,
// so "cvaeat" still finds "caveat emptor"; -1 when it is more than k. Plain DP
// over at most len(q) + k columns, abandoned once a whole row exceeds k.
function prefixDistance(q, s, k) {
    if (!couldMatch(q, s, k)) return -1
    var n = q.length, m = Math.min(s.length, n + k)
    if (m < n - k) return -1
    var before = null, prev = [], cur = [], j
    for (j = 0; j <= m; j++) prev.push(j)
    for (var i = 1; i <= n; i++) {
        cur = [i]
        var rowMin = i
        var qc = q.charCodeAt(i - 1)
        for (j = 1; j <= m; j++) {
            var d = prev[j - 1] + (qc === s.charCodeAt(j - 1) ? 0 : 1)
            if (prev[j] + 1 < d) d = prev[j] + 1
            if (cur[j - 1] + 1 < d) d = cur[j - 1] + 1
            if (before && j > 1 && qc === s.charCodeAt(j - 2) && q.charCodeAt(i - 2) === s.charCodeAt(j - 1)
                    && before[j - 2] + 1 < d)
                d = before[j - 2] + 1
            cur.push(d)
            if (d < rowMin) rowMin = d
        }
        if (rowMin > k) return -1
        before = prev
        prev = cur
    }
    var min = k + 1
    for (j = Math.max(0, n - k); j <= m; j++) if (prev[j] < min) min = prev[j]
    return min <= k ? min : -1
}

function byRankThenLemma(a, b) {
    if (a.rank !== b.rank) return a.rank - b.rank
    if (a.dist !== b.dist) return a.dist - b.dist
    return a.item.lemmaKey < b.item.lemmaKey ? -1 : a.item.lemmaKey > b.item.lemmaKey ? 1 : 0
}

function toResult(h) {
    return { entry: h.item.entry, rank: h.rank, line: h.item.line }
}

// Returns at most MAX_RESULTS { entry, rank, line } objects.
function search(index, query) {
    var q = fold(query)
    if (!index || q.length === 0) return []
    var items = index.items
    var oneChar = q.length === 1
    var hits = []
    var seen = {}
    var i, it, r
    for (i = 0; i < items.length; i++) {
        it = items[i]
        r = latinRank(it, q, oneChar)
        if (r < 0 && !oneChar && englishMatch(it, q)) r = RANK_ENGLISH
        if (r >= 0) {
            hits.push({ item: it, rank: r, dist: 0 })
            seen[i] = true
        }
    }
    if (q.length >= FUZZY_MIN_CHARS && q.length <= FUZZY_MAX_CHARS && hits.length < FEW_HITS) {
        var k = q.length >= 8 ? 2 : 1
        var fuzzy = []
        var scanned = 0
        for (i = 0; i < items.length && scanned < MAX_FUZZY_SCAN; i++) {
            if (seen[i]) continue
            it = items[i]
            var best = prefixDistance(q, it.lemma, k)
            scanned++
            for (var v = 0; v < it.variants.length && scanned < MAX_FUZZY_SCAN; v++) {
                var d = prefixDistance(q, it.variants[v], k)
                scanned++
                if (d >= 0 && (best < 0 || d < best)) best = d
            }
            if (best >= 0) fuzzy.push({ item: it, rank: RANK_FUZZY, dist: best })
        }
        fuzzy.sort(byRankThenLemma)
        for (i = 0; i < fuzzy.length && i < MAX_FUZZY_RESULTS; i++) hits.push(fuzzy[i])
    }
    hits.sort(byRankThenLemma)
    var out = []
    for (i = 0; i < hits.length && i < MAX_RESULTS; i++) out.push(toResult(hits[i]))
    return out
}

// Resolves related/contrary links to { id, lemma, note }. Links whose id is
// not in the bundle are dropped rather than shown as dead rows.
function links(index, list) {
    var out = []
    if (!index || !list) return out
    for (var i = 0; i < list.length; i++) {
        var target = index.byId[list[i].id]
        if (target) out.push({ id: target.id, lemma: target.lemma, note: list[i].note || "" })
    }
    return out
}

// "bouvier-1856, Maxims of Law, s.v.; broom-1874, p. 12"
function sourceLine(entry) {
    var s = entry && entry.sources ? entry.sources : []
    var parts = []
    for (var i = 0; i < s.length; i++) {
        if (!s[i] || !s[i].id) continue
        parts.push(s[i].locator ? s[i].id + ", " + s[i].locator : s[i].id)
    }
    return parts.join("; ")
}

// One entry for a local calendar day. dayNumber is the civil-date day
// count taken from the date's local year, month, and day fields (not the
// UTC clock), so the same calendar day always yields the same index.
// Entry order is the array order as stored; nothing is filtered or reordered.
function maximOfTheDayIndex(entries, date) {
    if (!entries || entries.length === 0) return -1
    var d = date || new Date()
    if (typeof d.getFullYear !== "function") d = new Date(d)
    var dayNumber = Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86400000)
    if (!isFinite(dayNumber)) return -1
    var n = entries.length
    return ((dayNumber % n) + n) % n
}

function maximOfTheDay(entries, date) {
    var i = maximOfTheDayIndex(entries, date)
    return i < 0 ? null : entries[i]
}

// count consecutive entries starting at maximOfTheDay, wrapping around
// the file order. Same calendar day and count always yield the same list.
function maximsOfTheDay(entries, date, count) {
    var list = entries || []
    var start = maximOfTheDayIndex(list, date)
    if (start < 0) return []
    var c = Math.floor(Number(count))
    if (!isFinite(c) || c < 1) c = 1
    if (c > list.length) c = list.length
    var out = []
    for (var k = 0; k < c; k++) out.push(list[(start + k) % list.length])
    return out
}

function asResults(entries) {
    var list = entries || []
    var out = []
    for (var i = 0; i < list.length; i++) {
        var e = list[i]
        out.push({
            entry: e,
            rank: 0,
            line: e.literal ? clip(e.literal, CLIP_CHARS) : clip(e.meaning, CLIP_CHARS)
        })
    }
    return out
}

function _rand(rng) {
    var r = typeof rng === "function" ? rng() : Math.random()
    if (typeof r !== "number" || r < 0 || r >= 1 || !isFinite(r)) r = 0
    return r
}

function _shuffle(list, rng) {
    var a = list.slice()
    for (var i = a.length - 1; i > 0; i--) {
        var j = Math.floor(_rand(rng) * (i + 1))
        var tmp = a[i]
        a[i] = a[j]
        a[j] = tmp
    }
    return a
}

// One entry chosen with rng() in [0, 1), like Math.random. Empty-safe.
function pickRandom(entries, rng) {
    if (!entries || entries.length === 0) return null
    var i = Math.min(entries.length - 1, Math.floor(_rand(rng) * entries.length))
    return entries[i]
}

function themeList(entries) {
    var seen = {}
    var out = []
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        var ts = list[i] && list[i].themes ? list[i].themes : []
        for (var j = 0; j < ts.length; j++) {
            var t = String(ts[j] || "").trim()
            if (!t || seen[t]) continue
            seen[t] = true
            out.push(t)
        }
    }
    out.sort()
    return out
}

function hasThemes(entries) {
    return themeList(entries).length > 0
}

function entriesWithTheme(entries, theme) {
    var want = String(theme || "").trim()
    var out = []
    if (!want) return out
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        var ts = list[i] && list[i].themes ? list[i].themes : []
        for (var j = 0; j < ts.length; j++) {
            if (String(ts[j] || "").trim() === want) {
                out.push(list[i])
                break
            }
        }
    }
    return out
}

// Per-entry famous: true, plus an optional top-level data.famous array of ids.
function famousEntries(entries, data) {
    var ids = {}
    var hasList = false
    if (data && data.famous && data.famous.length) {
        hasList = true
        for (var i = 0; i < data.famous.length; i++) ids[data.famous[i]] = true
    }
    var out = []
    var list = entries || []
    for (var k = 0; k < list.length; k++) {
        var e = list[k]
        if (e && (e.famous === true || (hasList && ids[e.id]))) out.push(e)
    }
    return out
}

function hasFamous(entries, data) {
    return famousEntries(entries, data).length > 0
}

function lemmaLetter(entry) {
    var f = fold(entry && entry.lemma)
    return f.length ? f.charAt(0) : ""
}

function presentLetters(entries) {
    var seen = {}
    var out = []
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        var L = lemmaLetter(list[i])
        if (L && L >= "a" && L <= "z" && !seen[L]) {
            seen[L] = true
            out.push(L)
        }
    }
    out.sort()
    return out
}

// Set of first letters (a-z) that have at least one lemma, read from the
// index's folded lemmas in one pass. Same answer as
// entriesWithLetter(entries, L).length > 0 for every L, without folding
// every lemma again per letter.
function letterSet(index) {
    var out = {}
    var items = index && index.items ? index.items : []
    for (var i = 0; i < items.length; i++) {
        var L = items[i].lemma.charAt(0)
        if (L >= "a" && L <= "z") out[L] = true
    }
    return out
}

function entriesWithLetter(entries, letter) {
    var L = fold(letter).charAt(0)
    var out = []
    if (!L) return out
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        if (lemmaLetter(list[i]) === L) out.push(list[i])
    }
    return out
}

// Display tokens of a lemma, letters only, in order. Used for word-tap lookup.
function lemmaWords(lemma) {
    var s = String(lemma || "")
    var out = []
    var re = /[A-Za-zÀ-ɏ]+/g
    var m
    while ((m = re.exec(s))) out.push(m[0])
    return out
}

function entriesContainingWord(entries, word) {
    var w = fold(word)
    var out = []
    if (!w) return out
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        var lem = fold(list[i].lemma)
        if (lem === w || lem.indexOf(w + " ") === 0 || lem.indexOf(" " + w + " ") >= 0 || lem.substring(lem.length - w.length - 1) === " " + w)
            out.push(list[i])
    }
    return out
}

// Play choices are real `meaning` lines from the dictionary only: the
// prompt's meaning plus two other entries' meanings (distinct, non-empty).
// Never invents a distractor. Null (and Play should be hidden) if fewer
// than 3 distinct usable meanings exist.
function playLine(entry) {
    return String(entry && entry.meaning || "").trim()
}

function playDistinctCount(entries) {
    var seen = {}
    var n = 0
    var list = entries || []
    for (var i = 0; i < list.length; i++) {
        var t = playLine(list[i])
        if (t && !seen[t]) {
            seen[t] = true
            n++
        }
    }
    return n
}

function playAvailable(entries) {
    return playDistinctCount(entries) >= 3
}

// { entry, choices: [{ text, correct, id }, ...] }. Exactly one correct,
// three distinct real meanings, rng injectable. Null if the pool is too small.
function playQuestion(entries, rng) {
    if (!playAvailable(entries)) return null
    var list = entries || []
    var pool = []
    for (var i = 0; i < list.length; i++) {
        if (playLine(list[i])) pool.push(list[i])
    }
    if (pool.length < 3) return null
    var prompt = pickRandom(pool, rng)
    if (!prompt) return null
    var want = playLine(prompt)
    if (!want) return null
    var choices = [{ text: want, correct: true, id: prompt.id }]
    var order = _shuffle(pool, rng)
    for (var j = 0; j < order.length && choices.length < 3; j++) {
        if (order[j].id === prompt.id) continue
        var t = playLine(order[j])
        if (!t || t === want) continue
        var dup = false
        for (var c = 0; c < choices.length; c++) {
            if (choices[c].text === t) dup = true
        }
        if (dup) continue
        choices.push({ text: t, correct: false, id: order[j].id })
    }
    if (choices.length < 3) return null
    return { entry: prompt, choices: _shuffle(choices, rng) }
}
