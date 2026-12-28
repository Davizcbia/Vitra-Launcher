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

#include "PrismExternalUpdater.h"

#include <QCoreApplication>
#include <QDir>
#include <QMessageBox>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QThread>
#include <QTimer>
#include <algorithm>
#include <memory>

#include "StringUtils.h"

#include "Application.h"
#include "BuildConfig.h"
#include "FileSystem.h"
#include "project-glass/PgTranslate.h"
#include "Version.h"

#include "ui/LauncherSkin.h"
#include "ui/dialogs/UpdateAvailableDialog.h"

class PrismExternalUpdater::Private {
   public:
    QDir appDir;
    QDir dataDir;
    QTimer updateTimer;
    bool allowBeta{};
    bool autoCheck{};
    bool showAlerts{ true };
    // The update the last check found (kept across restarts for the badge).
    QString availableName;
    QString availableTag;
    QString availableNotes;
    double updateInterval{};
    QDateTime lastCheck;
    std::unique_ptr<QSettings> settings;

    std::function<QString()> quitBlocker;
    // The running check, and whether the user is waiting for it. A check asked
    // for while an automatic one runs takes that one over.
    std::unique_ptr<QProcess> check;
    bool askedFor = false;
    QTimer checkLimit;
    std::unique_ptr<LauncherSkin::Progress> progress;
    // An update found during a game or an installation: its dialog waits.
    QTimer offerLater;
    bool offering = false;
    QString offered;  // the tag of that update

    PrismExternalUpdater::Front front;

    QWidget* parent{};

    void prepare(QProcess& proc, const QStringList& arguments) const
    {
        auto exeName = QStringLiteral("%1_updater").arg(BuildConfig.LAUNCHER_APP_BINARY_NAME);
#ifdef Q_OS_WIN32
        exeName.append(".exe");

        auto env = QProcessEnvironment::systemEnvironment();
        env.insert("__COMPAT_LAYER", "RUNASINVOKER");
        proc.setProcessEnvironment(env);
#else
        exeName = QString("bin/%1").arg(exeName);
#endif
        proc.setProgram(appDir.absoluteFilePath(exeName));
        proc.setArguments(QStringList{ "--dir", dataDir.absolutePath() } + arguments + (allowBeta ? QStringList{ "--pre-release" } : QStringList{}));
    }

    void tell(QMessageBox::Icon icon, const QString& title, const QString& text, const QString& details = {}) const
    {
        if (front.tell && front.tell(title, text)) {
            return;  // The details are in the log.
        }
        QMessageBox msgBox(icon, title, text, QMessageBox::Ok, parent);
        msgBox.setDetailedText(details);
        msgBox.setMinimumWidth(460);
        msgBox.adjustSize();
        msgBox.exec();
    }

    QString quitBlocked() const
    {
        if (quitBlocker) {
            return quitBlocker();
        }
        return APPLICATION->updatesAreAllowed() ? QString() : pgTr("Close the game and finish installations first.");
    }
};

namespace {

// Each update leaves the unpacked package and a full copy of the version before.
// The newest copy stays; it is the one named in the updater's note.
void removeUpdateLeftovers(const QString& appDir, const QString& dataDir)
{
    auto* worker = QThread::create([appDir, dataDir] {
        if (QFile::exists(FS::PathCombine(dataDir, ".prism_launcher_update.lock"))) {
            return;  // an update is running, or was cut off
        }
        const QFileInfo release(FS::PathCombine(dataDir, "prism_launcher_update_release"));
        if (release.isDir() && !release.isSymLink() && !release.isJunction()) {
            FS::deletePath(release.absoluteFilePath());
        }
        const auto note = FS::read(FS::PathCombine(dataDir, ".prism_launcher_update_backup_path.txt"));
        const QFileInfo newest(note ? QString::fromUtf8(note.value()).trimmed() : QString());
        const bool newestThere = !newest.filePath().isEmpty() && newest.isDir();
        // Exactly the names PrismUpdaterApp::backupAppDir gives. Any other backup is the user's, whatever is in it.
        static const QRegularExpression ownName("^backup_\\d+(\\.\\d+)*-([0-9a-f]{40})?(-\\d+)?(\\.partial)?$");
        for (const auto& old : QDir(appDir).entryInfoList({ "backup_*" }, QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (!ownName.match(old.fileName()).hasMatch() || old.isSymLink() || old.isJunction() ||
                QFile::exists(FS::PathCombine(old.absoluteFilePath(), "instances"))) {
                continue;
            }
            const bool whole = QFile::exists(FS::PathCombine(old.absoluteFilePath(), "manifest.txt")) &&
                              QFile::exists(FS::PathCombine(old.absoluteFilePath(), Application::updaterBinaryName()));
            // A partial one was cut off while it was made: the program it is of was not touched yet.
            if (old.fileName().endsWith(".partial") || (whole && newestThere && old != newest)) {
                FS::deletePath(old.absoluteFilePath());
            }
        }
    });
    QObject::connect(worker, &QThread::finished, worker, &QObject::deleteLater);
    worker->start(QThread::IdlePriority);
}

}  // namespace

PrismExternalUpdater::PrismExternalUpdater(QWidget* parent, const QString& appDir, const QString& dataDir)
    : priv(std::make_unique<Private>())
{
    priv->appDir = QDir(appDir);
    priv->dataDir = QDir(dataDir);
    auto settingsFile = priv->dataDir.absoluteFilePath("prismlauncher_update.cfg");
    priv->settings = std::make_unique<QSettings>(settingsFile, QSettings::Format::IniFormat);
    // Older versions saved it as "auto_beta" and never read that again.
    priv->allowBeta = priv->settings->value("allow_beta", priv->settings->value("auto_beta", false)).toBool();
    priv->autoCheck = priv->settings->value("auto_check", true).toBool();
    priv->showAlerts = priv->settings->value("show_alerts", true).toBool();
    priv->availableTag = priv->settings->value("available_tag").toString();
    if (!priv->availableTag.isEmpty() && Version(priv->availableTag) > Version(BuildConfig.versionString())) {
        priv->availableName = priv->settings->value("available_name").toString();
        priv->availableNotes = priv->settings->value("available_notes").toString();
    } else {
        // Installed (or never found): no pending update.
        priv->availableTag.clear();
        priv->settings->remove("available_tag");
        priv->settings->remove("available_name");
        priv->settings->remove("available_notes");
    }
    bool intervalOk = false;
    // default once per day
    priv->updateInterval = priv->settings->value("update_interval", 86400).toInt(&intervalOk);
    if (!intervalOk) {
        priv->updateInterval = 86400;
    }
    if (const auto lastCheck = priv->settings->value("last_check"); !lastCheck.isNull() && lastCheck.isValid()) {
        priv->lastCheck = QDateTime::fromString(lastCheck.toString(), Qt::ISODate);
    }
    priv->parent = parent;
    priv->updateTimer.setSingleShot(true);
    connect(&priv->updateTimer, &QTimer::timeout, this, [this] { checkForUpdates(false); });
    priv->checkLimit.setSingleShot(true);
    connect(&priv->checkLimit, &QTimer::timeout, this, [this] { checkFinished(-1, {}, {}, tr("Updater failed to close 60 seconds")); });
    priv->offerLater.setSingleShot(true);
    connect(&priv->offerLater, &QTimer::timeout, this, [this] {
        if (!priv->availableTag.isEmpty()) {
            offerUpdate(priv->availableName, priv->availableTag, priv->availableNotes, false);
        }
    });
    resetAutoCheckTimer();
    if (priv->autoCheck && priv->updateInterval == 0) {  // "On Launch", unless automatic checks are off
        checkForUpdates(false);
    }
    // The updater that started this launcher may still be closing.
    QTimer::singleShot(60000, this, [appDir, dataDir] { removeUpdateLeftovers(appDir, dataDir); });
}

PrismExternalUpdater::~PrismExternalUpdater()
{
    if (priv->check) {
        priv->check->disconnect(this);
        priv->check->kill();
        priv->check->waitForFinished(1000);
    }
    priv->settings->sync();
}

void PrismExternalUpdater::setQuitBlocker(std::function<QString()> reason)
{
    priv->quitBlocker = std::move(reason);
}

void PrismExternalUpdater::checkForUpdates()
{
    checkForUpdates(true);
}

void PrismExternalUpdater::checkForUpdates(bool triggeredByUser)
{
    if (triggeredByUser && !priv->askedFor) {
        priv->askedFor = true;
    }
    const bool shown = triggeredByUser && priv->front.checking && priv->front.checking(true);
    if (triggeredByUser && !shown && !priv->progress) {
        priv->progress = std::make_unique<LauncherSkin::Progress>(tr("Checking for updates..."), 0, priv->parent);
        priv->progress->setWindowModality(Qt::ApplicationModal);
        priv->progress->adjustSize();
    }
    if (triggeredByUser && !shown) {
        priv->progress->show();  // also when it was closed and the user asks again
    }
    if (priv->check) {
        return;
    }
    priv->check = std::make_unique<QProcess>();
    auto* proc = priv->check.get();
    connect(proc, &QProcess::finished, this, [this, proc](int exitCode, QProcess::ExitStatus status) {
        const auto output = proc->readAllStandardOutput(), errors = proc->readAllStandardError();
        checkFinished(exitCode, output, errors, status == QProcess::NormalExit ? QString() : proc->errorString());
    });
    connect(proc, &QProcess::errorOccurred, this, [this, proc](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {  // the only one without finished()
            checkFinished(-1, {}, {}, proc->errorString());
        }
    });
    priv->prepare(*proc, { "--check-only", "--debug" });
    priv->checkLimit.start(60000);
    proc->start();
}

void PrismExternalUpdater::checkFinished(int exitCode, const QByteArray& output, const QByteArray& errors, const QString& failure)
{
    if (!priv->check) {
        return;
    }
    // Called by the process itself: it goes once its signal has returned.
    auto* proc = priv->check.release();
    proc->disconnect(this);
    if (proc->state() != QProcess::NotRunning) {
        connect(proc, &QProcess::finished, proc, &QObject::deleteLater);
        proc->kill();
    } else {
        proc->deleteLater();
    }
    priv->checkLimit.stop();
    const bool triggeredByUser = std::exchange(priv->askedFor, false);
    priv->progress.reset();
    if (triggeredByUser && priv->front.checking) {
        priv->front.checking(false);
    }

    // Also after a failure, or the next check would follow at once.
    priv->lastCheck = QDateTime::currentDateTime();
    priv->settings->setValue("last_check", priv->lastCheck.toString(Qt::ISODate));
    priv->settings->sync();
    resetAutoCheckTimer();

    if (!failure.isEmpty()) {
        qWarning() << "Update check failed:" << failure;
        if (triggeredByUser) {
            priv->tell(QMessageBox::Information, tr("Update Check Failed"), failure);
        }
    } else if (exitCode == 0) {
        qDebug() << "No update available";
        setAvailableUpdate({}, {}, {});
        if (triggeredByUser) {
            priv->tell(QMessageBox::Information, tr("No Update Available"), tr("You are running the latest version."));
        }
    } else if (exitCode == 100) {
        const auto [firstLine, remainder1] = StringUtils::splitFirst(output, '\n');
        const auto [secondLine, remainder2] = StringUtils::splitFirst(remainder1, '\n');
        const auto [thirdLine, releaseNotes] = StringUtils::splitFirst(remainder2, '\n');
        const auto versionName = StringUtils::splitFirst(firstLine, ": ").second.trimmed();
        const auto versionTag = StringUtils::splitFirst(secondLine, ": ").second.trimmed();
        qDebug() << "Update available:" << versionName << versionTag << thirdLine;
        offerUpdate(versionName, versionTag, releaseNotes, triggeredByUser);
    } else {
        qWarning() << "Update check failed with code" << exitCode << qPrintable(QString::fromUtf8(errors));
        if (triggeredByUser && exitCode == 1) {
            priv->tell(QMessageBox::Warning, tr("Update Check Error"), tr("There was an error running the update check."),
                       QString::fromUtf8(errors));
        } else if (triggeredByUser) {
            priv->tell(QMessageBox::Information, tr("Unknown Update Error"),
                       tr("The updater exited with an unknown condition.\nExit Code: %1").arg(exitCode),
                       tr("StdOut: %1\nStdErr: %2").arg(QString::fromUtf8(output), QString::fromUtf8(errors)));
        }
    }
}

bool PrismExternalUpdater::getAutomaticallyChecksForUpdates()
{
    return priv->autoCheck;
}

double PrismExternalUpdater::getUpdateCheckInterval()
{
    return priv->updateInterval;
}

bool PrismExternalUpdater::getBetaAllowed()
{
    return priv->allowBeta;
}

void PrismExternalUpdater::setAutomaticallyChecksForUpdates(bool check)
{
    priv->autoCheck = check;
    priv->settings->setValue("auto_check", check);
    priv->settings->sync();
    resetAutoCheckTimer();
}

void PrismExternalUpdater::setUpdateCheckInterval(double seconds)
{
    priv->updateInterval = seconds;
    priv->settings->setValue("update_interval", seconds);
    priv->settings->sync();
    resetAutoCheckTimer();
}

void PrismExternalUpdater::setBetaAllowed(bool allowed)
{
    priv->allowBeta = allowed;
    priv->settings->setValue("allow_beta", allowed);
    priv->settings->sync();
}

bool PrismExternalUpdater::getShowsUpdateAlerts()
{
    return priv->showAlerts;
}

void PrismExternalUpdater::setShowsUpdateAlerts(bool show)
{
    priv->showAlerts = show;
    priv->settings->setValue("show_alerts", show);
    priv->settings->sync();
}

QString PrismExternalUpdater::availableVersion() const
{
    return priv->availableTag.isEmpty() ? QString() : (priv->availableName.isEmpty() ? priv->availableTag : priv->availableName);
}

void PrismExternalUpdater::offerAvailableUpdate()
{
    if (!priv->availableTag.isEmpty())
        offerUpdate(priv->availableName, priv->availableTag, priv->availableNotes, true);
}

void PrismExternalUpdater::setAvailableUpdate(const QString& versionName, const QString& versionTag, const QString& releaseNotes)
{
    if (priv->availableTag == versionTag && priv->availableName == versionName)
        return;
    priv->availableName = versionName;
    priv->availableTag = versionTag;
    priv->availableNotes = releaseNotes;
    if (versionTag.isEmpty()) {
        priv->settings->remove("available_tag");
        priv->settings->remove("available_name");
        priv->settings->remove("available_notes");
    } else {
        priv->settings->setValue("available_tag", versionTag);
        priv->settings->setValue("available_name", versionName);
        priv->settings->setValue("available_notes", releaseNotes);
    }
    priv->settings->sync();
    emit availableVersionChanged();
}

void PrismExternalUpdater::resetAutoCheckTimer()
{
    if (priv->autoCheck && priv->updateInterval > 0) {
        qint64 timeoutMs = 0;

        if (priv->lastCheck.isValid()) {
            const auto interval = static_cast<qint64>(priv->updateInterval);
            // Not longer than the interval, should the clock have been wrong at the last check.
            timeoutMs = std::clamp<qint64>(interval - priv->lastCheck.secsTo(QDateTime::currentDateTime()), 0, interval) * 1000;
        }

        timeoutMs = std::min(timeoutMs, static_cast<qint64>(INT_MAX));

        qDebug() << "Auto update timer starting," << timeoutMs / 1000 << "seconds left";
        priv->updateTimer.start(static_cast<int>(timeoutMs));
    } else {
        if (priv->updateTimer.isActive()) {
            priv->updateTimer.stop();
        }
    }
}

void PrismExternalUpdater::offerUpdate(QString versionName, QString versionTag, QString releaseNotes, const bool triggeredByUser)
{
    priv->offerLater.stop();
    const QString skipKey = "skip/" + versionTag;
    if (!triggeredByUser && priv->settings->value(skipKey, false).toBool()) {
        // A skipped version is not offered, nor badged.
        setAvailableUpdate({}, {}, {});
        return;
    }

    setAvailableUpdate(versionName, versionTag, releaseNotes);
    if (!triggeredByUser) {
        if (!priv->showAlerts) {
            qDebug() << "Update alerts are off; recorded" << versionTag << "for the badge";
            return;
        }
        if (!priv->quitBlocked().isEmpty()) {
            priv->offerLater.start(60000);
            return;
        }
    }

    if (priv->offering) {
        return;  // its dialog is still open from an earlier check
    }
    priv->offering = true;
    priv->offered = versionTag;
    if (priv->front.offer && priv->front.offer(versionName, BuildConfig.printableVersionString(), releaseNotes)) {
        return;
    }
    UpdateAvailableDialog dlg(BuildConfig.printableVersionString(), versionName, releaseNotes);
    const auto result = dlg.exec();
    answerOffer(result == UpdateAvailableDialog::Skip ? Answer::Skip : result == UpdateAvailableDialog::Install ? Answer::Install : Answer::Later);
}

void PrismExternalUpdater::setFront(Front front)
{
    priv->front = std::move(front);
}

void PrismExternalUpdater::answerOffer(Answer answer)
{
    if (!std::exchange(priv->offering, false)) {
        return;
    }
    const QString tag = std::exchange(priv->offered, {}), skipKey = "skip/" + tag;
    qDebug() << "Update offer answered:" << int(answer);
    if (answer == Answer::Skip) {
        priv->settings->setValue(skipKey, true);
        setAvailableUpdate({}, {}, {});
    } else {
        priv->settings->remove(skipKey);
    }
    priv->settings->sync();
    if (answer == Answer::Install) {
        performUpdate(tag);
    }
}

void PrismExternalUpdater::performUpdate(const QString& versionTag)
{
    // Quitting now would lose the game's play time, or an installation.
    if (const auto reason = priv->quitBlocked(); !reason.isEmpty()) {
        priv->tell(QMessageBox::Information, pgTr("Updates"), reason);
        return;
    }
    QProcess proc;
    priv->prepare(proc, { "--install-version", versionTag });
    if (!proc.startDetached()) {
        qWarning() << "Failed to start updater:" << proc.error() << proc.errorString();
        priv->tell(QMessageBox::Warning, pgTr("Update Failed"), proc.errorString());
        return;
    }
    QCoreApplication::exit();
}
