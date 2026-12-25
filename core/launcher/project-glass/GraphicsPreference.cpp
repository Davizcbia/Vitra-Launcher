// SPDX-License-Identifier: GPL-3.0-only
#include "GraphicsPreference.h"
#include "SettingsStore.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

namespace GraphicsPreference {

static bool startedWith = false;

#ifdef Q_OS_WIN
namespace {
constexpr auto Key = L"Software\\Microsoft\\DirectX\\UserGpuPreferences";
const auto HighPerformance = QStringLiteral("2");
// program -> its GpuPreference before we changed it, empty if it had none
const auto Changed = QStringLiteral("GraphicsPreference/changed");

const wchar_t* wide(const QString& text) { return reinterpret_cast<const wchar_t*>(text.utf16()); }

QString entryOf(const QString& program)
{
    DWORD bytes = 0;
    if (RegGetValueW(HKEY_CURRENT_USER, Key, wide(program), RRF_RT_REG_SZ, nullptr, nullptr, &bytes) != ERROR_SUCCESS)
        return {};
    QString text(bytes / sizeof(wchar_t), QChar(0));
    if (RegGetValueW(HKEY_CURRENT_USER, Key, wide(program), RRF_RT_REG_SZ, nullptr, text.data(), &bytes) != ERROR_SUCCESS)
        return {};
    return text.left(text.indexOf(QChar(0)));
}

bool setEntry(const QString& program, const QString& entry)
{
    const LSTATUS result = entry.isEmpty() ? RegDeleteKeyValueW(HKEY_CURRENT_USER, Key, wide(program))
                                           : RegSetKeyValueW(HKEY_CURRENT_USER, Key, wide(program), REG_SZ, entry.utf16(),
                                                             DWORD((entry.size() + 1) * sizeof(wchar_t)));
    if (result != ERROR_SUCCESS)
        qWarning() << "Graphics preference: could not be saved for" << program << "error" << result;
    return result == ERROR_SUCCESS;
}

void putBack(const QString& program, const QString& before)
{
    const auto entry = entryOf(program);
    if (in(entry) == HighPerformance)  // otherwise it was changed in Windows since, and that counts
        setEntry(program, with(entry, before));
}
}  // namespace

void apply(const QString& path, bool discrete)
{
    if (path.isEmpty())
        return;
    const auto program = QDir::toNativeSeparators(path);
    auto changed = SettingsStore::value(Changed).toMap();
    if (discrete) {
        const auto entry = entryOf(program);
        if (in(entry) == HighPerformance || !setEntry(program, with(entry, HighPerformance)))
            return;
        changed[program] = in(entry);
        qInfo() << "Graphics preference: discrete graphics for" << program;
    } else {
        if (!changed.contains(program))
            return;
        putBack(program, changed.take(program).toString());
    }
    SettingsStore::instance().write(Changed, changed);
}

void changed(bool discrete)
{
    if (discrete)
        return apply(QCoreApplication::applicationFilePath(), true);
    const auto changed = SettingsStore::value(Changed).toMap();
    for (auto it = changed.begin(); it != changed.end(); ++it)
        putBack(it.key(), it.value().toString());
    if (!changed.isEmpty())
        SettingsStore::instance().write(Changed, QVariantMap());
}

void begin(bool discrete)
{
    const auto program = QDir::toNativeSeparators(QCoreApplication::applicationFilePath());
    startedWith = in(entryOf(program)) == HighPerformance && (discrete || SettingsStore::value(Changed).toMap().contains(program));
    apply(program, discrete);
}
#else
void apply(const QString&, bool) {}
void changed(bool) {}
void begin(bool) {}
#endif


bool atStart()
{
    return startedWith;
}

}  // namespace GraphicsPreference
