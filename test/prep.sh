#!/bin/sh
# Copy the app into test/app and adapt it for the stub Silica + fake Store.
set -e
T=$(cd "$(dirname "$0")" && pwd)
rm -rf "$T/app"
cp -r "$T/../qml" "$T/app"
cp "$T/FakeStore.qml" "$T/app/components/Store.qml"
cp "$T/FakeKeyRouter.qml" "$T/app/components/KeyRouter.qml"
printf 'singleton Store 1.0 Store.qml\nsingleton KeyRouter 1.0 KeyRouter.qml\n' > "$T/app/components/qmldir"
find "$T/app" -name '*.qml' -exec sed -i \
  -e '/EnterKey\./d' \
  -e 's/PageStatus\.Inactive/0/g; s/PageStatus\.Activating/1/g; s/PageStatus\.Active/2/g; s/PageStatus\.Deactivating/3/g' \
  -e 's/PageStackAction\.Immediate/1/g; s/PageStackAction\.Animated/0/g' \
  -e 's/BusyIndicatorSize\.ExtraSmall/0/g; s/Orientation\.Portrait/1/g; s/TruncationMode\.Fade/1/g' {} +
# pages that don't import components need it for the Store singleton
for f in "$T/app/harbour-tasks8020.qml"; do :; done
mkdir -p "$T/out"; rm -f "$T/out/"*.png
