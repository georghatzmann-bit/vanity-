#!/bin/bash
# Packt das exportierte Spiel in Teile (je hoechstens 1,4 GB) und schreibt manifest.json mit Groessen und Pruefsummen.
# Aufruf: tools/make_paket.sh <ordner-mit-exportiertem-spiel> [--aus=ORDNER] [--version=1.0.0] [--basis=URL] [--seite=URL] [--teil-mb=1400]
# Ergebnis: dist/paket/ZWEITAKT-Heimsheim-App-<version>-win-x64.teilN.zip + dist/paket/manifest.json (Anschliessend: tools/make_installer.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
exec "${PYTHON:-python3}" installer/werkzeug/paket.py "$@"
