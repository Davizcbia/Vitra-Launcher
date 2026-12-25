// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QDialog>
#include <QString>
#include <functional>

class QProgressBar;
class QWindow;

// The launcher's look for every QWidget dialog (message boxes, prompts,
// progress, updates, core settings), in the launcher and in the updater:
// a rounded, borderless sheet with a bold title, flat capsule buttons and a
// thin progress bar with a percentage, as the sheets in Main.qml.
// One application event filter does it, so the dialogs themselves stay as
// Prism has them.
namespace LauncherSkin {

// Call once, as soon as organization and application names are set. Starts with
// the accent and appearance the launcher used last.
void install();
// Accent and appearance chosen in the launcher; kept for the next start and the
// updater. Takes effect a moment later, once however often it is called.
void setLook(const QString& accent, bool dark);
// Puts the style sheet back after something replaced it (Prism themes).
void restore();
// The launcher's window: dialogs open centred on it and stay above it.
void setHost(QWindow* window);
// Called with true while a modal dialog is open (the launcher dims itself).
void setModalChanged(std::function<void(bool)> callback);

// QProgressDialog's part that the launcher uses, in the same look.
// maximum 0: how long it takes is unknown.
class Progress final : public QDialog {
   public:
    Progress(const QString& text, int maximum, QWidget* parent = nullptr);
    void setValue(int value);
    void setMaximum(int maximum);

   private:
    QProgressBar* m_bar;
};

}  // namespace LauncherSkin
