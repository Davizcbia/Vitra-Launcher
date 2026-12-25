// SPDX-FileCopyrightText: 2022 Rachel Powers <508861+Ryex@users.noreply.github.com>
//
// SPDX-License-Identifier: GPL-3.0-only

/*
 *  Prism Launcher - Minecraft Launcher
 *  Copyright (C) 2022 Rachel Powers <508861+Ryex@users.noreply.github.com>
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

#include "PrismUpdater.h"
#include "BuildConfig.h"
#include "InstallFiles.h"
#include "ui/LauncherSkin.h"
#include "ui/dialogs/ProgressDialog.h"

#include <iostream>

#include <QDebug>

#include <QAccessible>
#include <QCommandLineParser>
#include <QCryptographicHash>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFileInfo>
#include <QLockFile>
#include <QMessageBox>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <memory>

#include "DesktopServices.h"

#include "updater/prismupdater/UpdaterDialogs.h"

#include "FileSystem.h"
#include "Json.h"
#include "StringUtils.h"

#include "net/RawHeaderProxy.h"
#include "net/Request.h"

#include "MMCZip.h"
#include "archive/ArchiveReader.h"

namespace {

QString exeName(QString name)
{
#if defined Q_OS_WIN32
    return name + ".exe";
#else
    return "bin/" + name;
#endif
}
QString launcherExe()
{
    return exeName(BuildConfig.LAUNCHER_APP_BINARY_NAME);
}
QString updaterExe()
{
    return exeName(BuildConfig.LAUNCHER_APP_BINARY_NAME + "_updater");
}

bool startProgram(const QString& program, const QStringList& arguments, const QString& folder, QString* error = nullptr)
{
    QProcess proc;
#if defined Q_OS_WIN32
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("__COMPAT_LAYER", "RUNASINVOKER");
    proc.setProcessEnvironment(env);
#endif
    proc.setProgram(program);
    proc.setArguments(arguments);
    proc.setWorkingDirectory(folder);
    const bool started = proc.startDetached();
    if (!started && error) {
        *error = proc.errorString();
    }
    return started;
}

// Long file work on another thread, while the progress bar goes on moving.
void inBackground(const std::function<void()>& work)
{
    QEventLoop wait;
    std::unique_ptr<QThread> thread(QThread::create(work));
    QObject::connect(thread.get(), &QThread::finished, &wait, &QEventLoop::quit);
    thread->start();
    wait.exec();
    thread->wait();
}

void showProgress(LauncherSkin::Progress& progress)
{
    progress.adjustSize();
    progress.show();
    QCoreApplication::processEvents();
}

// Counts a progress bar on by one file, from the thread that does the work.
InstallFiles::Step counting(LauncherSkin::Progress& progress)
{
    return [&progress, done = 0]() mutable {
        QMetaObject::invokeMethod(&progress, [&progress, value = done++] { progress.setValue(value); }, Qt::QueuedConnection);
    };
}

// While the files are replaced there may be no launcher that could start the updater again after a power cut.
// So Windows does it at the next sign-in, once. An empty command takes that back.
void startAfterSignIn(const QString& command)
{
#if defined Q_OS_WIN32
    constexpr auto key = L"Software\\Microsoft\\Windows\\CurrentVersion\\RunOnce";
    const auto name = (BuildConfig.LAUNCHER_APP_BINARY_NAME + " update").toStdWString();
    if (command.isEmpty()) {
        RegDeleteKeyValueW(HKEY_CURRENT_USER, key, name.c_str());
        return;
    }
    const auto text = command.toStdWString();
    const auto error = text.size() > 260  // all that Windows runs from there
                           ? ERROR_BAD_LENGTH
                           : RegSetKeyValueW(HKEY_CURRENT_USER, key, name.c_str(), REG_SZ, text.c_str(),
                                             static_cast<DWORD>((text.size() + 1) * sizeof(wchar_t)));
    if (error == ERROR_SUCCESS) {
        RegFlushKey(HKEY_CURRENT_USER);  // otherwise the power cut can take it along
    } else {
        qWarning() << "The update would not go on after a restart, error" << error;
    }
#else
    Q_UNUSED(command);
#endif
}

/** output to the log file */
void appDebugOutput(QtMsgType type, const QMessageLogContext& context, const QString& msg)
{
    static std::mutex s_loggerMutex;
    const std::lock_guard<std::mutex> lock(s_loggerMutex);  // synchronized, QFile logFile is not thread-safe

    QString out = qFormatLogMessage(type, context, msg);
    out += QChar::LineFeed;

    auto* app = static_cast<PrismUpdaterApp*>(QCoreApplication::instance());
    app->logFile->write(out.toUtf8());
    app->logFile->flush();
    if (app->logToConsole) {
        QTextStream(stderr) << out.toLocal8Bit();
        fflush(stderr);
    }
}
}  // namespace

PrismUpdaterApp::PrismUpdaterApp(int& argc, char** argv) : QApplication(argc, argv)
{
    setOrganizationName(BuildConfig.LAUNCHER_NAME);
    setOrganizationDomain(BuildConfig.LAUNCHER_DOMAIN);
    setApplicationName(BuildConfig.LAUNCHER_NAME + "Updater");
    setApplicationVersion(BuildConfig.printableVersionString() + "\n" + BuildConfig.GIT_COMMIT);
    LauncherSkin::install();
    // Between two windows there is still work to do; every way out calls exit().
    setQuitOnLastWindowClosed(false);

    // Command line parsing
    QCommandLineParser parser;
    parser.setApplicationDescription(QObject::tr("An auto-updater for Prism Launcher"));

    parser.addOptions(
        { { { "d", "dir" }, tr("Use a custom path as application root (use '.' for current directory)."), tr("directory") },
          { { "V", "prism-version" },
            tr("Use this version as the installed launcher version. (provided because stdout can not be reliably captured on windows)"),
            tr("installed launcher version") },
          { { "I", "install-version" }, "Install a specific version.", tr("version name") },
          { { "U", "update-url" }, tr("Update from the specified repo."), tr("github repo url") },
          { { "c", "check-only" },
            tr("Only check if an update is needed. Exit status 100 if true, 0 if false (or non 0 if there was an error).") },
          { { "p", "pre-release" }, tr("Allow updating to pre-release releases") },
          { { "F", "force" }, tr("Force an update, even if one is not needed.") },
          { { "l", "list" }, tr("List available releases.") },
          { "debug", tr("Log debug to console.") },
          { { "S", "select-ui" }, tr("Select the version to install with a GUI.") },
          { { "D", "allow-downgrade" }, tr("Allow the updater to downgrade to previous versions.") } });

    parser.addHelpOption();
    parser.addVersionOption();
    parser.process(arguments());

    logToConsole = parser.isSet("debug");
    m_checkOnly = parser.isSet("check-only");

    QString origCwdPath = QDir::currentPath();
    QString binPath = applicationDirPath();

    {  // find data director
       // Root path is used for updates and portable data
#if defined(Q_OS_LINUX) || defined(Q_OS_FREEBSD) || defined(Q_OS_OPENBSD)
        QDir foo(FS::PathCombine(binPath, ".."));  // typically portable-root or /usr
        m_rootPath = foo.absolutePath();
#elif defined(Q_OS_WIN32)
        m_rootPath = binPath;
#elif defined(Q_OS_MAC)
        QDir foo(FS::PathCombine(binPath, "../.."));
        m_rootPath = foo.absolutePath();
        // on macOS, touch the root to force Finder to reload the .app metadata (and fix any icon change issues)
        FS::updateTimestamp(m_rootPath);
#endif
    }

    QString adjustedBy;
    // change folder
    QString dirParam = parser.value("dir");
    if (!dirParam.isEmpty()) {
        // the dir param. it makes prism launcher data path point to whatever the user specified
        // on command line
        adjustedBy = "Command line";
        m_dataPath = QDir(dirParam).absolutePath();  // the second half of an update runs in another folder
#ifndef Q_OS_MACOS
        if (QDir(FS::PathCombine(m_rootPath, "UserData")).exists()) {
            m_isPortable = true;
        }
        if (QFile::exists(FS::PathCombine(m_rootPath, "portable.txt"))) {
            m_isPortable = true;
        }
#endif
    } else if (auto dataDirEnv =
                   QProcessEnvironment::systemEnvironment().value(QString("%1_DATA_DIR").arg(BuildConfig.LAUNCHER_NAME.toUpper()));
               !dataDirEnv.isEmpty()) {
        adjustedBy = "System environment";
        m_dataPath = dataDirEnv;
#ifndef Q_OS_MACOS
        if (QFile::exists(FS::PathCombine(m_rootPath, "portable.txt"))) {
            m_isPortable = true;
        }
#endif
    } else {
        QDir foo(FS::PathCombine(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation), ".."));
        m_dataPath = foo.absolutePath();
        adjustedBy = "Persistent data path";

#ifndef Q_OS_MACOS
        if (auto portableUserData = FS::PathCombine(m_rootPath, "UserData"); QDir(portableUserData).exists()) {
            m_dataPath = portableUserData;
            adjustedBy = "Portable user data path";
            m_isPortable = true;
        } else if (QFile::exists(FS::PathCombine(m_rootPath, "portable.txt"))) {
            m_dataPath = m_rootPath;
            adjustedBy = "Portable data path";
            m_isPortable = true;
        }
#endif
    }

    m_updateLogPath = FS::PathCombine(m_dataPath, "logs", "prism_launcher_update.log");

    {  // setup logging
        static const QString s_baseLogFile = BuildConfig.LAUNCHER_NAME + "Updater" + (m_checkOnly ? "-CheckOnly" : "") + "-%0.log";
        static const QString s_logBase = FS::PathCombine(m_dataPath, "logs", s_baseLogFile);

        if (FS::ensureFolderPathExists(FS::PathCombine(m_dataPath, "logs"))) {  // enough history to track both launches of the updater during a portable install
            FS::move(s_logBase.arg(1), s_logBase.arg(2));
            FS::move(s_logBase.arg(0), s_logBase.arg(1));
        }

        logFile = std::make_unique<QFile>(s_logBase.arg(0));
        // The second half of an update must not end here because a virus scanner is reading the log.
        if (!InstallFiles::patiently([this] { return logFile->open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate); })) {
            showFatalErrorMessage(tr("The launcher data folder is not writable!"),
                                  tr("The updater couldn't create a log file - %1.\n"
                                     "\n"
                                     "Make sure you have write permissions to the data folder.\n"
                                     "(%2)\n"
                                     "\n"
                                     "The updater cannot continue until you fix this problem.")
                                      .arg(logFile->errorString())
                                      .arg(m_dataPath));
            return;
        }
        qInstallMessageHandler(appDebugOutput);

        qSetMessagePattern(
            "%{time process}"
            " "
            "%{if-debug}D%{endif}"
            "%{if-info}I%{endif}"
            "%{if-warning}W%{endif}"
            "%{if-critical}C%{endif}"
            "%{if-fatal}F%{endif}"
            " "
            "|"
            " "
            "%{if-category}[%{category}]: %{endif}"
            "%{message}");

        bool foundLoggingRules = false;

        auto logRulesFile = QStringLiteral("qtlogging.ini");
        auto logRulesPath = FS::PathCombine(m_dataPath, logRulesFile);

        qDebug() << "Testing" << logRulesPath << "...";
        foundLoggingRules = QFile::exists(logRulesPath);

        // search the dataPath()
        // seach app data standard path
        if (!foundLoggingRules && !isPortable() && dirParam.isEmpty()) {
            logRulesPath = QStandardPaths::locate(QStandardPaths::AppDataLocation, FS::PathCombine("..", logRulesFile));
            if (!logRulesPath.isEmpty()) {
                qDebug() << "Found" << logRulesPath << "...";
                foundLoggingRules = true;
            }
        }
        // seach root path
        if (!foundLoggingRules) {
            logRulesPath = FS::PathCombine(m_rootPath, logRulesFile);
            qDebug() << "Testing" << logRulesPath << "...";
            foundLoggingRules = QFile::exists(logRulesPath);
        }

        if (foundLoggingRules) {
            // load and set logging rules
            qDebug() << "Loading logging rules from:" << logRulesPath;
            QSettings loggingRules(logRulesPath, QSettings::IniFormat);
            loggingRules.beginGroup("Rules");
            QStringList ruleNames = loggingRules.childKeys();
            QStringList rules;
            qDebug() << "Setting log rules:";
            for (const auto& ruleName : ruleNames) {
                auto rule = QString("%1=%2").arg(ruleName).arg(loggingRules.value(ruleName).toString());
                rules.append(rule);
                qDebug() << "    " << rule;
            }
            auto rulesStr = rules.join("\n");
            QLoggingCategory::setFilterRules(rulesStr);
        }

        qDebug() << "<> Log initialized.";
    }

    {  // log debug program info
        qDebug() << qPrintable(BuildConfig.LAUNCHER_DISPLAYNAME + " Updater, " +
                               QString(BuildConfig.LAUNCHER_COPYRIGHT).replace("\n", ", "));
        qDebug() << "Version                    :" << BuildConfig.printableVersionString();
        qDebug() << "Git commit                 :" << BuildConfig.GIT_COMMIT;
        qDebug() << "Git refspec                :" << BuildConfig.GIT_REFSPEC;
        qDebug() << "Compiled for               :" << BuildConfig.systemID();
        qDebug() << "Compiled by                :" << BuildConfig.compilerID();
        qDebug() << "Build Artifact             :" << BuildConfig.BUILD_ARTIFACT;
        if (!adjustedBy.isEmpty()) {
            qDebug() << "Data dir before adjustment :" << origCwdPath;
            qDebug() << "Data dir after adjustment  :" << m_dataPath;
            qDebug() << "Adjusted by                :" << adjustedBy;
        } else {
            qDebug() << "Data dir                   :" << QDir::currentPath();
        }
        qDebug() << "Work dir                   :" << QDir::currentPath();
        qDebug() << "Binary path                :" << binPath;
        qDebug() << "Application root path      :" << m_rootPath;
        qDebug() << "Portable install           :" << m_isPortable;
        qDebug() << "<> Paths set.";
    }

    {  // network
        m_network = std::make_unique<QNetworkAccessManager>();
        qDebug() << "Detecting proxy settings...";
        QNetworkProxy proxy = QNetworkProxy::applicationProxy();
        m_network->setProxy(proxy);
    }

#ifdef Q_OS_MACOS
    showFatalErrorMessage(tr("MacOS Not Supported"), tr("The updater does not support installations on MacOS"));
#endif

    if (binPath.startsWith("/tmp/.mount_")) {
        m_isAppimage = true;
        m_appimagePath = QProcessEnvironment::systemEnvironment().value(QStringLiteral("APPIMAGE"));
        if (m_appimagePath.isEmpty()) {
            showFatalErrorMessage(tr("Unsupported Installation"),
                                  tr("Updater is running as misconfigured AppImage? ($APPIMAGE environment variable is missing)"));
        }
    }

    m_isFlatpak = DesktopServices::isFlatpak();

    QString prismExecutable = FS::PathCombine(binPath, BuildConfig.LAUNCHER_APP_BINARY_NAME);
#if defined Q_OS_WIN32
    prismExecutable.append(".exe");
#endif

    auto markerFilePath = QDir(m_rootPath).absoluteFilePath(InstallFiles::Unpacked);
    const bool finishing = QFileInfo::exists(markerFilePath);
    // Missing from the unpacked package, it is for moveAndFinishUpdate to put the previous version back.
    if (!finishing && !QFileInfo(prismExecutable).isFile()) {
        showFatalErrorMessage(tr("Unsupported Installation"), tr("The updater can not find the main executable."));
    }

    m_prismExecutable = prismExecutable;

    auto prismUpdateUrl = parser.value("update-url");
    if (prismUpdateUrl.isEmpty()) {
        prismUpdateUrl = BuildConfig.UPDATER_GITHUB_REPO;
    }

    m_prismRepoUrl = QUrl::fromUserInput(prismUpdateUrl);

    m_forceUpdate = parser.isSet("force");
    m_printOnly = parser.isSet("list");
    auto userVersion = parser.value("install-version");
    if (!userVersion.isEmpty()) {
        m_userSelectedVersion = Version(userVersion);
    }
    m_selectUI = parser.isSet("select-ui");
    m_allowDowngrade = parser.isSet("allow-downgrade");

    auto version = parser.value("prism-version");
    if (!version.isEmpty()) {
        if (version.contains('-')) {
            auto index = version.indexOf('-');
            m_prsimVersionChannel = version.mid(index + 1);
            version = version.left(index);
        } else {
            m_prsimVersionChannel = "stable";
        }
        auto versionParts = version.split('.');
        m_prismVersionMajor = versionParts.takeFirst().toInt();
        m_prismVersionMinor = versionParts.takeFirst().toInt();
        if (!versionParts.isEmpty()) {
            m_prismVersionPatch = versionParts.takeFirst().toInt();
        } else {
            m_prismVersionPatch = 0;
        }
    }

    m_allowPreRelease = parser.isSet("pre-release");

    if (finishing) {
        auto res = FS::read(markerFilePath);
        auto targetDir = res ? QString(res.value()).trimmed() : QString();
        if (targetDir.isEmpty()) {
            qWarning() << "The updater marker file names no install target. Making best guess of parent dir";
            targetDir = QDir(m_rootPath).absoluteFilePath("..");
        }
        targetDir = QDir::cleanPath(targetDir);

        QMetaObject::invokeMethod(this, [this, targetDir]() { moveAndFinishUpdate(targetDir); }, Qt::QueuedConnection);

    } else {
        QMetaObject::invokeMethod(this, &PrismUpdaterApp::loadReleaseList, Qt::QueuedConnection);
    }
}

PrismUpdaterApp::~PrismUpdaterApp()
{
    qDebug() << "updater shutting down";
    // Shut down logger by setting the logger function to nothing
    qInstallMessageHandler(nullptr);
}

void PrismUpdaterApp::fail(const QString& reason)
{
    qCritical() << qPrintable(reason);
    if (m_checkOnly || m_printOnly) {
        m_status = Failed;
        exit(1);
        return;
    }
    giveUp(tr("Update Failed"), reason);
}

// Nothing has been changed: the launcher, which closed itself for this, comes back.
void PrismUpdaterApp::giveUp(const QString& title, const QString& content)
{
    showFatalErrorMessage(title, content);
    startLauncher(m_rootPath);
}

void PrismUpdaterApp::abort(const QString& reason)
{
    qCritical() << qPrintable(reason);
    m_status = Aborted;
    exit(2);
}

void PrismUpdaterApp::showFatalErrorMessage(const QString& title, const QString& content)
{
    m_status = Failed;
    qCritical() << qPrintable(title) << qPrintable(content);
    if (!m_checkOnly) {  // a check runs unseen in the background; the launcher says what is to be said
        QMessageBox msgBox;
        msgBox.setWindowTitle(title);
        msgBox.setText(content);
        msgBox.setStandardButtons(QMessageBox::Ok);
        msgBox.setDefaultButton(QMessageBox::Ok);
        msgBox.setTextInteractionFlags(Qt::TextSelectableByMouse | Qt::TextBrowserInteraction);
        msgBox.setIcon(QMessageBox::Critical);
        msgBox.setMinimumWidth(460);
        msgBox.adjustSize();
        msgBox.exec();
    }
    exit(1);
}

void PrismUpdaterApp::run()
{
    qDebug() << "found" << m_releases.length() << "releases on github";
    qDebug() << "loading exe at" << m_prismExecutable;

    if (m_printOnly) {
        printReleases();
        m_status = Succeeded;
        exit(0);
        return;
    }

    if (!loadPrismVersionFromExe(m_prismExecutable)) {
        m_prismVersion = BuildConfig.printableVersionString();
        m_prismVersionMajor = BuildConfig.VERSION_MAJOR;
        m_prismVersionMinor = BuildConfig.VERSION_MINOR;
        m_prismVersionPatch = BuildConfig.VERSION_PATCH;
        m_prsimVersionChannel = BuildConfig.VERSION_CHANNEL;
        m_prismGitCommit = BuildConfig.GIT_COMMIT;
    }
    m_status = Succeeded;

    qDebug() << "Executable reports as:" << m_prismBinaryName << "version:" << m_prismVersion;
    qDebug() << "Version major:" << m_prismVersionMajor;
    qDebug() << "Version minor:" << m_prismVersionMinor;
    qDebug() << "Version minor:" << m_prismVersionPatch;
    qDebug() << "Version channel:" << m_prsimVersionChannel;
    qDebug() << "Git Commit:" << m_prismGitCommit;

    auto latest = getLatestRelease();
    qDebug() << "Latest release" << latest.version;
    auto needUpdateVal = needUpdate(latest);

    if (m_checkOnly) {
        if (needUpdateVal) {
            QTextStream stdOutStream(stdout);
            stdOutStream << "Name: " << latest.name << "\n";
            stdOutStream << "Version: " << latest.tag_name << "\n";
            stdOutStream << "TimeStamp: " << latest.created_at.toString(Qt::ISODate) << "\n";
            stdOutStream << latest.body << "\n";
            stdOutStream.flush();

            exit(100);
            return;
        }
        exit(0);
        return;
    }

    if (m_isFlatpak) {
        showFatalErrorMessage(tr("Updating flatpack not supported"), tr("Actions outside of checking if an update is available are not "
                                                                        "supported when running the flatpak version of Prism Launcher."));
        return;
    }
    if (m_isAppimage) {
        bool result = true;
        if (needUpdateVal) {
            result = callAppImageUpdate();
        }
        exit(result ? 0 : 1);
        return;
    }

    if (needUpdateVal || m_forceUpdate || !m_userSelectedVersion.isEmpty()) {
        GitHubRelease updateRelease = latest;
        if (!m_userSelectedVersion.isEmpty()) {
            bool found = false;
            for (const auto& rls : m_releases) {
                if (rls.version == m_userSelectedVersion) {
                    found = true;
                    updateRelease = rls;
                    break;
                }
            }
            if (!found) {
                giveUp("No release for version!",
                       QString("Can not find a github release for specified version %1").arg(m_userSelectedVersion.toString()));
                return;
            }
        } else if (m_selectUI) {
            updateRelease = selectRelease();
            if (!updateRelease.isValid()) {
                giveUp("No version selected.", "No version was selected.");
                return;
            }
        }

        performUpdate(updateRelease);
        return;
    }

    exit(0);
}

// The second half of an update. This is the new updater: it runs from the
// unpacked package and puts that in the place of the installed version, of
// which there is a full copy. The updater that started it may be an older one,
// which has already removed the installed files (up to 1.5.1).
void PrismUpdaterApp::moveAndFinishUpdate(const QString& target)
{
    // The launcher or Windows starts this again after an update that was cut off here.
    // The updater of the first half may still be closing.
    m_running = std::make_unique<QLockFile>(FS::PathCombine(m_dataPath, InstallFiles::Running));
    if (InstallFiles::heldByOther(*m_running, 5000)) {
        qWarning() << "This update is already being finished.";
        QMessageBox msgBox(QMessageBox::Information, tr("Installing update"), tr("This update is already being installed."), QMessageBox::Ok);
        msgBox.setMinimumWidth(460);
        msgBox.adjustSize();
        msgBox.exec();
        exit(0);
        return;
    }
    // The one that held the lock may have finished, or taken the update back, while this one waited.
    if (!QFileInfo::exists(FS::PathCombine(m_rootPath, InstallFiles::Unpacked))) {
        qInfo() << "This update is already finished.";
        exit(0);
        return;
    }
    logUpdate("Finishing update process");
    // The data path keeps its "/": a "\" before the closing quote would escape it.
    startAfterSignIn(QString("\"%1\" -d \"%2\"").arg(QDir::toNativeSeparators(applicationFilePath()), m_dataPath));

    QString backup;
    if (auto res = FS::read(FS::PathCombine(m_dataPath, ".prism_launcher_update_backup_path.txt"))) {
        backup = QString::fromUtf8(res.value()).trimmed();
    }
    const auto files = InstallFiles::listed(m_rootPath);
    logUpdate(tr("Installing %1 files from %2 to %3").arg(files.length()).arg(m_rootPath, target));

    QString problem = missingFile(m_rootPath, files);
    if (problem.isEmpty()) {
        LauncherSkin::Progress progress(tr("Installing update"), 0);
        showProgress(progress);
        // Most files are the same in both versions and stay as they are.
        QStringList changed;
        inBackground([&] {
            for (const auto& name : files) {
                if (!InstallFiles::same(InstallFiles::at(m_rootPath, name), InstallFiles::at(target, name))) {
                    changed << name;
                }
            }
        });
        // The program itself last: until then the old one, if it is still there and starts, sees that something is unfinished.
        if (changed.removeOne(launcherExe())) {
            changed << launcherExe();
        }
        logUpdate(tr("Changed files:\n  %1").arg(changed.join("\n  ")));

        problem = waitUntilFree(target, changed);
        if (problem.isEmpty()) {
            progress.setMaximum(static_cast<int>(2 * changed.length()) + 1);
            QString failed;
            inBackground([&, step = counting(progress)] { failed = InstallFiles::put(m_rootPath, target, changed, step); });
            if (!failed.isEmpty()) {
                problem = tr("%1 could not be written. The disk may be full, or another program may be blocking the file.").arg(failed);
            } else {
                problem = missingFile(target, files);
            }
        }
    }

    const auto successMarker = FS::PathCombine(m_dataPath, ".prism_launcher_update.success");
    // The lock before the marker: with both of them the launcher would start this again.
    const auto finished = [this] {
        startAfterSignIn({});
        for (const auto& mark : { FS::PathCombine(m_dataPath, ".prism_launcher_update.lock"), FS::PathCombine(m_rootPath, InstallFiles::Unpacked) }) {
            InstallFiles::patiently([&mark] { return FS::deletePath(mark); });
        }
        m_running->unlock();
    };
    if (problem.isEmpty()) {
        InstallFiles::removeObsolete(target, InstallFiles::listed(backup), files);
        logUpdate(tr("Update succeed."));
        FS::copy(m_updateLogPath, successMarker).overwrite(true)();
        FS::deletePath(FS::PathCombine(m_dataPath, ".prism_launcher_update.fail"));
        finished();
        if (startLauncher(target)) {
            exit(0);
            return;
        }
        FS::deletePath(successMarker);
        problem = tr("The new version could not be started.");
    }

    logUpdate(problem);
    QStringList lost;
    const bool hasBackup = !backup.isEmpty() && QFileInfo(backup).isDir();
    if (hasBackup) {
        LauncherSkin::Progress progress(tr("Putting the previous version back"), 0);
        showProgress(progress);
        inBackground([&] { lost = InstallFiles::restore(backup, target, [] {}); });
    }
    const bool whole = hasBackup && lost.isEmpty();
    logUpdate(whole ? tr("The previous version is back.") : tr("Not put back from %1:\n  %2").arg(backup, lost.join("\n  ")));
    if (!whole) {
        FS::copy(m_updateLogPath, FS::PathCombine(m_dataPath, ".prism_launcher_update.fail")).overwrite(true)();
    }
    finished();
    showFatalErrorMessage(
        tr("Update Failed"),
        whole ? tr("The update could not be installed. The previous version has been put back.\n\n%1").arg(problem)
              : tr("The update could not be installed, and the previous version could not be put back completely.\n\n%1\n\n"
                   "Its files are in\n%2\n\nClose the launcher and all games, then copy them to\n%3")
                    .arg(problem, QDir::toNativeSeparators(backup), QDir::toNativeSeparators(target)));
    startLauncher(target);
}

QString PrismUpdaterApp::missingFile(const QString& root, const QStringList& files)
{
    if (files.isEmpty()) {
        return tr("The downloaded version has no list of its files.");
    }
    for (const auto& name : QStringList{ launcherExe(), updaterExe() } + files) {
        if (!QFileInfo(InstallFiles::at(root, name)).isFile()) {
            return tr("%1 is missing. A virus scanner may have removed it.").arg(name);
        }
    }
    return {};
}

// The launcher and the updater that started this one may still be closing.
// Returns what is wrong when a file stays in use.
QString PrismUpdaterApp::waitUntilFree(const QString& root, const QStringList& files)
{
    QElapsedTimer waited;
    waited.start();
    for (;;) {
        const auto name = InstallFiles::busy(root, files);
        if (name.isEmpty()) {
            return {};
        }
        if (waited.elapsed() > 15000) {
            const auto problem = tr("%1 is in use by another program.").arg(name);
            logUpdate(problem);
            QMessageBox msgBox(QMessageBox::Warning, tr("Installing update"),
                               problem + "\n\n" + tr("Close the launcher and all games, then try again."),
                               QMessageBox::Retry | QMessageBox::Cancel);
            msgBox.setDefaultButton(QMessageBox::Retry);
            msgBox.setMinimumWidth(460);
            msgBox.adjustSize();
            if (msgBox.exec() != QMessageBox::Retry) {
                return problem;
            }
            waited.restart();
        }
        QThread::msleep(100);
        QCoreApplication::processEvents();
    }
}

bool PrismUpdaterApp::startLauncher(const QString& root)
{
    // A data folder that the launcher would not find by itself was given to it with --dir.
    const QDir data(m_dataPath);
    QStringList arguments;
    if (data != QDir(root) && data != QDir(FS::PathCombine(root, "UserData"))) {
        arguments = { "--dir", m_dataPath };
    }
    const auto program = FS::PathCombine(root, launcherExe());
    QString error;
    const bool started = startProgram(program, arguments, root, &error);
    if (!started) {
        logUpdate(tr("Failed to launch '%1' %2").arg(program, error));
    }
    return started;
}

void PrismUpdaterApp::printReleases()
{
    for (const auto& release : m_releases) {
        std::cout << release.name.toStdString() << " Version: " << release.tag_name.toStdString() << '\n';
    }
}

QList<GitHubRelease> PrismUpdaterApp::nonDraftReleases()
{
    QList<GitHubRelease> nonDraft;
    for (const auto& rls : m_releases) {
        if (rls.isValid() && !rls.draft) {
            nonDraft.append(rls);
        }
    }
    return nonDraft;
}

QList<GitHubRelease> PrismUpdaterApp::newerReleases()
{
    QList<GitHubRelease> newer;
    for (const auto& rls : nonDraftReleases()) {
        if (rls.version > m_prismVersion) {
            newer.append(rls);
        }
    }
    return newer;
}

GitHubRelease PrismUpdaterApp::selectRelease()
{
    QList<GitHubRelease> releases;

    if (m_allowDowngrade) {
        releases = nonDraftReleases();
    } else {
        releases = newerReleases();
    }

    if (releases.isEmpty()) {
        return {};
    }

    SelectReleaseDialog dlg(Version(m_prismVersion), releases);
    auto result = dlg.exec();

    if (result == QDialog::Rejected) {
        return {};
    }
    GitHubRelease release = dlg.selectedRelease();

    return release;
}

QList<GitHubReleaseAsset> PrismUpdaterApp::validReleaseArtifacts(const GitHubRelease& release) const
{
    QList<GitHubReleaseAsset> valid;

    qDebug() << "Selecting best asset from" << release.tag_name << "for platform" << BuildConfig.BUILD_ARTIFACT
             << "portable:" << m_isPortable;
    if (BuildConfig.BUILD_ARTIFACT.isEmpty()) {
        qWarning() << "Build platform is not set!";
    }
    for (const auto& asset : release.assets) {
        if (asset.name.endsWith(".zsync")) {
            qDebug() << "Rejecting zsync file" << asset.name;
            continue;
        }
        if (!m_isAppimage && asset.name.toLower().endsWith("appimage")) {
            qDebug() << "Rejecting" << asset.name << "because it is an AppImage";
            continue;
        }
        if (m_isAppimage && !asset.name.toLower().endsWith("appimage")) {
            qDebug() << "Rejecting" << asset.name << "because it is not an AppImage";
            continue;
        }
        auto assetName = asset.name.toLower();
        auto [platform, platformQtVer] = StringUtils::splitFirst(BuildConfig.BUILD_ARTIFACT.toLower(), "-qt");
        auto systemIsArm = QSysInfo::buildCpuArchitecture().contains("arm64");
        auto assetIsArm = assetName.contains("arm64");
        auto assetIsArchive = assetName.endsWith(".zip") || assetName.endsWith(".tar.gz");

        bool forPlatform = !platform.isEmpty() && assetName.contains(platform);
        if (!forPlatform) {
            qDebug() << "Rejecting" << asset.name << "because platforms do not match";
        }
        bool forPortable = assetName.contains("portable");
        if (forPlatform && assetName.contains("legacy") && !platform.contains("legacy")) {
            qDebug() << "Rejecting" << asset.name << "because platforms do not match";
            forPlatform = false;
        }
        if (forPlatform && ((assetIsArm && !systemIsArm) || (!assetIsArm && systemIsArm))) {
            qDebug() << "Rejecting" << asset.name << "because architecture does not match";
            forPlatform = false;
        }
        if (forPlatform && platform.contains("windows") && !m_isPortable && assetIsArchive) {
            qDebug() << "Rejecting" << asset.name << "because it is not an installer";
            forPlatform = false;
        }

        static const QRegularExpression s_qtPattern("-qt(\\d+)");
        auto qtMatch = s_qtPattern.match(assetName);
        if (forPlatform && qtMatch.hasMatch()) {
            if (platformQtVer.isEmpty() || platformQtVer.toInt() != qtMatch.captured(1).toInt()) {
                qDebug() << "Rejecting" << asset.name << "because it is not for the correct qt version" << platformQtVer.toInt() << "vs"
                         << qtMatch.captured(1).toInt();
                forPlatform = false;
            }
        }

        if (((m_isPortable && forPortable) || (!m_isPortable && !forPortable)) && forPlatform) {
            qDebug() << "Accepting" << asset.name;
            valid.append(asset);
        }
    }
    return valid;
}

GitHubReleaseAsset PrismUpdaterApp::selectAsset(const QList<GitHubReleaseAsset>& assets)
{
    SelectReleaseAssetDialog dlg(assets);
    auto result = dlg.exec();

    if (result == QDialog::Rejected) {
        return {};
    }

    GitHubReleaseAsset asset = dlg.selectedAsset();
    return asset;
}

void PrismUpdaterApp::performUpdate(const GitHubRelease& release)
{
    m_installRelease = release;
    qDebug() << "Updating to" << release.tag_name;
    auto validAssets = validReleaseArtifacts(release);
    qDebug() << "valid release assets:" << validAssets;

    GitHubReleaseAsset selectedAsset;
    if (validAssets.isEmpty()) {
        giveUp(tr("No Valid Release Assets"),
               tr("Github release %1 has no valid assets for this platform: %2")
                   .arg(release.tag_name)
                   .arg(tr("%1 portable: %2").arg(BuildConfig.BUILD_ARTIFACT).arg(m_isPortable ? tr("yes") : tr("no"))));
        return;
    }
    if (validAssets.length() > 1) {
        selectedAsset = selectAsset(validAssets);
    } else {
        selectedAsset = validAssets.takeFirst();
    }

    if (!selectedAsset.isValid()) {
        giveUp(tr("No version selected."), tr("No version was selected."));
        return;
    }

    qDebug() << "will install" << selectedAsset;
    auto file = downloadAsset(selectedAsset);

    if (!file.exists()) {
        giveUp(tr("Failed to Download"), tr("Failed to download the selected asset."));
        return;
    }

    performInstall(file);
}

QFileInfo PrismUpdaterApp::downloadAsset(const GitHubReleaseAsset& asset)
{
    auto tempDir = QDir::tempPath();
    auto fileUrl = QUrl(asset.browser_download_url);
    auto outFilePath = FS::PathCombine(tempDir, fileUrl.fileName());

    qDebug() << "downloading" << fileUrl << "to" << outFilePath;
    auto download = Net::Request::makeFile(fileUrl, outFilePath);
    download->setNetwork(m_network.get());
    auto progressDialog = ProgressDialog();
    progressDialog.adjustSize();

    QFile::remove(outFilePath);  // one from an earlier attempt must not pass for this one
    progressDialog.execWithTask(download.get());
    if (!download->wasSuccessful()) {
        qWarning() << "download failed" << download->failReason();
        return {};
    }

    QFile file(outFilePath);
    QCryptographicHash hash(QCryptographicHash::Sha256);
    if (!file.open(QIODevice::ReadOnly) || file.size() != asset.size || !hash.addData(&file) ||
        (asset.digest.startsWith("sha256:") && asset.digest.mid(7).toLower() != QString::fromLatin1(hash.result().toHex()))) {
        qWarning() << "the download is damaged:" << file.size() << "of" << asset.size << "bytes," << hash.result().toHex() << asset.digest;
        file.close();
        file.remove();
        return {};
    }
    qDebug() << "download complete";
    return QFileInfo(outFilePath);
}

bool PrismUpdaterApp::callAppImageUpdate()
{
    auto appimagePath = QProcessEnvironment::systemEnvironment().value(QStringLiteral("APPIMAGE"));
    QProcess proc = QProcess();
    qDebug() << "Calling: AppImageUpdate" << appimagePath;
    proc.setProgram(FS::PathCombine(m_rootPath, "bin", "AppImageUpdate.AppImage"));
    proc.setArguments({ appimagePath });
    auto result = proc.startDetached();
    if (!result) {
        qDebug() << "Failed to start AppImageUpdate reason:" << proc.errorString();
    }
    return result;
}

void PrismUpdaterApp::clearUpdateLog()
{
    FS::deletePath(m_updateLogPath);
}

void PrismUpdaterApp::logUpdate(const QString& msg)
{
    qDebug() << qUtf8Printable(msg);
    auto res = FS::append(m_updateLogPath, QStringLiteral("%1\n").arg(msg).toUtf8());
    if (!res) {
        qWarning() << "Failed to write update log:" << res.error();
    }
}

namespace {

std::tuple<QDateTime, QString, QString, QString, QString> readLockFile(const QString& path)
{
    auto contents = QString(FS::read(path).value_or(QByteArray()));
    auto lines = contents.split('\n');

    QDateTime timestamp;
    QString from;
    QString to;
    QString target;
    QString dataPath;
    for (const auto& line : lines) {
        auto index = line.indexOf("=");
        if (index < 0) {
            continue;
        }
        auto left = line.left(index);
        auto right = line.mid(index + 1);
        if (left.toLower() == "timestamp") {
            timestamp = QDateTime::fromString(right, Qt::ISODate);
        } else if (left.toLower() == "from") {
            from = right;
        } else if (left.toLower() == "to") {
            to = right;
        } else if (left.toLower() == "target") {
            target = right;
        } else if (left.toLower() == "data_path") {
            dataPath = right;
        }
    }
    return std::make_tuple(timestamp, from, to, target, dataPath);
}

bool writeLockFile(const QString& path,
                   const QDateTime& timestamp,
                   const QString& from,
                   const QString& to,
                   const QString& target,
                   const QString& dataPath)
{
    auto res = FS::write(path, QStringLiteral("TIMESTAMP=%1\nFROM=%2\nTO=%3\nTARGET=%4\nDATA_PATH=%5\n")
                                   .arg(timestamp.toString(Qt::ISODate))
                                   .arg(from)
                                   .arg(to)
                                   .arg(target)
                                   .arg(dataPath)
                                   .toUtf8());
    if (!res) {
        qWarning() << "Error writing lockfile:" << res.error();
        return false;
    }
    return true;
}

}  // namespace

void PrismUpdaterApp::performInstall(const QFileInfo& file)
{
    qDebug() << "starting install";
    auto updateLockPath = FS::PathCombine(m_dataPath, ".prism_launcher_update.lock");
    QFileInfo updateLock(updateLockPath);
    if (updateLock.exists()) {
        auto [timestamp, from, to, target, dataPath] = readLockFile(updateLockPath);
        auto msg = tr("Update already in progress\n");
        auto infoMsg =
            tr("This installation has a update lock file present at: %1\n"
               "\n"
               "Timestamp: %2\n"
               "Updating from version %3 to %4\n"
               "Target install path: %5\n"
               "Data Path: %6"
               "\n"
               "This likely means that a previous update attempt failed. Please ensure your installation is in working order before "
               "proceeding.\n"
               "Check the Prism Launcher updater log at: \n"
               "%7\n"
               "for details on the last update attempt.\n"
               "\n"
               "To overwrite this lock and proceed with this update anyway, select \"Ignore\" below.")
                .arg(updateLockPath)
                .arg(timestamp.toString(Qt::ISODate), from, to, target, dataPath)
                .arg(m_updateLogPath);
        QMessageBox msgBox;
        msgBox.setText(msg);
        msgBox.setInformativeText(infoMsg);
        msgBox.setStandardButtons(QMessageBox::Ignore | QMessageBox::Cancel);
        msgBox.setDefaultButton(QMessageBox::Cancel);
        msgBox.setMinimumWidth(460);
        msgBox.adjustSize();
        if (msgBox.exec() != QMessageBox::Ignore) {
            giveUp(tr("Update Aborted"), tr("The update attempt was aborted"));
            return;
        }
    }
    clearUpdateLog();

    auto changelogPath = FS::PathCombine(m_dataPath, ".prism_launcher_update.changelog");
    if (auto res = FS::write(changelogPath, m_installRelease.body.toUtf8()); !res) {
        logUpdate(tr("Failed to write changelog: %1").arg(res.error()));
    }

    logUpdate(tr("Updating from %1 to %2").arg(m_prismVersion).arg(m_installRelease.tag_name));
    if (m_isPortable || file.fileName().endsWith(".zip") || file.fileName().endsWith(".tar.gz")) {
        m_running = std::make_unique<QLockFile>(FS::PathCombine(m_dataPath, InstallFiles::Running));
        if (InstallFiles::heldByOther(*m_running, 500)) {
            showFatalErrorMessage(tr("Update Aborted"), tr("This update is already being installed."));
            return;
        }
        // One left from an earlier update would make the launcher take this one for almost finished.
        FS::deletePath(FS::PathCombine(m_dataPath, "prism_launcher_update_release", InstallFiles::Unpacked));
        writeLockFile(updateLockPath, QDateTime::currentDateTime(), m_prismVersion, m_installRelease.tag_name, m_rootPath, m_dataPath);
        logUpdate(tr("Updating portable install at %1").arg(m_rootPath));
        unpackAndInstall(file);
    } else {
        logUpdate(tr("Running installer file at %1").arg(file.absoluteFilePath()));
        const bool result = startProgram(file.absoluteFilePath(), {}, QString());
        logUpdate(tr("Process start result: %1").arg(result ? tr("yes") : tr("no")));
        exit(result ? 0 : 1);
    }
}

// The first half of an update. The installed program is only read here: the
// updater inside the new package replaces it, once that is unpacked and
// checked and a copy of the installed version is finished.
void PrismUpdaterApp::unpackAndInstall(const QFileInfo& archive)
{
    const auto release = FS::PathCombine(m_dataPath, "prism_launcher_update_release");
    QString problem, backup;
    {
        LauncherSkin::Progress progress(tr("Unpacking update"), 0);
        showProgress(progress);
        inBackground([&] { problem = unpackArchive(archive.absoluteFilePath(), release); });
    }
    QFile::remove(archive.absoluteFilePath());
    if (problem.isEmpty()) {
        problem = backupAppDir(release, backup);
    }
    // The marker makes the new updater do the second half, and comes last.
    for (const auto& [path, content] : { std::pair{ FS::PathCombine(m_dataPath, ".prism_launcher_update_backup_path.txt"), backup },
                                         std::pair{ FS::PathCombine(release, InstallFiles::Unpacked), m_rootPath } }) {
        if (problem.isEmpty()) {
            if (auto res = FS::write(path, content.toUtf8()); !res) {
                problem = res.error();
            }
        }
    }
    if (problem.isEmpty()) {
        const auto newUpdaterPath = FS::PathCombine(release, updaterExe());
        logUpdate(tr("Starting new updater at '%1'").arg(newUpdaterPath));
        m_running->unlock();  // the new one takes it
        if (startProgram(newUpdaterPath, { "-d", m_dataPath }, release, &problem)) {
            exit(0);  // up to the new updater now
            return;
        }
        problem = tr("The new version could not be started.") + "\n" + problem;
    }

    logUpdate(problem);
    FS::deletePath(release);
    if (!backup.isEmpty()) {
        FS::deletePath(backup);
    }
    FS::deletePath(FS::PathCombine(m_dataPath, ".prism_launcher_update.lock"));
    giveUp(tr("Update Failed"), tr("The update was not installed. The launcher has not been changed.\n\n%1").arg(problem));
}

// Copies the installed version into a new folder beside it, named by `backup`
// as soon as it exists. Returns what went wrong.
QString PrismUpdaterApp::backupAppDir(const QString& release, QString& backup)
{
    // What this version lists, and anything else that the new one would replace.
    auto files = InstallFiles::listed(m_rootPath);
    if (files.isEmpty()) {
        logUpdate("manifest.txt empty or missing. Backing up the files that the new version replaces.");
    }
    QSet<QString> known;
    for (const auto& name : files) {
        known.insert(InstallFiles::key(name));
    }
    for (const auto& name : InstallFiles::listed(release)) {
        if (!known.contains(InstallFiles::key(name))) {
            files << name;
        }
    }
    files.removeIf([this](const QString& name) { return !QFileInfo(InstallFiles::at(m_rootPath, name)).isFile(); });

    static const QRegularExpression s_replaceRegex("[" + QRegularExpression::escape("\\/:*?\"<>|") + "]");
    const auto wanted = FS::PathCombine(
        m_rootPath, QStringLiteral("backup_") + QString(m_prismVersion).replace(s_replaceRegex, QString("_")) + "-" + m_prismGitCommit);
    // An older one may be the only good copy of a program that a failed update left behind.
    backup = wanted;
    for (int i = 2; QFileInfo::exists(backup); ++i) {
        backup = QString("%1-%2").arg(wanted).arg(i);
    }
    logUpdate(tr("Backing up %1 files of %2 to %3").arg(files.length()).arg(m_rootPath, backup));
    // Has that name only once it is complete; the launcher removes one that was cut off.
    const auto complete = backup;
    backup += ".partial";
    FS::deletePath(backup);
    if (!FS::ensureFolderPathExists(backup)) {
        return tr("The folder %1 could not be created. The launcher's folder may be read-only.").arg(QDir::toNativeSeparators(backup));
    }

    LauncherSkin::Progress progress(tr("Backing up the current version"), static_cast<int>(files.length()) + 1);
    showProgress(progress);
    QString failed;
    bool named = false;
    inBackground([&, step = counting(progress)] {
        for (const auto& name : files) {
            step();
            const auto installed = InstallFiles::at(m_rootPath, name);
            if (!InstallFiles::patiently([&] { return InstallFiles::copy(installed, InstallFiles::at(backup, name)); })) {
                failed = name;
                return;
            }
        }
        failed = InstallFiles::flush(backup, files);
        named = failed.isEmpty() && InstallFiles::patiently([&] { return QDir().rename(backup, complete); }, 40);
    });
    if (!failed.isEmpty()) {
        return tr("%1 could not be copied to %2. The disk may be full.").arg(failed, QDir::toNativeSeparators(backup));
    }
    if (!named) {
        return tr("The folder %1 could not be created. The launcher's folder may be read-only.").arg(QDir::toNativeSeparators(complete));
    }
    backup = complete;
    return {};
}

// Unpacks the package into the emptied `folder` and compares every file with
// the archive, whose checksums are tested on the way. Returns what went wrong.
QString PrismUpdaterApp::unpackArchive(const QString& archive, const QString& folder)
{
    FS::deletePath(folder);
    FS::ensureFolderPathExists(folder);
    const auto extracted = MMCZip::extractDir(archive, folder);
    if (!extracted) {
        return tr("The download could not be unpacked to %1. The disk may be full.").arg(QDir::toNativeSeparators(folder)) + "\n" +
               extracted.error();
    }
    logUpdate(tr("Extracted %1 files to %2").arg(extracted->length()).arg(folder));

    QSet<QString> good;
    const auto compared = MMCZip::ArchiveReader(archive).parse([&](MMCZip::ArchiveReader::File* packed) -> Result<> {
        if (!packed->isFile()) {
            return packed->skip();
        }
        const auto name = QDir::cleanPath(packed->filename());
        TRY_INTO(const auto data, packed->readAll())
        QFile file(InstallFiles::at(folder, name));
        if (!file.open(QIODevice::ReadOnly) || file.readAll() != data) {
            return std::unexpected{ tr("%1 was not unpacked correctly.").arg(name) };
        }
        good.insert(InstallFiles::key(name));
        return {};
    });
    if (!compared) {
        return compared.error();
    }
    const auto files = InstallFiles::listed(folder);
    if (const auto missing = missingFile(folder, files); !missing.isEmpty()) {
        return missing;
    }
    for (const auto& name : files) {
        if (!good.contains(InstallFiles::key(name))) {
            return tr("%1 was not unpacked correctly.").arg(name);
        }
    }
    // An update that a power cut interrupts goes on with these files later.
    const auto failed = InstallFiles::flush(folder, files);
    return failed.isEmpty() ? QString() : tr("%1 was not unpacked correctly.").arg(failed);
}

bool PrismUpdaterApp::loadPrismVersionFromExe(const QString& exePath)
{
    QProcess proc = QProcess();
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.setReadChannel(QProcess::StandardOutput);
    proc.start(exePath, { "--version" });
    // Without an answer this updater's own version counts: both come in one package.
    if (!proc.waitForStarted(5000) || !proc.waitForFinished(5000)) {
        qWarning() << "The launcher did not tell its version:" << proc.errorString();
        proc.kill();
        return false;
    }
    auto out = proc.readAllStandardOutput();
    auto lines = out.split('\n');
    lines.removeAll("");
    if (lines.length() < 2) {
        return false;
    }
    if (lines.length() > 2) {
        auto line1 = lines.takeLast();
        auto line2 = lines.takeLast();
        lines = { line2, line1 };
    }
    auto first = lines.takeFirst();
    auto firstParts = first.split(' ');
    if (firstParts.length() < 2) {
        return false;
    }
    m_prismBinaryName = firstParts.takeFirst();
    auto version = firstParts.takeFirst().trimmed();
    m_prismVersion = version;
    if (version.contains('-')) {
        auto index = version.indexOf('-');
        m_prsimVersionChannel = version.mid(index + 1);
        version = version.left(index);
    } else {
        m_prsimVersionChannel = "stable";
    }
    auto versionParts = version.split('.');
    if (versionParts.length() < 2) {
        return false;
    }
    m_prismVersionMajor = versionParts.takeFirst().toInt();
    m_prismVersionMinor = versionParts.takeFirst().toInt();
    if (!versionParts.isEmpty()) {
        m_prismVersionPatch = versionParts.takeFirst().toInt();
    } else {
        m_prismVersionPatch = 0;
    }
    m_prismGitCommit = lines.takeFirst().simplified();
    return true;
}

void PrismUpdaterApp::loadReleaseList()
{
    auto githubRepo = m_prismRepoUrl;
    if (githubRepo.host() != "github.com") {
        fail("updating from a non github url is not supported");
        return;
    }

    auto pathParts = githubRepo.path().split('/');
    pathParts.removeFirst();  // empty segment from leading /
    auto repoOwner = pathParts.takeFirst();
    auto repoName = pathParts.takeFirst();
    auto apiUrl = QString("https://api.github.com/repos/%1/%2/releases").arg(repoOwner, repoName);

    qDebug() << "Fetching release list from" << apiUrl;

    downloadReleasePage(apiUrl, 1);
}

void PrismUpdaterApp::downloadReleasePage(const QString& apiUrl, int page)
{
    int perPage = 30;
    auto pageUrl = QString("%1?per_page=%2&page=%3").arg(apiUrl).arg(QString::number(perPage)).arg(QString::number(page));
    auto [download, response] = Net::Request::makeByteArray(pageUrl);
    download->setNetwork(m_network.get());
    m_currentUrl = pageUrl;

    auto githubApiHeaders = std::make_unique<Net::RawHeaderProxy>();
    githubApiHeaders->addHeaders({
        { .headerName = "Accept", .headerValue = "application/vnd.github+json" },
        { .headerName = "X-GitHub-Api-Version", .headerValue = "2022-11-28" },
    });
    download->addHeaderProxy(std::move(githubApiHeaders));

    connect(download.get(), &Net::Request::succeeded, this, [this, response, perPage, apiUrl, page]() {
        auto numFound = parseReleasePage(response);
        if (!numFound) {
            auto errMsg = QString("Failed to parse releases from github: %1\n%2")
                              .arg(numFound.error())
                              .arg(QString::fromStdString(response->toStdString()));
            fail(errMsg);
        } else if (!(numFound.value() < perPage)) {  // there may be more, fetch next page
            downloadReleasePage(apiUrl, page + 1);
        } else {
            run();
        }
    });
    connect(download.get(), &Net::Request::failed, this, &PrismUpdaterApp::downloadError);

    m_currentTask.reset(download);
    connect(download.get(), &Net::Request::finished, this,
            [this]() { qDebug() << "Download" << m_currentTask->getUid().toString() << "finished"; });

    QCoreApplication::processEvents();

    QMetaObject::invokeMethod(download.get(), &Task::start, Qt::QueuedConnection);
}

Result<int> PrismUpdaterApp::parseReleasePage(const QByteArray* response)
{
    if (response->isEmpty()) {  // empty page
        return 0;
    }
    int numReleases = 0;
    TRY_INTO(const auto& doc, Json::requireArray(*response))
    auto toDate = [](const QString& v) -> Result<QDateTime> { return QDateTime::fromString(v, Qt::ISODate); };
    for (auto releaseJson : doc) {
        TRY_INTO(const auto& obj, Json::requireObject(releaseJson))

        GitHubRelease release = {};
        TRY_INTO(release.id, Json::requireInteger(obj, "id"))
        release.name = obj["name"].toString();
        TRY_INTO(release.tag_name, Json::requireString(obj, "tag_name"))
        TRY_INTO(release.created_at, Json::requireString(obj, "created_at").and_then(toDate))
        release.published_at = QDateTime::fromString(obj["published_at"].toString(), Qt::ISODate);
        TRY_INTO(release.draft, Json::requireBoolean(obj, "draft"))
        TRY_INTO(release.prerelease, Json::requireBoolean(obj, "prerelease"))
        release.body = obj["body"].toString();
        release.version = Version(release.tag_name);

        TRY_INTO(const auto& releaseAssetsObj, Json::requireArray(obj, "assets"))
        for (auto assetJson : releaseAssetsObj) {
            TRY_INTO(const auto& assetObj, Json::requireObject(assetJson))
            GitHubReleaseAsset asset = {};
            TRY_INTO(asset.id, Json::requireInteger(assetObj, "id"))
            TRY_INTO(asset.name, Json::requireString(assetObj, "name"))
            asset.label = assetObj["label"].toString();
            TRY_INTO(asset.content_type, Json::requireString(assetObj, "content_type"))
            TRY_INTO(asset.size, Json::requireInteger(assetObj, "size"))
            asset.digest = assetObj["digest"].toString();
            TRY_INTO(asset.created_at, Json::requireString(assetObj, "created_at").and_then(toDate))
            TRY_INTO(asset.updated_at, Json::requireString(assetObj, "updated_at").and_then(toDate))
            TRY_INTO(asset.browser_download_url, Json::requireString(assetObj, "browser_download_url"))
            release.assets.append(asset);
        }
        m_releases.append(release);
        numReleases++;
    }
    return numReleases;
}

GitHubRelease PrismUpdaterApp::getLatestRelease()
{
    GitHubRelease latest;
    for (const auto& release : m_releases) {
        if (release.draft) {
            continue;
        }
        if (release.prerelease && !m_allowPreRelease) {
            continue;
        }
        if (!latest.isValid() || (release.version > latest.version)) {
            latest = release;
        }
    }
    return latest;
}

bool PrismUpdaterApp::needUpdate(const GitHubRelease& release) const
{
    auto currentVer = Version(QString("%1.%2.%3").arg(m_prismVersionMajor).arg(m_prismVersionMinor).arg(m_prismVersionPatch));
    return currentVer < release.version;
}

void PrismUpdaterApp::downloadError(const QString& reason)
{
    fail(QString("Network request Failed: %1 with reason %2").arg(m_currentUrl).arg(reason));
}
