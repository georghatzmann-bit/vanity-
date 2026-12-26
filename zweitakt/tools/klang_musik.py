#!/usr/bin/env python3
"""Musik des Spiels: Stuecke von echten Musikern, CC BY, alle vor 2016 veroeffentlicht. Laedt die Originale, schneidet stille Raender ab, kuerzt die langen Stuecke (ausgeblendet) und gleicht die Lautheit an
Sollwert -14,1 LUFS nach ITU-R BS.1770 (genau wie die Musik in 0.2.1), hoechste Spitze unter -1 dBTP. Titel und Sender stehen in game/scripts/audio/music.gd, die Namensnennung in docs/QUELLEN.md
  python3 tools/klang_musik.py ORDNER_FUER_ORIGINALE [ZIELORDNER] [nur=beats]"""
import os, re, subprocess, sys
Z = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SOLL = -14.1; GUETE = "1.7"
FMA = "https://files.freemusicarchive.org/storage-freemusicarchive-org/music/"; AN = "https://audionautix.com/Music/"
BFF = FMA + "WFMU/Broke_For_Free/Directionless_EP/Broke_For_Free_-_"; AIR = FMA + "no_curator/Airglow/Memory_Bank/Airglow_-_"; JS = FMA + "ccCommunity/Jason_Shaw/Audionautix_Acoustic/Jason_Shaw_-_"
#        Datei        Original                      von (s)  bis (s)  ausblenden (s)
STUECKE = dict(
    gitarre_1=(AN + "GreenDaze.mp3", .30, 89.5, .1), gitarre_2=(AN + "Periscope.mp3", .20, 125.4, .3), gitarre_3=(AN + "WhatsItToYaPunk.mp3", .05, 121.5, .3),
    beats_1=(BFF + "01_-_Night_Owl.mp3", 0, 192.8, .5), beats_2=(BFF + "03_-_Day_Bird.mp3", 0, 223.2, .3),
    elektro_1=(AIR + "04_-_Blueshift.mp3", 15.9, 236.0, 8.0), elektro_2=(AIR + "01_-_Memory_Bank.mp3", 15.9, 232.0, 8.0),
    werkstatt_1=(JS + "FUNKY_JUNKY.mp3", .38, 138.4, .2), werkstatt_2=(JS + "ACOUSTIC_BLUES.mp3", 0, 152.5, .3),
    menue_1=(JS + "RUNNING_WATERS.mp3", 0, 166.2, .3), menue_2=(JS + "AUTUMN_SUNSET.mp3", 0, 96.3, .3),
    jagd_1=(AN + "FightScene.mp3", 8.0, 138.4, 1.5), jagd_2=(AN + "LineOfFire.mp3", .15, 68.3, .3))
def messen(f, *vor):
    t = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", *vor, "-i", f, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr.rsplit("Summary", 1)[1]
    return float(re.search(r"I:\s+(-?[\d.]+)", t)[1]), float(re.search(r"Peak:\s+(-?[\d.]+)", t)[1])
if __name__ == "__main__":
    roh = sys.argv[1]; ziel = ([a for a in sys.argv[2:] if "=" not in a] or [Z + "/game/assets/audio/musik"])[0]; nur = ([a[4:] for a in sys.argv if a.startswith("nur=")] or [""])[0]
    os.makedirs(roh, exist_ok=True); os.makedirs(ziel, exist_ok=True)
    for n, (u, ab, bis, aus) in STUECKE.items():
        if nur not in n: continue
        f = "%s/%s" % (roh, u.rsplit("/", 1)[1]); p = "%s/%s.ogg" % (ziel, n)
        if not os.path.exists(f): subprocess.run(["curl", "-sSfL", "-m", "180", "-o", f, u], check=True)
        wahl = ["-ss", str(ab), "-to", str(bis)]; laut, spitze = messen(f, *wahl); g = SOLL - laut; grenze = .79
        for _ in range(4):
            kette = "volume=%.2fdB,alimiter=limit=%.3f:level=disabled:attack=3:release=60,afade=t=in:d=0.03,afade=t=out:st=%.2f:d=%.2f" % (g, grenze, bis - ab - aus, aus)
            subprocess.run(["ffmpeg", "-v", "error", "-y", *wahl, "-i", f, "-af", kette, "-ar", "44100", "-ac", "2", "-map_metadata", "-1", "-vn", "-c:a", "libvorbis", "-q:a", GUETE, "-f", "ogg", p + ".neu"], check=True)
            l2, s2 = messen(p + ".neu")
            if abs(l2 - SOLL) < .25 and s2 <= -1.0: break
            g += SOLL - l2; grenze *= 10 ** (min(0, -1.2 - s2) / 20)                      # das Packen als ogg hebt einzelne Spitzen wieder an
        os.replace(p + ".neu", p); print("%-12s %6.1f s  Original %.1f LUFS, Spitze %.1f -> %.1f LUFS, Spitze %.1f dBTP  %.2f MB" % (n, bis - ab, laut, spitze, l2, s2, os.path.getsize(p) / 1e6), flush=True)
