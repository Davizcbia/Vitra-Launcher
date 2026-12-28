// SPDX-License-Identifier: GPL-3.0-only
// Version ranges of both kinds, and which mod goes back a version when two do not fit.
#include "../ModSolver.h"
#include "../RemoteJar.h"
#include <cstdio>
using namespace ModVersions;
static int bad = 0;
static void is(const char* what, bool ok) { if (!ok) { ++bad; std::printf("WRONG: %s\n", what); } }
static Fit fab(const char* r, const char* v) { return fitsFabric(r, v); }
static Fit mav(const char* r, const char* v) { return fitsMaven(r, v); }
#define YES(x) is(#x, x == Fit::Yes)
#define NEW(x) is(#x, x == Fit::TooNew)
#define OLD(x) is(#x, x == Fit::TooOld)
#define ANY(x) is(#x, x == Fit::Unknown)

static ModScan::JarInfo mod(const QString& loader, const QString& id, const QString& version, QList<ModScan::Need> needs = {})
{
    ModScan::JarInfo jar;
    jar.id = jar.name = id; jar.ids = QStringList{ id }; jar.loaders = QStringList{ loader };
    jar.versions[ModScan::idKey(id)] = QStringList{ version }; jar.needs[loader] = needs;
    return jar;
}
// As BatchInstall.cpp does it: go back until nothing is in the way. Returns the index taken of each list, or empty.
static QList<int> solve(const QList<ModScan::JarInfo>& installed, const QList<QList<ModScan::JarInfo>>& lists, const QString& loader, const QMap<QString, QString>& fixed)
{
    QList<int> at(lists.size(), 0);
    for (int round = 0; round < 100; ++round) {
        QList<ModScan::JarInfo> chosen;
        for (int i = 0; i < lists.size(); ++i) chosen << lists[i][at[i]];
        const auto found = ModSolver::clashes(installed, chosen, loader, fixed);
        if (found.isEmpty()) return at;
        const int back = ModSolver::goesBack(found.first(), [&](int i) { return at[i] + 1 < lists[i].size(); });
        if (back < 0) return {};
        ++at[back];
    }
    return {};
}

int main()
{
    YES(fab("*", "1.0")); YES(fab("", "1.0")); YES(fab(">=0.5.0", "0.5.8+mc1.20.1")); OLD(fab(">=0.6", "0.5.8")); NEW(fab("<0.6", "0.6.0"));
    YES(fab(">=0.5 <0.6", "0.5.11")); NEW(fab(">=0.5 <0.6", "0.6.5")); YES(fab(">= 0.5", "0.5")); YES(fab("1.20", "1.20.0"));
    YES(fab("1.20.x", "1.20.4")); NEW(fab("1.20.x", "1.21")); OLD(fab("1.20.x", "1.19.4")); YES(fab("1.x", "1.21.1")); YES(fab("~1.21.1", "1.21.4")); NEW(fab("~1.21", "1.22"));
    YES(fab("^2.1", "2.9")); NEW(fab("^2.1", "3.0")); OLD(fab("^2.1", "2.0")); YES(fab("=1.2.3", "1.2.3+build")); NEW(fab("1.2.3", "1.2.4"));
    OLD(fab(">=1.0", "1.0-beta.1")); YES(fab(">=1.0-", "1.0-beta.1")); YES(fab(">=1.0-beta.2", "1.0-beta.10")); YES(fab(">1.0-rc.1", "1.0"));
    YES(fab(">=0.15.0", "0.16.10")); YES(fab(">=26.1", "26.3")); ANY(fab(">=1.0", "${version}")); ANY(fab(">=abc", "1.0")); YES(fab(">=1.20 <=1.21.1", "1.21.1"));
    YES(mav("[1.20,1.21)", "1.20.1")); NEW(mav("[1.20,1.21)", "1.21")); OLD(mav("[47,)", "46.0.1")); YES(mav("[47,)", "47.2.0")); YES(mav("[1.0]", "1.0")); NEW(mav("[1.0]", "1.1"));
    YES(mav("(,2.0)", "1.9")); NEW(mav("(,2.0)", "2.0")); YES(mav("1.0", "9.9")); YES(mav("*", "3")); YES(mav("", "3")); YES(mav("[1,2),[3,4)", "3.5")); NEW(mav("[1,2),[3,4)", "4"));
    OLD(mav("[21.1.77,)", "21.1.76")); YES(mav("[21.0.0-beta,)", "21.1.1")); OLD(mav("[21.1,)", "21.1-beta")); YES(mav("[1.20.1-4.3,)", "1.20.1-4.3.2")); ANY(mav("[${v},)", "1")); ANY(mav("[1,)", "NONE"));
    YES(mav("[9.2,)", "9.2.14")); YES(mav("(1.0,2.0]", "2.0")); OLD(mav("(1.0,2.0]", "1.0"));
    YES(fits({ "<1", ">=2" }, "2.1", Style::Fabric)); NEW(fits({ "<1", "=1.2" }, "1.5", Style::Fabric));

    using ModScan::Need;
    const QMap<QString, QString> env{ { "minecraft", "1.21.1" }, { "fabricloader", "0.16.10" } };
    const auto sodium = [](const char* v) { return mod("fabric", "sodium", v); };
    const auto iris = [](const char* v, const char* wants) { return mod("fabric", "iris", v, { Need{ "sodium", { wants }, false } }); };
    // Three that all fit: the newest of each.
    is("all newest", solve({}, { { sodium("0.6.9"), sodium("0.6.0") }, { iris("1.8.1", ">=0.6"), iris("1.8.0", ">=0.6") }, { mod("fabric", "lithium", "0.14") } }, "Fabric", env) == QList<int>{ 0, 0, 0 });
    // The newest Sodium is past what Iris takes: Sodium goes back, Iris stays.
    is("the wanted one goes back", solve({}, { { sodium("0.7.0"), sodium("0.6.9"), sodium("0.6.0") }, { iris("1.8.1", "0.6.x") } }, "Fabric", env) == QList<int>{ 1, 0 });
    // The instance has an older Sodium: Iris goes back, what is installed stays.
    is("installed stays", solve({ sodium("0.5.11") }, { { iris("1.8", ">=0.6"), iris("1.7.5", ">=0.6"), iris("1.7", "0.5.x") } }, "Fabric", env) == QList<int>{ 2 });
    // An installed mod cannot run with the newest.
    is("an installed mod's wish", solve({ mod("fabric", "extra", "1", { Need{ "sodium", { ">=0.7" }, true } }) }, { { sodium("0.7.0"), sodium("0.6.9") } }, "Fabric", env) == QList<int>{ 1 });
    is("the game", solve({}, { { mod("fabric", "a", "3", { Need{ "minecraft", { "~1.21.4" }, false } }), mod("fabric", "a", "2", { Need{ "minecraft", { "1.21.1" }, false } }) } }, "Fabric", env) == QList<int>{ 1 });
    is("the loader", solve({}, { { mod("fabric", "a", "3", { Need{ "fabricloader", { ">=0.17" }, false } }), mod("fabric", "a", "2", { Need{ "fabricloader", { ">=0.15" }, false } }) } }, "Fabric", env) == QList<int>{ 1 });
    is("no way", solve({}, { { mod("fabric", "a", "1", { Need{ "b", { "*" }, true } }) }, { mod("fabric", "b", "1") } }, "Fabric", env).isEmpty());
    is("forge", solve({}, { { mod("neoforge", "create", "6.0.4"), mod("neoforge", "create", "0.5.1") }, { mod("neoforge", "addon", "1", { Need{ "create", { "[0.5,6)" }, false } }) } }, "NeoForge", { { "minecraft", "1.21.1" }, { "neoforge", "21.1.77" } }) == QList<int>{ 1, 0 });
    // Not read by this loader, or not there at all: no reason to go back.
    is("missing is not a clash", ModSolver::clashes({}, { iris("1.8", ">=0.6") }, "Fabric", env).isEmpty());
    is("two installed ones", ModSolver::clashes({ sodium("0.5"), iris("1.8", ">=0.6") }, { mod("fabric", "c", "1") }, "Fabric", env).isEmpty());
    // Inside other jars the newest copy counts.
    auto pack = mod("fabric", "pack", "1"); pack.versions["clothconfig"] = QStringList{ "11.0" };
    is("newest copy", ModSolver::clashes({ pack }, { mod("fabric", "cloth-config", "15.0"), mod("fabric", "d", "1", { Need{ "cloth-config2", {}, false }, Need{ "cloth_config", { ">=14" }, false } }) }, "Fabric", env).isEmpty());
    // Which mods read a controller: by id, by an id in a nested jar, by the file's name. Not what only sounds like it.
    for (const char* id : { "controlify", "Controllable", "midnightcontrols", "legacy", "joypadmod", "xiancontrollersupport" }) is(id, ModScan::readsController(mod("fabric", id, "1")));
    for (const char* id : { "controlling", "soundcontroller", "create_tweaked_controllers", "legacyfabricapi", "sodium", "gamepadhotbar", "timecontroller" }) is(id, !ModScan::readsController(mod("fabric", id, "1")));
    auto named = mod("forge", "ctl", "1"); named.file = "MidnightControls-1.10.0+1.21.jar"; is("by its file", ModScan::readsController(named));
    std::puts(bad ? "FAILED" : "ok");
    {   // RemoteJar: a table of contents cut off anywhere, or nonsense, finds nothing and reads nowhere else.
        QByteArray name("fabric.mod.json"), data("{\"id\":\"a\"}"), zip(30, '\0');
        const auto put = [](QByteArray& to, qsizetype at, quint32 value, int bytes) { for (int b = 0; b < bytes; ++b) to[at + b] = char(value >> (8 * b)); };
        put(zip, 0, 0x04034b50, 4); put(zip, 26, quint32(name.size()), 2); zip += name + data;
        const quint32 start = quint32(zip.size()); QByteArray record(46, '\0');
        put(record, 0, 0x02014b50, 4); put(record, 20, quint32(data.size()), 4); put(record, 28, quint32(name.size()), 2); record += name;
        QByteArray end(22, '\0'); put(end, 0, 0x06054b50, 4); put(end, 10, 1, 2); put(end, 12, quint32(record.size()), 4); put(end, 16, start, 4);
        const auto any = [](const QString& n) { return n == "fabric.mod.json"; };
        quint32 offset = 0, size = 0;
        Q_ASSERT_X(RemoteJar::table(record + end, &offset, &size) && offset == start && size == quint32(record.size()), "table", "");
        const auto found = RemoteJar::entries(record, any);
        if (found.size() != 1 || RemoteJar::pack(found, { zip }).isEmpty() || RemoteJar::pack(found, { zip }) != zip + record + end.replace(8, 2, QByteArray("\1\0", 2))) { puts("RemoteJar: whole"); return 1; }
        for (qsizetype n = 0; n < record.size(); ++n) if (!RemoteJar::entries(record.left(n), any).isEmpty()) { puts("RemoteJar: cut table"); return 1; }
        for (qsizetype n = 0; n < zip.size(); ++n) if (!RemoteJar::pack(found, { zip.left(n) }).isEmpty()) { puts("RemoteJar: cut file"); return 1; }
        if (RemoteJar::table(QByteArray(4000, 'x'), &offset, &size) || RemoteJar::table(QByteArray("PK\x05\x06", 4), &offset, &size)) { puts("RemoteJar: nonsense"); return 1; }
    }
    return bad;
}
