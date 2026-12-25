// SPDX-License-Identifier: GPL-3.0-only
#define FOREIGN_SCAN_ONLY
#include "../ForeignInstances.h"
#include <QCoreApplication>
#include <QTemporaryDir>
#include <cstdlib>
#include <iostream>
static void check(bool value, const char* label)
{
    if (!value) { std::cerr << "FAILED: " << label << '\n'; std::exit(1); }
}
static void write(const QString& path, const QByteArray& bytes)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    check(file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size(), "write fixture");
}
int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir temporary;
    check(temporary.isValid(), "temporary folder");
    const QString instances = temporary.path() + "/instances";
    const QByteArray pack = R"({"components":[{"uid":"net.minecraft","version":"1.20.1"},{"uid":"net.neoforged","version":"47.1.3"}]})";
    for (const char* name : { "new", "old" }) write(instances + '/' + name + "/mmc-pack.json", pack);
    write(instances + "/new/instance.cfg", "[General]\nConfigVersion=1.3\nname=\"Create, Above\"\n");
    write(instances + "/old/instance.cfg", "InstanceType=OneSix\nname=Plain, Old\n");
    write(instances + "/new/.minecraft/mods/a.jar", "x");
    write(instances + "/new/.minecraft/saves/World/level.dat", "x");
    write(instances + "/new/.minecraft/saves/World/session.lock", "x");

    const auto found = ForeignInstances::scanFolder(instances, QStringList{});
    check(found.size() == 2, "both instances are found");
    const auto item = found.first().toMap();
    check(item.value("name") == "Create, Above" && found.last().toMap().value("name") == "Plain, Old", "names with a comma, in both formats");
    check(item.value("loader") == "NeoForge" && item.value("game") == "1.20.1" && item.value("mods") == 1 && item.value("worlds") == 1, "content");
    check(ForeignInstances::scanFolder(instances, QStringList{ instances }).isEmpty(), "own instances are not offered");
    check(ForeignInstances::scanFolder(instances + "/new", QStringList{ instances + "/" }).isEmpty(), "nor one of them alone");

    const auto everything = [](const QString&) { return false; };
    ForeignInstances::Copy copy;
    const QString target = temporary.path() + "/copy";
    ForeignInstances::copyFolder(instances + "/new", target, everything, copy);
    check(copy.done && QFileInfo::exists(target + "/.minecraft/saves/World/level.dat"), "copied");
    check(!QFileInfo::exists(target + "/.minecraft/saves/World/session.lock"), "without a running game's lock");
    ForeignInstances::Copy stopped;
    stopped.stop = true;
    ForeignInstances::copyFolder(instances + "/new", target, everything, stopped);
    check(!stopped.done && !QFileInfo::exists(target), "nothing is left of a cancelled copy");
    std::cout << "ForeignInstancesTest passed\n";
}
