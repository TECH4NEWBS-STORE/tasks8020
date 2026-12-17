#!/bin/sh
# Headless UI test in a Qt 5.6 container (same Qt version as Sailfish OS).
set -e
T=$(cd "$(dirname "$0")" && pwd)
sh "$T/prep.sh"
podman run --rm -v "$T":/t:Z -v "$T/out":/out:Z localhost/sub8020-qt56 \
  sh -c 'dbus-uuidgen > /etc/machine-id; cd /t && xvfb-run -a -s "-screen 0 800x800x24" qmltestrunner -import /t/stubs -input /t/run.qml 2>&1' \
  | grep -E "###|Error|error|warning: qrc|ReferenceError|TypeError|Cannot|not a type|is not|Totals" | grep -v "^$" | head -60
