#!/usr/bin/env python3
"""Loest einzelne Stuecke (zusammenhaengende Netze) aus einem Knoten von <moped>.glb und legt sie als eigenen Knoten ab, damit Zubehoer sie ersetzen kann.
  python3 teile_zub_trennen.py jet --liste=lenker__stock          Stuecke mit Lage (mm) zeigen
  python3 teile_zub_trennen.py jet                                Plan unten ausfuehren (mehrfach aufrufbar: schon vorhandene Knoten werden uebersprungen)
Geometrie bleibt Punkt fuer Punkt gleich, es wird nichts neu gerechnet."""
import sys,os,json,struct
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import teile_zub_lib as Z
# Plan: Moped -> [(Quellknoten, neuer Knoten, Auswahl(lo,hi,mat) in mm Fahrzeugkoordinaten)]
def simson_armaturen(bike,seite,_C={}):
    """S51, S50, Enduro: Hebel, Schalterblock und Gasgehaeuse stecken im Serienlenker. Die Stuecke werden an ihren Punkten erkannt (dieselben Bausteine wie beim Bau)"""
    def f(a,b,m,X):
        if (b[0]>0)!=(seite=='r') or a[2]<880:return False
        if bike not in _C:
            from scipy.spatial import cKDTree
            import moped_s51 as S,moped_technik as T
            if bike!='s51':__import__('moped_'+bike)
            u=Z.unit
            if bike=='s51':_,gi,o=S.bar('stock');M,t=S.bar_frame(gi,o,u((0,1,-.17)));hb=S.lever('schwarz',.80,spreiz=20.)
            else:_,gi,o=S.bar(bike);M,t=S.bar_frame(gi,o,u((0,1,-.28)));hb=S.lever('schwarz',1.0)
            q=(hb+S.switch_left()).xf(M,t)+(hb+S.throttle_right()).xf(M,t).mir();_C[bike]=cKDTree(np.concatenate([g.V for g,_,_ in q.it]))
        return _C[bike].query(X)[0].max()<.35
    return f
_SA=lambda b:[('lenker__stock','armaturen__stock__'+q,simson_armaturen(b,q)) for q in 'lr']
def vogel_hebel(seite,x0,z0):
    """Schwalbe, Star, Habicht, SR50: Handhebel, Schalterblock und Gasgehaeuse (ohne Rohr, Zuege, Tuellen und Lenkerblech)"""
    return lambda a,b,m:(a[0]>=x0 if seite=='r' else b[0]<=-x0) and a[2]>=z0 and m not in('chrom','kabel','gummi','lack2') and not(m=='schwarz' and b[0]-a[0]>90)
def vogel_sozius(seite,x0,z0):
    """Schwalbe, Star, Habicht: Gummi der Soziusraste (Bolzen und Halter bleiben)"""
    return lambda a,b,m:m=='gummi' and (a[0]>=x0 if seite=='r' else b[0]<=-x0) and max(abs(a[0]),abs(b[0]))<245 and a[1]>-484 and b[1]<-394 and a[2]>=z0 and b[2]<390
_VO=lambda x,z:[('lenker__stock','armaturen__stock__'+q,vogel_hebel(q,x,z)) for q in 'lr']+[(w,'nabe__stock__'+q,lambda a,b,m:True) for w,q in(('wheel_f','v'),('wheel_r','h'))]   # Trommelnabe einzeln: Scheibenbremse und Gussraeder bringen ihre eigene mit
def beta_kuehler(a,b,m):
    """Beta: beide Kuehler mit Haltern, Deckel und Schlaeuchen, ohne Rahmenrohre"""
    if m=='gummi' and a[2]>425 and b[2]<685 and a[0]>60 and a[1]>95 and b[1]<292:return True                                                     # Schlauch rechts zur Pumpe
    if m=='gummi' and a[2]>555 and b[2]<842 and a[1]>105 and b[1]<340 and b[0]-a[0]<180:return b[1]>280
    if a[0]<-125 or b[0]>125 or a[1]<165 or b[1]>380 or a[2]<560 or b[2]>910:return False
    return not(m=='schwarz' and(a[0]>-40 and b[0]<40 and b[2]-a[2]>30))
def ninja_von(was,_C={}):
    """Ninja: die Stuecke werden an ihren Punkten erkannt (dieselben Bausteine wie beim Bau, moped_ninja_*.py)"""
    def f(a,b,m,X):
        if was not in _C:
            from scipy.spatial import cKDTree
            import moped_ninja as N;K,T=N.KLEID,N.TECH;S=dict(lenker=lambda:K.lenker(),kuehler=T.kuehler,zylinder=T.zylinder,zuege=T.zuege,sturzpad=lambda:K.sturzpad().both(),kette=N.kette,schwinge=T.schwinge,kettenrad=lambda:N.onx(N.kettenrad(),N.AR+[N.KR['x'],0,0]))
            _C[was]=cKDTree(np.concatenate([g.V for g,_,_ in S[was]().it]))
        if was=='lenker' and m in('bruenier','plastik') and a[2]>912 and max(b[0],-a[0])>80 and (b-a).max()<14:return True      # Innensechskante der Lenkerschrauben
        return _C[was].query(X)[0].max()<.35
    return f
def r125_von(was,_C={}):
    """R125: wie bei der Ninja, Bausteine aus moped_r125_*.py"""
    def f(a,b,m,X):
        if was not in _C:
            from scipy.spatial import cKDTree
            import moped_r125 as R,moped_r125_cockpit as C;V,H,T=R.VORN,R.HINTEN,R.TECH;lr=lambda r,l:r+l.mir()
            S=dict(nase=lambda:V.kanzelteil(),seite=lambda:V.flanke().both()+V.bug()+V.bug_l().mir(),lampe=V.RAHMEN['lampe'],deckel=H.tankkappe,heck=lambda:H.schale(H.klinge(),'lack','lack',uv2=H.LEER,t=3.,umbug=4.,rand=1.2).both(),
                kuehler=T.kuehler,zylinder=T.zylinder,rasten=T.rastenplatte,sozius=lambda:T.beifahrer(1)+T.beifahrer(-1),filter=T.raum,schutz=V.schutzblech,schwinge=R.schwinge,kettenschutz=R.kettenschutz,kette=R.kette,kettenrad=lambda:R.onx(R.kettenrad(),R.AR+[R.KR['x'],0,0]),hebel_r=lambda:C.hebel(True),pumpe=lambda:C.bock(True),zuege=C.zuege,hebel_l=lambda:C.hebel(False).mir())
            _C[was]=cKDTree(np.concatenate([g.V for g,_,_ in S[was]().it]))
        return _C[was].query(X)[0].max()<.35
    return f
def beta_plastik(a,b,m):return a[2]>585 and(m in('lack','dekorw') or m=='plastik' and (b-a).max()>250 and a[1]>-650)
def beta_schwinge(a,b,m):return m=='lack' or m=='schwarz' and a[2]>=295 and b[2]<470 and a[1]>-662 and (b-a).max()>50 and not(b[0]-a[0]<10)
def simson_kasten(a,b,m):
    """S51, S50, Enduro: geschlossener Kettenkasten mit den zwei Kettenschlaeuchen (nicht der Schwingenarm)"""
    return m=='plastik' and a[0]>30 and a[1]>-700 or m=='gummi' and a[0]>20 and b[0]<80 and a[1]>-700 or m=='schraube' and a[0]>=62.5 and b[0]<=67.9 and b[1]-a[1]<14
def simson_schwinge(a,b,m):
    """Schwingenarm mit Kettenspannern, Naehten und Reflektoren; Achse, Bremsstange und Kettenkasten bleiben"""
    if simson_kasten(a,b,m) or m in('gummi','plastik','bruenier','stahl'):return False
    if m in('schwarz','naht','dekorw','keramik'):return True
    return a[2]>=255.5 and a[1]>-672 and b[1]<-590 and min(abs(a[0]),abs(b[0]))>80
def simson_kopf(a,b,m,_e=np.array([0,48,293.]),_w=np.array([0,.5,.8660254])):
    """Zylinderkopf (alles ueber der Fuge) ohne Kerze und Stecker; S50 Serie: samt Kerze, die sitzt dort hoeher"""
    c=((a+b)/2-_e)@_w;return c>148.5 and not(m in('stahl','keramik','gummi','plastik') and abs((a+b)[0]/2)<14)
def vogel_kopf(dy,dz):
    """Schwalbe, SR50: S51-Zylinder nur verschoben eingebaut"""
    return lambda a,b,m:simson_kopf(a-np.array([0,dy,dz]),b-np.array([0,dy,dz]),m)
def vogel_geblaese(a,b,m):
    """Star, Habicht: Luefterrad mit Gehaeuse und Luftfuehrung rechts am Motor (faellt weg, wenn ein S51-Motor drin ist)"""
    return a[0]>=40 and b[0]<=90.5 and a[1]>=-95 and b[1]<=192 and a[2]>=222 and b[2]<=486 and m in('motor','alu','schwarz','schraube') and not(m=='schraube' and b[1]<-80)
def vogel_blech(a,b,m):
    """Star, Habicht: Luftleitblech rechts neben Zylinder und Kopf (faellt weg, wenn ein breiter Faecherkopf drauf ist: der kuehlt im Fahrtwind)"""
    return m=='motor' and a[0]>=50 and b[0]<=82 and b[2]>475 or m=='schraube' and a[1]>100
def simson_kopf50(a,b,m):return ((a+b)/2-np.array([0,48,293.]))@np.array([0,.5,.8660254])>152
_KPF=[('zylinder__'+k,'zylinder__%s__k'%k,simson_kopf) for k in('60','70','90','125','130')]
_VKP=lambda dy,dz:[('zylinder__'+k,'zylinder__%s__k'%k,vogel_kopf(dy,dz)) for k in('stock','60','70','90','125','130')]
_SMO=[('swingarm','kettenkasten_serie',simson_kasten),('swingarm','schwinge__stock',simson_schwinge),
      ('frame','luftkasten_serie',lambda a,b,m:m=='plastik' and a[0]<-50 and b[0]>50 and a[1]<-300 and b[1]>-90 and b[2]>600),
      ('steer','gabelbruecke__stock',lambda a,b,m:m=='schwarz' and a[0]<-105 and b[0]>105 or m=='schraube' and min(abs(a[0]),abs(b[0]))>=91.5),
      ('steer','bremszug__stock',lambda a,b,m:m=='gummi_flex'),('swingarm','bremsstange__stock',lambda a,b,m:m=='gelbzink' and b[0]<0 or m=='schraube' and a[0]>=-83.5 and b[0]<=-48.5 and a[1]<-600),
      ('wheel_f','nabe__stock__v',lambda a,b,m:True),('wheel_r','nabe__stock__h',lambda a,b,m:True)]                     # Update 0.2.4 (simson_motor): Schwinge, Kettenkasten, Luftkasten und Naben einzeln
PLAN=dict(
 schwalbe=_VO(117,934)+_VKP(26,9)+[('frame','fussraster_'+q,vogel_sozius(q,118,274)) for q in 'lr'],star=_VO(115,939)+_VKP(12,8)[:5]+[('frame','geblaese__stock',vogel_geblaese),('geblaese__stock','geblaese__stock__blech',vogel_blech)]+[('swingarm','fussraster_'+q,vogel_sozius(q,97,255)) for q in 'lr'],habicht=_VO(115,939)+_VKP(12,8)[:5]+[('frame','geblaese__stock',vogel_geblaese),('geblaese__stock','geblaese__stock__blech',vogel_blech)]+[('frame','fussraster_'+q,vogel_sozius(q,118,245)) for q in 'lr'],sr50=_VO(160,921)+[('kotfluegel__stock__h','kennzeichen__stock__platte',lambda a,b,m:a[0]>=-36 and b[0]<=36 and b[1]<-705 and a[2]>420 and b[2]<520)]+_VKP(-124,-55),
 s51=_SA('s51')+_SMO+_KPF+[('zylinder__stock','zylinder__stock__k',simson_kopf)],s50=_SA('s50')+_SMO+_KPF+[('zylinder__stock','zylinder__stock__k',simson_kopf50)],s51e=_SA('s51e')+_SMO+_KPF+[('zylinder__stock','zylinder__stock__k',simson_kopf)],
 jet=[('steer','lenker__stock__haube',lambda a,b,m:m in('plastik','lack2') or m=='schwarz' and a[2]>1055),                        # Lenkerhaube: ab, sobald ein freier Lenker dran ist
      ('lenker__stock','armaturen__stock',lambda a,b,m:a[1]>200 and a[2]>1000 and(a[0]>160 or b[0]<-160)),
      ('frame','kennzeichen__stock',lambda a,b,m:a[0]>=-56 and b[0]<=56 and a[1]<-765 and b[1]<-695 and a[2]>=615 and b[2]<765),
      # Antrieb und Motor einzeln, damit Deckel, Filterkasten, Zylinder und Vergaser wirklich ab sind, wenn etwas anderes dransitzt
      ('swingarm','luftfilter__stock',lambda a,b,m:m=='kasten' or m=='gummi' and a[0]<-90 and b[0]<10 and a[2]>430 or m=='plastik' or m=='schraube' and(b[0]<-165 or a[0]>=-82 and b[0]<=-75 and(a[1]>-568 and b[1]<-552 or a[1]>-400 and b[1]<-384) and a[2]>330 and b[2]<383)),
      ('swingarm','motordeckel__stock',lambda a,b,m:m=='schwarz' and a[0]>-164 and b[0]<=-66 and b[2]<=389 or m=='schraube' and(b[0]<-150 or b[0]<=-86 and min(abs((a[1]+b[1])/2-y)+abs((a[2]+b[2])/2-z) for y,z in((-370,379),(-587,344),(-665,328),(-445,199),(-609,160),(-530,184),(-307,222),(-284,360)))<5.5)),
      ('swingarm','zylinder__stock',lambda a,b,m:m=='zinkguss' and a[1]>-300 or m=='gummi' and a[1]>-170 and b[1]<-115 and b[2]<280),
      ('swingarm','vergaser__stock',lambda a,b,m:m=='zinkguss' and b[1]<-330 or m=='gummi' and a[0]>-75 and b[0]<13 and a[1]<-430 and b[2]<465)],
 # Beta: der Lappen unter dem Ruecklicht ist der serienmaessige Schildtraeger (wie bei der E Ride '__arm': verschwindet mit jedem anderen Halter)
 beta=[('frame','kennzeichen__stock__arm',lambda a,b,m:a[1]>=-985 and b[1]<=-840 and a[2]>=800 and b[2]<=935),
       ('frame','luftfilter__stock__balg',lambda a,b,m:m=='gummi' and a[1]<-215 and a[2]>600 and b[1]<-55),                                   # Ansaugbalg: verschwindet mit dem offenen Filter
       ('frame','kuehlung__stock__kuehler',beta_kuehler),('frame','kuehlung__stock__pumpe',lambda a,b,m:a[0]>=98 and b[0]<=130 and a[1]>=30 and b[1]<=108 and a[2]>=376 and b[2]<=452 and m!='gummi'),
       ('lenker__stock','armaturen__stock__l',lambda a,b,m:m=='alu' and b[0]<-240),('lenker__stock','armaturen__stock__r',lambda a,b,m:m=='alu' and a[0]>240),
       ('frame','plastik_l',lambda a,b,m:b[0]<-66 and beta_plastik(a,b,m)),('frame','plastik_r',lambda a,b,m:a[0]>66 and beta_plastik(a,b,m)),  # Plastiksatz: weiss, Carbon oder andere ersetzen ihn ganz
       ('scheinwerfer__stock','scheinwerfer__stock__maske',lambda a,b,m:m=='lack'),
       ('swingarm','kette__stock',lambda a,b,m:m=='kette'),('wheel_r','kettenrad__stock',lambda a,b,m:m=='bruenier' or m=='schraube' and b[0]<-79),
       ('swingarm','schwinge__stock',beta_schwinge)],
 ninja=[('steer','armaturen__stock',lambda a,b,m:a[1]>375 and a[2]<933 and b[2]<933 and(a[0]>159 or b[0]<-159)),
        # Update 0.2.4: Stummel samt Schaltern, Hebel je Seite, Kuehler, Schwinge, Kette, Kettenrad, Zylinder und Sturzpads einzeln, damit neue Teile sie ersetzen statt darin zu stecken
        ('armaturen__stock','armaturen__stock__l',lambda a,b,m:b[0]<0),('armaturen__stock','armaturen__stock__r',lambda a,b,m:a[0]>0),
        ('steer','lenker__stock',ninja_von('lenker')),('steer','lenker__stock__zuege',ninja_von('zuege')),('frame','kuehlung__stock',ninja_von('kuehler')),('frame','zylinder__stock',ninja_von('zylinder')),('frame','sturzpad_serie',ninja_von('sturzpad')),
        ('frame','nase_serie',lambda a,b,m:m in('lack','lack2') and a[1]>500 and a[2]>700),
        ('frame','rastenplatte_serie',lambda a,b,m:m in('zinkguss','kasten','schraube') and min(abs(a[0]),abs(b[0]))>137.9 and max(abs(a[0]),abs(b[0]))>157.5 and max(abs(a[0]),abs(b[0]))<165 and a[1]>-338 and b[1]<-160 and a[2]>293 and b[2]<435),
        ('swingarm','kette__stock',ninja_von('kette')),('swingarm','schwinge__stock',ninja_von('schwinge')),('wheel_r','kettenrad__stock',ninja_von('kettenrad')),
        ('frame','tankdeckel__stock',lambda a,b,m:m in('gefraest','plastik') and a[0]>-55 and b[0]<55 and a[1]>55 and b[1]<157 and a[2]>966 and b[2]<982),
        ('frame','vergaser__stock',lambda a,b,m:m in('gummi','edelstahl','gabelalu','kasten') and a[0]>-45 and b[0]<39 and a[1]>-99 and b[1]<48 and a[2]>584 and b[2]<670),
        ('frame','luftfilter__stock',lambda a,b,m:m=='plastik' and a[0]>-90 and b[0]<90 and a[1]>-335 and b[1]<-77 and a[2]>603 and b[2]<735)],
 # Update 0.2.5: alles, was Zubehoer an der R125 ersetzt, ist ein eigener Knoten
 r125=[('lenker__stock','bremspumpe_serie',r125_von('pumpe')),('steer','lenker__stock__zuege',r125_von('zuege')),('lenker__stock','armaturen__stock__l',r125_von('hebel_l')),('lenker__stock','armaturen__stock__r',r125_von('hebel_r')),('frame','tankdeckel__stock',r125_von('deckel')),('frame','kuehlung__stock',r125_von('kuehler')),('frame','zylinder__stock',r125_von('zylinder')),
       ('frame','nase_serie',r125_von('nase')),('frame','seiten_serie',r125_von('seite')),('frame','heck_serie',r125_von('heck')),('frame','scheinwerfer__stock',r125_von('lampe')),('frame','rastenplatte_serie',r125_von('rasten')),('frame','soziusrasten_serie',r125_von('sozius')),('frame','luftfilter__stock',r125_von('filter')),
       ('frame','vergaser__stock',lambda a,b,m:m in('gummi','gabelalu') and a[0]>-32 and b[0]<32 and a[1]>-104 and b[1]<60 and a[2]>560 and b[2]<670),
       ('fork_lower','kotfluegel__stock__v',r125_von('schutz')),('swingarm','kette__stock',r125_von('kette')),('swingarm','schwinge__stock',r125_von('schwinge')),('swingarm','kettenschutz_serie',r125_von('kettenschutz')),('wheel_r','kettenrad__stock',r125_von('kettenrad'))])
# Flaechen, die ganz wegfallen: Moped -> [(Knoten, Auswahl(Dreiecke (n,3,3) in mm, mat) -> Maske)]
def jet_fenster(D,m):
    """Jetforce: das Fenster im Tunnel ueber dem Trittbrett war innen zu, dahinter sitzt das Federbein. Offen wie in echt"""
    from shapely.geometry import Polygon,Point;c=D.mean(1);x=abs(D[:,:,0]);k=(m=='plastik')&(x.min(1)>=67.5)&(x.max(1)<=72.6)&(c[:,1]>-80)&(c[:,1]<35)&(c[:,2]>428)&(c[:,2]<529)
    f=Polygon([(-66,451),(-46,500),(18,518),(9,438)]).buffer(5);return k&np.array([f.contains(Point(a,b)) if q else False for (_,a,b),q in zip(c,k)])
WEG=dict(jet=[('frame',jet_fenster)])
def lies(p):
    f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];return json.loads(f[20:20+n]),bytearray(f[28+n:])
def feld(j,b,i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c=Z.TY[a['type']];d=np.dtype(Z.CT[a['componentType']]);w=d.itemsize*c;st=v.get('byteStride',w)
    return np.frombuffer(bytes(b),d,a['count']*c,o).reshape(a['count'],c).copy() if st==w else np.stack([np.frombuffer(bytes(b[o+k*st:o+k*st+w]),d) for k in range(a['count'])])
def welt(j):
    W={}
    def r(i,R,t):
        q=j['nodes'][i];Rl=Z._qm(q['rotation']) if 'rotation' in q else np.eye(3);Rw=R@Rl;tw=t+R@np.array(q.get('translation',(0,0,0)),float);W[i]=(Rw,tw)
        for c in q.get('children',[]):r(c,Rw,tw)
    for i in j['scenes'][0]['nodes']:r(i,np.eye(3),np.zeros(3))
    return W
def stuecke(P,T):
    k=np.round(P/2e-5).astype(np.int64);_,inv=np.unique(k,axis=0,return_inverse=True);inv=inv.ravel();t=inv[T];n=inv.max()+1;c=connected_components(coo_matrix((np.ones(len(t)*2),(np.r_[t[:,0],t[:,1]],np.r_[t[:,1],t[:,2]])),(n,n)),False)[1];return c[t[:,0]]
def main(bike,liste=None,trocken=False):
    p=Z.MOP+bike+'.glb';j,b=lies(p);W=welt(j);name={q['name']:i for i,q in enumerate(j['nodes'])};mat=lambda pr:j['materials'][pr['material']]['name']
    def teile(kn):
        i=name[kn];Rw,tw=W[i]
        for k,pr in enumerate(j['meshes'][j['nodes'][i]['mesh']]['primitives']):
            V=feld(j,b,pr['attributes']['POSITION']);T=feld(j,b,pr['indices']).reshape(-1,3).astype(np.int64);X=(V@Rw.T+tw)@Z.K.G2*1000;yield k,pr,V,T,X,stuecke(V,T)
    if liste:
        for k,pr,V,T,X,c in teile(liste):
            for u in np.unique(c):
                q=X[T[c==u].ravel()];g=feld(j,b,pr['attributes']['COLOR_0'])[T[c==u][0,0]] if mat(pr)=='teil' else None;print(mat(pr) if g is None else Z.K.PAL[int(g[3])],(c==u).sum(),q.min(0).round().astype(int),q.max(0).round().astype(int))
        return
    neu=[]                                                                                 # (Knotenname, Quelle, [(pr, Punktauswahl, Dreiecke)])
    rest={}
    for q,z,f in PLAN.get(bike,[]):
        if z in name:print(z,'gibt es schon');continue
        A=[]
        for k,pr,V,T,X,c in teile(q):
            m0=rest.get((q,k),np.ones(len(T),bool));w=np.zeros(len(T),bool);co=feld(j,b,pr['attributes']['COLOR_0']) if mat(pr)=='teil' else None
            for u in np.unique(c):
                s=c==u;y=X[T[s].ravel()]
                if f(y.min(0),y.max(0),mat(pr) if co is None else Z.K.PAL[int(co[T[s][0,0],3])],*((y,) if f.__code__.co_argcount==4 else ())):w|=s
            w&=m0;rest[(q,k)]=m0&~w
            if w.any():A.append((pr,T[w]))
        print(z,'<-',q,sum(len(t) for _,t in A),'Dreiecke');
        if A:neu.append((z,q,A))
    weg=0
    for q,f in WEG.get(bike,[]):
        for k,pr,V,T,X,c in teile(q):
            m0=rest.get((q,k),np.ones(len(T),bool));I=feld(j,b,pr['attributes']['COLOR_0'])[T[:,0],3].astype(int) if mat(pr)=='teil' else None
            for u in(np.unique(I) if I is not None else [None]):
                s=np.where(I==u)[0] if I is not None else np.arange(len(T));w=f(X[T[s]],mat(pr) if I is None else Z.K.PAL[int(u)])&m0[s]
                if w.any():weg+=int(w.sum());m0=m0.copy();m0[s[w]]=False;rest[(q,k)]=m0
    if weg:print('weg:',weg,'Dreiecke')
    if trocken or not(neu or weg):return
    # Datei neu packen: nur noch benutzte Punkte
    out=bytearray();BV=[];AC=[]
    def schreib(a,alt,ziel):
        while len(out)%4:out.append(0)
        o=len(out);raw=a.tobytes();out.extend(raw);BV.append(dict(buffer=0,byteOffset=o,byteLength=len(raw),target=ziel));d={k:v for k,v in alt.items() if k in('componentType','type','normalized')};d.update(bufferView=len(BV)-1,count=len(a) if ziel==34962 else a.size)
        if d['type']=='VEC3' and d['componentType']==5126:d['min']=[float(x) for x in a.min(0)];d['max']=[float(x) for x in a.max(0)]
        AC.append(d);return len(AC)-1
    def prim(pr,T):
        u,inv=np.unique(T,return_inverse=True);n=dict(material=pr['material'],attributes={},mode=pr.get('mode',4));
        for k,i in pr['attributes'].items():n['attributes'][k]=schreib(feld(j,b,i)[u],j['accessors'][i],34962)
        al=dict(j['accessors'][pr['indices']]);idx=inv.reshape(-1);al['componentType']=5123 if len(u)<65535 else 5125;n['indices']=schreib(idx.astype(np.uint16 if len(u)<65535 else np.uint32),al,34963);return n
    alt=j['meshes'];M=[]
    for mi,me in enumerate(alt):
        kn=[q['name'] for q in j['nodes'] if q.get('mesh')==mi];P=[]
        for k,pr in enumerate(me['primitives']):
            T=feld(j,b,pr['indices']).reshape(-1,3).astype(np.int64);m=next((rest[(n,k)] for n in kn if (n,k) in rest),None);T=T if m is None else T[m]
            if len(T):P.append(prim(pr,T))
        M.append({**me,'primitives':P})
    for z,q,A in neu:
        i=name[q];M.append(dict(name=z,primitives=[prim(pr,T) for pr,T in A]));e=next((n for n in j['nodes'] if i in n.get('children',[])),None);d={k:v for k,v in j['nodes'][i].items() if k in('translation','rotation')};d.update(name=z,mesh=len(M)-1);j['nodes'].append(d);k=len(j['nodes'])-1
        # traegt der Quellknoten selbst Kinder (frame, steer), haengt das Stueck daran, sonst daneben
        if '__' not in q:j['nodes'][i].setdefault('children',[]).append(k);j['nodes'][k].pop('translation',None);j['nodes'][k].pop('rotation',None)
        elif e:e['children'].append(k)
        else:j['scenes'][0]['nodes'].append(k)
    leer=[i for i,m in enumerate(M) if not m['primitives']]                                 # ganz ausgeraeumte Knoten (wheel_f, wheel_r) bleiben als leere Knoten stehen
    for n in j['nodes']:
        if n.get('mesh') in leer:n.pop('mesh')
        elif 'mesh' in n:n['mesh']-=sum(i<n['mesh'] for i in leer)
    M=[m for m in M if m['primitives']]
    j['meshes']=M;j['accessors']=AC;j['bufferViews']=BV
    while len(out)%4:out.append(0)
    j['buffers']=[dict(byteLength=len(out))];js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,28+len(js)+len(out))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(out),0x004E4942)+bytes(out))
    os.replace(p+'.neu',p);print(p,os.path.getsize(p))
def kasten_delle(bike):
    """S51, S50, Enduro: der Kettenkasten bekommt vorn innen eine Delle, damit auch breite Reifen frei laufen (Mitte Hinterrad y -605, z 270). Ergebnis steht in neuer Datei"""
    p=Z.MOP+bike+'.glb';j,b=lies(p);W=welt(j);n=0
    for i,q in enumerate(j['nodes']):
        if q['name']!='kettenkasten_serie':continue
        Rw,tw=W[i]
        for pr in j['meshes'][q['mesh']]['primitives']:
            k=pr['attributes']['POSITION'];a=j['accessors'][k];V=feld(j,b,k);X=(V@Rw.T+tw)@Z.K.G2*1000;r=np.hypot(X[:,1]+605,X[:,2]-270);m=(r>203)&(r<279)&(X[:,1]>-420)&(X[:,0]<42);n+=int(m.sum())
            X[m,0]=np.maximum(X[m,0],41.6);V=((X/1000)@Z.K.G2.T-tw)@Rw;V=V.astype(np.float32);v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);b[o:o+V.nbytes]=V.tobytes();a['min'],a['max']=[float(x) for x in V.min(0)],[float(x) for x in V.max(0)]
    js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,28+len(js)+len(b))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(b),0x004E4942)+bytes(b))
    os.replace(p+'.neu',p);print(bike,'Delle im Kettenkasten:',n,'Punkte')
def kettenausschnitt(bike,x0=33.,z0=368.):
    """S51, S50, Enduro: das hintere Schutzblech reicht vorn rechts bis vor die Kette. Diese Ecke (x > x0, z < z0) wird sauber abgeschnitten und liegt als eigener Knoten kotfluegel__<art>__h__ecke daneben:
    mit Kettenkasten sieht alles aus wie vorher, eine offene Kette blendet die Ecke aus (Feld aus in der Tafel). Mehrfach aufrufbar"""
    p=Z.MOP+bike+'.glb';j,b=lies(p);W=welt(j);da={q['name'] for q in j['nodes']};los=False
    def teilen(A,X,d):
        """A Merkmale (n,3,k), X Lage (n,3,3), d Abstand je Ecke (n,3): schneidet an d=0, gibt (innen, aussen) zurueck, innen d>0"""
        E=[[],[]]
        for s,(Q,Y,e) in enumerate(((A,X,d),(A,X,-d))):
            n=(e>0).sum(1);E[s].append((Q[n==3],Y[n==3]))
            for k in(1,2):
                m=n==k
                if not m.any():continue
                q,y,g=Q[m],Y[m],e[m];i=np.argmax(g>0,1) if k==1 else np.argmin(g>0,1);r=np.arange(len(q))[:,None];o=(i[:,None]+np.arange(3))%3;q,y,g=q[r,o],y[r,o],g[r,o]
                t1=(g[:,0]/(g[:,0]-g[:,1]))[:,None];t2=(g[:,0]/(g[:,0]-g[:,2]))[:,None];l=lambda v,a,t:v[:,0]+(v[:,a]-v[:,0])*t
                q1,q2,y1,y2=l(q,1,t1),l(q,2,t2),l(y,1,t1),l(y,2,t2)
                if k==1:E[s].append((np.stack([q[:,0],q1,q2],1),np.stack([y[:,0],y1,y2],1)))
                else:E[s]+=[(np.stack([q1,q[:,1],q[:,2]],1),np.stack([y1,y[:,1],y[:,2]],1)),(np.stack([q1,q[:,2],q2],1),np.stack([y1,y[:,2],y2],1))]
        return [tuple(np.concatenate(z) for z in zip(*e)) for e in E]
    def dazu(a,alt,ziel):
        while len(b)%4:b.append(0)
        raw=a.tobytes();j['bufferViews'].append(dict(buffer=0,byteOffset=len(b),byteLength=len(raw),target=ziel));b.extend(raw);d={k:v for k,v in alt.items() if k in('componentType','type','normalized')};d.update(bufferView=len(j['bufferViews'])-1,count=len(a) if ziel==34962 else a.size)
        if d['type']=='VEC3' and ziel==34962:d['min']=[float(x) for x in a.min(0)];d['max']=[float(x) for x in a.max(0)]
        j['accessors'].append(d);return len(j['accessors'])-1
    for i in range(len(j['nodes'])):
        q=j['nodes'][i];nn=q['name']
        if not(nn.startswith('kotfluegel__') and nn.endswith('__h')) or nn+'__ecke' in da:continue
        Rw,tw=W[i];ecke=[]
        for pr in j['meshes'][q['mesh']]['primitives']:
            K=list(pr['attributes']);al=[j['accessors'][pr['attributes'][k]] for k in K];F=[feld(j,b,pr['attributes'][k]) for k in K];T=feld(j,b,pr['indices']).reshape(-1,3).astype(np.int64)
            w=np.cumsum([0]+[f.shape[1] for f in F]);A=np.concatenate([f.astype(np.float64) for f in F],1)[T];X=(F[K.index('POSITION')][T]@Rw.T+tw)@Z.K.G2*1000
            nah=(X[:,:,1].min(1)>-600)&(X[:,:,2].min(1)<z0)&(X[:,:,0].max(1)>x0)
            if not nah.any():continue
            (u,ux),(o,_)=teilen(A[nah],X[nah],z0-X[nah][:,:,2]);(e,_),(r,_)=teilen(u,ux,ux[:,:,0]-x0);bleibt=np.concatenate([A[~nah],o,r])
            def ablegen(D):
                U,inv=np.unique(np.round(D.reshape(-1,D.shape[2]),7),axis=0,return_inverse=True);at={}
                for n,k in enumerate(K):
                    f=U[:,w[n]:w[n+1]];f=f/np.maximum(np.linalg.norm(f,axis=1,keepdims=True),1e-9) if k=='NORMAL' else f;f=np.round(f) if F[n].dtype.kind=='u' else f;at[k]=dazu(f.astype(F[n].dtype),al[n],34962)
                t=np.uint16 if len(U)<65535 else np.uint32;a=dict(j['accessors'][pr['indices']]);a['componentType']=5123 if t is np.uint16 else 5125;return dict(material=pr['material'],mode=pr.get('mode',4),attributes=at,indices=dazu(inv.reshape(-1).astype(t),a,34963))
            if len(e):ecke.append(ablegen(e));neu=ablegen(bleibt);pr.clear();pr.update(neu);print(bike,nn,'Ecke',len(e),'Dreiecke, bleibt',len(bleibt))
        if not ecke:continue
        los=True;j['meshes'].append(dict(name=nn+'__ecke',primitives=ecke));d={k:v for k,v in q.items() if k in('translation','rotation')};d.update(name=nn+'__ecke',mesh=len(j['meshes'])-1);j['nodes'].append(d);k=len(j['nodes'])-1
        v=next((n for n in j['nodes'] if i in n.get('children',[])),None);(v['children'] if v else j['scenes'][0]['nodes']).append(k)
    if not los:print(bike,'Kettenausschnitt gibt es schon');return
    while len(b)%4:b.append(0)
    j['buffers'][0]['byteLength']=len(b);js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,28+len(js)+len(b))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(b),0x004E4942)+bytes(b))
    os.replace(p+'.neu',p);print(p,os.path.getsize(p))
if __name__=='__main__':
    a=sys.argv[1:];l=[x.split('=')[1] for x in a if x.startswith('--liste=')];main(a[0],l[0] if l else None,'--trocken' in a);l or '--trocken' in a or a[0] not in('s51','s50','s51e') or (kasten_delle(a[0]),kettenausschnitt(a[0]))
