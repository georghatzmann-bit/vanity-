#!/bin/bash
# Baut das Setup: dist/ZWEITAKT-Heimsheim-Setup.exe (eine Datei, laeuft auf jedem Windows 10/11 ohne Zusatzprogramme).
# Aufruf: tools/make_installer.sh [manifest.json] [--aus=DATEI]     Vorgabe: dist/paket/manifest.json (kommt aus tools/make_paket.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
WURZEL=$PWD; MANIFEST=$WURZEL/dist/paket/manifest.json; AUS=$WURZEL/dist/ZWEITAKT-Heimsheim-Setup.exe
for a in "$@"; do case "$a" in --aus=*) AUS=$(realpath -m "${a#--aus=}");; -*) echo "Unbekannter Schalter: $a" >&2; exit 2;; *) MANIFEST=$(realpath "$a");; esac; done
if [ ! -f "$MANIFEST" ]; then
  echo "ACHTUNG: $MANIFEST fehlt. Das Setup kennt dann kein Paket und kann nur entfernen. Erst tools/make_paket.sh laufen lassen." >&2
  MANIFEST=$WURZEL/installer/setup/manifest.leer.json
fi
PY=${PYTHON:-python3}; VERSION=$("$PY" -c 'import json,re,sys; v=json.load(open(sys.argv[1],encoding="utf-8")).get("version","1.0.0"); print(v if re.fullmatch(r"\d+(\.\d+){1,3}",v) else "1.0.0",end="")' "$MANIFEST")
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1

# WPF braucht das WindowsDesktop-SDK. Das SDK von Microsoft hat es immer, das aus Ubuntu nicht.
kann_wpf() { local d; d=$("$1" --list-sdks 2>/dev/null | tr -d '\r' | tr '\\' / | sed -n 's/^\([^ ]*\) \[\(.*\)\]$/\2\/\1/p' | tail -1); [ -n "$d" ] && [ -d "$d/Sdks/Microsoft.NET.Sdk.WindowsDesktop" ]; }
SDK_VERSION=8.0.428; SDK_ORDNER=${ZWEITAKT_DOTNET:-$HOME/.cache/zweitakt/dotnet-$SDK_VERSION}; DOTNET=
for d in "$(command -v dotnet || true)" "$SDK_ORDNER/dotnet"; do if [ -n "$d" ] && [ -x "$d" ] && kann_wpf "$d"; then DOTNET=$d; break; fi; done
if [ -z "$DOTNET" ]; then
  [ "$(uname -sm)" = "Linux x86_64" ] || { echo "Es fehlt das .NET SDK 8 von Microsoft: https://dotnet.microsoft.com/download" >&2; exit 1; }
  echo "Hole das .NET SDK $SDK_VERSION von Microsoft nach $SDK_ORDNER"
  mkdir -p "$SDK_ORDNER"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  curl -fsSL --retry 3 -o "$T/sdk.tgz" "https://builds.dotnet.microsoft.com/dotnet/Sdk/$SDK_VERSION/dotnet-sdk-$SDK_VERSION-linux-x64.tar.gz"
  echo "33212bb99a2bf003973d41106c7e8fe94208a12958ff601d4a476be379403c85a7dc9183a6ec64dfb44ded7102965be09f35add1758e68e9251bae7891d7b7bf  $T/sdk.tgz" | sha512sum -c --quiet
  tar xzf "$T/sdk.tgz" -C "$SDK_ORDNER"; DOTNET=$SDK_ORDNER/dotnet
fi
P() { if command -v cygpath >/dev/null; then cygpath -w "$1"; else echo "$1"; fi; }      # Git-Bash unter Windows
# --no-incremental: sonst bliebe bei einer aelteren manifest.json die vorige im Setup stecken
"$DOTNET" build "$(P "$WURZEL/installer/setup/ZweitaktSetup.csproj")" -c Release --no-incremental -v q -clp:NoSummary "-p:ManifestDatei=$(P "$MANIFEST")" "-p:Version=$VERSION"
mkdir -p "$(dirname "$AUS")"; cp -f "$WURZEL/installer/setup/bin/Release/net48/ZWEITAKT-Heimsheim-Setup.exe" "$AUS"
"$PY" -c 'import sys; b=[open(p,"rb").read() for p in sys.argv[1:]]; sys.exit(b[0] not in b[1])' "$MANIFEST" "$AUS" || { echo "FEHLER: Die manifest.json steckt nicht im Setup." >&2; exit 1; }
echo "fertig: $AUS, Version $VERSION, $(($(wc -c < "$AUS") / 1000)) KB"
