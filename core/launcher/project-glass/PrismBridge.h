// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QIcon>
#include <QGuiApplication>
#include <QTimer>
#include <QUuid>
#include <QVariantList>
#include <QDesktopServices>
#include <QUrl>
#include <QUrlQuery>
#include <QFileInfo>
#include <QDir>
#include <QRegularExpression>
#include <QMessageBox>
#include <QInputDialog>
#include <QSettings>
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
#include "ResourceUpdates.h"
#include "PgTranslate.h"
#include "MemoryOptimizer.h"
#include "LaunchDiagnosis.h"
#include "ModScan.h"
#include "WorldBackups.h"
#include "ForeignInstances.h"
#include "HardwareInfo.h"
#include <QCryptographicHash>
#include <QSaveFile>
#include "ModpackDrop.h"
#include "DownloadSourceProbe.h"
#include "InstanceBackground.h"
#include "ModpackArtwork.h"
#include "FileSystem.h"
#include <QElapsedTimer>
#include <QPushButton>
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
#include "modplatform/modrinth/ModrinthPackIndex.h"
#include "modplatform/flame/FlameModIndex.h"
#include <QJsonObject>
#include <QJsonDocument>
#include <QJsonArray>
#include <QFile>
#include <QPointer>
#include "settings/SettingsObject.h"
#include "InstanceList.h"
#include "minecraft/MinecraftInstance.h"
#include "java/JavaInstallList.h"
#include "java/JavaInstall.h"
#include "updater/ExternalUpdater.h"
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
    Q_PROPERTY(bool installing READ installing NOTIFY changed)
    Q_PROPERTY(double installProgress READ installProgress NOTIFY changed)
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
    // Instance editor: newer releases of installed mods / packs.
    // A modal QWidget dialog is open: the window dims itself as under its own sheets.
    Q_PROPERTY(bool dialogOpen READ dialogOpen NOTIFY dialogOpenChanged)
    Q_PROPERTY(bool checkingResourceUpdates READ checkingResourceUpdates NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QString resourceUpdateStatus READ resourceUpdateStatus NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QVariantList resourceUpdates READ resourceUpdates NOTIFY resourceUpdatesChanged)
    Q_PROPERTY(QString resourceUpdateBucket READ resourceUpdateBucket NOTIFY resourceUpdatesChanged)
public:
    explicit PrismBridge(Application *app):QObject(app),m_app(app){
        app->setProperty("projectGlassAuthBridge",QVariant::fromValue(static_cast<QObject *>(this)));
        applyInterfaceLanguage(m_app->settings()->get("Language").toString());
        // "Automatic" download source: measure once per session, a few seconds
        // after start so it does not compete with the interface loading.
        if(m_app->settings()->get("DownloadMirror").toInt()==Net::DownloadMirror::Automatic)
            QTimer::singleShot(3000,this,[this]{testDownloadSources();});
        connect(app,&Application::projectGlassLaunchFailed,this,&PrismBridge::launchFailed);
        connect(app,&Application::projectGlassLaunchEnded,this,&PrismBridge::launchEnded);
        connect(app,&Application::projectGlassLaunchStatus,this,[this](const QString &status){
            m_status=status;emit changed();
        });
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
        auto *timer=new QTimer(this);timer->setInterval(1500);
        connect(timer,&QTimer::timeout,this,&PrismBridge::refresh);timer->start();refresh();
    }
    bool offlineMode()const{QSettings prefs("ProjectGlass","CoreAccount");return prefs.value("offlineMode",false).toBool();}
    QString offlineName()const{QSettings prefs("ProjectGlass","CoreAccount");return prefs.value("offlineName","Player").toString();}
    Q_INVOKABLE void setOfflineMode(bool enabled){
        QSettings prefs("ProjectGlass","CoreAccount");prefs.setValue("offlineMode",enabled);
        m_status=enabled?pgTr("Offline profile selected · ")+offlineName():pgTr("Microsoft account mode selected");emit changed();
    }
    Q_INVOKABLE bool renameOffline(const QString &value){
        const auto name=value.trimmed();
        if(!QRegularExpression("^[A-Za-z0-9_]{3,16}$").match(name).hasMatch()){
            m_status=pgTr("Name must contain 3–16 letters, digits or underscores");emit changed();return false;
        }
        QSettings prefs("ProjectGlass","CoreAccount");prefs.setValue("offlineName",name);emit changed();return true;
    }
    Q_INVOKABLE void configureOffline(){
        bool ok=false;const auto name=QInputDialog::getText(nullptr,pgTr("Offline profile"),pgTr("Player name (3–16 letters, digits or underscores):"),QLineEdit::Normal,offlineName(),&ok).trimmed();
        if(!ok)return;
        if(!QRegularExpression("^[A-Za-z0-9_]{3,16}$").match(name).hasMatch()){QMessageBox::information(nullptr,pgTr("Invalid name"),pgTr("Use 3–16 letters, digits or underscores."));return;}
        QSettings prefs("ProjectGlass","CoreAccount");prefs.setValue("offlineName",name);prefs.setValue("offlineMode",true);
        m_status=pgTr("Offline profile selected · ")+name;emit changed();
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
        if(m_observedUpdater!=m_app->updater()) {
            m_observedUpdater=m_app->updater();
            if(m_observedUpdater)connect(m_observedUpdater.data(),&ExternalUpdater::availableVersionChanged,this,&PrismBridge::updateStateChanged);
            emit updateStateChanged();
        }
        if(m_observedAccounts!=m_app->accounts()) {
            m_observedAccounts=m_app->accounts();
            connect(m_observedAccounts.data(),&AccountList::listChanged,this,&PrismBridge::changed);
            connect(m_observedAccounts.data(),&AccountList::defaultAccountChanged,this,&PrismBridge::changed);
        }
        if(m_observedInstances!=m_app->instances()) {
            m_observedInstances=m_app->instances();
            auto queueRefresh=[this]{m_refreshSoon->start();};
            connect(m_observedInstances.data(),&QAbstractItemModel::rowsInserted,this,queueRefresh);
            connect(m_observedInstances.data(),&QAbstractItemModel::rowsRemoved,this,queueRefresh);
            connect(m_observedInstances.data(),&QAbstractItemModel::modelReset,this,queueRefresh);
            connect(m_observedInstances.data(),&QAbstractItemModel::dataChanged,this,queueRefresh);
            connect(m_observedInstances.data(),&InstanceList::instanceSelectRequest,this,[this](const QString &id){
                m_pendingInstance="prism:"+id;m_refreshSoon->start();
            });
        }
        QVariantList rows;
        for(int i=0;i<m_app->instances()->count();++i){
            auto *instance=m_app->instances()->at(i);auto *profile=instance->getPackProfile();
            QMap<QString,QString> manifestVersions;
            // A newly committed instance may not have resolved its profile yet.
            // Read display versions from its already-written local manifest;
            // never start a metadata download just to pick the card artwork.
            if(!profile || profile->rowCount()==0 || profile->getComponentVersion("net.minecraft").isEmpty()) {
                QFile file(QDir(instance->instanceRoot()).filePath("mmc-pack.json"));
                if(file.open(QIODevice::ReadOnly)) {
                    const auto components=QJsonDocument::fromJson(file.readAll()).object().value("components").toArray();
                    for(const auto &value:components) {
                        const auto component=value.toObject();manifestVersions.insert(component.value("uid").toString(),component.value("version").toString());
                    }
                }
            }
            auto componentVersion=[profile,&manifestVersions](const QString &uid){
                const auto resolved=profile?profile->getComponentVersion(uid):QString();
                return resolved.isEmpty()?manifestVersions.value(uid):resolved;
            };
            QString game=componentVersion("net.minecraft"),loader="Minecraft";
            for(const auto &pair: {qMakePair(QString("net.fabricmc.fabric-loader"),QString("Fabric")),qMakePair(QString("net.minecraftforge"),QString("Forge")),qMakePair(QString("net.neoforged"),QString("NeoForge")),qMakePair(QString("org.quiltmc.quilt-loader"),QString("Quilt"))})
                if(!componentVersion(pair.first).isEmpty())loader=pair.second;
            rows.append(QVariantMap{{"key","prism:"+instance->id()},{"coverKey",loader=="Minecraft"?QString("vanilla"):loader.toLower()},{"label",instance->name()},{"version",loader+" "+game},{"hours",qRound(instance->totalTimePlayed()/36.0)/100.0},{"launches",0},{"installed",true},{"lastPlayed",false},{"running",instance->isRunning()}});
        }
        const bool changedRows=rows!=m_instances;m_instances=rows;
        if(m_status.isEmpty())m_status=pgTr("Built-in core ready · %1 instances").arg(rows.size());
        auto account=m_app->accounts()->defaultAccount();
        if(account && !account->accountData()->msaClientID.isEmpty() && account->accountData()->msaClientID!=m_app->getMSAClientID()
           && (m_status.startsWith(pgTr("Built-in core ready · %1 instances").section("%1",0,0))
               || m_status==pgTr("Microsoft account mode selected")))
            m_status=pgTr("Microsoft account needs sign-in again: launcher client ID changed. Open Accounts and add the account again.");
        if(changedRows){emit instancesChanged();emit changed();}
        if(!m_pendingInstance.isEmpty()) {
            for(const auto &row:rows)if(row.toMap().value("key").toString()==m_pendingInstance) {
                const auto key=m_pendingInstance;m_pendingInstance.clear();emit instanceReady(key);
                applyPendingArtwork(key);
                if(m_sharedCreating){m_sharedKey=key;reportSharedInstance();}
                break;
            }
        }
    }
    Q_INVOKABLE bool launch(const QString &key){
        if(installing() && key==m_installInstance){m_status=pgTr("Wait for this instance’s installation to finish.");emit changed();return false;}
        if(offlineMode())return launchOffline(key,offlineName());
        m_launchRetried=false;
        auto *instance=lookup(key);if(!instance){m_status=pgTr("Instance unavailable. Refresh the list.");emit changed();return false;}
        if(instance->isRunning() || !instance->canLaunch()){m_status=pgTr("Instance is running or busy.");emit changed();return false;}
        return prepareLaunch(key,[this,key]{launchNow(key);});
    }
    // ---- Settings › Memory: optimize memory (Windows) ----
    bool memoryOptimizerAvailable()const{return MemoryOptimizer::supported();}
    bool optimizingMemory()const{return m_optimizingMemory;}
    Q_INVOKABLE void setOptimizeBeforeLaunch(bool on){m_optimizeBeforeLaunch=on;}
    // Optimize Now: the full optimization, through an elevated helper (UAC).
    Q_INVOKABLE void optimizeMemory(){if(!m_optimizingMemory)runMemoryOptimization(true,{});}
private:
    // Before a launch: the quick, unelevated pass, then the launch itself.
    bool deferForMemory(std::function<void()> launchLater){
        if(!m_optimizeBeforeLaunch || !MemoryOptimizer::supported() || m_optimizingMemory)return false;
        runMemoryOptimization(false,std::move(launchLater));return true;
    }
    void runMemoryOptimization(bool full,std::function<void()> next){
#ifdef Q_OS_WIN
        HANDLE helper=nullptr;
        if(full && !MemoryOptimizer::elevated() && !(helper=MemoryOptimizer::startElevatedPurge())) {
            m_status=pgTr("Full memory optimization needs administrator permission.");emit changed();
            if(next)next();
            return;
        }
        m_optimizingMemory=true;m_status=pgTr("Optimizing memory…");emit changed();
        const quint64 before=MemoryOptimizer::availableBytes();
        auto *worker=QThread::create([full,helper]{
            MemoryOptimizer::trimUserProcesses();
            if(full)(void)(helper ? MemoryOptimizer::waitForPurge(helper) : MemoryOptimizer::purgeSystemLists());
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
    // The launch proper; the instance is looked up again after a deferral.
    bool launchNow(const QString &key){
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || !instance->canLaunch()){m_status=pgTr("Instance is running or busy.");emit changed();return false;}
        rememberLaunch(key,[this,key]{launchNow(key);});
        const bool accepted=m_app->launch(instance);
        m_status=accepted?pgTr("Built-in core is preparing the game. Authentication or download dialogs may appear."):pgTr("Core rejected the launch request.");
        if(accepted)applyProcessPriority(instance);
        emit changed();return accepted;
    }
    void rememberLaunch(const QString &key,std::function<void()> again){
        m_launchKey=key;m_launchStarted=QDateTime::currentDateTime();m_launchAgain=std::move(again);
    }
    // ---- Before a launch: mod check, world backups, memory pass (each may wait) ----
    bool prepareLaunch(const QString &key,std::function<void()> go,int stage=0){
        auto *instance=lookup(key);if(!instance)return false;
        if(stage<1 && m_checkBeforeLaunch) {
            if(m_scanning)return false;
            runLaunchCheck(key,[this,key,go](const QVariantList &issues){
                if(issues.isEmpty()){prepareLaunch(key,go,1);return;}
                m_pendingLaunch=go;m_pendingLaunchKey=key;
                m_status=pgTr("Check the mods before starting");emit changed();
                emit preLaunchIssues(key,issues);
            });
            return true;
        }
        if(stage<2 && m_backupWorlds) {
            const QString root=instance->instanceRoot(),saves=instance->worldDir();const int keep=m_backupKeep;
            if(WorldBackups::anyChanged(root,saves)) {
                m_status=pgTr("Backing up worlds…");emit changed();
                auto *worker=QThread::create([root,saves,keep,this]{m_backupResult=WorldBackups::backUpChanged(root,saves,keep);});
                connect(worker,&QThread::finished,this,[this,worker,key,go]{
                    worker->deleteLater();
                    m_status=m_backupResult<0?pgTr("A world could not be backed up. Starting anyway."):pgTr("Worlds backed up");emit changed();
                    emit worldBackupsChanged(key);
                    prepareLaunch(key,go,2);
                });
                worker->start();return true;
            }
        }
        if(deferForMemory(go))return true;
        go();return true;
    }
    // Game and loader of an instance ("Vanilla" without one).
    QPair<QString,QString> gameAndLoader(MinecraftInstance *instance)const{
        auto *profile=instance->getPackProfile();const auto manifest=manifestComponents(instance);
        auto version=[profile,&manifest](const QString &uid){const auto v=profile?profile->getComponentVersion(uid):QString();return v.isEmpty()?manifest.value(uid):v;};
        QString loader="Vanilla";
        for(const auto &pair:{qMakePair(QString("net.fabricmc.fabric-loader"),QString("Fabric")),qMakePair(QString("net.minecraftforge"),QString("Forge")),qMakePair(QString("net.neoforged"),QString("NeoForge")),qMakePair(QString("org.quiltmc.quilt-loader"),QString("Quilt"))})
            if(!version(pair.first).isEmpty())loader=pair.second;
        return {version("net.minecraft"),loader};
    }
    // The Java this instance will run with, when the launcher does not choose one itself.
    QVariantMap javaIssue(MinecraftInstance *instance,const QString &game,const QString &loader)const{
        auto *settings=instance->settings();
        if(game.isEmpty() || settings->get("IgnoreJavaCompatibility").toBool())return {};
        const bool fixedPath=settings->get("OverrideJavaLocation").toBool() && QFileInfo::exists(settings->get("JavaPath").toString());
        if(m_app->settings()->get("AutomaticJavaSwitch").toBool() && !fixedPath)return {};
        const int current=ModScan::javaMajor(settings->get("JavaVersion").toString());
        const int need=ModScan::requiredJava(game);
        if(current<=0 || (current>=need && !(need<=8 && current>8 && loader!="Vanilla")))return {};
        return {{"kind","java"},{"required",need},{"current",current}};
    }
    // Mod scan off the interface thread (the jar cache travels with it).
    void runLaunchCheck(const QString &key,std::function<void(const QVariantList &)> done){
        auto *instance=lookup(key);if(!instance){done({});return;}
        const auto versions=gameAndLoader(instance);const QString game=versions.first,loader=versions.second;
        const QVariantMap java=javaIssue(instance,game,loader);
        const QString mods=instance->modsRoot(),accepted=QSettings("ProjectGlass","LaunchCheck").value(instance->id()).toString();
        m_scanning=true;
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);
        auto issues=std::make_shared<QVariantList>();auto signature=std::make_shared<QString>();
        auto *worker=QThread::create([cache,issues,signature,mods,loader]{
            *signature=QString::fromLatin1(QCryptographicHash::hash(ModScan::signature(mods).toUtf8(),QCryptographicHash::Sha1).toHex());
            *issues=ModScan::check(ModScan::scan(mods,*cache),loader);
        });
        connect(worker,&QThread::finished,this,[this,worker,cache,issues,signature,java,accepted,done]{
            worker->deleteLater();m_scanning=false;mergeScanCache(*cache);m_lastSignature=*signature;
            QVariantList all=*issues;if(!java.isEmpty())all.prepend(java);
            // "Start anyway" was chosen for exactly this mod set.
            if(!accepted.isEmpty() && accepted==*signature)all.clear();
            done(all);
        });
        worker->start();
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
    Q_INVOKABLE void cancelLaunch(){m_pendingLaunch=nullptr;m_pendingLaunchKey.clear();m_status=pgTr("Launch cancelled");emit changed();}
    Q_INVOKABLE void recheckLaunch(const QString &key){
        if(m_scanning)return;
        runLaunchCheck(key,[this,key](const QVariantList &issues){emit launchCheckUpdated(key,issues);});
    }
    Q_INVOKABLE void setLaunchCheck(bool on){m_checkBeforeLaunch=on;}
    Q_INVOKABLE void setWorldBackups(bool on,int keep){m_backupWorlds=on;m_backupKeep=qBound(1,keep,100);}
    // Disables the named jar files of an instance's mods folder.
    Q_INVOKABLE bool disableModFiles(const QString &key,const QStringList &files){
        auto *instance=lookup(key);if(!instance || instance->isRunning())return false;
        bool ok=true;
        for(const auto &name:files){
            if(name.contains('/') || name.contains('\\'))continue;
            const QFileInfo file(QDir(instance->modsRoot()).filePath(name.trimmed()));
            if(!file.exists()){ok=false;continue;}
            Resource resource{file};ok=resource.enable(EnableAction::DISABLE) && ok;
        }
        refreshEditor();return ok;
    }
    // Disables mods by id: the first file that declares each one.
    Q_INVOKABLE bool disableModIds(const QString &key,const QStringList &ids){
        auto *instance=lookup(key);if(!instance)return false;
        QStringList files;
        for(const auto &jar:ModScan::scan(instance->modsRoot(),m_scanCache))
            for(const auto &id:ids)if(jar.ids.contains(id) && !files.contains(jar.file))files<<jar.file;
        return !files.isEmpty() && disableModFiles(key,files);
    }
    // Keeps the newest file of each mod in `files` (by date), disabling the others.
    Q_INVOKABLE bool keepNewestModFiles(const QString &key,const QStringList &files){
        auto *instance=lookup(key);if(!instance || files.size()<2)return false;
        QFileInfoList infos;for(const auto &f:files)infos<<QFileInfo(QDir(instance->modsRoot()).filePath(f.trimmed()));
        std::sort(infos.begin(),infos.end(),[](const QFileInfo &a,const QFileInfo &b){return a.lastModified()>b.lastModified();});
        QStringList older;for(int i=1;i<infos.size();++i)older<<infos.at(i).fileName();
        return disableModFiles(key,older);
    }
    // A Java of the needed version for this instance: an installed one, else the automatic download.
    Q_INVOKABLE void useCompatibleJava(const QString &key,int major){
        auto *list=m_app->javalist();auto *instance=lookup(key);if(!list || !instance)return;
        auto task=list->getLoadTask();
        auto apply=[this,key,major,list]{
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
        };
        if(!task){apply();return;}
        connect(task.get(),&Task::finished,this,apply,Qt::SingleShotConnection);
    }
    // Crash sheet buttons. relaunch: start again afterwards.
    Q_INVOKABLE void applyLaunchFix(const QString &key,const QVariantMap &action){
        auto *instance=lookup(key);if(!instance)return;
        const QString id=action.value("id").toString();
        bool ok=true;
        if(id=="openReport" || id=="openLog" || id=="openNative"){QDesktopServices::openUrl(QUrl::fromLocalFile(action.value("path").toString()));return;}
        if(id=="openMods"){QDesktopServices::openUrl(QUrl::fromLocalFile(instance->modsRoot()));return;}
        if(id=="disableMods")ok=disableModIds(key,action.value("mods").toStringList());
        else if(id=="disableFiles")ok=disableModFiles(key,action.value("files").toStringList());
        else if(id=="keepNewest")ok=keepNewestModFiles(key,action.value("files").toStringList());
        else if(id=="setMemory"){
            auto *settings=instance->settings();
            settings->set("OverrideMemory",true);settings->set("MaxMemAlloc",action.value("mb").toInt());
            settings->set("MinMemAlloc",qMin(settings->get("MinMemAlloc").toInt(),action.value("mb").toInt()));
        }
        else if(id=="useJava"){useCompatibleJava(key,action.value("required").toInt());}
        if(!ok){m_status=pgTr("Could not change the mod files. Open the mods folder to fix them by hand.");emit changed();return;}
        if(action.value("relaunch").toBool()){
            if(id=="useJava")QTimer::singleShot(600,this,[this,key]{launch(key);});
            else launch(key);
        }
    }
private:
    // ---- After a launch: why it stopped, for the crash sheet ----
    void launchFailed(const QString &reason){
        m_status=pgTr("Launch failed · ")+reason;emit changed();
        diagnoseLaunch(m_launchKey,reason,false);
    }
    // NeoForge shows mod loading errors on its own screen, and closing that exits
    // with code 0: to the core a normal end, though the game never got past it.
    void launchEnded(){diagnoseLaunch(m_launchKey,QString(),true);}
    void diagnoseLaunch(const QString &key,const QString &reason,bool exitedNormally){
        auto *instance=lookup(key);if(!instance)return;
        const QString gameRoot=instance->gameRoot(),mods=instance->modsRoot();const QDateTime since=m_launchStarted;
        const auto versions=gameAndLoader(instance);const QString game=versions.first,loader=versions.second;
        auto result=std::make_shared<LaunchDiagnosis::Result>();auto duplicates=std::make_shared<QVariantList>();
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);
        auto *worker=QThread::create([result,duplicates,cache,gameRoot,since,mods,loader]{
            *result=LaunchDiagnosis::diagnose(gameRoot,since);
            using LaunchDiagnosis::Kind;
            if(result->kind==Kind::DuplicateMods || result->kind==Kind::WrongLoaderMods || result->kind==Kind::MissingMods)
                for(const auto &issue:ModScan::check(ModScan::scan(mods,*cache),loader))*duplicates<<issue;
        });
        connect(worker,&QThread::finished,this,[=,this]{
            worker->deleteLater();mergeScanCache(*cache);
            using LaunchDiagnosis::Kind;
            if(result->kind==Kind::EarlyWindowRace && !m_launchRetried && !exitedNormally) {
                m_launchRetried=true;m_status=pgTr("NeoForge stopped at a startup timing fault. Starting again…");emit changed();
                QTimer::singleShot(1500,this,[this]{if(m_launchAgain)m_launchAgain();});
                return;
            }
            const bool modProblem=result->kind==Kind::ModLoading || result->kind==Kind::MissingMods || result->kind==Kind::IncompatibleMods ||
                                  result->kind==Kind::DuplicateMods || result->kind==Kind::WrongLoaderMods;
            if(exitedNormally && !modProblem)return;
            // A launch error before the game ran: only Java's are explained here.
            const bool javaError=!result->gameRan && reason.contains("Java",Qt::CaseInsensitive);
            if(result->kind==Kind::Unknown && result->reportPath.isEmpty() && result->nativePath.isEmpty() && !javaError)return;
            emit launchDiagnosed(crashSheet(key,*result,*duplicates,game,loader,reason,javaError));
        });
        worker->start();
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
        emit launchDiagnosed(crashSheet(key,r,QVariantList(),"1.20.1","NeoForge",pgTr("Game crashed."),false));
    }
    QVariantMap crashSheet(const QString &key,const LaunchDiagnosis::Result &r,const QVariantList &scan,const QString &game,const QString &loader,const QString &reason,bool javaError){
        using LaunchDiagnosis::Kind;
        auto *instance=lookup(key);
        QVariantMap sheet=LaunchDiagnosis::toMap(r);
        QVariantList actions;
        auto action=[&actions](const QString &id,const QString &label,QVariantMap extra=QVariantMap()){
            extra["id"]=id;extra["label"]=label;actions<<extra;
        };
        QString title=pgTr("The game crashed"),message;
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
            for(int i=0;i<qMin(2,int(r.suspects.size()));++i)
                action("disableMods",pgTr("Disable %1 and start again").arg(r.suspects.at(i)),{{"mods",QStringList{r.suspects.at(i)}},{"relaunch",true},{"primary",i==0}});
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
                action("useJava",pgTr("Use Java %1 and start again").arg(need),{{"required",need},{"relaunch",true},{"primary",true}});
            } else {
                message=!r.description.isEmpty()?r.description:pgTr("No known cause was found. The crash report says what the game was doing.");
                for(int i=0;i<qMin(2,int(r.suspects.size()));++i)
                    action("disableMods",pgTr("Disable %1 and start again").arg(r.suspects.at(i)),{{"mods",QStringList{r.suspects.at(i)}},{"relaunch",true}});
            }
        }
        if(!r.reportPath.isEmpty())action("openReport",pgTr("Crash report"),{{"path",r.reportPath}});
        if(!r.logPath.isEmpty())action("openLog",pgTr("Game log"),{{"path",r.logPath}});
        if(!r.nativePath.isEmpty())action("openNative",pgTr("Java crash log"),{{"path",r.nativePath}});
        sheet["key"]=key;sheet["instance"]=instance?instance->name():QString();
        sheet["title"]=title;sheet["message"]=message;sheet["actions"]=actions;
        sheet["game"]=game;sheet["loader"]=loader;
        return sheet;
    }
    static bool disableMod(MinecraftInstance *instance,const QString &modId){
        for(const auto &file:QDir(instance->modsRoot()).entryInfoList({"*.jar"},QDir::Files)) {
            Mod mod(file);
            if(ModUtils::process(mod,ModUtils::ProcessingLevel::BasicInfoOnly) && mod.details().mod_id==modId)return mod.enable(EnableAction::DISABLE);
        }
        return false;
    }
    bool launchOfflineNow(const QString &key,const QString &player){
        auto *instance=lookup(key);
        if(!instance || !instance->canLaunch() || instance->isRunning()){m_status=pgTr("Instance unavailable or busy.");emit changed();return false;}
        auto account=MinecraftAccount::createOffline(player);
        if(!account){m_status=pgTr("Could not create offline profile.");emit changed();return false;}
        m_status=pgTr("Preparing offline play · ")+player;emit changed();
        rememberLaunch(key,[this,key,player]{launchOfflineNow(key,player);});
        const bool accepted=m_app->launch(instance,LaunchMode::Offline,nullptr,account,player);
        if(accepted)applyProcessPriority(instance);
        if(!accepted){m_status=pgTr("Offline launch was not accepted.");emit changed();}return accepted;
    }
public:
    MinecraftInstance *instanceForKey(const QString &key)const{return lookup(key);}
    Q_INVOKABLE void openInstance(const QString &key){auto *instance=lookup(key);if(instance)QDesktopServices::openUrl(QUrl::fromLocalFile(instance->instanceRoot()));}
    Q_INVOKABLE void promptOffline(const QString &key){bool ok=false;auto name=QInputDialog::getText(nullptr,pgTr("Play offline"),pgTr("Player name (3–16 letters, digits or underscores):"),QLineEdit::Normal,"Player",&ok);if(ok)launchOffline(key,name);}
    Q_INVOKABLE bool launchOffline(const QString &key,const QString &name){
        if(installing() && key==m_installInstance){m_status=pgTr("Wait for this instance’s installation to finish.");emit changed();return false;}
        auto *instance=lookup(key);const QString player=name.trimmed();
        if(!instance || !instance->canLaunch() || instance->isRunning()){m_status=pgTr("Instance unavailable or busy.");emit changed();return false;}
        if(!QRegularExpression("^[A-Za-z0-9_]{3,16}$").match(player).hasMatch()){m_status=pgTr("Use a player name with 3–16 letters, digits or underscores.");emit changed();return false;}
        m_launchRetried=false;
        return prepareLaunch(key,[this,key,player]{launchOfflineNow(key,player);});
    }
    Q_INVOKABLE QString microsoftClientId()const{return m_app->getMSAClientID();}
    Q_INVOKABLE void setMicrosoftClientId(const QString &id){if(!QRegularExpression("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$").match(id.trimmed()).hasMatch()){m_status=pgTr("Invalid Microsoft application client ID");emit changed();return;}m_app->settings()->set("MSAClientIDOverride",id.trimmed());m_status=pgTr("Microsoft client ID saved");emit changed();}
    bool installing()const{return !m_installTask.isNull();}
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
        const QMap<QString,QString> loaders{{"Fabric","net.fabricmc.fabric-loader"},{"Forge","net.minecraftforge"},
                                          {"NeoForge","net.neoforged"},{"Quilt","org.quiltmc.quilt-loader"}};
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
            // The author has disabled third-party downloads for this file.
            static const QMap<QString,QString> sections{{"Mods","mc-mods"},{"Resource packs","texture-packs"},{"Shaders","shaders"},{"Modpacks","modpacks"}};
            QDesktopServices::openUrl(QUrl(QString("https://www.curseforge.com/minecraft/%1/%2/files/%3")
                .arg(sections.value(category,"mc-mods"),slug.isEmpty()?projectId:slug,parsed->fileId.toString())));
            return reject(pgTr("The author only allows this file to be downloaded from CurseForge. Opened its page in your browser."));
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
        const auto manifest=manifestComponents(instance);
        auto componentVersion=[profile,&manifest](const QString &uid){
            const auto resolved=profile?profile->getComponentVersion(uid):QString();
            return resolved.isEmpty()?manifest.value(uid):resolved;
        };
        const QString game=componentVersion("net.minecraft");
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
                if(!componentVersion("net.fabricmc.fabric-loader").isEmpty())loaders|=ModPlatform::Fabric;
                if(!componentVersion("org.quiltmc.quilt-loader").isEmpty())loaders|=ModPlatform::Quilt|ModPlatform::Fabric;
                if(!componentVersion("net.minecraftforge").isEmpty())loaders|=ModPlatform::Forge;
                if(!componentVersion("net.neoforged").isEmpty())loaders|=ModPlatform::NeoForge;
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
    Q_INVOKABLE QVariantMap instanceDetails(const QString &key)const {return details(key,true);}
    QVariantMap details(const QString &key,bool parseNow)const {
        auto *instance=lookup(key);if(!instance)return {{"key",key},{"error",pgTr("Instance unavailable")}};
        auto data=InstanceEditorFiles::snapshot(instance->instanceRoot(),editorFolders(instance));
        auto mods=data.value("mods").toList();
        for(auto &entry:mods){auto row=entry.toMap();QFileInfo file(QUrl(row.value("source").toString()).toLocalFile());
            const auto cacheKey=modCacheKey(file);
            if(!m_modDisplayCache.contains(cacheKey)) {
                if(parseNow)parseMod(file);
                // Each one opens a jar. The editor shows file names until parseQueuedMods is done.
                else{if(!m_modParseQueue.contains(file.absoluteFilePath()))m_modParseQueue.append(file.absoluteFilePath());m_modParser->start();}
            }
            const auto info=m_modDisplayCache.value(cacheKey);for(auto it=info.begin();it!=info.end();++it)if(!it.value().toString().isEmpty())row.insert(it.key(),it.value());entry=row;
        }data.insert("mods",mods);
        auto *settings=instance->settings();
        data.insert("key",key);data.insert("name",instance->name());data.insert("notes",instance->notes());
        data.insert("javaPath",settings->get("JavaPath").toString());data.insert("javaArgs",settings->get("JvmArgs").toString());
        data.insert("useDefaultMemory",!settings->get("OverrideMemory").toBool());data.insert("memoryMiB",settings->get("MaxMemAlloc").toInt());
        data.insert("useDefaultOptions",settings->contains("UseDefaultOptions")?settings->get("UseDefaultOptions").toBool():true);
        data.insert("running",instance->isRunning());return data;
    }
    Q_INVOKABLE void watchInstance(const QString &key) {m_editorKey=key;refreshEditor();}
    Q_INVOKABLE void refreshEditor() {
        const auto old=m_editorDetails;
        if(m_editorKey.isEmpty())m_editorDetails.clear();else m_editorDetails=details(m_editorKey,false);
        const auto watched=m_editorWatcher->directories()+m_editorWatcher->files();if(!watched.isEmpty())m_editorWatcher->removePaths(watched);
        if(auto *instance=lookup(m_editorKey)) {
            QStringList paths{instance->instanceRoot()};
            for(const auto &path:editorFolders(instance))if(QFileInfo(path).exists())paths.append(path);
            const QDir game(instance->gameRoot());
            for(const auto &path:{QDir(instance->instanceRoot()).filePath("instance.cfg"),QDir(instance->instanceRoot()).filePath("mmc-pack.json"),game.filePath("servers.dat"),game.filePath("logs"),game.filePath("logs/latest.log"),game.filePath("crash-reports")})if(QFileInfo(path).exists())paths.append(path);
            paths.removeDuplicates();m_editorWatcher->addPaths(paths);
        }
        if(old!=m_editorDetails)emit editorDetailsChanged();
    }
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
            if(patch.contains("javaPath")) {
                const auto value=patch.value("javaPath").toString().trimmed();settings->set("OverrideJavaLocation",!value.isEmpty());
                if(!value.isEmpty())settings->set("JavaPath",value);
            }
            if(patch.contains("javaArgs")) {
                const auto value=patch.value("javaArgs").toString();settings->set("OverrideJavaArgs",!value.isEmpty());
                if(!value.isEmpty())settings->set("JvmArgs",value);
            }
        }
        m_status=pgTr("Instance settings saved");refresh();refreshEditor();emit changed();return true;
    }
    Q_INVOKABLE bool importEditorAsset(const QString &key,const QString &bucket,const QUrl &source) {
        auto *instance=editableInstance(key);if(!instance)return false;
        auto *model=editorResourceModel(instance,bucket);if(!model || !source.isLocalFile())return editorError(pgTr("Choose a local mod or pack file"));
        const QFileInfo file(source.toLocalFile());const auto name=file.fileName();
        if(!file.isFile() || file.isSymLink() || !file.isReadable())return editorError(pgTr("Cannot read the selected file"));
        if(QFileInfo::exists(model->dir().filePath(name)) || QFileInfo::exists(model->dir().filePath(name+".disabled")))return editorError(pgTr("A file with this name is already installed"));
        if(!QDir().mkpath(model->dir().absolutePath()) || !model->installResource(file.absoluteFilePath()))return editorError(pgTr("Could not import ")+name);
        model->startWatching();refreshEditor();m_status=pgTr("Imported ")+name;emit changed();return true;
    }
    // Several dropped files at once. Returns a one-line summary for the notice.
    Q_INVOKABLE QString importEditorAssets(const QString &key,const QString &bucket,const QVariantList &sources) {
        auto *instance=editableInstance(key);if(!instance)return m_status;
        auto *model=editorResourceModel(instance,bucket);
        const auto folder=editorFolders(instance).value(bucket);
        if(folder.isEmpty() || bucket=="game")return pgTr("Files cannot be added here.");
        static const QMap<QString,QStringList> suffixes{{"mods",{"jar","zip","litemod","disabled"}},{"resourcePacks",{"zip"}},
            {"shaderPacks",{"zip"}},{"screenshots",{"png","jpg","jpeg","webp"}}};
        QStringList added,skipped;
        for(const auto &value:sources) {
            const QUrl url=value.toUrl().isValid()?value.toUrl():QUrl(value.toString());
            if(!url.isLocalFile()){skipped<<url.fileName();continue;}
            const QFileInfo file(url.toLocalFile());const auto name=file.fileName();
            if(file.isSymLink() || !file.isReadable()){skipped<<name;continue;}
            if(QFileInfo::exists(QDir(folder).filePath(name)) || QFileInfo::exists(QDir(folder).filePath(name+".disabled"))){skipped<<name;continue;}
            bool ok=false;
            if(bucket=="worlds") {
                // A save folder (level.dat inside).
                ok=file.isDir() && QFileInfo::exists(QDir(file.absoluteFilePath()).filePath("level.dat")) && QDir().mkpath(folder) &&
                   FS::copy(file.absoluteFilePath(),QDir(folder).filePath(name))();
            } else if(file.isFile() && suffixes.value(bucket).contains(file.suffix().toLower())) {
                if(model)ok=QDir().mkpath(model->dir().absolutePath()) && model->installResource(file.absoluteFilePath());
                else ok=QDir().mkpath(folder) && QFile::copy(file.absoluteFilePath(),QDir(folder).filePath(name));
            }
            (ok?added:skipped)<<name;
        }
        if(model)model->startWatching();
        refreshEditor();
        QString summary=added.isEmpty()?QString():(added.size()==1?pgTr("Added %1").arg(added.first()):pgTr("Added %1 files").arg(added.size()));
        if(!skipped.isEmpty()) {
            const auto note=pgTr("Skipped %1 (unsupported, unreadable or already installed): %2").arg(skipped.size()).arg(skipped.mid(0,4).join(", ")+(skipped.size()>4?"…":""));
            summary=summary.isEmpty()?note:summary+" · "+note;
        }
        m_status=summary;emit changed();return summary;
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
    Q_INVOKABLE bool applyEditorUpdates(const QVariantList &indices) {
        if(!m_updateCheck || m_updateChecking || installing())return false;
        auto *instance=editableInstance(m_updateKey);if(!instance)return false;
        QList<int> chosen;for(const auto &value:indices)chosen<<value.toInt();
        if(chosen.isEmpty())return editorError(pgTr("Select at least one update."));
        auto *task=m_updateCheck->downloads(chosen);
        // Undo last update: the replaced files and the metadata, put aside first.
        {
            QStringList files;
            for(const auto &u:m_resourceUpdates){const auto m=u.toMap();if(chosen.contains(m.value("index").toInt()))files<<m.value("fileName").toString();}
            const QString set=ModRollback::begin(instance->instanceRoot(),m_updateBucket,editorFolders(instance).value(m_updateBucket),files);
            const QString key=m_updateKey;
            connect(task,&Task::succeeded,this,[this,set,key]{ModRollback::finish(set);emit modRollbackChanged(key);});
            connect(task,&Task::failed,this,[set]{ModRollback::discard(set);});
            connect(task,&Task::aborted,this,[set]{ModRollback::discard(set);});
        }
        QPointer<ResourceUpdateCheck> check=m_updateCheck;
        connect(task,&Task::finished,this,[check]{if(check){check->resumeWatching();check->deleteLater();}});
        m_updateCheck=nullptr;m_resourceUpdates.clear();m_updateStatus.clear();emit resourceUpdatesChanged();
        m_installInstance=m_updateKey;
        return runInstall(task,(chosen.size()==1?pgTr("Updated 1 file"):pgTr("Updated %1 files").arg(chosen.size())));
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
        m_loginCode.clear();m_loginUrl.clear();m_status=pgTr("Preparing Microsoft sign-in");emit changed();
        connect(task,&AuthFlow::authorizeWithBrowserWithExtra,this,[this](QString url,QString code,int){m_loginUrl=url;m_loginCode=code;emit changed();});
        connect(task,&Task::status,this,[this](const QString &status){m_status=status;emit changed();});
        connect(task,&Task::succeeded,this,[this,task]{
            auto *accounts=m_app->accounts();int existing=-1;
            for(int i=0;i<accounts->count();++i)if(accounts->at(i)->profileId()==m_loginAccount->profileId())existing=i;
            if(existing>=0)accounts->removeAccount(accounts->index(existing,0));
            accounts->addAccount(m_loginAccount);accounts->setDefaultAccount(m_loginAccount);
            m_loginTask=nullptr;task->deleteLater();setOfflineMode(false);m_status=pgTr("Microsoft account added");emit changed();
        });
        connect(task,&Task::failed,this,[this,task](const QString &reason){m_status=pgTr("Sign-in failed: ")+reason;m_loginTask=nullptr;task->deleteLater();emit changed();});
        connect(task,&Task::aborted,this,[this,task]{m_status=pgTr("Sign-in cancelled");m_loginTask=nullptr;task->deleteLater();emit changed();});
        task->start();
    }
    bool signingIn()const{return !m_loginTask.isNull();}
    Q_INVOKABLE void copyLoginCode(){QApplication::clipboard()->setText(m_loginCode);}
    QString loginQr()const {
        if(m_loginUrl.isEmpty())return {};
        QUrl url(m_loginUrl);if(!m_loginCode.isEmpty()){QUrlQuery query(url);query.addQueryItem("otc",m_loginCode);url.setQuery(query);}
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
    Q_INVOKABLE void openAccounts(){m_app->ShowGlobalSettings(nullptr,"accounts");}
    Q_INVOKABLE void openCoreSettings(){m_app->ShowGlobalSettings(nullptr);}
    // ---- Settings page: core (Prism) settings, Java, updates, priority ----
    // Read/write a registered global setting by key (JvmArgs, PreLaunchCommand,
    // MinecraftWinWidth, UseDiscreteGpu, CustomVersionType, …). Unknown keys
    // are ignored rather than created.
    Q_INVOKABLE QVariant coreSetting(const QString &key)const{auto settings=m_app->settings();return settings->contains(key)?settings->get(key):QVariant();}
    Q_INVOKABLE void setCoreSetting(const QString &key,const QVariant &value){
        auto settings=m_app->settings();if(!settings->contains(key))return;
        // Default options.txt: turning it on or choosing another file replaces every instance's options once more.
        const bool renew=(key=="DefaultOptionsEnabled" && value.toBool() && !settings->get(key).toBool())
                         || (key=="DefaultOptionsFile" && value.toString()!=settings->get(key).toString());
        settings->set(key,value);
        if(renew)settings->set("DefaultOptionsStamp",QUuid::createUuid().toString(QUuid::WithoutBraces));
    }
    Q_INVOKABLE QString localFilePath(const QUrl &url)const{return url.toLocalFile();}
    // Card background: a copy in the instance folder (InstanceBackground).
    // Empty when the file is not an acceptable picture.
    Q_INVOKABLE QString storeInstanceBackground(const QString &key,const QUrl &source){
        auto *instance=lookup(key);
        return instance?InstanceBackground::store(instance->instanceRoot(),source.toLocalFile()):QString();
    }
    Q_INVOKABLE void removeInstanceBackground(const QString &key){
        if(auto *instance=lookup(key))InstanceBackground::remove(instance->instanceRoot());
    }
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
        m_refreshSoon->start();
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
    // Detected Java runtimes: [{path, version, arch}], refreshed on request.
    Q_INVOKABLE QVariantList javaInstalls()const{return m_javaInstalls;}
    Q_INVOKABLE bool javaScanning()const{return m_javaScanning;}
    Q_INVOKABLE void refreshJavaInstalls(){
        auto *list=m_app->javalist();if(!list||m_javaScanning)return;
        auto task=list->getLoadTask(true);if(!task)return;
        m_javaScanning=true;emit changed();
        connect(task.get(),&Task::finished,this,[this,list]{
            m_javaInstalls.clear();
            for(int i=0;i<list->count();i++) {
                const auto java=std::dynamic_pointer_cast<JavaInstall>(list->at(i));
                if(java)m_javaInstalls.append(QVariantMap{{"path",java->path},{"version",java->id.toString()},{"arch",java->arch}});
            }
            m_javaScanning=false;emit changed();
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
        connect(task,&Task::progress,this,[this](qint64 current,qint64 total){m_fontProgress=total>0?qBound(0.0,double(current)/double(total),1.0):0;emit interfaceFontChanged();});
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
    int languageRevision()const{return m_languageRevision;}
    // Settings › General › Interface size (InterfaceScale.h): the saved value
    // and the one this session started with; a change applies after restart.
    Q_INVOKABLE double interfaceScale()const{return InterfaceScale::saved();}
    Q_INVOKABLE double sessionInterfaceScale()const{const double v=qEnvironmentVariable("QT_SCALE_FACTOR").toDouble();return v>0?v:1.0;}
    Q_INVOKABLE void setInterfaceScale(double value){InterfaceScale::save(value);}
    Q_INVOKABLE bool restartLauncher(){return InterfaceScale::restart();}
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
    bool backingUpWorlds()const{return m_backingUp;}
    // Every world now, also those unchanged since their last backup.
    Q_INVOKABLE void backUpWorldsNow(const QString &key){
        auto *instance=lookup(key);if(!instance || m_backingUp)return;
        const QString root=instance->instanceRoot(),saves=instance->worldDir();const int keep=m_backupKeep;
        m_backingUp=true;m_status=pgTr("Backing up worlds…");emit changed();emit worldBackupsChanged(key);
        auto *worker=QThread::create([root,saves,keep,this]{
            int saved=0;
            for(const auto &world:QDir(saves).entryInfoList(QDir::Dirs|QDir::NoDotAndDotDot)){
                if(!QFileInfo::exists(QDir(world.absoluteFilePath()).filePath("level.dat")))continue;
                if(!WorldBackups::zipWorld(world.absoluteFilePath(),QDir(QDir(WorldBackups::root(root)).filePath(world.fileName())).filePath(WorldBackups::stamp()+".zip"))){saved=-1;break;}
                WorldBackups::prune(root,world.fileName(),keep);++saved;
            }
            m_backupResult=saved;
        });
        connect(worker,&QThread::finished,this,[this,worker,key]{
            worker->deleteLater();m_backingUp=false;
            m_status=m_backupResult<0?pgTr("A world could not be backed up."):m_backupResult==0?pgTr("This instance has no worlds yet."):(m_backupResult==1?pgTr("Backed up 1 world."):pgTr("Backed up %1 worlds.").arg(m_backupResult));
            emit changed();emit worldBackupsChanged(key);
        });
        worker->start();
    }
    Q_INVOKABLE QString restoreWorldBackup(const QString &key,const QString &path){
        auto *instance=lookup(key);if(!instance)return pgTr("Instance unavailable");
        if(instance->isRunning())return pgTr("Close the game before restoring a world.");
        const QString error=WorldBackups::restore(instance->instanceRoot(),instance->worldDir(),path);
        if(error.isEmpty()){m_status=pgTr("World restored");emit changed();}
        emit worldBackupsChanged(key);refreshEditor();
        return error;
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
    Q_INVOKABLE bool undoModUpdate(const QString &key){
        auto *instance=lookup(key);if(!instance)return false;
        if(instance->isRunning())return editorError(pgTr("Close the game before undoing an update."));
        const auto last=ModRollback::latest(instance->instanceRoot());if(last.isEmpty())return false;
        const bool ok=ModRollback::undo(last.value("set").toString());
        m_status=ok?pgTr("The last update was undone"):pgTr("Some files could not be put back");emit changed();
        emit modRollbackChanged(key);refreshEditor();return ok;
    }
    // ---- Launch › Import from another launcher ----
    Q_INVOKABLE QVariantList foreignInstances()const{return ForeignInstances::findInstalled(m_app->instances()?m_app->instances()->primaryDir():QString());}
    Q_INVOKABLE QVariantList scanForeignFolder(const QUrl &folder)const{
        return ForeignInstances::scanFolder(folder.toLocalFile(),m_app->instances()?m_app->instances()->primaryDir():QString());
    }
    // One after another: the install slot takes one task at a time.
    Q_INVOKABLE bool importForeignInstances(const QVariantList &items){
        if(installing()){m_status=pgTr("Finish the current installation before importing.");emit changed();return false;}
        for(const auto &item:items)m_importQueue<<item.toMap();
        m_importTotal=m_importQueue.size();m_importDone=0;m_importFailed.clear();
        importNextForeign();return true;
    }
    Q_INVOKABLE int importRemaining()const{return m_importQueue.size()+(m_importActive?1:0);}
    // ---- Download page: what an instance already has (installedContentReady) ----
    // { projects: Modrinth / CurseForge project ids, modIds, files }
    Q_INVOKABLE bool requestInstalledContent(const QString &key,const QString &category){
        auto *instance=lookup(key);if(!instance)return false; // not loaded yet: ask again
        const QString folder=category=="Mods"?instance->modsRoot():category=="Resource packs"?instance->resourcePacksDir():category=="Shaders"?instance->shaderPacksDir():QString();
        if(folder.isEmpty())return true;
        auto cache=std::make_shared<QHash<QString,ModScan::JarInfo>>(m_scanCache);auto out=std::make_shared<QVariantMap>();
        const bool mods=category=="Mods";
        auto *worker=QThread::create([cache,out,folder,mods]{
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
        });
        connect(worker,&QThread::finished,this,[this,worker,cache,out,key,category]{
            worker->deleteLater();mergeScanCache(*cache);emit installedContentReady(key,category,*out);
        });
        worker->start();return true;
    }signals:
    // The crash sheet (Main.qml, crashSheet): LaunchDiagnosis::toMap plus key, title, message, actions.
    void launchDiagnosed(const QVariantMap &sheet);
    // The launch check sheet: issues found before a launch, and after "Check again".
    void preLaunchIssues(const QString &key,const QVariantList &issues);
    void launchCheckUpdated(const QString &key,const QVariantList &issues);
    void launchFixApplied(const QString &key,const QString &message);
    void worldBackupsChanged(const QString &key);
    void modRollbackChanged(const QString &key);
    void foreignImportFinished(bool success,const QString &message);
    void installedContentReady(const QString &key,const QString &category,const QVariantMap &content);
    void downloadSourcesTesting();
    void downloadSourcesTested(const QVariantMap &speeds);
    void localPackImportFinished(bool success, const QString &message);
    void screenColorPicked(const QString &color);
    void editorDetailsChanged();
    void resourceUpdatesChanged();
    void resourceUpdatesChecked(bool success,int count,const QString &message);
    void instanceReady(const QString &key);
    // A modpack's icon was stored as this instance's card picture (file URL).
    void instanceArtworkReady(const QString &key,const QString &url);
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
    void updateStateChanged();
private:
    bool m_testingSources=false;QVariantMap m_sourceSpeeds;
    QTranslator m_interfaceTranslator;int m_languageRevision=0;
    bool m_optimizeBeforeLaunch=false,m_optimizingMemory=false;
    mutable QHash<QString,QVariantMap> m_modDisplayCache;
    QPointer<AccountList> m_observedAccounts;
    QPointer<ExternalUpdater> m_observedUpdater;
    QPointer<AuthFlow> m_loginTask;
    MinecraftAccountPtr m_loginAccount;
    QString m_loginCode,m_loginUrl;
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
    static QString modCacheKey(const QFileInfo &file){return file.absoluteFilePath()+":"+QString::number(file.size())+":"+QString::number(file.lastModified().toMSecsSinceEpoch());}
    void parseMod(const QFileInfo &file)const{
        QVariantMap info;Mod mod(file);
        if(ModUtils::process(mod)){info.insert("name",mod.name());info.insert("version",mod.version());auto icon=mod.icon(QSize(64,64),Qt::KeepAspectRatio);if(!icon.isNull()){QByteArray bytes;QBuffer out(&bytes);out.open(QIODevice::WriteOnly);icon.save(&out,"PNG");info.insert("icon","data:image/png;base64,"+QString::fromLatin1(bytes.toBase64()));}}
        m_modDisplayCache.insert(modCacheKey(file),info);
    }
    // A few jars per turn of the event loop, so hundreds of them never stop the
    // window or the reading of a starting game's output.
    void parseQueuedMods(){
        QElapsedTimer turn;turn.start();
        while(!m_modParseQueue.isEmpty() && !turn.hasExpired(12))parseMod(QFileInfo(m_modParseQueue.takeFirst()));
        if(m_modParseQueue.isEmpty()){m_modParser->stop();m_editorReload->start();}
    }
    // A running game writes its log all the time and a refresh covers every mod,
    // so it runs at most once a second then.
    void queueEditorReload(){
        auto *instance=lookup(m_editorKey);const bool running=instance && instance->isRunning();
        if(running && m_editorReload->isActive())return;
        m_editorReload->setInterval(running?1000:120);m_editorReload->start();
    }
    MinecraftInstance *editableInstance(const QString &key) {
        auto *instance=lookup(key);
        if(!instance || instance->isRunning() || (installing() && m_installInstance==key)){editorError(pgTr("Stop the instance and finish its installation before changing files"));return nullptr;}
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
    // Component uid → version straight from the instance's mmc-pack.json,
    // for when its PackProfile has not been loaded.
    static QHash<QString,QString> manifestComponents(MinecraftInstance *instance){
        QHash<QString,QString> versions;
        QFile file(QDir(instance->instanceRoot()).filePath("mmc-pack.json"));
        if(!file.open(QIODevice::ReadOnly))return versions;
        const auto components=QJsonDocument::fromJson(file.readAll()).object().value("components").toArray();
        for(const auto &value:components) {
            const auto component=value.toObject();
            versions.insert(component.value("uid").toString(),component.value("version").toString());
        }
        return versions;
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
        connect(task,&Task::status,this,[this](const QString &status){m_status=status;emit changed();});
        connect(task,&Task::progress,this,[this](qint64 current,qint64 total){m_installProgress=total>0?qBound(0.0,double(current)/double(total),1.0):0;emit changed();});
        connect(task,&Task::succeeded,this,[this,task,what]{m_installTask=nullptr;m_installInstance.clear();m_installProgress=1;m_status=pgTr("Installation complete");m_sharedInstalled=true;refresh();refreshEditor();emit changed();if(m_sharedCreating)reportSharedInstance();if(!what.isEmpty())emit downloadCompleted(what);task->deleteLater();});
        connect(task,&Task::failed,this,[this,task](const QString &reason){m_installTask=nullptr;m_installInstance.clear();m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();m_status=pgTr("Installation failed · ")+reason;failSharedInstance(m_status);emit changed();task->deleteLater();});
        connect(task,&Task::aborted,this,[this,task]{m_installTask=nullptr;m_installInstance.clear();m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();m_status=pgTr("Installation cancelled");failSharedInstance(m_status);emit changed();task->deleteLater();});
        m_status=pgTr("Preparing installation…");emit changed();task->start();return true;
    }
    MinecraftInstance *lookup(const QString &key)const{return key.startsWith("prism:") && m_app->instances()?m_app->instances()->getInstanceById(key.mid(6)):nullptr;}
    // After a modpack install: its project icon becomes the card picture
    // (download page: the known icon; local file: looked up by hash).
    void applyPendingArtwork(const QString &key){
        const QUrl icon=m_pendingArtwork;const QString pack=m_pendingArtworkPack;
        m_pendingArtwork=QUrl();m_pendingArtworkPack.clear();
        auto *instance=lookup(key);
        if(!instance || (icon.isEmpty() && pack.isEmpty()))return;
        const QString root=instance->instanceRoot();
        auto store=[this,key,root](const QUrl &url){
            ModpackArtwork::store(m_app->network(),this,url,root,[this,key](const QString &stored){
                if(!stored.isEmpty())emit instanceArtworkReady(key,stored);
            });
        };
        if(!icon.isEmpty())return store(icon);
        ModpackArtwork::lookUp(m_app->network(),this,pack,m_app->getFlameAPIKey(),[store](const QUrl &found){
            if(ModpackArtwork::allowedIcon(found))store(found);
        });
    }
    QUrl m_pendingArtwork;QString m_pendingArtworkPack;
    QFileSystemWatcher *m_editorWatcher=nullptr;
    QTimer *m_editorReload=nullptr;
    QTimer *m_modParser=nullptr;mutable QStringList m_modParseQueue;
    QString m_editorKey;QVariantMap m_editorDetails;
    QString m_launchKey;QDateTime m_launchStarted;std::function<void()> m_launchAgain;bool m_launchRetried=false;
    QTimer *m_refreshSoon=nullptr;
    QPointer<InstanceList> m_observedInstances;
    QString m_pendingInstance;
    bool m_sharedCreating=false,m_sharedInstalled=false;QString m_sharedKey;
    QString m_installInstance;
    QPointer<ResourceUpdateCheck> m_updateCheck;bool m_updateChecking=false;QString m_updateKey,m_updateBucket,m_updateStatus;QVariantList m_resourceUpdates;
    void dropUpdateCheck(){if(m_updateCheck){m_updateCheck->abort();m_updateCheck->resumeWatching();m_updateCheck->deleteLater();m_updateCheck=nullptr;}m_updateChecking=false;}
    QPointer<Task> m_installTask;double m_installProgress=0;
    QPointer<Task> m_fontTask;double m_fontProgress=0;QString m_fontError;
    bool m_importingLocalPack=false,m_dialogOpen=false;
    QVariantList m_javaInstalls;bool m_javaScanning=false;int m_processPriority=1;
    // Launch check, world backups, import from other launchers.
    bool m_checkBeforeLaunch=true,m_backupWorlds=false,m_scanning=false,m_backingUp=false;int m_backupKeep=5,m_backupResult=0;
    QHash<QString,ModScan::JarInfo> m_scanCache;QString m_lastSignature;
    std::function<void()> m_pendingLaunch;QString m_pendingLaunchKey;
    QList<QVariantMap> m_importQueue;int m_importTotal=0,m_importDone=0;bool m_importActive=false;QStringList m_importFailed;
    void mergeScanCache(const QHash<QString,ModScan::JarInfo> &found){
        bool added=false;
        for(auto it=found.constBegin();it!=found.constEnd();++it)if(!m_scanCache.contains(it.key())){m_scanCache.insert(it.key(),it.value());added=true;}
        if(added && m_scanCacheSave)m_scanCacheSave->start();
    }
    QString scanCachePath()const{return QDir(dataRoot()).filePath("project-glass-modscan.json");}
    QTimer *m_scanCacheSave=nullptr;
    void importNextForeign(){
        if(m_importQueue.isEmpty()){
            m_importActive=false;
            const bool ok=m_importFailed.isEmpty();
            emit foreignImportFinished(ok,ok?(m_importDone==1?pgTr("Imported 1 instance"):pgTr("Imported %1 instances").arg(m_importDone))
                                            :pgTr("Imported %1, could not import: %2").arg(m_importDone).arg(m_importFailed.join(", ")));
            return;
        }
        if(!m_app->instances()){m_importQueue.clear();importNextForeign();return;}
        const auto item=m_importQueue.takeFirst();m_importActive=true;
        auto *task=new ForeignInstances::ImportTask(item);
        const QString loader=item.value("loader").toString();
        task->setName(item.value("name").toString());
        task->setIcon(loader=="Vanilla"?QStringLiteral("default"):loader.toLower());
        task->setAlwaysCreateNew(true);
        // Game files come with the first launch, as for a copied instance.
        task->setRequireGameFiles(false);
        Task *wrapped=m_app->instances()->wrapInstanceTask(task);
        connect(wrapped,&Task::succeeded,this,[this]{m_importDone++;QTimer::singleShot(0,this,[this]{importNextForeign();});});
        connect(wrapped,&Task::failed,this,[this,item](const QString &){m_importFailed<<item.value("name").toString();QTimer::singleShot(0,this,[this]{importNextForeign();});});
        connect(wrapped,&Task::aborted,this,[this]{m_importQueue.clear();QTimer::singleShot(0,this,[this]{importNextForeign();});});
        runInstall(wrapped);
        m_status=pgTr("Importing %1 (%2 of %3)…").arg(item.value("name").toString()).arg(m_importTotal-m_importQueue.size()).arg(m_importTotal);emit changed();
    }
    Application *m_app;QString m_status;QVariantList m_instances;
};
