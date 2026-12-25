// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QElapsedTimer>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <atomic>
#include <memory>

// The window's own background pictures: a kept copy of a chosen one, and the slideshow.
//
// A chosen picture is copied into the data folder (wallpapers/), byte for byte, so it stays
// when the original is moved, renamed or on a disk that is not there.
//
// The slideshow plays chosen files or a whole folder. Those stay where they are; only the one
// shown is copied (slide-*), so it stays on the screen, also after a restart, when its folder
// has been emptied or its disk is gone. The folder is read anew for each change: what has been
// added or deleted counts from then on, and nothing keeps the disk busy in between. Pictures
// that cannot be read are passed over. Random plays every picture once before any comes again:
// the order is drawn from the names and a number, so it is the same after a restart.
template <typename T>
class LateAnswer;

class Wallpapers final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString current READ current NOTIFY currentChanged)            // a file URL, "" while there is none
    Q_PROPERTY(QString currentName READ currentName NOTIFY currentChanged)
    Q_PROPERTY(int position READ position NOTIFY currentChanged)              // from 1; 0: not in the folder any more
    Q_PROPERTY(int count READ count NOTIFY currentChanged)
    Q_PROPERTY(bool empty READ empty NOTIFY currentChanged)                   // looked, and found no picture
    Q_PROPERTY(QString source READ source NOTIFY settingsChanged)             // the folder, or the only file
    Q_PROPERTY(bool folderChosen READ folderChosen NOTIFY settingsChanged)
    Q_PROPERTY(bool chosen READ chosen NOTIFY settingsChanged)
    Q_PROPERTY(bool subfolders READ subfolders WRITE setSubfolders NOTIFY settingsChanged)
    Q_PROPERTY(int interval READ interval WRITE setInterval NOTIFY settingsChanged)  // seconds; 0: at each start
    Q_PROPERTY(QString order READ order WRITE setOrder NOTIFY settingsChanged)       // Name, Newest, Oldest, Random, Chosen
    Q_PROPERTY(bool batteryPause READ batteryPause WRITE setBatteryPause NOTIFY settingsChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY settingsChanged)
    // Not now: nobody can see it, or a game is running.
    Q_PROPERTY(bool held READ held WRITE setHeld NOTIFY settingsChanged)
public:
    explicit Wallpapers(QObject* parent = nullptr);
    ~Wallpapers() override;

    QString current() const;
    QString currentName() const;
    int position() const { return m_listed ? m_at + 1 : 0; }
    int count() const { return m_count; }
    bool empty() const { return m_empty; }
    QString source() const;
    bool folderChosen() const { return !m_folder.isEmpty(); }
    bool chosen() const { return !m_folder.isEmpty() || !m_chosen.isEmpty(); }
    bool subfolders() const { return m_subfolders; }
    int interval() const { return m_interval; }
    QString order() const { return m_order; }
    bool batteryPause() const { return m_batteryPause; }
    bool active() const { return m_active; }
    bool held() const { return m_held; }
    void setSubfolders(bool on);
    void setInterval(int seconds);
    void setOrder(const QString& order);
    void setBatteryPause(bool on);
    void setActive(bool active);
    void setHeld(bool held);

    Q_INVOKABLE void chooseFiles(const QList<QUrl>& files);
    Q_INVOKABLE void chooseFolder(const QUrl& folder);
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    // Counts again, for the settings page.
    Q_INVOKABLE void refresh() { look(0); }
    // Whether a new picture may appear now: one asked for always, others not while the mouse is
    // held down or something still scrolls.
    Q_INVOKABLE bool mayChange() const { return m_byHand || !moving(); }
    // Something is being moved: the mouse is held down, or a finger or the wheel has just been used.
    Q_INVOKABLE bool moving() const;
    // The mouse, the wheel or a finger has just moved something.
    void moved() { m_moved.start(); }

    // Copies a picture into the data folder and answers with kept(source, copy); copy is empty
    // when it could not be read or copied.
    Q_INVOKABLE void keep(const QString& source);
    // Whether it is one of those copies already, or a theme's own picture.
    Q_INVOKABLE bool isKept(const QString& address) const;
    // The colour for the automatic accent; answers with measured().
    Q_INVOKABLE void measure(const QString& address);

signals:
    void currentChanged();
    void settingsChanged();
    void kept(const QString& source, const QString& copy);
    void measured(const QString& address, const QString& colour);

private:
    struct Request;
    struct Answer;
    void store(const char* name, const QVariant& value);
    void look(int by, bool byHand = false);
    static Answer find(const Request& request);
    void found(const Answer& answer);
    void plan();
    void due();

    QStringList m_chosen;
    QString m_folder, m_order = QStringLiteral("Name");
    QString m_current, m_shown;  // the picture, and the file it is shown from
    int m_interval = 1800, m_at = 0, m_count = 0, m_by = 0;
    quint32 m_seed = 1;
    bool m_subfolders = false, m_batteryPause = false, m_active = false, m_held = false;
    bool m_listed = false, m_empty = false, m_fresh = false, m_looking = false, m_byHand = false, m_due = false;
    qint64 m_next = 0;           // when the next one is due, ms since the epoch
    std::shared_ptr<std::atomic_int> m_run;  // a newer look makes the thread give up the one before
    std::shared_ptr<LateAnswer<Wallpapers>> m_answers;
    QTimer m_timer;
    QElapsedTimer m_moved;
    QSet<QString> m_keeping;
};
