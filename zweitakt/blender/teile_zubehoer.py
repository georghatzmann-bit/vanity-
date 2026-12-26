#!/usr/bin/env python3
"""Baut das Zubehoer nach echten Vorbildern (Vorlagenliste: zubehoer_echt.json).
  python3 teile_zubehoer.py --gruppe=jet [--nur=jt_aus_r,jt_aus_tt] [--bild=rechts,topf --out=/pfad_] [--pruef] [--schreiben]
  --bild       Schnellbild am Moped (Ansichten unten), ohne --schreiben wird nichts am Spiel geaendert
  --pruef      Dreiecke, falsch herum liegende Flaechen, Naehe zum Moped
  --schreiben  game/assets/models/mopeds/zub/<id>.glb und game/data/zubehoer_modelle.json"""
import sys,os,time,json
import teile_zub_lib as Z
A=dict(a[2:].split('=',1) if '=' in a else (a[2:],'1') for a in sys.argv[1:])
for g in ('jet','jn','jr','nin','sim')+tuple(g for g in A.get('mehr','').split(',') if g):__import__('teile_zub_'+g)
import numpy as np
S=dict(jet=dict(rechts=((3.6,.0,.62),(0,.0,.58),70),links=((-3.6,0,.62),(0,0,.58),70),hinten=((1.6,-2.3,.7),(0,-.25,.5),62),hintenl=((-1.6,-2.3,.8),(0,-.25,.55),62),abgas=((1.25,-1.05,.42),(.10,-.50,.32),52),topf=((.95,-1.25,.55),(.14,-.62,.36),62),abgasv=((1.2,.35,.32),(.12,-.45,.28),60),
    vorn=((1.7,2.4,.95),(0,.15,.55),62),vornl=((-1.7,2.4,.95),(0,.15,.55),62),front=((.25,3.0,1.0),(0,.3,.7),70),cockpit=((-.02,-.62,1.62),(0,.22,1.03),50),rad=((1.05,1.15,.42),(0,.657,.25),62),radl=((-1.05,1.15,.42),(0,.657,.25),62),radh=((-1.05,-1.25,.42),(0,-.657,.25),62),radhr=((1.05,-1.25,.42),(0,-.657,.25),62),heck=((.75,-1.75,1.0),(0,-.75,.72),62),heckn=((0,-1.9,.95),(0,-.75,.70),62),sitz=((1.35,-1.15,1.5),(0,-.25,.78),58),lenker=((.75,.95,1.35),(0,.2,1.05),52),lenkerf=((-.55,-.45,1.45),(-.05,.2,1.05),50),daempfer=((-.75,-.55,.75),(0,-.08,.48),50)),
  ninja=dict(rechts=((3.7,0,.66),(0,0,.58),68),links=((-3.7,0,.66),(0,0,.58),68),hinten=((1.7,-2.4,.85),(0,-.25,.55),62),hintenl=((-1.7,-2.4,.85),(0,-.25,.55),62),abgas=((1.35,-1.0,.62),(.16,-.45,.45),52),topf=((1.0,-1.35,.75),(.18,-.6,.52),62),abgasv=((1.3,.45,.42),(.10,-.3,.40),56),vorn=((1.7,2.5,1.0),(0,.15,.58),62),vornl=((-1.7,2.5,1.),(0,.15,.58),62),front=((.25,3.1,1.0),(0,.3,.7),70),
    cockpit=((-.02,-.45,1.5),(0,.42,.93),50),rad=((1.1,1.25,.48),(0,.667,.29),62),radl=((-1.1,1.25,.48),(0,.667,.29),62),radh=((-1.1,-1.35,.48),(0,-.667,.29),62),radhr=((1.1,-1.35,.48),(0,-.667,.29),62),heck=((.75,-1.75,1.05),(0,-.7,.8),62),heckn=((0,-1.9,.95),(0,-.7,.75),62),sitz=((1.35,-1.25,1.5),(0,-.45,.85),58),lenker=((.75,1.1,1.25),(0,.35,.92),52),lenkerf=((-.55,-.3,1.35),(-.1,.35,.9),50),tank=((.9,-.55,1.45),(0,0,.86),50)))
_SIM=dict(rechts=((3.7,0,.70),(0,0,.58),68),links=((-3.7,0,.70),(0,0,.58),68),vorn=((1.7,2.4,.95),(0,.15,.55),62),vornl=((-1.7,2.4,.95),(0,.15,.55),62),hinten=((1.5,-2.2,1.1),(0,-.35,.6),60),hintenl=((-1.5,-2.2,1.1),(0,-.35,.6),60),heck=((.75,-1.95,.95),(0,-.85,.55),66),cockpit=((-.02,-.62,1.62),(0,.22,1.0),50),lampe=((.7,1.25,1.1),(0,.36,.88),62),sitz=((1.0,-1.1,1.45),(0,-.42,.75),56),rad=((1.3,1.35,.55),(0,.60,.32),58),radl=((-1.3,1.35,.55),(0,.60,.32),58),radh=((1.3,-1.45,.55),(0,-.60,.32),58),motor=((-1.35,.55,.55),(0,.02,.42),60),motorr=((1.35,.55,.55),(0,.02,.42),60),bug=((.8,1.5,.55),(0,.15,.52),60),tank=((.55,-.25,1.35),(0,.12,.85),56))
S.update({m:_SIM for m in('s51','s50','s51e','schwalbe','star','habicht','sr50')})
S.update({m:dict(_SIM,cockpit=((-.02,-.55,1.75),(0,.26,1.08),50),lampe=((.7,1.35,1.25),(0,.40,.98),60),heck=((.75,-2.0,1.15),(0,-.80,.80),64),sitz=((1.0,-1.1,1.55),(0,-.28,.86),56)) for m in('eride','beta')})
def sicht(b,l):return {k:S.get(b,S['jet'])[k] for k in l.split(',')}
def tafel(neu):
    import fcntl;sp=open('/tmp/zub_tafel.lock','w');fcntl.flock(sp,fcntl.LOCK_EX)
    p=os.path.join(Z.HIER,'../game/data/zubehoer_modelle.json');d=json.load(open(p)) if os.path.exists(p) else {};d.update(neu)
    with open(p+'.neu','w') as f:f.write('{\n'+',\n'.join('%s: %s'%(json.dumps(k),json.dumps(d[k],ensure_ascii=False)) for k in sorted(d))+'\n}\n')
    os.replace(p+'.neu',p)
def fingerabdruck(x):
    """gleiche Form an der gleichen Stelle (S51/S50, Star/Habicht) braucht nur eine Datei"""
    import hashlib;h=hashlib.md5()
    for n in x.N:
        h.update(repr((n.name,n.parent,np.round(x.M[n.parent].o).tolist() if n.parent in x.M else 0)).encode())
        for d in n.surf:h.update(d['mat'].encode()+np.round(d['V']*2).astype(np.int32).tobytes())
    return h.hexdigest()
def eintrag(t,wie={}):
    k=t['k'];e=dict(slot=t['slot'],bikes=t['mopeds'],netz=t['id'])
    if len(t['mopeds'])>1 and not k.get('gleich'):e['bikes']={b:t['id'] if i==0 else t['id']+'_'+b for i,b in enumerate(t['mopeds'])};e['bikes'].update(wie)
    for x in('farbe','aus','mit'):
        if k.get(x):e[x]=k[x]
    r={t['id']:e}
    for i,f in k.get('farben',{}).items():r[i]={**e,'farbe':f}
    return r
if __name__=='__main__':
    if A.get('schreiben'):tafel(Z.EINTRAG)
    nur=A.get('nur','').split(',') if A.get('nur') else list(Z.TEILE)
    for i in nur:
        t=Z.TEILE[i];schon={};wie={}
        if t['mopeds'][0] not in A.get('gruppe','jet').split(',') and not A.get('nur'):continue
        for n,b in enumerate(t['mopeds'] if A.get('schreiben') and not t['k'].get('gleich') else [A.get('bike') or t['mopeds'][0]]):
            z=time.time();x=Z.bauen(i,b);txt='%s@%s %d Dreiecke'%(i,b,x.tris)
            if 'pruef' in A:
                d,p=Z.naehe(x);txt+=' | verkehrt: %s'%[(round(q[0],2),q[1],q[2] if len(q)>2 else '') for q in Z.loecher(x)][:4]
            if A.get('bild'):Z.bild(x,A.get('out','/tmp/zub_')+i+('' if b==t['mopeds'][0] else '_'+b)+'_',sicht(b,A['bild']),int(A.get('w',900)),int(A.get('h',640)),int(A.get('ss',2)),rays=int(A.get('ao',10)),allein='allein' in A,farbe=(lambda c:tuple((int(c[j:j+2],16)/255)**2.2 for j in(1,3,5)))(t['k']['farbe'] if isinstance(t['k'].get('farbe'),str) else t['k']['farbe'][0]) if t['k'].get('farbe') else None)
            if A.get('schreiben') and fingerabdruck(x) in schon:wie[b]=schon[fingerabdruck(x)];print(txt,'= wie',wie[b],flush=True);continue
            if A.get('schreiben'):
                schon[fingerabdruck(x)]=i if b==t['mopeds'][0] else i+'_'+b;Z.verschatten(x,int(A.get('rays',48)));g=Z.schreiben(x,i if b==t['mopeds'][0] else i+'_'+b);txt+=' | %d KB'%(g//1024)
            print(txt,'%.0fs'%(time.time()-z),flush=True)
        if A.get('schreiben'):tafel(eintrag(t,wie))
