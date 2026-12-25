// SPDX-License-Identifier: GPL-3.0-only
#include "PersistentSettings.h"
#include <QDebug>
#include <QJSValue>
#include <QMetaMethod>
#include <QMetaProperty>
#include "SettingsStore.h"

void PersistentSettings::componentComplete()
{
    auto& settings = SettingsStore::instance();
    const auto* mo = metaObject();
    const auto slot = mo->method(mo->indexOfSlot("changed()"));
    for (int i = staticMetaObject.propertyCount(); i < mo->propertyCount(); ++i) {
        const auto property = mo->property(i);
        const auto path = m_category + QLatin1Char('/') + QLatin1String(property.name());
        if (settings.contains(path)) {
            auto value = settings.read(path);
            const auto previous = property.read(this);
            // A value of another kind (a damaged or hand-edited file) leaves the default.
            if (value.isValid() && (!previous.isValid() || previous.metaType() == QMetaType::fromType<QJSValue>() || value.canConvert(previous.metaType()))
                && !property.write(this, value))
                qWarning() << "Settings: ignored" << path;
        }
        m_seen.insert(i, SettingsStore::toJson(property.read(this)));
        if (property.hasNotifySignal())
            connect(this, property.notifySignal(), this, slot);
    }
    m_delay.setSingleShot(true);
    m_delay.setInterval(100);
    connect(&m_delay, &QTimer::timeout, this, &PersistentSettings::store);
    connect(&settings, &SettingsStore::aboutToFlush, this, &PersistentSettings::store);
    m_ready = true;
}

// Called a lot (a window being resized, a slider being dragged), so it only sets the timer.
void PersistentSettings::changed()
{
    if (m_ready && !m_delay.isActive())
        m_delay.start();
}

void PersistentSettings::store()
{
    m_delay.stop();
    auto& settings = SettingsStore::instance();
    const auto* mo = metaObject();
    for (int i = staticMetaObject.propertyCount(); i < mo->propertyCount(); ++i) {
        const auto property = mo->property(i);
        const auto value = property.read(this);
        if (!value.isValid())
            continue;  // Its object is gone.
        // Only what this launcher has changed: another one may have written the rest since. It
        // also leaves values nobody has touched to the defaults of a later version.
        const auto json = SettingsStore::toJson(value);
        if (m_seen.value(i) == json)
            continue;
        m_seen.insert(i, json);
        settings.write(m_category + QLatin1Char('/') + QLatin1String(property.name()), value);
    }
}
