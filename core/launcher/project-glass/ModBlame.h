// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QList>
#include <QRegularExpression>
#include <QString>
#include <QStringList>
#include <algorithm>
#include <functional>
#include "ModJar.h"

// Which mod a crash came from. A crash report seldom names one, but it lists the code the game
// was in, and every piece of code is in some file of the mods folder.
namespace ModBlame {
// A line of a stack trace: the class, and the mod if the line itself tells.
struct Frame {
    QString mod, className;
    bool operator==(const Frame&) const = default;
};
struct Suspect {
    enum Why { Named, Code, Thing };  // the loader names it; the error came from its code; the thing at hand is its
    QString id, name, file;
    Why why = Named;
};

// The game, the loaders, Java and the libraries they bring: in every trace, and never to blame.
inline bool common(const QString& className)
{
    static const QRegularExpression known(QStringLiteral(
        "^(?:net\\.minecraft\\.|com\\.mojang\\.|net\\.minecraftforge\\.|net\\.neoforged\\.|cpw\\.mods\\.|net\\.fabricmc\\.|org\\.quiltmc\\.|org\\.spongepowered\\.|com\\.llamalad7\\.|"
        "javax?\\.|jdk\\.|sun\\.|com\\.sun\\.|oracle\\.|org\\.lwjgl\\.|org\\.joml\\.|it\\.unimi\\.|io\\.netty\\.|com\\.google\\.|org\\.apache\\.|org\\.slf4j\\.|kotlin[.x]|scala\\.|org\\.objectweb\\.|"
        "org\\.prismlauncher\\.|org\\.multimc\\.|[a-z]{1,4}$)"));
    return known.match(className).hasMatch();
}

// "at TRANSFORMER/create@6.0.4/com.simibubi.create.Foo.bar(Foo.java:1)" (NeoForge, Forge),
// "at knot//me.jellysquid.mods.sodium.Foo.bar(Foo.java:1)" (Fabric), "j  a.b.Foo.bar(I)V+12" (Java's own crash file).
inline bool readFrame(const QString& line, Frame& frame)
{
    QString text = line.trimmed();
    static const QRegularExpression native(QStringLiteral("^[jJ] +(?:\\d+ +)?(?:%+ +)?(?:c[12] +)?([\\w.$]+)\\.[\\w$<>]+[(+]"));
    if (const auto m = native.match(text); m.hasMatch()) {
        frame = { {}, m.captured(1).section('$', 0, 0) };
        return !common(frame.className);
    }
    if (!text.startsWith(QLatin1String("at "))) return false;
    text = text.mid(3).section('(', 0, 0);
    const bool lambda = text.contains(QLatin1String("$$Lambda"));  // its name has a slash of its own
    if (lambda) text = text.section(QStringLiteral("$$Lambda"), 0, 0);
    const QString path = text.section('/', -1), before = text.contains('/') ? text.section('/', 0, -2) : QString();
    const QString full = lambda ? path : path.section('.', 0, -2), method = lambda ? QString() : path.section('.', -1);
    // What a mod's mixin put into the game's own class carries the mod's name since Mixin 0.8.6.
    static const QRegularExpression injected(QStringLiteral("^(?:handler|redirect|modify\\w*|wrap\\w*|localvar|constant|args|inject)\\$[a-z0-9]+\\$([A-Za-z0-9_\\-]+)\\$"));
    frame = { injected.match(method).captured(1), full.section('$', 0, 0) };
    if (frame.mod.isEmpty() && before.contains('@')) frame.mod = before.section('/', -1).section('@', 0, 0);
    static const QStringList platform{ "minecraft", "forge", "neoforge", "java", "fml_loader", "fml_earlydisplay", "mixinextras" };
    if (platform.contains(frame.mod)) frame.mod.clear();
    if (common(frame.className)) frame.className.clear();
    return !frame.mod.isEmpty() || !frame.className.isEmpty();
}

// The innermost cause first: it is where the error really happened.
inline QList<Frame> frames(const QString& trace, int limit = 60)
{
    QList<QList<Frame>> blocks{ {} };
    for (const auto& line : QStringView(trace).split('\n')) {
        if (line.trimmed().startsWith(QLatin1String("Caused by:"))) blocks.prepend(QList<Frame>());
        else if (Frame frame; readFrame(line.toString(), frame)) blocks.first().append(frame);
    }
    QList<Frame> all;
    for (const auto& block : std::as_const(blocks))
        for (const auto& frame : block)
            if (all.size() < limit && !all.contains(frame)) all.append(frame);
    return all;
}

// The mods to look at, the likeliest first, at most three.
// named: ids the loader gives; thing: the mod of the entity or block the game was busy with.
// ownersOf: class names -> the file each is in.
inline QList<Suspect> suspects(const QStringList& named, const QList<Frame>& trace, const QString& thing, const QList<ModScan::JarInfo>& jars,
                               const std::function<QHash<QString, QString>(const QStringList&)>& ownersOf)
{
    QList<Suspect> list;
    const auto byId = [&jars](const QString& id) -> const ModScan::JarInfo* {
        if (id.isEmpty()) return nullptr;
        const QString key = ModScan::idKey(id);
        const auto same = [&key](const QString& other) { return ModScan::idKey(other) == key; };
        for (const auto& jar : jars)
            if (same(jar.id) || std::any_of(jar.ids.cbegin(), jar.ids.cend(), same)) return &jar;
        for (const auto& jar : jars)
            if (std::any_of(jar.provides.cbegin(), jar.provides.cend(), same)) return &jar;
        return nullptr;
    };
    const auto add = [&list](const ModScan::JarInfo* jar, Suspect::Why why) {
        if (jar && std::none_of(list.cbegin(), list.cend(), [jar](const Suspect& s) { return s.file == jar->file; })) list.append({ jar->id, jar->name, jar->file, why });
    };
    for (const auto& id : named) add(byId(id), Suspect::Named);
    QStringList classes;
    for (const auto& frame : trace)
        if (!byId(frame.mod) && !frame.className.isEmpty() && !classes.contains(frame.className)) classes << frame.className;
    const auto owners = classes.isEmpty() || !ownersOf ? QHash<QString, QString>() : ownersOf(classes);
    for (const auto& frame : trace) {
        const auto* jar = byId(frame.mod);
        if (const QString file = owners.value(frame.className); !jar && !file.isEmpty())
            for (const auto& one : jars)
                if (one.file == file) jar = &one;
        add(jar, Suspect::Code);
    }
    add(byId(thing), Suspect::Thing);
    // A library that many mods need calls their code and is called by it: seldom the culprit, and
    // without it they would all stop. Last, unless it is alone.
    const auto library = [&jars](const Suspect& s) {
        return s.why != Suspect::Named && std::count_if(jars.cbegin(), jars.cend(), [&s](const ModScan::JarInfo& jar) {
            for (const auto& needs : jar.depends) if (needs.contains(s.id)) return true;
            return false;
        }) >= 3;
    };
    std::stable_partition(list.begin(), list.end(), [&library](const Suspect& s) { return !library(s); });
    return list.mid(0, 3);
}
}  // namespace ModBlame
