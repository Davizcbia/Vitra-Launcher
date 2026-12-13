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
    property var requests: ({})
    property var cache: ({})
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
    // Request identities isolate catalogues, project pages, loader changes, and retries.
    function cancel(channel) {
        var prior = requests[channel]
        requests[channel] = null
        if (prior) { prior.xhr.onreadystatechange = null; prior.xhr.abort() }
    }
    function request(channel, url, done) {
        cancel(channel)
        var cached = cache[url]
        if (cached && Date.now() - cached.time < 120000) { done(null, cached.data); return }
        var xhr = new XMLHttpRequest()
        var state = { xhr: xhr, deadline: Date.now() + requestTimeout, fail: done }
        requests[channel] = state
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || requests[channel] !== state) return
            requests[channel] = null
            if (xhr.status < 200 || xhr.status >= 300) {
                var reason = xhr.status === 429 ? tr("Too many requests. Wait a moment and retry.") : xhr.status ? tr("HTTP ") + xhr.status + tr(" · Please retry.") : tr("Network unavailable · Check your connection and retry.")
                done(reason, null); return
            }
            var data
            try { data = JSON.parse(xhr.responseText) }
            catch (e) { done(tr("The server returned invalid JSON."), null); return }
            var now = Date.now()
            Object.keys(cache).forEach(function(key) { if (now - cache[key].time >= 120000) delete cache[key] })
            var keys = Object.keys(cache).sort(function(a, b) { return cache[a].time - cache[b].time })
            while (keys.length >= 48) delete cache[keys.shift()]
            cache[url] = { time: now, data: data }
            done(null, data)
        }
        try {
            xhr.open("GET", url)
            xhr.setRequestHeader("User-Agent", "ProjectGlassPrototype/0.9.30")
            xhr.setRequestHeader("Accept", "application/json")
            if (url.indexOf(curseForgeBase) === 0) xhr.setRequestHeader("x-api-key", curseForgeKey)
            xhr.send()
        } catch (e) { requests[channel] = null; done(tr("Could not start request: ") + e.message, null) }
    }
    property Timer watchdog: Timer {
        interval: 250; repeat: true
        running: api.catalogueBusy || api.releaseBusy || api.quickVersionsBusy || api.dependencyBusy || api.shelvesBusy > 0 || api.quickBusy
        onTriggered: {
            for (var channel in api.requests) {
                var state = api.requests[channel]
                if (state && Date.now() >= state.deadline) {
                    api.cancel(channel)
                    state.fail(tr("Request timed out · Please retry."), null)
                }
            }
        }
    }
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
    // The browse page's rows: "<provider>|<category>|<shelf>|<sort>" → { busy, error, rows }.
    // Kept here, not in the rows' items: those come and go as the page scrolls.
    property var shelfStates: ({})
    property int shelvesBusy: 0
    property bool quickBusy: false  // a one-tap download is looking for its release (Main.qml)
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
        all[key] = state; shelfStates = all
    }
    function dropShelves() {
        for (var channel in requests) if (channel.indexOf("shelf:") === 0) cancel(channel)
        cache = {}; shelfStates = {}; shelvesBusy = 0
    }
    function loadShelf(shelf, sort) {
        var category = shelf.category, key = shelfKey(shelf, sort)
        if (shelfStates[key] && !shelfStates[key].error) return
        var limit = 30 // up to three lines of cards (Settings: Rows per section)
        setShelf(key, { busy: true, error: "", rows: [] }); shelvesBusy++
        function finish(error, rows) { shelvesBusy = Math.max(0, shelvesBusy - 1); setShelf(key, { busy: false, error: error || "", rows: rows || [] }) }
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
        if (!append) { if (!stale) catalogue = []; total = 0; hasMore = false; nextOffset = 0 }
        catalogueBusy = true; catalogueError = ""
        if (curse && shelf && shelf.tag) {
            withCurseForgeShelf(category, shelf, "catalogue", function(error, id) {
                if (error || id < 0) { catalogueBusy = false; if (stale) { stale = false; catalogue = [] } catalogueError = error; return }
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
            if (error) { if (stale) { stale = false; catalogue = [] } catalogueError = error; return }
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
            } catch (e) { catalogueError = tr("Could not read catalogue: ") + e.message }
        })
    }
    function retryCatalogue() {
        if (catalogueArgs) loadCatalogue(catalogueArgs.category, catalogueArgs.query, catalogueArgs.sort, false, catalogueArgs.loader, catalogueArgs.provider, catalogueArgs.shelf, catalogueArgs.game)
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
            : modrinthBase + "/project/" + encodeURIComponent(entry.projectId) + "/version"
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
    // One-tap download: the release of entry that fits the instance best, or null.
    function findRelease(entry, loader, game, done) {
        quickBusy = true
        var curse = entry.provider === "CurseForge"
        var url = curse ? Logic.curseForgeFilesUrl(curseForgeBase, entry.projectId, entry.category, loader, game)
                        : Logic.modrinthVersionsUrl(modrinthBase, entry.projectId, entry.category, loader, game)
        request("quick", url, function(error, data) {
            quickBusy = false
            if (error) { done(error, null); return }
            var best = null
            try { best = Logic.bestRelease(Logic.projectRows(curse ? Logic.curseForgeVersions(data) : data, game, loader, entry.category)) }
            catch (e) { done(tr("Could not read versions: ") + e.message, null); return }
            done("", best)
        })
    }
    function dropFind() { cancel("quick"); quickBusy = false }
    // A new query: its results take the place of the ones shown when they arrive.
    function keepCatalogue() {
        cancel("catalogue"); catalogueBusy = false; catalogueError = ""; stale = catalogue.length > 0
    }
    function retryReleases() {
        if (releaseArgs) loadReleases(releaseArgs.entry, releaseArgs.loader, releaseArgs.game, releaseArgs.targetLoader)
    }
    Component.onDestruction: { cancel("catalogue"); cancel("releases") }
}
