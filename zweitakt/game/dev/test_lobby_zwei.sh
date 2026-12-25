#!/bin/bash
# Zwei Spieler auf zwei nachgebauten Rechnern im selben Netz, Dienste nachgebaut. Aufruf (root): dev/test_lobby_zwei.sh ORDNER
# Die Netz-Namensraeume haben keinen Namen (unshare) und verschwinden von allein: netz_labor.py raeumt sonst alles weg, was mit zt_ anfaengt
if [ "$2" != innen ]; then exec unshare -n bash "$0" "$1" innen; fi
cd "$(dirname "$0")/.."; O=$1; rm -rf $O; mkdir -p $O; PIDS=(); ab(){ kill "${PIDS[@]}" 2>/dev/null; }; trap ab EXIT
unshare -n sleep 400 & NB=$!; PIDS+=($NB); sleep .3; ip link add zt_va type veth peer name zt_vb netns $NB; B="nsenter -t $NB -n"
ip addr add 192.168.178.20/24 dev zt_va; ip link set zt_va up; ip link set lo up; ip route add default dev zt_va; $B ip addr add 192.168.178.21/24 dev zt_vb; $B ip link set zt_vb up; $B ip link set lo up; $B ip route add default dev zt_vb
python3 dev/netz_dienste_nachbau.py 192.168.178.20 > $O/dienste.txt 2>&1 & PIDS+=($!); python3 dev/dienst_attrappe.py 8003 0.0.0.0 > $O/dienst.txt 2>&1 & PIDS+=($!); sleep 1
start(){ v="$O/data_$2/godot/app_userdata/ZWEITAKT- HEIMSHEIM"; mkdir -p "$v"; echo '{"v":1,"treff":[{"art":"peerjs","url":"ws://192.168.178.20:8001/peerjs","schluessel":"peerjs"},{"art":"ntfy","url":"http://192.168.178.20:8002"}],"stun":["192.168.178.20:3478"]}' > "$v/netz_dienste.json"
  XDG_DATA_HOME=$O/data_$2 nice -n 9 $1 timeout 220 godot --headless --path . --script res://dev/test_lobby_zwei.gd -- --rolle=$2 --ordner=$O --dienst=http://192.168.178.20:8003 $3 > $O/$2.txt 2>&1 & LETZTE=$!; PIDS+=($LETZTE); }
start "" anton; PA=$LETZTE; for i in $(seq 60); do [ -s $O/code1 ] && break; sleep .5; done; start "$B" mia "--beitreten=$(cat $O/code1)"; PB=$LETZTE
for i in $(seq 200); do sleep 1; kill -0 $PA 2>/dev/null || kill -0 $PB 2>/dev/null || break; done
for r in anton mia; do echo "--- $r"; grep -hE "^gut|^FEHL|Pruefungen|Internet|Weg:|Nachrichten|SCRIPT ERROR|Parse" -A1 $O/$r.txt | grep -v "^--\|^$"; done
