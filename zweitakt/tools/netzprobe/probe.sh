#!/bin/bash
# Netzprobe: bash probe.sh wirt|gast <paar 2-9> <laufnummer>. Holt aus spiel.tar.gz nur das Netzteil des Spiels, dazu die Ortsdaten aus dem Projekt, und startet dev/netz_probe.gd
set -u
rolle=$1; paar=$2; lauf=$3; hier=$(cd "$(dirname "$0")" && pwd); G=${GODOT:-godot}; A=23456789ABCDEFGHJKLMNPQRSTUVWXYZ
mkdir -p np; tar xzf "$hier/spiel.tar.gz" -C np; cp "$hier/../../game/data/"{height.r32,buildings_meta.json,map.json,parts.json} np/game/data/
z=$(( (lauf * 7919 + paar * 104729 + 1234567) % 33554432 )); code=$paar; for i in 1 2 3 4 5; do code+=${A:$((z % 32)):1}; z=$((z / 32)); done
extra=${EXTRA:-}
if [ "$rolle" = wirt ]; then a="--rolle=wirt --code=$code --sekunden=420 --bis_gast --laut"; else a="--rolle=gast --code=$code --warten=360 --laut"; fi
L=()
if [ "${NAT:-}" = streng ]; then          # Rechner hinter einem strengen Router: jede Verbindung bekommt draussen einen neuen, zufaelligen Platz, herein kommt nur die Antwort
  sudo ip netns add heim; sudo ip link add a0 type veth peer name b0; sudo ip link set b0 netns heim; sudo ip addr add 10.77.0.1/24 dev a0; sudo ip link set a0 up
  sudo ip netns exec heim ip addr add 10.77.0.2/24 dev b0; sudo ip netns exec heim ip link set b0 up; sudo ip netns exec heim ip link set lo up; sudo ip netns exec heim ip route add default via 10.77.0.1
  sudo sysctl -qw net.ipv4.ip_forward=1; sudo iptables -P FORWARD ACCEPT; sudo iptables -t nat -A POSTROUTING -s 10.77.0.0/24 -p udp -j MASQUERADE --random-fully; sudo iptables -t nat -A POSTROUTING -s 10.77.0.0/24 -j MASQUERADE
  sudo mkdir -p /etc/netns/heim; echo nameserver 1.1.1.1 | sudo tee /etc/netns/heim/resolv.conf >/dev/null; L=(sudo ip netns exec heim sudo -u "$USER" env "HOME=$HOME"); "${L[@]}" curl -sS -o /dev/null -w 'hinter dem Router: %{http_code}\n' https://ntfy.sh/v1/health
fi
${L[@]+"${L[@]}"} "$G" --headless --no-header --path np/game --script res://dev/netz_probe.gd -- $a $extra 2>ablauf.txt | tee aus.txt; r=${PIPESTATUS[0]}
echo "--- Ablauf"; head -c 6000 ablauf.txt
grep '^{' aus.txt | head -1 > zeile.json || true
{ echo "### $rolle, Paar $paar, ${RUNNER_OS:-hier}: Rueckgabe $r"; echo '```'; cat zeile.json; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
exit "$r"
