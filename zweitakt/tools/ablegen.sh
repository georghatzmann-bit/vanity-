#!/bin/bash
# Legt ein fertig geprueftes Spiel zum Herunterladen ab. Laeuft nur im Arbeitsablauf zweitakt-testversion.yml, nach der bestandenen Probe auf Windows.
# Aufruf: tools/ablegen.sh <ablage-ordner> <version>        ZT_PROBE=1: nur zeigen, nichts hochladen
#   <ablage-ordner>/version/*   grosse Dateien dieser Version            -> Release "zweitakt-v<version>", wird nie veraendert
#   <ablage-ordner>/fest/*      ZWEITAKT-Launcher.exe, manifest.json     -> Release "zweitakt", immer dieselbe Adresse. manifest.json kommt als Letztes:
#                               erst dann sehen Launcher die neue Version
# Im selben Projekt liegen andere Programme, die sich ueber "latest" aktualisieren. Darum ist hier alles prerelease und latest=false, und es werden nur Marken angefasst, die mit "zweitakt" anfangen.
set -euo pipefail
ORDNER=${1:?Ordner fehlt}; V=${2:?Version fehlt}; REPO=${GITHUB_REPOSITORY:?}
[[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || { echo "Version sieht falsch aus: $V"; exit 1; }
FEST=zweitakt; MARKE=zweitakt-v$V
for f in fest/ZWEITAKT-Launcher.exe fest/manifest.json; do [ -s "$ORDNER/$f" ] || { echo "Es fehlt: $f"; exit 1; }; done
compgen -G "$ORDNER/version/*" >/dev/null || { echo "Es fehlen die Spieldateien"; exit 1; }
find "$ORDNER/version" -type f -size +1950M -printf 'Zu gross fuer GitHub: %p\n' | grep . && exit 1
tu(){ if [ -n "${ZT_PROBE:-}" ]; then echo "WUERDE: $*"; else "$@"; fi; }
nochmal(){ local n; for n in 1 2 3 4; do "$@" && return 0; echo "  Versuch $n ging schief, warte"; sleep $((n * 15)); done; return 1; }
gibt_es(){ [ -z "${ZT_PROBE:-}" ] && gh release view "$1" -R "$REPO" >/dev/null 2>&1; }
VORHER=$([ -n "${ZT_PROBE:-}" ] && echo egal || gh api "repos/$REPO/releases/latest" --jq .tag_name)

echo "== $MARKE"
if gibt_es "$MARKE" && [ "$(gh release view "$MARKE" -R "$REPO" --json isDraft --jq .isDraft)" = false ]; then echo "Liegt schon da. Eine fertige Version wird nicht veraendert: bitte die Nummer in VERSION.txt erhoehen."; exit 1; fi
# ohne --target: die Marke zeigt auf den Hauptzweig. Auf einen Stand mit geaenderten Arbeitsablaeufen darf dieser Schluessel keine Marke setzen
gibt_es "$MARKE" || tu gh release create "$MARKE" -R "$REPO" --draft --prerelease --latest=false --title "ZWEITAKT: HEIMSHEIM $V (Spieldateien)" --notes "Diese Dateien holt der Launcher von selbst. Zum Spielen brauchst du nur den Launcher: https://github.com/$REPO/releases/tag/$FEST"
for f in "$ORDNER"/version/*; do echo "  $(basename "$f") ($(($(stat -c %s "$f") / 1048576)) MB)"; nochmal tu gh release upload "$MARKE" "$f" -R "$REPO" --clobber; done
tu gh release edit "$MARKE" -R "$REPO" --draft=false --prerelease --latest=false

echo "== $FEST"
TEXT="Lade **ZWEITAKT-Launcher.exe** herunter und starte sie. Der Launcher holt das Spiel, hält es aktuell und startet es.

Zeigt Windows eine blaue Warnung: **Weitere Informationen**, dann **Trotzdem ausführen**. Der Launcher hat keine gekaufte Unterschrift.

Aktuelle Version: $V"
gibt_es "$FEST" || tu gh release create "$FEST" -R "$REPO" --prerelease --latest=false --title "ZWEITAKT: HEIMSHEIM" --notes "$TEXT"
nochmal tu gh release upload "$FEST" "$ORDNER/fest/ZWEITAKT-Launcher.exe" -R "$REPO" --clobber
for f in "$ORDNER"/fest/*; do case "$(basename "$f")" in ZWEITAKT-Launcher.exe|manifest.json) ;; *) nochmal tu gh release upload "$FEST" "$f" -R "$REPO" --clobber;; esac; done
nochmal tu gh release upload "$FEST" "$ORDNER/fest/manifest.json" -R "$REPO" --clobber
tu gh release edit "$FEST" -R "$REPO" --prerelease --latest=false --notes "$TEXT"
[ -n "${ZT_PROBE:-}" ] && exit 0

echo "== Nachsehen, ohne Anmeldung, wie der Launcher"
A=https://github.com/$REPO/releases/download; T=$(mktemp -d)
hole(){ nochmal curl -fsSL --retry 3 -A ZWEITAKT-Launcher -o "$2" "$1"; }
for f in "$ORDNER"/fest/*; do n=$(basename "$f"); hole "$A/$FEST/$n" "$T/$n"; cmp "$f" "$T/$n" || { echo "FEHLER: $n kommt anders an"; exit 1; }; echo "  gut $n"; done
for f in "$ORDNER"/version/*; do n=$(basename "$f"); g=$(stat -c %s "$f"); von=$((g > 65536 ? g - 65536 : 0))
  nochmal curl -fsSL --retry 3 -A ZWEITAKT-Launcher -r "$von-$((g - 1))" -o "$T/s" "$A/$MARKE/$n"; cmp <(tail -c "+$((von + 1))" "$f") "$T/s" || { echo "FEHLER: $n kommt anders an"; exit 1; }; echo "  gut $n (Ende stimmt, Teilstuecke gehen)"; done
NACHHER=$(gh api "repos/$REPO/releases/latest" --jq .tag_name)
[ "$VORHER" = "$NACHHER" ] || { echo "FEHLER: latest hat sich geaendert ($VORHER -> $NACHHER)"; exit 1; }
echo "Fertig. Adresse fuer Spieler: https://github.com/$REPO/releases/tag/$FEST"
