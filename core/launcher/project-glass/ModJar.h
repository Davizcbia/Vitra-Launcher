// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>

// What a mod's jar says about itself. Read by ModScan.h, compared by ModSolver.h.
namespace ModScan {

// What a jar asks of another mod, or cannot run with.
struct Need {
    QString id;
    QStringList ranges;  // one of them; empty: any version
    bool breaks = false;
};

struct JarInfo {
    QString file;            // file name in the mods folder
    QStringList loaders;     // "fabric", "quilt", "forge" (mods.toml / mcmod.info), "neoforge"
    QString id, name;
    QStringList ids;         // every mod id in the jar (a mods.toml may declare several)
    QStringList provides;    // aliases and the ids of nested jars
    // Required mod ids per metadata file ("fabric", "quilt", "forge", "neoforge"):
    // a multi-loader jar lists each loader's own, and only the running loader's count.
    QHash<QString, QStringList> depends;
    QHash<QString, QList<Need>> needs;     // the same with versions, and what it breaks
    QHash<QString, QStringList> versions;  // of every mod in the jar, nested ones too, by idKey
    bool read = true;        // false: the file could not be opened (another program holds it)
    bool metadata() const { return !loaders.isEmpty(); }
};

// Mod ids are compared without case, - and _ (fabric-api / fabric_api, Connector's
// player-animator / playeranimator).
inline QString idKey(const QString& id) { return id.toLower().remove('-').remove('_'); }

// connector: Sinytra Connector is installed, which runs Fabric mods on NeoForge.
inline bool accepts(const QString& loader, const JarInfo& jar, bool connector = false)
{
    for (const auto& l : jar.loaders) {
        if (loader == "Fabric" && l == "fabric") return true;
        if (loader == "Quilt" && (l == "fabric" || l == "quilt")) return true;
        if (loader == "Forge" && l == "forge") return true;
        if (loader == "NeoForge" && (l == "neoforge" || l == "forge" || (connector && l == "fabric"))) return true;
    }
    return false;
}
// Whose metadata the running loader reads from this jar.
inline QString activeKind(const QString& loader, const JarInfo& jar)
{
    QStringList order = loader == "Fabric" ? QStringList{ "fabric" } : loader == "Quilt" ? QStringList{ "quilt", "fabric" }
                      : loader == "Forge" ? QStringList{ "forge" } : QStringList{ "neoforge", "forge", "fabric" };
    for (const auto& key : order)
        if (jar.loaders.contains(key)) return key;
    return {};
}
}  // namespace ModScan
