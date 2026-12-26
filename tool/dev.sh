#!/usr/bin/env bash
# Unico punto d'accesso a build, test ed emulatore: un lavoro pesante alla volta,
# mai build ed emulatore insieme, mai un dispositivo diverso da emulator-5580.
# Motore grafico swangle: con swiftshader l'emulatore stesso va in Segmentation fault aprendo Lezioni.
set -euo pipefail
cd "$(dirname "$0")/.."
NIGHT="$HOME/.cache/studio-musicale-notte"; SDK="$HOME/Android/Sdk"; SERIAL=emulator-5580
PIDF="$NIGHT/emu.pid"; mkdir -p "$NIGHT"
adb_() { timeout "${ADB_TIMEOUT:-90}" "$SDK/platform-tools/adb" -s "$SERIAL" "$@"; }
emu_on() { [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null && grep -aq studio_musicale "/proc/$(cat "$PIDF")/cmdline"; }
need_mb() { local i; for i in $(seq 1 80); do [ "$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)" -ge "$1" ] && return; sleep 15; done; echo "MEMORIA INSUFFICIENTE (servono $1 MB)"; exit 75; }
lock() { exec 9>"$NIGHT/lock"; flock -w 1200 9 || { echo "OCCUPATO"; exit 75; }; }
# L'informativa promette che l'app non può usare Internet: nessuna libreria deve aggiungere il permesso di nascosto.
offline() { local m; m=$(find build/app/intermediates/merged_manifests/release -name AndroidManifest.xml 2>/dev/null) || true
            [ -z "$m" ] || ! grep -l 'permission.INTERNET' $m || { echo "ERRORE: la versione release chiede il permesso Internet, l'informativa sarebbe falsa"; exit 1; }; }
cmd="${1:?uso: dev.sh build|bundle|test|emu-up|emu-down|device|itest-run}"; shift
case "$cmd" in
  build)    emu_on && { echo "RIFIUTO: emulatore acceso"; exit 1; }; lock; need_mb 6000
            flutter build apk --no-android-gradle-daemon "$@" 9>&-; offline ;;
  bundle)   emu_on && { echo "RIFIUTO: emulatore acceso"; exit 1; }; lock; need_mb 6000 # per il Play Store
            flutter build appbundle --no-android-gradle-daemon "$@" 9>&-; offline ;;
  test)     emu_on && { echo "RIFIUTO: emulatore acceso"; exit 1; }; lock; flutter test -j 2 "$@" 9>&- ;;
  emu-up)   emu_on && { echo "già acceso"; exit 0; }; lock; need_mb 5000
            ANDROID_AVD_HOME="$NIGHT/avd" setsid nohup bash -c '"$@"; echo "USCITA EMULATORE: $?"' studio_musicale "$SDK/emulator/emulator" -avd studio_musicale -port 5580 -no-window -no-audio \
              -no-boot-anim -no-snapshot -gpu "${GPU:-swangle_indirect}" -memory 2048 -cores 4 >"$NIGHT/emu.log" 2>&1 9>&- </dev/null & echo $! >"$PIDF"
            for i in $(seq 1 60); do [ "$(ADB_TIMEOUT=10 adb_ shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { sleep 8; echo "acceso"; exit 0; }; sleep 4; done
            echo "EMULATORE NON PARTITO"; exit 1 ;;
  emu-down) emu_on || { rm -f "$PIDF"; echo "già spento"; exit 0; }
            adb_ emu kill || true; for i in $(seq 1 20); do emu_on || break; sleep 1; done; emu_on && kill "$(cat "$PIDF")"; rm -f "$PIDF"; echo "spento" ;;
  device)   emu_on || { echo "RIFIUTO: emulatore spento"; exit 1; }; adb_ "$@" ;;
  itest-run) # installa l'APK di integrazione e legge l'esito dal log
            emu_on || { echo "RIFIUTO: emulatore spento"; exit 1; }
            PKG=io.github.albigand.studio_musicale; OUT="$NIGHT/itest.txt"
            adb_ install -r -g "${1:-build/app/outputs/flutter-apk/app-debug.apk}" | tail -1
            adb_ shell am force-stop $PKG; adb_ logcat -c; adb_ shell am start -n $PKG/.MainActivity >/dev/null
            # righe stampate dal test: "FOTO nome" fotografa lo schermo, "TASTO …" agisce come una persona
            mkdir -p "$NIGHT/foto"; rm -f "$NIGHT"/foto/*.png
            (ADB_TIMEOUT=600 adb_ logcat -s flutter:V | grep --line-buffered -oE '(FOTO|TASTO) [a-z0-9_ -]*' | while read -r what n x y; do case "$what $n" in
              FOTO*) adb_ exec-out screencap -p >"$NIGHT/foto/$n.png" ;;
              "TASTO casa") adb_ shell input keyevent KEYCODE_HOME ;;
              "TASTO spegni") adb_ shell input keyevent KEYCODE_SLEEP ;;
              "TASTO torna") adb_ shell "input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; am start -n $PKG/.MainActivity" ;;
              "TASTO tocca") adb_ shell input tap "$x" "$y" ;;
              "TASTO servizi") adb_ shell "dumpsys activity services $PKG | grep -E 'isForeground|foregroundServiceType'; dumpsys notification --noredact | grep -A3 'pkg=$PKG' | head -8" >"$NIGHT/servizi.txt" ;;
            esac </dev/null >/dev/null; done) >/dev/null 2>&1 & SHOTS=$!
            trap 'pkill -P $SHOTS 2>/dev/null; kill $SHOTS 2>/dev/null || true' EXIT
            for i in $(seq 1 120); do emu_on || { tail -5 "$NIGHT/emu.log"; echo "ESITO: EMULATORE CADUTO"; exit 1; }; adb_ logcat -d -s flutter:V AndroidRuntime:E >"$OUT"
              grep -q 'All tests passed!' "$OUT" && { grep -E 'NOTTE' "$OUT" | cut -c1-220 || true; echo "ESITO: VERDE"; exit 0; }
              grep -qE 'Some tests failed|FATAL EXCEPTION' "$OUT" && { cut -c1-220 "$OUT" | tail -60; echo "ESITO: ROSSO"; exit 1; }; sleep 5; done
            tail -40 "$OUT"; echo "ESITO: NESSUNO (timeout)"; exit 1 ;;
  *) echo "comando sconosciuto: $cmd"; exit 2 ;;
esac
