// SPDX-License-Identifier: GPL-3.0-only
// Standalone Qt Core test of the crash report reader, on the text NeoForge writes.
#include "../LaunchDiagnosis.h"
#include <QCoreApplication>
#include <QTemporaryDir>
#include <QThread>
#include <cstdlib>
#include <iostream>
static void check(bool condition,const char *label) {
    if(condition)return;
    std::cerr<<"FAILED: "<<label<<"\n";std::exit(1);
}
static void write(const QString &path,const QByteArray &bytes) {
    QDir().mkpath(QFileInfo(path).absolutePath());QFile file(path);
    check(file.open(QIODevice::WriteOnly) && file.write(bytes)==bytes.size(),"write fixture");
}
int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    using namespace LaunchDiagnosis;
    const QString race=QStringLiteral("Caused by: java.lang.NullPointerException: Cannot invoke \"java.lang.Boolean.booleanValue()\"\n"
        "\tat MC-BOOTSTRAP/fml_loader@4.0.44/net.neoforged.fml.loading.FMLConfig.getBoolConfigValue(FMLConfig.java:215)\n"
        "\tat MC-BOOTSTRAP/fml_earlydisplay@4.0.44/net.neoforged.fml.earlydisplay.DisplayWindow.initRender(DisplayWindow.java:238)\n");
    check(analyze(race,{}).kind==Kind::EarlyWindowRace,"early window race");

    const QString conflict=QStringLiteral("Description: Mod loading failures have occurred\n\n"
        "-- MOD citresewn --\nDetails:\n\tMod File: citresewn.jar\n\tFailure message: Mod citresewn is incompatible with connector any\r\n"
        "\tMod Version: 0\n-- MOD other --\n\tFailure message: Mod citresewn is incompatible with connector any\n");
    const auto mods=analyze(conflict,{});
    check(mods.kind==Kind::IncompatibleMods,"incompatible mods");
    check(mods.issues==QStringList{"Mod citresewn is incompatible with connector any"},"issues are collected once");
    check(mods.conflictingMod=="citresewn","conflicting mod id");

    const auto missing=analyze(QStringLiteral("\tFailure message: Mod create requires flywheel 1.0 or above\n"),{});
    check(missing.kind==Kind::ModLoading && missing.conflictingMod.isEmpty(),"other failures name no mod to disable");

    const QString forge=QStringLiteral("Missing or unsupported mandatory dependencies:\n\tMod ID: 'create', Requested by: 'addon', Expected range: '[6.0,)', Actual version: '%1'\n");
    const auto absent=analyze({},forge.arg("[MISSING]"));
    check(absent.kind==Kind::MissingMods && absent.missing.size()==1 && absent.missing.first().id=="create","a required mod is not there");
    const auto older=analyze({},forge.arg("0.5.1"));
    check(older.kind==Kind::ModLoading && older.missing.isEmpty() && older.issues.size()==1 && older.issues.first().contains("0.5.1"),"a mod in the wrong version is not missing");
    check(analyze({},QStringLiteral("Mod ID: 'create', Requested by: 'addon'")).kind==Kind::MissingMods,"older Forge names no versions");

    check(analyze({},QStringLiteral("java.lang.OutOfMemoryError: Java heap space")).kind==Kind::OutOfMemory,"out of memory in the log");
    check(analyze(QStringLiteral("java.lang.IllegalStateException: boom"),{}).kind==Kind::Unknown,"unknown crash");

    // ---- Which mod it was ----
    using ModBlame::Suspect;
    const auto jar=[](const char *file,const char *id,const char *name,const QStringList &needs={}){
        ModScan::JarInfo info;info.file=file;info.id=id;info.name=name;info.ids={id};info.loaders={"fabric"};info.depends["fabric"]=needs;return info;
    };
    const QList<ModScan::JarInfo> jars{jar("create-6.jar","create","Create",{"architectury"}),jar("sodium.jar","sodium","Sodium",{"architectury"}),jar("arch.jar","architectury","Architectury"),jar("third.jar","third","Third",{"architectury"})};
    const QHash<QString,QString> code{{"com.simibubi.create.Belt","create-6.jar"},{"me.jellysquid.mods.sodium.Draw","sodium.jar"},{"dev.architectury.event.Events","arch.jar"}};
    const auto blame=[&](const Result &r){return ModBlame::suspects(r.named,r.trace,r.thing.section(':',0,0),jars,[&code](const QStringList &names){QHash<QString,QString> found;for(const auto &n:names)if(code.contains(n))found[n]=code[n];return found;});};
    const auto files=[](const QList<Suspect> &list){QStringList out;for(const auto &s:list)out<<s.file;return out;};
    const QString fabric=QStringLiteral("---- Minecraft Crash Report ----\nDescription: Ticking block entity\n\njava.lang.RuntimeException: outer\n"
        "\tat knot//me.jellysquid.mods.sodium.Draw.call(Draw.java:9)\n\tat java.base/java.lang.Thread.run(Thread.java:1)\n"
        "Caused by: java.lang.NoSuchMethodError: 'void a.b()'\n\tat net.minecraft.class_310.method_1(class_310.java:1)\n\tat dev.architectury.event.Events.fire(Events.java:3)\n"
        "\tat knot//com.simibubi.create.Belt$Part.lambda$tick$0(Belt.java:12) ~[create-6.jar:?]\n\t... 23 more\n\n"
        "A detailed walkthrough of the error, its code path and all known details is as follows:\n\tat me.other.Thing.x(Thing.java:1)\n"
        "-- Block entity being ticked --\nDetails:\n\tName: create:belt // com.simibubi.create.Belt\n");
    const auto ticking=analyze(fabric,{});
    check(files(blame(ticking))==QStringList{"create-6.jar","sodium.jar","arch.jar"},"the cause first, a library that many need last");
    check(ticking.otherVersion && ticking.thing=="create:belt","a call into another version, while handling a block");
    check(analyze(QStringLiteral("Description: x\n\tat a.b.C.d(C.java:1)\n-- Entity --\n\tEntity Type: minecraft:pig (x)\n"),{}).thing.isEmpty(),"the game's own things are nobody's");
    const auto neo=analyze(QStringLiteral("Description: Rendering\njava.lang.NullPointerException: x\n\tat TRANSFORMER/minecraft@1.21.1/net.minecraft.client.Minecraft.handler$zza000$sodium$run(Minecraft.java:5)\n"
        "\tat TRANSFORMER/create@6.0.4/com.unknown.Name$$Lambda/0x0000012.run(Unknown Source)\n\tat MC-BOOTSTRAP/fml_loader@4/net.neoforged.fml.X.y(X.java:1)\n"),{});
    check(files(blame(neo))==QStringList{"sodium.jar","create-6.jar"},"the names in the lines themselves");
    check(blame(neo).first().why==Suspect::Code,"known from its code");
    const auto start=analyze({},QStringLiteral("[main/ERROR]: Failed to start Minecraft\njava.lang.RuntimeException: Could not execute entrypoint stage 'client' due to errors, provided by 'sodium' at 'x.Y'!\n\tat net.fabricmc.loader.X.y(X.java:1)\nCaused by: java.lang.NullPointerException\n\tat com.simibubi.create.Belt.init(Belt.java:1)\n"));
    check(files(blame(start))==QStringList{"sodium.jar","create-6.jar"} && blame(start).first().why==Suspect::Named,"what the loader names comes first");
    check(blame(analyze({},QStringLiteral("[Worker/ERROR]: Could not load\njava.io.IOException: x\n\tat com.simibubi.create.Belt.init(Belt.java:1)\n"))).isEmpty(),"an error in the log that did not end the game");
    check(blame(analyze({},QStringLiteral("Exception in thread \"main\" java.lang.Error\n\tat com.simibubi.create.Belt.init(Belt.java:1)\n")+QString("later\n").repeated(500))).isEmpty(),"nor one long before it");
    const auto native=analyze({},{},QStringLiteral("# Problematic frame:\n# C  [lwjgl.dll+0x12]\nJava frames: (J=compiled Java code, j=interpreted, Vv=VM code)\nj  org.lwjgl.X.y(J)V+0\nJ 123 c2 me.jellysquid.mods.sodium.Draw.call(I)V (12 bytes) @ 0x1\n"));
    check(native.kind==Kind::Unknown && files(blame(native))==QStringList{"sodium.jar"},"Java's own crash file");
    const auto overlay=analyze({},{},QStringLiteral("# Problematic frame:\n# C  [RTSSHooks64.dll+0x12]\n"));
    check(overlay.kind==Kind::OtherProgram && overlay.program=="RivaTuner Statistics Server","a program that draws over games");
    check(analyze({},{},QStringLiteral("# Problematic frame:\n# C  [discord-rpc.dll+0x12]\n")).kind!=Kind::OtherProgram,"a mod's own library is not the Discord program");
    check(analyze(QStringLiteral("java.io.IOException: There is not enough space on the disk"),{}).kind==Kind::DiskFull,"no room on the disk");
    check(ModBlame::frames(QStringLiteral("\tat a.b.<init>(X.java)\n\tat garbage\n\tat\nat (((\n\tat /@/.()\n")).size()<3,"nonsense does no harm");

    QTemporaryDir game;check(game.isValid(),"temporary folder");
    const QString report=QDir(game.path()).filePath("crash-reports/crash-1.txt");
    write(report,conflict.toUtf8());
    QThread::msleep(20);
    check(diagnose(game.path(),QDateTime::currentDateTime().addSecs(60)).kind==Kind::Unknown,"a report from before the launch is ignored");
    const auto fresh=diagnose(game.path(),QDateTime::currentDateTime().addSecs(-60));
    check(fresh.kind==Kind::IncompatibleMods && QFileInfo(fresh.reportPath)==QFileInfo(report),"a report from this launch is read");
    // Java's own crash file: what matters is at its start, and a large heap makes it long.
    QTemporaryDir native2;const QString hs=QDir(native2.path()).filePath("hs_err_pid1.log");
    write(hs,QByteArray("# Problematic frame:\n# C  [RTSSHooks64.dll+0x12]\n")+QByteArray("|   1|0x0000000600000000| region\n").repeated(20000));
    check(diagnose(native2.path(),QDateTime::currentDateTime().addSecs(-60)).kind==Kind::OtherProgram,"a long crash file of Java");
    std::cout<<"LaunchDiagnosisTest passed\n";
    return 0;
}
