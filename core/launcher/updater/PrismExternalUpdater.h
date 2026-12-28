// SPDX-FileCopyrightText: 2023 Rachel Powers <508861+Ryex@users.noreply.github.com>
//
// SPDX-License-Identifier: GPL-3.0-only

/*
 *  Prism Launcher - Minecraft Launcher
 *  Copyright (C) 2023 Rachel Powers <508861+Ryex@users.noreply.github.com>
 *
 *  This program is free software: you can redistribute it and/or modify
 *  it under the terms of the GNU General Public License as published by
 *  the Free Software Foundation, version 3.
 *
 *  This program is distributed in the hope that it will be useful,
 *  but WITHOUT ANY WARRANTY; without even the implied warranty of
 *  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *  GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License
 *  along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 */

#pragma once

#include "ExternalUpdater.h"

#include <functional>
#include <memory>

/*!
 * An implementation for the updater on Windows and linux that uses out external updater.
 */

class PrismExternalUpdater : public ExternalUpdater {
    Q_OBJECT

   public:
    PrismExternalUpdater(QWidget* parent, const QString& appDir, const QString& dataDir);
    ~PrismExternalUpdater() override;

    /*!
     * Check for updates manually, showing the user a progress bar and an alert if no updates are found.
     */
    void checkForUpdates() override;
    /*!
     * Returns at once; the updater's process does the work. Unless the user asked, nothing is shown
     * but the dialog for an update that was found.
     */
    void checkForUpdates(bool triggeredByUser);

    /*!
     * Set by the frontend: why the launcher cannot quit for an update now, or an empty text.
     * Until then only running games are known here.
     */
    void setQuitBlocker(std::function<QString()> reason);

    // Vitra: the launcher's own interface says and asks what the dialogs did. Each function returns
    // whether it did; without one, or where it did not, there is still the dialog.
    struct Front {
        std::function<bool(bool)> checking;  // a check the user waits for begins, or is over
        std::function<bool(const QString& title, const QString& text)> tell;
        std::function<bool(const QString& version, const QString& current, const QString& notes)> offer;  // answered with answerOffer()
    };
    void setFront(Front front);
    enum class Answer { Install, Later, Skip };
    void answerOffer(Answer answer);

    /*!
     * Indicates whether or not to check for updates automatically.
     */
    bool getAutomaticallyChecksForUpdates() override;

    /*!
     * Indicates the current automatic update check interval in seconds.
     */
    double getUpdateCheckInterval() override;

    /*!
     * Indicates whether or not beta updates should be checked for in addition to regular releases.
     */
    bool getBetaAllowed() override;

    /*!
     * Set whether or not to check for updates automatically.
     *
     * The update schedule cycle will be reset in a short delay after the property’s new value is set. This is to allow
     * reverting this property without kicking off a schedule change immediately.
     */
    void setAutomaticallyChecksForUpdates(bool check) override;

    /*!
     * Set the current automatic update check interval in seconds.
     *
     * The update schedule cycle will be reset in a short delay after the property’s new value is set. This is to allow
     * reverting this property without kicking off a schedule change immediately.
     */
    void setUpdateCheckInterval(double seconds) override;

    /*!
     * Set whether or not beta updates should be checked for in addition to regular releases.
     */
    void setBetaAllowed(bool allowed) override;

    bool getShowsUpdateAlerts() override;
    void setShowsUpdateAlerts(bool show) override;
    QString availableVersion() const override;
    void offerAvailableUpdate() override;

   private:
    void resetAutoCheckTimer();
    void checkFinished(int exitCode, const QByteArray& output, const QByteArray& errors, const QString& failure);
    // By value: what is available can change while the dialog is open.
    void offerUpdate(QString versionName, QString versionTag, QString releaseNotes, bool triggeredByUser);
    void performUpdate(const QString& versionTag);
    // Records (or clears, with empty arguments) the update found by a check.
    void setAvailableUpdate(const QString& versionName, const QString& versionTag, const QString& releaseNotes);

    class Private;

    std::unique_ptr<Private> priv;
};
