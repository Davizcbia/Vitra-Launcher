// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>

class PadInput;
class PadNavigator;
class QLocalServer;

// Tests only, where VITRA_INPUT_SCRIPT names a local pipe: fingers and controller buttons as
// lines of text, put in where Windows' own arrive, so that the user's screen and pointer stay
// alone. The launcher then starts no game and downloads nothing (InputMode::dry).
//
//     touch <id> down|move|up <x> <y>          one finger, in window coordinates
//     pad <button> down|up                     a button, by number (PadInput::Button)
//     controller xbox|ps|switch                a made-up controller, through SDL
//     sdl button <n> down|up, sdl axis <n> <value>
//     play begin|end <instance folder>         as if its game had started or ended
//     state, targets                           what is focused and what could be, as JSON
//     js <expression>                          in the window's own context
class InputScript final : public QObject {
    Q_OBJECT
public:
    InputScript(PadInput *input, PadNavigator *pad, QObject *parent);

private:
    QByteArray run(const QStringList &words);
    PadInput *m_input;
    PadNavigator *m_pad;
    QLocalServer *m_server;
};
