#!/bin/sh
# Builds dist/harbour-tasks8020-<ver>-1.aarch64.rpm
#  1. moc with Qt 5.6 (sub8020-qt56 image, same moc revision as Sailfish's Qt 5.6.3)
#  2. clang/lld cross-compile against the Sailfish 5.1 aarch64 SDK target (../tasks8020-sdk/sysroot)
#  3. rpmbuild --target aarch64
set -e
V=0.3.5
ARCH=${1:-aarch64}
HERE=$(cd "$(dirname "$0")" && pwd)
SYSROOT=${SYSROOT:-$HOME/tasks8020-sdk/sysroot}
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

podman run --rm -v "$HERE":/src:ro,Z -v "$W":/w:Z localhost/sub8020-qt56 \
  sh -c '/usr/lib64/qt5/bin/moc -ftaskstore.h /src/src/taskstore.h -o /w/moc_taskstore.cpp && /usr/lib64/qt5/bin/moc -fkeyrouter.h /src/src/keyrouter.h -o /w/moc_keyrouter.cpp'

podman run --rm -v "$HERE":/src:Z -v "$SYSROOT":/sysroot:ro,z -v "$W":/w:Z \
  -e APP_VERSION=$V localhost/tasks8020-build sh -c "
    set -e
    sh /src/build-native.sh $ARCH /sysroot /w /w/out
    P=/w/harbour-tasks8020-$V
    mkdir -p \$P
    cp -r /src/qml /src/icons /src/harbour-tasks8020.desktop /w/out/harbour-tasks8020 \$P/
    tar -C /w -czf /w/harbour-tasks8020-$V.tar.gz harbour-tasks8020-$V
    mkdir -p /w/rpm/SOURCES && cp /w/harbour-tasks8020-$V.tar.gz /w/rpm/SOURCES/
    rpmbuild --define '_topdir /w/rpm' --define 'app_version $V' --target $ARCH -bb /src/rpm/harbour-tasks8020.spec >/w/rpmbuild.log 2>&1 || { cat /w/rpmbuild.log; exit 1; }
    mkdir -p /src/dist && cp /w/rpm/RPMS/$ARCH/*.rpm /src/dist/
  "
ls -la "$HERE/dist"
