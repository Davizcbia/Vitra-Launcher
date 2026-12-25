import QtQuick
import "DownloadLogic.js" as Logic

QtObject {
    id: api
    property string metadataBase: "https://meta.prismlauncher.org/v1"
    property string modrinthBase: "https://api.modrinth.com/v2"
    property string curseForgeBase: "https://api.curseforge.com/v1"
    // Empty when the build has no CurseForge API key; the provider is then hidden.
    property string curseForgeKey: ""
    property int requestTimeout: 20000
    property var quickVersions: []
    property bool quickVersionsBusy: false
    property string quickVersionsError: ""
    property var catalogue: []
    property int total: 0
    property int nextOffset: 0
    property bool hasMore: false
    property bool catalogueBusy: false
    property string catalogueError: ""
    property var releases: []
    property bool releaseBusy: false
    property string releaseError: ""
    // Required projects of the shown releases, as catalogue entries.
    property var dependencies: []
    property bool dependencyBusy: false
    property var dependencyIds: []
    property bool vanillaValid: false
    // Changelogs by "<provider>:<release>": { text, error }; not there while one is loading.
    property var changelogs: ({})
    property string catalogueKey: ""
    // The query whose rows are in catalogue: behind catalogueKey while a new search keeps
    // the last results on screen until its own arrive (stale).
    property string shownKey: ""
    property bool stale: false
    property double catalogueTime: 0
    property var catalogueArgs: null
    property var releaseArgs: null
    // Messages from the "ProjectGlass" translation (see Main.qml's tr).
    function tr(text) { return qsTranslate("ProjectGlass", text) }
    // ---- Requests ----
    // A channel (catalogue, project page, ...) has one request at a time: a new one takes the
    // old one's place, whose answer then goes nowhere. Channels that ask for the same address
    // share one flight. done(error, data) comes once, after the retries.
    property var requests: ({}) // channel -> { url, done }
    property var flights: ({})  // url -> { url, xhr, deadline, retryAt, tries, retries, patience }
    function cancel(channel) {
        var prior = requests[channel]
        if (!prior) return
        delete requests[channel]
        var flight = flights[prior.url]
        if (!flight || Object.keys(requests).some(function(c) { return requests[c].url === prior.url })) return
        delete flights[prior.url]
        hangUp(flight)
    }
    function request(channel, url, done) {
        cancel(channel)
        var cached = cache[url]
        if (cached && Date.now() - cached.time < cacheTime) { done(null, cached.data); return }
        requests[channel] = { url: url, done: done }
        if (flights[url]) return
        // Someone waits for the answer to a tap: one quick retry, then the reason.
        var tapped = channel === "quick" || channel === "missingMod"
        flights[url] = { url: url, tries: 0, retries: tapped ? 1 : 2, patience: tapped ? 10 : 60 }
        watchdog.start()
        send(flights[url])
    }
    function send(flight) {
        var xhr = new XMLHttpRequest()
        flight.xhr = xhr; flight.retryAt = 0; flight.tries++
        flight.deadline = Date.now() + requestTimeout
        xhr.onreadystatechange = function() {
            if (flight.xhr !== xhr) return
            // Every block that arrives moves the deadline: only silence ends a request.
            if (xhr.readyState !== XMLHttpRequest.DONE) { flight.deadline = Date.now() + requestTimeout; return }
            flight.xhr = null
            if (xhr.status >= 200 && xhr.status < 300) arrived(flight.url, xhr.responseText)
            else if (xhr.status) refused(flight, xhr.status, xhr.status === 429 ? tr("Too many requests. Wait a moment and retry.") : tr("HTTP ") + xhr.status + tr(" · Please retry."),
                                         xhr.getResponseHeader("Retry-After") || (xhr.status === 429 ? xhr.getResponseHeader("X-Ratelimit-Reset") : ""))
            else refused(flight, 0, tr("Network unavailable · Check your connection and retry."))
        }
        try {
            xhr.open("GET", flight.url)
            xhr.setRequestHeader("User-Agent", "ProjectGlassPrototype/0.9.30")
            xhr.setRequestHeader("Accept", "application/json")
            if (flight.url.indexOf(curseForgeBase) === 0) xhr.setRequestHeader("x-api-key", curseForgeKey)
            xhr.send()
        } catch (e) { flight.xhr = null; settle(flight.url, tr("Could not start request: ") + e.message, null) }
    }
    function hangUp(flight) {
        var xhr = flight.xhr
        flight.xhr = null
        if (xhr) { xhr.onreadystatechange = null; xhr.abort() }
    }
    function refused(flight, status, reason, asked) {
        var pause = flight.tries <= flight.retries ? Logic.retryPause(status, flight.tries - 1, asked, flight.patience) : -1
        if (pause < 0) settle(flight.url, reason, null)
        else flight.retryAt = Date.now() + pause
    }
    function arrived(url, text) {
        var data
        try { data = JSON.parse(text) }
        catch (e) { settle(url, tr("The server returned invalid JSON."), null); return }
        keep(url, data, text.length)
        settle(url, null, data)
    }
    // The answer for every channel that waits for it. A callback may cancel or start others.
    function settle(url, error, data) {
        delete flights[url]
        Object.keys(requests).filter(function(c) { return requests[c].url === url })
            .map(function(c) { return { channel: c, request: requests[c] } })
            .forEach(function(waiting) {
                if (requests[waiting.channel] !== waiting.request) return
                delete requests[waiting.channel]
                try { waiting.request.done(error, data) }
                catch (e) { console.warn("Download answer not used:", waiting.channel, e, e.stack) }
            })
    }
    property Timer watchdog: Timer {
        interval: 250; repeat: true
        onTriggered: {
            var now = Date.now()
            for (var url of Object.keys(api.flights)) {
                var flight = api.flights[url]
                if (!flight) continue
                if (flight.retryAt) { if (now >= flight.retryAt) api.send(flight) }
                else if (now >= flight.deadline) {
                    api.hangUp(flight)
                    // It was waited for already: once more at most.
                    flight.tries++
                    api.refused(flight, 0, api.tr("Request timed out · Please retry."))
                }
            }
            if (!Object.keys(api.flights).length) stop()
        }
    }
    // Answers of the last two minutes: going back and forth asks nothing again. Up to 2 MB of
    // JSON (several times that as objects), and none of it stays once the page is left alone.
    readonly property int cacheTime: 120000
    readonly property int cacheSize: 2 * 1024 * 1024
    property var cache: ({})    // url -> { time, data, size }
    function keep(url, data, size) {
        if (size > cacheSize) return
        cache[url] = { time: Date.now(), data: data, size: size }
        var urls = Object.keys(cache).sort(function(a, b) { return cache[a].time - cache[b].time })
        var total = urls.reduce(function(sum, u) { return sum + cache[u].size }, 0)
        while (total > cacheSize) { total -= cache[urls[0]].size; delete cache[urls.shift()] }
        cacheExpiry.start()
    }
    property Timer cacheExpiry: Timer {
        interval: 30000; repeat: true
        onTriggered: {
            var now = Date.now()
            for (var url of Object.keys(api.cache)) if (now - api.cache[url].time >= api.cacheTime) delete api.cache[url]
            if (!Object.keys(api.cache).length) stop()
        }
    }
    // ---- Catalogue ----
    function loadQuickVersions(force) {
        if (quickVersionsBusy || (!force && quickVersions.length)) return
        quickVersionsBusy = true; quickVersionsError = ""
        request("quickVersions", metadataBase + "/net.minecraft/index.json", function(error, data) {
            quickVersionsBusy = false
            if (error) { quickVersionsError = error; return }
            try {
                var rows = Logic.minecraftCatalogue(data, "", "Newest")
                if (!rows.length) throw new Error(tr("No Minecraft releases returned"))
                quickVersions = rows.map(function(row) { return row.version })
            } catch (e) { quickVersionsError = tr("Could not load versions: ") + e.message }
        })
    }
    function invalidateCatalogue() {
        cancel("catalogue"); catalogueBusy = false; stale = false; catalogue = []; shownKey = ""; catalogueError = ""; hasMore = false; total = 0
    }
    // The browse page's rows: "<provider>|<category>|<shelf>|<sort>|<loader>@<game>" →
    // { busy, loading, error, rows, time, used }. Kept here, not in the rows' items: those come
    // and go as the page scrolls. busy: nothing to show yet; loading: also behind old rows.
    property var shelfStates: ({})
    readonly property int shelfAge: 3600000 // older rows are asked for again as they are opened
    readonly property int shelfLimit: 60    // about four pages of rows
    property int shelvesBusy: 0
    // Each row carries its category and provider, so a row still on screen while
    // those change never asks for the new category with its old tag.
    // fit: { loader, game }, either may be "" (any).
    function shelves(category, provider, fit) {
        var source = provider === "CurseForge" && curseForgeKey ? "CurseForge" : "Modrinth"
        return Logic.shelves(category, source).map(function(s) { return Object.assign({ category: category, provider: source, loader: fit.loader, game: fit.game }, s) })
    }
    function shelfKey(shelf, sort) { return shelf.provider + "|" + shelf.category + "|" + shelf.key + "|" + sort + "|" + shelf.loader + "@" + shelf.game }
    function setShelf(key, state) {
        var all = Object.assign({}, shelfStates)
        state.used = Date.now(); all[key] = state
        // Rows of a page seen long ago go: every instance's version has rows of its own.
        var keys = Object.keys(all)
        if (keys.length > shelfLimit) keys.filter(function(k) { return !all[k].loading }).sort(function(a, b) { return all[a].used - all[b].used })
            .slice(0, keys.length - shelfLimit).forEach(function(k) { delete all[k] })
        shelfStates = all
    }
    function dropShelves() {
        Object.keys(requests).forEach(function(channel) { if (channel.indexOf("shelf:") === 0) cancel(channel) })
        cache = {}; shelfStates = {}; shelvesBusy = 0
    }
    // Asks for a row that is not there, failed or is old; called whenever one is opened.
    function loadShelf(shelf, sort) {
        var category = shelf.category, key = shelfKey(shelf, sort), old = shelfStates[key]
        if (old) old.used = Date.now()
        if (old && (old.loading || (!old.error && Date.now() - old.time < shelfAge))) return
        var limit = 30 // up to three lines of cards (Settings: Rows per section)
        // Old rows stay as they are until the new ones are there (or could not be had).
        var kept = old && !old.error ? old : null
        if (kept) kept.loading = true
        else setShelf(key, { busy: true, loading: true, error: "", rows: [], time: 0 })
        shelvesBusy++
        function finish(error, rows) {
            shelvesBusy = Math.max(0, shelvesBusy - 1)
            if (error && kept) kept.loading = false
            else setShelf(key, { busy: false, loading: false, error: error || "", rows: rows || [], time: Date.now() })
        }
        function load(url, parse) {
            request("shelf:" + key, url, function(error, data) {
                if (error) { finish(error); return }
                try { finish("", parse(data)) } catch (e) { finish(tr("Could not read catalogue: ") + e.message) }
            })
        }
        if (key.indexOf("CurseForge|") !== 0) {
            load(Logic.searchUrl(modrinthBase, category, "", sort, 0, shelf.loader, shelf.tag, limit, shelf.game), function(data) { return Logic.projects(data, category) })
            return
        }
        withCurseForgeShelf(category, shelf, "shelf:" + key + ":id", function(error, id) {
            if (error || id < 0) { finish(error, []); return }
            load(Logic.curseForgeSearchUrl(curseForgeBase, category, "", sort, 0, shelf.loader, id, limit, shelf.game), function(data) { return Logic.curseForgeProjects(data, category) })
        })
    }
    // CurseForge shelves name categories by words: the ids come from its list.
    function withCurseForgeShelf(category, shelf, channel, done) {
        if (!shelf || !shelf.tag) { done("", 0); return }
        request(channel, curseForgeBase + "/categories?gameId=432&classId=" + Logic.curseForgeClasses[category], function(error, data) {
            if (error) { done(error, -1); return }
            try { done("", Logic.curseForgeShelfId(data, shelf)) } catch (e) { done(tr("Could not read catalogue: ") + e.message, -1) }
        })
    }
    function queryKey(category, query, sort, loader, provider, shelf, game) {
        var source = provider === "CurseForge" && curseForgeKey ? "CurseForge" : "Modrinth"
        return source + "|" + category + "|" + query + "|" + sort + "|" + (category === "Mods" ? loader || "All loaders" : "") + "@" + (game || "") + (shelf && shelf.tag ? "|" + shelf.key : "")
    }
    // shelf (optional): one browse row, opened with See All. game (optional): see searchUrl.
    function loadCatalogue(category, query, sort, append, loader, provider, shelf, game) {
        var source = provider === "CurseForge" && curseForgeKey ? "CurseForge" : "Modrinth"
        var curse = source === "CurseForge" && category !== "Versions"
        var key = queryKey(category, query, sort, loader, provider, shelf, game)
        var offset = append && catalogueKey === key ? nextOffset : 0
        catalogueArgs = { category: category, query: query, sort: sort, loader: loader || "All loaders", provider: source, shelf: shelf || null, game: game || "" }
        catalogueKey = key
        if (!append) { if (!stale) { catalogue = []; shownKey = "" } total = 0; hasMore = false; nextOffset = 0 }
        catalogueBusy = true; catalogueError = ""
        if (curse && shelf && shelf.tag) {
            withCurseForgeShelf(category, shelf, "catalogue", function(error, id) {
                if (error || id < 0) { catalogueBusy = false; if (stale) { stale = false; catalogue = []; shownKey = "" } catalogueError = error; return }
                requestCatalogue(Logic.curseForgeSearchUrl(curseForgeBase, category, query, sort, offset, loader, id, 0, game), category, query, sort, append, curse, offset)
            })
            return
        }
        var url = category === "Versions" ? metadataBase + "/net.minecraft/index.json"
            : curse ? Logic.curseForgeSearchUrl(curseForgeBase, category, query, sort, offset, loader, 0, 0, game)
            : Logic.searchUrl(modrinthBase, category, query, sort, offset, loader, shelf ? shelf.tag : "", 0, game)
        requestCatalogue(url, category, query, sort, append, curse, offset)
    }
    function requestCatalogue(url, category, query, sort, append, curse, offset) {
        request("catalogue", url, function(error, data) {
            catalogueBusy = false
            if (error) { if (stale) { stale = false; catalogue = []; shownKey = "" } catalogueError = error; return }
            try {
                var rows = category === "Versions" ? Logic.minecraftCatalogue(data, query, sort) : curse ? Logic.curseForgeProjects(data, category) : Logic.projects(data, category)
                var page = category === "Versions" ? rows.length : curse ? data.data.length : data.hits.length
                // The order shifts between two pages (a download count passes another): no project twice.
                var known = {}
                if (append) catalogue.forEach(function(r) { known[r.projectId] = true })
                stale = false
                shownKey = catalogueKey; catalogueTime = Date.now()
                catalogue = append ? catalogue.concat(rows.filter(function(r) { return !known[r.projectId] })) : rows
                // CurseForge stops paging at index + pageSize = 10000.
                total = category === "Versions" ? rows.length : curse ? Math.min(Number(data.pagination && data.pagination.totalCount || 0), 10000) : Number(data.total_hits || 0)
                nextOffset = offset + page
                hasMore = category !== "Versions" && page > 0 && nextOffset < total
            } catch (e) {
                if (stale) { stale = false; catalogue = []; shownKey = "" }
                catalogueError = tr("Could not read catalogue: ") + e.message
            }
        })
    }
    // After a failed further page: that page again, the ones above stay.
    function retryCatalogue() {
        var more = catalogue.length > 0 && hasMore && !stale && shownKey === catalogueKey
        if (catalogueArgs) loadCatalogue(catalogueArgs.category, catalogueArgs.query, catalogueArgs.sort, more, catalogueArgs.loader, catalogueArgs.provider, catalogueArgs.shelf, catalogueArgs.game)
    }
    function closeReleases() {
        cancel("releases"); releases = []; releaseBusy = false; releaseError = ""; vanillaValid = false
        dependencyIds.forEach(function(id) { cancel("dependency:" + id) }); cancel("dependencies")
        dependencies = []; dependencyBusy = false; dependencyIds = []
    }
    function loadDependencies(entry, rows) {
        var ids = Logic.requiredDependencies(rows, String(entry.projectId))
        dependencyIds = ids
        if (!ids.length) return
        dependencyBusy = true
        if (entry.provider !== "CurseForge") {
            request("dependencies", modrinthBase + "/projects?ids=" + encodeURIComponent(JSON.stringify(ids)), function(error, data) {
                dependencyBusy = false
                if (error) return
                try {
                    var found = Logic.modrinthDependencies(data)
                    dependencies = ids.map(function(id) { return found.filter(function(p) { return p.projectId === id })[0] }).filter(function(p) { return !!p })
                } catch (e) {}
            })
            return
        }
        // CurseForge: one project request per dependency, kept in dependency order.
        var found = {}, pending = ids.length
        ids.forEach(function(id) {
            request("dependency:" + id, curseForgeBase + "/mods/" + encodeURIComponent(id), function(error, data) {
                if (!error) try { found[id] = Logic.curseForgeProjects({ data: [data.data] }, "Mods")[0] } catch (e) {}
                if (--pending) return
                dependencyBusy = false
                dependencies = ids.map(function(i) { return found[i] }).filter(function(p) { return !!p })
            })
        })
    }
    function loadReleases(entry, loader, targetGame, targetLoader) {
        closeReleases()
        releaseArgs = { entry: entry, loader: loader, game: targetGame, targetLoader: targetLoader }
        if (!entry) return
        releaseBusy = true
        var game = entry.category === "Versions"
        var uid = Logic.components[loader]
        var curse = !game && entry.provider === "CurseForge"
        var url = game ? metadataBase + "/" + uid + "/index.json"
            : curse ? curseForgeBase + "/mods/" + encodeURIComponent(entry.projectId) + "/files?pageSize=50&index=0"
            : Logic.modrinthAllVersionsUrl(modrinthBase, entry.projectId)
        // First verify that Minecraft / intermediary metadata contains the requested game.
        function getRows(fitting) {
            // CurseForge lists the newest 50 files of any version: a project with many of them
            // looked incompatible. The files for this instance come first, then the rest.
            if (curse && targetGame && entry.category !== "Modpacks" && !fitting) {
                request("releases", Logic.curseForgeFilesUrl(curseForgeBase, entry.projectId, entry.category, targetLoader, targetGame), function(error, data) {
                    getRows(!error && data && Array.isArray(data.data) ? data.data : [])
                })
                return
            }
            request("releases", url, function(error, data) {
                releaseBusy = false
                if (error) { releaseError = error; return }
                try {
                    if (game && loader === "Vanilla") {
                        vanillaValid = Logic.indexVersions(data).some(function(v) { return v.version === entry.version })
                        if (!vanillaValid) releaseError = tr("This Minecraft version is not listed by the provider.")
                    } else if (game) releases = Logic.loaderRows(data, loader, entry.version)
                    else {
                        if (fitting && fitting.length) {
                            var known = {}
                            fitting.forEach(function(f) { known[f.id] = true })
                            data = { data: fitting.concat((data.data || []).filter(function(f) { return !known[f.id] })) }
                        }
                        releases = Logic.projectRows(curse ? Logic.curseForgeVersions(data) : data, targetGame, targetLoader, entry.category)
                        loadDependencies(entry, releases)
                    }
                } catch (e) { releaseError = tr("Could not read versions: ") + e.message }
            })
        }
        if (game && (loader === "Fabric" || loader === "Quilt")) {
            request("releases", metadataBase + "/net.fabricmc.intermediary/index.json", function(error, data) {
                if (error) { releaseBusy = false; releaseError = error; return }
                try {
                    if (!Logic.indexVersions(data).some(function(v) { return v.version === entry.version })) { releaseBusy = false; releaseError = tr("This loader does not support the selected Minecraft version."); return }
                } catch (e) { releaseBusy = false; releaseError = tr("Could not read intermediary metadata."); return }
                getRows()
            })
        } else getRows()
    }
    // A release's changelog, asked for when the release is chosen. A failed one can be asked again.
    function changelogKey(release) { return release.provider + ":" + release.id }
    function loadChangelog(entry, release) {
        var key = changelogKey(release), known = changelogs[key]
        if (known && !known.error) return
        function show(state) { var all = Object.assign({}, changelogs); if (state) all[key] = state; else delete all[key]; changelogs = all }
        if (known) show(null)
        var curse = release.provider === "CurseForge"
        var url = curse ? curseForgeBase + "/mods/" + encodeURIComponent(entry.projectId) + "/files/" + encodeURIComponent(release.id) + "/changelog"
                        : modrinthBase + "/version/" + encodeURIComponent(release.id)
        request("changelog", url, function(error, data) {
            if (error) show({ text: "", error: error })
            else show({ text: curse ? Logic.curseForgeDescription(data && data.data) : Logic.modrinthDescription(data && data.changelog), error: "" })
        })
    }
    // One-tap download: the release of entry that fits the instance best, or null.
    function findRelease(entry, loader, game, done) {
        var curse = entry.provider === "CurseForge"
        var url = curse ? Logic.curseForgeFilesUrl(curseForgeBase, entry.projectId, entry.category, loader, game)
                        : Logic.modrinthVersionsUrl(modrinthBase, entry.projectId, entry.category, loader, game)
        request("quick", url, function(error, data) {
            if (error) { done(error, null); return }
            var best = null
            try { best = Logic.bestRelease(Logic.projectRows(curse ? Logic.curseForgeVersions(data) : data, game, loader, entry.category)) }
            catch (e) { done(tr("Could not read versions: ") + e.message, null); return }
            done("", best)
        })
    }
    function dropFind() { cancel("quick") }
    // A new query: its results take the place of the ones shown when they arrive.
    function keepCatalogue() {
        cancel("catalogue"); catalogueBusy = false; catalogueError = ""; stale = catalogue.length > 0
    }
    function retryReleases() {
        if (releaseArgs) loadReleases(releaseArgs.entry, releaseArgs.loader, releaseArgs.game, releaseArgs.targetLoader)
    }
    Component.onDestruction: Object.keys(requests).forEach(cancel)
}
