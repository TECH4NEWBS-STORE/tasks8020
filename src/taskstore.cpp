#include "taskstore.h"
#include "davxml.h"

#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QSslError>
#include <QStandardPaths>
#include <QTimeZone>
#include <QUuid>
#include <memory>
#include <QDebug>

#include <KCalendarCore/ICalFormat>

#ifndef TASKS8020_NO_ACCOUNTS     // host test build has no libaccounts/libsignon
#include <Accounts/Manager>
#include <Accounts/Account>
#include <Accounts/AccountService>
#include <Accounts/AuthData>
#include <SignOn/Identity>
#include <SignOn/AuthSession>
#include <SignOn/SessionData>
#include <SignOn/Error>
#endif

namespace {
const char *PROPFIND_PRINCIPAL =
    "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
    "<d:propfind xmlns:d=\"DAV:\"><d:prop><d:current-user-principal/></d:prop></d:propfind>";
const char *PROPFIND_HOME =
    "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
    "<d:propfind xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\">"
    "<d:prop><c:calendar-home-set/></d:prop></d:propfind>";
const char *PROPFIND_CALENDARS =
    "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
    "<d:propfind xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\" "
    "xmlns:cs=\"http://calendarserver.org/ns/\" xmlns:x=\"http://apple.com/ns/ical/\">"
    "<d:prop><d:displayname/><d:resourcetype/><c:supported-calendar-component-set/>"
    "<x:calendar-color/><cs:getctag/><d:current-user-privilege-set/></d:prop></d:propfind>";
const char *REPORT_TODOS =
    "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
    "<c:calendar-query xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\">"
    "<d:prop><d:getetag/><c:calendar-data/></d:prop>"
    "<c:filter><c:comp-filter name=\"VCALENDAR\"><c:comp-filter name=\"VTODO\"/></c:comp-filter></c:filter>"
    "</c:calendar-query>";

const QString UNKNOWN_ETAG = QStringLiteral("?");   // on the server, but no usable ETag

QDate parseDue(const QString &due)
{
    return due.isEmpty() ? QDate() : QDate::fromString(due, Qt::ISODate);
}

QString cleanColor(QString c)
{
    c = c.trimmed();
    if (c.startsWith(QLatin1Char('#')) && c.length() == 9)
        c.truncate(7);           // #RRGGBBAA -> #RRGGBB (QML would read it as #AARRGGBB)
    return c.isEmpty() ? QStringLiteral("#7869c4") : c;
}

QString normalizeServer(QString s)
{
    s = s.trimmed();
    if (!s.contains(QLatin1String("://")))
        s.prepend(QLatin1String("https://"));
    while (s.endsWith(QLatin1Char('/')))
        s.chop(1);
    return s;
}

void applyDue(const KCalendarCore::Todo::Ptr &t, const QString &due)
{
    const QDate d = parseDue(due);
    if (d.isValid()) {
        t->setDtDue(QDateTime(d, QTime(0, 0), QTimeZone::systemTimeZone()), true);
        t->setAllDay(true);
        if (t->hasStartDate() && t->dtStart().date() > d)
            t->setDtStart(QDateTime());
    } else {
        t->setDtDue(QDateTime(), true);
    }
}
}

// Sailjail only lets the app write inside ~/.config/<org>/<app>/. Qt's default
// QSettings file (~/.config/<org>/<app>.conf) sits outside it, so anything saved
// there lands on a throwaway tmpfs and is gone after the app is closed — which
// logged the user out on every restart. Keep settings inside the allowed folder.
static QString settingsPath()
{
    static QString path;
    if (!path.isEmpty())
        return path;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    path = dir + QStringLiteral("/settings.conf");
    // Carry over a login saved by an earlier version, if one survived.
    if (!QFile::exists(path)) {
        QSettings old;
        const QStringList keys = old.allKeys();
        if (!keys.isEmpty()) {
            QSettings fresh(path, QSettings::IniFormat);
            for (const QString &k : keys)
                fresh.setValue(k, old.value(k));
        }
    }
    return path;
}
#define APP_SETTINGS settingsPath(), QSettings::IniFormat

TaskStore::TaskStore(QObject *parent)
    : QObject(parent)
    , m_nam(new QNetworkAccessManager(this))
{
    m_autoSync.setSingleShot(true);
    m_autoSync.setInterval(3000);
    connect(&m_autoSync, &QTimer::timeout, this, &TaskStore::sync);

    QSettings s(APP_SETTINGS);
    s.beginGroup(QStringLiteral("account"));
    m_server = s.value(QStringLiteral("server")).toString();
    m_user = s.value(QStringLiteral("user")).toString();
    m_password = QString::fromUtf8(QByteArray::fromBase64(s.value(QStringLiteral("secret")).toByteArray()));
    m_insecure = s.value(QStringLiteral("insecure"), false).toBool();
    m_home = s.value(QStringLiteral("home")).toString();
    m_sailfishAccountId = s.value(QStringLiteral("sailfishAccount"), 0).toInt();
    m_sailfishAccountName = s.value(QStringLiteral("sailfishAccountName")).toString();
    s.endGroup();

    loadCache();
    if (!configured())
        setStatus(tr("Log in to your Nextcloud"));
}

TaskStore::~TaskStore()
{
    saveCache();
}

// ---------------------------------------------------------------- network

QUrl TaskStore::urlFor(const QString &pathOrUrl) const
{
    if (pathOrUrl.startsWith(QLatin1String("http://")) || pathOrUrl.startsWith(QLatin1String("https://")))
        return QUrl(pathOrUrl);
    return QUrl(m_server + QLatin1Char('/')).resolved(QUrl(pathOrUrl));
}

void TaskStore::request(const QByteArray &verb, const QString &pathOrUrl, const QByteArray &body,
                        const QByteArray &depth, const Headers &headers, Done done)
{
    QNetworkRequest req(urlFor(pathOrUrl));
    req.setRawHeader("Authorization", "Basic " + (m_user + QLatin1Char(':') + m_password).toUtf8().toBase64());
    req.setRawHeader("User-Agent", "Tasks8020/" APP_VERSION " (Sailfish OS)");
    if (!body.isEmpty())
        req.setHeader(QNetworkRequest::ContentTypeHeader,
                      verb == "PUT" ? "text/calendar; charset=utf-8" : "application/xml; charset=utf-8");
    if (!depth.isEmpty())
        req.setRawHeader("Depth", depth);
    for (const auto &h : headers)
        req.setRawHeader(h.first, h.second);

    QBuffer *buf = new QBuffer;
    buf->setData(body);
    buf->open(QIODevice::ReadOnly);
    QNetworkReply *reply = m_nam->sendCustomRequest(req, verb, buf);
    buf->setParent(reply);

    if (m_insecure) {
        connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &) {
            reply->ignoreSslErrors();
        });
    }
    QTimer *timeout = new QTimer(reply);
    timeout->setSingleShot(true);
    connect(timeout, &QTimer::timeout, reply, &QNetworkReply::abort);
    timeout->start(30000);

    connect(reply, &QNetworkReply::finished, this, [reply, done]() {
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray data = reply->readAll();
        if (status == 0 || status >= 400)
            qWarning() << "Tasks8020:" << reply->request().url().path() << "->" << status << reply->errorString();
        done(status, data, reply);
        reply->deleteLater();
    });
}

QString TaskStore::errorText(int status, QNetworkReply *reply) const
{
    if (status == 401)
        return tr("Wrong username or password (with 2FA use an app password)");
    if (status == 403)
        return tr("Nextcloud refused access (403)");
    if (status == 404)
        return tr("CalDAV not found at that address");
    if (status == 0) {
        if (reply && (reply->error() == QNetworkReply::SslHandshakeFailedError))
            return tr("Certificate problem – try 'Accept self-signed'");
        if (reply && reply->error() == QNetworkReply::OperationCanceledError)
            return tr("Server did not answer (timeout)");
        if (reply && reply->error() == QNetworkReply::HostNotFoundError)
            return tr("Server not found – check the address");
        return tr("No connection") + (reply ? QStringLiteral(": ") + reply->errorString() : QString());
    }
    return tr("Server error %1").arg(status);
}

// ---------------------------------------------------------------- discovery

void TaskStore::discoverFrom(const QStringList &candidates, int i, std::function<void(bool, QString)> done)
{
    if (i >= candidates.size()) {
        done(false, tr("No CalDAV service found at that address"));
        return;
    }
    const QString url = candidates.at(i);
    request("PROPFIND", url, PROPFIND_PRINCIPAL, "0", Headers(),
            [this, candidates, i, done, url](int status, const QByteArray &body, QNetworkReply *reply) {
        if (status == 401) {
            done(false, errorText(status, reply));
            return;
        }
        if (status == 0 && i == candidates.size() - 1) {
            done(false, errorText(status, reply));
            return;
        }
        if (status >= 300 && status < 400) {
            // e.g. /.well-known/caldav -> /remote.php/dav/
            const QString loc = QString::fromUtf8(reply->rawHeader("Location"));
            if (!loc.isEmpty()) {
                QStringList next = candidates;
                next.insert(i + 1, QUrl(url).resolved(QUrl(loc)).toString());
                discoverFrom(next, i + 1, done);
                return;
            }
        }
        if (status == 207) {
            for (const DavResponse &r : parseMultistatus(body)) {
                const DavProp p = r.props.value(QStringLiteral("current-user-principal"));
                if (!p.hrefs.isEmpty()) {
                    findHome(QUrl(url).resolved(QUrl(p.hrefs.first())).toString(), done);
                    return;
                }
            }
        }
        discoverFrom(candidates, i + 1, done);
    });
}

void TaskStore::findHome(const QString &principal, std::function<void(bool, QString)> done)
{
    request("PROPFIND", principal, PROPFIND_HOME, "0", Headers(),
            [this, principal, done](int status, const QByteArray &body, QNetworkReply *reply) {
        if (status != 207) {
            done(false, errorText(status, reply));
            return;
        }
        for (const DavResponse &r : parseMultistatus(body)) {
            const DavProp p = r.props.value(QStringLiteral("calendar-home-set"));
            if (!p.hrefs.isEmpty()) {
                m_home = QUrl(principal).resolved(QUrl(p.hrefs.first())).path();
                if (!m_home.endsWith(QLatin1Char('/')))
                    m_home += QLatin1Char('/');
                done(true, QString());
                return;
            }
        }
        done(false, tr("Your account has no calendars"));
    });
}

void TaskStore::loadCalendars(std::function<void(bool, QString)> next)
{
    request("PROPFIND", m_home, PROPFIND_CALENDARS, "1", Headers(),
            [this, next](int status, const QByteArray &body, QNetworkReply *reply) {
        if (status != 207) {
            next(false, errorText(status, reply));
            return;
        }
        QHash<QString, QString> oldCtags;
        for (const Cal &c : m_cals)
            oldCtags.insert(c.href, c.ctag);
        QList<Cal> cals;
        for (const DavResponse &r : parseMultistatus(body)) {
            const DavProp type = r.props.value(QStringLiteral("resourcetype"));
            if (!type.names.contains(QStringLiteral("calendar")))
                continue;
            if (r.props.contains(QStringLiteral("supported-calendar-component-set"))
                    && !r.props.value(QStringLiteral("supported-calendar-component-set")).comps.contains(QStringLiteral("VTODO")))
                continue;   // events-only calendar
            Cal c;
            c.href = QUrl(m_server + QLatin1Char('/')).resolved(QUrl(r.href)).path();
            if (!c.href.endsWith(QLatin1Char('/')))
                c.href += QLatin1Char('/');
            c.name = r.props.value(QStringLiteral("displayname")).text;
            if (c.name.isEmpty())
                c.name = c.href.section(QLatin1Char('/'), -2, -2);
            c.color = cleanColor(r.props.value(QStringLiteral("calendar-color")).text);
            c.ctag = oldCtags.value(c.href);       // fetchCalendars compares with the new one
            if (r.props.contains(QStringLiteral("current-user-privilege-set"))) {
                const QSet<QString> privs = r.props.value(QStringLiteral("current-user-privilege-set")).names;
                c.readOnly = !(privs.contains(QStringLiteral("write")) || privs.contains(QStringLiteral("write-content"))
                               || privs.contains(QStringLiteral("all")));
            }
            m_newCtags.insert(c.href, r.props.value(QStringLiteral("getctag")).text);
            cals << c;
        }
        std::sort(cals.begin(), cals.end(), [](const Cal &a, const Cal &b) {
            return a.name.localeAwareCompare(b.name) < 0;
        });
        m_cals = cals;
        // drop cached tasks of lists that no longer exist
        for (auto it = m_items.begin(); it != m_items.end();) {
            if (!calFor(it.value().calHref))
                it = m_items.erase(it);
            else
                ++it;
        }
        emit listsChanged();
        next(true, QString());
    });
}

// ---------------------------------------------------------------- sync

void TaskStore::login(const QString &server, const QString &user, const QString &password, bool insecure)
{
    startLogin(server, user, password, insecure, QStringList(), 0);
}

void TaskStore::startLogin(const QString &server, const QString &user, const QString &password, bool insecure,
                           const QStringList &firstCandidates, int sailfishAccountId)
{
    if (m_loggingIn)
        return;
    const QString oldServer = m_server, oldUser = m_user, oldPass = m_password, oldHome = m_home;
    const bool oldInsecure = m_insecure;
    const int oldSfId = m_sailfishAccountId;
    m_server = normalizeServer(server);
    m_user = user.trimmed();
    m_password = password;
    m_insecure = insecure;
    m_loggingIn = true;
    emit syncingChanged();
    setStatus(tr("Connecting…"));

    QStringList candidates = firstCandidates;
    if (m_server.contains(QLatin1String("/remote.php/")) || m_server.contains(QLatin1String("/dav")))
        candidates << m_server + QLatin1Char('/');
    const QUrl su(m_server);
    const QString origin = su.scheme() + QStringLiteral("://") + su.authority();
    candidates << m_server + QStringLiteral("/remote.php/dav/")
               << origin + QStringLiteral("/remote.php/dav/")
               << m_server + QStringLiteral("/.well-known/caldav")
               << origin + QStringLiteral("/.well-known/caldav")
               << m_server + QLatin1Char('/');
    candidates.removeDuplicates();

    const bool sameAccount = (oldServer == m_server && oldUser == m_user);
    discoverFrom(candidates, 0, [=](bool ok, QString err) {
        auto fail = [=](const QString &e) {
            m_server = oldServer; m_user = oldUser; m_password = oldPass; m_home = oldHome;
            m_insecure = oldInsecure; m_sailfishAccountId = oldSfId;
            m_loggingIn = false;
            emit syncingChanged();
            setStatus(e);
            emit loginFinished(false, e);
        };
        if (!ok) { fail(err); return; }
        if (!sameAccount) {
            m_cals.clear();
            m_items.clear();
            m_queue.clear();
        }
        loadCalendars([=](bool ok2, QString err2) {
            if (!ok2) { fail(err2); return; }
            m_loggingIn = false;
            m_sailfishAccountId = sailfishAccountId;
            saveAccount();
            emit accountChanged();
            emit syncingChanged();
            const QString msg = m_cals.isEmpty() ? tr("Signed in, but no task lists found")
                                                 : tr("Found %n task list(s)", nullptr, m_cals.size());
            setStatus(msg);
            emit loginFinished(true, msg);
            sync();
        });
    });
}

QString TaskStore::accountLabel() const
{
    if (!configured())
        return QString();
    QString host = QUrl(m_server).host();
    if (m_sailfishAccountId > 0)
        return (m_sailfishAccountName.isEmpty() ? host : m_sailfishAccountName) + QStringLiteral(" (Sailfish account)");
    return m_user + QLatin1Char('@') + host;
}

#ifndef TASKS8020_NO_ACCOUNTS
namespace {
// The CalDAV part of an account: a service of type "caldav", or failing that one whose
// name says CalDAV (providers such as Nextcloud name theirs "nextcloud-caldav").
Accounts::Service caldavService(Accounts::Account *acc)
{
    const Accounts::ServiceList all = acc->services();
    for (const Accounts::Service &s : all)
        if (s.serviceType().compare(QLatin1String("caldav"), Qt::CaseInsensitive) == 0)
            return s;
    for (const Accounts::Service &s : all)
        if (s.name().contains(QLatin1String("caldav"), Qt::CaseInsensitive))
            return s;
    return Accounts::Service();
}
}

Accounts::Manager *TaskStore::accountsManager()
{
    if (!m_accounts)
        m_accounts = new Accounts::Manager(this);   // unfiltered: see caldavService()
    return m_accounts;
}

QVariantList TaskStore::sailfishAccounts()
{
    QVariantList out;
    Accounts::Manager *mgr = accountsManager();
    for (Accounts::AccountId id : mgr->accountList()) {
        Accounts::Account *acc = mgr->account(id);
        if (!acc)
            continue;
        const Accounts::Service srv = caldavService(acc);
        if (!srv.isValid())
            continue;
        Accounts::AccountService as(acc, srv);
        Accounts::AccountService global(acc, Accounts::Service());
        QVariantMap m;
        m.insert(QStringLiteral("id"), int(id));
        m.insert(QStringLiteral("name"), acc->displayName().isEmpty() ? acc->providerName() : acc->displayName());
        m.insert(QStringLiteral("provider"), acc->providerName());
        m.insert(QStringLiteral("server"), as.value(QStringLiteral("server_address"),
                                                    global.value(QStringLiteral("server_address"))).toString());
        m.insert(QStringLiteral("enabled"), acc->isEnabled() && as.isEnabled());
        out << m;
    }
    return out;
}

// What the app can see of Settings → Accounts, for the "no account found" screen.
QString TaskStore::sailfishAccountsReport()
{
    QStringList lines;
    QString dir = QString::fromLocal8Bit(qgetenv("ACCOUNTS"));
    if (dir.isEmpty())
        dir = QDir::homePath() + QStringLiteral("/.local/share/system/privileged/Accounts");
    const QFileInfo db(dir + QStringLiteral("/accounts.db"));
    if (!db.exists())
        lines << tr("Accounts database: not visible to the app");
    else if (!db.isReadable())
        lines << tr("Accounts database: visible but not readable");
    else
        lines << tr("Accounts database: readable");

    Accounts::Manager *mgr = accountsManager();
    const Accounts::AccountIdList ids = mgr->accountList();
    lines << tr("Accounts the app can see: %1").arg(ids.size());
    for (Accounts::AccountId id : ids) {
        Accounts::Account *acc = mgr->account(id);
        if (!acc)
            continue;
        QStringList srvs;
        for (const Accounts::Service &s : acc->services())
            srvs << s.name() + QStringLiteral(" (") + s.serviceType() + QLatin1Char(')');
        lines << QStringLiteral("• %1 [%2]: %3")
                     .arg(acc->displayName().isEmpty() ? QStringLiteral("?") : acc->displayName(),
                          acc->providerName(),
                          srvs.isEmpty() ? tr("no services") : srvs.join(QStringLiteral(", ")));
    }
    const Accounts::Error err = mgr->lastError();
    if (err.type() != Accounts::Error::NoError)
        lines << tr("Error: %1").arg(err.message());
    return lines.join(QLatin1Char('\n'));
}

#else
QVariantList TaskStore::sailfishAccounts()
{
    return QVariantList();
}

QString TaskStore::sailfishAccountsReport()
{
    return tr("Sailfish accounts are not available in this build");
}

#endif

void TaskStore::useSailfishAccount(int accountId)
{
    if (m_loggingIn || m_fetchingCreds)
        return;
    m_loggingIn = true;
    emit syncingChanged();
    setStatus(tr("Reading the Sailfish account…"));
    fetchSailfishCredentials(accountId, [=](bool ok, QString user, QString pass, QString server,
                                            QString davPath, bool ignoreSsl, QString err) {
        m_loggingIn = false;
        if (!ok) {
            emit syncingChanged();
            setStatus(err);
            emit loginFinished(false, err);
            return;
        }
        QStringList first;
        if (!davPath.isEmpty()) {
            const QUrl su(normalizeServer(server));
            first << su.scheme() + QStringLiteral("://") + su.authority()
                     + (davPath.startsWith(QLatin1Char('/')) ? davPath : QLatin1Char('/') + davPath);
        }
        for (const QVariant &v : sailfishAccounts())
            if (v.toMap().value(QStringLiteral("id")).toInt() == accountId)
                m_sailfishAccountName = v.toMap().value(QStringLiteral("name")).toString();
        startLogin(server, user, pass, ignoreSsl, first, accountId);
    });
}

#ifndef TASKS8020_NO_ACCOUNTS
void TaskStore::fetchSailfishCredentials(int accountId, CredsDone done)
{
    auto fail = [=](const QString &why) { done(false, QString(), QString(), QString(), QString(), false, why); };
    Accounts::Account *acc = accountsManager()->account(Accounts::AccountId(accountId));
    if (!acc) { fail(tr("Sailfish account not found")); return; }
    const Accounts::Service srv = caldavService(acc);
    if (!srv.isValid()) { fail(tr("That account has no CalDAV service")); return; }

    Accounts::AccountService as(acc, srv);
    Accounts::AccountService global(acc, Accounts::Service());
    const QString server = as.value(QStringLiteral("server_address"), global.value(QStringLiteral("server_address"))).toString();
    const QString davPath = as.value(QStringLiteral("webdav_path"), global.value(QStringLiteral("webdav_path"))).toString();
    const bool ignoreSsl = as.value(QStringLiteral("ignore_ssl_errors"), global.value(QStringLiteral("ignore_ssl_errors"))).toBool();
    if (server.isEmpty()) { fail(tr("The Sailfish account has no server address")); return; }

    const Accounts::AuthData auth = as.authData();
    if (auth.credentialsId() == 0) { fail(tr("The Sailfish account has no saved password")); return; }
    if (auth.method().compare(QLatin1String("password"), Qt::CaseInsensitive) != 0) {
        fail(tr("The Sailfish account signs in with %1, not a password").arg(auth.method()));
        return;
    }
    SignOn::Identity *identity = SignOn::Identity::existingIdentity(auth.credentialsId(), this);
    if (!identity) { fail(tr("Sailfish refused access to the saved login")); return; }
    SignOn::AuthSessionP session = identity->createSession(auth.method());
    if (!session) { identity->deleteLater(); fail(tr("Sailfish refused access to the saved login")); return; }

    m_fetchingCreds = true;
    const QVariantMap params = auth.parameters();
    QTimer *timeout = new QTimer(identity);
    timeout->setSingleShot(true);
    auto finished = std::make_shared<bool>(false);
    auto finish = [=](bool ok, const QString &user, const QString &pass, const QString &err) {
        if (*finished) return;
        *finished = true;
        m_fetchingCreds = false;
        identity->destroySession(session);
        identity->deleteLater();
        if (ok) done(true, user, pass, server, davPath, ignoreSsl, QString());
        else fail(err);
    };
    connect(timeout, &QTimer::timeout, this, [=]() { finish(false, QString(), QString(), tr("Sailfish did not answer for the saved login")); });
    connect(session.data(), &SignOn::AuthSession::response, this, [=](const SignOn::SessionData &data) {
        QString user = data.UserName();
        if (user.isEmpty())
            user = params.value(QStringLiteral("UserName")).toString();
        if (data.Secret().isEmpty())
            finish(false, QString(), QString(), tr("Sailfish gave no password for this account"));
        else
            finish(true, user, data.Secret(), QString());
    });
    connect(session.data(), &SignOn::AuthSession::error, this, [=](const SignOn::Error &e) {
        finish(false, QString(), QString(),
               tr("Sailfish refused the saved login (%1: %2)").arg(e.type()).arg(e.message()));
    });
    SignOn::SessionData data(params);
    data.setUiPolicy(SignOn::NoUserInteractionPolicy);
    timeout->start(20000);
    session->process(data, auth.mechanism());
}
#else
void TaskStore::fetchSailfishCredentials(int, CredsDone done)
{
    done(false, QString(), QString(), QString(), QString(), false, tr("Sailfish accounts are not available"));
}
#endif

void TaskStore::logout()
{
    m_server.clear(); m_user.clear(); m_password.clear(); m_home.clear(); m_insecure = false;
    m_sailfishAccountId = 0; m_sailfishAccountName.clear();
    m_cals.clear(); m_items.clear(); m_queue.clear();
    saveAccount();
    QFile::remove(cachePath());
    ++m_revision;
    emit accountChanged();
    emit listsChanged();
    emit changed();
    setStatus(tr("Logged out"));
}

void TaskStore::sync()
{
    m_autoSync.stop();
    if (!configured()) {
        setStatus(tr("Log in to your Nextcloud"));
        emit syncFinished(false, m_status);
        return;
    }
    if (m_syncing || m_loggingIn || m_fetchingCreds) {
        m_syncAgain = true;
        return;
    }
    if (m_sailfishAccountId > 0 && m_password.isEmpty()) {
        // Password is never stored by us: ask Sailfish for it once per run.
        m_syncing = true;
        emit syncingChanged();
        setStatus(tr("Reading the Sailfish account…"));
        fetchSailfishCredentials(m_sailfishAccountId, [=](bool ok, QString user, QString pass, QString,
                                                          QString, bool, QString err) {
            m_syncing = false;
            if (!ok) {
                emit syncingChanged();
                finishSync(false, err);
                return;
            }
            if (!user.isEmpty())
                m_user = user;
            m_password = pass;
            sync();
        });
        return;
    }
    m_syncing = true;
    m_syncAgain = false;
    m_conflicts = 0;
    m_newCtags.clear();
    m_refetch.clear();
    emit syncingChanged();
    setStatus(m_queue.isEmpty() ? tr("Syncing…") : tr("Uploading %n change(s)…", nullptr, m_queue.size()));

    loadCalendars([this](bool ok, QString err) {
        if (!ok) { finishSync(false, err); return; }
        flushQueue([this](bool ok2, QString err2) {
            if (!ok2) { finishSync(false, err2); return; }
            fetchCalendars(0, [this](bool ok3, QString err3) {
                finishSync(ok3, err3);
            });
        });
    });
}

void TaskStore::flushQueue(std::function<void(bool, QString)> next)
{
    if (m_queue.isEmpty()) {
        next(true, QString());
        return;
    }
    const Op op = m_queue.first();
    // whatever happens, re-read that list afterwards so we hold the server's copy
    m_refetch.insert(op.href.section(QLatin1Char('/'), 0, -2) + QLatin1Char('/'));
    auto popAndContinue = [this, next]() {
        if (!m_queue.isEmpty())
            m_queue.removeFirst();
        saveCache();
        emit changed();
        flushQueue(next);
    };

    if (op.type == Op::Put) {
        if (!m_items.contains(op.uid)) { popAndContinue(); return; }
        const Item &item = m_items[op.uid];
        Headers h;
        if (item.etag.isEmpty())
            h << qMakePair(QByteArray("If-None-Match"), QByteArray("*"));
        else if (item.etag != UNKNOWN_ETAG)
            h << qMakePair(QByteArray("If-Match"), item.etag.toUtf8());
        const QString uid = op.uid, calHref = item.calHref;
        request("PUT", op.href, serialize(item).toUtf8(), QByteArray(), h,
                [this, uid, calHref, next, popAndContinue](int status, const QByteArray &, QNetworkReply *reply) {
            if (status >= 200 && status < 300) {
                if (m_items.contains(uid)) {
                    QString etag = QString::fromUtf8(reply->rawHeader("ETag"));
                    m_items[uid].etag = (etag.isEmpty() || etag.startsWith(QLatin1String("W/"))) ? UNKNOWN_ETAG : etag;
                }
                popAndContinue();
            } else if (status == 412) {
                ++m_conflicts;          // changed on the server meanwhile: server copy wins
                m_refetch.insert(calHref);
                popAndContinue();
            } else if (status == 0 || status == 401 || status == 403 || status >= 500) {
                next(false, errorText(status, reply));      // keep the queue for later
            } else {
                qWarning() << "Tasks8020: server rejected upload" << status;
                ++m_conflicts;
                popAndContinue();
            }
        });
    } else {
        Headers h;
        if (!op.etag.isEmpty() && op.etag != UNKNOWN_ETAG)
            h << qMakePair(QByteArray("If-Match"), op.etag.toUtf8());
        request("DELETE", op.href, QByteArray(), QByteArray(), h,
                [this, next, popAndContinue](int status, const QByteArray &, QNetworkReply *reply) {
            if ((status >= 200 && status < 300) || status == 404 || status == 410) {
                popAndContinue();
            } else if (status == 412) {
                ++m_conflicts;
                popAndContinue();
            } else if (status == 0 || status == 401 || status == 403 || status >= 500) {
                next(false, errorText(status, reply));
            } else {
                ++m_conflicts;
                popAndContinue();
            }
        });
    }
}

void TaskStore::fetchCalendars(int i, std::function<void(bool, QString)> next)
{
    if (i >= m_cals.size()) {
        next(true, QString());
        return;
    }
    const QString href = m_cals.at(i).href;
    const QString newCtag = m_newCtags.value(href);
    if (!m_refetch.contains(href) && !newCtag.isEmpty() && newCtag == m_cals.at(i).ctag) {
        fetchCalendars(i + 1, next);           // unchanged since last sync
        return;
    }

    request("REPORT", href, REPORT_TODOS, "1", Headers(),
            [this, i, href, newCtag, next](int status, const QByteArray &body, QNetworkReply *reply) {
        if (status != 207) {
            next(false, errorText(status, reply));
            return;
        }
        QSet<QString> pendingUids, pendingDeletes;
        for (const Op &op : m_queue) {
            if (op.type == Op::Put) pendingUids.insert(op.uid);
            else pendingDeletes.insert(op.href);
        }
        QHash<QString, Item> fresh;
        for (const DavResponse &r : parseMultistatus(body)) {
            const QString ics = r.props.value(QStringLiteral("calendar-data")).text;
            if (ics.isEmpty())
                continue;
            Item item;
            if (!parseItem(ics, &item))
                continue;
            item.href = QUrl(m_server + QLatin1Char('/')).resolved(QUrl(r.href)).path();
            item.etag = r.props.value(QStringLiteral("getetag")).text;
            item.calHref = href;
            if (pendingDeletes.contains(item.href))
                continue;
            fresh.insert(item.todo->uid(), item);
        }
        for (auto it = m_items.begin(); it != m_items.end();) {
            if (it.value().calHref == href && !pendingUids.contains(it.key()))
                it = m_items.erase(it);
            else
                ++it;
        }
        for (auto it = fresh.constBegin(); it != fresh.constEnd(); ++it)
            if (!pendingUids.contains(it.key()))
                m_items.insert(it.key(), it.value());
        if (i < m_cals.size() && m_cals[i].href == href)
            m_cals[i].ctag = newCtag;
        m_refetch.remove(href);
        ++m_revision;
        emit changed();
        fetchCalendars(i + 1, next);
    });
}

void TaskStore::finishSync(bool ok, const QString &message)
{
    m_syncing = false;
    saveCache();
    ++m_revision;
    emit listsChanged();
    emit changed();
    emit syncingChanged();
    QString msg = message;
    if (ok) {
        msg = tr("Synced %1").arg(QTime::currentTime().toString(QStringLiteral("hh:mm")));
        if (m_conflicts > 0)
            msg += tr(" – %n change(s) replaced by the server version", nullptr, m_conflicts);
    } else if (!m_queue.isEmpty()) {
        msg += tr(" (%n change(s) waiting)", nullptr, m_queue.size());
    }
    setStatus(msg);
    emit syncFinished(ok, msg);
    if (m_syncAgain)
        QTimer::singleShot(0, this, &TaskStore::sync);
}

// ---------------------------------------------------------------- items

bool TaskStore::parseItem(const QString &ics, Item *item) const
{
    KCalendarCore::MemoryCalendar::Ptr c(new KCalendarCore::MemoryCalendar(QTimeZone::systemTimeZone()));
    KCalendarCore::ICalFormat fmt;
    if (!fmt.fromString(c, ics))
        return false;
    for (const KCalendarCore::Todo::Ptr &t : c->rawTodos()) {
        if (!t->hasRecurrenceId()) {
            item->cal = c;
            item->todo = t;
            return true;
        }
    }
    return false;
}

QString TaskStore::serialize(const Item &item) const
{
    KCalendarCore::ICalFormat fmt;
    return fmt.toString(KCalendarCore::Calendar::Ptr(item.cal));
}

void TaskStore::enqueue(const Op &op)
{
    if (op.type == Op::Put) {
        for (const Op &o : m_queue)
            if (o.type == Op::Put && o.uid == op.uid)
                return;             // already queued; the latest state is sent at upload time
        m_queue << op;
    } else {
        bool neverUploaded = false;
        for (int i = m_queue.size() - 1; i >= 0; --i) {
            if (m_queue.at(i).type == Op::Put && m_queue.at(i).uid == op.uid) {
                m_queue.removeAt(i);
                if (op.etag.isEmpty())
                    neverUploaded = true;
            }
        }
        if (!neverUploaded)
            m_queue << op;
    }
}

void TaskStore::touched()
{
    saveCache();
    ++m_revision;
    emit listsChanged();
    emit changed();
    m_autoSync.start();
}

const TaskStore::Cal *TaskStore::calFor(const QString &href) const
{
    for (const Cal &c : m_cals)
        if (c.href == href)
            return &c;
    return nullptr;
}

QVariantMap TaskStore::toMap(const Item &item) const
{
    const KCalendarCore::Todo::Ptr &t = item.todo;
    const Cal *c = calFor(item.calHref);
    QVariantMap m;
    m.insert(QStringLiteral("uid"), t->uid());
    m.insert(QStringLiteral("summary"), t->summary());
    m.insert(QStringLiteral("notes"), t->description());
    m.insert(QStringLiteral("done"), t->isCompleted());
    m.insert(QStringLiteral("priority"), t->priority());
    m.insert(QStringLiteral("recurs"), t->recurs());
    m.insert(QStringLiteral("listUid"), item.calHref);
    QString due;
    int days = 0;
    if (t->hasDueDate()) {
        const QDateTime dt = t->dtDue();
        const QDate d = t->allDay() ? dt.date() : dt.toLocalTime().date();
        due = d.toString(Qt::ISODate);
        days = QDate::currentDate().daysTo(d);
    }
    m.insert(QStringLiteral("due"), due);
    m.insert(QStringLiteral("dueDays"), days);
    m.insert(QStringLiteral("completedAt"), t->isCompleted() && t->hasCompletedDate()
             ? t->completed().toMSecsSinceEpoch() : 0);
    m.insert(QStringLiteral("listName"), c ? c->name : QString());
    m.insert(QStringLiteral("listColor"), c ? c->color : QStringLiteral("#7869c4"));
    m.insert(QStringLiteral("readOnly"), c ? c->readOnly : true);
    return m;
}

QVariantList TaskStore::lists() const
{
    QVariantList out;
    for (const Cal &c : m_cals) {
        int open = 0, done = 0;
        for (const Item &it : m_items)
            if (it.calHref == c.href)
                it.todo->isCompleted() ? ++done : ++open;
        QVariantMap m;
        m.insert(QStringLiteral("uid"), c.href);
        m.insert(QStringLiteral("name"), c.name);
        m.insert(QStringLiteral("color"), c.color);
        m.insert(QStringLiteral("readOnly"), c.readOnly);
        m.insert(QStringLiteral("synced"), true);
        m.insert(QStringLiteral("openCount"), open);
        m.insert(QStringLiteral("doneCount"), done);
        out << m;
    }
    return out;
}

QString TaskStore::defaultListUid() const
{
    const QString saved = QSettings(APP_SETTINGS).value(QStringLiteral("defaultList")).toString();
    const Cal *c = calFor(saved);
    if (c && !c->readOnly)
        return saved;
    for (const Cal &cal : m_cals)
        if (!cal.readOnly && cal.href.endsWith(QLatin1String("/personal/")))
            return cal.href;
    for (const Cal &cal : m_cals)
        if (!cal.readOnly)
            return cal.href;
    return QString();
}

QVariantList TaskStore::tasks(const QString &listUid, bool includeDone) const
{
    QList<const Item *> open, done;
    for (const Item &it : m_items) {
        if (!listUid.isEmpty() && it.calHref != listUid)
            continue;
        if (it.todo->isCompleted()) {
            if (includeDone)
                done << &it;
        } else {
            open << &it;
        }
    }
    auto dueOf = [](const KCalendarCore::Todo::Ptr &t) {
        return t->allDay() ? t->dtDue().date() : t->dtDue().toLocalTime().date();
    };
    std::sort(open.begin(), open.end(), [&](const Item *x, const Item *y) {
        const KCalendarCore::Todo::Ptr &a = x->todo, &b = y->todo;
        if (a->hasDueDate() != b->hasDueDate())
            return a->hasDueDate();
        if (a->hasDueDate() && dueOf(a) != dueOf(b))
            return dueOf(a) < dueOf(b);
        const int pa = a->priority() == 0 ? 10 : a->priority();
        const int pb = b->priority() == 0 ? 10 : b->priority();
        if (pa != pb)
            return pa < pb;
        return a->summary().localeAwareCompare(b->summary()) < 0;
    });
    std::sort(done.begin(), done.end(), [](const Item *a, const Item *b) {
        return a->todo->completed() > b->todo->completed();
    });
    QVariantList out;
    for (const Item *it : open)
        out << toMap(*it);
    for (int i = 0; i < done.size() && i < 200; ++i)     // keep long histories manageable
        out << toMap(*done.at(i));
    return out;
}

QVariantMap TaskStore::task(const QString &uid) const
{
    return m_items.contains(uid) ? toMap(m_items.value(uid)) : QVariantMap();
}

int TaskStore::openCount(const QString &listUid) const
{
    int n = 0;
    for (const Item &it : m_items)
        if ((listUid.isEmpty() || it.calHref == listUid) && !it.todo->isCompleted())
            ++n;
    return n;
}

QString TaskStore::addTask(const QString &listUid, const QString &summary,
                           const QString &due, int priority, const QString &notes)
{
    const QString calHref = listUid.isEmpty() ? defaultListUid() : listUid;
    const Cal *c = calFor(calHref);
    if (!c || c->readOnly || summary.trimmed().isEmpty()) {
        setStatus(c ? tr("That list is read only") : tr("No task list to add to"));
        return QString();
    }
    Item item;
    item.cal = KCalendarCore::MemoryCalendar::Ptr(new KCalendarCore::MemoryCalendar(QTimeZone::systemTimeZone()));
    item.todo = KCalendarCore::Todo::Ptr(new KCalendarCore::Todo);
    const QString uid = QUuid::createUuid().toString().mid(1, 36);
    const QDateTime now = QDateTime::currentDateTimeUtc();
    item.todo->setUid(uid);
    item.todo->setCreated(now);
    item.todo->setSummary(summary.trimmed());
    if (!notes.trimmed().isEmpty())
        item.todo->setDescription(notes.trimmed());
    item.todo->setPriority(qBound(0, priority, 9));
    applyDue(item.todo, due);
    item.todo->setLastModified(now);
    item.cal->addTodo(item.todo);
    item.calHref = calHref;
    item.href = calHref + uid + QStringLiteral(".ics");
    m_items.insert(uid, item);
    Op op; op.type = Op::Put; op.href = item.href; op.uid = uid;
    enqueue(op);
    touched();
    return uid;
}

bool TaskStore::updateTask(const QString &uid, const QString &summary,
                           const QString &due, int priority, const QString &notes)
{
    if (!m_items.contains(uid) || summary.trimmed().isEmpty())
        return false;
    Item &item = m_items[uid];
    const KCalendarCore::Todo::Ptr t = item.todo;
    t->startUpdates();
    t->setSummary(summary.trimmed());
    t->setDescription(notes.trimmed());
    t->setPriority(qBound(0, priority, 9));
    applyDue(t, due);
    t->setLastModified(QDateTime::currentDateTimeUtc());
    t->endUpdates();
    Op op; op.type = Op::Put; op.href = item.href; op.uid = uid;
    enqueue(op);
    touched();
    return true;
}

bool TaskStore::setDone(const QString &uid, bool done)
{
    if (!m_items.contains(uid))
        return false;
    Item &item = m_items[uid];
    const KCalendarCore::Todo::Ptr t = item.todo;
    if (done == t->isCompleted())
        return true;
    if (done) {
        // A repeating task moves on to its next occurrence instead.
        t->setCompleted(QDateTime::currentDateTimeUtc());
        if (!t->recurs())
            t->setPercentComplete(100);
    } else {
        t->setCompleted(false);
        t->setStatus(KCalendarCore::Incidence::StatusNeedsAction);
    }
    t->setLastModified(QDateTime::currentDateTimeUtc());
    Op op; op.type = Op::Put; op.href = item.href; op.uid = uid;
    enqueue(op);
    touched();
    return true;
}

bool TaskStore::removeTask(const QString &uid)
{
    if (!m_items.contains(uid))
        return false;
    const Item item = m_items.take(uid);
    Op op; op.type = Op::Delete; op.href = item.href; op.uid = uid; op.etag = item.etag;
    enqueue(op);
    touched();
    return true;
}

bool TaskStore::moveTask(const QString &uid, const QString &listUid)
{
    const Cal *target = calFor(listUid);
    if (!m_items.contains(uid) || !target || target->readOnly || m_items.value(uid).calHref == listUid)
        return false;
    const Item old = m_items.value(uid);
    // Re-create in the other list under a new UID, then delete the original.
    const QString newUid = QUuid::createUuid().toString().mid(1, 36);
    Item item;
    QString ics = serialize(old);
    ics.replace(QStringLiteral("UID:") + uid, QStringLiteral("UID:") + newUid);
    if (!parseItem(ics, &item))
        return false;
    item.calHref = listUid;
    item.href = listUid + newUid + QStringLiteral(".ics");
    m_items.insert(newUid, item);
    Op put; put.type = Op::Put; put.href = item.href; put.uid = newUid;
    enqueue(put);
    removeTask(uid);
    return true;
}

// ---------------------------------------------------------------- persistence

QString TaskStore::cachePath() const
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/tasks-cache.json");
}

void TaskStore::saveCache() const
{
    if (!configured())
        return;
    QJsonArray cals, items, queue;
    for (const Cal &c : m_cals) {
        QJsonObject o;
        o[QStringLiteral("href")] = c.href; o[QStringLiteral("name")] = c.name;
        o[QStringLiteral("color")] = c.color; o[QStringLiteral("ctag")] = c.ctag;
        o[QStringLiteral("readOnly")] = c.readOnly;
        cals << o;
    }
    for (const Item &it : m_items) {
        QJsonObject o;
        o[QStringLiteral("href")] = it.href; o[QStringLiteral("etag")] = it.etag;
        o[QStringLiteral("cal")] = it.calHref; o[QStringLiteral("ics")] = serialize(it);
        items << o;
    }
    for (const Op &op : m_queue) {
        QJsonObject o;
        o[QStringLiteral("type")] = op.type == Op::Put ? QStringLiteral("put") : QStringLiteral("delete");
        o[QStringLiteral("href")] = op.href; o[QStringLiteral("uid")] = op.uid; o[QStringLiteral("etag")] = op.etag;
        queue << o;
    }
    QJsonObject root;
    root[QStringLiteral("version")] = 1;
    root[QStringLiteral("user")] = m_user;
    root[QStringLiteral("cals")] = cals;
    root[QStringLiteral("items")] = items;
    root[QStringLiteral("queue")] = queue;
    QFile f(cachePath() + QStringLiteral(".tmp"));
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
        f.close();
        QFile::remove(cachePath());
        f.rename(cachePath());
    }
}

void TaskStore::loadCache()
{
    QFile f(cachePath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    if (root.value(QStringLiteral("user")).toString() != m_user)
        return;
    for (const QJsonValue &v : root.value(QStringLiteral("cals")).toArray()) {
        const QJsonObject o = v.toObject();
        Cal c;
        c.href = o.value(QStringLiteral("href")).toString(); c.name = o.value(QStringLiteral("name")).toString();
        c.color = o.value(QStringLiteral("color")).toString(); c.ctag = o.value(QStringLiteral("ctag")).toString();
        c.readOnly = o.value(QStringLiteral("readOnly")).toBool();
        m_cals << c;
    }
    for (const QJsonValue &v : root.value(QStringLiteral("items")).toArray()) {
        const QJsonObject o = v.toObject();
        Item it;
        if (!parseItem(o.value(QStringLiteral("ics")).toString(), &it))
            continue;
        it.href = o.value(QStringLiteral("href")).toString(); it.etag = o.value(QStringLiteral("etag")).toString();
        it.calHref = o.value(QStringLiteral("cal")).toString();
        m_items.insert(it.todo->uid(), it);
    }
    for (const QJsonValue &v : root.value(QStringLiteral("queue")).toArray()) {
        const QJsonObject o = v.toObject();
        Op op;
        op.type = o.value(QStringLiteral("type")).toString() == QLatin1String("put") ? Op::Put : Op::Delete;
        op.href = o.value(QStringLiteral("href")).toString(); op.uid = o.value(QStringLiteral("uid")).toString();
        op.etag = o.value(QStringLiteral("etag")).toString();
        m_queue << op;
    }
}

void TaskStore::saveAccount() const
{
    QSettings s(APP_SETTINGS);
    s.beginGroup(QStringLiteral("account"));
    s.setValue(QStringLiteral("server"), m_server);
    s.setValue(QStringLiteral("user"), m_user);
    // A Sailfish-account login keeps no password of its own.
    s.setValue(QStringLiteral("secret"), m_sailfishAccountId > 0 ? QByteArray() : m_password.toUtf8().toBase64());
    s.setValue(QStringLiteral("sailfishAccount"), m_sailfishAccountId);
    s.setValue(QStringLiteral("sailfishAccountName"), m_sailfishAccountName);
    s.setValue(QStringLiteral("insecure"), m_insecure);
    s.setValue(QStringLiteral("home"), m_home);
    s.endGroup();
    s.sync();
}

QVariant TaskStore::setting(const QString &key, const QVariant &fallback) const
{
    return QSettings(APP_SETTINGS).value(key, fallback);
}

void TaskStore::setSetting(const QString &key, const QVariant &value)
{
    QSettings(APP_SETTINGS).setValue(key, value);
    if (key == QLatin1String("defaultList"))
        emit listsChanged();
}

void TaskStore::setStatus(const QString &s)
{
    if (m_status == s)
        return;
    m_status = s;
    emit statusChanged();
}
