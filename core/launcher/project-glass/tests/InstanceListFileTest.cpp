// SPDX-License-Identifier: GPL-3.0-only
#include "../InstanceListFile.h"
#include <QCoreApplication>
#include <QDir>
#include <QTemporaryDir>
#include <cstdlib>
#include <iostream>
static void check(bool value, const char* message)
{
    if (!value) { std::cerr << "FAILED: " << message << '\n'; std::exit(1); }
}
int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir temp;
    const auto at = [&temp](const char* name) { return QUrl::fromLocalFile(QDir(temp.path()).filePath(QString::fromUtf8(name))); };
    const auto put = [](const QUrl& url, const QByteArray& text) { QFile file(url.toLocalFile()); check(file.open(QIODevice::WriteOnly) && file.write(text) == text.size(), "write"); };
    QString problem;
    const QUrl list = at("朋友 100%.vitra-instance.json");
    check(InstanceListFile::write(list, { { "format", 2 }, { "name", "A" } }, { "about it" }), "write a list");
    check(InstanceListFile::is(list), "a list is one");
    check(InstanceListFile::read(list, problem).value("name").toString() == "A" && problem.isEmpty(), "read back");
    QFile file(list.toLocalFile());
    check(file.open(QIODevice::ReadOnly) && file.readAll().trimmed().startsWith("{\n    \"about\""), "the part for people comes first");
    file.close();
    // As chat programs leave them.
    for (const char* name : { "list(1).json", "list.txt", "list" }) check(QFile::copy(list.toLocalFile(), at(name).toLocalFile()) && InstanceListFile::is(at(name)), name);
    put(at("cut.vitra-instance.json"), "{\"vitraInstanceList\": 1, \"fi");
    check(InstanceListFile::is(at("cut.vitra-instance.json")), "a damaged list is still opened as one");
    check(InstanceListFile::read(at("cut.vitra-instance.json"), problem).isEmpty() && !problem.isEmpty(), "and what is wrong is told");
    put(at("new.vitra-instance.json"), "{\"vitraInstanceList\": 2}");
    check(InstanceListFile::read(at("new.vitra-instance.json"), problem).isEmpty() && problem.contains("newer"), "a newer list");
    put(at("theme.json"), "{\"name\": \"theme\"}");
    put(at("pack.zip"), "{\"vitraInstanceList\": 1}");
    check(!InstanceListFile::is(at("theme.json")) && !InstanceListFile::is(at("pack.zip")) && !InstanceListFile::is(at("none.vitra-instance.json")), "what is no list");
    check(!InstanceListFile::is(QUrl("https://example.invalid/a.vitra-instance.json")), "not from the web");
    check(!InstanceListFile::write(QUrl("https://example.invalid/a.json"), {}, {}), "not to the web");
    for (const char* good : { "https://www.curseforge.com/projects/1", "https://www.curseforge.com/minecraft/mc-mods/x" }) check(!InstanceListFile::page(good).isEmpty(), good);
    for (const char* bad : { "http://www.curseforge.com/projects/1", "https://www.curseforge.com.evil.invalid/projects/1", "https://a@www.curseforge.com/projects/1", "https://www.curseforge.com:8/projects/1",
                             "https://www.curseforge.com/linkout?remoteUrl=x", "file:///C:/Windows/notepad.exe", "", "javascript:alert(1)" }) check(InstanceListFile::page(bad).isEmpty(), bad);
    std::cout << "InstanceListFileTest passed\n";
}
