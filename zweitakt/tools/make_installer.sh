#!/bin/bash
# Baut den Launcher: dist/ZWEITAKT-Launcher.exe (eine Datei, rund 2 MB, laeuft auf jedem Windows 10/11 ohne Zusatzprogramme).
# Aufruf: tools/make_installer.sh [--aus=DATEI] [--version=X.Y.Z]     Vorgabe fuer die Version: "launcher" in installer/paket.json
# Der Launcher kennt nur die feste Adresse aus installer/paket.json, nicht die Version des Spiels. Er wird VOR der Ablage gebaut (danach: tools/ablage.py ... --launcher=dist/ZWEITAKT-Launcher.exe).
set -euo pipefail
cd "$(dirname "$0")/.."
WURZEL=$PWD; ANGABEN=$WURZEL/installer/paket.json; AUS=$WURZEL/dist/ZWEITAKT-Launcher.exe; PY=${PYTHON:-python3}; VERSION=
for a in "$@"; do case "$a" in --aus=*) AUS=$(realpath -m "${a#--aus=}");; --version=*) VERSION=${a#--version=};; *) echo "Unbekannter Schalter: $a" >&2; exit 2;; esac; done
[ -n "$VERSION" ] || VERSION=$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1],encoding="utf-8"))["launcher"],end="")' "$ANGABEN")
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Die Version des Launchers sieht falsch aus: $VERSION" >&2; exit 1; }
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
"$DOTNET" build "$(P "$WURZEL/installer/setup/ZweitaktSetup.csproj")" -c Release --no-incremental -v q -clp:NoSummary "-p:Version=$VERSION"
mkdir -p "$(dirname "$AUS")"; cp -f "$WURZEL/installer/setup/bin/Release/net48/ZWEITAKT-Launcher.exe" "$AUS"
"$PY" -c 'import sys; b=[open(p,"rb").read() for p in sys.argv[1:]]; sys.exit(b[0] not in b[1])' "$ANGABEN" "$AUS" || { echo "FEHLER: Die Angaben aus paket.json stecken nicht im Launcher." >&2; exit 1; }
G=$(wc -c < "$AUS"); [ "$G" -le 4000000 ] || { echo "FEHLER: Der Launcher ist mit $((G / 1000)) KB zu gross (hoechstens 4000 KB)." >&2; exit 1; }
echo "fertig: $AUS, Version $VERSION, $((G / 1000)) KB"
