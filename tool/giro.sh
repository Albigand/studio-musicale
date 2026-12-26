#!/usr/bin/env bash
# Giro di integrazione completo da una copia del codice, così si può continuare a scrivere intanto.
set -uo pipefail
cd "$(dirname "$0")/.."
SRC="$HOME/.cache/studio-musicale-notte/src"; mkdir -p "$SRC"
rsync -a --delete --exclude /build --exclude /.git ./ "$SRC/"
cd "$SRC"
tool/dev.sh build --debug --target-platform android-x64 -t integration_test/app_test.dart || exit 1
tool/dev.sh emu-up && tool/dev.sh itest-run; r=$?
tool/dev.sh emu-down
exit $r
