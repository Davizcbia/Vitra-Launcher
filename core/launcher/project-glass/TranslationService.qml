// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.LocalStorage
import "DownloadLogic.js" as Logic

// Machine translation for downloaded text (project summaries and
// descriptions) through Google Translate's web endpoint, which needs no key.
// Requests are batched, and every result is cached on disk, so a summary is
// translated once.
QtObject {
    id: service
    readonly property string provider: "google"
    // Bumped whenever results arrive: bindings that call cached() refresh.
    property int revision: 0
    readonly property string providerName: "Google"
    readonly property bool ready: true
    property var memory: ({})
    property var pending: ({})
    property var db: null
    // Translations not on disk yet: key -> text.
    property var unsaved: ({})
    property bool trimmed: false

    function tr(text) { return qsTranslate("ProjectGlass", text) }

    // Launcher language key (Prism's, e.g. "zh_CN", "en_US", "pt_BR") to a
    // translation target ("zh-CN", "zh-TW", "en", "pt", ...).
    function targetFor(languageKey) {
        var key = String(languageKey || "en").replace("-", "_")
        var base = key.split("_")[0].toLowerCase()
        if (base === "zh") return /TW|HK|MO|Hant/i.test(key) ? "zh-TW" : "zh-CN"
        return base || "en"
    }
    function base(code) { return String(code || "").split(/[-_]/)[0].toLowerCase() }

    function database() {
        if (db) return db
        try {
            db = LocalStorage.openDatabaseSync("VitraTranslations", "1.0", "Translated project text", 8 * 1024 * 1024)
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS cache(key TEXT PRIMARY KEY, text TEXT, used INTEGER)")
            })
        } catch (e) { console.warn("Translation cache unavailable:", e); db = null }
        return db
    }
    function cacheKey(text, target) { return provider + "|" + target + "|" + text }
    // The translation of `text`, or "" when there is none yet.
    function cached(text, target) {
        revision // dependency
        var hit = memory[cacheKey(text, target)]
        return hit === undefined ? "" : hit
    }
    // Fills memory from disk; returns the texts still missing.
    function loadCached(texts, target) {
        var unknown = texts.filter(function(text) { return memory[cacheKey(text, target)] === undefined })
        var store = unknown.length ? database() : null
        if (!store) return unknown
        var missing = [], found = false, now = Date.now()
        try {
            store.readTransaction(function(tx) {
                unknown.forEach(function(text) {
                    var key = cacheKey(text, target), rows = tx.executeSql("SELECT text, used FROM cache WHERE key = ?", [key]).rows
                    if (!rows.length) { missing.push(text); return }
                    memory[key] = rows.item(0).text; found = true
                    // Still in use: it outlives the ones that are not (see save).
                    if (now - rows.item(0).used > 86400000) unsaved[key] = memory[key]
                })
            })
        } catch (e) {
            console.warn("Translation cache read failed:", e)
            missing = unknown.filter(function(text) { return memory[cacheKey(text, target)] === undefined })
        }
        if (found) revision++
        return missing
    }
    function remember(pairs, target) {
        pairs.forEach(function(p) { var key = cacheKey(p.source, target); memory[key] = p.text; unsaved[key] = p.text })
        saveSoon.restart()
        revision++
    }
    // Written together a moment after the last answer: each write waits for the disk.
    property Timer saveSoon: Timer { interval: 1000; onTriggered: service.save() }
    function save() {
        var keys = Object.keys(unsaved), store = keys.length ? database() : null
        if (!store) return
        var texts = unsaved, now = Date.now()
        unsaved = {}
        try {
            store.transaction(function(tx) {
                keys.forEach(function(key) { tx.executeSql("INSERT OR REPLACE INTO cache VALUES(?, ?, ?)", [key, texts[key], now]) })
                // Keeps the newest 6000 entries; the whole table is read for it, so once a session.
                if (!trimmed) tx.executeSql("DELETE FROM cache WHERE key IN (SELECT key FROM cache ORDER BY used DESC LIMIT -1 OFFSET 6000)")
                trimmed = true
            })
        } catch (e) { console.warn("Translation cache write failed:", e) }
    }
    Component.onDestruction: save()

    // Text already in the target language comes back unchanged. English UI:
    // only text with non-Latin letters is sent (summaries are mostly English).
    function worthSending(text, target) {
        if (!String(text || "").trim().length) return false
        return base(target) !== "en" || /[^\u0000-ɏ -⁯]/.test(text)
    }
    // Translates in the background; cached() gives the results.
    function prefetch(texts, target) {
        if (!ready) return
        var unique = [], seen = {}
        texts.forEach(function(t) {
            t = String(t || "")
            if (!seen[t] && worthSending(t, target) && !pending[cacheKey(t, target)]) { seen[t] = true; unique.push(t) }
        })
        post(loadCached(unique, target), target, true, function() {})
    }
    // done(error, translations) with translations in the order of `texts`. Only what is not
    // known yet is sent, so asking again after an error sends the rest.
    function translate(texts, target, done) {
        var seen = {}
        var missing = loadCached(texts, target).filter(function(t) { var first = !seen[t]; seen[t] = true; return first })
        post(missing, target, false, function(error) {
            done(error, error ? null : texts.map(function(t) { return memory[cacheKey(t, target)] }))
        })
    }

    // ---- Requests ----
    // Open ones and ones that wait: { batch, target, automatic, done, xhr, deadline, sendAt, tries }.
    property var jobs: []
    // After "too many requests" no automatic one is sent until then; a user's own may still get through.
    property double restUntil: 0
    readonly property int requestTimeout: 20000
    // Sends texts in batches; done(error) once all are in memory or have failed.
    function post(texts, target, automatic, done) {
        var maxItems = 50, maxChars = 4500, batches = [], size = 0
        texts.forEach(function(text) {
            var last = batches[batches.length - 1]
            if (!last || last.length >= maxItems || size + text.length > maxChars) { batches.push(last = []); size = 0 }
            last.push(text); size += text.length
            pending[cacheKey(text, target)] = true
        })
        if (!batches.length) { done(""); return }
        var left = batches.length, failure = ""
        jobs = jobs.concat(batches.map(function(batch) {
            return { batch: batch, target: target, automatic: automatic, xhr: null, deadline: 0, sendAt: 0, tries: 0, done: function(error, translated) {
                if (error) failure = error
                else remember(batch.map(function(source, k) {
                    var item = translated[k]
                    // Already in the target language: keep the original.
                    return {source: source, text: item.lang && base(item.lang) === base(target) ? source : item.text}
                }), target)
                batch.forEach(function(t) { delete pending[cacheKey(t, target)] })
                if (--left === 0) done(failure)
            } }
        }))
        pump()
    }
    property Timer clock: Timer { interval: 500; repeat: true; running: service.jobs.length > 0; onTriggered: service.pump() }
    // Sends what is due, at most four of the automatic ones at once, and ends silent requests.
    function pump() {
        var now = Date.now()
        jobs.slice().forEach(function(job) {
            if (!job.xhr || now < job.deadline) return
            job.xhr.onreadystatechange = null; job.xhr.abort(); job.xhr = null
            failed(job, 0)
        })
        var open = jobs.filter(function(job) { return job.xhr && job.automatic }).length
        jobs.slice().forEach(function(job) {
            if (job.xhr || now < job.sendAt || (job.automatic && (now < restUntil || open >= 4))) return
            if (job.automatic) open++
            send(job)
        })
    }
    function send(job) {
        var xhr = new XMLHttpRequest()
        job.xhr = xhr; job.tries++; job.deadline = Date.now() + requestTimeout
        xhr.onreadystatechange = function() {
            if (job.xhr !== xhr) return
            if (xhr.readyState !== XMLHttpRequest.DONE) { job.deadline = Date.now() + requestTimeout; return }
            job.xhr = null
            if (xhr.status < 200 || xhr.status >= 300) { failed(job, xhr.status); return }
            var translated = null
            try { translated = parse(JSON.parse(xhr.responseText), job.batch.length) } catch (e) {}
            finish(job, translated ? "" : tr("The translation service returned an unexpected answer."), translated)
        }
        xhr.open("POST", "https://translate.googleapis.com/translate_a/t?client=gtx&sl=auto&tl=" + encodeURIComponent(job.target))
        xhr.setRequestHeader("Content-Type", "application/x-www-form-urlencoded;charset=UTF-8")
        xhr.send(job.batch.map(function(t) { return "q=" + encodeURIComponent(t) }).join("&"))
    }
    // Automatic ones try again for a minute and a half; one the user asked for soon says what is wrong.
    function failed(job, status) {
        if (status === 429) restUntil = Date.now() + 60000
        var pause = Logic.retryPause(status, job.tries - 1, "", 0)
        if (pause >= 0 && job.automatic && job.tries <= 3) job.sendAt = Date.now() + [5000, 20000, 60000][job.tries - 1]
        else if (pause >= 0 && status !== 429 && job.tries <= 1) job.sendAt = Date.now() + pause
        else finish(job, status === 429 ? tr("Translation limit reached. Try again later.")
                       : status ? tr("Translation failed (HTTP %1). Please retry.").replace("%1", status)
                       : tr("Translation needs a network connection. Please retry."), null)
    }
    function finish(job, error, translated) {
        jobs = jobs.filter(function(j) { return j !== job })
        job.done(error, translated)
        pump()
    }
    // [["text","lang"], ...]; older answers give a bare string per item.
    function parse(data, count) {
        var out = []
        if (typeof data === "string") data = [data]
        data.forEach(function(item) {
            if (typeof item === "string") out.push({text: item, lang: ""})
            else out.push({text: String(item[0]), lang: item[1] || ""})
        })
        if (out.length !== count) throw new Error("count")
        return out
    }
}
