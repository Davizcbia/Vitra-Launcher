// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QMap>
#include <functional>
#include "ModJar.h"
#include "ModVersions.h"

// Do these mods run together? Before mods are installed their jars are read and each one's
// wishes are held against the others, the mods the instance has, the game and the loader.
// Where two do not fit, one of the new ones goes back a version (BatchInstall.cpp).
namespace ModSolver {

struct Clash {
    int owner = -1;       // whose wish it is: index in `chosen`, -1: a mod the instance has
    int other = -1;       // who is in its way: the same; the game and the loader are Fixed
    QString ownerName, otherId, otherName, have;
    QStringList ranges;   // what the owner asks for, or cannot run with
    bool breaks = false;
    ModVersions::Fit way = ModVersions::Fit::TooNew;  // how `other` misses it
};
inline constexpr int Fixed = -2;

// loader: "Fabric", "Quilt", "Forge", "NeoForge". fixed: versions by mod id ("minecraft", "fabricloader", ...).
// Only what a chosen jar has a part in. Mods that are missing altogether are not named here.
inline QList<Clash> clashes(const QList<ModScan::JarInfo>& installed, const QList<ModScan::JarInfo>& chosen, const QString& loader,
                            const QMap<QString, QString>& fixed)
{
    using namespace ModVersions;
    const Style style = loader == "Forge" || loader == "NeoForge" ? Style::Maven : Style::Fabric;
    const auto newer = [style](const QString& a, const QString& b) {
        if (style == Style::Maven) return compareMaven(a, b) > 0;
        const auto x = parse(a), y = parse(b);
        return x.valid && (!y.valid || compare(x, y) > 0);
    };
    // Of a mod that is there several times (inside other jars) the newest one is loaded.
    struct There { int from; QString version, name; };
    QHash<QString, There> there;
    for (auto it = fixed.begin(); it != fixed.end(); ++it) there.insert(ModScan::idKey(it.key()), { Fixed, it.value(), it.key() });
    const auto add = [&](const ModScan::JarInfo& jar, int from) {
        if (jar.metadata() && !ModScan::accepts(loader, jar, true)) return;
        for (auto it = jar.versions.begin(); it != jar.versions.end(); ++it)
            for (const auto& version : it.value()) {
                const auto known = there.constFind(it.key());
                if (known == there.constEnd() || (known->from != Fixed && newer(version, known->version)))
                    there.insert(it.key(), { from, version, jar.name });
            }
    };
    for (const auto& jar : installed) add(jar, -1);
    for (int i = 0; i < chosen.size(); ++i) add(chosen[i], i);

    QList<Clash> found;
    const auto ask = [&](const ModScan::JarInfo& jar, int owner) {
        const QString kind = ModScan::activeKind(loader, jar);
        const Style own = kind == "forge" || kind == "neoforge" ? Style::Maven : Style::Fabric;
        for (const auto& need : jar.needs.value(kind)) {
            const auto it = there.constFind(ModScan::idKey(need.id));
            if (it == there.constEnd() || (owner < 0 && it->from < 0) || (owner >= 0 && it->from == owner)) continue;
            const Fit fit = fits(need.ranges, it->version, own);
            if (need.breaks ? fit != Fit::Yes : fit == Fit::Yes || fit == Fit::Unknown) continue;
            found << Clash{ owner, it->from, jar.name, need.id, it->from == Fixed ? need.id : it->name, it->version, need.ranges, need.breaks,
                            !need.breaks ? fit : startsSomewhere(need.ranges, own) ? Fit::TooNew : Fit::TooOld };
        }
    };
    for (const auto& jar : installed) ask(jar, -1);
    for (int i = 0; i < chosen.size(); ++i) ask(chosen[i], i);
    return found;
}

// Which of the chosen ones should go back a version for it; -1: none can.
inline int goesBack(const Clash& clash, const std::function<bool(int)>& can)
{
    if (clash.other >= 0 && clash.way == ModVersions::Fit::TooNew && can(clash.other)) return clash.other;
    if (clash.owner >= 0 && can(clash.owner)) return clash.owner;
    return -1;
}

}  // namespace ModSolver
