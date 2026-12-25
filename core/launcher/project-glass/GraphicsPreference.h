// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QString>
#include <QStringList>

// Settings › Launch › Use discrete graphics, on Windows: the launcher and the game's Java get the
// entry that Windows' own page has (Settings › System › Display › Graphics, "High performance").
//
// The launcher could also ask Qt for the other card, but on a laptop the screen then belongs to
// a card that is not used, and HDR is not found. With Windows' entry the screen goes along.
//
// Windows keeps other things in the same entry (AutoHDREnable, ...), and the user may have
// chosen a card there: only GpuPreference is touched, and what it was is put back.
//
// GUI thread only.
namespace GraphicsPreference {

// The value of GpuPreference in an entry like "AutoHDREnable=2097;GpuPreference=2;"; empty if there is none.
inline QString in(const QString& entry)
{
    for (const auto& part : entry.split(QLatin1Char(';'), Qt::SkipEmptyParts))
        if (part.trimmed().startsWith(QLatin1String("GpuPreference="), Qt::CaseInsensitive))
            return part.trimmed().mid(14);
    return {};
}

// The entry with another value, or without it; the rest stays as it is.
inline QString with(const QString& entry, const QString& value)
{
    QString result;
    for (const auto& part : entry.split(QLatin1Char(';'), Qt::SkipEmptyParts))
        if (!part.trimmed().startsWith(QLatin1String("GpuPreference="), Qt::CaseInsensitive))
            result += part + QLatin1Char(';');
    return value.isEmpty() ? result : result + QStringLiteral("GpuPreference=%1;").arg(value);
}

// At the start: writes what is missing, as after the launcher's folder was moved. That counts from
// the next start on, because the driver is already being opened by then (StartupWarmup.h).
void begin(bool discrete);
// Whether this run was started with the setting on and in effect.
bool atStart();
// The setting was changed. Off puts back every program that was changed, the launcher too.
void changed(bool discrete);
// One program that is about to be started.
void apply(const QString& program, bool discrete);

}  // namespace GraphicsPreference
