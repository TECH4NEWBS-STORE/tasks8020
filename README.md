<p align="center"><img src="logo.png" width="128" alt="Tasks8020 logo"></p>

<h1 align="center">Tasks8020</h1>

CalDAV tasks app for Sailfish OS on the Commodore Callback 8020 (480x640, D-pad + keypad).
Standard Sailfish look.

<p>
  <img src="screenshots/lists.png" width="200">
  <img src="screenshots/tasks.png" width="200">
  <img src="screenshots/edit.png" width="200">
  <img src="screenshots/account.png" width="200">
</p>
 The launcher icon (tools/icon.py) follows the stock Sailfish icon style: a rounded shape with one sharp corner, a gradient and a cream symbol.

Sign-in: on first start (and after Log out) the Account screen asks how to connect:
- Sailfish account: the CalDAV account from Settings → Accounts. Server, path and SSL setting are
  read with libaccounts-qt5, and the password is asked from Sailfish's sign-on service
  (libsignon-qt5, sailjail permissions `Accounts` + `Privileged`: the accounts database is only readable with the privileged group). It is never stored by the app.
- Nextcloud login: server, username and app password typed in the app (stored base64 in
  ~/.config/org.tasks8020/harbour-tasks8020/settings.conf).
To switch, open Account (9) → Log out (OK twice), then choose again.

Sync is done by the app itself over CalDAV. Sailfish's own CalDAV sync can't carry tasks,
because buteo-sync-plugin-caldav only asks the server for VEVENTs (date-range comp-filter).
Tasks are cached on the phone (tasks-cache.json), and changes made offline are queued and
uploaded on the next sync. On an edit conflict the server's version wins.

D-pad: every key is caught at window level (src/keyrouter.cpp) and handed to the page on top
(`handleKey()`), so keys work whatever has focus. While a text box is focused, only
Up/Down/OK/Back go to the app; everything else types. Account → Key tester shows the codes.

## Install
1. Settings → Untrusted software → allow.
2. Download `harbour-tasks8020-0.3.5-1.aarch64.rpm` from [Releases](https://github.com/TECH4NEWBS-STORE/tasks8020/releases), copy it to the phone and tap it, or:
   `devel-su pkcon install-local harbour-tasks8020-0.3.5-1.aarch64.rpm`
3. First launch asks whether to use the Sailfish account or a Nextcloud login.

## Keys
Lists/tasks: ↑↓ move · OK/5 tick off · → or 9 edit · ← / Back back · 1 new · 3 show/hide done ·
7 7 delete · 2/8 page · 0 top · * sync · # help · 9 account (home).
Edit screen: ↑↓ rows · ← → change due/priority/list · OK in title = save ·
due shortcuts 0 none, 1 today, 2 tomorrow, 7 +week · Back keeps typed text.

## Build (Fedora host, podman)
    podman build -t tasks8020-build -f Containerfile .
    ./build.sh            # → dist/harbour-tasks8020-<ver>-1.aarch64.rpm
Needs `~/tasks8020-sdk/sysroot`: the Sailfish OS 5.1.0.11 aarch64 SDK target plus
kf5-calendarcore-devel, libaccounts-qt5-devel, signon-qt5-devel, libstdc++-devel and gcc RPMs from
releases.jolla.com unpacked into it. moc comes from the `sub8020-qt56` image (Qt 5.6).

## Tests
    test/run.sh           # headless UI with a fake store; screenshots in test/out/
    test/sync/run.sh      # real TaskStore (host build) against Nextcloud on localhost:8088:
                          #   podman run -d --name t8020-nc -p 127.0.0.1:8088:80 -e SQLITE_DATABASE=nc \
                          #     -e NEXTCLOUD_ADMIN_USER=tester -e NEXTCLOUD_ADMIN_PASSWORD=Test-pass-8020 nextcloud
                          #   then lift the calendar-creation rate limit:
                          #   podman exec -u www-data t8020-nc php occ config:app:set dav rateLimitCalendarCreation --value=10000
                          # needs the t8020-host image (Fedora 40 + qt5-qtbase-devel + kf5-kcalendarcore-devel)

## License
MIT, see [LICENSE](LICENSE).
