#!/bin/bash
# ZWEITAKT: HEIMSHEIM - alles backen, was nicht von Hand gemacht ist. Jeder Schritt ist einzeln aufrufbar.
#
#   tools/bake_all.sh                    alles, was im Git fehlt (game/baked/...), in der richtigen Reihenfolge
#   tools/bake_all.sh alles              zusaetzlich alle Modelle, Texturen, Figuren, Mopeds und Klaenge neu (Stunden!)
#   tools/bake_all.sh boden natur        nur diese Gruppen            tools/bake_all.sh natur_baeume   nur dieser Schritt
#   tools/bake_all.sh alles natur        Gruppe samt Modell-Schritten (ohne 'alles' nur die Backdaten der Gruppe)
#   tools/bake_all.sh --ab=props         diesen Schritt und alle danach (mit "alles" davor: auch die Modell-Schritte)
#   tools/bake_all.sh --zeige [...]      Trockenlauf: zeigt nur, was laufen wuerde
#   tools/bake_all.sh --liste            alle Schritte mit Erklaerung und Dauer
#
# ZT_RAW   Ordner mit den Rohdaten (Hoehenmodell, Luftbild, OSM); ohne sie laesst sich Boden und Natur nicht backen.
# ZT_FIG   Rohdaten der Figuren (MakeHuman, CC0), NATUR_TMP Zwischenstaende der Pflanzen. Zeiten: aus den Berichten
#          der Erbauer oder geschaetzt (4 Kerne, Rechner sonst frei).
# Ein Schritt, der fehlschlaegt, haelt alles an. Danach mit --ab=<schritt> weitermachen. Protokolle: $ZT_LOG (Standard /tmp/zt_bake).
set -u -o pipefail
WURZEL="$(cd "$(dirname "$0")/.." && pwd)"; cd "$WURZEL" || exit 1
export ZT_RAW="${ZT_RAW:-/tmp/claude-0/s/774785565310/scratchpad}"; export ZT_ROH="${ZT_ROH:-$ZT_RAW}" NATUR_TMP="${NATUR_TMP:-$ZT_RAW/natur}" OMP_NUM_THREADS="${OMP_NUM_THREADS:-2}"
LOG="${ZT_LOG:-/tmp/zt_bake}"; G="godot --headless --path game --script"
N=(); GR=(); ART=(); D=(); T=(); C=()
# schritt <name> <gruppe> <baked|modell> <dauer> <erklaerung> <befehl>
schritt(){ N+=("$1"); GR+=("$2"); ART+=("$3"); D+=("$4"); T+=("$5"); C+=("$6"); }

# ---- 1 Himmel und Effekte: haengt von nichts ab
schritt himmel          himmel      baked  "2 min"  "Himmelsfarben, Wolkenrauschen, Mond, Sonnenstand (sky.gd, sky_wolken.gd)"                     "python3 tools/bake_sky.py"
schritt fx              himmel      baked  "1 min"  "Rauch- und Feuer-Bilder als Rohdaten"                                                         "python3 tools/bake_fx.py"
schritt fx_godot        himmel      baked  "10 s"   "Rauch- und Feuer-Bilder als Godot-Texturen"                                                   "$G res://dev/bake_fx.gd"
# ---- 2 Boden: Grundlage fuer alles andere (Strassennetz net.pkl, Bodenhoehen, Karten)
schritt boden           boden       baked  "25 min" "Luftbild, Texturen, Strassennetz, Karten, Netze, Umland. 'maps' muss vor 'mesh' stehen, braucht 3 GB" "python3 tools/bake_ground.py ortho tex net fields maps mesh umland"
schritt boden_godot     boden       baked  "3 min"  "Boden-Netze und Texturen als Godot-Dateien, Kollision"                                        "$G res://dev/bake_ground.gd -- --stage=ortho,tex,mesh,umland"
schritt boden_steine    boden       baked  "1 min"  "Randsteine ueber den Gehweg heben (sonst stechen Platten durch und flimmern)"                    "$G res://dev/bord_heben.gd"
# ---- 3 Wahrzeichen: vor Gebaeuden und Natur, weil ersetzt.json und freiflaechen.json gebraucht werden
schritt wz_bilder       wahrzeichen modell "1 min"  "Plakate und Regalware fuer Moped-Laden und Edeka"                                             "python3 blender/wz_shop_bilder.py"
schritt wz_boden        wahrzeichen modell "20 s"   "Bodenhoehen am Edeka und am Laden messen (nur nach neuem Boden noetig)"                       "$G res://dev/shop_boden.gd"
schritt wz_alle         wahrzeichen modell "12 min" "McDonald's, Tankstellen, Altstadt, Feuerwehr, Haendler, Platz, Ladenschilder, JVA, Lidl, dm"   "python3 blender/wahrzeichen.py speisen tex pack schilder mcd tank altstadt feuerwehr haendler platz einkauf"
schritt wz_edeka        wahrzeichen modell "1 min"  "Edeka mit Parkplatz, Polizeiposten, Rathaus-Stele"                                            "python3 blender/wz_edeka.py"
schritt wz_shop         wahrzeichen modell "3 min"  "Moped-Laden und die Tuecher ueber den Podesten"                                               "python3 blender/wz_shop.py && python3 blender/wz_shop_huelle.py"
schritt wz_spaet        wahrzeichen modell "3 min"  "SPAETSCHICHT: Schuppen, Aufzug, Raum, Kleinteile, Klaenge"                                    "python3 blender/wz_spaetschicht.py"
schritt wz_ersetzt      wahrzeichen modell "10 s"   "ersetzt.json (Haeuser, die ein Modell ersetzt) und freiflaechen.json. Nach JEDER Aenderung an landmarks.gd TABELLE" "python3 blender/wahrzeichen.py ersetzt"
# ---- 4 Gebaeude: braucht ersetzt.json
schritt haus_tex        gebaeude    baked  "4 min"  "Putz, Ziegel, Holz, Blech"                                                                    "python3 tools/bake_buildings_tex.py"
schritt haus_teile      gebaeude    baked  "2 min"  "Fenster, Tueren, Tore, Balkone, Dachkanten"                                                   "python3 blender/fenster.py teile"
schritt haus_raeume     gebaeude    baked  "5 min"  "Zimmer hinter den Fenstern (Cycles)"                                                          "python3 blender/fenster.py raeume"
schritt haus_netze      gebaeude    baked  "4 min"  "3749 Haeuser aus den amtlichen Grundrissen. Eingang von Hand: EINGANG in der Datei"           "python3 tools/bake_buildings.py --prozesse 2"
schritt haus_godot      gebaeude    baked  "10 s"   "Haeuser als Godot-Dateien"                                                                    "$G res://dev/bake_buildings.gd"
# ---- 5 Natur: braucht Boden (net.pkl) und freiflaechen.json
schritt natur_modelle   natur       modell "40 min" "Baeume, Buesche, Hecken: Vorlagen laden, Zweige, Netze, Fernbilder (Cycles)"                  "(cd blender && python3 baeume.py laden && python3 baeume.py zweige && python3 baeume.py baeume && python3 baeume.py fern) && python3 tools/bake_nature.py texturen && python3 tools/bake_nature.py modelle"
schritt natur_karte     natur       baked  "2 min"  "Gras- und Feldkarten, Feldhauben"                                                             "python3 tools/bake_nature.py karte"
schritt natur_baeume    natur       baked  "30 s"   "Standorte: 63 000 Baeume, Hecken, Waldrand, Farn, Staemme fuer die Kollision"                 "python3 tools/bake_nature.py baeume"
# ---- 6 Kleinkram: braucht Boden, Gebaeude (bld_raw), Natur und freiflaechen.json
schritt props_modelle   kleinkram   modell "15 min" "Texturen, Schilder und Strassennamen, 77 Kleinmodelle"                                        "python3 tools/bake_props_tex.py && python3 tools/bake_props_signs.py && python3 blender/kleinkram.py"
schritt props           kleinkram   baked  "35 s"   "Laternen, Schilder, belegte Zaeune und Mauern (daten/ausstattung.json) an ihren Platz stellen"                            "python3 tools/bake_props.py"
# ---- 7 Leben: braucht props.json (Ampeln)
schritt leben_modelle   leben       modell "15 min" "Autos, 12 Passanten, Tiere, Streifenwagen und Ausruestung (Autos vor Streifenwagen)"          "python3 blender/autos.py && python3 blender/passanten.py && python3 blender/tiere.py && python3 blender/polizei_teile.py && python3 blender/polizei_auto.py"
schritt leben           leben       baked  "40 s"   "Fahrspuren, Kreuzungen, Gehwege, parkende Autos"                                              "python3 tools/bake_life.py"
schritt leben_edeka     leben       baked  "10 s"   "Parkende Autos am Edeka in die neuen Buchten stellen. IMMER nach 'leben'"                      "python3 blender/wz_edeka_park.py autos"
# ---- 8 Figuren
schritt figuren         figuren     modell "20 min" "Der Fahrer (Rohdaten laden, Stoff, bauen)"                                                   "python3 blender/figuren.py laden stoff bau"
schritt figuren_mehr    figuren     modell "35 min" "Verkaeufer, Crew der Werkstatt, Beamter (brauchen die Rohdaten von 'figuren')"                "python3 blender/shop_figur.py stoff bau && python3 blender/figuren_crew.py stoff bau && python3 blender/polizei_figur.py"
schritt gaeste          figuren     modell "6 min"  "Gaeste im McDonald's (dieselben Leute wie die Passanten, mit Fingern und Gesicht)"          "python3 blender/gaeste.py"
# ---- 9 Mopeds: erst Texturen, dann S51 (Grundlage der anderen), dann Anbauteile
schritt moped_tex       mopeds      modell "3 min"  "Texturen, Schriftzuege, Schilder und Muster"                                                  "python3 blender/moped_tex.py && python3 blender/moped_teile_tex.py"
schritt mopeds          mopeds      modell "10 min" "Alle Mopeds: jede Datei blender/moped_{s51,s50,s51e,schwalbe,star,habicht,sr50}.py, die es gibt" 'for m in s51 s50 s51e schwalbe star habicht sr50; do [ -f blender/moped_$m.py ] || continue; echo "-- $m"; python3 blender/moped_$m.py || exit 1; done'
schritt moped_teile     mopeds      modell "10 s"   "teile.glb: Anbauteile fuer alle Mopeds"                                                       "python3 blender/moped_teile.py"
schritt rocks          mopeds      modell "5 min"  "Opel Rocks (Anzeige, Palette, Modell)"                                                        "python3 blender/auto_rocks_tex.py && python3 blender/auto_rocks.py --rays=64"
# ---- 10 Klang
schritt klang_motor     klang       modell "20 min" "Motorklang je Auspuff und Drehzahl"                                                           "python3 tools/synth_audio.py motor zusatz"
schritt klang_sfx       klang       modell "1 min"  "Geraeusche"                                                                                   "python3 tools/synth_audio.py sfx"
schritt klang_musik     klang       modell "10 min" "Musik: echte Stuecke laden, schneiden, angleichen (braucht Internet)"                         'python3 tools/klang_musik.py "$(mktemp -d)"'
schritt klang_ui        klang       modell "10 s"   "Menue-Geraeusche aus echten Aufnahmen"                                                        "python3 tools/klang_ui.py"
# ---- 11 Zum Schluss
schritt import          schluss     baked  "5 min"  "Neue Dateien in Godot importieren"                                                            "tools/import.sh"
schritt klang_pruefen   schluss     modell "1 min"  "Klaenge nach dem Import pruefen"                                                              "python3 tools/synth_audio.py pruefen"

zeige=0; ab=; alles=0; wahl=()
for a in "$@"; do case "$a" in
  --zeige|--trocken|-n) zeige=1;; --ab=*) ab="${a#--ab=}";; alles) alles=1;;
  --liste) g=; for i in "${!N[@]}"; do [ "${GR[$i]}" != "$g" ] && { g="${GR[$i]}"; echo; echo "$g"; }; printf '  %-15s %-7s %-7s %s\n' "${N[$i]}" "${ART[$i]}" "${D[$i]}" "${T[$i]}"; done; exit 0;;
  -h|--hilfe|--help) awk 'NR>1{if(!/^#/)exit;sub(/^# ?/,"");print}' "$0"; exit 0;;
  -*) echo "Unbekannte Option: $a (siehe --hilfe)"; exit 2;;
  *) wahl+=("$a");; esac; done
kennt(){ local w="$1" i; for i in "${!N[@]}"; do [ "${N[$i]}" = "$w" ] || [ "${GR[$i]}" = "$w" ] && return 0; done; return 1; }
for w in ${wahl[@]+"${wahl[@]}"} ${ab:+"$ab"}; do kennt "$w" || { echo "Diesen Schritt gibt es nicht: $w (siehe --liste)"; exit 2; }; done
dabei=(); offen=$([ -z "$ab" ] && echo 1 || echo 0)
for i in "${!N[@]}"; do
  [ -n "$ab" ] && { [ "${N[$i]}" = "$ab" ] || [ "${GR[$i]}" = "$ab" ]; } && offen=1
  [ "$offen" = 1 ] || continue
  if [ ${#wahl[@]} -gt 0 ]; then ja=0; for w in "${wahl[@]}"; do { [ "${N[$i]}" = "$w" ] || { [ "${GR[$i]}" = "$w" ] && { [ $alles = 1 ] || [ "${ART[$i]}" = baked ] || [[ " figuren mopeds klang wahrzeichen " == *" $w "* ]]; }; }; } && ja=1; done
  else ja=$([ $alles = 1 ] || [ "${ART[$i]}" = baked ] || [ "${N[$i]}" = "$ab" ] && echo 1 || echo 0); fi
  [ "$ja" = 1 ] && dabei+=("$i")
done
[ ${#dabei[@]} = 0 ] && { echo "Nichts zu tun."; exit 0; }

# Rohdaten: ohne sie geht nur ein Teil
fehlt=(); for f in out/dgm.npy out/dom.npy out/chm.npy out/exg.npy out/bm.npy osm/osm.json old/public/data/trees.bin.gz old/public/data/bushes.bin.gz dop/t_0_0.jpg; do [ -e "$ZT_RAW/$f" ] || fehlt+=("$f"); done
[ ${#fehlt[@]} -gt 0 ] && echo "ACHTUNG: In ZT_RAW=$ZT_RAW fehlen: ${fehlt[*]} - Boden, Gebaeude und Natur brauchen sie."
if [ $zeige = 1 ]; then n=0; for i in "${dabei[@]}"; do n=$((n+1)); printf '%2d) %-15s %-7s %s\n    $ %s\n' $n "${N[$i]}" "${D[$i]}" "${T[$i]}" "${C[$i]}"; done; echo; echo "Trockenlauf: ${#dabei[@]} Schritte, nichts wurde ausgefuehrt."; exit 0; fi

mkdir -p "$LOG"; exec 7>/tmp/zt_bake_all.lock; flock -n 7 || { echo "Es laeuft schon ein bake_all.sh."; exit 1; }
n=0; for i in "${dabei[@]}"; do
  n=$((n+1)); t0=$SECONDS; printf '[%d/%d] %-15s %s\n' $n ${#dabei[@]} "${N[$i]}" "${T[$i]}"
  if nice -n 10 bash -o pipefail -c "${C[$i]}" >"$LOG/${N[$i]}.log" 2>&1 7>&-; then echo "        fertig in $((SECONDS-t0)) s"
  else echo "        FEHLER nach $((SECONDS-t0)) s. Ende des Protokolls $LOG/${N[$i]}.log:"; tail -12 "$LOG/${N[$i]}.log" | sed 's/^/        /'; echo "Weiter nach der Korrektur mit: tools/bake_all.sh --ab=${N[$i]}"; exit 1; fi
done; echo "Alles gebacken."
