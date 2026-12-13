// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// Windows: gets the files of the Apple-style font (InterfaceFont.h) when the
// switch is turned on and the program has no fonts folder. The packages leave
// the fonts out (package_windows.ps1); they are one zip, attached to a release
// of the launcher's repository, with both licenses in it.
//
// The zip stays in memory until its SHA-256 matches, is unpacked into a folder
// of its own beside the program, and only then moved to fonts/. The two files
// InterfaceFont::available() looks for include the last one moved, so an
// interrupted install counts as none. New files: pack them again under a new
// name (VitraLauncher-Fonts-2.zip) and change url and sha256 here; launchers
// already out keep asking for the old one, so never replace or delete it.
#include <QCryptographicHash>
#include <QDebug>
#include <QDir>
#include <QNetworkAccessManager>
#include "FileSystem.h"
#include "InterfaceFont.h"
#include "MMCZip.h"
#include "PgTranslate.h"
#include "net/ChecksumValidator.h"
#include "net/NetJob.h"
#include "net/Request.h"
#include "tasks/Task.h"

class InterfaceFontInstallTask final : public Task {
public:
    static constexpr auto url = "https://github.com/Davizcbia/Vitra-Launcher/releases/download/1.4.1/VitraLauncher-Fonts-1.zip";
    static constexpr auto sha256 = "83c5a8128843d1608b38fe743f25cb377bdca9a73dfba56a432bf85deb34cd1b";
    static constexpr int megabytes = 12;

    explicit InterfaceFontInstallTask(QNetworkAccessManager *network) : m_network(network) {}
    bool canAbort()const override {return m_job && m_job->canAbort();}
    bool abort()override {return m_job && m_job->abort();}

protected:
    void executeTask()override {
        // Before the download: is there any point in it?
        discard();
        const bool writable=QDir().mkpath(staging());
        discard();
        if(!writable){emitFailed(notSaved());return;}

        auto [request,response]=Net::Request::makeByteArray(QUrl(QString::fromLatin1(url)));
        request->addValidator(new Net::ChecksumValidator(QCryptographicHash::Sha256,QString::fromLatin1(sha256)));
        connect(request.get(),&Task::failed,this,[this](const QString &reason){m_reason=reason;});
        m_job=makeShared<NetJob>(QStringLiteral("Interface font"),m_network);
        m_job->setAskRetry(false); // the settings row says what went wrong, not a dialog
        m_job->addNetAction(request);
        // The request's bytes; the job also counts its requests as progress.
        connect(request.get(),&Task::progress,this,&InterfaceFontInstallTask::setProgress);
        connect(m_job.get(),&Task::aborted,this,&InterfaceFontInstallTask::emitAborted);
        connect(m_job.get(),&Task::failed,this,[this]{
            qWarning()<<"Interface font: download failed:"<<m_reason;
            emitFailed(m_reason.startsWith(QLatin1String("Checksum mismatch"))
                ?pgTr("The downloaded font was damaged and has been discarded. Turn the switch on to try again.")
                :pgTr("The font could not be downloaded. Check your network connection, then turn the switch on again."));
        });
        // response belongs to the request, which the job keeps.
        connect(m_job.get(),&Task::succeeded,this,[this,response=response]{
            const bool installed=install(*response);
            discard();
            if(installed)emitSucceeded();else emitFailed(notSaved());
        });
        m_job->start();
    }
private:
    static QString notSaved(){return pgTr("The font could not be saved. The launcher's folder may be read-only, or the disk may be full.");}
    static QString staging(){return QCoreApplication::applicationDirPath()+QStringLiteral("/fonts.download");}
    static void discard(){QDir(staging()).removeRecursively();}

    static bool install(const QByteArray &zip) {
        const QDir from(staging()+QStringLiteral("/files"));
        const QString archive=staging()+QStringLiteral("/fonts.zip");
        if(!from.mkpath(QStringLiteral(".")))return false;
        if(const auto written=FS::write(archive,zip);!written) {
            qWarning()<<"Interface font:"<<written.error();return false;
        }
        if(const auto unpacked=MMCZip::extractDir(archive,from.absolutePath());!unpacked) {
            qWarning()<<"Interface font:"<<unpacked.error();return false;
        }
        // Licenses first, Inter-Regular.ttf last (see the top of the file).
        QStringList names=InterfaceFont::files();
        std::reverse(names.begin(),names.end());
        names=InterfaceFont::licenses()+names;
        for(const auto &name:names)if(!from.exists(name)){qWarning()<<"Interface font: not in the download:"<<name;return false;}

        const QDir to(InterfaceFont::path({}));
        const bool created=!to.exists();
        if(!to.mkpath(QStringLiteral(".")))return false;
        QStringList moved;
        for(const auto &name:names) {
            QFile file(from.filePath(name));
            if((!to.exists(name) || QFile::remove(to.filePath(name))) && file.rename(to.filePath(name))){moved<<name;continue;}
            qWarning()<<"Interface font: could not save"<<to.filePath(name)<<file.errorString();
            for(const auto &done:moved)QFile::remove(to.filePath(done));
            if(created)QDir().rmdir(to.absolutePath());
            return false;
        }
        return true;
    }
    QNetworkAccessManager *m_network;
    NetJob::Ptr m_job;
    QString m_reason;
};
