#!/usr/bin/env python3
"""Berichtigt game/data/map.json nach daten/boden.json ("strassen"): Knoten verschieben, Breiten setzen, einen Strassenzug in Stuecke mit eigener Breite teilen.
Nummern der Strassen und Knoten bleiben gleich, Neues kommt hinten dran. Mehrfach aufrufen schadet nicht. roads.py ruft es am Ende selbst auf.
   python3 tools/strassen_korrektur.py        danach: python3 tools/bake_linie.py und bake_life.py (Fahrspuren)"""
import json,os
W=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
def anwenden(m,b):
    N=m['nodes'];R=m['roads'];nah=lambda i,p:abs(N[i][0]-p[0])<.06 and abs(N[i][1]-p[1])<.06;such=lambda p:next((i for i in range(len(N)) if nah(i,p)),None);n=0
    wo=lambda na,a,z:next((r for r in R if r.get('n')==na and (nah(r['p'][0],a) and nah(r['p'][-1],z) or nah(r['p'][0],z) and nah(r['p'][-1],a))),None)
    offen=[(w,wo(w['n'],w['von'],w['bis'])) for w in b['wege']];br=[(wo(na,a,z),w) for na,a,z,w in b['breite']]
    for r,w in br:
        if r and r['w']!=w:r['w']=w;n+=1
    for x,z,nx,nz in b['knoten']:
        i=such((x,z))
        if i is not None and such((nx,nz)) is None:N[i]=[nx,nz];n+=1
    def knoten(p):
        i=such(p)
        if i is None:N.append(list(p));i=len(N)-1
        return i
    for w,r in offen:
        if not r:continue
        alt=dict(r)
        for k,s in enumerate(w['neu']):
            q=dict(alt,w=s['w'],p=[knoten(p) for p in s['p']])
            if 'sp' in s:q['sp']=s['sp']
            if k:R.append(q)
            else:r.clear();r.update(q)
        n+=1
    return n
if __name__=='__main__':
    f=W+'/game/data/map.json';m=json.load(open(f));n=anwenden(m,json.load(open(W+'/daten/boden.json'))['strassen'])
    if n:open(f+'.neu','w').write(json.dumps(m,ensure_ascii=False,separators=(',',':')));os.replace(f+'.neu',f)
    print('map.json:',n,'Aenderungen',len(m['roads']),'Strassen',len(m['nodes']),'Knoten')
