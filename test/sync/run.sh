#!/bin/sh
# Builds TaskStore for the host and runs synctest against Nextcloud on localhost:8088.
set -e
T=$(cd "$(dirname "$0")/../.." && pwd)
podman run --rm --network host -v "$T":/src:Z localhost/t8020-host sh -c '
  set -e; mkdir -p /b && cd /b
  /usr/lib64/qt5/bin/moc -ftaskstore.h /src/src/taskstore.h -o moc_taskstore.cpp
  g++ -std=c++17 -fPIC -O1 -DAPP_VERSION=\"test\" -DTASKS8020_NO_ACCOUNTS -I/src/src -I/usr/include/KF5/KCalendarCore \
     $(pkg-config --cflags Qt5Core Qt5Gui Qt5Network) \
     /src/src/taskstore.cpp /src/src/davxml.cpp moc_taskstore.cpp /src/test/sync/synctest.cpp -o synctest \
     -lKF5CalendarCore $(pkg-config --libs Qt5Core Qt5Gui Qt5Network)
  ./synctest'
