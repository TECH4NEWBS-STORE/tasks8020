#ifndef TASKSTORE_H
#define TASKSTORE_H

#include <QObject>
#include <QVariant>
#include <QTimer>
#include <QUrl>
#include <QHash>
#include <QList>
#include <QPair>
#include <QSet>
#include <functional>

#include <KCalendarCore/MemoryCalendar>
#include <KCalendarCore/Todo>

class QNetworkAccessManager;
class QNetworkReply;
namespace Accounts { class Manager; }

// Talks CalDAV directly to the user's Nextcloud (Sailfish's own CalDAV sync only
// downloads events, never VTODOs). Tasks are cached on the phone, and changes made
// offline are queued and uploaded on the next sync.
class TaskStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lists READ lists NOTIFY listsChanged)
    Q_PROPERTY(bool syncing READ syncing NOTIFY syncingChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY accountChanged)
    Q_PROPERTY(QString serverUrl READ serverUrl NOTIFY accountChanged)
    Q_PROPERTY(QString userName READ userName NOTIFY accountChanged)
    Q_PROPERTY(bool insecure READ insecure NOTIFY accountChanged)
    Q_PROPERTY(int pendingChanges READ pendingChanges NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(QString defaultListUid READ defaultListUid NOTIFY listsChanged)
    // "sailfish" = login comes from Settings → Accounts, "manual" = typed in the app
    Q_PROPERTY(QString accountSource READ accountSource NOTIFY accountChanged)
    Q_PROPERTY(QString accountLabel READ accountLabel NOTIFY accountChanged)

public:
    explicit TaskStore(QObject *parent = nullptr);
    ~TaskStore();

    QVariantList lists() const;
    bool syncing() const { return m_syncing || m_loggingIn; }
    bool ready() const { return true; }
    bool configured() const { return !m_user.isEmpty() && !m_home.isEmpty(); }
    QString serverUrl() const { return m_server; }
    QString userName() const { return m_user; }
    bool insecure() const { return m_insecure; }
    int pendingChanges() const { return m_queue.size(); }
    QString status() const { return m_status; }
    int revision() const { return m_revision; }
    QString defaultListUid() const;
    QString accountSource() const { return m_sailfishAccountId > 0 ? QStringLiteral("sailfish")
                                          : (configured() ? QStringLiteral("manual") : QString()); }
    QString accountLabel() const;

    // listUid "" = every list.
    Q_INVOKABLE QVariantList tasks(const QString &listUid, bool includeDone) const;
    Q_INVOKABLE QVariantMap task(const QString &uid) const;
    Q_INVOKABLE int openCount(const QString &listUid) const;

    // due: "yyyy-MM-dd" or "". priority: iCal 0 none, 1 high, 5 medium, 9 low.
    Q_INVOKABLE QString addTask(const QString &listUid, const QString &summary,
                                const QString &due, int priority, const QString &notes);
    Q_INVOKABLE bool updateTask(const QString &uid, const QString &summary,
                                const QString &due, int priority, const QString &notes);
    Q_INVOKABLE bool moveTask(const QString &uid, const QString &listUid);
    Q_INVOKABLE bool setDone(const QString &uid, bool done);
    Q_INVOKABLE bool removeTask(const QString &uid);

    Q_INVOKABLE void sync();
    Q_INVOKABLE void reload() { emit changed(); }
    Q_INVOKABLE void login(const QString &server, const QString &user, const QString &password, bool insecure);
    Q_INVOKABLE void logout();

    // CalDAV accounts from Settings → Accounts: [{id, name, server, enabled}]
    Q_INVOKABLE QVariantList sailfishAccounts();
    // Plain-text account of what the app can see there (shown when none is found).
    Q_INVOKABLE QString sailfishAccountsReport();
    // Sign in with one of them (asks Sailfish for the saved password). Result: loginFinished().
    Q_INVOKABLE void useSailfishAccount(int accountId);

    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &fallback = QVariant()) const;
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);
    Q_INVOKABLE void requestNewTask(const QString &listUid) { emit newTaskRequested(listUid); }

signals:
    void changed();
    void listsChanged();
    void syncingChanged();
    void readyChanged();
    void statusChanged();
    void accountChanged();
    void syncFinished(bool ok, const QString &message);
    void loginFinished(bool ok, const QString &message);
    void newTaskRequested(const QString &listUid);

private:
    struct Cal {
        QString href;       // path on the server, e.g. /remote.php/dav/calendars/me/personal/
        QString name;
        QString color;
        QString ctag;
        bool readOnly = false;
    };
    struct Item {
        QString href;       // path of the .ics resource
        QString etag;
        QString calHref;
        KCalendarCore::MemoryCalendar::Ptr cal;   // whole resource (master + exceptions)
        KCalendarCore::Todo::Ptr todo;            // the master VTODO
    };
    struct Op {
        enum Type { Put, Delete } type;
        QString href;
        QString uid;        // Put: item whose current state is uploaded
        QString etag;       // If-Match ("" = new resource)
    };
    typedef std::function<void(int status, const QByteArray &body, QNetworkReply *reply)> Done;
    typedef QList<QPair<QByteArray, QByteArray>> Headers;

    void request(const QByteArray &verb, const QString &pathOrUrl, const QByteArray &body,
                 const QByteArray &depth, const Headers &headers, Done done);
    QUrl urlFor(const QString &pathOrUrl) const;

    typedef std::function<void(bool ok, QString user, QString pass, QString server,
                               QString davPath, bool ignoreSsl, QString err)> CredsDone;
    void fetchSailfishCredentials(int accountId, CredsDone done);
    void startLogin(const QString &server, const QString &user, const QString &password, bool insecure,
                    const QStringList &firstCandidates, int sailfishAccountId);
    void discoverFrom(const QStringList &candidates, int i, std::function<void(bool ok, QString err)> done);
    void findHome(const QString &principal, std::function<void(bool ok, QString err)> done);
    void loadCalendars(std::function<void(bool ok, QString err)> next);
    void flushQueue(std::function<void(bool ok, QString err)> next);
    void fetchCalendars(int i, std::function<void(bool ok, QString err)> next);
    void finishSync(bool ok, const QString &message);

    bool parseItem(const QString &ics, Item *item) const;
    QString serialize(const Item &item) const;
    void enqueue(const Op &op);
    void touched();
    QVariantMap toMap(const Item &item) const;
    const Cal *calFor(const QString &href) const;
    void setStatus(const QString &s);
    void loadCache();
    void saveCache() const;
    QString cachePath() const;
    void saveAccount() const;
    QString errorText(int status, QNetworkReply *reply) const;

    QNetworkAccessManager *m_nam;
    QString m_server;
    QString m_user;
    QString m_password;
    bool m_insecure = false;
    QString m_home;         // calendar-home-set path
    int m_sailfishAccountId = 0;   // >0: password is fetched from Sailfish each start, never stored
    QString m_sailfishAccountName;
    Accounts::Manager *m_accounts = nullptr;
    Accounts::Manager *accountsManager();
    bool m_fetchingCreds = false;

    QList<Cal> m_cals;
    QHash<QString, Item> m_items;      // key: UID
    QList<Op> m_queue;

    bool m_syncing = false;
    bool m_loggingIn = false;
    bool m_syncAgain = false;
    int m_conflicts = 0;
    QHash<QString, QString> m_newCtags;   // ctags seen in this sync
    QSet<QString> m_refetch;              // lists to re-read regardless of ctag
    QTimer m_autoSync;
    QString m_status;
    int m_revision = 0;
};

#endif
