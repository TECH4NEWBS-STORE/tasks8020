#!/bin/sh
# Cross-compiles the native binary for one Sailfish arch with clang + lld.
# Usage (inside tasks8020-build): build-native.sh <arch> <sysroot> <mocdir> <out>
set -e
ARCH=$1; SR=$2; MOCDIR=$3; OUT=$4
case $ARCH in
  aarch64) TRIPLE=aarch64-meego-linux-gnu; LIBDIR=lib64 ;;
  armv7hl) TRIPLE=armv7hl-meego-linux-gnueabi; LIBDIR=lib ;;
esac
GCCV=$(ls $SR/usr/$LIBDIR/gcc/$TRIPLE/ 2>/dev/null || ls $SR/usr/lib/gcc/$TRIPLE/)
Q=$SR/usr/include/qt5
CXXFLAGS="--target=$TRIPLE --sysroot=$SR -O2 -fPIC -std=c++17 -DQT_NO_DEBUG -DAPP_VERSION=\"${APP_VERSION:-0.0.0}\" -DQT_CORE_LIB -DQT_GUI_LIB -DQT_QML_LIB -DQT_QUICK_LIB -DQT_NETWORK_LIB \
 -isystem $SR/usr/include/c++/$GCCV -isystem $SR/usr/include/c++/$GCCV/$TRIPLE \
 -I$Q -I$Q/QtCore -I$Q/QtGui -I$Q/QtQml -I$Q/QtQuick -I$Q/QtDBus -I$Q/QtNetwork -I$Q/QtXml -I$SR/usr/include/accounts-qt5 -I$SR/usr/include/signon-qt5 -I$SR/usr/include/sailfishapp \
 -I$SR/usr/include/KF5/KCalendarCore -I$SR/usr/include/KF5/KCalendarCore/kcalendarcore -I$SR/usr/include/KF5 \
 -Wno-deprecated-declarations -Wno-inconsistent-missing-override -Wno-unknown-warning-option -Wno-error=enum-constexpr-conversion -Wno-enum-constexpr-conversion"
mkdir -p $OUT/obj
for f in main taskstore davxml keyrouter; do
  clang++ $CXXFLAGS -c /src/src/$f.cpp -o $OUT/obj/$f.o
done
for m in taskstore keyrouter; do
  clang++ $CXXFLAGS -c $MOCDIR/moc_$m.cpp -I/src/src -o $OUT/obj/moc_$m.o
done
clang++ --target=$TRIPLE --sysroot=$SR -fuse-ld=lld -pie -rdynamic \
  -B$SR/usr/$LIBDIR/gcc/$TRIPLE/$GCCV -L$SR/usr/$LIBDIR/gcc/$TRIPLE/$GCCV -L$SR/usr/$LIBDIR -L$SR/$LIBDIR \
  -Wl,-rpath-link,$SR/usr/$LIBDIR -Wl,-rpath-link,$SR/$LIBDIR -Wl,--as-needed \
  $OUT/obj/*.o -o $OUT/harbour-tasks8020 \
  -lsailfishapp -laccounts-qt5 -lsignon-qt5 -lQt5Xml -lKF5CalendarCore -lQt5Quick -lQt5Qml -lQt5Network -lQt5Gui -lQt5Core -lstdc++ -lm -lgcc_s
llvm-strip $OUT/harbour-tasks8020
