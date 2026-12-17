// Runs the real TaskStore against a Nextcloud server (host build, no QML).
#include <QCoreApplication>
#include <QEventLoop>
#include <QProcess>
#include <QTimer>
#include <QDateTime>
#include <QDebug>
#include <cstdio>
#include "taskstore.h"

static int failures = 0;
static void check(bool ok, const QString &msg) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", qPrintable(msg)); fflush(stdout);
    if (!ok) ++failures;
}
template <typename Sig>
static bool waitFor(TaskStore *s, Sig sig, int ms = 30000) {
    QEventLoop loop; QTimer t; t.setSingleShot(true);
    QObject::connect(&t, &QTimer::timeout, &loop, &QEventLoop::quit);
    bool fired = false;
    auto c = QObject::connect(s, sig, &loop, [&]() { fired = true; loop.quit(); });
    t.start(ms); loop.exec(); QObject::disconnect(c);
    return fired;
}
static QString sh(const QString &cmd) {
    QProcess p; p.start("sh", {"-c", cmd}); p.waitForFinished(30000);
    return QString::fromUtf8(p.readAllStandardOutput());
}
static QString findUid(TaskStore *s, const QString &summary) {
    for (const QVariant &v : s->tasks("", true)) if (v.toMap()["summary"] == summary) return v.toMap()["uid"].toString();
    return QString();
}

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    app.setOrganizationName("t8020test"); app.setApplicationName("synctest");
    const QString base = "http://localhost:8088", user = "tester", pass = "Test-pass-8020";
    const QString run = QString::number(QDateTime::currentSecsSinceEpoch());
    const QString cal = base + "/remote.php/dav/calendars/tester/todo-" + run + "/";
    const QString shopUrl = base + "/remote.php/dav/calendars/tester/shop-" + run + "/";
    const QString curl = "curl -s -u " + user + ":" + pass + " ";

    // clean server state: fresh Personal (events + tasks), no Shopping
    // remove lists from earlier runs (they go to Nextcloud's trash, which the app must ignore)
    for (const QString &old : sh(curl + "-X PROPFIND -H 'Depth: 1' " + base + "/remote.php/dav/calendars/tester/ | grep -o '/remote.php/dav/calendars/tester/[a-z]*-[0-9]*/' | sort -u").split('\n'))
        if (!old.isEmpty()) sh(curl + "-X DELETE " + base + old);
    sh(curl + "-X MKCALENDAR " + cal + " -H 'Content-Type: application/xml' --data-binary "
       "'<c:mkcalendar xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\"><d:set><d:prop><d:displayname>Tasks '"+run+"'</d:displayname>"
       "<c:supported-calendar-component-set><c:comp name=\"VEVENT\"/><c:comp name=\"VTODO\"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>'");
    sh(curl + "-X MKCALENDAR " + base + "/remote.php/dav/calendars/tester/meet-" + run + "/ -H 'Content-Type: application/xml' --data-binary "
       "'<c:mkcalendar xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\"><d:set><d:prop><d:displayname>Meetings</d:displayname>"
       "<c:supported-calendar-component-set><c:comp name=\"VEVENT\"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>'");

    TaskStore *s = new TaskStore;
    s->logout();
    s->login(base, user, "wrong-password", false);
    waitFor(s, &TaskStore::loginFinished);
    check(!s->configured() && s->status().contains("password"), "wrong password rejected: " + s->status());
    s->login("localhost:8088", user, pass, false);     // no scheme typed -> https -> fails on a plain-http server
    waitFor(s, &TaskStore::loginFinished);
    check(!s->configured(), "https on http port rejected: " + s->status());

    s->login(base, user, pass, false);
    check(waitFor(s, &TaskStore::loginFinished), "login finished: " + s->status());
    check(s->configured(), "configured");
    waitFor(s, &TaskStore::syncFinished);
    check(s->lists().size() == 1, QString("only task-capable lists (not the events-only one): %1").arg(s->lists().size()));
    for (const QVariant &l : s->lists()) printf("  list %s %s %s\n", qPrintable(l.toMap()["name"].toString()), qPrintable(l.toMap()["uid"].toString()), qPrintable(l.toMap()["color"].toString()));

    // a task created elsewhere (e.g. Nextcloud web)
    sh(curl + "-X PUT -H 'Content-Type: text/calendar' --data-binary $'BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nPRODID:-//test//EN\\r\\n"
       "BEGIN:VTODO\\r\\nUID:web-task-1\\r\\nDTSTAMP:20261216T100000Z\\r\\nSUMMARY:Made in the web UI\\r\\nDUE;VALUE=DATE:20261220\\r\\nPRIORITY:1\\r\\nEND:VTODO\\r\\nEND:VCALENDAR\\r\\n' "
       + cal + "web-task-1.ics");
    s->sync(); waitFor(s, &TaskStore::syncFinished);
    QVariantMap web = s->task("web-task-1");
    check(web["summary"] == "Made in the web UI" && web["due"] == "2026-12-20" && web["priority"] == 1,
          "server task downloaded with due + priority: " + web["due"].toString());

    // add on the phone
    const QString personal = s->defaultListUid();
    check(cal.endsWith(personal), "default list is the writable task list: " + personal);
    QString uid = s->addTask(personal, "Phone task ÄÖ ✓", "2026-12-24", 5, "line1\nline2");
    check(!uid.isEmpty() && s->pendingChanges() == 1, "added locally, queued");
    waitFor(s, &TaskStore::syncFinished, 15000);    // auto-sync after 3 s
    check(s->pendingChanges() == 0, "queue flushed: " + s->status());
    QString onServer = sh(curl + cal + uid + ".ics");
    check(onServer.contains("SUMMARY:Phone task ÄÖ ✓") && onServer.contains("DUE;VALUE=DATE:20261224") && onServer.contains("PRIORITY:5"),
          "new task on server");
    check(onServer.contains("DESCRIPTION:line1\\nline2"), "notes on server");

    // tick off the web task
    s->setDone("web-task-1", true); waitFor(s, &TaskStore::syncFinished, 15000);
    onServer = sh(curl + cal + "web-task-1.ics");
    check(onServer.contains("STATUS:COMPLETED") && onServer.contains("COMPLETED:"), "completion on server");
    check(s->task("web-task-1")["done"].toBool(), "still done after refetch");
    s->setDone("web-task-1", false); waitFor(s, &TaskStore::syncFinished, 15000);
    onServer = sh(curl + cal + "web-task-1.ics");
    check(!onServer.contains("STATUS:COMPLETED") && !onServer.contains("\nCOMPLETED:"), "un-tick on server");

    // edit
    s->updateTask(uid, "Phone task renamed", "", 1, ""); waitFor(s, &TaskStore::syncFinished, 15000);
    onServer = sh(curl + cal + uid + ".ics");
    check(onServer.contains("SUMMARY:Phone task renamed") && !onServer.contains("DUE") && onServer.contains("PRIORITY:1"),
          "edit (rename, clear due) on server");

    // conflict: changed in the web after our last sync, then edited on phone
    sh(curl + "-X PUT -H 'Content-Type: text/calendar' --data-binary $'BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nPRODID:-//test//EN\\r\\n"
       "BEGIN:VTODO\\r\\nUID:web-task-1\\r\\nDTSTAMP:20261216T110000Z\\r\\nSUMMARY:Renamed in web\\r\\nEND:VTODO\\r\\nEND:VCALENDAR\\r\\n' "
       + cal + "web-task-1.ics");
    s->updateTask("web-task-1", "Renamed on phone", "", 0, ""); waitFor(s, &TaskStore::syncFinished, 15000);
    check(s->task("web-task-1")["summary"] == "Renamed in web", "conflict: server version kept (local now: " + s->task("web-task-1")["summary"].toString() + ") " + s->status());

    // offline: point at a dead port, change, then come back
    QString uid2 = s->addTask(personal, "Offline task", "", 0, "");
    {
        // simulate no network by syncing with the server stopped? use a bogus port via relogin is invasive;
        // instead check the queue persists across a restart before syncing
        delete s;
        s = new TaskStore;
        check(s->pendingChanges() == 1 && !s->task(uid2).isEmpty(), "queue + task survive app restart");
        s->sync(); waitFor(s, &TaskStore::syncFinished);
        check(sh(curl + "-o /dev/null -w '%{http_code}' " + cal + uid2 + ".ics") == "200", "queued task uploaded after restart");
    }

    // delete
    s->removeTask(uid); waitFor(s, &TaskStore::syncFinished, 15000);
    check(sh(curl + "-o /dev/null -w '%{http_code}' " + cal + uid + ".ics") == "404", "delete on server");

    // move to another list
    sh(curl + "-X MKCALENDAR " + shopUrl + " -H 'Content-Type: application/xml' --data-binary "
       "'<c:mkcalendar xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\"><d:set><d:prop><d:displayname>Shopping</d:displayname>"
       "<c:supported-calendar-component-set><c:comp name=\"VTODO\"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>'");
    s->sync(); waitFor(s, &TaskStore::syncFinished);
    QString shop;
    for (const QVariant &l : s->lists()) if (l.toMap()["name"] == "Shopping") shop = l.toMap()["uid"].toString();
    check(!shop.isEmpty(), "new VTODO-only list discovered");
    s->moveTask(uid2, shop); waitFor(s, &TaskStore::syncFinished, 15000);
    check(sh(curl + "-o /dev/null -w '%{http_code}' " + cal + uid2 + ".ics") == "404", "moved: gone from Personal");
    check(!findUid(s, "Offline task").isEmpty() && s->task(findUid(s, "Offline task"))["listUid"] == shop, "moved: in Shopping");

    printf("FAILURES %d\n", failures);
    return failures ? 1 : 0;
}
