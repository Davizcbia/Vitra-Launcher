// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// Windows: Settings > Appearance > "Apple-style font (Inter + MiSans)".
// Apple licenses SF Pro and PingFang for its own platforms only, so Windows gets
// the closest faces that may be shipped: Inter for Latin, MiSans for Chinese.
// The files are beside the program in fonts/: downloaded when the switch is
// turned on (InterfaceFontInstall.h), or copied there by CMakeLists.txt in a
// build folder. They are read only when the switch is on. Nothing is installed
// in Windows.
//
// Weights: MiSans numbers its own scale (Regular 330, Bold 630; Demibold is 450).
// Ship exactly Regular and Bold: with Demibold there too, Qt would take it for
// normal text (450 is nearer to 400 than 330 is). The .ttf files, not the .otf ones:
// at 10..14 px Windows draws the latter visibly bolder than the Latin beside them.
#include <QCoreApplication>
#include <QDebug>
#include <QFile>
#include <QFontDatabase>
#include "SettingsStore.h"
#include <QStringList>

namespace InterfaceFont {
inline QString latinFamily() { return QStringLiteral("Inter"); }

inline QString path(const QString& file)
{
    return QCoreApplication::applicationDirPath() + QStringLiteral("/fonts/") + file;
}

inline QStringList files()
{
    return { QStringLiteral("Inter-Regular.ttf"), QStringLiteral("Inter-Medium.ttf"), QStringLiteral("Inter-SemiBold.ttf"),
             QStringLiteral("Inter-Bold.ttf"),    QStringLiteral("Inter-Black.ttf"),  QStringLiteral("MiSans-Regular.ttf"),
             QStringLiteral("MiSans-Bold.ttf") };
}

// MiSans's license has to stay with the font.
inline QStringList licenses() { return { QStringLiteral("Inter-LICENSE.txt"), QStringLiteral("MiSans-LICENSE.pdf") }; }

// The files are there.
inline bool available()
{
    return QFile::exists(path(QStringLiteral("Inter-Regular.ttf"))) && QFile::exists(path(QStringLiteral("MiSans-Regular.ttf")));
}

// Whether this run uses the font. The first call loads it: on the main thread,
// before the font warm-up (StartupWarmup.h), because adding a font clears what
// the warm-up has collected.
inline bool inUse()
{
    static const bool loaded = [] {
        if (!SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/useSystemFont"), false).toBool() || !available())
            return false;
        bool regular = false;
        for (const QString& file : files()) {
            const bool added = QFontDatabase::addApplicationFont(path(file)) >= 0;
            if (!added)
                qWarning() << "Interface font: could not load" << file;
            else if (file == QLatin1String("Inter-Regular.ttf"))
                regular = true;
        }
        return regular;
    }();
    return loaded;
}

// The interface's faces in order: Latin first, then one Chinese face for every Han character.
inline QStringList families(const QString& systemFamily)
{
    QStringList list;
    if (inUse())
        list << latinFamily() << QStringLiteral("MiSans");
    else
        list << systemFamily;
    return list << QStringLiteral("Microsoft YaHei UI") << QStringLiteral("Microsoft YaHei");
}
}  // namespace InterfaceFont
