.pragma library

// Interface text from the "ProjectGlass" translation (see Main.qml's tr).
function tr(text) { return qsTranslate("ProjectGlass", text) }

var components = { Vanilla: "net.minecraft", Fabric: "net.fabricmc.fabric-loader", Forge: "net.minecraftforge", NeoForge: "net.neoforged", Quilt: "org.quiltmc.quilt-loader" }
var projectTypes = { Mods: "mod", Shaders: "shader", "Resource packs": "resourcepack", Modpacks: "modpack" }
// How long before a request that failed is sent again, in ms; -1: not again. Only what may
// pass by itself: no connection (0), too many requests, a server's fault. again: how often it
// already was; asked: the server's own wish (Retry-After), kept up to `most` seconds.
function retryPause(status, again, asked, most) {
    if (status && status !== 429 && status < 500) return -1
    var pause = again > 0 ? 5000 : 1500
    if (!asked) return pause
    var seconds = /^\d+$/.test(asked) ? Number(asked) : (Date.parse(asked) - Date.now()) / 1000
    return seconds > most ? -1 : Math.max(pause, seconds * 1000 || 0)
}
function array(value) { if (!Array.isArray(value)) throw new Error(tr("Unexpected response format")); return value }
function indexVersions(data) { return array(data && data.versions) }
function stamp(value) { var n = Date.parse(value || ""); return isNaN(n) ? 0 : n }
function date(value) { return value ? value.slice(0, 10) : tr("Date unavailable") }
function newest(a, b) { return stamp(b.date) - stamp(a.date) || b.label.localeCompare(a.label) }
function compareGame(a, b) {
    var x = a.match(/\d+|[^\d]+/g) || [], y = b.match(/\d+|[^\d]+/g) || []
    for (var i = 0; i < Math.min(x.length, y.length); i++) {
        var n = /^\d+$/.test(x[i]) && /^\d+$/.test(y[i]) ? Number(x[i]) - Number(y[i]) : x[i].localeCompare(y[i])
        if (n) return n
    }
    return x.length - y.length
}
function minecraftCatalogue(data, query, sort) {
    var q = query.trim().toLowerCase()
    var rows = indexVersions(data).filter(function(v) { return v.type === "release" && v.version && v.version.toLowerCase().indexOf(q) !== -1 }).map(function(v) {
        return { category: "Versions", name: "Minecraft " + v.version, version: v.version, badge: v.version, detail: tr("Java Edition · ") + date(v.releaseTime), date: v.releaseTime, icon: "" }
    })
    rows.sort(function(a, b) { return sort === "Name A–Z" ? a.name.localeCompare(b.name) : stamp(b.date) - stamp(a.date) })
    return rows
}
// Loaders whose mods run on this one: Quilt also runs Fabric's (PackProfile does the same).
function runsOn(loader) { loader = String(loader || "").toLowerCase(); return loader === "quilt" ? ["quilt", "fabric"] : [loader] }
// game (optional): only projects with a release for this Minecraft version.
function searchUrl(base, category, query, sort, offset, loader, tag, limit, game) {
    if (!projectTypes[category]) throw new Error(tr("Unknown project category"))
    var facets = [["project_type:" + projectTypes[category]]]
    if (category === "Mods" && loader && loader !== "All loaders") facets.push(runsOn(loader).map(function(l) { return "categories:" + l }))
    if (game) facets.push(["versions:" + game])
    if (tag) facets.push(["categories:" + tag])
    var index = sort === "Newest" ? "newest" : sort === "Updated" ? "updated" : sort === "Most Downloaded" ? "downloads" : "relevance"
    return base + "/search?query=" + encodeURIComponent(query) + "&facets=" + encodeURIComponent(JSON.stringify(facets)) + "&index=" + index + "&limit=" + (limit || 40) + "&offset=" + offset
}
// The Download page's shelves, per category: one sideways row each (Apple Music's
// browse page; user, 2026-12-12). tag: Modrinth category; cf: words that name the same
// CurseForge category (its ids are looked up, see curseForgeShelfId). Two rows for
// the ones most looked at. "" tag: the whole category.
var shelfSets = {
    Mods: [
        { key: "popular", name: "Popular", tag: "", cf: null, rows: 2, large: true, sort: "Most Downloaded" },
        { key: "optimization", name: "Optimization", tag: "optimization", cf: ["performance"], rows: 2 },
        { key: "utility", name: "Utility", tag: "utility", cf: ["utility", "qol"], rows: 2 },
        { key: "library", name: "Libraries", tag: "library", cf: ["library", "api"] },
        { key: "technology", name: "Technology", tag: "technology", cf: ["technology"] },
        { key: "magic", name: "Magic", tag: "magic", cf: ["magic"] },
        { key: "adventure", name: "Adventure", tag: "adventure", cf: ["adventure"] },
        { key: "decoration", name: "Decoration", tag: "decoration", cf: ["cosmetic", "decoration"] },
        { key: "worldgen", name: "World Generation", tag: "worldgen", cf: ["world gen", "biomes"] },
        { key: "storage", name: "Storage", tag: "storage", cf: ["storage"] },
        { key: "mobs", name: "Mobs", tag: "mobs", cf: ["mobs"] },
        { key: "equipment", name: "Equipment", tag: "equipment", cf: ["armor", "weapons"] },
        { key: "food", name: "Food", tag: "food", cf: ["food"] },
        { key: "transportation", name: "Transportation", tag: "transportation", cf: ["transport"] }
    ],
    Shaders: [
        { key: "popular", name: "Popular", tag: "", cf: null, rows: 2, large: true, sort: "Most Downloaded" },
        { key: "realistic", name: "Realistic", tag: "realistic", cf: ["realistic"] },
        { key: "vanilla-like", name: "Vanilla-like", tag: "vanilla-like", cf: ["vanilla"] },
        { key: "fantasy", name: "Fantasy", tag: "fantasy", cf: ["fantasy"] },
        { key: "cartoon", name: "Cartoon", tag: "cartoon", cf: ["cartoon"] },
        { key: "low", name: "Low-end PCs", tag: "low", cf: ["low"] },
        { key: "path-tracing", name: "Path Tracing", tag: "path-tracing", cf: null }
    ],
    "Resource packs": [
        { key: "popular", name: "Popular", tag: "", cf: null, rows: 2, large: true, sort: "Most Downloaded" },
        { key: "vanilla-like", name: "Vanilla-like", tag: "vanilla-like", cf: ["traditional"], rows: 2 },
        { key: "realistic", name: "Realistic", tag: "realistic", cf: ["realistic"] },
        { key: "simplistic", name: "Simplistic", tag: "simplistic", cf: ["simplistic"] },
        { key: "themed", name: "Themed", tag: "themed", cf: ["medieval", "modern"] },
        { key: "tweaks", name: "Tweaks", tag: "tweaks", cf: ["miscellaneous"] },
        { key: "gui", name: "Interface", tag: "gui", cf: ["gui", "interface"] },
        { key: "models", name: "Models", tag: "models", cf: ["models"] },
        { key: "utility", name: "Utility", tag: "utility", cf: ["utility"] }
    ],
    Modpacks: [
        { key: "popular", name: "Popular", tag: "", cf: null, rows: 2, large: true, sort: "Most Downloaded" },
        { key: "adventure", name: "Adventure", tag: "adventure", cf: ["adventure"], rows: 2 },
        { key: "technology", name: "Technology", tag: "technology", cf: ["tech"] },
        { key: "magic", name: "Magic", tag: "magic", cf: ["magic"] },
        { key: "lightweight", name: "Lightweight", tag: "lightweight", cf: ["small", "light"] },
        { key: "quests", name: "Quests", tag: "quests", cf: ["quests"] },
        { key: "kitchen-sink", name: "Kitchen Sink", tag: "kitchen-sink", cf: null },
        { key: "optimization", name: "Optimization", tag: "optimization", cf: null },
        { key: "challenging", name: "Challenging", tag: "challenging", cf: ["hardcore"] },
        { key: "multiplayer", name: "Multiplayer", tag: "multiplayer", cf: ["multiplayer"] }
    ]
}
function shelves(category, provider) {
    return (shelfSets[category] || []).filter(function(s) { return provider !== "CurseForge" || !s.tag || s.cf })
}
// The id of the CurseForge category that a shelf names, from /categories?classId=…:
// the first whose name holds one of its words. 0: the whole category; -1: not there.
function curseForgeShelfId(data, shelf) {
    if (!shelf.tag) return 0
    var rows = array(data && data.data), words = shelf.cf || []
    for (var w = 0; w < words.length; w++)
        for (var i = 0; i < rows.length; i++)
            if (!rows[i].isClass && String(rows[i].name || "").toLowerCase().indexOf(words[w]) >= 0) return rows[i].id
    return -1
}
function projects(data, category) {
    return array(data && data.hits).filter(function(p) { return p.project_id && p.title }).map(function(p) {
        // Resource packs and shaders: the featured screenshot is their preview.
        var gallery = Array.isArray(p.gallery) ? p.gallery.filter(function(u) { return typeof u === "string" && u.length }) : []
        return { category: category, provider: "Modrinth", projectId: p.project_id, slug: p.slug || "", name: p.title, detail: p.description || "", badge: category === "Mods" ? "MOD" : "PACK", icon: p.icon_url || "",
                 author: p.author || "", downloads: Number(p.downloads || 0), updated: p.date_modified || "",
                 preview: p.featured_gallery || gallery[0] || "", gallery: gallery }
    })
}
// CurseForge: Minecraft game id 432; class ids per category; mod loader type ids.
var curseForgeClasses = { Mods: 6, Shaders: 6552, "Resource packs": 12, Modpacks: 4471 }
var curseForgeLoaders = { Forge: 1, Fabric: 4, Quilt: 5, NeoForge: 6 }
// The search takes several loaders at once (as in FlameAPI::searchProjectsURL).
function curseForgeLoaderFilter(loader) {
    return loader === "Quilt" ? "&modLoaderTypes=" + encodeURIComponent("[" + curseForgeLoaders.Quilt + "," + curseForgeLoaders.Fabric + "]")
                              : "&modLoaderType=" + curseForgeLoaders[loader]
}
function curseForgeSearchUrl(base, category, query, sort, offset, loader, categoryId, limit, game) {
    if (!curseForgeClasses[category]) throw new Error(tr("Unknown project category"))
    // sortField: 2 popularity, 3 last updated, 6 total downloads, 11 release date.
    var field = sort === "Newest" ? 11 : sort === "Updated" ? 3 : sort === "Most Downloaded" ? 6 : 2
    var url = base + "/mods/search?gameId=432&classId=" + curseForgeClasses[category] + "&searchFilter=" + encodeURIComponent(query) + "&sortField=" + field + "&sortOrder=desc&pageSize=" + (limit || 40) + "&index=" + offset
    if (category === "Mods" && curseForgeLoaders[loader]) url += curseForgeLoaderFilter(loader)
    if (categoryId > 0) url += "&categoryId=" + categoryId
    if (game) url += "&gameVersion=" + encodeURIComponent(game)
    return url
}
// A project's files for one instance only (the plain list holds the newest 50 of any version).
function curseForgeFilesUrl(base, projectId, category, loader, game) {
    var wanted = category === "Mods" ? runsOn(loader) : []
    return base + "/mods/" + encodeURIComponent(projectId) + "/files?pageSize=50&index=0&gameVersion=" + encodeURIComponent(game) +
        (wanted.length === 1 && curseForgeLoaders[loader] ? "&modLoaderType=" + curseForgeLoaders[loader] : "")
}
// Without the changelogs: every release's would make most of the answer (see loadChangelog).
function modrinthAllVersionsUrl(base, projectId) {
    return base + "/project/" + encodeURIComponent(projectId) + "/version?include_changelog=false"
}
function modrinthVersionsUrl(base, projectId, category, loader, game) {
    return modrinthAllVersionsUrl(base, projectId) + "&game_versions=" + encodeURIComponent(JSON.stringify([game])) +
        (category === "Mods" ? "&loaders=" + encodeURIComponent(JSON.stringify(runsOn(loader))) : "")
}
function curseForgeProjects(data, category) {
    return array(data && data.data).filter(function(p) { return p.id && p.name }).map(function(p) {
        var shots = (p.screenshots || []).filter(function(s) { return s && (s.url || s.thumbnailUrl) })
        return { category: category, provider: "CurseForge", projectId: String(p.id), slug: p.slug || "", name: p.name, detail: p.summary || "", badge: category === "Mods" ? "MOD" : "PACK", icon: p.logo ? p.logo.thumbnailUrl || p.logo.url || "" : "",
                 author: p.authors && p.authors[0] ? p.authors[0].name || "" : "", downloads: Number(p.downloadCount || 0), updated: p.dateModified || "",
                 preview: shots.length ? shots[0].thumbnailUrl || shots[0].url : "", gallery: shots.map(function(s) { return s.url || s.thumbnailUrl }) }
    })
}
// CurseForge files in the Modrinth version shape projectRows reads; raw keeps the original file for installation.
function curseForgeVersions(data) {
    var loaders = ["forge", "fabric", "quilt", "neoforge"]
    return array(data && data.data).filter(function(f) { return f.id && f.isAvailable !== false }).map(function(f) {
        var tags = f.gameVersions || []
        return { id: String(f.id), name: f.displayName || f.fileName, version_number: f.fileName || "", date_published: f.fileDate || "",
                 version_type: f.releaseType === 2 ? "beta" : f.releaseType === 3 ? "alpha" : "release",
                 game_versions: tags.filter(function(t) { return /^\d+\.\d+/.test(t) }),
                 loaders: tags.map(function(t) { return t.toLowerCase() }).filter(function(t) { return loaders.indexOf(t) >= 0 }),
                 // relationType 3: required dependency.
                 dependencies: (f.dependencies || []).filter(function(d) { return d.relationType === 3 && d.modId }).map(function(d) { return { project_id: String(d.modId), dependency_type: "required" } }),
                 raw: f }
    })
}
// The release a one-tap download takes: the newest finished one that fits the instance,
// else the newest beta or alpha that does. rows: projectRows' (fitting ones first, newest first).
function bestRelease(rows) {
    var fits = rows.filter(function(r) { return r.eligible })
    return fits.filter(function(r) { return r.versionType === "release" })[0] || fits[0] || null
}
// Where a name may wrap: after - _ / : (and a dot that is not in a number) and between words written together
// ("FerriteCore" → Ferrite·Core), not in the middle of one. Zero-width spaces.
function softBreaks(name) {
    return String(name || "").replace(/([a-z0-9])([A-Z])/g, "$1\u200B$2").replace(/([-_/:]|\.(?!\d))(?=\S)/g, "$1\u200B")
}
// Required projects of the best-matching releases (the first rank present), in first-seen order.
function requiredDependencies(rows, selfId) {
    var best = rows.length ? rows[0].rank : 0, ids = []
    rows.forEach(function(r) {
        if (r.rank !== best) return
        var deps = r.dependencies || []
        deps.forEach(function(d) {
            var id = d.project_id ? String(d.project_id) : ""
            if (d.dependency_type === "required" && id && id !== selfId && ids.indexOf(id) < 0) ids.push(id)
        })
    })
    return ids
}
function modrinthDependencies(data) {
    return array(data).filter(function(p) { return p.id && p.title }).map(function(p) {
        return { category: "Mods", provider: "Modrinth", projectId: p.id, slug: p.slug || "", name: p.title, detail: p.description || "", badge: "MOD", icon: p.icon_url || "" }
    })
}
// Qt's text items fetch every picture and style sheet a text names, also from a share on the
// network, and take "< img" and "<&#105;mg" for tags as well. So HTML is put together again from
// the tags and attributes that only set text, and any other "<" is a character.
var textTags = /^(a|address|b|big|blockquote|br|center|cite|code|dd|del|dfn|div|dl|dt|em|font|h[1-6]|hr|i|ins|kbd|li|nobr|ol|p|pre|q|s|samp|small|span|strike|strong|sub|sup|table|tbody|td|tfoot|th|thead|tr|tt|u|ul|var)$/i
var textAttributes = /^(href|align|valign|color|bgcolor|face|size|width|height|border|cellpadding|cellspacing|colspan|rowspan|start|type|dir|style)$/i
function textHtml(html) {
    return html.replace(/<!--[\s\S]*?-->/g, "").replace(/<(script|style|title)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, "")
        .replace(/<(?:(\/?)([a-z][a-z0-9:-]*)([^<>]*)>)?/gi, function(m, end, name, rest) {
            if (!name) return "&lt;"
            if (!textTags.test(name)) return ""
            var kept = ""
            if (!end) rest.replace(/([a-z-]+)\s*=\s*("[^"]*"|'[^']*'|[^\s"'>]+)/gi, function(a, key, value) {
                value = value.replace(/^["']|["']$/g, "").replace(/"/g, "&quot;")
                if (textAttributes.test(key) && (key.toLowerCase() !== "style" || (/^[\w\s:;,.%#!()'-]*$/.test(value) && !/url|image/i.test(value))))
                    kept += " " + key + '="' + value + '"'
            })
            return "<" + end + name + kept + ">"
        })
}
// CurseForge descriptions are HTML; images and embeds would stretch the page.
// Items and paragraphs that held only an image are dropped with it.
function curseForgeDescription(html) {
    return textHtml(String(html || ""))
        .replace(/<a\b[^>]*>\s*<\/a>/gi, "")
        .replace(/<li\b[^>]*>(\s|&nbsp;|<br\s*\/?>)*<\/li>/gi, "")
        .replace(/<p\b[^>]*>(\s|&nbsp;|<br\s*\/?>)*<\/p>/gi, "")
}

// A project description split into text and picture blocks: the pictures become
// NetPicture items between the text. Badges (shields and other small SVGs) are left out; an image
// wrapped in a link is shown without the link.
function descriptionImageUrl(tag) {
    var m = String(tag).match(/\bsrc\s*=\s*["']([^"']+)["']/i)
    return m ? decodeEntities(m[1]) : ""
}
function descriptionBadge(url) {
    return /shields\.io|badge|\.svg(\?|#|$)|bstats\.org|discord(app)?\.com\/api\/guilds/i.test(url)
}
// Code keeps its angle brackets (`/give <player>`): it is taken out before a description is
// worked over, a marker holding each one's place. Leftmost first, as a Markdown reader goes:
// a backtick in a comment or after a backslash opens nothing.
var markdownCode = new RegExp([
    "<!--[\\s\\S]*?-->",
    "\\\\[\\s\\S]",
    // A fenced block, also in a quote or a list; to the end of the text if it is never closed.
    "^[ \\t>]*(?:(?:[-*+]|\\d+[.)])[ \\t]+)?(`{3,}|~{3,})[^\\n`]*$(?:[\\s\\S]*?\\n[ \\t>]*\\1[`~]*[ \\t]*$|[\\s\\S]*)",
    // A code span, within its paragraph; ticks that nothing closes are passed over whole
    // (trying each shorter run of them could take minutes on a hostile text).
    "(`+)(?!`)(?:(?!\\n[ \\t]*\\n)[\\s\\S])*?[^`]\\2(?!`)",
    "`+",
    "<code\\b[^>]*>([\\s\\S]*?)</code>"
].join("|"), "gim")
function setCodeAside(markdown, kept) {
    function keep(code) { kept.push(code); return "\u0002" + (kept.length - 1) + "\u0002" }
    return String(markdown || "").replace(/[\u0001\u0002]/g, "").replace(/\r\n?/g, "\n").replace(markdownCode, function(m, fence, ticks, code) {
        if (fence || ticks || m === "\\<") return keep(m)
        if (m.charAt(0) === "\\" || m.charAt(0) === "`") return m
        if (code === undefined) return "" // a comment
        code = decodeEntities(code.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, ""))
        return code.trim().length ? keep("`" + code + "`") : code
    })
}
function putCodeBack(text, kept) {
    return text.replace(/\u0002(\d+)\u0002/g, function(m, i) { return kept[Number(i)] })
}
function descriptionSegments(body, html) {
    var images = [], kept = [], text = html ? String(body || "") : setCodeAside(body, kept)
    function token(url) {
        url = String(url || "").trim()
        if (!/^https?:\/\//i.test(url) || descriptionBadge(url)) return ""
        images.push(url)
        return "\n\n\u0001" + (images.length - 1) + "\u0001\n\n"
    }
    if (!html) {
        text = text.replace(/\[!\[[^\]]*\]\(\s*<?([^)\s>]+)>?[^)]*\)\]\([^)]*\)/g, function(m, url) { return token(url) })
            .replace(/!\[[^\]]*\]\(\s*<?([^)\s>]+)>?[^)]*\)/g, function(m, url) { return token(url) })
    }
    text = text.replace(/<a\b[^>]*>\s*(<img\b[^>]*>)\s*<\/a>/gi, function(m, tag) { return token(descriptionImageUrl(tag)) })
        .replace(/<img\b[^>]*>/gi, function(tag) { return token(descriptionImageUrl(tag)) })
    var parts = text.split(/\u0001(\d+)\u0001/), result = []
    for (var i = 0; i < parts.length; ++i) {
        if (i % 2) { result.push({ kind: "image", text: "", url: images[Number(parts[i])] }); continue }
        var block = html ? curseForgeDescription(parts[i]) : putCodeBack(plainMarkdown(parts[i]), kept)
        var visible = html ? decodeEntities(block.replace(/<[^>]+>/g, "")).trim() : block.trim()
        if (visible.length) result.push({ kind: "text", text: block, url: "" })
    }
    return result
}

// Description translation (Translate button on a project page). A text
// block becomes Markdown with its link targets swapped for short tokens, so
// the translator cannot break the URLs; HTML (CurseForge) is reduced to
// Markdown first. The translation is shown as Markdown.
function htmlToMarkdown(html) {
    var text = String(html || "")
        .replace(/<!--[\s\S]*?-->/g, "")
        .replace(/<h([1-6])\b[^>]*>([\s\S]*?)<\/h\1>/gi, function(m, level, title) { return "\n\n" + "######".slice(0, Number(level)) + " " + title.replace(/<[^>]+>/g, "").trim() + "\n\n" })
        .replace(/<br\s*\/?>/gi, "  \n")
        .replace(/<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi, function(m, href, label) {
            label = label.replace(/<[^>]+>/g, "").trim()
            return label.length ? "[" + label + "](" + href + ")" : ""
        })
        .replace(/<(b|strong)\b[^>]*>([\s\S]*?)<\/\1>/gi, "**$2**")
        .replace(/<(i|em)\b[^>]*>([\s\S]*?)<\/\1>/gi, "*$2*")
        .replace(/<li\b[^>]*>/gi, "\n- ")
        .replace(/<\/?(p|div|center|ul|ol|table|tr|blockquote|section|article|hr)\b[^>]*>/gi, "\n\n")
        .replace(/<\/?[a-zA-Z][^>]*>/g, "")
    return decodeText(text).replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim()
}
function translationSource(text, html) {
    var links = []
    var markdown = (html ? htmlToMarkdown(text) : String(text || ""))
        .replace(/\]\(([^)\s]+)\)/g, function(m, url) { links.push(url); return "](#" + (links.length - 1) + ")" })
    return { text: markdown, links: links }
}
function restoreTranslation(text, links) {
    return String(text || "")
        // Chinese and Japanese output turns Markdown marks full-width.
        .replace(/^([ \t]*)([＃#]{1,6})/gm, function(m, space, marks) { return space + marks.replace(/＃/g, "#") })
        .replace(/^([ \t]*)[－—•・]\s*/gm, "$1- ")
        .replace(/＊/g, "*").replace(/［/g, "[").replace(/］/g, "]")
        // Translators add spaces inside the Markdown punctuation.
        .replace(/\]\s*[\(（]\s*#\s*(\d+)\s*[\)）]/g, function(m, i) { return "](" + (links[Number(i)] || "#") + ")" })
        .replace(/\[\s+/g, "[").replace(/\*\*\s+([^*]+?)\s+\*\*/g, "**$1**")
        .replace(/^(#{1,6})([^#\s])/gm, "$1 $2")
}
// Splits at paragraph breaks into pieces of at most `limit` characters.
function translationChunks(text, limit) {
    var paragraphs = String(text || "").split(/(\n\n+)/), chunks = [], current = ""
    for (var i = 0; i < paragraphs.length; ++i) {
        var piece = paragraphs[i]
        while (piece.length > limit) {
            if (current.length) { chunks.push(current); current = "" }
            chunks.push(piece.slice(0, limit)); piece = piece.slice(limit)
        }
        if (current.length + piece.length > limit) { chunks.push(current); current = "" }
        current += piece
    }
    if (current.length) chunks.push(current)
    return chunks
}
function decodeEntities(text) {
    return text.replace(/&nbsp;/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
               .replace(/&quot;/g, "\"").replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&")
}
// The same for Markdown: an escaped tag ("&lt;player&gt;") stays text and is not read as one.
function decodeText(text) { return decodeEntities(text.replace(/&lt;(?=[a-zA-Z\/!?])/g, "\\<")) }
// Modrinth descriptions are Markdown with embedded HTML (details/summary,
// badges, centred images). Qt's Markdown renderer splits lists and inline
// code inside HTML blocks, leaving empty bullets and run-together text.
// Reduce the body to plain Markdown: details
// open with their summary as a bold heading, simple tags become Markdown,
// images and image-only links and list items go, other tags are removed.
function modrinthDescription(markdown) {
    var kept = [], text = setCodeAside(markdown, kept)
    return putCodeBack(plainMarkdown(text), kept)
}
// Markdown as a text item gets it: no tag and no picture in it, which the item would fetch (see
// textHtml). A zero-width character parts "<" and "!" from what follows, in code too, as Qt may
// not take for code what setCodeAside does.
function inertMarkdown(text) { return String(text || "").replace(/<(?=[a-zA-Z\/!?])/g, "<\u200c").replace(/!(?=\[)/g, "!\u200c") }
// The text with its code set aside.
function plainMarkdown(text) {
    text = text.replace(/!\[[^\]]*\]\([^)]*\)/g, "")
        .replace(/<(img|iframe|video|source|picture)\b[^>]*>(<\/(iframe|video|picture)>)?/gi, "")
        .replace(/<summary\b[^>]*>([\s\S]*?)<\/summary>/gi, function(m, title) { return "\n\n**" + title.trim() + "**\n\n" })
        .replace(/<\/?details\b[^>]*>/gi, "\n\n")
        .replace(/<h([1-6])\b[^>]*>([\s\S]*?)<\/h\1>/gi, function(m, level, title) { return "\n\n" + "######".slice(0, Number(level)) + " " + title.trim() + "\n\n" })
        .replace(/<br\s*\/?>/gi, "  \n")
        .replace(/<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi, function(m, href, label) {
            label = label.replace(/<[^>]+>/g, "").trim()
            return label.length ? "[" + label + "](" + href + ")" : ""
        })
        .replace(/<(b|strong)\b[^>]*>([\s\S]*?)<\/\1>/gi, "**$2**")
        .replace(/<(i|em)\b[^>]*>([\s\S]*?)<\/\1>/gi, "*$2*")
        .replace(/<li\b[^>]*>/gi, "\n- ")
        .replace(/<\/?(p|div|center|ul|ol|table|tr|blockquote|section|article|hr)\b[^>]*>/gi, "\n\n")
        .replace(/<(https?:\/\/[^\s<>]+)>/gi, "$1")
        .replace(/<\/?[a-zA-Z][^>]*>/g, "")
        .replace(/\[\s*\]\([^)]*\)/g, "")
    // A picture written some other way ("![name][1]") leaves its name.
    text = decodeText(text).replace(/!\[/g, "[")
    // Bullets left without content (they held only an image or a badge).
    text = text.split("\n").filter(function(line) { return !/^\s*([-*+]|\d+[.)])\s*$/.test(line) }).join("\n")
    return text.replace(/\n{3,}/g, "\n\n").trim()
}
function requirementsMatch(row, game) {
    var reqs = row.requires || []
    for (var i = 0; i < reqs.length; i++) {
        if (reqs[i].uid === "net.minecraft" && reqs[i].equals && reqs[i].equals !== game) return false
    }
    return true
}
function loaderRows(data, loader, game) {
    return indexVersions(data).filter(function(v) {
        if (!v.version || !requirementsMatch(v, game)) return false
        // Forge and NeoForge must explicitly identify the exact Minecraft version.
        return loader === "Fabric" || loader === "Quilt" || (v.requires || []).some(function(r) { return r.uid === "net.minecraft" && r.equals === game })
    }).map(function(v) {
        return { id: loader + ":" + v.version, loaderVersion: v.version, label: v.version, date: v.releaseTime || "", detail: date(v.releaseTime) + (v.recommended ? tr(" · Recommended") : ""), group: loader + tr(" · Minecraft ") + game, gameVersion: game, eligible: true }
    }).sort(newest)
}
function newestGame(games) { return games.reduce(function(a, b) { return compareGame(a, b) < 0 ? b : a }) }
function projectRows(data, target, loader, category) {
    var wanted = runsOn(loader)
    var rows = array(data).filter(function(v) { return v.id && Array.isArray(v.game_versions) && v.game_versions.length }).map(function(v) {
        var sameGame = !!target && v.game_versions.indexOf(target) >= 0
        var sameLoader = category !== "Mods" || (v.loaders || []).some(function(l) { return wanted.indexOf(l) >= 0 })
        var game = sameGame ? target : newestGame(v.game_versions)
        var rank = sameGame ? (sameLoader ? 0 : 1) : 2
        var group = category === "Modpacks" ? tr("New instance · Minecraft ") + game : rank === 0 ? tr("Current instance · Minecraft ") + target : rank === 1 ? "Minecraft " + target + tr(" · Different loader") : "Minecraft " + game
        // Why this version cannot go into the target instance.
        var issue = ""
        if (category !== "Modpacks" && target) {
            if (!sameGame) issue = tr("Made for Minecraft %1 · this instance uses %2").replace("%1", game).replace("%2", target)
            else if (!sameLoader) issue = tr("Needs %1 · this instance uses %2").replace("%1", (v.loaders || []).map(function(name) { return name === "neoforge" ? "NeoForge" : name.charAt(0).toUpperCase() + name.slice(1) }).join(", ")).replace("%2", loader)
        }
        return { id: v.id, label: v.name || v.version_number || v.id, date: v.date_published || "", gameVersion: game, group: group, rank: rank, issue: issue, eligible: category === "Modpacks" || (sameGame && sameLoader), raw: v.raw || v, versionType: v.version_type || "release",
                 detail: date(v.date_published) + " · " + (v.loaders || []).join(", ") + " · " + (v.version_type || "release"),
                 versionNumber: v.version_number || "", files: v.files || [], dependencies: v.dependencies || [], gameVersions: v.game_versions, loaders: v.loaders || [],
                 provider: v.raw ? "CurseForge" : "Modrinth" }
    })
    // Game versions and dates are read once each, not in every comparison (a project can have a thousand versions).
    var place = {}, time = {}
    rows.forEach(function(r) { place[r.gameVersion] = 0; time[r.date] = stamp(r.date) })
    Object.keys(place).sort(compareGame).forEach(function(game, i) { place[game] = i })
    return rows.sort(function(a, b) {
        return a.rank - b.rank || (a.rank === 2 ? place[b.gameVersion] - place[a.gameVersion] : 0) || time[b.date] - time[a.date] || b.label.localeCompare(a.label)
    })
}
