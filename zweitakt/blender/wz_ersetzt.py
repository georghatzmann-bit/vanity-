"""Liest die Ortstabelle aus game/scripts/world/landmarks.gd (TABELLE, jede Zeile ist gueltiges JSON) und schreibt
  wahrzeichen/ersetzt.json       {modell: [LoD2-Nummern, die das Gebaeude-Modul weglaesst]}
  wahrzeichen/freiflaechen.json  {modell: [Polygone, Welt x,z]} - dort stellen Natur und Kleinkram nichts hin (tools/freiflaechen.py)
Modelle, die (noch) nicht in der Tabelle stehen, behalten ihre Freiflaeche, damit beim Backen schon Platz ist."""
import json,glob,os
from wz_lib import OUT,R
def tabelle():
    L=[json.loads(z.strip().rstrip(',')) for z in open(R+'/game/scripts/world/landmarks.gd',encoding='utf-8') if z.startswith('\t{"modell"')];assert L,'TABELLE in landmarks.gd nicht gefunden';return L
def main():
    T=tabelle();da={os.path.basename(f)[:-10]:json.load(open(f)) for f in sorted(glob.glob(OUT+'/*.daten.txt'))}
    for f,d in(('ersetzt.json',{q['modell']:q['ersetzt'] for q in T if q['ersetzt']}),('freiflaechen.json',{n:q['frei'] for n,q in da.items() if 'frei' in q})):
        with open(OUT+'/'+f+'.neu','w') as h:json.dump(d,h)
        os.replace(OUT+'/'+f+'.neu',OUT+'/'+f)      # nie in die geteilte Datei schreiben (Hardlinks)
    N={q['modell'] for q in T};print('Tabelle:',len(T),'Modelle | fehlen auf der Platte:',sorted(N-set(da)) or '-','| nicht in der Tabelle:',sorted(set(da)-N) or '-')
    for q in T:
        s=set(da.get(q['modell'],{}).get('spots',{}))|set(q.get('spots',{}))
        for z in q['zonen']:assert z in s or q['modell'] not in da,f'Zone {z} ohne Spot in {q["modell"]}'
if __name__=='__main__':main()
