"""Liste der LoD2-Gebaeude, die durch eigene Modelle ersetzt werden -> wahrzeichen/ersetzt.json (fuer das Gebaeude-Modul)"""
import json,glob,os
from wz_lib import OUT
ERSETZT=dict(mcdonalds=[3613],tankstelle=[3616,3592,3617],tankpool=[3679],schlegler=[994],graevenitz=[281],kirche=[225],zehntscheune=[287,288,289],backhaus1=[204],backhaus2=[824],tuermle=[146],feuerwehr=[1281])
def main():
    # Grundstuecke der eigenen Modelle: hier sollen Natur und Kleinkram nichts hinstellen (Welt x,z)
    F={os.path.basename(f)[:-10]:q['frei'] for f in sorted(glob.glob(OUT+'/*.daten.txt')) for q in [json.load(open(f))] if 'frei' in q};json.dump(F,open(OUT+'/freiflaechen.json','w'))
    json.dump(sorted(sum(ERSETZT.values(),[])),open(OUT+'/ersetzt.json','w'))
if __name__=='__main__':main()
