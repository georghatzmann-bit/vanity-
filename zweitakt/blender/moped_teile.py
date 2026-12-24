#!/usr/bin/env python3
"""Teile-Bausatz fuer alle Mopeds: Anbauteile, Kennzeichen, Deko, Spass-Extras -> game/assets/models/mopeds/teile.glb
  python3 blender/moped_teile.py            Rechnerkosten ca. 1 Minute
Knoten <slot>__<variante>, Ursprung = Befestigungspunkt (anb_-Marker), -Z = vorwaerts, +Y = oben (Griffe: +X = aussen; Tacho: +Y = Blick auf das
Zifferblatt, -Z = oben auf dem Zifferblatt). Unterknoten <slot>__<variante>__<teil> bewegt game/scripts/bike/bike_anbau.gd.
Aufbau: moped_teile_lib (Bleche, Schalen) · _heck · _front · _extra · Bilder: moped_teile_tex.py"""
import sys,os,time
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import moped_teile_heck as H,moped_teile_front as F,moped_teile_extra as E
from moped_teile_lib import *
import moped_s51 as S51
ZIEL=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/mopeds/teile.glb')
MATS={k:tuple(v)+(None,) for k,v in S51.MATS.items()}
MATS.update({'plexi':((.05,.05,.06,.5),0,.05,None),'carbon':((.02,.02,.022,1),0,.3,None),'druck':((.8,.2,.05,1),0,.4,None),'lauf':((.9,.4,.05,1),0,.2,None),'fell':((.45,.2,.06,1),0,.9,None),'pluesch':((.9,.88,.84,1),0,.9,None),'stoff':((.8,.2,.05,1),0,.8,None),'display':((.01,.02,.03,1),0,.1,None),'netz':((.03,.03,.03,1),0,.6,None),'zifferblatt':((.9,.9,.88,1),0,.4,None),'blitz':((1,.2,.05,1),0,.2,None),'flamme':((1,.5,.1,.5),0,.5,None),'rute':((.8,.8,.82,1),.9,.1,None)})
DURCH=('glas','plexi','netz','flamme','fell','pluesch','stoff')            # verschatten nichts
RUTE={'chrom':0.,'stahl':0.,'messing':.25,'dekorw':.5,'sitz':.75,'schwarz':.75,'rot':1.}
def rute(p):   # biegsame Teile: ein Material, Farbe in Maske B
    q=P()
    for g,m,b in p.it:q.add(g,'rute',RUTE[m])
    return q
def bauen():
    N=[]
    def n(name,p=None,par=None,o=(0,0,0),R=None,ao=True,gruppe=None):
        x=Node(name,par,o,R);x.ao=ao;x.gruppe=gruppe or par or name
        if p is not None:x.add(p if R is None and not np.any(np.asarray(o)) else p.xf(None,o) if R is None else p)
        x.build();N.append(x);return x
    # ---- Kennzeichen: Halter + Lage der Schilder
    n('schild__klein',H.kennzeichen_blech_klein());n('schild__gross',H.kennzeichen_blech_gross())
    for v,f,dz in(('stock',H.halter_stock,18.),('kurz',H.halter_kurz,-35.),('seitlich',H.halter_seitlich,-35.),('heck',H.halter_heck,35.)):
        p,C,nn=f();R=aim(nn,(0,0,1))@HINT.T;k='kennzeichen__'+v;n(k,p);n(k+'__schild',None,k,C,R);n(k+'__schild_gross',None,k,C+R@V3([0,0,dz])+V3(nn)*(3.6 if v=='stock' else 0.),R)   # stock: grosses Schild sitzt vor der Rinne, nicht darin
    n('ruecklicht__eckig',H.licht_eckig());n('ruecklicht__led',H.licht_led())
    for v,f in(('mini',H.blinker_mini),('lauflicht',H.blinker_lauf)):p=f();n(f'blinker__{v}__l',p);n(f'blinker__{v}__r',p.mir())
    n('gepaeck__sissybar',H.sissybar());n('gepaeck__koffer',H.koffer());n('gepaeck__koffer__oben',None,'gepaeck__koffer',(0,-190,322));n('gepaeck__lieferbox',H.lieferbox());n('gepaeck__lieferbox__oben',None,'gepaeck__lieferbox',(0,-238,444))
    n('spoiler__klein',H.spoiler_klein());n('spoiler__riesig',H.spoiler_riesig())
    n('verkleidung__windschild',F.windschild());n('verkleidung__cockpit',F.cockpit());n('verkleidung__voll',F.voll());n('verkleidung__bugspoiler',F.bugspoiler())
    n('griffe__sport',F.griff_sport().xf(AX));n('griffe__chrom',F.griff_chrom().xf(AX))
    for v,f in(('alu',F.raste_alu),('renn',F.raste_renn)):p=f();n(f'fussrasten__{v}__l',p);n(f'fussrasten__{v}__r',p.mir())
    n('buegel__chrom',F.buegel('chrom'));n('buegel__schwarz',F.buegel('schwarz'))
    n('tacho__digital',F.tacho_digital());n('tacho__drehzahl',F.tacho_dzm());n('tacho__drehzahl__nadel',F.dzm_nadel(),'tacho__drehzahl')
    # ---- Deko
    f,r=E.antenne();n('deko__antenne',f);n('deko__antenne__rute',rute(r),'deko__antenne')
    f,r,s=E.fahne();n('deko__fahne',f);n('deko__fahne__rute',rute(r),'deko__fahne');n('deko__fahne__stoff',s,'deko__fahne',ao=False)
    r,h,fe,K=E.fuchs();n('deko__fuchsschwanz',E._fuss());n('deko__fuchsschwanz__rute',rute(r),'deko__fuchsschwanz');q=rute(h)
    for g,m,b in fe:q.add(g,m,b*.9)
    q.add(K,'fell',1.);n('deko__fuchsschwanz__schweif',q,'deko__fuchsschwanz',ao=False)
    p,hu=E.wuerfel();n('deko__wuerfel')
    for g,m,b in hu:p.add(g,m,b*.9)      # > .95 waere eine Straehnenkarte
    n('deko__wuerfel__a',p,'deko__wuerfel',ao=False)
    # ---- Extras
    p,r=E.turbo();n('extra__turbo',p);x=n('extra__turbo__rad',None,'extra__turbo',E.TC);x.add(r.xf(t=E.TC));x.build()
    p,r,f=E.duese();n('extra__duese',p)
    for k,q,o in(('rad',r,E.DC+[0,120,0]),('flamme',f,E.DC+[0,-248,0])):x=n('extra__duese__'+k,None,'extra__duese',o,ao=k=='rad');x.add(q.xf(t=o));x.build()
    n('fx_duese',None,'extra__duese',E.DC+[0,-252,0])
    n('extra__sprung',E.sprung_pumpe());n('extra__sprung__schlauch',E.sprung_schlauch(),'extra__sprung');n('extra__sprung__zyl',E.sprung_zyl(),'extra__sprung',gruppe='zyl');n('extra__sprung__stange',E.sprung_stange(),'extra__sprung',gruppe='stange')
    return N
def schatten(N,rays=64):
    G={}
    for x in N:G.setdefault(x.gruppe,[]).append(x)
    for l in G.values():
        O=[]
        for x in l:
            y=Node(x.name);y.surf=[d for d in x.surf if d['mat'] not in DURCH]
            if y.surf:O.append(y)
        T=[x for x in l if x.ao and x.surf]
        if O and T:bake_ao(T,O,rays=rays)
def main():
    t=time.time();N=bauen();print(f'Bau {time.time()-t:.1f} s');schatten(N,int(os.environ.get('AO_RAYS','64')));write_glb(ZIEL,N,MATS);g=0
    for x in N:
        if x.surf:g+=x.tris;print(f'{x.name:28s}{x.tris:6d}',' '.join(sorted({d["mat"] for d in x.surf if d["mat"] not in PAL})))
    print(f'Dreiecke gesamt {g} · {os.path.getsize(ZIEL)/1e6:.1f} MB · {time.time()-t:.1f} s')
if __name__=='__main__':main()
