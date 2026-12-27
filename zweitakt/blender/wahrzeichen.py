"""WAHRZEICHEN - Einstieg. python3 wahrzeichen.py [schritt ...]   ohne Angabe: alles in richtiger Reihenfolge.
Neuer Ort: eine Zeile in TABELLE (game/scripts/world/landmarks.gd, Anleitung im Kopf) + eigenes blender/wz_<name>.py, danach Schritt "ersetzt".
Schritte: speisen (Cycles, ~1 min, nur falls Bilder fehlen) | tex | pack | schilder | mcd | tank | altstadt | feuerwehr | haendler | platz | einkauf (Lidl, dm, Werbetafeln) | hornung (Turm mit Glasgeschoss) | ersetzt
Danach tools/import.sh. Quelle der Masse: META/MAP (LoD2, OSM), siehe wz_lib.py."""
import sys,os,subprocess,time
H=os.path.dirname(os.path.abspath(__file__))
S=[('speisen','wz_speisen.py'),('tex','wz_tex.py'),('pack','wz_pack.py'),('schilder','wz_schilder.py'),('mcd','wz_mcd.py'),('tank','wz_tank.py'),('altstadt','wz_altstadt.py'),('feuerwehr','wz_feuer.py'),('haendler','wz_haendler.py'),('platz','wz_platz.py'),('einkauf','wz_einkauf.py'),('hornung','wz_hornung.py'),('ersetzt','wz_ersetzt.py')]
def main(w):
    from wz_lib import RAW
    for n,f in S:
        if w and n not in w:continue
        if not w and n=='speisen' and all(os.path.exists(f'{RAW}/wz_raw/speise_{k}.png') for k in('burger1','burger2','pommes','cola','kaffee','eis')):print('speisen: vorhanden');continue
        t=time.time();subprocess.run([sys.executable,os.path.join(H,f)],check=True,cwd=H);print(f'== {n} {time.time()-t:.0f} s',flush=True)
if __name__=='__main__':main(sys.argv[1:])
