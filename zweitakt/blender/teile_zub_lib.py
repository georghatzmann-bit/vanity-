#!/usr/bin/env python3
"""Zubehoer nach echten Vorbildern: gemeinsames Werkzeug. Masse in mm, x = rechts, y = vorn, z = oben, Nullpunkt = Boden mittig zwischen den Raedern
(dieselben Koordinaten wie das Moped selbst). Jedes Teil wird DIREKT am Moped gebaut: Die Vorlage wird aus dem fertigen <moped>.glb gelesen.

  @teil('auspuff','jt_aus_r','jet')            Slot, Teil-id (= Knotenname <slot>__<id>), Moped
  def f(B): B.an('swingarm',P)                 haengt P an den Knoten 'swingarm' des Mopeds
            B.an('wheel_f',P,'__v')            zweites Stueck: <slot>__<id>__v
            B.mk('fx_exhaust','swingarm',ort,vorn,oben)   Marke fx_exhaust__<id>
Ergebnis je Teil: game/assets/models/mopeds/zub/<id>.glb, darin die Elternknoten (leer, gleiche Ruhelage) und die Stuecke.
Eingebaut wird es von game/scripts/bike/bike_zubehoer.gd (Tabelle game/data/zubehoer_modelle.json)."""
import os,sys,json,struct,time,math
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from moped_bau import *
import moped_kit as K
import teile_gleich,teile_leicht
from moped_teile_lib import platte as blech,band,buchse,schraube,netz,normalen,schale,spiegel,naht,ring,haut,uvrect,sstep,YZ,HINT,VORN
HIER=os.path.dirname(os.path.abspath(__file__));MOP=os.path.join(HIER,'../game/assets/models/mopeds/');ZIEL=os.path.join(MOP,'zub/')
CACHE=os.environ.get('ZUB_CACHE','/tmp/zub_cache');os.makedirs(CACHE,exist_ok=True)
M1=V3([-1,1,1.])
MATS.update({'scheibe':((.05,.05,.06,.5),0,.05),'plexi':((.05,.05,.06,.5),0,.05),'elox':((.55,.03,.02,1),.8,.28)})
MATS.setdefault('gefraest',((.55,.56,.57,1),1,.27))
VOR=dict(gelbzink=((.62,.50,.26,1),1,.35),schraube=((.60,.60,.58,1),1,.35),grauguss=((.22,.22,.22,1),.7,.5),bruenier=((.045,.04,.036,1),.6,.4),kasten=((.016,.016,.017,1),0,.52),kabel=((.012,.012,.012,1),0,.4),gefraest=((.55,.56,.57,1),1,.27),zinkguss=((.24,.25,.26,1),.75,.5),gabelalu=((.38,.39,.40,1),.85,.42),naht=((.05,.05,.05,1),0,.4),rippen=((.4,.4,.41,1),.75,.55),kette=((.1,.1,.095,1),.9,.36),carbon=((.03,.03,.033,1),0,.22),elox=((.55,.03,.02,1),.8,.28),scheibe=((.03,.03,.035,1),0,.05),plexi=((.03,.03,.035,1),0,.05),blinker=((.75,.3,.02,1),0,.12))
# ---------------------------------------------------------------- Vorlage lesen
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32};TY=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16)
def _qm(q):
    x,y,z,w=q;return V3([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
_M={}
def moped(id_):
    """{name: Node} mit Ort o (mm), Drehung R, Eltern und Flaechen in Fahrzeugkoordinaten; 'teil' ist nach Palette aufgeteilt"""
    if id_ in _M:return _M[id_]
    f=open(MOP+id_+'.glb','rb').read();n=struct.unpack('<I',f[12:16])[0];j=json.loads(f[20:20+n]);b=f[28+n:]
    def acc(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c=TY[a['type']];d=CT[a['componentType']];w=np.dtype(d).itemsize*c;st=v.get('byteStride',w)
        if st==w:return np.frombuffer(b,d,a['count']*c,o).reshape(a['count'],c)
        return np.stack([np.frombuffer(b,d,c,o+k*st) for k in range(a['count'])])
    G=G2.T if hasattr(K,'G2') else None;out={}
    def rec(i,R,t,par):
        q=j['nodes'][i];Rl=_qm(q['rotation']) if 'rotation' in q else np.eye(3);tl=V3(q.get('translation',(0,0,0)),float);Rw=R@Rl;tw=t+R@tl
        nd=Node(q['name'],par,(K.G2.T@tw)*1000,K.G2.T@Rw@K.G2);nd.surf=[]
        if 'mesh' in q:
            for pr in j['meshes'][q['mesh']]['primitives']:
                V=(acc(pr['attributes']['POSITION']).astype(float)@Rw.T+tw)@K.G2*1000;N=acc(pr['attributes']['NORMAL']).astype(float)@Rw.T@K.G2;T=acc(pr['indices']).reshape(-1,3).astype(np.int64);m=j['materials'][pr['material']]['name'];C=acc(pr['attributes']['COLOR_0']).astype(float)/255 if 'COLOR_0' in pr['attributes'] else np.ones((len(V),4))
                if m!='teil':nd.surf.append(dict(V=V,N=N,T=T,mat=m,AO=C[:,0]));continue
                I=np.round(C[:,3]*255).astype(int)[T[:,0]]
                for k in np.unique(I):
                    t_=T[I==k];u,inv=np.unique(t_,return_inverse=True);nd.surf.append(dict(V=V[u],N=N[u],T=inv.reshape(-1,3),mat=K.PAL[k],AO=C[u,0]))
        out[q['name']]=nd
        for c in q.get('children',[]):rec(c,Rw,tw,q['name'])
    for r in j['scenes'][0]['nodes']:rec(r,np.eye(3),V3([0,0,0.]),None)
    _M[id_]=out;return out
def serie(M,ohne=(),v={}):
    """sichtbare Serienknoten; ohne = Slots, die das neue Teil ersetzt"""
    return [n for n in stockset(list(M.values()),v) if n.name.split('__')[0] not in ohne and not n.name.endswith('__arm')]
# ---------------------------------------------------------------- Teile sammeln
TEILE={}
def teil(slot,id_,mopeds,**k):
    """k: aus = Namensanfaenge der Serienknoten, die zusaetzlich verschwinden · farbe = Vorgabe fuer 'elox' · farben = {id: farbe} weitere Teil-ids mit demselben Netz
    bau = Kuerzel des Teams: dieselbe id an ANDEREN Mopeds, von einem anderen Team gebaut. Schluessel ist dann id@bau, Dateien heissen <id>_<bau>_<moped>.glb, in der Tafel werden die Mopeds zusammengelegt"""
    def d(f):TEILE[id_+('@'+k['bau'] if k.get('bau') else '')]=dict(slot=slot,id=id_,mopeds=[mopeds] if isinstance(mopeds,str) else list(mopeds),f=f,k=k);return f
    return d
class Teil:
    """Stuecke eines Teils an einem Moped"""
    def __init__(s,t,bike):s.t=t;s.bike=bike;s.M=moped(bike);s.N=[];s.pre=t['slot']+'__'+t['id'];s.ph=set()
    def ort(s,n):return s.M[n].o.copy()
    def R(s,n):return s.M[n].R
    def _kette(s,n):
        while n and n not in s.ph:s.ph.add(n);n=s.M[n].parent
    def an(s,eltern,p,zusatz='',o=None,R=None,ang=38,name=None):
        s._kette(eltern);n=Node(name or s.pre+zusatz,eltern,s.M[eltern].o if o is None else o,s.M[eltern].R if R is None else R,ang);n.add(s.dunkel(p));s.N.append(n);return n
    def dunkel(s,p):return p.re(schwarz='kasten') if s.bike in('ninja','r125') else p                   # Ninja: 'schwarz' ist dort die Rahmenfarbe (im Spiel gruen), Anbauteile nehmen den schwarzen Stoff 'kasten'
    def unter(s,eltern_name,p,name,o,R=None,ang=38):
        n=Node(name,eltern_name,o,np.eye(3) if R is None else R,ang);n.add(s.dunkel(p));s.N.append(n);return n
    def mk(s,name,eltern,pos,d=(0,1,0),u=(0,0,1),eigen=True):
        s._kette(eltern);n=Node(name+('__'+s.t['id'] if eigen else ''),eltern,pos,dirR(d,u));s.N.append(n);return n
    def fertig(s):
        for n in s.N:n.build()
        return s
    @property
    def tris(s):return sum(n.tris for n in s.N)
def bauen(id_,bike=None):
    K._drall[0]=11                                                                         # Schraubenkoepfe an jedem Moped gleich verdreht, sonst gleicht kein Netz dem anderen (teile_gleich.py)
    t=TEILE[id_];b=bike or t['mopeds'][0];x=Teil(t,b);t['f'](x);return x.fertig()
DURCH=('glas','plexi','scheibe','netz')
def verschatten(x,rays=56):
    t=x.t;base=serie(x.M,(t['slot'],)+tuple(t['k'].get('ohne',())));rad=lambda n:any(k in (n.name+'/'+str(n.parent)) for k in('wheel_','felgen','reifen','__rv','__rh'))
    def dicht(n):y=Node(n.name);y.surf=[d for d in n.surf if d['mat'] not in DURCH];return y
    # was dieses Teil ausblendet ("aus"), wirft keinen Schatten; Reifen je Profil (<name>__v__slick) nur mit sich selbst, sonst zeichnen sich die Stollen auf dem Slick ab
    aus=tuple(t['k'].get('aus',()));base=[n for n in base if not(aus and n.name.startswith(aus))];pro=lambda n:n.name.split('__')[-1] if n.name.endswith(('__gelaende','__strasse','__slick')) else ''
    T=[n for n in x.N if n.surf]
    for g in(True,False):
        for r in sorted({pro(n) for n in T}):
            l=[n for n in T if rad(n)==g and pro(n)==r]
            if l:bake_ao(l,[dicht(n) for n in [q for q in base if rad(q)==g and not(r and q.name.startswith('reifen__'))]+l+([n for n in T if rad(n)==g and not pro(n)] if r else [])],rays=rays)
def schreiben(x,datei=None):
    os.makedirs(ZIEL,exist_ok=True);P_=[]
    for n in sorted(x.ph,key=lambda q:(0 if x.M[q].parent is None else 1 if x.M[x.M[q].parent].parent is None else 2 if x.M[x.M[x.M[q].parent].parent].parent is None else 3)):
        m=x.M[n];P_.append(Node(n,m.parent,m.o,m.R))
    p=ZIEL+(datei or x.t['id'])+'.glb';write_glb(p+'.neu',P_+x.N,{k:v+(None,) for k,v in MATS.items()});os.replace(p+'.neu',p);teile_leicht.leicht(p);teile_gleich.importregel(p);return os.path.getsize(p)
# ---------------------------------------------------------------- Ansichten
def bild(x,out,sicht,w=1000,h=720,ss=2,rays=10,v={},allein=False,farbe=None):
    """Schnellbild am Moped. sicht = {name:(cam,look,lens)} in Metern (Fahrzeugkoordinaten x rechts, y vorn, z oben)"""
    import moped_preview as pv
    M_={**MATS,**VOR};pv.farben_aus({k:v_ for k,v_ in M_.items()})
    for k,c in FARBEN.get(x.bike,{}).items():pv.MAT[k]=c
    if farbe:pv.MAT['rot']=pv.MAT['elox']=(farbe,.75,.26,0)
    base=[] if allein else serie(x.M,(x.t['slot'],)+tuple(x.t['k'].get('ohne',())),v);aus=tuple(x.t['k'].get('aus',()))+tuple(q for q in os.environ.get('ZUB_WEG','').split(',') if q)   # ZUB_WEG=nase_serie,seiten_serie: Verkleidung nur fuers Bild weg
    base=[n for n in base if not(aus and n.name.startswith(aus))]
    base+=[] if allein else [n for n in serie(x.M,(),v) if n.name.startswith(tuple(x.t['k'].get('mit',())) or ('?',)) and n not in base]   # Serienstuecke, die dazu sichtbar bleiben
    if rays:verschatten(x,rays)
    for k,(c,l,f) in sicht.items():pv.quick(base+x.N,out+k+'.png',c,l,f,w,h,ss)
def loecher(x):
    import moped_preview as pv
    r=[q for q in pv.rueckseiten(serie(x.M,(x.t['slot'],))+x.N,20,520) if q[1] in{n.name for n in x.N} and q[0]>.05];return r
def naehe(x,ohne=(),ab=2.):
    """steckt etwas im Moped? Anteil der Teilpunkte, die (Strahl nach vielen Richtungen) im Inneren geschlossener Serienflaechen liegen; dazu kleinster Abstand"""
    from scipy.spatial import cKDTree
    B=np.concatenate([d['V'] for n in serie(x.M,(x.t['slot'],)+tuple(ohne)) for d in n.surf]);A=np.concatenate([d['V'] for n in x.N for d in n.surf]);d,i=cKDTree(B).query(A);return d.min(),A[d<ab]
# ---------------------------------------------------------------- Bausteine
def drehteil(prof,ax,ort,m,n=40,r=.6,up=(0,0,1)):
    """Profil (Radius, Laenge) um eine Achse; Profil unten in der Mitte anfangen, nach aussen, dann hoch"""
    return P((lathe(prof,n,r).xf(aim(ax,up),ort),m,None))
def rohr(pts,r,m='edelstahl',n=20,fil=0,**k):return P((tube(V3(pts,float),r,n,fil=fil,**k),m,None))
def inbus(pos,d,n=5,**k):return bolt(n,typ='inbus',**k).xf(aim(d),V3(pos,float))
def lochkreis(R,n,r,a0=0,seg=14):return [circle(r,seg,(R*math.cos(a0+i*2*math.pi/n),R*math.sin(a0+i*2*math.pi/n))) for i in range(n)]
def rr(w,h,r,c=(0,0),step=26):return K.rrect(w,h,r,step)+V3(c,float)
def formblech(umriss,loecher,f,dick=1.4,teil=(6.,12.),rand=True,ds=6.):
    """gelochtes Blech/Folie auf einer beliebigen Flaeche: f(x,y,h)->(n,3) mit h = Hoehe ueber der Flaeche. teil = Kachelgroesse (x,y) in mm, so fein, wie die Flaeche gebogen ist"""
    from shapely.geometry import Polygon,box
    o=ccw(V3(umriss,float)[:,:2]);pg=Polygon(o,[V3(h)[:,:2] for h in loecher]).buffer(0);a0,b0=o.min(0);a1,b1=o.max(0);nx=max(1,int(math.ceil((a1-a0)/teil[0])));ny=max(1,int(math.ceil((b1-b0)/teil[1])));X=np.linspace(a0,a1,nx+1);Y=np.linspace(b0,b1,ny+1);fl=[]
    for i in range(nx):
        s=pg.intersection(box(X[i],b0-1,X[i+1],b1+1))
        if s.is_empty:continue
        for j in range(ny):
            g=s.intersection(box(X[i],Y[j],X[i+1],Y[j+1]))
            for q in(g.geoms if hasattr(g,'geoms') else [g]):
                if q.geom_type=='Polygon' and q.area>.05:
                    a=ccw(V3(q.exterior.coords)[:-1]);ho=[V3(h.coords)[:-1] for h in q.interiors];fl.append(cap(a,dick,True,ho))
                    if rand:fl.append(cap(a,0,False,ho))
    if rand:
        P_=[pg] if pg.geom_type=='Polygon' else list(pg.geoms)
        for q in P_:
            for k,c in enumerate([q.exterior]+list(q.interiors)):
                a=ccw(V3(c.coords)[:-1]);a=a if k==0 else a[::-1];a=np.concatenate([a,a[:1]]);m=[]
                for i in range(len(a)-1):
                    n=max(1,int(np.linalg.norm(a[i+1]-a[i])/ds));m+=[a[i]+(a[i+1]-a[i])*t/n for t in range(n)]
                m=V3(m+[m[0]]);fl.append(grid(np.stack([np.c_[m,np.zeros(len(m))],np.c_[m,np.full(len(m),dick)]],1),False,False))
    g=join(fl);V=f(*g.V.T);T=g.T
    e=.01;p=g.V[:1].copy();q0=f(*p.T)[0];ax=f(p[:,0]+e,p[:,1],p[:,2])[0]-q0;ay=f(p[:,0],p[:,1]+e,p[:,2])[0]-q0;az=f(p[:,0],p[:,1],p[:,2]+e)[0]-q0
    return Geo(V,T if np.dot(np.cross(ax,ay),az)>0 else T[:,::-1])

def seite(o,x0,x1,m='schwarz',bev=.8,r=0,h=(),b=None,k=2):
    """Platte aus einem Umriss (y,z) zwischen x0 und x1"""
    o=ccw(V3(o,float));o=fillet(o,r,20,True) if np.any(r) else o;return P((ext(o,x0,x1,min(bev,abs(x1-x0)*.42),h,k=k).xf(YZ),m,b))

FARBEN=dict(jet=dict(lack=((.75,.73,.68),0,.2,1),lack2=((.012,.012,.014),0,.12,1),felge=((.78,.78,.75),0,.28,.5)),r125=dict(lack=((.028,.012,.36),.35,.22,1),lack2=((.62,.29,.03),.8,.3,.5),felge=((.02,.01,.28),.3,.3,.5)),ninja=dict(lack=((.10,.105,.11),.4,.25,1),lack2=((.02,.021,.023),0,.3,.6),felge=((.02,.02,.021),0,.3,.5)))
def achse(a,e,aussen=(1,0,0)):
    """Rahmen eines Topfes: Spalten = (aussen, oben, Richtung a->e), dazu Laenge"""
    a,e=V3(a,float),V3(e,float);d=unit(e-a);o=unit(V3(aussen,float)-d*(V3(aussen,float)@d));return np.stack([o,np.cross(d,o),d],1),d,float(np.linalg.norm(e-a))

def mantel(ring,Z,M=None,o=(0,0,0)):
    """Mantel aus Ringen ring(k,z)->(n,3) (gegen den Uhrzeiger um +z), Z = [(k,z)..] von unten nach oben aussen; Normale nach aussen"""
    g=grid(np.stack([ring(max(k,1e-3),z) for k,z in Z]),False,True).flip();return g if M is None else g.xf(M,V3(o,float))
def wort(p,a,d,R,s,text,h,m='dekorw',oben=.34,tiefe=.4,font=FB,links=False):
    """Schriftzug rund um einen Topf (Anfang a, Richtung d), Mitte bei s, von rechts (links=True: von links) lesbar"""
    d=V3(d,float);sg=-1. if links else 1.;r=d if d[1]*sg>0 else -d;n=V3([sg,0,oben]);n=unit(n-d*(n@d));o=np.cross(n,r)
    g=text_geo(text,font,h,tiefe,1.,0,False,seg=3);x,y,z=g.V.T;x=x-(x.min()+x.max())/2;y=y-(y.min()+y.max())/2;w=y/R
    p.add(Geo(V3(a,float)+d*s+r*x[:,None]+(n*np.cos(w)[:,None]+o*np.sin(w)[:,None])*(R+.05+z)[:,None],g.T),m,.02)
def raupe(b,s,r,k=1.):
    """geschuppte Rundnaht, sparsam vernetzt"""
    n=max(14,min(34,int(round(2*math.pi*r/7.5))))*2;a=np.arange(n+1)*2*math.pi/n;R=np.where(np.arange(n+1)%2,1.1,1.8)*k;return tube(np.stack([r*np.cos(a),r*np.sin(a),0*a],1),R,4,caps=None,exakt=True).xf(b.M(s),b.p(s))

EINTRAG={}                                                                             # Teile ohne eigenes Netz: id -> Tabelleneintrag
def ohne_netz(slot,id_,bikes,**k):EINTRAG[id_]=dict(slot=slot,bikes=[bikes] if isinstance(bikes,str) else list(bikes),**k)
