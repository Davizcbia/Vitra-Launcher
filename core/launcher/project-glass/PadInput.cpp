// SPDX-License-Identifier: GPL-3.0-only
#include "PadInput.h"
#include <QCoreApplication>
#include <QGuiApplication>
#include <QHash>
#include <QLoggingCategory>
#include <array>
#include <cmath>
#ifdef Q_OS_WIN
#include <windows.h>
#include <dbt.h>
#define SDL_MAIN_HANDLED
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>

namespace {
constexpr int PollTime = 8;                 // ms
constexpr qreal DeadZone = 0.22;
constexpr qreal StickOn = 0.55, StickOff = 0.38;   // apart, or a stick at the edge flickers
constexpr qreal TriggerOn = 0.5, TriggerOff = 0.3;

// Does Windows list a joystick or game controller at all?
bool padPresent()
{
    UINT count = 0;
    if (GetRawInputDeviceList(nullptr, &count, sizeof(RAWINPUTDEVICELIST)) != 0 || !count)
        return false;
    QList<RAWINPUTDEVICELIST> list(count);
    count = GetRawInputDeviceList(list.data(), &count, sizeof(RAWINPUTDEVICELIST));
    if (count == UINT(-1))
        return false;
    for (UINT i = 0; i < count; ++i) {
        if (list[i].dwType != RIM_TYPEHID)
            continue;
        RID_DEVICE_INFO info{};
        info.cbSize = sizeof(info);
        UINT size = sizeof(info);
        if (GetRawInputDeviceInfoW(list[i].hDevice, RIDI_DEVICEINFO, &info, &size) == UINT(-1))
            continue;
        if (info.hid.usUsagePage == 1 && (info.hid.usUsage == 4 || info.hid.usUsage == 5))
            return true;
    }
    return false;
}
}

// Lives on the thread, which alone speaks to SDL.
class PadReader final : public QObject {
    Q_OBJECT
public:
    void start()
    {
        SDL_SetMainReady();
        SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
        SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1"); // SDL has no window; PadInput knows when to read.
        SDL_SetHint(SDL_HINT_JOYSTICK_THREAD, "1");
        // A PS controller on Bluetooth would change over to reports that other programs do not
        // understand (DirectInput, so many games), and stay so until it is switched off.
        SDL_SetHint(SDL_HINT_JOYSTICK_ENHANCED_REPORTS, "0");
        // The lights stay as the system or a game has set them.
        SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_PS5_PLAYER_LED, "0");
        SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_SWITCH_PLAYER_LED, "0");
        if (!SDL_Init(SDL_INIT_GAMEPAD)) {
            qWarning("Controllers: SDL could not start: %s", SDL_GetError());
            return;
        }
        m_running = true;
        if (!m_virtualKind.isEmpty())
            makeVirtual();
        m_poll = new QTimer(this);
        m_poll->setTimerType(Qt::PreciseTimer);
        connect(m_poll, &QTimer::timeout, this, &PadReader::poll);
        m_poll->start(PollTime);
        poll();
    }
    void stop()
    {
        delete m_poll;
        m_poll = nullptr;
        for (SDL_Gamepad *pad : std::as_const(m_pads))
            SDL_CloseGamepad(pad);
        m_pads.clear();
        if (m_virtual)
            SDL_CloseJoystick(m_virtual);
        m_virtual = nullptr;
        if (m_running)
            SDL_Quit();
        m_running = false;
    }
    void setVirtual(const QString &kind)
    {
        m_virtualKind = kind;
        if (m_running)
            makeVirtual();
    }
    void virtualButton(int button, bool down)
    {
        if (m_virtual)
            SDL_SetJoystickVirtualButton(m_virtual, button, down);
    }
    void virtualAxis(int axis, qreal value)
    {
        if (m_virtual)
            SDL_SetJoystickVirtualAxis(m_virtual, axis, Sint16(value * (value < 0 ? 32768 : 32767)));
    }

signals:
    void buttonChanged(int button, bool down);
    void scrolled(QPointF speed);
    void padsChanged(const QStringList &names, const QString &kind, const QStringList &unknown);

private:
    static QString kindOf(SDL_Gamepad *pad)
    {
        switch (SDL_GetGamepadType(pad)) {
        case SDL_GAMEPAD_TYPE_PS3:
        case SDL_GAMEPAD_TYPE_PS4:
        case SDL_GAMEPAD_TYPE_PS5: return QStringLiteral("ps");
        case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO:
        case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_LEFT:
        case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_RIGHT:
        case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR: return QStringLiteral("switch");
        case SDL_GAMEPAD_TYPE_XBOX360:
        case SDL_GAMEPAD_TYPE_XBOXONE: return QStringLiteral("xbox");
        default: return QStringLiteral("other");
        }
    }
    void makeVirtual()
    {
        SDL_VirtualJoystickDesc desc;
        SDL_INIT_INTERFACE(&desc);
        desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
        desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
        desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
        const bool ps = m_virtualKind == QLatin1String("ps"), nintendo = m_virtualKind == QLatin1String("switch");
        desc.vendor_id = ps ? 0x054c : nintendo ? 0x057e : 0x045e;
        desc.product_id = ps ? 0x0ce6 : nintendo ? 0x2009 : 0x0b12;
        const QByteArray name = "Vitra test " + m_virtualKind.toUtf8();
        desc.name = name.constData();
        const SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
        m_virtual = id ? SDL_OpenJoystick(id) : nullptr;
        if (!m_virtual)
            qWarning("Controllers: no test controller: %s", SDL_GetError());
    }
    void list()
    {
        QStringList names, unknown;
        for (SDL_Gamepad *pad : std::as_const(m_pads))
            names << QString::fromUtf8(SDL_GetGamepadName(pad));
        int count = 0;
        if (SDL_JoystickID *ids = SDL_GetJoysticks(&count)) {
            for (int i = 0; i < count; ++i)
                if (!SDL_IsGamepad(ids[i]))
                    unknown << QString::fromUtf8(SDL_GetJoystickNameForID(ids[i]));
            SDL_free(ids);
        }
        if (m_kind.isEmpty() && !m_pads.isEmpty())
            m_kind = kindOf(*m_pads.begin());
        emit padsChanged(names, m_pads.isEmpty() ? QString() : m_kind, unknown);
    }
    void poll()
    {
        bool changed = false;
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_EVENT_GAMEPAD_ADDED && !m_pads.contains(event.gdevice.which)) {
                if (SDL_Gamepad *pad = SDL_OpenGamepad(event.gdevice.which))
                    m_pads.insert(event.gdevice.which, pad);
                changed = true;
            } else if (event.type == SDL_EVENT_GAMEPAD_REMOVED) {
                if (SDL_Gamepad *pad = m_pads.take(event.gdevice.which))
                    SDL_CloseGamepad(pad);
                m_kind.clear();
                changed = true;
            } else if (event.type == SDL_EVENT_JOYSTICK_ADDED || event.type == SDL_EVENT_JOYSTICK_REMOVED) {
                changed = true;
            }
        }
        if (changed)
            list();
        read();
    }
    static qreal axis(SDL_Gamepad *pad, SDL_GamepadAxis which) { return SDL_GetGamepadAxis(pad, which) / 32767.0; }
    void read()
    {
        static constexpr std::array<std::pair<SDL_GamepadButton, int>, 14> map{{
            {SDL_GAMEPAD_BUTTON_DPAD_UP, PadInput::Up}, {SDL_GAMEPAD_BUTTON_DPAD_DOWN, PadInput::Down},
            {SDL_GAMEPAD_BUTTON_DPAD_LEFT, PadInput::Left}, {SDL_GAMEPAD_BUTTON_DPAD_RIGHT, PadInput::Right},
            {SDL_GAMEPAD_BUTTON_SOUTH, PadInput::Accept}, {SDL_GAMEPAD_BUTTON_EAST, PadInput::Back},
            {SDL_GAMEPAD_BUTTON_WEST, PadInput::Secondary}, {SDL_GAMEPAD_BUTTON_NORTH, PadInput::Search},
            {SDL_GAMEPAD_BUTTON_START, PadInput::Menu}, {SDL_GAMEPAD_BUTTON_BACK, PadInput::View},
            {SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, PadInput::PreviousPage}, {SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, PadInput::NextPage},
            {SDL_GAMEPAD_BUTTON_LEFT_STICK, PadInput::LeftStick}, {SDL_GAMEPAD_BUTTON_RIGHT_STICK, PadInput::RightStick}}};
        // Several controllers together act as one.
        std::array<bool, PadInput::ButtonCount> now{};
        QPointF scroll;
        SDL_Gamepad *used = nullptr;
        bool stick = false;
        for (SDL_Gamepad *pad : std::as_const(m_pads)) {
            bool any = false;
            for (const auto &[button, action] : map)
                if (SDL_GetGamepadButton(pad, button))
                    now[action] = any = true;
            // The stick as a cross: the longer way wins.
            const qreal x = axis(pad, SDL_GAMEPAD_AXIS_LEFTX), y = axis(pad, SDL_GAMEPAD_AXIS_LEFTY);
            const auto over = [&](int action, qreal value) { return value > (m_was[action] ? StickOff : StickOn); };
            if (std::abs(x) > std::abs(y)) {
                if (over(PadInput::Left, -x)) now[PadInput::Left] = any = true;
                if (over(PadInput::Right, x)) now[PadInput::Right] = any = true;
            } else {
                if (over(PadInput::Up, -y)) now[PadInput::Up] = any = true;
                if (over(PadInput::Down, y)) now[PadInput::Down] = any = true;
            }
            for (const auto &[trigger, action] : {std::pair{SDL_GAMEPAD_AXIS_LEFT_TRIGGER, int(PadInput::PreviousPart)}, std::pair{SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, int(PadInput::NextPart)}})
                if (axis(pad, trigger) > (m_was[action] ? TriggerOff : TriggerOn))
                    now[action] = any = true;
            const QPointF right(axis(pad, SDL_GAMEPAD_AXIS_RIGHTX), axis(pad, SDL_GAMEPAD_AXIS_RIGHTY));
            const qreal reach = std::hypot(right.x(), right.y());
            if (reach > DeadZone) {
                // From nothing at the edge of the dead zone; finer near the middle.
                const qreal strength = std::pow(std::min(1.0, (reach - DeadZone) / (1 - DeadZone)), 1.6);
                scroll += right / reach * strength;
                stick = true;
                any |= !m_stickHeld;
            }
            if (any)
                used = pad;
        }
        // What was held as the launcher came to the front (a game was left with it) counts from its
        // next press; each for itself, or one worn stick would keep all of them silent.
        if (!m_ready) {
            m_ready = true;
            m_ignored = now;
            m_stickHeld = stick;
        }
        for (int i = 0; i < PadInput::ButtonCount; ++i) {
            m_ignored[i] = m_ignored[i] && now[i];
            now[i] = now[i] && !m_ignored[i];
        }
        m_stickHeld = m_stickHeld && stick;
        if (m_stickHeld)
            scroll = {};
        if (used) {
            const QString kind = kindOf(used);
            if (kind != m_kind) {
                m_kind = kind;
                list();
            }
        }
        for (int i = 0; i < PadInput::ButtonCount; ++i)
            if (now[i] != m_was[i])
                emit buttonChanged(i, now[i]);
        m_was = now;
        if (scroll != m_scroll) {
            m_scroll = scroll;
            emit scrolled(scroll);
        }
    }

    QTimer *m_poll = nullptr;
    QHash<SDL_JoystickID, SDL_Gamepad *> m_pads;
    SDL_Joystick *m_virtual = nullptr;
    QString m_virtualKind;
    QString m_kind;
    std::array<bool, PadInput::ButtonCount> m_was{};
    std::array<bool, PadInput::ButtonCount> m_ignored{};
    bool m_stickHeld = false;
    QPointF m_scroll;
    bool m_running = false;
    bool m_ready = false;
};

PadInput::PadInput(QObject *parent) : QObject(parent)
{
    // Windows tells of a new device several times over, and before it can be used.
    m_look.setSingleShot(true);
    m_look.setInterval(400);
    connect(&m_look, &QTimer::timeout, this, &PadInput::look);
    m_away.setSingleShot(true);
    m_away.setInterval(600);
    connect(&m_away, &QTimer::timeout, this, &PadInput::follow);
    connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
        if (state == Qt::ApplicationActive) {
            m_away.stop();
            follow();
        } else {
            m_away.start();
        }
    });
    qApp->installNativeEventFilter(this);
    QTimer::singleShot(1500, this, &PadInput::look); // Not among the start's work.
}

PadInput::~PadInput()
{
    // The others may be gone already.
    blockSignals(true);
    qApp->removeNativeEventFilter(this);
    m_enabled = false;
    follow();
    if (m_ending) {
        m_ending->wait();
        delete m_ending;
    }
}

bool PadInput::nativeEventFilter(const QByteArray &, void *message, qintptr *)
{
    const auto *msg = static_cast<MSG *>(message);
    if (msg->message == WM_DEVICECHANGE && msg->wParam == DBT_DEVNODES_CHANGED)
        m_look.start();
    return false;
}

void PadInput::setEnabled(bool on)
{
    m_enabled = on;
    follow();
}

void PadInput::look()
{
    m_present = padPresent();
    follow();
}

// The thread is there exactly while a controller can be of use.
void PadInput::follow()
{
    const bool wanted = m_enabled && (m_virtual || (m_present && QGuiApplication::applicationState() == Qt::ApplicationActive));
    if (wanted == (m_thread != nullptr))
        return;
    // SDL can be there once only: the one before goes first, in its own time.
    if (wanted && m_ending)
        return;
    if (wanted) {
        m_thread = new QThread(this);
        m_thread->setObjectName(QStringLiteral("controllers"));
        m_reader = new PadReader;
        m_reader->moveToThread(m_thread);
        connect(m_reader, &PadReader::buttonChanged, this, &PadInput::buttonChanged);
        connect(m_reader, &PadReader::scrolled, this, &PadInput::scrolled);
        connect(m_reader, &PadReader::padsChanged, this, &PadInput::padsChanged);
        connect(m_thread, &QThread::started, m_reader, &PadReader::start);
        connect(m_thread, &QThread::finished, m_reader, &PadReader::stop, Qt::DirectConnection); // still on the thread
        connect(m_thread, &QThread::finished, m_reader, &QObject::deleteLater);
        m_thread->start();
        return;
    }
    m_ending = std::exchange(m_thread, nullptr);
    disconnect(m_reader, nullptr, this, nullptr); // Nothing of the old one arrives after this,
    QCoreApplication::removePostedEvents(this, QEvent::MetaCall); // nor what is on its way.
    m_reader = nullptr;
    connect(m_ending, &QThread::finished, this, [this] {
        std::exchange(m_ending, nullptr)->deleteLater();
        follow();
    });
    m_ending->quit();
    for (int i = 0; i < ButtonCount; ++i)
        emit buttonChanged(i, false);
    emit scrolled({});
    emit padsChanged({}, {}, {});
}

void PadInput::attachVirtual(const QString &kind)
{
    m_virtual = true;
    follow();
    QMetaObject::invokeMethod(m_reader, [reader = m_reader, kind] { reader->setVirtual(kind); }, Qt::QueuedConnection);
}

void PadInput::pressVirtual(int button, bool down)
{
    if (m_reader)
        QMetaObject::invokeMethod(m_reader, [reader = m_reader, button, down] { reader->virtualButton(button, down); }, Qt::QueuedConnection);
}

void PadInput::moveVirtual(int axis, qreal value)
{
    if (m_reader)
        QMetaObject::invokeMethod(m_reader, [reader = m_reader, axis, value] { reader->virtualAxis(axis, value); }, Qt::QueuedConnection);
}

#include "PadInput.moc"
#else
// macOS: no controllers yet; nothing is ever connected.
class PadReader {};
PadInput::PadInput(QObject *parent) : QObject(parent) {}
PadInput::~PadInput() = default;
void PadInput::setEnabled(bool on) { m_enabled = on; }
void PadInput::attachVirtual(const QString &) {}
void PadInput::pressVirtual(int, bool) {}
void PadInput::moveVirtual(int, qreal) {}
bool PadInput::nativeEventFilter(const QByteArray &, void *, qintptr *) { return false; }
void PadInput::look() {}
void PadInput::follow() {}
#endif
