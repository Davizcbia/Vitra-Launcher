// SPDX-License-Identifier: GPL-3.0-only
#include "Taskbar.h"
#include "InputMode.h"
#include "LateAnswer.h"
#include "PgTranslate.h"
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QWindow>
#include <algorithm>
#ifdef Q_OS_WIN
#include <windows.h>
#include <propsys.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>
using Microsoft::WRL::ComPtr;
#endif

namespace {
constexpr int MostPins = 6, MostPlayed = 5;

// As one argument of a Windows command line.
QString quoted(QString text)
{
    text.remove(QLatin1Char('"'));
    if (text.endsWith(QLatin1Char('\\')))
        text.append(QLatin1Char('\\'));
    return QLatin1Char('"') + text + QLatin1Char('"');
}

#ifdef Q_OS_WIN
const wchar_t *wide(const QString &text) { return reinterpret_cast<const wchar_t *>(text.utf16()); }

ComPtr<IShellLinkW> linkFor(const QString &program, const QVariantMap &entry)
{
    ComPtr<IShellLinkW> link;
    ComPtr<IPropertyStore> store;
    if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link))) || FAILED(link.As(&store)))
        return {};
    link->SetPath(wide(program));
    link->SetIconLocation(wide(program), 0);
    const QString arguments = entry.value("arguments").toString(), note = entry.value("note").toString(), title = entry.value("title").toString();
    link->SetArguments(wide(arguments));
    link->SetDescription(wide(note));
    static const PROPERTYKEY titleKey{{0xF29F85E0, 0x4FF9, 0x1068, {0xAB, 0x91, 0x08, 0x00, 0x2B, 0x27, 0xB3, 0xD9}}, 2};
    PROPVARIANT value{};
    value.vt = VT_LPWSTR;
    value.pwszVal = const_cast<wchar_t *>(wide(title));  // SetValue copies it.
    if (FAILED(store->SetValue(titleKey, value)) || FAILED(store->Commit()))
        return {};
    return link;
}

ComPtr<IShellLinkW> separator()
{
    ComPtr<IShellLinkW> link;
    ComPtr<IPropertyStore> store;
    static const PROPERTYKEY separatorKey{{0x9F4C2855, 0x9F79, 0x4B39, {0xA8, 0xD0, 0xE1, 0xD4, 0x2D, 0xE1, 0xD5, 0xF3}}, 6};
    PROPVARIANT yes{};
    yes.vt = VT_BOOL;
    yes.boolVal = VARIANT_TRUE;
    if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link))) || FAILED(link.As(&store)) || FAILED(store->SetValue(separatorKey, yes)) || FAILED(store->Commit()))
        return {};
    return link;
}

void writeMenu(const QString &program, const QVariantList &entries)
{
    const bool started = SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED));
    {
        ComPtr<ICustomDestinationList> list;
        if (FAILED(CoCreateInstance(CLSID_DestinationList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list)))) {
            qWarning() << "Taskbar: no menu can be made";
        } else if (entries.isEmpty()) {
            list->DeleteList(nullptr);
        } else {
            UINT room = 0;
            ComPtr<IObjectArray> removed;
            HRESULT result = list->BeginList(&room, IID_PPV_ARGS(&removed));
            // What the user took off the menu must not come back at once: Windows refuses the group.
            QStringList unwanted;
            UINT count = 0;
            if (SUCCEEDED(result) && SUCCEEDED(removed->GetCount(&count)))
                for (UINT i = 0; i < count; ++i) {
                    ComPtr<IShellLinkW> link;
                    wchar_t arguments[2048];
                    if (SUCCEEDED(removed->GetAt(i, IID_PPV_ARGS(&link))) && SUCCEEDED(link->GetArguments(arguments, 2048)))
                        unwanted << QString::fromWCharArray(arguments);
                }
            QStringList groups;
            for (const QVariant &entry : entries)
                if (const QString group = entry.toMap().value("group").toString(); !groups.contains(group))
                    groups << group;
            // The groups are "recent items" to Windows: with those switched off in its settings it
            // refuses them. The launcher has a switch of its own for this menu, so then they are
            // listed as its tasks, with a line between them.
            bool refused = false;
            for (const QString &group : std::as_const(groups)) {
                ComPtr<IObjectCollection> links;
                if (FAILED(result) || FAILED(CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&links))))
                    break;
                UINT added = 0;
                for (const QVariant &value : entries) {
                    const QVariantMap entry = value.toMap();
                    if (entry.value("group").toString() != group || unwanted.contains(entry.value("arguments").toString()))
                        continue;
                    if (const auto link = linkFor(program, entry); link && SUCCEEDED(links->AddObject(link.Get())))
                        ++added;
                }
                if (added && FAILED(list->AppendCategory(wide(group), links.Get()))) {
                    refused = true;
                    break;
                }
            }
            ComPtr<IObjectCollection> tasks;
            if (refused && SUCCEEDED(CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&tasks)))) {
                QString before;
                for (const QVariant &value : entries) {
                    const QVariantMap entry = value.toMap();
                    if (const QString group = entry.value("group").toString(); group != before) {
                        if (const auto line = before.isEmpty() ? ComPtr<IShellLinkW>() : separator())
                            tasks->AddObject(line.Get());
                        before = group;
                    }
                    if (const auto link = linkFor(program, entry))
                        tasks->AddObject(link.Get());
                }
                result = list->AddUserTasks(tasks.Get());
            }
            if (SUCCEEDED(result))
                result = list->CommitList();
            if (FAILED(result))
                qWarning("Taskbar: the menu was not made (0x%08lx)", static_cast<unsigned long>(result));
        }
    }
    if (started)
        CoUninitialize();
}
#endif
}

Taskbar::Taskbar(std::function<QList<Played>()> played, const QStringList &ownArguments, QObject *parent) : QObject(parent), m_played(std::move(played))
{
    for (const QString &argument : ownArguments)
        if (argument == QLatin1String("-d") || argument.startsWith(QLatin1String("--dir")))
            m_folder = QStringLiteral("--dir=") + quoted(QDir::toNativeSeparators(QDir::currentPath())) + QLatin1Char(' ');
    m_soon.setSingleShot(true);
    m_soon.setInterval(1500);
    connect(&m_soon, &QTimer::timeout, this, &Taskbar::make);
}

void Taskbar::setListed(bool listed)
{
    if (listed == m_listed)
        return;
    m_listed = listed;
    emit changed();
    refresh();
}

void Taskbar::setPins(const QVariantList &pins)
{
    if (pins == m_pins)
        return;
    m_pins = pins;
    emit changed();
    refresh();
}

void Taskbar::make()
{
    QVariantList entries;
    if (m_listed) {
        const auto instance = [this](const QString &id) { return m_folder + QStringLiteral("--launch=") + quoted(id); };
        QList<Played> played = m_played();
        for (const QVariant &value : std::as_const(m_pins)) {
            const QVariantMap pin = value.toMap();
            const QString id = pin.value("key").toString().section(QLatin1Char(':'), 1), kind = pin.value("kind").toString(), place = pin.value("place").toString();
            const auto owner = std::find_if(played.cbegin(), played.cend(), [&id](const Played &one) { return one.id == id; });
            if (owner == played.cend() || place.isEmpty() || entries.size() >= MostPins)
                continue;
            const QString into = kind == QLatin1String("world") ? QStringLiteral(" --world=") + quoted(place)
                                                                : QStringLiteral(" --server=") + quoted(kind == QLatin1String("friend") ? place + QStringLiteral(".essential-sps") : place);
            entries.append(QVariantMap{{"group", pgTr("Pinned")}, {"title", pin.value("label")}, {"note", owner->name}, {"arguments", instance(id) + into}});
        }
        std::stable_sort(played.begin(), played.end(), [](const Played &a, const Played &b) { return a.last > b.last; });
        for (const Played &one : played.mid(0, MostPlayed))
            if (one.last > 0)
                entries.append(QVariantMap{{"group", pgTr("Recently played")}, {"title", one.name}, {"note", QString()}, {"arguments", instance(one.id)}});
    }
    if (m_made && entries == m_entries)
        return;
    m_made = true;
    m_entries = entries;
    emit entriesChanged();
#ifdef Q_OS_WIN
    // Tests keep out of the user's taskbar unless they are about it.
    if (InputMode::dry() && !qEnvironmentVariableIsSet("VITRA_TASKBAR"))
        return;
    static QThreadPool *const pool = newLatePool();  // Explorer can take its time.
    pool->start([entries, program = QDir::toNativeSeparators(QCoreApplication::applicationFilePath())] { writeMenu(program, entries); });
#endif
}

void Taskbar::setProgress(QWindow *window, qreal value)
{
#ifdef Q_OS_WIN
    if (!window || !window->handle())
        return;
    // Never released: at the end of the program COM has gone before it.
    static ITaskbarList3 *const bar = [] {
        ComPtr<ITaskbarList3> made;
        if (FAILED(CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&made))) || FAILED(made->HrInit()))
            made.Reset();
        return made.Detach();
    }();
    if (!bar)
        return;
    const HWND handle = reinterpret_cast<HWND>(window->winId());
    if (value > 0) {
        bar->SetProgressState(handle, TBPF_NORMAL);
        bar->SetProgressValue(handle, ULONGLONG(std::clamp(value, 0.0, 1.0) * 1000), 1000);
    } else {
        bar->SetProgressState(handle, value < 0 ? TBPF_NOPROGRESS : TBPF_INDETERMINATE);
    }
#else
    Q_UNUSED(window)
    Q_UNUSED(value)
#endif
}
