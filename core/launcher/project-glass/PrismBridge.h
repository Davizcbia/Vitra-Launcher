// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QIcon>
#include <QGuiApplication>
#include <QTimer>
#include <QUuid>
#include <QStandardPaths>
#include <QSet>
#include <atomic>
#include <QVariantList>
#include <QDesktopServices>
#include <QUrl>
#include <QUrlQuery>
#include <QFileInfo>
#include <QDir>
#include <QRegularExpression>
#include <QInputDialog>
#include <QSettings>
#include "PlayLog.h"
#include "PlayStats.h"
#ifdef Q_OS_WIN
#include "InterfaceFont.h"
#include "InterfaceFontInstall.h"
#endif
#include "AppIcon.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/auth/MinecraftAccount.h"
#include "Application.h"
#include "ui/LauncherSkin.h"
#include "ui/dialogs/MSALoginDialog.h"
#include "minecraft/VanillaInstanceCreationTask.h"
#include "meta/Version.h"
#include "ModrinthInstallTask.h"
#include "BatchInstall.h"
#include "ResourceUpdates.h"
#include "PgTranslate.h"
#include "MemoryOptimizer.h"
#include "LaunchDiagnosis.h"
#include "Taskbar.h"
#include "Album.h"
#include "ModScan.h"
#include "WorldBackups.h"
#include "InputMode.h"
#include "LaunchPins.h"
#include "ForeignInstances.h"
#include "HardwareInfo.h"
#include "GraphicsPreference.h"
#include <QCryptographicHash>
#include <QSaveFile>
#include "ModpackDrop.h"
#include "DownloadSourceProbe.h"
#include "InstanceBackground.h"
#include "CardStore.h"
#include "InstanceCopyTask.h"
#include "minecraft/ShortcutUtils.h"
#include "ModpackArtwork.h"
#include "FileSystem.h"
#include <QElapsedTimer>
#include <QTemporaryFile>
#include <QTranslator>
#include "InterfaceScale.h"
#include <QThread>
#include <functional>
#include "InstanceEditorFiles.h"
#include "minecraft/mod/Resource.h"
#include <QFileSystemWatcher>
#include <QProcess>
#include <QApplication>
#include <QClipboard>
#include <QBuffer>
#include <QHash>
#include <QPainter>
#include <qrencode.h>
#include "minecraft/mod/tasks/LocalModParseTask.h"
#include "InstanceImportTask.h"
#include "modplatform/modrinth/ModrinthAPI.h"
#include "modplatform/modrinth/ModrinthPackIndex.h"
#include "modplatform/flame/FlameModIndex.h"
#include <QJsonObject>
#include <QJsonDocument>
#include <QJsonArray>
#include <QFile>
#include <QPointer>
#include "settings/Setting.h"
#include "settings/SettingsObject.h"
#include "InstanceList.h"
#include "minecraft/MinecraftInstance.h"
#include "java/JavaInstallList.h"
#include "java/JavaInstall.h"
#include "updater/ExternalUpdater.h"
#ifndef Q_OS_MACOS
#include "updater/PrismExternalUpdater.h"
#endif
#include "launch/LaunchTask.h"
#include "BuildConfig.h"
#include <QFontDatabase>
#include "ScreenColorPicker.h"
#include "translations/TranslationsModel.h"
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif
#include "minecraft/PackProfile.h"

// Compatibility context name for the accepted QML frontend. No external process.
class PrismBridge final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap editorDetails READ editorDetails NOTIFY editorDetailsChanged)
    Q_PROPERTY(QString editorInstanceKey READ editorInstanceKey NOTIFY editorDetailsChanged)
    // The end of latest.log (refreshEditorLog): apart from the details, which a running game would rebuild each second.
    Q_PROPERTY(QString editorLog READ editorLog NOTIFY editorLogChanged)
    Q_PROPERTY(bool installing READ installing NOTIFY changed)
    Q_PROPERTY(double installProgress READ installProgress NOTIFY changed)
    // Several downloads for one instance at once (BatchInstall.h): the rows stay after its end.
    Q_PROPERTY(QVariantList batchRows READ batchRows NOTIFY batchChanged)
    Q_PROPERTY(bool batchRunning READ batchRunning NOTIFY batchChanged)
    Q_PROPERTY(QString batchInstance READ batchInstance NOTIFY batchChanged)
    Q_PROPERTY(bool batchWaits READ batchWaits NOTIFY batchChanged)
    Q_PROPERTY(bool batchPlacing READ batchPlacing NOTIFY batchChanged)
    Q_PROPERTY(QString batchMissing READ batchMissing NOTIFY batchChanged)
    // What an instance's mods need for another version of the game (checkUpgrade): { game, busy, status, error,
    // newer, fits, missing: [name], unknown: [name] }.
    Q_PROPERTY(QVariantMap upgradeCheck READ upgradeCheck NOTIFY upgradeChanged)
    Q_PROPERTY(bool importingLocalPack READ importingLocalPack NOTIFY changed)
    Q_PROPERTY(bool canCancelInstall READ canCancelInstall NOTIFY changed)
    Q_PROPERTY(QVariantList savedAccounts READ savedAccounts NOTIFY changed)
    Q_PROPERTY(QString currentAccountName READ currentAccountName NOTIFY changed)
    Q_PROPERTY(bool signingIn READ signingIn NOTIFY changed)
    Q_PROPERTY(QString loginQr READ loginQr NOTIFY changed)
    Q_PROPERTY(QString loginCode READ loginCode NOTIFY changed)
    Q_PROPERTY(QString loginUrl READ loginUrl NOTIFY changed)
    Q_PROPERTY(bool offlineMode READ offlineMode NOTIFY changed)
    Q_PROPERTY(QString offlineName READ offlineName NOTIFY changed)
    Q_PROPERTY(QString executable READ executable NOTIFY changed)
    Q_PROPERTY(QString dataRoot READ dataRoot NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantList instances READ instances NOTIFY instancesChanged)
    // Bumped when the interface language changes; QML's tr() reads it so its
    // bindings re-evaluate.
    Q_PROPERTY(int languageRevision READ languageRevision NOTIFY languageChanged)
    Q_PROPERTY(bool memoryOptimizerAvailable READ memoryOptimizerAvailable CONSTANT)
    Q_PROPERTY(bool optimizingMemory READ optimizingMemory NOTIFY changed)
    Q_PROPERTY(bool backingUpWorlds READ backingUpWorlds NOTIFY changed)
    Q_PROPERTY(bool interfaceFontInstalling READ interfaceFontInstalling NOTIFY interfaceFontChanged)
    Q_PROPERTY(double interfaceFontProgress READ interfaceFontProgress NOTIFY interfaceFontChanged)
    Q_PROPERTY(QString interfaceFontError READ interfaceFontError NOTIFY interfaceFontChanged)
    Q_PROPERTY(QString availableUpdate READ availableUpdate NOTIFY updateStateChanged)
    Q_PROPERTY(bool checkingUpdates READ checkingUpdates NOTIFY updateStateChanged)
    // Instance editor: newer releases of installed mods / packs.
    // A modal QWidget dialog is open: the window dims itself as under its own sheets.
    Q_PROPERTY(bool dialogOpen READ dialogOpen NOTIFY dialogOpenChanged)
    Q_PROPERTY(bool checkingResourceUpdates READ checkingResourceUpdates NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QString resourceUpdateStatus READ resourceUpdateStatus NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QVariantList resourceUpdates READ resourceUpdates NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QString resourceUpdateBucket READ resourceUpdateBucket NOTIFY resourceUpdatesChanged)
public:
    explicit PrismBridge(Application *app):QObject(app),m_app(app),m_cards(new CardStore(this)){
        app->setProperty("projectGlassAuthBridge",QVariant::fromValue(static_cast<QObject *>(this)));
        applyInterfaceLanguage(m_app->settings()->get("Language").toString());
        // "Automatic" download source: measure once per session, a few seconds
        // after start so it does not compete with the interface loading.
        if(m_app->settings()->get("DownloadMirror").toInt()==Net::DownloadMirror::Automatic)
            QTimer::singleShot(3000,this,[this]{testDownloadSources();});
        connect(app,&Application::projectGlassLaunchFailed,this,&PrismBridge::launchFailed);
        connect(app,&Application::projectGlassLaunchEnded,this,&PrismBridge::launchEnded);
        connect(app,&Application::projectGlassLaunchAborted,this,&PrismBridge::launchAborted);
        connect(app,&Application::projectGlassLaunchStatus,this,[this](const QString &status){m_status=status;changedSoon();});
        // Asked for before the interface is there: frontendReady() takes them.
        connect(app,&Application::projectGlassLaunchRequested,this,[this](const QString &id,const QString &server,const QString &world){
            if(!m_frontendReady){m_app->m_instanceIdToLaunch=id;m_app->m_serverToJoin=server;m_app->m_worldToJoin=world;return;}
            const QString place=server.isEmpty()?world:server;
            emit launchRequested("prism:"+id,place.isEmpty()?QVariantMap():QVariantMap{{"kind",server.isEmpty()?"world":"server"},{"place",place}});
        });
        connect(app,&Application::projectGlassImportRequested,this,[this](const QUrl &file){
            if(m_frontendReady)emit packRequested(file);else m_app->m_urlsToImport.append(file);
        });
        m_changedSoon=new QTimer(this);m_changedSoon->setSingleShot(true);m_changedSoon->setInterval(100);
        connect(m_changedSoon,&QTimer::timeout,this,&PrismBridge::changed);
        connect(this,&PrismBridge::changed,m_changedSoon,&QTimer::stop);
        {const QSettings prefs("ProjectGlass","CoreAccount");m_offlineMode=prefs.value("offlineMode",false).toBool();m_offlineName=prefs.value("offlineName","Player").toString();}
        m_editorWatcher=new QFileSystemWatcher(this);
        m_editorReload=new QTimer(this);m_editorReload->setInterval(120);m_editorReload->setSingleShot(true);
        connect(m_editorReload,&QTimer::timeout,this,&PrismBridge::refreshEditor);
        connect(m_editorWatcher,&QFileSystemWatcher::directoryChanged,this,&PrismBridge::queueEditorReload);
        connect(m_editorWatcher,&QFileSystemWatcher::fileChanged,this,&PrismBridge::queueEditorReload);
        m_modParser=new QTimer(this);m_modParser->setInterval(0);
        connect(m_modParser,&QTimer::timeout,this,&PrismBridge::parseQueuedMods);
        m_refreshSoon=new QTimer(this);m_refreshSoon->setSingleShot(true);m_refreshSoon->setInterval(0);
        connect(m_refreshSoon,&QTimer::timeout,this,&PrismBridge::refresh);
        // The mod scan cache of earlier sessions (ModScan::saveCache).
        {QFile cacheFile(scanCachePath());if(cacheFile.open(QIODevice::ReadOnly))m_scanCache=ModScan::loadCache(cacheFile.readAll());}
        m_scanCacheSave=new QTimer(this);m_scanCacheSave->setSingleShot(true);m_scanCacheSave->setInterval(3000);
        connect(m_scanCacheSave,&QTimer::timeout,this,[this]{
            QSaveFile out(scanCachePath());
            if(out.open(QIODevice::WriteOnly)){out.write(ModScan::saveCache(m_scanCache));out.commit();}
        });
        // Development: VITRA_DEMO_SHEET=check|missing|java|memory|mixin|graphics|duplicate opens that
        // sheet with sample data for an instance that does not exist, so no fix can touch real files.
        if(const QString demo=qEnvironmentVariable("VITRA_DEMO_SHEET");!demo.isEmpty())
            QTimer::singleShot(4000,this,[this,demo]{showDemoSheet(demo);});
        // While a game runs its play time grows, by the 36 s the cards show. Everything else announces itself.
        m_playTime=new QTimer(this);m_playTime->setInterval(10000);
        connect(m_playTime,&QTimer::timeout,this,&PrismBridge::refresh);
        connect(app,&QGuiApplication::applicationStateChanged,this,[this](Qt::ApplicationState state){
            if(state==Qt::ApplicationActive)refreshSoon(); // Files changed by hand meanwhile.
        });
        connect(app,&Application::projectGlassUpdaterReady,this,&PrismBridge::watchUpdater);
        watchUpdater();
        // Played with a launcher that then went away: entered now, a minute short at the most.
        for(const auto &session:PlayLog::instance().recover())
            m_recoveredTime[session.instance]+=session.seconds;
        const auto accountsChanged=[this]{refreshSoon();emit changed();};
        connect(app->accounts(),&AccountList::listChanged,this,accountsChanged);
        connect(app->accounts(),&AccountList::defaultAccountChanged,this,accountsChanged);
        m_icons=new ModpackArtwork::Icons(app->network(),[app]{return app->getFlameAPIKey();},m_cards,this);
        refreshWith(app->instances());
        connect(app->instances(),&InstanceList::instanceSelectRequest,this,[this](const QString &id){m_pendingInstance="prism:"+id;refreshSoon();});
        refresh();
    }
    // Threads may be at work on worlds or mods: they stop between two files, and what they left half done is removed.
    ~PrismBridge()override{
        *m_closing=true;
        for(auto *worker:std::as_const(m_workers))if(worker->wait(10000))delete worker;
    }
    // Called once the interface is up: --launch and modpack files of the command line.
    Q_INVOKABLE void frontendReady(){if(!m_frontendReady){m_frontendReady=true;m_app->runCommandLine();finishCutOffUpdates();}}
    bool offlineMode()const{return m_offlineMode;}
    QString offlineName()const{return m_offlineName;}
    Q_INVOKABLE void setOfflineMode(bool enabled){
        m_offlineMode=enabled;if(!InputMode::dry())QSettings("ProjectGlass","CoreAccount").setValue("offlineMode",enabled); // Tests leave the user's choice alone.
        m_status=enabled?pgTr("Offline profile selected · ")+offlineName():pgTr("Microsoft account mode selected");emit changed();
    }
    Q_INVOKABLE bool renameOffline(const QString &value){
        const auto name=value.trimmed();
        if(!QRegularExpression("^[A-Za-z0-9_]{3,16}$").match(name).hasMatch()){
            m_status=pgTr("Name must contain 3–16 letters, digits or underscores");emit changed();return false;
        }
        m_offlineName=name;if(!InputMode::dry())QSettings("ProjectGlass","CoreAccount").setValue("offlineName",name);emit changed();return true;
    }
    Q_INVOKABLE void useMicrosoft(){signIn();}
    QString executable()const{return pgTr("Built-in Prism core");}
    QString dataRoot()const{return m_app->dataRoot();}
    QString status()const{return m_status;}
    QVariantList instances()const{return m_instances;}
    Q_INVOKABLE void configure(QString,QString root){
        if(QDir::cleanPath(root)!=QDir::cleanPath(dataRoot())){m_status=pgTr("Data folder is fixed for this session. Restart with --dir <folder> to change it.");emit changed();return;}
        refresh();
    }
    Q_INVOKABLE void refresh(){
        if(m_app->status()!=Application::Initialized || !m_app->instances())return;
        QVariantList rows;QHash<QString,QString> roots;bool playing=false;
        for(int i=0;i<m_app->instances()->count();++i){
            auto *instance=m_app->instances()->at(i);
            connect(instance,&BaseInstance::runningStatusChanged,this,&PrismBridge::refreshSoon,Qt::UniqueConnection);
            if(auto *profile=instance->getPackProfile())refreshWith(profile); // Its versions, once it is loaded.
            playing=playing||instance->isRunning();
            if(const qint64 seconds=m_recoveredTime.take(instance->uuid());seconds>0){
                instance->settings()->set("totalTimePlayed",qint64(instance->totalTimePlayed())+seconds);
                instance->settings()->set("lastTimePlayed",seconds);
            }
            const auto [game,loader]=gameAndLoader(instance);
            roots.insert("prism:"+instance->id(),instance->instanceRoot());
            rows.append(QVariantMap{{"key","prism:"+instance->id()},{"coverKey",loader.isEmpty()?QString("vanilla"):loader.toLower()},{"label",instance->name()},{"version",(loader.isEmpty()?QString("Minecraft"):loader)+" "+game},{"hours",qRound(instance->totalTimePlayed()/36.0)/100.0},{"launches",instance->launchCount()},{"installed",true},{"lastPlayed",false},{"running",instance->isRunning()}});
        }
        if(playing!=m_playTime->isActive()){if(playing)m_playTime->start();else m_playTime->stop();}
        const bool changedRows=rows!=m_instances;m_instances=rows;const QString oldStatus=m_status;
        m_cards->sync(roots);
        if(m_status.isEmpty())m_status=pgTr("Built-in core ready · %1 instances").arg(rows.size());
        auto account=m_app->accounts()->defaultAccount();
        if(account && !account->accountData()->msaClientID.isEmpty() && account->accountData()->msaClientID!=m_app->getMSAClientID()
           && (m_status.startsWith(pgTr("Built-in core ready · %1 instances").section("%1",0,0))
               || m_status==pgTr("Microsoft account mode selected")))
            m_status=pgTr("Microsoft account needs sign-in again: launcher client ID changed. Open Accounts and add the account again.");
        if(changedRows)emit instancesChanged();
        if(changedRows || m_status!=oldStatus)emit changed();
        if(!m_pendingInstance.isEmpty()) {
            for(const auto &row:rows)if(row.toMap().value("key").toString()==m_pendingInstance) {
                const auto key=m_pendingInstance;m_pendingInstance.clear();
                if(!m_copySource.isEmpty() && key!=m_copySource)emit instanceCopied(m_copySource,key);
                emit instanceReady(key);
                applyPendingArtwork(key);
                if(m_sharedCreating){m_sharedKey=key;reportSharedInstance();}
                break;
            }
        }
    }
    CardStore *cards()const{return m_cards;}
    // The instances there are, by uuid (PlayStats).
    QHash<QString,PlayStats::Known> knownInstances()const{
        QHash<QString,PlayStats::Known> known;
        for(int i=0;m_app->instances() && i<m_app->instances()->count();++i){const auto *instance=m_app->instances()->at(i);known.insert(instance->uuid(),{"prism:"+instance->id(),instance->name()});}
        return known;
    }
    // Copies of installed instances with everything in them except the play time.
    Q_INVOKABLE void duplicateInstances(const QStringList &keys){
        if(installing()){m_status=pgTr("Finish the current installation before importing.");emit changed();emit notice(pgTr("Duplicate"),m_status,false);return;}
        m_copyQueue=keys;copyNext(true);
    }
    // Moves an instance to the recycle bin. False, with the reason as the status, when it
    // cannot go there; it is never deleted for good.
    Q_INVOKABLE bool trashInstance(const QString &key){
        auto refuse=[this](const QString &reason){m_status=reason;emit changed();return false;};
        auto *instance=lookup(key);
        if(!instance)return refuse(pgTr("Instance unavailable. Refresh the list."));
        if(instance->isRunning() || m_busy.contains(key) || m_worldsKey==key || m_copyQueue.contains(key) || (installing() && (m_installInstance==key || m_copySource==key)))return refuse(pgTr("Instance is running or busy."));
        if(const auto linked=m_app->instances()->getLinkedInstancesById(instance->id());!linked.isEmpty())
            return refuse(pgTr("Other instances use files of this one: %1").arg(linked.join(", ")));
        // Watched folders are open folders, which Windows does not move.
        const bool edited=m_editorKey==key;if(edited)watchInstance({});
        const auto name=instance->name();
        if(!m_app->instances()->trashInstance(instance->id())) {
            if(edited)watchInstance(key); // Still there, and its editor may still be open.
            return refuse(pgTr("Could not move the instance to the Recycle Bin. Close the programs that use its files and try again."));
        }
        m_status=pgTr("Moved to the Recycle Bin: %1").arg(name);
        refreshSoon();emit changed();return true;
    }
    // A shortcut on the desktop that starts the instance.
    Q_INVOKABLE void createShortcut(const QString &key){
        auto *instance=lookup(key);if(!instance)return;
        ShortcutUtils::Shortcut shortcut{instance,instance->name(),pgTr("instance")};
        shortcut.target=ShortcutTarget::Desktop;
        ShortcutUtils::createInstanceShortcutOnDesktop(shortcut);
    }
    // target: a world or a server to go into at once, {kind: "world" or "server", place: its folder or address}.
    Q_INVOKABLE bool launch(const QString &key,const QVariantMap &target={}){
        if(installing() && key==m_installInstance){m_status=pgTr("Wait for this instance’s installation to finish.");emit changed();return false;}
        if(m_offlineMode)return launchOffline(key,m_offlineName,target);
        if(!lookup(key)){m_status=pgTr("Instance unavailable. Refresh the list.");emit changed();return false;}
        return beginLaunch(key,[this,key,target]{return launchNow(key,target);});
    }
    // Prism asks first; the launch then ends as cancelled (launchAborted), without a crash sheet.
    Q_INVOKABLE void killInstance(const QString &key){if(auto *instance=lookup(key);instance && instance->isRunning())m_app->kill(instance);}
    // ---- Settings › Memory: optimize memory (Windows) ----
    bool memoryOptimizerAvailable()const{return MemoryOptimizer::supported();}
    bool optimizingMemory()const{return m_optimizingMemory;}
    Q_INVOKABLE void setOptimizeBeforeLaunch(bool on){m_optimizeBeforeLaunch=on;}
    // Optimize Now: the full optimization, through an elevated helper (UAC).
    Q_INVOKABLE void optimizeMemory(){if(!m_optimizingMemory)runMemoryOptimization(true,{});}
private:
    // Runs `work` on a thread of its own, then `done` here. The destructor waits only so long,
    // so `work` must own what it uses; long ones ask `closing` whether to stop.
    void inBackground(std::function<void()> work,std::function<void()> done){
        auto *worker=QThread::create(std::move(work));m_workers.insert(worker);
        connect(worker,&QThread::finished,this,[this,worker,done=std::move(done)]{m_workers.remove(worker);worker->deleteLater();done();});
        worker->start();
    }
    std::function<bool()> closing()const{return [flag=m_closing]{return flag->load();};}
    // For status and progress of a running task, which can come hundreds of times a second.
    void changedSoon(){if(!m_changedSoon->isActive())m_changedSoon->start();}
    void refreshSoon(){m_refreshSoon->start();}
    void refreshWith(const QAbstractItemModel *model){
        connect(model,&QAbstractItemModel::rowsInserted,this,&PrismBridge::refreshSoon,Qt::UniqueConnection);
        connect(model,&QAbstractItemModel::rowsRemoved,this,&PrismBridge::refreshSoon,Qt::UniqueConnection);
        connect(model,&QAbstractItemModel::modelReset,this,&PrismBridge::refreshSoon,Qt::UniqueConnection);
        connect(model,&QAbstractItemModel::dataChanged,this,&PrismBridge::refreshSoon,Qt::UniqueConnection);
    }
    void watchUpdater(){
        if(!m_app->updater())return;
        connect(m_app->updater(),&ExternalUpdater::availableVersionChanged,this,&PrismBridge::updateStateChanged);
#ifndef Q_OS_MACOS
        if(auto *updater=qobject_cast<PrismExternalUpdater *>(m_app->updater()))
        {
            updater->setQuitBlocker([bridge=QPointer<PrismBridge>(this)]{return bridge?bridge->quitBlocked():QString();});
            // What it has to say is said in the window (UpdateSheet.qml, Settings › Updates).
            const QPointer<PrismBridge> self(this);
            updater->setFront({[self](bool on){if(!self)return false;self->m_checkingUpdates=on;emit self->updateStateChanged();return true;},
                [self](const QString &title,const QString &text){if(!self)return false;emit self->updateTold(title,text);return true;},
                [self](const QString &version,const QString &current,const QString &notes){if(!self)return false;emit self->updateOffered(version,current,notes);return true;}});
        }
#endif
        emit updateStateChanged();
    }
    // Why the launcher must not quit by itself now: a session's play time or an installation would be lost.
    QString quitBlocked()const{return !m_app->updatesAreAllowed() || installing()?pgTr("Close the game and finish installations first."):QString();}
    void runMemoryOptimization(bool full,std::function<void()> next){
#ifdef Q_OS_WIN
        HANDLE helper=nullptr;
        // The memory of a game that is being played stays where it is.
        QList<quint32> games;
        for(int i=0;i<m_app->instances()->count();++i)
            if(auto *task=m_app->instances()->at(i)->getLaunchTask();task && task->pid()>0)games<<quint32(task->pid());
        if(full && !MemoryOptimizer::elevated() && !(helper=MemoryOptimizer::startElevatedPurge(!games.isEmpty()))) {
            m_status=pgTr("Full memory optimization needs administrator permission.");emit changed();
            if(next)next();
            return;
        }
        m_optimizingMemory=true;m_status=pgTr("Optimizing memory…");emit changed();
        const quint64 before=MemoryOptimizer::availableBytes();
        // Not inBackground: closing the launcher need not wait for the elevated copy.
        auto *worker=QThread::create([full,helper,games]{
            MemoryOptimizer::trimUserProcesses(games);
            if(full)(void)(helper ? MemoryOptimizer::waitForPurge(helper) : MemoryOptimizer::purgeSystemLists(!games.isEmpty()));
        });
        connect(worker,&QThread::finished,this,[this,worker,before,next]{
            worker->deleteLater();
            const qint64 freed=qMax<qint64>(0,qint64(MemoryOptimizer::availableBytes())-qint64(before))/(1024*1024);
            m_optimizingMemory=false;m_status=pgTr("Memory optimized · freed %1 MB").arg(freed);emit changed();
            if(next)next();
        });
        worker->start();
#else
        Q_UNUSED(full);if(next)next();
#endif
    }
    // The launch proper; the instance is looked up again after a deferral. The key is a
    // copy: rememberLaunch replaces the function that a repeated launch is called from.
    // One of its own for every start: the core writes the address it found into it.
    static MinecraftTarget::Ptr joined(const QVariantMap &target){
        const QString place=target.value("place").toString();
        return place.isEmpty() ? nullptr : std::make_shared<MinecraftTarget>(MinecraftTarget::parse(place,target.value("kind").toString()=="world"));
    }
    bool launchNow(const QString key,const QVariantMap target){
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || !instance->canLaunch()){m_status=pgTr("Instance is running or busy.");emit changed();return false;}
        rememberLaunch(key,[this,key,target]{return launchNow(key,target);});
        const bool accepted=m_app->launch(instance,LaunchMode::Normal,joined(target));
        m_status=accepted?pgTr("Built-in core is preparing the game. Authentication or download dialogs may appear."):pgTr("Core rejected the launch request.");
        if(accepted)applyProcessPriority(instance);
        emit changed();return accepted;
    }
    // Closes the set of a mod update. The instance is busy meanwhile: a file added now would count as the update's.
    void finishUpdate(const QString &key,const QString &set,const QString &folder){
        m_busy.insert(key);
        inBackground([set,folder]{ModRollback::finish(set,folder);},[this,key]{m_busy.remove(key);emit modRollbackChanged(key);});
    }
    // Mod updates that ended with the launcher. Once, before mods can be changed here: every file that was
    // not there before an update counts as added by it.
    void finishCutOffUpdates(){
        if(!m_app->instances())return;
        auto sets=std::make_shared<QHash<QString,QString>>();
        for(int i=0;i<m_app->instances()->count();++i){auto *instance=m_app->instances()->at(i);sets->insert("prism:"+instance->id(),instance->instanceRoot());}
        inBackground([sets]{for(auto it=sets->begin();it!=sets->end();++it)it.value()=ModRollback::cutOff(it.value());},[this,sets]{
            for(auto it=sets->cbegin();it!=sets->cend();++it) {
                auto *instance=lookup(it.key());if(it.value().isEmpty() || !instance || instance->isRunning() || instanceBusy(it.key()))continue;
                const auto bucket=ModRollback::manifest(it.value()).value("bucket").toString();
                if(editorResourceModel(instance,bucket))finishUpdate(it.key(),it.value(),editorFolders(instance).value(bucket));
            }
        });
    }
    void rememberLaunch(const QString &key,std::function<bool()> again){
        auto &launch=m_launches[key];launch.started=QDateTime::currentDateTime();launch.again=std::move(again);
    }
    // ---- Before a launch: mod check, world backups, memory pass (each may wait) ----
    // The key stays in m_busy until the core reports how the launch ended, or stopLaunch.
    bool beginLaunch(const QString &key,const std::function<bool()> &go){
        auto *instance=lookup(key);
        if(!instance || m_scanning || m_busy.contains(key) || instance->isRunning() || !instance->canLaunch()){m_status=pgTr("Instance is running or busy.");emit changed();return false;}
        m_busy.insert(key);m_launches[key].retried=false;
        return prepareLaunch(key,go);
    }
    bool stopLaunch(const QString key){m_busy.remove(key);m_launches.remove(key);emit launchStopped(key);return false;}
    bool prepareLaunch(const QString &key,const std::function<bool()> &go,int stage=0){
        auto *instance=lookup(key);if(!instance)return stopLaunch(key);
        if(stage<1 && m_checkBeforeLaunch) {
            runLaunchCheck(key,[this,key,go](const QVariantList &issues){
                if(issues.isEmpty()){prepareLaunch(key,go,1);return;}
                if(!m_pendingLaunchKey.isEmpty())stopLaunch(m_pendingLaunchKey); // There is one sheet.
                m_pendingLaunch=go;m_pendingLaunchKey=key;
                m_status=pgTr("Check the mods before starting");emit changed();
                emit preLaunchIssues(key,issues);
            });
            return true;
        }
        if(stage<2 && (m_backupWorlds || m_worldsKey==key)) {
            // Back Up Now may be at work here: the game would change the worlds under it.
            if(backingUpWorlds()){m_afterWorldWork<<[this,key,go]{prepareLaunch(key,go,1);};return true;}
            if(WorldBackups::anyChanged(instance->instanceRoot(),instance->worldDir())) {
                backUpWorlds(key,true,[this,key,go](const WorldBackups::Report &report){
                    const bool ok=report.failed.isEmpty();
                    m_status=ok?pgTr("Worlds backed up"):pgTr("A world could not be backed up. Starting anyway.")+" "+report.failed.join(", ");
                    emit changed();if(!ok)emit notice(pgTr("World Backups"),m_status,false); // The launch replaces the status at once.
                    prepareLaunch(key,go,2);
                });
                return true;
            }
        }
        if(m_optimizeBeforeLaunch && MemoryOptimizer::supported() && !m_optimizingMemory) {
            // The quick, unelevated pass.
            runMemoryOptimization(false,[this,key,go]{if(!go())stopLaunch(key);});
            return true;
        }
        return go() || stopLaunch(key);
    }
    // Worlds of `key` on a worker; backingUpWorlds() meanwhile.
    void backUpWorlds(const QString &key,bool onlyChanged,std::function<void(const WorldBackups::Report &)> done){
        auto *instance=lookup(key);const QString root=instance->instanceRoot(),saves=instance->worldDir();const int keep=m_backupKeep;
        auto report=std::make_shared<WorldBackups::Report>();
        m_worldsKey=key;m_status=pgTr("Backing up worlds…");emit changed();
        inBackground([report,root,saves,keep,onlyChanged,stop=closing()]{*report=WorldBackups::backUp(root,saves,keep,onlyChanged,stop);},
                     [this,key,report,done=std::move(done)]{worldWorkDone(key);done(*report);});
    }
    void worldWorkDone(const QString &key){
        m_worldsKey.clear();emit worldBackupsChanged(key);
        for(const auto &next:std::exchange(m_afterWorldWork,{}))QTimer::singleShot(0,this,next);
    }
    // Loader names as the interface shows them, and their component uids.
    static const QMap<QString,QString> &loaderComponents(){
        static const QMap<QString,QString> uids{{"Fabric","net.fabricmc.fabric-loader"},{"Forge","net.minecraftforge"},
                                                {"NeoForge","net.neoforged"},{"Quilt","org.quiltmc.quilt-loader"}};
        return uids;
    }
    // Component uid → version. The instance list never loads the profiles; without
    // one, mmc-pack.json has the versions (reading it starts no metadata download).
    QHash<QString,QString> componentVersions(MinecraftInstance *instance)const{
        auto *profile=instance->getPackProfile();
        const QString game=profile?profile->getComponentVersion("net.minecraft"):QString();
        if(game.isEmpty())return manifestComponents(instance);
        QHash<QString,QString> versions{{"net.minecraft",game}};
        for(const auto &uid:loaderComponents())versions.insert(uid,profile->getComponentVersion(uid));
        return versions;
    }
    // Game version and loader of an instance; no loader: empty.
    QPair<QString,QString> gameAndLoader(MinecraftInstance *instance)const{
        const auto versions=componentVersions(instance);QString loader;
        for(auto it=loaderComponents().cbegin();it!=loaderComponents().cend();++it)if(!versions.value(it.value()).isEmpty())loader=it.key();
        return {versions.value("net.minecraft"),loader};
    }
    // JavaVersion belongs to the path of the last launch. The signature the core stores
    // with it (CheckJava) tells whether that is still this path; 0: not known.
    int javaMajor(MinecraftInstance *instance)const{
        auto *settings=instance->settings();const QString path=settings->get("JavaPath").toString(),java=FS::ResolveExecutable(path);
        const QFileInfo file(QStandardPaths::findExecutable(java));
        QCryptographicHash hash(QCryptographicHash::Sha1);
        hash.addData(QByteArray::number(file.lastModified().toMSecsSinceEpoch()));hash.addData(java.toUtf8());
        if(QString::fromLatin1(hash.result().toHex())==settings->get("JavaSignature").toString())return ModScan::javaMajor(settings->get("JavaVersion").toString());
        auto *list=m_app->javalist();
        for(int i=0;i<list->count();++i)
            if(const auto found=std::dynamic_pointer_cast<JavaInstall>(list->at(i));found && found->path==path)return found->id.major();
        return 0;
    }
    // The Java this instance will run with, when the launcher does not choose one itself.
    QVariantMap javaIssue(MinecraftInstance *instance,const QString &game,const QString &loader)const{
        auto *settings=instance->settings();
        if(game.isEmpty() || settings->get("IgnoreJavaCompatibility").toBool())return {};
        const bool fixedPath=settings->get("OverrideJavaLocation").toBool() && QFileInfo::exists(settings->get("JavaPath").toString());
        if(m_app->settings()->get("AutomaticJavaSwitch").toBool() && !fixedPath)return {};
        const int current=javaMajor(instance),need=ModScan::requiredJava(game);
        if(need<=0 || current<=0 || (current>=need && !(need<=8 && current>8 && loader!="Vanilla")))return {};
        return {{"kind","java"},{"required",need},{"current",current}};
    }
    // Mod scan off the interface thread (the jar cache travels with it).
    void runLaunchCheck(const QString &key,std::function<void(const QVariantList &)> done){
        auto *instance=lookup(key);if(!instance){done({});return;}
        const auto versions=gameAndLoader(instance);const QString game=versions.first,loader=versions.second.isEmpty()?QString("Vanilla"):versions.second;
        const QVariantMap java=javaIssue(instance,game,loader);
        const QString mods=instance->modsRoot(),accepted=QSettings("ProjectGlass","LaunchCheck").value(instance->id()).toString();
        m_scanning=true;
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);
        auto issues=std::make_shared<QVariantList>();auto signature=std::make_shared<QString>();
        inBackground([cache,issues,signature,mods,loader]{
            *signature=QString::fromLatin1(QCryptographicHash::hash(ModScan::signature(mods).toUtf8(),QCryptographicHash::Sha1).toHex());
            *issues=ModScan::check(ModScan::scan(mods,*cache),loader);
        },[this,cache,issues,signature,java,accepted,done=std::move(done)]{
            m_scanning=false;mergeScanCache(*cache);m_lastSignature=*signature;
            QVariantList all=*issues;if(!java.isEmpty())all.prepend(java);
            // "Start anyway" was chosen for exactly this mod set.
            if(!accepted.isEmpty() && accepted==*signature)all.clear();
            done(all);
        });
    }
    void scanMods(const QString &folder,std::function<void(const QList<ModScan::JarInfo> &)> done){
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);auto jars=std::make_shared<QList<ModScan::JarInfo>>();
        inBackground([cache,jars,folder]{*jars=ModScan::scan(folder,*cache);},[this,cache,jars,done=std::move(done)]{mergeScanCache(*cache);done(*jars);});
    }
public:
    // Launch check sheet: start (optionally not asking again for this mod set), or check again.
    Q_INVOKABLE void continueLaunch(const QString &key,bool remember){
        if(key!=m_pendingLaunchKey || !m_pendingLaunch)return;
        auto *instance=lookup(key);
        if(remember && instance)QSettings("ProjectGlass","LaunchCheck").setValue(instance->id(),m_lastSignature);
        auto go=m_pendingLaunch;m_pendingLaunch=nullptr;m_pendingLaunchKey.clear();
        prepareLaunch(key,go,1);
    }
    Q_INVOKABLE void cancelLaunch(){
        m_pendingLaunch=nullptr;m_status=pgTr("Launch cancelled");emit changed();
        if(const auto key=std::exchange(m_pendingLaunchKey,{});!key.isEmpty())stopLaunch(key);
    }
    Q_INVOKABLE void recheckLaunch(const QString &key){
        if(m_scanning)return;
        runLaunchCheck(key,[this,key](const QVariantList &issues){emit launchCheckUpdated(key,issues);});
    }
    // Has the instance a mod that reads a game controller? controllerModKnown answers; false: it cannot be asked.
    Q_INVOKABLE bool askControllerMod(const QString &key){
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || !instance->canLaunch())return false;
        scanMods(instance->modsRoot(),[this,key](const QList<ModScan::JarInfo> &jars){
            emit controllerModKnown(key,std::any_of(jars.cbegin(),jars.cend(),ModScan::readsController));
        });
        return true;
    }
    // Whether the game can reach a friend's world: answers with essentialKnown. False: not now.
    Q_INVOKABLE bool askEssential(const QString &key){
        auto *instance=lookup(key);
        if(!instance)return false;
        scanMods(instance->modsRoot(),[this,key](const QList<ModScan::JarInfo> &jars){
            emit essentialKnown(key,std::any_of(jars.cbegin(),jars.cend(),ModScan::bringsEssential));
        });
        return true;
    }
    Q_INVOKABLE void setLaunchCheck(bool on){m_checkBeforeLaunch=on;}
    Q_INVOKABLE void setWorldBackups(bool on,int keep){m_backupWorlds=on;m_backupKeep=qBound(1,keep,100);}
    // Disables the named jar files of an instance's mods folder.
    Q_INVOKABLE bool disableModFiles(const QString &key,const QStringList &files){return switchOff(key,files);}
private:
    struct SwitchedOff{QString file,name,now;}; // Its name before, the mod's name, and the path it has now.
    bool switchOff(const QString &key,const QStringList &files,const QStringList &names={},QList<SwitchedOff> *done=nullptr){
        auto *instance=lookup(key);if(!instance || instance->isRunning())return false;
        bool ok=true;
        for(const auto &name:files){
            if(name.contains('/') || name.contains('\\'))continue;
            const QFileInfo file(QDir(instance->modsRoot()).filePath(name.trimmed()));
            if(!file.exists()){ok=false;continue;}
            Resource resource{file};
            if(!resource.enable(EnableAction::DISABLE)){ok=false;continue;}
            if(done)done->append({file.fileName(),names.value(files.indexOf(name),file.fileName()),resource.fileinfo().absoluteFilePath()});
        }
        refreshEditor();return ok;
    }
public:
    // Keeps the newest file of each mod in `files` (by date), disabling the others.
    Q_INVOKABLE bool keepNewestModFiles(const QString &key,const QStringList &files){
        auto *instance=lookup(key);if(!instance || files.size()<2)return false;
        QFileInfoList infos;for(const auto &f:files)infos<<QFileInfo(QDir(instance->modsRoot()).filePath(f.trimmed()));
        std::sort(infos.begin(),infos.end(),[](const QFileInfo &a,const QFileInfo &b){return a.lastModified()>b.lastModified();});
        QStringList older;for(int i=1;i<infos.size();++i)older<<infos.at(i).fileName();
        return disableModFiles(key,older);
    }
    // A Java of the needed version for this instance: an installed one, else the automatic download.
    Q_INVOKABLE void useCompatibleJava(const QString &key,int major){setCompatibleJava(key,major,{});}
private:
    void setCompatibleJava(const QString &key,int major,std::function<void()> next){
        auto *list=m_app->javalist();if(!lookup(key))return;
        auto task=list->getLoadTask();
        auto apply=[this,key,major,list,next=std::move(next)]{
            auto *instance=lookup(key);if(!instance)return;
            QString path;
            for(int i=0;i<list->count();i++){
                const auto java=std::dynamic_pointer_cast<JavaInstall>(list->at(i));
                if(java && java->id.major()==major && java->is_64bit){path=java->path;break;}
            }
            auto *settings=instance->settings();
            if(!path.isEmpty()){
                settings->set("OverrideJavaLocation",true);settings->set("JavaPath",path);settings->set("AutomaticJava",true);
                m_status=pgTr("This instance now uses Java %1").arg(major);
            } else {
                m_app->settings()->set("AutomaticJavaSwitch",true);m_app->settings()->set("AutomaticJavaDownload",true);
                settings->set("OverrideJavaLocation",false);
                m_status=pgTr("Java %1 will be downloaded when the game starts").arg(major);
            }
            emit changed();emit launchFixApplied(key,m_status);
            if(next)next();
        };
        if(!task){apply();return;}
        connect(task.get(),&Task::finished,this,apply,Qt::SingleShotConnection);
    }
    // The end of a crash sheet button's work.
    bool disableForCrash(const QString &key,const QStringList &files,const QStringList &names={}){
        return switchOff(key,files,names,&m_disabledForCrash[key]);
    }
    void launchFixDone(const QString &key,bool ok,bool relaunch,const QVariantMap &target){
        if(!ok){m_status=pgTr("Could not change the mod files. Open the mods folder to fix them by hand.");emit changed();}
        else if(relaunch)launch(key,target);
    }
public:
    // Crash sheet buttons. relaunch: start again afterwards; target: into the world or server it was started for.
    Q_INVOKABLE void applyLaunchFix(const QString &key,const QVariantMap &action){
        auto *instance=lookup(key);if(!instance)return;
        const QString id=action.value("id").toString();const bool relaunch=action.value("relaunch").toBool();
        const QVariantMap target=action.value("target").toMap();
        bool ok=true;
        if(id=="openReport" || id=="openLog" || id=="openNative"){QDesktopServices::openUrl(QUrl::fromLocalFile(action.value("path").toString()));return;}
        if(id=="openMods"){QDesktopServices::openUrl(QUrl::fromLocalFile(instance->modsRoot()));return;}
        if(id=="useJava"){setCompatibleJava(key,action.value("required").toInt(),[this,key,relaunch,target]{launchFixDone(key,true,relaunch,target);});return;}
        if(id=="disableMods"){
            // By id: every file that declares one of them.
            scanMods(instance->modsRoot(),[this,key,relaunch,target,ids=action.value("mods").toStringList()](const QList<ModScan::JarInfo> &jars){
                QStringList files;
                for(const auto &jar:jars)for(const auto &id:ids)if(jar.ids.contains(id) && !files.contains(jar.file))files<<jar.file;
                launchFixDone(key,!files.isEmpty() && disableForCrash(key,files),relaunch,target);
            });
            return;
        }
        if(id=="disableFiles")ok=disableForCrash(key,action.value("files").toStringList(),action.value("names").toStringList());
        else if(id=="enableFiles"){
            // By its path: beside an older copy that was off already, it has another name than usual.
            for(const auto &mod:m_disabledForCrash.take(key))
                if(QFileInfo::exists(mod.now))ok=QFile::rename(mod.now,QDir(instance->modsRoot()).filePath(mod.file)) && ok;
            refreshEditor();
        }
        else if(id=="keepNewest")ok=keepNewestModFiles(key,action.value("files").toStringList());
        else if(id=="setMemory"){
            auto *settings=instance->settings();
            settings->set("OverrideMemory",true);settings->set("MaxMemAlloc",action.value("mb").toInt());
            settings->set("MinMemAlloc",qMin(settings->get("MinMemAlloc").toInt(),action.value("mb").toInt()));
        }
        launchFixDone(key,ok,relaunch,target);
    }
private:
    // ---- After a launch: why it stopped, for the crash sheet ----
    void launchFailed(const QString &id,const QString &reason,bool gameStarted){
        const QString key="prism:"+id;
        m_status=pgTr("Launch failed · ")+reason;m_busy.remove(key);emit changed();
        if(!gameStarted)emit launchStopped(key);
        diagnoseLaunch(key,reason,false);
    }
    // NeoForge shows mod loading errors on its own screen, and closing that exits
    // with code 0: to the core a normal end, though the game never got past it.
    void launchEnded(const QString &id){m_busy.remove("prism:"+id);m_disabledForCrash.remove("prism:"+id);diagnoseLaunch("prism:"+id,QString(),true);}
    // Cancelled, stopped by killInstance, or a sign-in is needed first (the core has asked for it).
    void launchAborted(const QString &id,bool gameStarted){
        m_status=gameStarted?pgTr("Built-in core ready · %1 instances").arg(m_instances.size()):pgTr("Launch cancelled");
        if(gameStarted){m_busy.remove("prism:"+id);m_launches.remove("prism:"+id);}else stopLaunch("prism:"+id);
        emit changed();
    }
    // Tests: as if this instance, started a minute ago, had just crashed. Its files say how.
public:
    Q_INVOKABLE void pretendCrash(const QString &key,const QString &reason){
        if(!InputMode::dry())return;
        m_launches[key].started=QDateTime::currentDateTime().addSecs(-60);diagnoseLaunch(key,reason,false);
    }
private:
    // Only for launches from here: of others the start time is not known.
    void diagnoseLaunch(const QString &key,const QString &reason,bool exitedNormally){
        auto *instance=lookup(key);if(!instance || !m_launches.value(key).started.isValid())return;
        const QString gameRoot=instance->gameRoot(),mods=instance->modsRoot();const QDateTime since=m_launches.value(key).started;
        const auto versions=gameAndLoader(instance);const QString game=versions.first,loader=versions.second.isEmpty()?QString("Vanilla"):versions.second;
        auto result=std::make_shared<LaunchDiagnosis::Result>();auto duplicates=std::make_shared<QVariantList>();
        auto suspects=std::make_shared<QList<ModBlame::Suspect>>();
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);
        inBackground([result,duplicates,suspects,cache,gameRoot,since,mods,loader,exitedNormally,stop=closing()]{
            *result=LaunchDiagnosis::diagnose(gameRoot,since);
            using LaunchDiagnosis::Kind;
            if(result->kind==Kind::DuplicateMods || result->kind==Kind::WrongLoaderMods || result->kind==Kind::MissingMods)
                for(const auto &issue:ModScan::check(ModScan::scan(mods,*cache),loader))*duplicates<<issue;
            if(result->kind==Kind::Unknown || result->kind==Kind::ModLoading || result->kind==Kind::MixinFailure) {
                if(result->named.isEmpty() && result->trace.isEmpty() && result->thing.isEmpty())return;
                if(exitedNormally && result->kind!=Kind::ModLoading)return; // Nothing is shown then.
                const auto jars=ModScan::scan(mods,*cache);
                *suspects=ModBlame::suspects(result->named,result->trace,result->thing.section(':',0,0),jars,
                    [&mods,&jars,&stop](const QStringList &classes){return ModScan::classOwners(mods,jars,classes,stop);});
                if(result->kind==Kind::Unknown && !suspects->isEmpty())result->kind=Kind::ModCode;
            }
        },[=,this]{
            mergeScanCache(*cache);
            using LaunchDiagnosis::Kind;
            const auto launch=m_launches.value(key);
            if(result->kind==Kind::EarlyWindowRace && launch.again && !launch.retried && !exitedNormally && !m_busy.contains(key)) {
                m_launches[key].retried=true;m_busy.insert(key);m_status=pgTr("NeoForge stopped at a startup timing fault. Starting again…");emit changed();
                // A copy: the launch stores itself anew while it runs.
                QTimer::singleShot(1500,this,[this,key,again=launch.again]{if(!again())stopLaunch(key);});
                return;
            }
            if(!m_busy.contains(key))m_launches.remove(key);
            const bool modProblem=result->kind==Kind::ModLoading || result->kind==Kind::MissingMods || result->kind==Kind::IncompatibleMods ||
                                  result->kind==Kind::DuplicateMods || result->kind==Kind::WrongLoaderMods;
            if(exitedNormally && !modProblem)return;
            // A launch error before the game ran: only Java's are explained here.
            const bool javaError=!result->gameRan && reason.contains("Java",Qt::CaseInsensitive);
            if(result->kind==Kind::Unknown && result->reportPath.isEmpty() && result->nativePath.isEmpty() && !javaError)return;
            emit launchDiagnosed(crashSheet(key,*result,*duplicates,*suspects,game,loader,reason,javaError));
        });
    }
    void showDemoSheet(const QString &demo){
        const QString key="demo:none";
        if(demo=="check"){
            emit preLaunchIssues(key,{
                QVariantMap{{"kind","loader"},{"file","sodium-fabric-0.5.13+mc1.20.1.jar"},{"name","Sodium"},{"modLoader","Fabric"}},
                QVariantMap{{"kind","duplicate"},{"modId","jei"},{"name","Just Enough Items"},{"files",QStringList{"jei-1.20.1-forge-15.2.0.jar","jei-1.20.1-forge-15.3.0.jar"}}},
                QVariantMap{{"kind","missing"},{"modId","architectury"},{"requiredBy",QStringList{"Roughly Enough Items","Cloth Config"}}},
                QVariantMap{{"kind","java"},{"required",17},{"current",8}}});
            return;
        }
        static const QHash<QString,QString> logs{
            {"missing","Missing or unsupported mandatory dependencies:\n\tMod ID: 'architectury', Requested by: 'rei', Expected range: '[9.1.12,)', Actual version: '[MISSING]'"},
            {"java","java.lang.UnsupportedClassVersionError: net/minecraft/client/main/Main has been compiled by a more recent version of the Java Runtime (class file version 65.0), this version of the Java Runtime only recognizes class file versions up to 61.0"},
            {"memory","java.lang.OutOfMemoryError: Java heap space"},
            {"mixin","org.spongepowered.asm.mixin.transformer.throwables.MixinTransformerError: An unexpected critical error was encountered\nCaused by: org.spongepowered.asm.mixin.throwables.MixinApplyError: Mixin [sodium.mixins.json:core.MixinWindow] from phase [DEFAULT] in config [sodium.mixins.json] FAILED during APPLY"},
            {"graphics","[Render thread/ERROR]: GLFW error 65542: WGL: The driver does not appear to support OpenGL"},
            {"duplicate","Found duplicate mods:\n\tMod ID: 'jei' from mod files: jei-1.20.1-forge-15.2.0.jar, jei-1.20.1-forge-15.3.0.jar"}};
        auto r=LaunchDiagnosis::analyze(QString(),logs.value(demo,logs.value("missing")));
        r.gameRan=true;
        emit launchDiagnosed(crashSheet(key,r,QVariantList(),{},"1.20.1","NeoForge",pgTr("Game crashed."),false));
    }
    QVariantMap crashSheet(const QString &key,const LaunchDiagnosis::Result &r,const QVariantList &scan,const QList<ModBlame::Suspect> &suspects,const QString &game,const QString &loader,const QString &reason,bool javaError){
        using LaunchDiagnosis::Kind;
        auto *instance=lookup(key);
        QVariantMap sheet=LaunchDiagnosis::toMap(r);
        QVariantList actions;
        auto action=[&actions](const QString &id,const QString &label,QVariantMap extra=QVariantMap()){
            extra["id"]=id;extra["label"]=label;actions<<extra;
        };
        QString title=pgTr("The game crashed"),message;
        // The likeliest mods, by name. Off, not removed: a guess can be wrong.
        const auto offer=[&]{
            for(int i=0;i<qMin(2,int(suspects.size()));++i)
                action("disableFiles",pgTr("Disable %1 and start again").arg(suspects.at(i).name),{{"files",QStringList{suspects.at(i).file}},{"names",QStringList{suspects.at(i).name}},{"relaunch",true},{"primary",i==0}});
            if(suspects.isEmpty())for(int i=0;i<qMin(2,int(r.suspects.size()));++i)
                action("disableMods",pgTr("Disable %1 and start again").arg(r.suspects.at(i)),{{"mods",QStringList{r.suspects.at(i)}},{"relaunch",true},{"primary",i==0}});
        };
        const int memory=instance?instance->settings()->get("MaxMemAlloc").toInt():0;
        const int total=int(HardwareInfo::totalRamMiB());
        switch(r.kind){
        case Kind::MissingMods: {
            title=pgTr("Required mods are missing");
            QStringList lines;
            for(const auto &m:r.missing)lines<<pgTr("%1, needed by %2").arg(m.name,m.requiredBy.join(", "));
            message=pgTr("Install these mods, or remove the mods that need them:")+"\n"+lines.join("\n");
            QVariantList ids;for(const auto &m:r.missing)ids<<m.id;
            action("installMods",r.missing.size()==1?pgTr("Install %1").arg(r.missing.first().name):pgTr("Install missing mods"),{{"mods",ids},{"primary",true}});
            break;
        }
        case Kind::IncompatibleMods:
            title=pgTr("Two mods cannot be used together");
            message=r.issues.isEmpty()?pgTr("%1 does not work with another installed mod.").arg(r.conflictingMod):r.issues.join("\n");
            action("disableMods",pgTr("Disable %1 and start again").arg(r.conflictingMod),{{"mods",QStringList{r.conflictingMod}},{"relaunch",true},{"primary",true}});
            break;
        case Kind::DuplicateMods: {
            title=pgTr("A mod is installed twice");
            message=pgTr("Keep one copy of each mod. The newest file is kept, the others are disabled.");
            for(const auto &v:scan){const auto issue=v.toMap();if(issue.value("kind")=="duplicate"){
                message+="\n"+issue.value("name").toString()+": "+issue.value("files").toStringList().join(", ");
                if(actions.isEmpty())action("keepNewest",pgTr("Keep the newest %1 and start again").arg(issue.value("name").toString()),{{"files",issue.value("files")},{"relaunch",true},{"primary",true}});
            }}
            if(actions.isEmpty() && r.files.size()>1)action("keepNewest",pgTr("Keep the newest copy and start again"),{{"files",r.files},{"relaunch",true},{"primary",true}});
            break;
        }
        case Kind::WrongLoaderMods: {
            title=pgTr("Some mods are for another loader");
            QStringList files=r.files;
            for(const auto &v:scan){const auto issue=v.toMap();if(issue.value("kind")=="loader" && !files.contains(issue.value("file").toString()))files<<issue.value("file").toString();}
            message=pgTr("These files do not work with %1:").arg(loader)+"\n"+files.join("\n");
            action("disableFiles",pgTr("Disable them and start again"),{{"files",files},{"relaunch",true},{"primary",true}});
            break;
        }
        case Kind::ModLoading:
        case Kind::MixinFailure:
            title=r.kind==Kind::MixinFailure?pgTr("A mod could not change the game"):pgTr("The mods cannot load together");
            message=r.issues.isEmpty()?(r.exception.isEmpty()?pgTr("A mod failed while the game was loading."):r.exception):r.issues.join("\n");
            if(!suspects.isEmpty())message+="\n"+pgTr("It is about %1 (%2).").arg(suspects.first().name,suspects.first().file);
            offer();
            break;
        case Kind::ModCode: {
            const auto &first=suspects.first();
            title=pgTr("%1 probably crashed the game").arg(first.name);
            message=(first.why==ModBlame::Suspect::Named?pgTr("The game says that this mod failed to start: %1"):first.why==ModBlame::Suspect::Code?pgTr("The error happened in this mod's code: %1"):pgTr("The game was busy with something from this mod: %1")).arg(first.file);
            if(!r.thing.isEmpty())message+="\n"+pgTr("At that moment it was handling “%1”.").arg(r.thing);
            if(r.otherVersion)message+="\n"+pgTr("It called something that is not there. That usually means that it does not fit the version of the game or of another mod: updating it often helps.");
            QStringList others;for(int i=1;i<suspects.size();++i)others<<suspects.at(i).name;
            if(!others.isEmpty())message+="\n"+pgTr("Also involved: %1").arg(others.join(", "));
            offer();
            break;
        }
        case Kind::OtherProgram:
            title=pgTr("Another program stopped the game");
            message=pgTr("The crash happened in %1, which had put itself into the game. Close it, or switch off its display over games, and start again.").arg(r.program);
            action("retry",pgTr("Start again"),{{"relaunch",true},{"primary",true}});
            break;
        case Kind::DiskFull:
            title=pgTr("The disk is full");
            message=pgTr("The game could not write its files. Free some space on the disk of this instance and start again.");
            action("retry",pgTr("Start again"),{{"relaunch",true},{"primary",true}});
            break;
        case Kind::WrongJava:
            title=pgTr("This game needs another Java");
            message=pgTr("A mod or the game needs Java %1.").arg(r.javaRequired);
            action("useJava",pgTr("Use Java %1 and start again").arg(r.javaRequired),{{"required",r.javaRequired},{"relaunch",true},{"primary",true}});
            break;
        case Kind::OutOfMemory: {
            title=pgTr("The game ran out of memory");
            const int raised=qMin(memory<4096?4096:memory+2048,total>0?total*3/4/512*512:memory+2048);
            message=pgTr("%1 MiB is allocated now.").arg(memory);
            if(raised>memory)action("setMemory",pgTr("Allocate %1 GB and start again").arg(QString::number(raised/1024.0,'g',3)),{{"mb",raised},{"relaunch",true},{"primary",true}});
            else message+=" "+pgTr("This computer has no more memory to give. Remove some mods or lower the render distance.");
            break;
        }
        case Kind::MemoryReserve: {
            title=pgTr("Not enough free memory for the game");
            const int lowered=qMax(1024,qMin(memory-1024,int(HardwareInfo::availableRamMiB())*3/4/512*512));
            message=pgTr("The game asked for %1 MiB, more than this computer has free now.").arg(memory);
            if(lowered<memory)action("setMemory",pgTr("Allocate %1 GB and start again").arg(QString::number(lowered/1024.0,'g',3)),{{"mb",lowered},{"relaunch",true},{"primary",true}});
            break;
        }
        case Kind::GraphicsDriver:
            title=pgTr("The graphics driver stopped the game");
            message=pgTr("Update the graphics driver. On a laptop, make sure the game uses the dedicated graphics.");
            if(!r.issues.isEmpty())message+="\n"+r.issues.join("\n");
            break;
        case Kind::EarlyWindowRace:
            title=pgTr("NeoForge stopped at the same startup timing fault twice");
            message=pgTr("This fault is in NeoForge, not in your mods. Start the game again.");
            action("retry",pgTr("Start again"),{{"relaunch",true},{"primary",true}});
            break;
        default:
            if(javaError){
                title=pgTr("Java could not start the game");
                message=reason;
                const int need=ModScan::requiredJava(game);
                if(need>0)action("useJava",pgTr("Use Java %1 and start again").arg(need),{{"required",need},{"relaunch",true},{"primary",true}});
            } else {
                message=!r.description.isEmpty()?r.description:pgTr("No known cause was found. The crash report says what the game was doing.");
                offer();
            }
        }
        // It crashed again without a mod that was switched off for the last crash.
        auto &off=m_disabledForCrash[key];
        off.removeIf([](const SwitchedOff &mod){return !QFileInfo::exists(mod.now);}); // Enabled in the editor meanwhile, or gone.
        if(!off.isEmpty()) {
            QStringList names;for(const auto &mod:std::as_const(off))names<<mod.name;
            message+="\n"+pgTr("Without %1 it crashes as well.").arg(names.join(", "));
            action("enableFiles",off.size()==1?pgTr("Enable %1 again").arg(names.first()):pgTr("Enable them again"));
        }
        if(!r.reportPath.isEmpty())action("openReport",pgTr("Crash report"),{{"path",r.reportPath}});
        if(!r.logPath.isEmpty())action("openLog",pgTr("Game log"),{{"path",r.logPath}});
        if(!r.nativePath.isEmpty())action("openNative",pgTr("Java crash log"),{{"path",r.nativePath}});
        sheet["key"]=key;sheet["instance"]=instance?instance->name():QString();
        sheet["title"]=title;sheet["message"]=message;sheet["actions"]=actions;
        sheet["game"]=game;sheet["loader"]=loader;
        return sheet;
    }
    bool launchOfflineNow(const QString key,const QString player,const QVariantMap target){ // Copies, as in launchNow.
        auto *instance=lookup(key);
        if(!instance || !instance->canLaunch() || instance->isRunning()){m_status=pgTr("Instance unavailable or busy.");emit changed();return false;}
        auto account=MinecraftAccount::createOffline(player);
        if(!account){m_status=pgTr("Could not create offline profile.");emit changed();return false;}
        m_status=pgTr("Preparing offline play · ")+player;emit changed();
        rememberLaunch(key,[this,key,player,target]{return launchOfflineNow(key,player,target);});
        const bool accepted=m_app->launch(instance,LaunchMode::Offline,joined(target),account,player);
        if(accepted)applyProcessPriority(instance);
        if(!accepted){m_status=pgTr("Offline launch was not accepted.");emit changed();}return accepted;
    }
public:
    MinecraftInstance *instanceForKey(const QString &key)const{return lookup(key);}
    QList<Album::Place> screenshotFolders()const{
        QList<Album::Place> list;if(!m_app->instances())return list;
        for(int i=0;i<m_app->instances()->count();++i)
            if(auto *instance=lookup("prism:"+m_app->instances()->at(i)->id()))list.append({"prism:"+instance->id(),instance->name(),QDir(instance->gameRoot()).filePath("screenshots")});
        return list;
    }
    QList<Taskbar::Played> playedInstances()const{
        QList<Taskbar::Played> list;if(!m_app->instances())return list;
        for(int i=0;i<m_app->instances()->count();++i){const auto *instance=m_app->instances()->at(i);list.append({instance->id(),instance->name(),instance->lastLaunch()});}
        return list;
    }
    LaunchPins::Place pinPlace(const QString &key)const{auto *instance=lookup(key);return instance?LaunchPins::Place{instance->worldDir(),QDir(instance->gameRoot()).filePath("servers.dat")}:LaunchPins::Place{};}
    bool instanceBusy(const QString &key)const{return m_busy.contains(key) || (installing() && m_installInstance==key);}
    Q_INVOKABLE void openInstance(const QString &key){auto *instance=lookup(key);if(instance)QDesktopServices::openUrl(QUrl::fromLocalFile(instance->instanceRoot()));}
    Q_INVOKABLE void promptOffline(const QString &key){bool ok=false;auto name=QInputDialog::getText(nullptr,pgTr("Play offline"),pgTr("Player name (3–16 letters, digits or underscores):"),QLineEdit::Normal,"Player",&ok);if(ok)launchOffline(key,name);}
    Q_INVOKABLE bool launchOffline(const QString &key,const QString &name,const QVariantMap &target={}){
        if(installing() && key==m_installInstance){m_status=pgTr("Wait for this instance’s installation to finish.");emit changed();return false;}
        const QString player=name.trimmed();
        if(!QRegularExpression("^[A-Za-z0-9_]{3,16}$").match(player).hasMatch()){m_status=pgTr("Use a player name with 3–16 letters, digits or underscores.");emit changed();return false;}
        return beginLaunch(key,[this,key,player,target]{return launchOfflineNow(key,player,target);});
    }
    Q_INVOKABLE QString microsoftClientId()const{return m_app->getMSAClientID();}
    Q_INVOKABLE void setMicrosoftClientId(const QString &id){if(!QRegularExpression("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$").match(id.trimmed()).hasMatch()){m_status=pgTr("Invalid Microsoft application client ID");emit changed();return;}m_app->settings()->set("MSAClientIDOverride",id.trimmed());m_status=pgTr("Microsoft client ID saved");refreshSoon();emit changed();}
    bool installing()const{return m_savingMods || m_packLookup || !m_installTask.isNull();}
    double installProgress()const{return m_installProgress;}
    bool importingLocalPack()const{return m_importingLocalPack;}
    bool canCancelInstall()const{return m_installTask && m_installTask->canAbort();}
    Q_INVOKABLE void cancelInstall(){if(m_installTask && m_installTask->canAbort())m_installTask->abort();}
    Q_INVOKABLE bool importLocalModpack(const QUrl &source){
        auto reject=[this](const QString &reason){m_status=reason;emit changed();return false;};
        if(installing())return reject(pgTr("Finish the current installation before importing a modpack."));
        const QString problem=ModpackDrop::validate(source);
        if(!problem.isEmpty())return reject(problem);
        if(!m_app->instances())return reject(pgTr("Instance list is not available yet."));
        auto *creation=new InstanceImportTask(source,false,nullptr);
        const QString name=QFileInfo(source.toLocalFile()).completeBaseName();
        creation->setName(name.trimmed().isEmpty()?pgTr("Imported modpack"):name);
        creation->setAlwaysCreateNew(true);
        creation->setIcon("default");
        creation->setRequireGameFiles(true);
        Task *task=m_app->instances()->wrapInstanceTask(creation);
        m_importingLocalPack=true;
        // The pack file has no icon: look its project up by hash once installed.
        m_pendingArtwork=QUrl();m_pendingArtworkPack=source.toLocalFile();
        connect(task,&Task::succeeded,this,[this]{m_importingLocalPack=false;emit localPackImportFinished(true,pgTr("Modpack imported. A new instance has been added."));});
        connect(task,&Task::failed,this,[this](const QString &reason){m_importingLocalPack=false;emit localPackImportFinished(false,pgTr("Modpack import failed: ")+reason);});
        connect(task,&Task::aborted,this,[this]{m_importingLocalPack=false;emit localPackImportFinished(false,pgTr("Modpack import cancelled."));});
        return runInstall(task);
    }
    // Reports through sharedInstanceCreated once the instance exists and its game files are in.
    bool installSharedInstance(const QString &gameVersion,const QString &loader,const QString &loaderVersion,const QString &name){
        m_sharedCreating=true;m_sharedInstalled=false;m_sharedKey.clear();
        if(!installGame(gameVersion,loader,loaderVersion,name)){m_sharedCreating=false;return false;}
        return true;
    }
    Q_INVOKABLE bool installGame(const QString &gameVersion,const QString &loader,const QString &loaderVersion,const QString &name=QString()){
        if(installing())return false;
        const QRegularExpression safeVersion(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9._+\\-]*$"));
        const auto &loaders=loaderComponents();
        if(!safeVersion.match(gameVersion).hasMatch() ||
           (loader!="Vanilla" && (!loaders.contains(loader) || !safeVersion.match(loaderVersion).hasMatch()))) {
            m_status=pgTr("Choose a Minecraft version and a compatible loader release.");emit changed();return false;
        }
        auto game=std::make_shared<Meta::Version>(QStringLiteral("net.minecraft"),gameVersion);
        VanillaCreationTask *creation=loader=="Vanilla" ? new VanillaCreationTask(game) :
            new VanillaCreationTask(game,loaders.value(loader),std::make_shared<Meta::Version>(loaders.value(loader),loaderVersion));
        creation->setName(!name.isEmpty()?name:loader=="Vanilla"?QString("Minecraft %1").arg(gameVersion):QString("%1 %2").arg(loader,gameVersion));
        creation->setIcon(loader=="Vanilla"?QStringLiteral("default"):loader.toLower());
        creation->setRequireGameFiles(true);
        // A shared instance reports through its own sheet.
        return runInstall(m_app->instances()->wrapInstanceTask(creation),m_sharedCreating?QString():creation->name());
    }
    // icon: the project's icon address from the search results; a modpack's
    // becomes the new instance's card picture.
    Q_INVOKABLE bool installModrinth(const QString &key,const QString &category,const QString &projectId,
                                    const QString &name,const QVariantMap &release,const QString &slug=QString(),const QString &icon=QString()){
        if(installing())return false;
        auto reject=[this](const QString &reason){m_status=reason;emit changed();return false;};
        const auto raw=QJsonObject::fromVariantMap(release);
        if(projectId.isEmpty() || raw.value("project_id").toString()!=projectId)
            return reject(pgTr("The selected release does not belong to this project."));
        auto parsed=Modrinth::loadIndexedPackVersion(raw);
        if(!parsed || !ModrinthInstallTask::validFile(*parsed))
            return reject(pgTr("The selected release has invalid download metadata or no checksum."));
        if(category=="Modpacks" && !parsed->fileName.endsWith(".mrpack",Qt::CaseInsensitive))return reject(pgTr("Select a Modrinth .mrpack release."));
        return installRelease(key,category,projectId,name,*parsed,slug,ModPlatform::ResourceProvider::MODRINTH,icon);
    }
    // Mods, resource packs and shaders for one instance, each { category, provider, projectId, slug, name,
    // icon, release }; release: the one the user chose, else the newest that fits. findFitting: read the
    // jars and go back a version where two do not work together. addNeeded: with the mods they require.
    Q_INVOKABLE bool installBatch(const QString &key,const QVariantList &items,bool findFitting,bool addNeeded){
        if(installing())return false;
        auto reject=[this](const QString &reason){m_status=reason;emit changed();return false;};
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || !instance->canLaunch())return reject(pgTr("Select a stopped, installed instance first."));
        // Its files are being checked, backed up or brought back, or its loader is being changed.
        if(m_busy.contains(key))return reject(pgTr("Instance is running or busy."));
        auto *profile=instance->getPackProfile();
        // See installRelease: the instance list never loads the profiles.
        if(profile && (profile->rowCount()==0 || profile->getComponentVersion("net.minecraft").isEmpty()))
            (void)profile->reload(Net::Mode::Offline);
        const auto [game,loader]=gameAndLoader(instance);
        if(game.isEmpty())return reject(pgTr("Select a stopped, installed instance first."));
        QList<BatchInstallTask::Wanted> wanted;QString name;
        for(const auto &value:items){
            const auto item=value.toMap();const QString category=item.value("category").toString(),id=item.value("projectId").toString();
            const bool curse=item.value("provider").toString()=="CurseForge";
            BatchInstallTask::Wanted one;
            one.pack=std::make_shared<ModPlatform::IndexedPack>();
            // CurseForge ids are integers everywhere else (dependencies, metadata).
            one.pack->addonId=curse?QVariant(id.toInt()):QVariant(id);one.pack->provider=curse?ModPlatform::ResourceProvider::FLAME:ModPlatform::ResourceProvider::MODRINTH;
            one.pack->name=item.value("name").toString();one.pack->slug=item.value("slug").toString();one.pack->logoUrl=item.value("icon").toString();
            if(one.pack->slug.isEmpty())one.pack->slug=id;
            if(category=="Mods"){
                if(loader.isEmpty())return reject(pgTr("This mod does not support the selected instance’s loader."));
                one.folder=instance->loaderModList();one.pack->resourceType=ModPlatform::ResourceType::Mod;
            }
            else if(category=="Resource packs"){one.folder=instance->resourcePackList();one.pack->resourceType=ModPlatform::ResourceType::ResourcePack;}
            else if(category=="Shaders"){one.folder=instance->shaderPackList();one.pack->resourceType=ModPlatform::ResourceType::ShaderPack;}
            if(id.isEmpty() || !one.folder)return reject(pgTr("Unsupported project category."));
            if(const auto raw=QJsonObject::fromVariantMap(item.value("release").toMap());!raw.isEmpty()){
                auto parsed=curse?FlameMod::loadIndexedPackVersion(raw):Modrinth::loadIndexedPackVersion(raw);
                if(!parsed || parsed->hash.isEmpty())return reject(pgTr("The selected release has invalid download metadata or no checksum."));
                if(parsed->addonId.toString()!=id)return reject(pgTr("The selected release does not belong to this project."));
                if(!parsed->mcVersion.contains(game))return reject(pgTr("This release supports Minecraft %1, but the instance is Minecraft %2.").arg(parsed->mcVersion.mid(0,6).join(", "),game));
                one.version=*parsed;
            }
            wanted<<one;name=one.pack->name;
        }
        if(wanted.isEmpty())return false;
        return startBatch(instance,key,wanted,findFitting,addNeeded,wanted.size()==1?name:pgTr("%1 items").arg(wanted.size()))!=nullptr;
    }
    QVariantList batchRows()const{return m_batchRows;}
    QString batchInstance()const{return m_batchInstance;}
    bool batchRunning()const{return !m_batch.isNull();}
    bool batchWaits()const{return m_batch && m_batch->waitsForUser();}
    QString batchMissing()const{return m_batchMissing;}
    bool batchPlacing()const{return m_batch && !m_batch->canAbort();}
    Q_INVOKABLE void skipBatchItem(const QString &key){if(m_batch)m_batch->skip(key);}
    Q_INVOKABLE void installBatchAnyway(){if(m_batch)m_batch->installAnyway();}
    Q_INVOKABLE QString batchPage(const QString &key)const{return m_batch?m_batch->page(key):QString();}
    Q_INVOKABLE void clearBatch(){if(!m_batch){m_batchRows.clear();emit batchChanged();}}
    // ---- Instance editor › Version: the mod loader: another version, or a first one ----
    // The version is kept only when its files could be found; else the old one stays. The answer
    // comes with loaderChanged; what is returned here stands in the way before that.
    Q_INVOKABLE QString setLoaderVersion(const QString &key,const QString &name,const QString &version){
        auto *instance=lookup(key);
        if(!instance)return pgTr("Instance unavailable");
        if(instance->isRunning() || installing() || m_busy.contains(key))return pgTr("Close the game and finish installations first.");
        auto *profile=instance->getPackProfile();
        if(profile && (profile->rowCount()==0 || profile->getComponentVersion("net.minecraft").isEmpty()))
            (void)profile->reload(Net::Mode::Offline);
        const QString there=gameAndLoader(instance).second,loader=there.isEmpty()?name:there,uid=loaderComponents().value(loader);
        if(!profile || uid.isEmpty())return pgTr("Instance unavailable");
        const auto component=profile->getComponent(uid);
        if(component && component->isCustom())return pgTr("This instance’s loader was changed by hand and cannot be updated.");
        const QString old=component?component->getVersion():QString();
        if(version.isEmpty())return {};
        if(version==old){emit loaderChanged(key,loader,old,true,{});return {};}
        m_busy.insert(key);
        profile->setComponentVersion(uid,version);
        profile->resolve(Net::Mode::Online);
        QPointer<PackProfile> guard(profile);
        const auto end=[this,key,loader,uid,old,version,guard](bool good,const QString &reason){
            m_busy.remove(key);
            if(guard){
                if(!good){if(old.isEmpty())guard->remove(uid);else guard->setComponentVersion(uid,old);}
                guard->saveNow();
                // After this answer the profile lets go of its task; the old version is made whole again then.
                if(!good)QTimer::singleShot(0,this,[guard]{if(guard && !guard->getCurrentTask())guard->resolve(Net::Mode::Offline);});
            }
            refresh();refreshEditor();emit changed();
            emit loaderChanged(key,loader,good?version:old,good,reason);
        };
        const auto task=profile->getCurrentTask();
        // At its end already: everything was known. Wishes that go against each other are noted on the component.
        if(!task){const auto now=profile->getComponent(uid);const bool good=now && now->getProblemSeverity()!=ProblemSeverity::Error;end(good,good?QString():pgTr("The versions do not go together."));return {};}
        connect(task.get(),&Task::succeeded,this,[end]{end(true,{});});
        connect(task.get(),&Task::failed,this,[end](const QString &reason){end(false,reason);});
        connect(task.get(),&Task::aborted,this,[end]{end(false,{});});
        return {};
    }
    // ---- Instance editor › Version › another version of the game ----
    // The instance stays as it is: a copy of it gets the new version, its mods the releases for that
    // one, and what has none is switched off there.
    QVariantMap upgradeCheck()const{return m_upgrade;}
    Q_INVOKABLE void checkUpgrade(const QString &key,const QString &game){
        dropUpgrade();
        auto *instance=lookup(key);if(!instance || game.isEmpty())return;
        m_upgrade={{"key",key},{"game",game},{"busy",true},{"status",pgTr("Reading installed files…")}};emit upgradeChanged();
        const auto end=[this](const ResourceUpdateCheck::Result &result){
            const auto names=[](const QVariantList &rows){QStringList out;for(const auto &row:rows)out<<row.toMap().value("name").toString();out.sort(Qt::CaseInsensitive);return out;};
            m_upgradeResult=result;m_upgrade["busy"]=false;m_upgrade["status"]=QString();m_upgrade["error"]=result.error;m_upgrade["newer"]=int(result.updates.size());
            m_upgrade["fits"]=result.fits;m_upgrade["missing"]=names(result.missing);m_upgrade["unknown"]=names(result.unknown);emit upgradeChanged();
        };
        if(gameAndLoader(instance).second.isEmpty() || QDir(instance->modsRoot()).entryList({"*.jar"},QDir::Files).isEmpty()){end({});return;}
        if(m_updateChecking){ResourceUpdateCheck::Result busy;busy.error=pgTr("Another check for updates is still running.");end(busy);return;}
        m_upgradeCheck=new ResourceUpdateCheck(instance,instance->loaderModList(),true,!m_app->getFlameAPIKey().isEmpty(),this);
        m_upgradeCheck->forGame(game);
        m_upgradeCheck->onStatus=[this]{if(m_upgradeCheck){m_upgrade["status"]=m_upgradeCheck->status();emit upgradeChanged();}};
        QPointer<ResourceUpdateCheck> check=m_upgradeCheck;
        m_upgradeCheck->start([this,check,end](const ResourceUpdateCheck::Result &result){
            if(!check || check!=m_upgradeCheck)return;
            // Taken now: once the folder is watched again, the check's own list of files is out of date.
            QList<int> all;for(int i=0;i<result.updates.size();++i)all<<i;
            m_upgradeMods=check->chosen(all);
            m_upgradeCheck=nullptr;check->resumeWatching();check->deleteLater();
            end(result);
        });
    }
    Q_INVOKABLE void dropUpgrade(){
        if(auto check=std::exchange(m_upgradeCheck,nullptr)){check->abort();check->resumeWatching();check->deleteLater();}
        m_upgradeResult={};m_upgradeMods.clear();if(!m_upgrade.isEmpty()){m_upgrade.clear();emit upgradeChanged();}
    }
    // After checkUpgrade. Empty: it has begun; upgradeEnded tells of the copy.
    Q_INVOKABLE QString upgradeInstance(const QString &key,const QString &loaderVersion,bool findFitting,bool addNeeded){
        auto *instance=lookup(key);const QString game=m_upgrade.value("game").toString();
        if(!instance || m_upgrade.value("key").toString()!=key || m_upgrade.value("busy").toBool() || game.isEmpty())return pgTr("Instance unavailable");
        if(instance->isRunning() || installing() || m_busy.contains(key))return pgTr("Close the game and finish installations first.");
        const auto [oldGame,loader]=gameAndLoader(instance);const QString uid=loaderComponents().value(loader);
        for(const auto &part:QStringList{"net.minecraft",uid})
            if(!part.isEmpty() && QFileInfo::exists(QDir(instance->instanceRoot()).filePath("patches/"+part+".json")))return pgTr("This instance’s version was changed by hand and cannot be updated.");
        if(!uid.isEmpty() && loaderVersion.isEmpty())return pgTr("%1 has no version for Minecraft %2 yet.").arg(loader,game);
        auto plan=std::make_shared<Upgrade>();plan->game=game;plan->uid=uid;plan->loaderVersion=loaderVersion;plan->fit=findFitting;plan->needed=addNeeded;
        plan->mods=m_upgradeMods;
        for(const auto &one:plan->mods)if(one.pack->logoUrl.isEmpty())one.pack->logoUrl=modIcon(instance->modsRoot(),one.fileName);
        for(const auto &rows:{m_upgradeResult.missing,m_upgradeResult.unknown})for(const auto &row:rows)plan->off<<row.toMap().value("fileName").toString();
        dropUpgrade();
        QStringList names;QSet<QString> before;
        for(int i=0;i<m_app->instances()->count();++i){auto *one=m_app->instances()->at(i);names<<one->name();before.insert(one->id());}
        QString name=instance->name();
        name=!oldGame.isEmpty() && name.contains(oldGame)?name.replace(oldGame,game):name+" ("+game+')';
        const QString plain=name;for(int n=2;names.contains(name);++n)name=plain+QStringLiteral(" %1").arg(n);
        InstanceCopyPrefs prefs;prefs.enableKeepPlaytime(false);
        auto *copy=new InstanceCopyTask(instance,prefs);copy->setName(name);copy->setIcon(instance->iconKey());
        auto *task=m_app->instances()->wrapInstanceTask(copy);
        m_busy.insert(key); // Its files must stay as they are until they are copied.
        connect(task,&Task::finished,this,[this,key,task,before,plan]{
            m_busy.remove(key);
            if(!task->wasSuccessful()){emit upgradeEnded(QString(),false,task->failReason());return;}
            QString made;for(int i=0;i<m_app->instances()->count();++i)if(const auto id=m_app->instances()->at(i)->id();!before.contains(id))made="prism:"+id;
            // The install slot is kept from here to the end.
            m_savingMods=true;QTimer::singleShot(0,this,[this,made,plan]{upgradeCopy(made,plan);});
        });
        return runInstall(task)?QString():m_status;
    }
    // The key is compiled in (or set in core settings); empty disables CurseForge.
    Q_INVOKABLE QString curseForgeKey()const{return m_app->getFlameAPIKey();}
    Q_INVOKABLE bool installCurseForge(const QString &key,const QString &category,const QString &projectId,
                                       const QString &name,const QVariantMap &release,const QString &slug=QString(),const QString &icon=QString()){
        if(installing())return false;
        auto reject=[this](const QString &reason){m_status=reason;emit changed();return false;};
        const auto raw=QJsonObject::fromVariantMap(release);
        if(projectId.isEmpty() || QString::number(raw.value("modId").toInteger())!=projectId)
            return reject(pgTr("The selected release does not belong to this project."));
        auto parsed=FlameMod::loadIndexedPackVersion(raw);
        if(!parsed)return reject(pgTr("The selected release has invalid download metadata."));
        if(parsed->downloadUrl.isEmpty()) {
            // The author has turned off downloads by other programs. Often the very same file is on
            // Modrinth, put there by the author (BatchInstall.h does this for everything but modpacks).
            if(m_packLookup)return false;
            if(!release.contains("elsewhere") && parsed->hashType=="sha1"){
                auto [task,response]=ModrinthAPI::currentVersions({parsed->hash},"sha1");
                m_status=pgTr("Looking for versions…");emit changed();
                m_packLookup=task;
                connect(task.get(),&Task::finished,this,[this,response,hash=parsed->hash,key,category,projectId,name,release,slug,icon]{
                    auto found=release;found["elsewhere"]=true;
                    for(const auto &file:QJsonDocument::fromJson(*response).object().value(hash).toObject().value("files").toArray())
                        if(file.toObject().value("hashes").toObject().value("sha1").toString().compare(hash,Qt::CaseInsensitive)==0)found["downloadUrl"]=file.toObject().value("url").toString();
                    QTimer::singleShot(0,this,[=,this]{
                        m_packLookup.reset();
                        if(!installCurseForge(key,category,projectId,name,found,slug,icon) && !m_status.isEmpty())emit notice(name,m_status,false);
                    });
                });
                task->start();return true;
            }
            m_status.clear();emit changed();
            emit packBlocked(name,QString("https://www.curseforge.com/minecraft/modpacks/%1/download/%2").arg(slug.isEmpty()?projectId:slug,parsed->fileId.toString()));
            return false;
        }
        if(!ModrinthInstallTask::validFile(*parsed))
            return reject(pgTr("The selected release has invalid download metadata or no checksum."));
        if(category=="Modpacks" && !parsed->fileName.endsWith(".zip",Qt::CaseInsensitive))return reject(pgTr("Select a CurseForge .zip modpack release."));
        return installRelease(key,category,projectId,name,*parsed,slug,ModPlatform::ResourceProvider::FLAME,icon);
    }
    // Shared by both providers once the release file has been validated.
    bool installRelease(const QString &key,const QString &category,const QString &projectId,const QString &name,
                        const ModPlatform::IndexedVersion &version,const QString &slug,ModPlatform::ResourceProvider provider,
                        const QString &icon=QString()){
        auto reject=[this](const QString &reason){m_status=reason;emit changed();return false;};
        if(category=="Modpacks") {
            m_pendingArtwork=ModpackArtwork::allowedIcon(QUrl(icon))?QUrl(icon):QUrl();m_pendingArtworkPack.clear();
            QMap<QString,QString> info{{"pack_id",projectId},{"pack_version_id",version.fileId.toString()}};
            auto *creation=new InstanceImportTask(QUrl(version.downloadUrl),true,nullptr,info);
            creation->setName(name);creation->setIcon("default");creation->setRequireGameFiles(true);
            creation->setArchiveChecksum(version.hashType,version.hash);
            return runInstall(m_app->instances()->wrapInstanceTask(creation),name);
        }
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || !instance->canLaunch())return reject(pgTr("Select a stopped, installed instance first."));
        auto *profile=instance->getPackProfile();
        // The instance list never loads profiles (it reads mmc-pack.json), and
        // an unloaded profile reports no Minecraft version or loader, so every
        // release was rejected. Try loading it from disk (no download), and
        // fall back to the manifest exactly as the instance list does.
        if(profile && (profile->rowCount()==0 || profile->getComponentVersion("net.minecraft").isEmpty()))
            (void)profile->reload(Net::Mode::Offline);
        const auto versions=componentVersions(instance);
        const QString game=versions.value("net.minecraft");
        if(game.isEmpty() || !version.mcVersion.contains(game)) {
            auto listed=version.mcVersion;listed.removeDuplicates(); // each version is stored twice
            return reject(pgTr("This release supports Minecraft %1, but the instance is Minecraft %2.")
                          .arg(listed.isEmpty()?pgTr("(none listed)"):listed.mid(0,6).join(", "),
                               game.isEmpty()?pgTr("(unknown)"):game));
        }
        ResourceFolderModel *folder=nullptr;
        ModPlatform::ResourceType type=ModPlatform::ResourceType::Unknown;
        if(category=="Mods") {
            auto loaders=profile?profile->getSupportedModLoaders().value_or(ModPlatform::ModLoaderTypes(0)):ModPlatform::ModLoaderTypes(0);
            if(!loaders) {
                // Same mapping as PackProfile: Quilt also runs Fabric mods.
                if(!versions.value("net.fabricmc.fabric-loader").isEmpty())loaders|=ModPlatform::Fabric;
                if(!versions.value("org.quiltmc.quilt-loader").isEmpty())loaders|=ModPlatform::Quilt|ModPlatform::Fabric;
                if(!versions.value("net.minecraftforge").isEmpty())loaders|=ModPlatform::Forge;
                if(!versions.value("net.neoforged").isEmpty())loaders|=ModPlatform::NeoForge;
            }
            if(!loaders || !version.loaders || !version.loaders.testAnyFlags(loaders))
                return reject(pgTr("This mod does not support the selected instance’s loader."));
            folder=instance->loaderModList();type=ModPlatform::ResourceType::Mod;
        }
        else if(category=="Resource packs") {folder=instance->resourcePackList();type=ModPlatform::ResourceType::ResourcePack;}
        else if(category=="Shaders") {folder=instance->shaderPackList();type=ModPlatform::ResourceType::ShaderPack;}
        else return reject(pgTr("Unsupported project category."));
        auto pack=std::make_shared<ModPlatform::IndexedPack>();
        // CurseForge ids are integers everywhere else (dependencies, metadata).
        pack->addonId=provider==ModPlatform::ResourceProvider::FLAME?QVariant(projectId.toInt()):QVariant(projectId);
        pack->name=name;pack->provider=provider;pack->resourceType=type;
        // packwiz metadata is only valid with a slug ("Invalid metadata" after
        // the download otherwise); the project id is a stable fallback.
        pack->slug=slug.isEmpty()?projectId:slug;
        m_installInstance=key;
        return runInstall(new ModrinthInstallTask(instance,folder,pack,version),name);
    }
    bool dialogOpen()const{return m_dialogOpen;}
    void setDialogOpen(bool open){if(m_dialogOpen!=open){m_dialogOpen=open;emit dialogOpenChanged();}}
    QVariantMap editorDetails()const{return m_editorDetails;}
    QString editorInstanceKey()const{return m_editorKey;}
    QVariantMap details(const QString &key){
        auto *instance=lookup(key);if(!instance)return {{"key",key},{"error",pgTr("Instance unavailable")}};
        auto data=InstanceEditorFiles::snapshot(instance->instanceRoot(),editorFolders(instance));
        auto mods=data.value("mods").toList();
        for(auto &entry:mods){auto row=entry.toMap();QFileInfo file(QUrl(row.value("source").toString()).toLocalFile());
            const auto cacheKey=modCacheKey(file);
            if(!m_modDisplayCache.contains(cacheKey)) {
                // Each one opens a jar. The editor shows file names until parseQueuedMods is done.
                if(!m_modParseQueue.contains(file.absoluteFilePath()))m_modParseQueue.append(file.absoluteFilePath());
                m_modParser->start();
            }
            const auto info=m_modDisplayCache.value(cacheKey);for(auto it=info.begin();it!=info.end();++it)if(!it.value().toString().isEmpty())row.insert(it.key(),it.value());entry=row;
        }data.insert("mods",mods);
        auto *settings=instance->settings();
        data.insert("key",key);data.insert("name",instance->name());data.insert("notes",instance->notes());
        data.insert("javaPath",settings->get("JavaPath").toString());data.insert("javaArgs",settings->get("JvmArgs").toString());
        data.insert("useDefaultMemory",!settings->get("OverrideMemory").toBool());data.insert("memoryMiB",settings->get("MaxMemAlloc").toInt());
        data.insert("useDefaultOptions",settings->contains("UseDefaultOptions")?settings->get("UseDefaultOptions").toBool():true);
        return data;
    }
    // The mods of these instances: [{enabled, name, source}] through modListReady.
    Q_INVOKABLE void requestModList(const QStringList &keys){
        QStringList folders;for(const auto &key:keys)if(auto *instance=lookup(key))folders<<instance->modsRoot();
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);auto mods=std::make_shared<QVariantList>();
        inBackground([cache,mods,folders]{
            QStringList errors;
            for(const auto &folder:folders)for(const auto &entry:InstanceEditorFiles::entries(folder,"mods",errors)){
                auto row=entry.toMap();const QFileInfo file(QUrl(row.value("source").toString()).toLocalFile());
                if(file.isFile()){
                    if(const auto name=ModScan::readCached(file,*cache).name;!name.isEmpty())row["name"]=name;
                }
                *mods<<row;
            }
        },[this,cache,mods]{mergeScanCache(*cache);emit modListReady(*mods);});
    }
    Q_INVOKABLE void watchInstance(const QString &key) {
        if(key!=m_editorKey){
            m_modDisplayCache.clear();m_modParseQueue.clear();
            m_editorLogStamp.clear();m_editorLog.clear();emit editorLogChanged();
        }
        m_editorKey=key;refreshEditor();
    }
    // Everything but the logs: a few folder listings and small files, for changes of those.
    Q_INVOKABLE void refreshEditor() {
        const auto old=m_editorDetails;QStringList paths;
        if(m_editorKey.isEmpty())m_editorDetails.clear();else m_editorDetails=details(m_editorKey);
        if(auto *instance=lookup(m_editorKey)) {
            const QDir root(instance->instanceRoot());
            for(const auto &path:QStringList{root.path(),root.filePath("instance.cfg"),root.filePath("mmc-pack.json"),QDir(instance->gameRoot()).filePath("servers.dat")}+editorFolders(instance).values())
                if(QFileInfo::exists(path) && !paths.contains(path))paths<<path;
        }
        // A file that was replaced has dropped out of the watcher, so it is added again.
        const auto watched=m_editorWatcher->directories()+m_editorWatcher->files();QStringList gone,added;
        for(const auto &path:watched)if(!paths.contains(path))gone<<path;
        for(const auto &path:paths)if(!watched.contains(path))added<<path;
        if(!gone.isEmpty())m_editorWatcher->removePaths(gone);
        if(!added.isEmpty())m_editorWatcher->addPaths(added);
        if(old!=m_editorDetails)emit editorDetailsChanged();
    }
    QString editorLog()const{return m_editorLog;}
    // For the timer of the log page: reads the file only when it has changed.
    Q_INVOKABLE void refreshEditorLog(){
        auto *instance=lookup(m_editorKey);if(!instance)return;
        // Size and time of the open file: the folder's own record lags behind while the game writes.
        QFile file(QDir(instance->gameRoot()).filePath("logs/latest.log"));const bool open=file.open(QIODevice::ReadOnly);
        const QString stamp=open?QString::number(file.size())+':'+QString::number(file.fileTime(QFileDevice::FileModificationTime).toMSecsSinceEpoch()):QString();
        if(stamp==m_editorLogStamp)return;
        m_editorLogStamp=stamp;m_editorLog=open?InstanceEditorFiles::tail(file,512*1024):QString();emit editorLogChanged();
    }
    // Older logs and crash reports, up to 1.5 MB: read when their page is opened.
    Q_INVOKABLE QString editorOtherLogs()const{auto *instance=lookup(m_editorKey);return instance?InstanceEditorFiles::otherLogs(instance->gameRoot()):QString();}
    Q_INVOKABLE bool saveEditorSettings(const QString &key,const QVariantMap &patch) {
        auto *instance=lookup(key);if(!instance)return editorError(pgTr("Instance unavailable"));
        if(patch.contains("name") && patch.value("name").toString().trimmed().isEmpty())return editorError(pgTr("Enter an instance name"));
        if(patch.contains("memoryMiB") && (patch.value("memoryMiB").toInt()<128 || patch.value("memoryMiB").toInt()>1048576))return editorError(pgTr("Invalid memory allocation"));
        auto *settings=instance->settings();
        {
            SettingsObject::Lock lock(settings);
            if(patch.contains("name"))instance->setName(patch.value("name").toString().trimmed());
            if(patch.contains("notes"))instance->setNotes(patch.value("notes").toString());
            if(patch.contains("useDefaultMemory"))settings->set("OverrideMemory",!patch.value("useDefaultMemory").toBool());
            if(patch.contains("useDefaultOptions") && settings->contains("UseDefaultOptions")) {
                const bool on=patch.value("useDefaultOptions").toBool();
                // Turned back on: the next launch takes the default once more.
                if(on && !settings->get("UseDefaultOptions").toBool() && settings->contains("DefaultOptionsApplied"))settings->set("DefaultOptionsApplied",QString());
                settings->set("UseDefaultOptions",on);
            }
            if(patch.contains("memoryMiB")) {
                const int memory=patch.value("memoryMiB").toInt();settings->set("OverrideMemory",true);settings->set("MaxMemAlloc",memory);
                if(settings->get("MinMemAlloc").toInt()>memory)settings->set("MinMemAlloc",memory);
            }
            // The page shows the global values where the instance has none: unchanged, or typed back to
            // them after a pause in which the page saved, they must not become its own.
            auto own=[&](const char *gate,const char *name,const QString &value) {
                if(value==settings->get(name).toString())return;
                const bool differs=!value.isEmpty() && value!=m_app->settings()->get(name).toString();
                settings->set(gate,differs);if(differs)settings->set(name,value);
            };
            if(patch.contains("javaPath"))own("OverrideJavaLocation","JavaPath",patch.value("javaPath").toString().trimmed());
            if(patch.contains("javaArgs"))own("OverrideJavaArgs","JvmArgs",patch.value("javaArgs").toString());
        }
        if(!settings->isSaved())return editorError(pgTr("The instance settings could not be saved. The instance's folder may be read-only, or the disk may be full."));
        m_status=pgTr("Instance settings saved");refresh();refreshEditor();emit changed();return true;
    }
    // Dropped or chosen files, copied on a worker: `notice` says what became of them.
    // Returns the text to show until then.
    Q_INVOKABLE QString importEditorAssets(const QString &key,const QString &bucket,const QVariantList &sources) {
        auto *instance=editableInstance(key);if(!instance)return m_status;
        const auto folder=editorFolders(instance).value(bucket);
        if(folder.isEmpty() || bucket=="game")return pgTr("Files cannot be added here.");
        static const QMap<QString,QStringList> suffixes{{"mods",{"jar","zip","litemod","disabled"}},{"resourcePacks",{"zip"}},
            {"shaderPacks",{"zip"}},{"screenshots",{"png","jpg","jpeg","webp"}}};
        struct Result{QStringList added,skipped;};
        auto result=std::make_shared<Result>();QFileInfoList files;
        for(const auto &value:sources) {
            const QUrl url=value.toUrl().isValid()?value.toUrl():QUrl(value.toString());
            const QFileInfo file(QDir::cleanPath(url.toLocalFile()));const auto name=file.fileName(),target=QDir(folder).filePath(name);
            // Worlds are save folders (level.dat inside).
            const bool fits=bucket=="worlds"?file.isDir() && QFileInfo::exists(QDir(file.absoluteFilePath()).filePath("level.dat"))
                                            :file.isFile() && suffixes.value(bucket).contains(file.suffix().toLower());
            if(!url.isLocalFile() || !fits || file.isSymLink() || !file.isReadable() || QFileInfo::exists(target) || QFileInfo::exists(target+".disabled"))result->skipped<<(name.isEmpty()?url.fileName():name);
            else files<<file;
        }
        if(files.isEmpty()){m_status=importSummary({},result->skipped);emit changed();return m_status;}
        m_busy.insert(key);
        inBackground([result,files,folder]{
            // Under another name until complete, so that neither the game nor a second try meets half a copy.
            // A world one folder deeper: with its level.dat in a folder of saves it would be listed as a world.
            const QDir target(folder);const QString staging=target.filePath(".vitra-import");
            for(const auto &file:files) {
                const QString partial=file.isDir()?staging+'/'+file.fileName():staging;
                FS::deletePath(staging);
                const bool copied=QDir().mkpath(QFileInfo(partial).absolutePath()) && (file.isDir()?FS::copy(file.absoluteFilePath(),partial)():QFile::copy(file.absoluteFilePath(),partial));
                if(copied && file.isFile())FS::updateTimestamp(partial);
                (copied && WorldBackups::moveFolder(partial,target.filePath(file.fileName()))?result->added:result->skipped)<<file.fileName();
            }
            FS::deletePath(staging);
        },[this,result,key,bucket]{
            m_busy.remove(key);
            auto *instance=lookup(key);if(auto *model=instance?editorResourceModel(instance,bucket):nullptr)model->startWatching();
            refreshEditor();m_status=importSummary(result->added,result->skipped);emit changed();emit notice({},m_status,true);
        });
        return pgTr("Importing %1…").arg(files.size()==1?files.first().fileName():QString::number(files.size()));
    }
    static QString importSummary(const QStringList &added,const QStringList &skipped){
        const QString summary=added.isEmpty()?QString():(added.size()==1?pgTr("Added %1").arg(added.first()):pgTr("Added %1 files").arg(added.size()));
        if(skipped.isEmpty())return summary;
        const auto note=pgTr("Skipped %1 (unsupported, unreadable or already installed): %2").arg(skipped.size()).arg(skipped.mid(0,4).join(", ")+(skipped.size()>4?"…":""));
        return summary.isEmpty()?note:summary+" · "+note;
    }
    bool checkingResourceUpdates()const{return m_updateChecking;}
    QString resourceUpdateStatus()const{return m_updateStatus;}
    QVariantList resourceUpdates()const{return m_resourceUpdates;}
    QString resourceUpdateBucket()const{return m_updateBucket;}
    Q_INVOKABLE bool checkEditorUpdates(const QString &key,const QString &bucket) {
        if(m_updateChecking)return false;
        auto *instance=editableInstance(key);if(!instance)return false;
        auto *model=editorResourceModel(instance,bucket);if(!model)return editorError(pgTr("This list has no updates to check."));
        dropUpdateCheck();
        m_updateKey=key;m_updateBucket=bucket;m_updateChecking=true;m_resourceUpdates.clear();
        m_updateCheck=new ResourceUpdateCheck(instance,model,bucket=="mods",!m_app->getFlameAPIKey().isEmpty(),this);
        m_updateCheck->onStatus=[this]{if(m_updateCheck){m_updateStatus=m_updateCheck->status();emit resourceUpdatesChanged();}};
        m_updateStatus=pgTr("Reading installed files…");emit resourceUpdatesChanged();
        QPointer<ResourceUpdateCheck> check=m_updateCheck;
        m_updateCheck->start([this,check](const ResourceUpdateCheck::Result &result){
            if(!check || check!=m_updateCheck)return;
            m_updateChecking=false;m_resourceUpdates=result.updates;
            QString message=result.error;
            if(message.isEmpty())message=result.updates.isEmpty()?pgTr("Everything is up to date."):pgTr("%1 updates available").arg(result.updates.size());
            if(result.failed>0)message+=" · "+pgTr("%1 files were not found on Modrinth or CurseForge").arg(result.failed);
            m_updateStatus=message;
            if(result.updates.isEmpty())check->resumeWatching();
            emit resourceUpdatesChanged();
            emit resourceUpdatesChecked(result.error.isEmpty(),int(result.updates.size()),message);
        });
        return true;
    }
    Q_INVOKABLE void cancelEditorUpdateCheck(){if(m_updateCheck && m_updateChecking)m_updateCheck->abort();}
    // Closing the list without updating.
    Q_INVOKABLE void dismissEditorUpdates(){if(m_updateChecking)return;dropUpdateCheck();m_resourceUpdates.clear();m_updateStatus.clear();emit resourceUpdatesChanged();}
    // findFitting: an update that does not go with the other mods is taken in an earlier version, or not at all.
    Q_INVOKABLE bool applyEditorUpdates(const QVariantList &indices,bool findFitting,bool addNeeded) {
        if(!m_updateCheck || m_updateChecking || installing())return false;
        auto *instance=editableInstance(m_updateKey);if(!instance)return false;
        QList<int> chosen;for(const auto &value:indices)chosen<<value.toInt();
        if(chosen.isEmpty())return editorError(pgTr("Select at least one update."));
        QStringList files;
        for(const auto &u:m_resourceUpdates){const auto m=u.toMap();if(chosen.contains(m.value("index").toInt()))files<<m.value("fileName").toString();}
        // Out of the bridge's hands: closing the list drops the check it still finds here.
        const QPointer<ResourceUpdateCheck> check=std::exchange(m_updateCheck,nullptr);
        const QString key=m_updateKey,bucket=m_updateBucket,root=instance->instanceRoot(),folder=editorFolders(instance).value(bucket);
        m_resourceUpdates.clear();m_updateStatus.clear();emit resourceUpdatesChanged();
        // Undo last update: the files to be replaced and the metadata are put aside first. The install
        // slot is taken from here on.
        m_savingMods=true;m_installInstance=key;m_installProgress=0;m_status=pgTr("Preparing installation…");emit changed();
        auto set=std::make_shared<QString>();
        inBackground([set,root,bucket,folder,files]{*set=ModRollback::begin(root,bucket,folder,files);},[this,set,key,bucket,folder,check,chosen,findFitting,addNeeded]{
            m_savingMods=false;
            auto release=[check]{if(check){check->resumeWatching();check->deleteLater();}};
            if(!check || !lookup(key) || set->isEmpty()) {
                release();ModRollback::discard(*set);m_installInstance.clear();
                m_status=pgTr("The update was not started: the current versions could not be saved first.");emit changed();emit notice(pgTr("Updates"),m_status,false);
                return;
            }
            auto *instance=lookup(key);auto *model=editorResourceModel(instance,bucket);
            QList<BatchInstallTask::Wanted> wanted;
            for(const auto &one:check->chosen(chosen)){
                one.pack->resourceType=bucket=="mods"?ModPlatform::ResourceType::Mod:bucket=="shaderPacks"?ModPlatform::ResourceType::ShaderPack:ModPlatform::ResourceType::ResourcePack;
                // No address of a picture is asked for with updates: the one from the file.
                if(one.pack->logoUrl.isEmpty())one.pack->logoUrl=modIcon(folder,one.fileName);
                wanted<<BatchInstallTask::Wanted{one.pack,model,one.version,false,one.installed};
            }
            auto *task=startBatch(instance,key,wanted,findFitting && bucket=="mods",addNeeded,wanted.size()==1?pgTr("Updated 1 file"):pgTr("Updated %1 files").arg(wanted.size()));
            const auto end=[this,release,set,key,folder]{
                release();
                // Also after a failure or a cancel: some of the files have been replaced by then.
                finishUpdate(key,*set,folder);
            };
            if(task->isRunning())connect(task,&Task::finished,this,end,Qt::SingleShotConnection);else end();
        });
        return true;
    }
    Q_INVOKABLE bool setEditorAssetEnabled(const QString &key,const QString &bucket,const QString &fileName,bool enabled) {
        auto *instance=editableInstance(key);if(!instance)return false;
        if(!editorResourceModel(instance,bucket))return editorError(pgTr("This entry cannot be enabled or disabled"));
        const auto path=editorAssetPath(instance,bucket,fileName);if(path.isEmpty())return editorError(pgTr("File is unavailable; refresh the list"));
        Resource resource{QFileInfo(path)};
        if(resource.enabled()!=enabled && !resource.enable(enabled?EnableAction::ENABLE:EnableAction::DISABLE))return editorError(pgTr("Could not change ")+fileName);
        refreshEditor();return true;
    }
    Q_INVOKABLE bool removeEditorAsset(const QString &key,const QString &bucket,const QString &fileName) {
        auto *instance=editableInstance(key);if(!instance)return false;
        const auto path=editorAssetPath(instance,bucket,fileName);if(path.isEmpty())return editorError(pgTr("File is unavailable; refresh the list"));
        if(!QFile::moveToTrash(path))return editorError(pgTr("Could not move this entry to Trash"));
        refreshEditor();m_status=pgTr("Moved to Trash");emit changed();return true;
    }
    Q_INVOKABLE void openEditorFolder(const QString &key,const QString &bucket) {
        auto *instance=lookup(key);if(!instance)return;
        const auto path=editorFolders(instance).value(bucket);if(path.isEmpty())return;
        if(QDir().mkpath(path))QDesktopServices::openUrl(QUrl::fromLocalFile(path));
    }
    Q_INVOKABLE void revealEditorAsset(const QString &key,const QString &bucket,const QString &fileName) {
        auto *instance=lookup(key);if(!instance)return;const auto path=editorAssetPath(instance,bucket,fileName);if(path.isEmpty())return;
#ifdef Q_OS_MACOS
        QProcess::startDetached(QStringLiteral("open"),QStringList{QStringLiteral("-R"),path});
#else
        QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).isDir()?path:QFileInfo(path).absolutePath()));
#endif
    }
    Q_INVOKABLE bool editServer(const QString &key,const QString &address,int removeIndex) {
        auto *instance=editableInstance(key);if(!instance)return false;QString error;
        if(!QDir().mkpath(instance->gameRoot()))return editorError(pgTr("Could not open the game directory"));
        if(!InstanceEditorFiles::changeServer(QDir(instance->gameRoot()).filePath("servers.dat"),address,removeIndex,error))return editorError(error);
        refreshEditor();return true;
    }
    Q_INVOKABLE void signIn(){
        if(m_app->getMSAClientID().trimmed().isEmpty()){m_status=pgTr("Microsoft sign-in needs a registered client ID. Open Settings to configure it.");emit changed();return;}
        if(m_loginTask)return;
        m_loginAccount=MinecraftAccount::createBlankMSA();
        auto *task=new AuthFlow(m_loginAccount->accountData(),AuthFlow::Action::DeviceCode);m_loginTask=task;
        m_status=pgTr("Preparing Microsoft sign-in");emit changed();
        connect(task,&AuthFlow::authorizeWithBrowserWithExtra,this,[this](QString url,QString code,int){m_loginUrl=url;m_loginCode=code;m_loginQr=loginQrImage(url,code);emit changed();});
        // The code is of no use once the attempt has ended, whichever way.
        auto end=[this,task](const QString &status){m_loginUrl.clear();m_loginCode.clear();m_loginQr.clear();m_loginTask=nullptr;task->deleteLater();m_status=status;emit changed();};
        connect(task,&Task::status,this,[this](const QString &status){m_status=status;emit changed();});
        connect(task,&Task::succeeded,this,[this,end]{
            // An account with the same profile is replaced in its place.
            auto *accounts=m_app->accounts();accounts->addAccount(m_loginAccount);accounts->setDefaultAccount(m_loginAccount);
            m_loginTask=nullptr;setOfflineMode(false);end(pgTr("Microsoft account added"));
        });
        connect(task,&Task::failed,this,[end](const QString &reason){end(pgTr("Sign-in failed: ")+reason);});
        connect(task,&Task::aborted,this,[end]{end(pgTr("Sign-in cancelled"));});
        task->start();
    }
    bool signingIn()const{return !m_loginTask.isNull();}
    Q_INVOKABLE void copyLoginCode(){QApplication::clipboard()->setText(m_loginCode);}
    QString loginQr()const{return m_loginQr;}
    static QString loginQrImage(const QString &address,const QString &code){
        QUrl url(address);if(!code.isEmpty()){QUrlQuery query(url);query.addQueryItem("otc",code);url.setQuery(query);}
        auto *qr=QRcode_encodeString(url.toString().toUtf8().constData(),0,QR_ECLEVEL_M,QR_MODE_8,1);if(!qr)return {};
        const int n=qr->width;QImage image((n+8)*4,(n+8)*4,QImage::Format_RGB32);image.fill(Qt::white);
        QPainter painter(&image);painter.setPen(Qt::NoPen);painter.setBrush(Qt::black);
        for(int y=0;y<n;++y)for(int x=0;x<n;++x)if(qr->data[y*n+x]&1)painter.drawRect((x+4)*4,(y+4)*4,4,4);
        painter.end();QRcode_free(qr);QByteArray png;QBuffer buffer(&png);buffer.open(QIODevice::WriteOnly);image.save(&buffer,"PNG");return "data:image/png;base64,"+QString::fromLatin1(png.toBase64());
    }
    QString loginCode()const{return m_loginCode;}
    QString loginUrl()const{return m_loginUrl;}
    Q_INVOKABLE void cancelSignIn(){if(m_loginTask)m_loginTask->abort();}
    QString currentAccountName()const{auto a=m_app->accounts()->defaultAccount();return a?a->profileName():QString();}
    QVariantList savedAccounts()const {
        QVariantList rows;auto *accounts=m_app->accounts();
        for(int i=0;i<accounts->count();++i){auto a=accounts->at(i);rows.append(QVariantMap{{"id",a->internalId()},{"name",a->profileName()},{"selected",a==accounts->defaultAccount()},{"type",a->typeString()}});}return rows;
    }
    Q_INVOKABLE void selectSavedAccount(const QString &id){auto *accounts=m_app->accounts();for(int i=0;i<accounts->count();++i)if(accounts->at(i)->internalId()==id){accounts->setDefaultAccount(accounts->at(i));setOfflineMode(false);emit changed();return;}}
    Q_INVOKABLE void removeSavedAccount(const QString &id){auto *accounts=m_app->accounts();for(int i=0;i<accounts->count();++i)if(accounts->at(i)->internalId()==id){accounts->removeAccount(accounts->index(i,0));if(!accounts->defaultAccount() && accounts->count())accounts->setDefaultAccount(accounts->at(0));if(!accounts->count())setOfflineMode(true);emit changed();return;}}
    Q_INVOKABLE void openCoreSettings(){m_app->ShowGlobalSettings(nullptr);}
    // ---- Settings page: core (Prism) settings, Java, updates, priority ----
    // Read/write a registered global setting by key (JvmArgs, PreLaunchCommand,
    // MinecraftWinWidth, UseDiscreteGpu, CustomVersionType, …). Unknown keys
    // are ignored rather than created.
    Q_INVOKABLE QVariant coreSetting(const QString &key)const{
        auto settings=m_app->settings();const auto setting=settings->getSetting(key);if(!setting)return {};
        // Read from the file, "false" is a text, and a text counts as true in QML.
        const QVariant value=setting->get();return setting->defValue().typeId()==QMetaType::Bool?QVariant(value.toBool()):value;
    }
    Q_INVOKABLE void setCoreSetting(const QString &key,const QVariant &value){
        auto settings=m_app->settings();if(!settings->contains(key))return;
        // Default options.txt: turning it on or choosing another file replaces every instance's options once more.
        const bool renew=(key=="DefaultOptionsEnabled" && value.toBool() && !settings->get(key).toBool())
                         || (key=="DefaultOptionsFile" && value.toString()!=settings->get(key).toString());
        settings->set(key,value);
        if(key=="UseDiscreteGpu")GraphicsPreference::changed(value.toBool());
        if(renew)settings->set("DefaultOptionsStamp",QUuid::createUuid().toString(QUuid::WithoutBraces));
    }
    Q_INVOKABLE bool startedOnDiscreteGraphics()const{return GraphicsPreference::atStart();}
    Q_INVOKABLE QString localFilePath(const QUrl &url)const{return url.toLocalFile();}
    // ---- Settings page: storage ----
    // A folder setting ("InstanceDir", "JavaDir") as a full path; relative ones are under the data folder.
    Q_INVOKABLE QString storageFolder(const QString &key)const{return QDir::cleanPath(QDir::current().absoluteFilePath(m_app->settings()->get(key).toString()));}
    Q_INVOKABLE void openStorageFolder(const QString &key){const auto path=storageFolder(key);if(QDir().mkpath(path))QDesktopServices::openUrl(QUrl::fromLocalFile(path));}
    // New instances go to the chosen folder. Nothing is moved: the previous folder
    // stays listed as an additional one, so its instances keep working where they are.
    // Both return what went wrong; empty on success.
    Q_INVOKABLE QString setInstanceFolder(const QUrl &folder){
        const QString chosen=folder.toLocalFile();
        if(!m_app->updatesAreAllowed() || installing())return pgTr("Stop the running game and finish installations before changing this folder.");
        if(const auto problem=folderProblem(chosen);!problem.isEmpty())return problem;
        if(QFileInfo::exists(QDir(chosen).filePath("instance.cfg")))return pgTr("This folder is an instance. Choose the folder that should hold instances.");
        auto settings=m_app->settings();
        const QString current=settings->get("InstanceDir").toString(),target=FS::NormalizePath(chosen);
        const auto same=[&target](const QString &dir){return QDir(dir).canonicalPath()==QDir(target).canonicalPath();};
        if(same(current))return {};
        QStringList additional=settings->get("AdditionalInstanceDirs").toStringList();
        additional.removeIf(same);
        if(holdsInstances(current) && !additional.contains(current))additional.append(current);
        settings->set("AdditionalInstanceDirs",additional);
        settings->set("InstanceDir",target);
        refreshSoon();
        return {};
    }
    Q_INVOKABLE QString setJavaFolder(const QUrl &folder){
        if(const auto problem=folderProblem(folder.toLocalFile());!problem.isEmpty())return problem;
        m_app->settings()->set("JavaDir",FS::NormalizePath(folder.toLocalFile()));
        return {};
    }
    // The game discards an options.txt without a version line, wherever it sits.
    Q_INVOKABLE QVariantMap inspectOptionsFile(const QString &path)const{
        QVariantMap info{{"name",QFileInfo(path).fileName()},{"exists",false},{"version",0}};
        QFile file(path);
        if(path.isEmpty()||!file.open(QIODevice::ReadOnly|QIODevice::Text))return info;
        info["exists"]=true;
        while(!file.atEnd()){
            const auto line=QString::fromUtf8(file.readLine()).trimmed();
            if(line.startsWith(QStringLiteral("version:"))){info["version"]=line.mid(8).toInt();break;}
        }
        return info;
    }
    // Detected Java runtimes: [{path, version, arch}], refreshed on request (javaInstallsChanged).
    Q_INVOKABLE QVariantList javaInstalls()const{return m_javaInstalls;}
    Q_INVOKABLE bool javaScanning()const{return m_javaScanning;}
    Q_INVOKABLE void refreshJavaInstalls(){
        auto *list=m_app->javalist();if(!list||m_javaScanning)return;
        auto task=list->getLoadTask(true);if(!task)return;
        m_javaScanning=true;emit javaInstallsChanged();
        connect(task.get(),&Task::finished,this,[this,list]{
            m_javaInstalls.clear();
            for(int i=0;i<list->count();i++) {
                const auto java=std::dynamic_pointer_cast<JavaInstall>(list->at(i));
                if(java)m_javaInstalls.append(QVariantMap{{"path",java->path},{"version",java->id.toString()},{"arch",java->arch}});
            }
            m_javaScanning=false;emit javaInstallsChanged();
        },Qt::SingleShotConnection);
        if(!task->isRunning())task->start();
    }
    // Launcher updates (Prism's external updater; absent in some builds).
    Q_INVOKABLE bool updaterAvailable()const{return m_app->updater()!=nullptr;}
    Q_INVOKABLE bool autoUpdateChecks()const{auto *updater=m_app->updater();return updater&&updater->getAutomaticallyChecksForUpdates();}
    Q_INVOKABLE void setAutoUpdateChecks(bool on){if(auto *updater=m_app->updater())updater->setAutomaticallyChecksForUpdates(on);}
    Q_INVOKABLE int updateCheckHours()const{auto *updater=m_app->updater();return updater?int(updater->getUpdateCheckInterval()/3600):24;}
    Q_INVOKABLE void setUpdateCheckHours(int hours){if(auto *updater=m_app->updater())updater->setUpdateCheckInterval(hours*3600.0);}
    // Update alerts: off, an automatic check only records the update; the
    // Settings badge and its "update available" row show it instead.
    Q_INVOKABLE bool updateAlerts()const{auto *updater=m_app->updater();return !updater || updater->getShowsUpdateAlerts();}
    Q_INVOKABLE void setUpdateAlerts(bool on){if(auto *updater=m_app->updater())updater->setShowsUpdateAlerts(on);}
    // The newer version found by the last check (empty when up to date).
    QString availableUpdate()const{auto *updater=m_app->updater();return updater?updater->availableVersion():QString();}
    bool checkingUpdates()const{return m_checkingUpdates;}
    // The answer to updateOffered: 0 install, 1 not now, 2 never this version.
    Q_INVOKABLE void answerUpdate(int answer){
#ifndef Q_OS_MACOS
        if(auto *updater=qobject_cast<PrismExternalUpdater *>(m_app->updater()))updater->answerOffer(PrismExternalUpdater::Answer(qBound(0,answer,2)));
#endif
    }
    Q_INVOKABLE void installAvailableUpdate(){if(auto *updater=m_app->updater())updater->offerAvailableUpdate();}
    Q_INVOKABLE void checkForUpdates(){
        if(auto *updater=m_app->updater()){updater->checkForUpdates();m_status=pgTr("Checking for updates…");}
        else m_status=pgTr("Updates are not available in this build.");
        emit changed();
    }
    Q_INVOKABLE QString launcherVersion()const{return BuildConfig.printableVersionString();}
    // Game process priority (Windows): 0 below normal, 1 normal, 2 above
    // normal, 3 high. Applied once the launched game's process id is known.
    Q_INVOKABLE void setProcessPriority(int priority){m_processPriority=qBound(0,priority,3);}
    Q_INVOKABLE bool isRunning(const QString &key)const{auto *instance=lookup(key);return instance&&instance->isRunning();}
    // macOS 27's system typeface (SF Pro) if installed. Apple licenses it for
    // Apple platforms only, so it is never bundled; empty when absent.
    static QString macSystemFontFamily(){
        const auto families=QFontDatabase::families();
        for(const auto &name:{QStringLiteral("SF Pro"),QStringLiteral("SF Pro Text"),QStringLiteral("SF Pro Display"),QStringLiteral(".AppleSystemUIFont")})
            if(families.contains(name))return name;
        return {};
    }
    // The face Settings › Appearance offers: SF Pro on macOS, Inter (with MiSans,
    // InterfaceFont.h) on Windows; empty when it is not there.
    Q_INVOKABLE QString systemFontFamily()const{
#ifdef Q_OS_WIN
        return InterfaceFont::available()?InterfaceFont::latinFamily():QString();
#else
        return macSystemFontFamily();
#endif
    }
    // Windows: the font's files are downloaded when they are missing
    // (InterfaceFontInstall.h). interfaceFontInstalled follows when they are there.
    bool interfaceFontInstalling()const{return m_fontTask;}
    double interfaceFontProgress()const{return m_fontProgress;}
    QString interfaceFontError()const{return m_fontError;}
    Q_INVOKABLE int interfaceFontDownloadSize()const{
#ifdef Q_OS_WIN
        return InterfaceFontInstallTask::megabytes;
#else
        return 0;
#endif
    }
    Q_INVOKABLE void installInterfaceFont(){
#ifdef Q_OS_WIN
        if(m_fontTask)return;
        auto *task=new InterfaceFontInstallTask(m_app->network());
        task->setParent(this);m_fontTask=task;m_fontProgress=0;m_fontError.clear();
        auto finish=[this,task](const QString &error){m_fontTask=nullptr;m_fontError=error;emit interfaceFontChanged();task->deleteLater();};
        connect(task,&Task::progress,this,[this](qint64 current,qint64 total){
            const double part=total>0?qBound(0.0,double(current)/double(total),1.0):0;
            if(qAbs(part-m_fontProgress)>=0.005){m_fontProgress=part;emit interfaceFontChanged();}
        });
        connect(task,&Task::succeeded,this,[this,finish]{emit interfaceFontInstalled();finish({});});
        connect(task,&Task::failed,this,finish);
        connect(task,&Task::aborted,this,[finish]{finish({});});
        emit interfaceFontChanged();task->start();
#endif
    }
    Q_INVOKABLE void cancelInterfaceFont(){if(m_fontTask)m_fontTask->abort();}
    // Core language (Prism's dialogs), replacing the setup wizard's page:
    // [{key, name}] from the translations index, which loads in the background.
    Q_INVOKABLE QVariantList languages()const{
        QVariantList result;auto *model=m_app->translations();if(!model)return result;
        for(int row=0;row<model->rowCount();row++) {
            const auto index=model->index(row,0);
            result.append(QVariantMap{{"key",model->data(index,Qt::UserRole)},{"name",model->data(index,Qt::DisplayRole)}});
        }
        return result;
    }
    Q_INVOKABLE QString currentLanguage()const{return m_app->settings()->get("Language").toString();}
    Q_INVOKABLE void setLanguage(const QString &key){
        m_app->settings()->set("Language",key);
        if(auto *model=m_app->translations()){model->selectLanguage(key);model->updateLanguage(key);}
        applyInterfaceLanguage(key);
    }
    // The interface has let a page go (controls/PageLoader.qml).
    Q_INVOKABLE void trimInterface(){emit trimRequested();}
    int languageRevision()const{return m_languageRevision;}
    // Settings › General › Interface size (InterfaceScale.h): the saved value
    // and the one this session started with; a change applies after restart.
    Q_INVOKABLE double interfaceScale()const{return InterfaceScale::saved();}
    Q_INVOKABLE double sessionInterfaceScale()const{const double v=qEnvironmentVariable("QT_SCALE_FACTOR").toDouble();return v>0?v:1.0;}
    Q_INVOKABLE void setInterfaceScale(double value){InterfaceScale::save(value);}
    // Returns what is in the way; empty: the launcher is restarting.
    Q_INVOKABLE QString restartLauncher(){
        if(const QString reason=quitBlocked();!reason.isEmpty())return reason;
        return InterfaceScale::restart()?QString():pgTr("Could not restart. Close and open the launcher to apply.");
    }
    // The frontend's own text (Prism's dialogs use Prism's translations).
    // Simplified Chinese is translated by hand; the other languages are
    // machine translations (translation/auto_translate.py). Chinese variants
    // map to zh_CN or zh_TW, others try the full key, then its language;
    // anything without a file stays English.
    void applyInterfaceLanguage(const QString &key){
        QCoreApplication::removeTranslator(&m_interfaceTranslator);
        const QString normal=QString(key).replace(QLatin1Char('-'),QLatin1Char('_'));
        const QString language=normal.section(QLatin1Char('_'),0,0).toLower();
        QStringList candidates;
        if(language==QStringLiteral("zh"))
            candidates<<(normal.contains(QStringLiteral("TW"))||normal.contains(QStringLiteral("HK"))||normal.contains(QStringLiteral("MO"))||normal.contains(QStringLiteral("Hant"))
                         ? QStringLiteral("zh_TW") : QStringLiteral("zh_CN"));
        else if(language==QStringLiteral("pt")) candidates<<QStringLiteral("pt_BR");
        else candidates<<normal<<language;
        for(const auto &name:candidates)
            if(language!=QStringLiteral("en") && m_interfaceTranslator.load(QStringLiteral(":/qt/qml/ProjectGlass/i18n/projectglass_%1.qm").arg(name))){
                QCoreApplication::installTranslator(&m_interfaceTranslator);break;
            }
        ++m_languageRevision;emit languageChanged();
    }
    // Colour panel eyedropper: picks a colour anywhere on the screen. The
    // screen is captured after delayMs, so the panel can hide first; the
    // signal also comes on cancel (Esc, right-click), with an empty colour.
    Q_INVOKABLE void pickScreenColor(int delayMs = 0){
        QPointer<PrismBridge> self(this);
        QTimer::singleShot(qBound(0, delayMs, 1000), this, [self] {
            ScreenColorPicker::pick([self](const QColor &color){if(self)emit self->screenColorPicked(color.isValid() ? color.name() : QString());});
        });
    }
    // The only QWidget UI left is dialogs (core settings, prompts, progress):
    // they follow the launcher's accent and appearance (ui/LauncherSkin.h).
    Q_INVOKABLE void setWidgetStyle(const QString &accent,bool dark){
        AppIcon::request(dark);
        LauncherSkin::setLook(accent,dark);
    }
    Q_INVOKABLE void openLogs(){QDesktopServices::openUrl(QUrl::fromLocalFile(dataRoot()+"/logs"));}
    Q_INVOKABLE void showInFolder(const QUrl &file)const {
        const auto name=file.toLocalFile();
#ifdef Q_OS_WIN
        if(QFile::exists(name) && QProcess::startDetached(QStringLiteral("explorer.exe"),{QStringLiteral("/select,"),QDir::toNativeSeparators(name)}))return;
#endif
        QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(name).absolutePath()));
    }
    // Settings › Downloads: official vs mirror speed for game and mod files
    // (bytes/s, 0 = unreachable); also decides the "Automatic" source.
    Q_INVOKABLE void testDownloadSources(){
        if(m_testingSources)return;
        m_testingSources=true;emit downloadSourcesTesting();
        DownloadSourceProbe::run(m_app->network(),this,[this](const QVariantMap &speeds){
            m_testingSources=false;m_sourceSpeeds=speeds;emit downloadSourcesTested(speeds);
        });
    }
    Q_INVOKABLE bool testingDownloadSources()const{return m_testingSources;}
    Q_INVOKABLE QVariantMap downloadSourceSpeeds()const{return m_sourceSpeeds;}
    // ---- Instance editor › Worlds › Backups ----
    Q_INVOKABLE QVariantList worldBackups(const QString &key)const{auto *instance=lookup(key);return instance?WorldBackups::list(instance->instanceRoot()):QVariantList();}
    // Also while one is restored.
    bool backingUpWorlds()const{return !m_worldsKey.isEmpty();}
    // Every world now, also those unchanged since their last backup.
    Q_INVOKABLE void backUpWorldsNow(const QString &key){
        auto *instance=lookup(key);if(!instance || backingUpWorlds())return;
        // A world that is being written would be saved in a state it never had.
        if(instance->isRunning() || m_busy.contains(key)){emit worldBackupFailed(key,instance->isRunning()?pgTr("Close the game before backing up its worlds."):pgTr("Instance is running or busy."));return;}
        backUpWorlds(key,false,[this,key](const WorldBackups::Report &report){
            m_status=!report.failed.isEmpty()?pgTr("A world could not be backed up.")+" "+report.failed.join(", "):report.saved==0?pgTr("This instance has no worlds yet."):(report.saved==1?pgTr("Backed up 1 world."):pgTr("Backed up %1 worlds.").arg(report.saved));
            emit changed();if(!report.failed.isEmpty())emit worldBackupFailed(key,m_status);
        });
    }
    // Ends with worldBackupRestored.
    Q_INVOKABLE void restoreWorldBackup(const QString &key,const QString &path){
        auto *instance=lookup(key);
        const QString refused=!instance?pgTr("Instance unavailable"):instance->isRunning()?pgTr("Close the game before restoring a world.")
                              :m_busy.contains(key) || backingUpWorlds()?pgTr("Instance is running or busy."):QString();
        if(!refused.isEmpty()){emit worldBackupRestored(key,refused);return;}
        const QString root=instance->instanceRoot(),saves=instance->worldDir();
        auto result=std::make_shared<WorldBackups::Restored>();
        m_busy.insert(key);m_worldsKey=key;m_status=pgTr("Backing up worlds…");emit changed();
        inBackground([result,root,saves,path,stop=closing()]{*result=WorldBackups::restore(root,saves,path,stop);},[this,key,result]{
            m_busy.remove(key);worldWorkDone(key);
            const QString kept=result->kept.isEmpty()?QString():pgTr("The previous world is still in the saves folder: %1").arg(QDir::toNativeSeparators(result->kept));
            m_status=result->error.isEmpty()?pgTr("World restored"):result->error;emit changed();
            if(result->error.isEmpty() && !kept.isEmpty())emit notice(pgTr("World Backups"),kept,false);
            emit worldBackupRestored(key,result->error.isEmpty() || kept.isEmpty()?result->error:result->error+"\n"+kept);
            refreshEditor();
        });
    }
    Q_INVOKABLE void openWorldBackups(const QString &key){
        auto *instance=lookup(key);if(!instance)return;const QString root=WorldBackups::root(instance->instanceRoot());
        if(QDir().mkpath(root))QDesktopServices::openUrl(QUrl::fromLocalFile(root));
    }
    Q_INVOKABLE bool removeWorldBackup(const QString &key,const QString &path){
        auto *instance=lookup(key);if(!instance)return false;
        const QFileInfo file(path);
        if(QDir::cleanPath(file.absolutePath()).indexOf(QDir::cleanPath(WorldBackups::root(instance->instanceRoot())))!=0)return false;
        const bool ok=QFile::moveToTrash(file.absoluteFilePath());emit worldBackupsChanged(key);return ok;
    }
    // ---- Instance editor › Mods › Undo last update ----
    Q_INVOKABLE QVariantMap lastModUpdate(const QString &key)const{auto *instance=lookup(key);return instance?ModRollback::latest(instance->instanceRoot()):QVariantMap();}
    Q_INVOKABLE void undoModUpdate(const QString &key){
        auto *instance=editableInstance(key);if(!instance)return;
        const auto last=ModRollback::latest(instance->instanceRoot());const QString bucket=last.value("bucket").toString();
        // This instance's folder: a copied instance has the sets of its original with it.
        if(last.isEmpty() || !editorResourceModel(instance,bucket))return;
        const QString set=last.value("set").toString(),folder=editorFolders(instance).value(bucket);
        auto ok=std::make_shared<bool>(false);m_busy.insert(key);
        inBackground([ok,set,folder]{*ok=ModRollback::undo(set,folder);},[this,key,ok]{
            m_busy.remove(key);m_status=*ok?pgTr("The last update was undone"):pgTr("Some files could not be put back");emit changed();
            emit modRollbackChanged(key);refreshEditor();
        });
    }
    // ---- Launch › Import from another launcher ----
    // Looks in a chosen folder, or without one in the usual places; answers with foreignInstancesFound.
    Q_INVOKABLE void findForeignInstances(const QUrl &folder){
        const QStringList own=QStringList{m_app->settings()->get("InstanceDir").toString()}+m_app->settings()->get("AdditionalInstanceDirs").toStringList();
        auto found=std::make_shared<QVariantList>();const QString path=folder.toLocalFile();
        inBackground([found,path,own]{*found=path.isEmpty()?ForeignInstances::findInstalled(own):ForeignInstances::scanFolder(path,own);},
                     [this,found,path]{emit foreignInstancesFound(!path.isEmpty(),*found);});
    }
    // One after another: the install slot takes one task at a time.
    Q_INVOKABLE bool importForeignInstances(const QVariantList &items){
        if(installing()){m_status=pgTr("Finish the current installation before importing.");emit changed();return false;}
        for(const auto &item:items)m_importQueue<<item.toMap();
        m_importTotal=m_importQueue.size();m_importDone=0;m_importFailed.clear();m_importCancelled=false;
        importNextForeign();return true;
    }
    // ---- Download page: what an instance already has (installedContentReady) ----
    // { projects: Modrinth / CurseForge project ids, modIds, files }
    Q_INVOKABLE bool requestInstalledContent(const QString &key,const QString &category){
        auto *instance=lookup(key);if(!instance)return false; // not loaded yet: ask again
        const QString folder=category=="Mods"?instance->modsRoot():category=="Resource packs"?instance->resourcePacksDir():category=="Shaders"?instance->shaderPacksDir():QString();
        if(folder.isEmpty())return true;
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);auto out=std::make_shared<QVariantMap>();
        const bool mods=category=="Mods";
        inBackground([cache,out,folder,mods]{
            QStringList projects,files;
            static const QRegularExpression projectLine(QStringLiteral("^\\s*(?:mod-id|project-id)\\s*=\\s*\"?([A-Za-z0-9]+)\"?"),QRegularExpression::MultilineOption);
            for(const auto &meta:QDir(QDir(folder).filePath(".index")).entryInfoList({"*.pw.toml"},QDir::Files)){
                QFile file(meta.absoluteFilePath());if(!file.open(QIODevice::ReadOnly))continue;
                for(auto it=projectLine.globalMatch(QString::fromUtf8(file.readAll()));it.hasNext();)projects<<it.next().captured(1);
            }
            for(const auto &f:QDir(folder).entryList(QDir::Files|QDir::Dirs|QDir::NoDotAndDotDot))files<<f.toLower();
            const auto jars=mods?ModScan::scan(folder,*cache):QList<ModScan::JarInfo>();
            QStringList names;for(const auto &jar:jars)if(!jar.name.isEmpty())names<<jar.name;
            *out=QVariantMap{{"projects",projects},{"modIds",ModScan::installedIds(jars)},{"names",names},{"files",files}};
        },[this,cache,out,key,category]{mergeScanCache(*cache);emit installedContentReady(key,category,*out);});
        return true;
    }
signals:
    void trimRequested();
    // A launch ended before the game ran: cancelled, failed, or a sign-in is needed first.
    void launchStopped(const QString &key);
    // From the command line, also of a second copy started meanwhile (frontendReady).
    void launchRequested(const QString &key,const QVariantMap &target);
    void packRequested(const QUrl &file);
    // Worth more than a status text, which the next step replaces. No title: that of the drop
    // it answers. success: it may go by itself.
    void notice(const QString &title,const QString &message,bool success);
    // The crash sheet (Main.qml, crashSheet): LaunchDiagnosis::toMap plus key, title, message, actions.
    void launchDiagnosed(const QVariantMap &sheet);
    // The launch check sheet: issues found before a launch, and after "Check again".
    void preLaunchIssues(const QString &key,const QVariantList &issues);
    void launchCheckUpdated(const QString &key,const QVariantList &issues);
    void controllerModKnown(const QString &key,bool there);
    void essentialKnown(const QString &key,bool there);
    void launchFixApplied(const QString &key,const QString &message);
    void worldBackupsChanged(const QString &key);
    void worldBackupRestored(const QString &key,const QString &error); // error: empty on success
    void worldBackupFailed(const QString &key,const QString &error);
    void modListReady(const QVariantList &mods);
    void modRollbackChanged(const QString &key);
    void foreignImportFinished(bool success,const QString &message);
    void foreignInstancesFound(bool inFolder,const QVariantList &found);
    void installedContentReady(const QString &key,const QString &category,const QVariantMap &content);
    void downloadSourcesTesting();
    void downloadSourcesTested(const QVariantMap &speeds);
    void localPackImportFinished(bool success, const QString &message);
    void screenColorPicked(const QString &color);
    void editorDetailsChanged();
    void editorLogChanged();
    void javaInstallsChanged();
    void resourceUpdatesChanged();
    void resourceUpdatesChecked(bool success,int count,const QString &message);
    void instanceCopied(const QString &source,const QString &copy);
    void instanceReady(const QString &key);
    // A modpack's icon was stored as this instance's card picture (file URL).
    void sharedInstanceCreated(const QString &key);
    void sharedInstanceFailed(const QString &reason);
    void instancesChanged();
    void changed();
    void languageChanged();
    void interfaceFontChanged();
    void interfaceFontInstalled();
    void dialogOpenChanged();
    // Something the user asked for has been downloaded: its name.
    void downloadCompleted(const QString &name);
    void batchChanged();
    void upgradeChanged();
    // The copy, or none; good: `text` has the mods that are switched off there, a line each; else what went wrong.
    void upgradeEnded(const QString &key,bool good,const QString &text);
    // A modpack its author allows on the website only.
    void packBlocked(const QString &name,const QString &page);
    void loaderChanged(const QString &key,const QString &loader,const QString &version,bool good,const QString &reason);
    void updateTold(const QString &title,const QString &text);
    void updateOffered(const QString &version,const QString &current,const QString &notes);
    void updateStateChanged();
private:
    bool m_testingSources=false;QVariantMap m_sourceSpeeds;
    QTranslator m_interfaceTranslator;int m_languageRevision=0;
    bool m_optimizeBeforeLaunch=false,m_optimizingMemory=false;
    QHash<QString,QVariantMap> m_modDisplayCache; // Of the instance in the editor.
    QPointer<AuthFlow> m_loginTask;
    MinecraftAccountPtr m_loginAccount;
    QString m_loginCode,m_loginUrl,m_loginQr;
    bool m_offlineMode=false;QString m_offlineName; // As in the registry (CoreAccount).
    bool editorError(const QString &message){m_status=message;emit changed();return false;}
    static QString folderProblem(const QString &path){
        if(path.isEmpty())return pgTr("Choose a folder on this computer.");
        if(FS::checkProblemticPathJava(QDir(path)))return pgTr("Java cannot start from a path that contains “!”. Choose another folder.");
        QTemporaryFile probe(QDir(path).filePath("XXXXXX.tmp"));
        if(!QDir().mkpath(path) || !probe.open())return pgTr("This folder cannot be written to. Choose another folder.");
        return {};
    }
    static bool holdsInstances(const QString &path){
        const QDir root(path);
        for(const auto &name:root.entryList(QDir::Dirs|QDir::NoDotAndDotDot))if(QFileInfo::exists(root.filePath(name+"/instance.cfg")))return true;
        return false;
    }
    QString modIcon(const QString &folder,const QString &name)const{return m_modDisplayCache.value(modCacheKey(QFileInfo(QDir(folder).filePath(name)))).value("icon").toString();}
    static QString modCacheKey(const QFileInfo &file){return file.absoluteFilePath()+":"+QString::number(file.size())+":"+QString::number(file.lastModified().toMSecsSinceEpoch());}
    void parseMod(const QFileInfo &file){
        QVariantMap info;Mod mod(file);
        if(ModUtils::process(mod)){info.insert("name",mod.name());info.insert("version",mod.version());auto icon=mod.icon(QSize(64,64),Qt::KeepAspectRatio);if(!icon.isNull()){QByteArray bytes;QBuffer out(&bytes);out.open(QIODevice::WriteOnly);icon.save(&out,"PNG");info.insert("icon","data:image/png;base64,"+QString::fromLatin1(bytes.toBase64()));}}
        m_modDisplayCache.insert(modCacheKey(file),info);
    }
    // A few jars per turn of the event loop, so hundreds of them never stop the
    // window or the reading of a starting game's output.
    void parseQueuedMods(){
        QElapsedTimer turn;turn.start();
        while(!m_modParseQueue.isEmpty() && !turn.hasExpired(6))parseMod(QFileInfo(m_modParseQueue.takeFirst()));
        if(m_modParseQueue.isEmpty()){m_modParser->stop();m_editorReload->start();}
    }
    // A running game changes its folders again and again and a refresh covers every
    // mod, so it runs at most once a second then.
    void queueEditorReload(){
        auto *instance=lookup(m_editorKey);const bool running=instance && instance->isRunning();
        if(running && m_editorReload->isActive())return;
        m_editorReload->setInterval(running?1000:120);m_editorReload->start();
    }
    MinecraftInstance *editableInstance(const QString &key) {
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || m_busy.contains(key) || (installing() && m_installInstance==key)){editorError(pgTr("Stop the instance and finish its installation before changing files"));return nullptr;}
        return instance;
    }
    static QMap<QString,QString> editorFolders(MinecraftInstance *instance) {
        return {{"game",instance->gameRoot()},{"mods",instance->modsRoot()},{"resourcePacks",instance->resourcePacksDir()},
                {"shaderPacks",instance->shaderPacksDir()},{"worlds",instance->worldDir()},{"screenshots",QDir(instance->gameRoot()).filePath("screenshots")}};
    }
    static ResourceFolderModel *editorResourceModel(MinecraftInstance *instance,const QString &bucket) {
        if(bucket=="mods")return instance->loaderModList();if(bucket=="resourcePacks")return instance->resourcePackList();
        if(bucket=="shaderPacks")return instance->shaderPackList();return nullptr;
    }
    static QString editorAssetPath(MinecraftInstance *instance,const QString &bucket,const QString &name) {
        if(name.isEmpty() || name=="." || name==".." || name.contains('/') || name.contains('\\'))return {};
        const auto directory=editorFolders(instance).value(bucket);if(directory.isEmpty() || bucket=="game")return {};
        const QFileInfo file(QDir(directory).filePath(name));if(!file.exists() || file.isSymLink())return {};
        return file.absoluteFilePath();
    }
    // Polls the launch task until the game process exists (auth and
    // downloads come first), then sets its Windows priority class.
    void applyProcessPriority(MinecraftInstance *instance){
#ifdef Q_OS_WIN
        if(m_processPriority==1)return;
        static const DWORD classes[]={BELOW_NORMAL_PRIORITY_CLASS,NORMAL_PRIORITY_CLASS,ABOVE_NORMAL_PRIORITY_CLASS,HIGH_PRIORITY_CLASS};
        const DWORD priorityClass=classes[m_processPriority];
        QPointer<MinecraftInstance> target(instance);
        auto *timer=new QTimer(this);timer->setInterval(500);
        auto attempts=std::make_shared<int>(0);
        connect(timer,&QTimer::timeout,this,[target,timer,attempts,priorityClass]{
            auto *task=target?target->getLaunchTask():nullptr;
            const qint64 pid=task?task->pid():0;
            if(pid>0) {
                if(HANDLE process=OpenProcess(PROCESS_SET_INFORMATION,FALSE,DWORD(pid))) {SetPriorityClass(process,priorityClass);CloseHandle(process);}
                timer->deleteLater();return;
            }
            if(!target || ++*attempts>600)timer->deleteLater(); // give up after 5 minutes
        });
        timer->start();
#else
        Q_UNUSED(instance);
#endif
    }
    // Component uid → version from the instance's mmc-pack.json, read again only when it changed.
    QHash<QString,QString> manifestComponents(MinecraftInstance *instance)const{
        const QFileInfo info(QDir(instance->instanceRoot()).filePath("mmc-pack.json"));
        auto &manifest=m_manifests[info.filePath()];
        if(info.size()==manifest.size && info.lastModified()==manifest.time)return manifest.versions;
        manifest={info.size(),info.lastModified(),{}};
        QFile file(info.filePath());
        if(!file.open(QIODevice::ReadOnly)){manifest.size=-1;return {};}
        const auto components=QJsonDocument::fromJson(file.readAll()).object().value("components").toArray();
        for(const auto &value:components) {
            const auto component=value.toObject();
            manifest.versions.insert(component.value("uid").toString(),component.value("version").toString());
        }
        return manifest.versions;
    }
    void reportSharedInstance(){
        if(!m_sharedInstalled || m_sharedKey.isEmpty())return;
        m_sharedCreating=false;emit sharedInstanceCreated(m_sharedKey);
    }
    void failSharedInstance(const QString &reason){
        if(!m_sharedCreating)return;
        m_sharedCreating=false;emit sharedInstanceFailed(reason);
    }
    // what: named in the "Download complete" notice; empty for the installs that
    // say so themselves (dropped modpacks, sharing, other launchers).
    bool runInstall(Task *task,const QString &what=QString()){
        task->setParent(this);m_installTask=task;m_installProgress=0;
        connect(task,&Task::abortStatusChanged,this,[this](bool){emit changed();});
        // The next copy, once this one is out of the way, however it ended.
        if(!m_copySource.isEmpty())connect(task,&Task::finished,this,[this]{QTimer::singleShot(0,this,[this]{if(!installing())copyNext();});});
        connect(task,&Task::status,this,[this](const QString &status){m_status=status;changedSoon();});
        connect(task,&Task::progress,this,[this](qint64 current,qint64 total){m_installProgress=total>0?qBound(0.0,double(current)/double(total),1.0):0;changedSoon();});
        connect(task,&Task::succeeded,this,[this,task,what]{m_installTask=nullptr;m_installInstance.clear();m_installProgress=1;m_status=pgTr("Installation complete");m_sharedInstalled=true;refresh();refreshEditor();emit changed();if(m_sharedCreating)reportSharedInstance();if(!what.isEmpty())emit downloadCompleted(what);task->deleteLater();});
        connect(task,&Task::failed,this,[this,task](const QString &reason){m_installTask=nullptr;m_installInstance.clear();m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();m_status=pgTr("Installation failed · ")+reason;failSharedInstance(m_status);emit changed();task->deleteLater();});
        connect(task,&Task::aborted,this,[this,task]{m_installTask=nullptr;m_installInstance.clear();m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();m_status=pgTr("Installation cancelled");failSharedInstance(m_status);emit changed();task->deleteLater();});
        m_status=pgTr("Preparing installation…");emit changed();task->start();return true;
    }
    BatchInstallTask *startBatch(MinecraftInstance *instance,const QString &key,const QList<BatchInstallTask::Wanted> &wanted,bool findFitting,bool addNeeded,const QString &what){
        const auto versions=componentVersions(instance);const auto [game,loader]=gameAndLoader(instance);
        QMap<QString,QString> fixed{{"minecraft",game}};
        static const QMap<QString,QString> ids{{"Fabric","fabricloader"},{"Quilt","quilt_loader"},{"Forge","forge"},{"NeoForge","neoforge"}};
        if(ids.contains(loader))fixed.insert(ids.value(loader),versions.value(loaderComponents().value(loader)));
        auto *task=new BatchInstallTask(instance,wanted,loader,fixed,findFitting,addNeeded);
        m_batch=task;m_installInstance=key;m_batchInstance=key;
        connect(task,&BatchInstallTask::rowsChanged,this,[this,task]{if(m_batch==task)m_batchRows=task->rows();emit batchChanged();});
        connect(task,&Task::finished,this,[this,task]{if(m_batch==task){m_batchRows=task->rows();m_batchMissing=task->missing();m_batch=nullptr;}emit batchChanged();});
        m_batchMissing.clear();m_batchRows=task->rows();emit batchChanged();
        runInstall(task,what);return task;
    }
    struct Upgrade {QString game,uid,loaderVersion;bool fit=true,needed=true;QList<ResourceUpdateCheck::Chosen> mods;QStringList off;};
    // Switches off jars of the copy that the new version of the game would not load. One that says itself
    // that it runs there stays.
    static QStringList switchOff(const QString &folder,const QStringList &files,const QString &game,const QString &loader){
        QStringList done;
        for(const auto &name:files){
            const QString path=QDir(folder).filePath(name);if(name.isEmpty() || !QFileInfo(path).isFile())continue;
            const auto jar=ModScan::readJar(QFileInfo(path));const QString kind=ModScan::activeKind(loader,jar);bool runs=false;
            for(const auto &need:jar.needs.value(kind))
                if(need.id=="minecraft" && !need.breaks && !need.ranges.isEmpty())
                    runs=ModVersions::fits(need.ranges,game,kind=="forge" || kind=="neoforge"?ModVersions::Style::Maven:ModVersions::Style::Fabric)==ModVersions::Fit::Yes;
            if(!runs && QFile::rename(path,path+".disabled"))done<<jar.name;
        }
        return done;
    }
    void upgradeCopy(const QString &key,const std::shared_ptr<Upgrade> &plan){
        const auto end=[this,key](bool good,const QString &text){m_savingMods=false;refresh();emit changed();emit upgradeEnded(key,good,text);};
        auto *instance=lookup(key);auto *profile=instance?instance->getPackProfile():nullptr;
        if(!profile){end(false,pgTr("Instance unavailable"));return;}
        // The list of components as a new instance has it: what they require is worked out again.
        QFile file(QDir(instance->instanceRoot()).filePath("mmc-pack.json"));
        if(!file.open(QIODevice::ReadOnly)){end(false,file.errorString());return;}
        auto pack=QJsonDocument::fromJson(file.readAll()).object();file.close();QJsonArray parts;
        for(const auto &value:pack.value("components").toArray()){
            const auto part=value.toObject();const QString uid=part.value("uid").toString();
            if(uid=="net.minecraft")parts<<QJsonObject{{"uid",uid},{"version",plan->game},{"important",true}};
            else if(uid==plan->uid)parts<<QJsonObject{{"uid",uid},{"version",plan->loaderVersion}};
            else if(!part.value("dependencyOnly").toBool())parts<<part;
        }
        pack["components"]=parts;QSaveFile out(file.fileName());
        if(!out.open(QIODevice::WriteOnly) || out.write(QJsonDocument(pack).toJson())<0 || !out.commit()){end(false,out.errorString());return;}
        auto *settings=instance->settings();
        if(m_app->settings()->get("AutomaticJavaSwitch").toBool() && settings->get("AutomaticJava").toBool() && settings->get("OverrideJavaLocation").toBool()){
            settings->set("OverrideJavaLocation",false);settings->set("JavaPath",QString());
        }
        (void)profile->reload(Net::Mode::Online);
        const QString folder=instance->modsRoot();
        const auto mods=[this,key,plan,folder,end](bool found){
            auto *instance=lookup(key);if(!instance){end(false,pgTr("Instance unavailable"));return;}
            if(!found){
                // Neither the old one nor the new one: away with the copy made a moment ago.
                m_app->instances()->trashInstance(instance->id());
                m_savingMods=false;m_status.clear();refresh();emit changed();
                emit upgradeEnded(QString(),false,pgTr("The files for Minecraft %1 could not be found, so no copy was made. Check the connection and try again.").arg(plan->game));
                return;
            }
            const QString loader=gameAndLoader(instance).second;
            QStringList off=switchOff(folder,plan->off,plan->game,loader);
            QList<BatchInstallTask::Wanted> wanted;QHash<QString,QString> files;
            for(const auto &one:plan->mods){
                one.pack->resourceType=ModPlatform::ResourceType::Mod;files.insert(BatchInstallTask::keyOf(*one.pack),one.fileName);
                // The installed one is for the old version of the game: no way back.
                wanted<<BatchInstallTask::Wanted{one.pack,instance->loaderModList(),one.version,false,{}};
            }
            m_savingMods=false;
            const auto tell=[this,key,plan,folder,loader,files,end](QStringList off){
                // What did not get its new version is still there for the old one.
                QStringList left;for(auto it=files.begin();it!=files.end();++it)left<<it.value();
                for(const auto &row:m_batchRows)if(row.toMap().value("phase")=="done")left.removeAll(files.value(row.toMap().value("key").toString()));
                off<<switchOff(folder,left,plan->game,loader);off.removeDuplicates();off.sort(Qt::CaseInsensitive);
                if(!off.isEmpty()){
                    if(!m_batchMissing.isEmpty())m_batchMissing+='\n';
                    m_batchMissing+=pgTr("Switched off, without a version for Minecraft %1: %2").arg(plan->game,off.join(", "));emit batchChanged();
                }
                end(true,off.join(", "));
            };
            if(wanted.isEmpty()){tell(off);return;}
            auto *task=startBatch(instance,key,wanted,plan->fit,plan->needed,{});
            if(task->isRunning())connect(task,&Task::finished,this,[this,tell,off]{QTimer::singleShot(0,this,[tell,off]{tell(off);});},Qt::SingleShotConnection);else tell(off);
        };
        if(const auto task=profile->getCurrentTask()){
            m_status=pgTr("Preparing Minecraft %1…").arg(plan->game);emit changed();
            connect(task.get(),&Task::finished,this,[this,raw=task.get(),mods]{const bool found=raw->wasSuccessful();QTimer::singleShot(0,this,[mods,found]{mods(found);});});
        } else mods(true);
    }
    // The next instance waiting to be copied (duplicateInstances).
    // Told as notices: the Launch page does not show the status.
    void copyNext(bool first=false){
        QStringList skipped;
        while(!m_copyQueue.isEmpty()){
            const auto key=m_copyQueue.takeFirst();auto *instance=lookup(key);
            if(!instance)continue;
            if(instance->isRunning() || m_busy.contains(key)){skipped<<instance->name();continue;}
            QStringList names;
            for(int i=0;i<m_app->instances()->count();++i)names<<m_app->instances()->at(i)->name();
            QString name=instance->name()+QStringLiteral(" copy");
            for(int n=2;names.contains(name);++n)name=instance->name()+QStringLiteral(" copy %1").arg(n);
            InstanceCopyPrefs prefs;prefs.enableKeepPlaytime(false);
            auto *copy=new InstanceCopyTask(instance,prefs);
            copy->setName(name);copy->setIcon(instance->iconKey());
            auto *task=m_app->instances()->wrapInstanceTask(copy);
            m_copySource=key;m_busy.insert(key); // Its files must stay as they are until they are copied.
            connect(task,&Task::finished,this,[this,key]{m_busy.remove(key);});
            connect(task,&Task::failed,this,[this,source=instance->name()](const QString &reason){emit notice(pgTr("Duplicate"),source+": "+reason,false);});
            if(first)emit notice(pgTr("Duplicate"),pgTr("Copying %1…").arg(instance->name())+(skipped.isEmpty()?QString():"\n"+copySkipped(skipped)),skipped.isEmpty());
            else if(!skipped.isEmpty())emit notice(pgTr("Duplicate"),copySkipped(skipped),false);
            runInstall(task);
            return;
        }
        m_copySource.clear();
        if(!skipped.isEmpty())emit notice(pgTr("Duplicate"),copySkipped(skipped),false);
    }
    static QString copySkipped(const QStringList &names){return names.join(", ")+": "+pgTr("Instance is running or busy.");}
    MinecraftInstance *lookup(const QString &key)const{return key.startsWith("prism:") && m_app->instances()?m_app->instances()->getInstanceById(key.mid(6)):nullptr;}
    // After a modpack install: its project icon becomes the card picture
    // (download page: the known icon; local file: looked up by hash).
    void applyPendingArtwork(const QString &key){
        const QUrl icon=m_pendingArtwork;const QString pack=m_pendingArtworkPack;
        m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();
        if(lookup(key) && !m_cards->hasPicture(key))m_icons->want(key,icon,pack);
    }
    QStringList m_copyQueue;QString m_copySource;  // copyNext
    CardStore *m_cards;  // The cards' own pictures (CardStore.h).
    ModpackArtwork::Icons *m_icons;
    QUrl m_pendingArtwork;QString m_pendingArtworkPack;
    QFileSystemWatcher *m_editorWatcher=nullptr;
    QTimer *m_editorReload=nullptr;
    QTimer *m_modParser=nullptr;QStringList m_modParseQueue;
    QString m_editorKey;QVariantMap m_editorDetails;QString m_editorLog,m_editorLogStamp;
    struct Launch{QDateTime started;std::function<bool()> again;bool retried=false;};
    QHash<QString,Launch> m_launches;  // Of each instance, until its end is explained.
    // Instances being launched (until the core reports how it ended), copied, restored, undone or given dropped files.
    QSet<QString> m_busy;
    std::shared_ptr<std::atomic_bool> m_closing=std::make_shared<std::atomic_bool>(false);
    QSet<QThread *> m_workers;
    QTimer *m_refreshSoon=nullptr,*m_changedSoon=nullptr,*m_playTime=nullptr;
    bool m_checkingUpdates=false;
    QHash<QString,qint64> m_recoveredTime; // seconds, by the instance's uuid
    struct Manifest{qint64 size=-1;QDateTime time;QHash<QString,QString> versions;};
    mutable QHash<QString,Manifest> m_manifests;  // mmc-pack.json by path.
    bool m_frontendReady=false;
    QString m_pendingInstance;
    QHash<QString,QList<SwitchedOff>> m_disabledForCrash; // instance -> mods switched off in the crash sheet since the game last ended well
    bool m_sharedCreating=false,m_sharedInstalled=false;QString m_sharedKey;
    QString m_installInstance;
    QPointer<ResourceUpdateCheck> m_updateCheck;bool m_updateChecking=false;QString m_updateKey,m_updateBucket,m_updateStatus;QVariantList m_resourceUpdates;
    void dropUpdateCheck(){if(m_updateCheck){m_updateCheck->abort();m_updateCheck->resumeWatching();m_updateCheck->deleteLater();m_updateCheck=nullptr;}m_updateChecking=false;}
    bool m_savingMods=false;
    Task::Ptr m_packLookup;QVariantMap m_upgrade;QPointer<ResourceUpdateCheck> m_upgradeCheck;ResourceUpdateCheck::Result m_upgradeResult;QList<ResourceUpdateCheck::Chosen> m_upgradeMods;
    QPointer<BatchInstallTask> m_batch;QVariantList m_batchRows;QString m_batchMissing,m_batchInstance;
    QPointer<Task> m_installTask;double m_installProgress=0;
    QPointer<Task> m_fontTask;double m_fontProgress=0;QString m_fontError;
    bool m_importingLocalPack=false,m_dialogOpen=false;
    QVariantList m_javaInstalls;bool m_javaScanning=false;int m_processPriority=1;
    // Launch check, world backups, import from other launchers.
    bool m_checkBeforeLaunch=true,m_backupWorlds=false,m_scanning=false;int m_backupKeep=5;
    QString m_worldsKey;QList<std::function<void()>> m_afterWorldWork;
    QHash<QString,ModScan::JarInfo> m_scanCache;QString m_lastSignature;
    std::function<bool()> m_pendingLaunch;QString m_pendingLaunchKey;
    QList<QVariantMap> m_importQueue;int m_importTotal=0,m_importDone=0;QStringList m_importFailed;bool m_importCancelled=false;
    void mergeScanCache(const QHash<QString,ModScan::JarInfo> &found){
        bool added=false;
        for(auto it=found.constBegin();it!=found.constEnd();++it)if(!m_scanCache.contains(it.key())){m_scanCache.insert(it.key(),it.value());added=true;}
        if(added && m_scanCacheSave)m_scanCacheSave->start();
    }
    QString scanCachePath()const{return QDir(dataRoot()).filePath("project-glass-modscan.json");}
    QTimer *m_scanCacheSave=nullptr;
    void importNextForeign(){
        if(m_importQueue.isEmpty()){
            const bool ok=m_importFailed.isEmpty() && !m_importCancelled;
            const QString done=m_importDone==1?pgTr("Imported 1 instance"):pgTr("Imported %1 instances").arg(m_importDone);
            emit foreignImportFinished(ok,m_importCancelled?(m_importDone?done+" · ":QString())+pgTr("Installation cancelled")
                                            :ok?done:pgTr("Imported %1, could not import: %2").arg(m_importDone).arg(m_importFailed.join(", ")));
            return;
        }
        if(!m_app->instances()){m_importQueue.clear();importNextForeign();return;}
        const auto item=m_importQueue.takeFirst();
        auto *task=new ForeignInstances::ImportTask(item);
        const QString loader=item.value("loader").toString();
        task->setName(item.value("name").toString());
        task->setIcon(loader=="Vanilla"?QStringLiteral("default"):loader.toLower());
        task->setAlwaysCreateNew(true);
        // Game files come with the first launch, as for a copied instance.
        task->setRequireGameFiles(false);
        Task *wrapped=m_app->instances()->wrapInstanceTask(task);
        connect(wrapped,&Task::succeeded,this,[this]{m_importDone++;QTimer::singleShot(0,this,[this]{importNextForeign();});});
        connect(wrapped,&Task::failed,this,[this,item](const QString &reason){m_importFailed<<item.value("name").toString()+" ("+reason+")";QTimer::singleShot(0,this,[this]{importNextForeign();});});
        connect(wrapped,&Task::aborted,this,[this]{m_importQueue.clear();m_importCancelled=true;QTimer::singleShot(0,this,[this]{importNextForeign();});});
        runInstall(wrapped);
        m_status=pgTr("Importing %1 (%2 of %3)…").arg(item.value("name").toString()).arg(m_importTotal-m_importQueue.size()).arg(m_importTotal);emit changed();
    }
    Application *m_app;QString m_status;QVariantList m_instances;
};
