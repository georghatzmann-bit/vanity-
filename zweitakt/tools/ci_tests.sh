#!/bin/bash
# Schnelle Pruefstaende ohne Bild vor dem Export (zusammen etwa 5 Minuten). Jeder mit eigenem, leerem Spielstand-Ordner.
# Aufruf: tools/ci_tests.sh [name...]     alle, vier auf einmal: tools/ci_tests.sh --gleichzeitig=4 [name...]
# Protokolle: $ZT_LOG (Standard /tmp/zt_tests)     Rueckgabe 1, wenn einer rot ist
set -u -o pipefail
cd "$(dirname "$0")/../game" || exit 1
LOG=${ZT_LOG:-/tmp/zt_tests}; mkdir -p "$LOG"; rot=()
# name | Sekunden bis zum Abbruch | Godot-Schalter | Schalter fuer den Pruefstand | Versuche (nur fuer Pruefstaende, die wuerfeln: ein echter Fehler ist in jedem Versuch rot)
LISTE='test_klang|180||
test_recht|180||
test_katalog|300|--fixed-fps 120|--only=schema,neue,dominanz
test_strom|300|--fixed-fps 60|
test_schild|300||--gepaeck
test_figuren|300|||3
test_shop|300||
test_jobs|500|--fixed-fps 60|--only=fahren,abbruch,arten,orte,geld,speichern,kunden,markt
test_missionen|400||--only=katalog,kurse,scheitern,serie
test_verschleiss|300|--fixed-fps 60|--only=daten,aus,vollgas
test_motorsatz|200||
test_einfahren|300|--fixed-fps 60|--only=start,kurz,teile,regeln,baustelle
test_zufuss|400|--fixed-fps 60|--teil=kern,spiel,polizei --mal=20
test_ab_online|420|||2
test_mcd_besuch|400|--fixed-fps 60|--teil=besuch,mitnehmen,abbruch,festnahme,tuer,schilder|2
test_netz|400||--only=code,paket,serie,puffer,verteiler,fern,abbruch,version,muell,zwei,eilig,voll|2
test_stimme|180||teil=alle|2
test_freunde|200|||2
test_ui2|300||--nur=lobby
test_ui|200||--nur=karteziehen
test_bestellen|200||
test_heimreise|200||
test_werkstatt_pause|200||
test_lenkung|300|--fixed-fps 60|--only=gas
test_rat|400||--moped=eride,jet --sekunden=20
test_schalten|240|--fixed-fps 60|
test_kupplung_haengt|200||
test_siegel|120||
test_zuhause|200|--fixed-fps 60|
test_auspacken|300|--fixed-fps 60|--mopeds=s51,ninja --slots=auspuff,kerze,reifen,verkleidung,gabel,spiegel
test_anzeige|120||
test_tacho|240||
test_freunde_ort|200||
test_mert|480|--fixed-fps 60|--only=rennen,faelle,netz,haengt,sperre,strasse,tasten --moped=s51 --mal=4
test_hund|120||
test_fabian|420|--fixed-fps 60|--teil=weg,suche,knall,netz
test_schwarzmarkt|200||
test_admin_show|240||--only=mal,paket,wetter
test_admin|300|||2
test_rennen|400|--fixed-fps 60|
test_polizei_szene|600|--fixed-fps 60|--fall=lang,kurz,fest,wache,flucht,nochmal,karte,beifahrer,halten,sturz,fuss,stelle
test_einbaufilm|300||
test_faeden|120||
test_raeume|60||
test_sozius|300|--fixed-fps 60|--teil=platz,faelle --moped=s51
test_sitz|400|--fixed-fps 60|--teil=plaetze,abbruch,weg,tragen,speichern,tasten --plaetze=1-32'
# Alle nebeneinander: jeder Pruefstand laeuft als eigener Aufruf dieses Skripts, immer N auf einmal. So kommt ein neuer Eintrag in der Liste von selbst mit dran
if [[ "${1:-}" == --gleichzeitig=* ]]; then
  N=${1#*=}; shift; IFS=$'\n' read -r -d '' -a namen < <(cut -d'|' -f1 <<<"$LISTE"; printf '\0'); D=$(mktemp -d); i=0; [ $# -gt 0 ] && namen=("$@")
  for n in "${namen[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$N" ]; do wait -n || true; done
    { bash "$PWD/../tools/ci_tests.sh" "$n" >"$D/$n" 2>&1; echo $? >"$D/$n.rc"; grep -v -e '^Alle Pruefstaende' -e '^Rot:' "$D/$n"; } &
  done; wait
  for n in "${namen[@]}"; do [ "$(cat "$D/$n.rc" 2>/dev/null)" = 0 ] && i=$((i+1)) || rot+=("$n"); done; rm -rf "$D"
  echo "$i von ${#namen[@]} Pruefstaenden gruen"; [ ${#rot[@]} = 0 ] && exit 0; echo "Rot: ${rot[*]}"; exit 1
fi
while IFS='|' read -r n sek gs ts mal <&3; do
  [ $# -gt 0 ] && [[ " $* " != *" $n "* ]] && continue
  t0=$SECONDS
  for v in $(seq 1 "${mal:-1}"); do
    XDG_DATA_HOME=$(mktemp -d); export XDG_DATA_HOME
    # die Schalter sollen getrennt ankommen:
    # shellcheck disable=SC2086
    timeout -k 10 "$sek" godot --headless $gs --path . --script "res://dev/$n.gd" -- $ts >"$LOG/$n.log" 2>&1 </dev/null; r=$?; rm -rf "$XDG_DATA_HOME"
    [ $r = 0 ] && ! grep -qE 'SCRIPT ERROR|Parse Error|Failed to load script' "$LOG/$n.log" && { ok=1; break; }
    ok=0; cp "$LOG/$n.log" "$LOG/$n.versuch$v.log"; [ "$v" -lt "${mal:-1}" ] && { echo "HINWEIS $n: Versuch $v rot, noch einmal"; grep -E '^ *(FEHLER|ROT )' "$LOG/$n.log" | head -5 | sed 's/^/        /'; }
  done
  if [ $ok = 1 ]; then echo "gut     $n ($((SECONDS-t0)) s, Versuch $v)"
  else rot+=("$n"); echo "FEHLER  $n (Rueckgabe $r nach $((SECONDS-t0)) s)"; { grep -E 'FEHLER|^ *ROT |SCRIPT ERROR|Parse Error|Failed to load' "$LOG/$n.log" | head -15; echo ...; tail -n 8 "$LOG/$n.log"; } | sed 's/^/        /'; fi
done 3<<<"$LISTE"
[ ${#rot[@]} = 0 ] && { echo "Alle Pruefstaende gruen."; exit 0; }
echo "Rot: ${rot[*]}"; exit 1
