#!/usr/bin/env python3
"""ZWEITAKT - Bauteile fuer Gebaeude: Fenster, Tueren, Tore, Balkone, Dachziegel-Kanten, Solarmodule ...
Aufruf:  python3 blender/fenster.py teile     -> game/baked/bld_raw/teile.bin + teile.json  (Geometrie mit 3 Detailstufen)
         python3 blender/fenster.py raeume    -> game/baked/bld_raw/raeume.png  (8 Innenraeume, Blender Cycles, fuer Interior-Mapping)

Alle Teile sind 'dehnbar' (9-Slice): Jeder Punkt = Nennlage (bei 1 m x 1 m) + Anker (x -0.5..0.5, y 0..1). Der Shader schiebt
  p.xy += anker * (groesse - 1). Rahmenbreiten bleiben so bei jeder Fenstergroesse gleich.
Achsen (Teil-Raum): x = rechts (von aussen gesehen), y = hoch, z = nach aussen. Ursprung = Oeffnung unten Mitte, Wandflaeche z = 0.
Punktdaten: Lage, Normale, Anker (UV), CUSTOM0 = (Material, Gruppe, Schieber, AO).
  Gruppe 0 = immer; 1..15 = nur wenn Bit gesetzt; 17..31 = nur wenn Bit (g-16) NICHT gesetzt."""
import sys,os,json,math,numpy as np
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));RAW=ROOT+'/game/baked/bld_raw';os.makedirs(RAW,exist_ok=True)
# --- Materialnummern (muessen zu game/shaders/bld_teil.gdshader passen)
PUTZ,RAHMEN,GLAS,BANK,ROLLO,LADEN,METALL,TUER,BRETT,STEIN,DUNKEL,TOR,ZIEGEL,SOLAR,LAMPE,GLASFERN,SCHILD,BLECH,BETON,TORGLAS,MARKISE,HAUBE=range(22)
class V:
    """Lage auf einer Achse: Versatz + Anker"""
    __slots__=('p','a')
    def __init__(s,p,a):s.p,s.a=p,a
    def __add__(s,d):return V(s.p+d,s.a)
    def __sub__(s,d):return V(s.p-d,s.a)
def F(t,o=0.):return V((t-.5)+o,t-.5)      # Bruchteil der Breite (0 = links, 1 = rechts)
def L(o=0.):return F(0,o)
def R(o=0.):return F(1,-o)
def Y(t,o=0.):return V(t+o,t)              # Bruchteil der Hoehe
def U(o=0.):return Y(0,o)
def O(o=0.):return Y(1,-o)
def C(o=0.):return V(o,0)                  # Mitte
class Teil:
    def __init__(s,name):s.name=name;s.P=[];s.N=[];s.A=[];s.C=[];s.lod=[];s.I=[];s.edge=[]
    def stufe(s,edge):s.lod.append(s.I);s.edge.append(edge);s.I=[]      # beendet eine Detailstufe
    def v(s,p,n,a,m,g=0,k=0,ao=1.):
        s.P.append(p);s.N.append(n);s.A.append(a);s.C.append((m,g,int(round(k*255)),int(round(ao*255))));return len(s.P)-1
    def quad(s,pts,n,m,g=0,k=(0,0,0,0),ao=(1,1,1,1)):
        """pts: 4x (V,V,z) gegen den Uhrzeigersinn von vorn"""
        if not hasattr(ao,'__len__'):ao=(ao,)*4
        if not hasattr(k,'__len__'):k=(k,)*4
        i=[s.v((x.p,y.p,z),n,(x.a,y.a),m,g,kk,a) for (x,y,z),kk,a in zip(pts,k,ao)];s.I+=[i[0],i[1],i[2],i[0],i[2],i[3]]
    def front(s,x0,x1,y0,y1,z,m,g=0,k=(0,0),ao=1.):
        s.quad([(x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)],(0,0,1),m,g,(k[0],k[0],k[1],k[1]),ao)
    def box(s,x0,x1,y0,y1,z0,z1,m,g=0,b=.004,k=(0,0),ao=1.,back=False,skip=''):
        """Quader mit 1-Segment-Fase und gewichteten Normalen (24 Punkte) - wirkt gerundet. skip: weggelassene Seiten aus 'lrud'"""
        X=(x0,x1);YY=(y0,y1);Z=(z0,z1)
        if b<=0:
            F6=[('f',[(0,0,1),(1,0,1),(1,1,1),(0,1,1)],(0,0,1)),('l',[(0,0,0),(0,0,1),(0,1,1),(0,1,0)],(-1,0,0)),('r',[(1,0,1),(1,0,0),(1,1,0),(1,1,1)],(1,0,0)),('u',[(0,1,1),(1,1,1),(1,1,0),(0,1,0)],(0,1,0)),('d',[(0,0,0),(1,0,0),(1,0,1),(0,0,1)],(0,-1,0))]
            if back:F6.append(('b',[(1,0,0),(0,0,0),(0,1,0),(1,1,0)],(0,0,-1)))
            for c,q,n in F6:
                if c in skip:continue
                s.quad([(X[i],YY[j],Z[l]) for i,j,l in q],n,m,g,tuple(k[j] for i,j,l in q),ao)
            return
        id_={}
        for i in(0,1):
            for j in(0,1):
                for l in(0,1):
                    for ax in(0,1,2):
                        if ax==2 and l==0 and not back:continue
                        n=[0,0,0];n[ax]=1 if (i,j,l)[ax] else -1
                        o=[b if (i,j,l)[q]==0 else -b for q in range(3)];o[ax]=0
                        id_[i,j,l,ax]=s.v((X[i].p+o[0],YY[j].p+o[1],Z[l]+o[2]),n,(X[i].a,YY[j].a),m,g,k[j],ao)
        def tri(*q):s.I+=list(q)
        def face(ax,sg):
            o=[(0,0),(1,0),(1,1),(0,1)] if sg else [(0,0),(0,1),(1,1),(1,0)]
            q=[]
            for a,c in o:
                t=[0,0,0];t[ax]=sg;t[(ax+1)%3]=a;t[(ax+2)%3]=c;q.append(id_[t[0],t[1],t[2],ax])
            tri(q[0],q[1],q[2]);tri(q[0],q[2],q[3])
        names={(0,0):'l',(0,1):'r',(1,1):'u',(1,0):'d'}
        for ax in(0,1):
            for sg in(0,1):
                if names[ax,sg] not in skip:face(ax,sg)
        face(2,1)
        if back:face(2,0)
        # Fasen (nur vordere Kanten + senkrechte Kanten)
        def strip(a,b_,c,d,want):
            P=[np.array(s.P[q]) for q in(a,b_,c)];n=np.cross(P[1]-P[0],P[2]-P[0])
            if n@np.array(want,float)<0:tri(a,c,b_);tri(a,d,c)
            else:tri(a,b_,c);tri(a,c,d)
        for i in(0,1):strip(id_[i,0,1,0],id_[i,1,1,0],id_[i,1,1,2],id_[i,0,1,2],(1 if i else -1,0,1))
        for j in(0,1):strip(id_[0,j,1,1],id_[1,j,1,1],id_[1,j,1,2],id_[0,j,1,2],(0,1 if j else -1,1))
        for i in(0,1):
            for j in(0,1):strip(id_[i,j,0,0],id_[i,j,1,0],id_[i,j,1,1],id_[i,j,0,1],(1 if i else -1,1 if j else -1,0))
    def rahmen(s,x0,x1,y0,y1,w,z0,z1,m,g=0,b=.004,wb=None,wt=None):
        """Rahmen aus 4 Leisten"""
        wb=w if wb is None else wb;wt=w if wt is None else wt
        s.box(x0,x0+w,y0,y1,z0,z1,m,g,b,skip='ud');s.box(x1-w,x1,y0,y1,z0,z1,m,g,b,skip='ud')
        if wb>0:s.box(x0+w,x1-w,y0,y0+wb,z0,z1,m,g,b,skip='lr')
        s.box(x0+w,x1-w,y1-wt,y1,z0,z1,m,g,b,skip='lr')
    def laibung(s,t,m=PUTZ,g=0,unten=True,ao=.55):
        a=(1,ao,ao,1)
        s.quad([(L(),U(),0),(L(),U(),-t),(L(),O(),-t),(L(),O(),0)],(1,0,0),m,g,0,(1,ao,ao*.8,.8))
        s.quad([(R(),U(),-t),(R(),U(),0),(R(),O(),0),(R(),O(),-t)],(-1,0,0),m,g,0,(ao,1,.8,ao*.8))
        s.quad([(L(),O(),-t),(R(),O(),-t),(R(),O(),0),(L(),O(),0)],(0,-1,0),m,g,0,(ao*.7,ao*.7,.75,.75))
        if unten:s.quad([(L(),U(),0),(R(),U(),0),(R(),U(),-t),(L(),U(),-t)],(0,1,0),m,g,0,(1,1,ao,ao))
    def zyl(s,p0,p1,r,m,g=0,n=8,ao=1.,anc0=(0,0),anc1=(0,0),cap=True):
        """Zylinder zwischen zwei Punkten (Nennlage) mit Ankern je Ende"""
        p0=np.array(p0,float);p1=np.array(p1,float);d=p1-p0;d/=np.linalg.norm(d);h=np.array([0,0,1.]) if abs(d[2])<.9 else np.array([1.,0,0]);e=np.cross(h,d);e/=np.linalg.norm(e);f=np.cross(d,e)
        A=[];B=[]
        for i in range(n):
            t=2*math.pi*i/n;q=e*math.cos(t)+f*math.sin(t);A.append(s.v(tuple(p0+q*r),tuple(q),anc0,m,g,0,ao));B.append(s.v(tuple(p1+q*r),tuple(q),anc1,m,g,0,ao))
        for i in range(n):
            j=(i+1)%n;s.I+=[A[i],A[j],B[j],A[i],B[j],B[i]]
        if cap:
            for P,sg,an,E_ in((p1,1,anc1,B),(p0,-1,anc0,A)):
                c=[s.v(s.P[q],tuple(d*sg),an,m,g,0,ao) for q in E_]
                for i in range(1,n-1):s.I+=[c[0],c[i],c[i+1]] if sg>0 else [c[0],c[i+1],c[i]]
    def netz(s,G,m,g=0,ao=None,flip=False,anc=None):
        """Gitter G[zeile][spalte]=(x,y,z), glatte Normalen"""
        G=np.array(G,float);h,w=G.shape[:2];du=np.gradient(G,axis=1);dv=np.gradient(G,axis=0);n=np.cross(du,dv);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9
        if flip:n=-n
        o=len(s.P)
        for i in range(h):
            for j in range(w):s.v(tuple(G[i,j]),tuple(n[i,j]),anc[i][j] if anc else (0,0),m,g,0,1. if ao is None else ao[i][j])
        for i in range(h-1):
            for j in range(w-1):
                a,b,c,d=o+i*w+j,o+i*w+j+1,o+(i+1)*w+j+1,o+(i+1)*w+j
                s.I+=[a,c,b,a,d,c] if flip else [a,b,c,a,c,d]
TEILE=[]
def neu(n):t=Teil(n);TEILE.append(t);return t
E14,E45,E90=.018,.055,.12   # Kantenlaengen fuer LOD-Wechsel (grob: 14 m, 45 m, 95 m)

def fenster():
    # Bits: 1 zweifluegelig, 2 Sprossen, 3 Rollladen, 4 Klapplaeden, 5 Fasche/Gewaende, 6 ohne Bank (Fenstertuer), 7 Oberlicht-Kaempfer
    t=neu('fenster');RT=.20
    t.laibung(RT,unten=False)
    t.quad([(L(),U(),-.12),(R(),U(),-.12),(R(),U(),-RT),(L(),U(),-RT)],(0,1,0),BANK,0,0,.5)
    # Fensterbank: Alublech mit Gefaelle, Tropfkante, Seitenteile
    g=17+5
    t.quad([(L(-.035),U(-.004),.045),(R(-.035),U(-.004),.045),(R(-.035),U(.022),-.135),(L(-.035),U(.022),-.135)],(0,.99,.14),BANK,g,0,(1,1,.6,.6))
    t.quad([(L(-.035),U(-.036),.045),(R(-.035),U(-.036),.045),(R(-.035),U(-.004),.045),(L(-.035),U(-.004),.045)],(0,.1,1),BANK,g)
    t.quad([(L(-.035),U(-.036),0),(R(-.035),U(-.036),0),(R(-.035),U(-.036),.045),(L(-.035),U(-.036),.045)],(0,-1,0),BANK,g,0,.45)
    for x,n in((L(-.035),-1),(R(-.035),1)):
        q=[(x,U(-.036),0),(x,U(-.036),.046),(x,U(.012),.046),(x,U(.03),0)]
        t.quad(q if n<0 else q[::-1],(n,0,0),BANK,g)
    t.box(L(),R(),U(-.02),U(.0),-.10,.02,STEIN,6,0,skip='lr')
    # Blendrahmen
    t.rahmen(L(),R(),U(.012),O(),.062,-RT,-.125,RAHMEN,0,.005)
    # Fluegel 1-teilig
    a,b_=.045,.068
    t.rahmen(L(a),R(a),U(a+.012),O(a),b_,-.19,-.108,RAHMEN,17,.006)
    t.front(L(a+b_-.004),R(a+b_-.004),U(a+b_+.008),O(a+b_-.004),-.142,GLAS,17)
    # Fluegel 2-teilig + Stulp
    t.rahmen(L(a),F(.5,-.002),U(a+.012),O(a),b_,-.19,-.108,RAHMEN,1,.006);t.rahmen(F(.5,.002),R(a),U(a+.012),O(a),b_,-.19,-.108,RAHMEN,1,.006)
    t.box(F(.5,-.022),F(.5,.022),U(a+.012),O(a),-.12,-.096,RAHMEN,1,.004,skip='ud')
    t.front(L(a+b_-.004),F(.5,-b_+.004),U(a+b_+.008),O(a+b_-.004),-.142,GLAS,1);t.front(F(.5,b_-.004),R(a+b_-.004),U(a+b_+.008),O(a+b_-.004),-.142,GLAS,1)
    # Kaempfer (Oberlicht)
    t.box(L(a+b_-.01),R(a+b_-.01),Y(.72,-.05),Y(.72,.05),-.16,-.104,RAHMEN,7,.006,skip='lr')
    # Sprossen (je Fluegel 2 Querstaebe, bei einteiligen zusaetzlich Laengsstab)
    for y in(1/3,2/3):t.box(L(a+b_-.005),R(a+b_-.005),Y(y,-.013),Y(y,.013),-.142,-.124,RAHMEN,2,.004,skip='lr')
    # Rollladen: Kasten, Schienen, Panzer mit Endschiene
    t.box(L(),R(),O(.165),O(),-.18,-.035,ROLLO,3,.005,ao=.9);t.front(L(),R(),O(.176),O(.165),-.036,DUNKEL,3)
    for x0,x1 in((L(),L(.042)),(R(.042),R())):t.box(x0,x1,U(.02),O(.165),-.12,-.058,RAHMEN,3,.003,skip='ud')
    t.front(L(.042),R(.042),U(.05),O(.165),-.088,ROLLO,3,(1,0),.92);t.box(L(.042),R(.042),U(.022),U(.062),-.10,-.076,ROLLO,3,.003,(1,1),skip='lr')
    # Klapplaeden: Rahmen + zurueckgesetzte Lamellenflaeche, Ladenhalter
    for s_ in(-1,1):
        w=lambda f,o:(V(-.5-.5*f-.03-o,-.5-.5*f) if s_<0 else V(.5+.5*f+.03+o,.5+.5*f))
        i0,i1=(w(1,-.05),w(0,0)) if s_<0 else (w(0,0),w(1,-.05))
        t.rahmen(i0,i1,U(-.015),O(-.015),.075,.022,.062,LADEN,4,.004);t.front(i0+.075,i1-.075,U(.05),O(.05),.042,LADEN,4,ao=.8)
        t.box(i0+.07,i1-.07,Y(.5,-.035),Y(.5,.035),.03,.060,LADEN,4,.004,skip='lr')
        t.quad([(i0,U(-.015),0),(i0,U(-.015),.03),(i0,O(-.015),.03),(i0,O(-.015),0)],(-1,0,0),DUNKEL,4);t.quad([(i1,U(-.015),.03),(i1,U(-.015),0),(i1,O(-.015),0),(i1,O(-.015),.03)],(1,0,0),DUNKEL,4)
    # Fasche / Sandsteingewaende
    fw=.13
    t.box(L(-fw),L(),U(-.02),O(-fw),-.01,.018,STEIN,5,.004,skip='d');t.box(R(),R(-fw),U(-.02),O(-fw),-.01,.018,STEIN,5,.004,skip='d')
    t.box(L(),R(),O(),O(-fw),-.01,.018,STEIN,5,.004,skip='lr')
    t.stufe(0)
    # --- Stufe 1: Rahmen zeichnet der Shader (GLASFERN)
    t.laibung(.13,unten=False);t.front(L(),R(),U(.012),O(),-.13,GLASFERN)
    t.quad([(L(-.035),U(-.004),.045),(R(-.035),U(-.004),.045),(R(-.035),U(.022),-.135),(L(-.035),U(.022),-.135)],(0,.99,.14),BANK,g,0,(1,1,.6,.6));t.front(L(-.035),R(-.035),U(-.036),U(-.004),.045,BANK,g)
    t.front(L(),R(),O(.165),O(),-.035,ROLLO,3);t.quad([(L(),O(.165),-.13),(R(),O(.165),-.13),(R(),O(.165),-.035),(L(),O(.165),-.035)],(0,-1,0),DUNKEL,3)
    t.front(L(.042),R(.042),U(.022),O(.165),-.088,ROLLO,3,(1,0),.92)
    for s_ in(-1,1):
        w=lambda f,o:(V(-.5-.5*f-.03-o,-.5-.5*f) if s_<0 else V(.5+.5*f+.03+o,.5+.5*f))
        i0,i1=(w(1,-.05),w(0,0)) if s_<0 else (w(0,0),w(1,-.05));t.box(i0,i1,U(-.015),O(-.015),0,.06,LADEN,4,0,skip='')
    t.front(L(-fw),L(),U(-.02),O(-fw),.018,STEIN,5);t.front(R(),R(-fw),U(-.02),O(-fw),.018,STEIN,5);t.front(L(),R(),O(),O(-fw),.018,STEIN,5)
    t.stufe(E14)
    t.laibung(.13,unten=False);t.front(L(),R(),U(),O(),-.13,GLASFERN);t.front(L(-.035),R(-.035),U(-.036),U(-.004),.045,BANK,g)
    t.front(L(.0),R(.0),U(.022),O(.0),-.088,ROLLO,3,(1,0),.92)
    for s_ in(-1,1):
        w=lambda f,o:(V(-.5-.5*f-.03-o,-.5-.5*f) if s_<0 else V(.5+.5*f+.03+o,.5+.5*f))
        i0,i1=(w(1,-.05),w(0,0)) if s_<0 else (w(0,0),w(1,-.05));t.front(i0,i1,U(-.015),O(-.015),.06,LADEN,4)
    t.stufe(E45)

def haustuer():
    # Bits: 1 Seitenteil Glas (rechts), 2 Glasausschnitt schmal, 3 drei Quadrate, 4 Stein-/Putzgewaende, 5 Vordach Glas, 6 Vordach Holz/Ziegel, 7 Oberlicht
    t=neu('haustuer');T=.20
    def leaf(x0,x1,lod):
        b=.005 if lod==0 else 0
        t.rahmen(L(),R(),U(),O(),.07,-T,-.13,RAHMEN,0,b,wb=0)
        t.box(x0,x1,U(.012),O(.066),-.175,-.115,TUER,0,b)
    t.laibung(T,unten=False);t.box(L(-.02),R(-.02),U(-.03),U(.005),-T,.02,STEIN,0,.004,skip='')
    t.rahmen(L(),R(),U(),O(),.07,-T,-.13,RAHMEN,0,.005,wb=0)
    for g,x1 in((17,R(.066)),(1,F(.66,0))):
        x0=L(.066);t.box(x0,x1,U(.012),O(.066),-.178,-.112,TUER,g,.006)
        # Stossgriff Edelstahl + Schloss
        hx=x1.p-.10;ha=x1.a
        t.zyl((hx,.55,-.055),(hx,1.55,-.055),.014,METALL,g,8,anc0=(ha,0),anc1=(ha,0))
        for yy in(.70,1.40):t.zyl((hx,yy,-.112),(hx,yy,-.055),.009,METALL,g,6,anc0=(ha,0),anc1=(ha,0),cap=False)
        t.zyl((hx+.045,1.03,-.112),(hx+.045,1.03,-.10),.026,METALL,g,10,anc0=(ha,0),anc1=(ha,0))
        # Glasausschnitte
        for gg,rects in((2,[(.22,.32,.35,1.85)]),(3,[(.18,.42,.55,.79),(.18,.42,.99,1.23),(.18,.42,1.43,1.67)])):
            pass
    # Glas in der Tuer: eigene Gruppen (unabhaengig vom Seitenteil, links angeschlagen)
    def glasl(g,xa,xb,ya,yb):
        t.rahmen(L(xa-.02),L(xb+.02),U(ya-.02),U(yb+.02),.02,-.113,-.104,METALL,g,.002);t.front(L(xa),L(xb),U(ya),U(yb),-.1115,GLAS,g)
    glasl(2,.20,.34,.35,1.85)
    for y in(.55,.98,1.41):glasl(3,.20,.44,y,y+.24)
    # Seitenteil
    t.box(F(.66,0),F(.66,.05),U(),O(.066),-.178,-.12,RAHMEN,1,.005,skip='ud');t.front(F(.66,.05),R(.066),U(.09),O(.066),-.15,GLAS,1);t.box(F(.66,.05),R(.066),U(),U(.09),-.178,-.12,RAHMEN,1,.005,skip='lr')
    fw=.14
    t.box(L(-fw),L(),U(-.03),O(-fw),-.01,.022,STEIN,4,.004,skip='d');t.box(R(),R(-fw),U(-.03),O(-fw),-.01,.022,STEIN,4,.004,skip='d');t.box(L(),R(),O(),O(-fw),-.01,.022,STEIN,4,.004,skip='lr')
    # Vordach Glas auf Edelstahlhaltern
    t.box(L(-.35),R(-.35),O(-.34),O(-.325),0,1.05,GLASFERN if False else METALL,31,.0) if False else None
    t.quad([(L(-.35),O(-.30),1.05),(R(-.35),O(-.30),1.05),(R(-.35),O(-.40),.02),(L(-.35),O(-.40),.02)],(0,.99,.1),TORGLAS,5);t.quad([(L(-.35),O(-.385),.02),(R(-.35),O(-.385),.02),(R(-.35),O(-.285),1.05),(L(-.35),O(-.285),1.05)],(0,-.99,-.1),TORGLAS,5)
    t.box(L(-.35),R(-.35),O(-.30),O(-.284),1.04,1.05,METALL,5,0,back=True)
    for x in(L(-.12),R(-.12)):
        t.zyl((x.p,1.80-.1,.0),(x.p,1.30,.95),.011,METALL,5,6,anc0=(x.a,1),anc1=(x.a,1));t.zyl((x.p,1.375,.0),(x.p,1.27,1.02),.013,METALL,5,6,anc0=(x.a,1),anc1=(x.a,1))
    # Vordach Holz mit Ziegeln
    y0=.30
    t.quad([(L(-.5),O(-y0),1.15),(R(-.5),O(-y0),1.15),(R(-.5),O(-y0-.55),.0),(L(-.5),O(-y0-.55),.0)],(0,.9,.43),ZIEGEL,6);t.box(L(-.5),R(-.5),O(-y0+.10),O(-y0),1.11,1.15,BRETT,6,.004)
    t.quad([(L(-.5),O(-y0-.47),.0),(R(-.5),O(-y0-.47),.0),(R(-.5),O(-y0+.08),1.13),(L(-.5),O(-y0+.08),1.13)],(0,-.9,-.43),BRETT,6,0,.6)
    for x,n in((L(-.5),-1),(R(-.5),1)):
        q=[(x,O(-y0+.10),1.15),(x,O(-y0),1.15),(x,O(-y0-.55),0),(x,O(-y0-.45),0)];t.quad(q if n>0 else q[::-1],(n,0,0),BRETT,6)
    for x in(L(-.32),R(-.32)):
        t.box(x-.05,x+.05,O(.45),O(-y0+.10),.0,.10,BRETT,6,.004);t.box(x-.05,x+.05,O(-y0+.20),O(-y0+.10),.0,1.05,BRETT,6,.004,skip='u')
        t.quad([(x-.045,O(.42),.10),(x+.045,O(.42),.10),(x+.045,O(-y0+.2),.85),(x-.045,O(-y0+.2),.85)],(0,-.75,.65),BRETT,6);t.quad([(x+.045,O(.32),.10),(x-.045,O(.32),.10),(x-.045,O(-y0+.12),.85),(x+.045,O(-y0+.12),.85)],(0,.75,-.65),BRETT,6,0,.6)
        for o,n in((-.045,-1),(.045,1)):
            q=[(x+o,O(.42),.10),(x+o,O(-y0+.2),.85),(x+o,O(-y0+.1),.85),(x+o,O(.32),.10)];t.quad(q if n<0 else q[::-1],(n,0,0),BRETT,6)
    # Aussenlampe + Klingel/Briefkasten
    t.box(R(-.34),R(-.42),U(1.75),U(1.95),0,.09,LAMPE,0,.012);t.box(R(-.33),R(-.43),U(1.95),U(1.965),0,.10,METALL,0,.003);t.box(R(-.33),R(-.43),U(1.735),U(1.75),0,.10,METALL,0,.003)
    t.box(R(-.24),R(-.54),U(1.02),U(1.38),0,.10,METALL,0,.004);t.front(R(-.26),R(-.52),U(1.30),U(1.345),.101,DUNKEL);t.box(R(-.34),R(-.42),U(1.46),U(1.60),0,.015,METALL,0,.002)
    t.stufe(0)
    t.laibung(.13,unten=False);t.front(L(),R(),U(),O(),-.13,RAHMEN);t.front(L(.066),R(.066),U(.012),O(.066),-.125,TUER,17);t.front(L(.066),F(.66,0),U(.012),O(.066),-.125,TUER,1);t.front(F(.66,.05),R(.066),U(.09),O(.066),-.125,GLAS,1)
    t.front(L(.20),L(.34),U(.35),U(1.85),-.12,GLAS,2)
    for y in(.55,.98,1.41):t.front(L(.20),L(.44),U(y),U(y+.24),-.12,GLAS,3)
    t.front(L(-fw),L(),U(-.03),O(-fw),.022,STEIN,4);t.front(R(),R(-fw),U(-.03),O(-fw),.022,STEIN,4);t.front(L(),R(),O(),O(-fw),.022,STEIN,4)
    t.quad([(L(-.35),O(-.30),1.05),(R(-.35),O(-.30),1.05),(R(-.35),O(-.40),.02),(L(-.35),O(-.40),.02)],(0,.99,.1),TORGLAS,5);t.quad([(L(-.35),O(-.385),.02),(R(-.35),O(-.385),.02),(R(-.35),O(-.285),1.05),(L(-.35),O(-.285),1.05)],(0,-.99,-.1),TORGLAS,5)
    t.quad([(L(-.5),O(-y0),1.15),(R(-.5),O(-y0),1.15),(R(-.5),O(-y0-.55),.0),(L(-.5),O(-y0-.55),.0)],(0,.9,.43),ZIEGEL,6);t.front(L(-.5),R(-.5),O(-y0+.10),O(-y0),1.15,BRETT,6)
    t.quad([(L(-.5),O(-y0-.47),.0),(R(-.5),O(-y0-.47),.0),(R(-.5),O(-y0+.08),1.13),(L(-.5),O(-y0+.08),1.13)],(0,-.9,-.43),BRETT,6,0,.6)
    for x,n in((L(-.5),-1),(R(-.5),1)):
        q=[(x,O(-y0+.10),1.15),(x,O(-y0),1.15),(x,O(-y0-.55),0),(x,O(-y0-.45),0)];t.quad(q if n>0 else q[::-1],(n,0,0),BRETT,6)
    t.box(R(-.34),R(-.42),U(1.75),U(1.95),0,.09,LAMPE,0,0);t.box(R(-.24),R(-.54),U(1.02),U(1.38),0,.10,METALL,0,0)
    t.stufe(E14)
    t.laibung(.13,unten=False);t.front(L(),R(),U(),O(),-.13,TUER);t.front(F(.66,.05),R(.066),U(.09),O(.066),-.125,GLAS,1)
    t.quad([(L(-.5),O(-y0),1.15),(R(-.5),O(-y0),1.15),(R(-.5),O(-y0-.55),.0),(L(-.5),O(-y0-.55),.0)],(0,.9,.43),ZIEGEL,6);t.front(L(-.5),R(-.5),O(-y0+.10),O(-y0),1.15,BRETT,6)
    t.stufe(E45)

def alttuer():
    # Altstadt: zweifluegelige Kassettentuer mit Oberlicht im Sandsteingewaende. Bits: 1 Oberlicht-Sprossen, 4 Gewaende
    t=neu('alttuer');T=.24;fw=.17
    for lod in(0,1):
        b=.006 if lod==0 else 0
        t.laibung(T,STEIN,unten=False)
        t.box(L(-.04),R(-.04),U(-.04),U(.0),-T,.05,STEIN,0,b)
        t.box(L(-fw),L(),U(-.04),O(),-.01,.035,STEIN,4,b*1.5,skip='');t.box(R(),R(-fw),U(-.04),O(),-.01,.035,STEIN,4,b*1.5)
        t.box(L(-fw-.03),R(-fw-.03),O(),O(-.2),-.01,.05,STEIN,4,b*2)
        if lod==0:t.box(C(-.10),C(.10),O(.03),O(-.24),-.01,.075,STEIN,4,.012)
        t.rahmen(L(),R(),U(),O(),.06,-T,-.15,TUER,0,b,wb=0)
        t.box(L(.055),R(.055),O(.46),O(.38),-.21,-.13,TUER,0,b,skip='lr')
        t.front(L(.06),R(.06),O(.38),O(.06),-.18,GLAS)
        if lod==0:
            for x in(.25,.5,.75):t.box(F(x,-.012),F(x,.012),O(.38),O(.06),-.18,-.16,TUER,0,.003,skip='ud')
        for x0,x1 in((L(.055),F(.5,-.002)),(F(.5,.002),R(.055))):
            t.box(x0,x1,U(.01),O(.46),-.21,-.155,TUER,0,b)
            if lod==0:
                for ya,yb in((.14,.62),(.74,1.34),(1.46,1.58)):
                    # Kassette: Profilrahmen + erhabene Fuellung
                    t.rahmen(x0+.09,x1-.09,U(ya),U(yb) if yb<1.5 else O(.56),.022,-.157,-.143,TUER,0,.006);t.box(x0+.135,x1-.135,U(ya+.045),U(yb-.045) if yb<1.5 else O(.60),-.157,-.147,TUER,0,.008)
        if lod==0:
            t.box(F(.5,-.03),F(.5,.03),U(.01),O(.46),-.16,-.138,TUER,0,.006,skip='ud')
            t.zyl((.075,1.02,-.155),(.075,1.02,-.09),.011,METALL,0,8);t.zyl((.075,1.02,-.095),(.19,1.02,-.095),.010,METALL,0,8);t.box(C(.05),C(.10),U(.90),U(1.12),-.157,-.148,METALL,0,.003)
            t.box(R(-.34),R(-.44),U(1.85),U(2.08),.0,.12,LAMPE,0,.012);t.box(R(-.32),R(-.46),U(2.08),U(2.11),0,.14,METALL,0,.006);t.box(R(-.28),R(-.54),U(1.05),U(1.40),0,.10,METALL,0,.004)
            t.stufe(0)
        else:
            t.box(R(-.34),R(-.44),U(1.85),U(2.08),.0,.12,LAMPE,0,0);t.box(R(-.28),R(-.54),U(1.05),U(1.40),0,.10,METALL,0,0);t.stufe(E14)
    t.laibung(.15,STEIN,unten=False);t.front(L(),R(),U(),O(.42),-.15,TUER);t.front(L(),R(),O(.42),O(),-.15,GLAS);t.front(L(-fw),L(),U(-.04),O(),.035,STEIN,4);t.front(R(),R(-fw),U(-.04),O(),.035,STEIN,4);t.front(L(-fw),R(-fw),O(),O(-.2),.05,STEIN,4)
    t.stufe(E45)

def garagentor():
    # Bits: 1 Sektionaltor (Querfelder) sonst Schwingtor (senkrechte Sicken), 2 Fensterband
    t=neu('garagentor');T=.20
    for lod in(0,1):
        b=.006 if lod==0 else 0
        t.laibung(T,unten=False);t.quad([(L(),U(.002),0),(R(),U(.002),0),(R(),U(.002),-T),(L(),U(.002),-T)],(0,1,0),BETON,0,0,(1,1,.5,.5))
        t.rahmen(L(),R(),U(),O(),.05,-T,-.11,TOR,0,b,wb=0)
        if lod==0:
            for i in range(4):t.box(L(.045),R(.045),Y(i/4,.004 if i else .012),Y((i+1)/4,-.004 if i<3 else -.045),-.17,-.125,TOR,1,.008,skip='lr')
            t.front(L(.04),R(.04),U(),O(.04),-.15,DUNKEL,1);t.box(L(.045),R(.045),U(.02),O(.045),-.17,-.125,TOR,17,.008)
            t.zyl((0,.95,-.125),(0,.95,-.07),.012,METALL,17,8);t.zyl((-.07,.95,-.07),(.07,.95,-.07),.011,METALL,17,8);t.box(C(-.13),C(.13),U(.22),U(.25),-.126,-.095,METALL,1,.004)
            for i in range(4):
                x=(i+.5)/4;t.rahmen(F(x,-.19),F(x,.19),Y(.75,.13),Y(.75,.36),.03,-.126,-.112,TOR,2,.004);t.front(F(x,-.165),F(x,.165),Y(.75,.155),Y(.75,.335),-.12,GLAS,2)
            t.box(L(),R(),U(),U(.018),-.16,-.12,DUNKEL,0,.0,skip='lr');t.stufe(0)
        else:
            t.front(L(.045),R(.045),U(.015),O(.045),-.125,TOR);t.stufe(E14)
    t.laibung(.12,unten=False);t.front(L(),R(),U(),O(),-.12,TOR);t.stufe(E45)

def scheunentor():
    t=neu('scheunentor')
    for lod in(0,1):
        b=.006 if lod==0 else 0
        t.laibung(.16,STEIN,unten=False,ao=.5)
        t.quad([(L(),U(.0),0),(R(),U(.0),0),(R(),U(.0),-.2),(L(),U(.0),-.2)],(0,1,0),DUNKEL)
        for s_,x0,x1 in((-1,L(.01),F(.5,-.006)),(1,F(.5,.006),R(.01))):
            t.box(x0,x1,U(.05),O(.015),-.14,-.09,BRETT,0,b)
            if lod==0:
                for y in(Y(.12),Y(.5),Y(.88)):t.box(x0+.02,x1-.02,y-.07,y+.07,-.092,-.062,BRETT,0,.006)
                for y in(Y(.12),Y(.88)):   # Langbaender + Kloben
                    xa=(x0+.01) if s_<0 else (x1-.01);xb=V(xa.p+(.55*.5 if s_<0 else -.55*.5),xa.a*.4)
                    xl,xr=(xa,xb) if s_<0 else (xb,xa);t.box(xl,xr,y-.02,y+.02,-.063,-.054,DUNKEL,0,.003)
        if lod==0:t.zyl((.09,.98+.0,-.06),(.09,1.22,-.06),.012,DUNKEL,0,8);t.box(F(.5,-.04),F(.5,.04),U(.05),O(.015),-.092,-.074,BRETT,0,.005,skip='ud')
        for x0,x1 in((L(-.16),L()),(R(),R(-.16))):t.box(x0,x1,U(-.02),O(-.0),-.01,.03,BRETT if False else STEIN,4,b)
        t.box(L(-.25),R(-.25),O(),O(-.22),-.01,.04,BRETT,0,b)
        t.stufe(0 if lod==0 else E14)
    t.laibung(.09,STEIN,unten=False);t.front(L(),R(),U(),O(),-.09,BRETT);t.front(L(-.25),R(-.25),O(),O(-.22),.04,BRETT);t.stufe(E45)

def schaufenster():
    # Bits: 1 mit Tuer in der Mitte, 3 Markise, 4 Schildfeld darueber
    t=neu('schaufenster');T=.22
    for lod in(0,1):
        b=.005 if lod==0 else 0
        t.laibung(T,unten=False);t.quad([(L(),U(.0),0),(R(),U(.0),0),(R(),U(.0),-T),(L(),U(.0),-T)],(0,1,0),STEIN,0,0,(1,1,.5,.5))
        t.box(L(),R(),U(.0),U(.28),-T,-.07,STEIN,17,b,skip='lr')
        t.rahmen(L(),R(),U(.28),O(),.06,-T,-.12,RAHMEN,17,b);t.rahmen(L(),R(),U(.0),O(),.06,-T,-.12,RAHMEN,1,b)
        for g,yb in((17,U(.34)),(1,U(.06))):
            for i in range(3):t.front(F(i/3,.06 if i==0 else .03),F((i+1)/3,-.06 if i==2 else -.03),yb,O(.06),-.16,GLAS,g)
            for x in(1/3,2/3):t.box(F(x,-.03),F(x,.03),yb-.02,O(.05),-.2,-.118,RAHMEN,g,b,skip='ud')
        if lod==0:
            t.rahmen(F(1/3,.03),F(2/3,-.03),U(.02),O(.06),.09,-.175,-.11,RAHMEN,1,.005,wb=.12);t.zyl((-.02,.8,-.05),(-.02,1.5,-.05),.013,METALL,1,8,anc0=(.12,0),anc1=(.12,0))
        # Schildkasten / Blende
        t.box(L(-.12),R(-.12),O(-.06),O(-.62),.0,.10,SCHILD,4,b*1.5)
        # Markise: gespanntes Tuch mit Volant
        n=(0,.9,.43);t.quad([(L(-.1),O(.16),1.05),(R(-.1),O(.16),1.05),(R(-.1),O(-.35),.10),(L(-.1),O(-.35),.10)],n,MARKISE,3);t.quad([(L(-.1),O(-.34),.10),(R(-.1),O(-.34),.10),(R(-.1),O(.17),1.05),(L(-.1),O(.17),1.05)],(0,-.9,-.43),MARKISE,3,0,.7)
        t.front(L(-.1),R(-.1),O(.34),O(.16),1.05,MARKISE,3);t.quad([(R(-.1),O(.34),1.045),(L(-.1),O(.34),1.045),(L(-.1),O(.16),1.045),(R(-.1),O(.16),1.045)],(0,0,-1),MARKISE,3)
        t.box(L(-.12),R(-.12),O(-.33),O(-.47),0,.16,RAHMEN,3,b)
        t.stufe(0 if lod==0 else E14)
    t.laibung(.14,unten=False);t.front(L(),R(),U(),O(),-.14,GLAS);t.front(L(),R(),U(),U(.28),-.08,STEIN,17);t.front(L(-.12),R(-.12),O(-.06),O(-.62),.10,SCHILD,4)
    t.quad([(L(-.1),O(.16),1.05),(R(-.1),O(.16),1.05),(R(-.1),O(-.35),.10),(L(-.1),O(-.35),.10)],n,MARKISE,3);t.front(L(-.1),R(-.1),O(.34),O(.16),1.05,MARKISE,3);t.stufe(E45)

def industrietor():
    # Bits: 2 Fensterband
    t=neu('industrietor');T=.26
    for lod in(0,1):
        b=.006 if lod==0 else 0
        t.laibung(T,BLECH,unten=False);t.quad([(L(),U(.002),0),(R(),U(.002),0),(R(),U(.002),-T),(L(),U(.002),-T)],(0,1,0),BETON,0,0,(1,1,.5,.5))
        for x0,x1 in((L(-.12),L()),(R(),R(-.12))):t.box(x0,x1,U(-.05),O(-.12),0,.035,BLECH,0,b)
        t.box(L(),R(),O(),O(-.12),0,.035,BLECH,0,b,skip='lr')
        if lod==0:
            for i in range(6):t.box(L(.0),R(.0),Y(i/6,.004),Y((i+1)/6,-.004),-.2,-.13,TOR,0,.01,skip='lr')
            t.front(L(),R(),U(),O(),-.15,DUNKEL)
            for i in range(5):
                x=(i+.5)/5;t.rahmen(F(x,-.31),F(x,.31),Y(.5,-.22),Y(.5,.22),.04,-.131,-.118,DUNKEL,2,.006);t.front(F(x,-.27),F(x,.27),Y(.5,-.18),Y(.5,.18),-.125,GLAS,2)
            for x in(L(-.30),R(-.30)):t.box(x-.07,x+.07,U(-.05),U(.9),0,.20,LAMPE if False else SCHILD,0,.01)
            t.box(R(-.42),R(-.56),U(1.1),U(1.4),0,.08,METALL,0,.004);t.stufe(0)
        else:
            t.front(L(),R(),U(),O(),-.13,TOR);t.front(L(.2),R(.2),Y(.5,-.18),Y(.5,.18),-.125,GLAS,2);t.stufe(E14)
    t.laibung(.13,BLECH,unten=False);t.front(L(),R(),U(),O(),-.13,TOR);t.front(L(.2),R(.2),Y(.5,-.18),Y(.5,.18),-.125,GLAS,2);t.stufe(E45*1.6)

def dachfenster():
    # liegt auf der Dachflaeche: x = Trauf-Richtung, y = dachaufwaerts, z = Dachnormale. Bit 1: Aussenrollo zu
    t=neu('dachfenster')
    for lod in(0,1):
        b=.006 if lod==0 else 0
        # Eindeckrahmen (Blechschuerze)
        t.rahmen(L(-.14),R(-.14),U(-.24),O(-.16),.15,.0,.035,HAUBE,0,b,wb=.25,wt=.17)
        t.rahmen(L(),R(),U(),O(),.085,-.02,.095,HAUBE,0,b,wt=.13)
        t.front(L(.083),R(.083),U(.083),O(.128),.072,GLAS,17);t.front(L(.083),R(.083),U(.083),O(.128),.08,ROLLO,1)
        t.stufe(0 if lod==0 else E14)
    t.front(L(-.1),R(-.1),U(-.18),O(-.1),.05,HAUBE);t.front(L(.083),R(.083),U(.083),O(.128),.072,GLAS);t.stufe(E45)

def balkon():
    # Ursprung = Oberkante Platte an der Wand, x mittig. Hoehe egal. Bits: 1 Metallstaebe, 2 Platten, 3 Holzbretter, 4 Trennwand
    t=neu('balkon');D=1.55
    for lod in(0,1,2):
        b=.012 if lod==0 else 0
        if lod<2:
            t.box(L(),R(),U(-.17),U(0),0,D,BETON,0,b,skip='')
            for q in(L(.05),R(.05)):
                pass
        else:
            t.front(L(),R(),U(-.17),U(0),D,BETON);t.quad([(L(),U(-.17),0),(R(),U(-.17),0),(R(),U(-.17),D),(L(),U(-.17),D)],(0,-1,0),BETON,0,0,.6)
            t.quad([(L(),U(),D),(R(),U(),D),(R(),U(),0),(L(),U(),0)],(0,1,0),BETON,0,0,.8)
            for x,n in((L(),-1),(R(),1)):
                q=[(x,U(-.17),0),(x,U(-.17),D),(x,U(0),D),(x,U(0),0)];t.quad(q if n<0 else q[::-1],(n,0,0),BETON)
        zf=D-.04;h=1.0
        # Handlauf
        if lod==0:
            t.box(L(.0),R(.0),U(h-.02),U(h+.025),zf-.03,zf+.03,METALL,0,.006,back=True,skip='')
            for x in(L(),R(.045)):t.box(x,x+.045,U(h-.02),U(h+.025),0,zf-.03,METALL,0,.006,skip='')
            for x in(L(),F(.333,-.02),F(.667,-.02),R(.04)):t.box(x,x+.04,U(-.1),U(h-.02),zf-.02,zf+.02,METALL,0,.0,back=True,skip='ud')
            for k in range(1,30):t.zyl((-.5+k/30,.06,zf),(-.5+k/30,h-.02,zf),.0065,METALL,1,5,anc0=(-.5+k/30,0),anc1=(-.5+k/30,0),cap=False)
            for k in range(1,12):
                for x in(L(.02),R(.02)):t.zyl((x.p,.06,k*zf/12),(x.p,h-.02,k*zf/12),.0065,METALL,1,5,anc0=(x.a,0),anc1=(x.a,0),cap=False)
            t.box(L(),R(),U(.05),U(.08),zf-.012,zf+.012,METALL,1,0,back=True)
            for x in(L(.01),R(.03)):t.box(x,x+.02,U(.05),U(.08),0,zf,METALL,1,0)
        else:
            t.box(L(),R(),U(h-.02),U(h+.025),zf-.03,zf+.03,METALL,0,0,back=lod==1)
            for x in(L(),R(.045)):t.box(x,x+.045,U(h-.02),U(h+.025),0,zf-.03,METALL,0,0)
            if lod==1:
                for k in range(1,30):t.quad([(F(k/30,-.0065),U(.05),zf),(F(k/30,.0065),U(.05),zf),(F(k/30,.0065),U(h-.02),zf),(F(k/30,-.0065),U(h-.02),zf)],(0,0,1),METALL,1)
        for g,m in((2,TORGLAS),(3,BRETT)):
            t.box(L(.0),R(.0),U(-.05),U(h-.05),zf+.02,zf+.045,m,g,0,back=True)
            for x in(L(-.0),R(.025)):t.box(x,x+.025,U(-.05),U(h-.05),0,zf+.02,m,g,0,back=False)
        t.box(L(),L(.06),U(0),U(1.9),0,1.3,TORGLAS,4,0)
        t.stufe((0,E14,E45)[lod])

# --- Dachziegel: gleiche Profilfunktion wie in tools/bake_buildings_tex.py
def prof(kind,u):
    """Hoehe (m) quer ueber einen Ziegel, u in 0..1"""
    u=np.asarray(u)%1.
    if kind=='pfanne':return .030*np.clip(np.sin((u-.02)*math.pi/.46),0,1)*(u<.48)+.0085*np.clip(np.sin((u-.48)*math.pi/.52),-1,1)*(u>=.48)*0+.0*u
    if kind=='biber':return .0*u
    return .012*np.exp(-((u-.08)/.06)**2)+.006*np.exp(-((u-.55)/.10)**2)
def ziegelkanten():
    for kind,tw,n,dep in(('pfanne',.30,4,.34),('biber',.18,7,.17),('falz',.30,4,.34)):
        W=tw*n;t=neu('traufe_'+kind)
        for li,(sm) in enumerate((10 if kind!='biber' else 8,4,1)):
            N=n*sm;us=np.linspace(0,1,N+1)*n;x=(us/n-.5)*W;h=prof(kind,us)+.012
            if kind=='biber':
                f=us%1.;r=np.where(np.minimum(f,1-f)>1e-6,np.sqrt(np.clip(1-(2*f-1)**2,0,1)),0.);front=-.034*np.clip(r*1.25,0,1)*(sm>1);h=np.full(N+1,.014)
                # Rundschnitt: je Ziegel eigener Bogen
            else:front=np.zeros(N+1)
            yf=(-.052 if kind=='biber' else -.035)+front
            G=[np.c_[x,yf,h],np.c_[x,np.full(N+1,dep),h*.30-.0085]]
            t.netz([G[0],G[1]],ZIEGEL)
            t.netz([np.c_[x,yf,h-.022],np.c_[x,yf-.0015,h]],ZIEGEL,ao=[[.75]*(N+1),[1]*(N+1)])
            if li<2:t.netz([np.c_[x,yf,h-.022],np.c_[x,np.full(N+1,.12),h-.022]],ZIEGEL,flip=True,ao=[[.55]*(N+1),[.3]*(N+1)])
            t.stufe((0,E14,E45)[li])
    # First- / Gratziegel: 3 Kappen auf 1,2 m, x = entlang First, y = quer, z = hoch
    t=neu('first')
    for li,(seg,caps) in enumerate(((9,3),(5,3),(3,1))):
        for c in range(caps):
            l=1.2/caps;x0=-.6+c*l
            rows=[(x0,.118,-.006),(x0+.045,.118,-.006),(x0+.047,.105,0),(x0+l+.02,.098,0)] if caps==3 else [(x0,.112,0),(x0+l,.112,0)]
            if li==1:rows=[(x0,.116,0),(x0+l+.01,.10,0)]
            G=[]
            for xx,r,o in rows:
                a=np.linspace(math.radians(-8),math.radians(188),seg+1);G.append(np.c_[np.full(seg+1,xx),np.cos(a)*r*1.12,np.sin(a)*r*.86-.055])
            t.netz(G,ZIEGEL,flip=False,ao=[[.6]+[1]*(seg-1)+[.6]]*len(G))
            if li==0:   # Stirnseite der Muffe
                a=G[0];b=a.copy();b[:,1]*=.88;b[:,2]=(b[:,2]+.055)*.88-.055;o=len(t.P)
                for q in np.r_[a,b]:t.v(tuple(q),(-1,0,0),(0,0),ZIEGEL,0,0,.7)
                k=seg+1
                for i in range(seg):t.I+=[o+i,o+k+i,o+k+i+1,o+i,o+k+i+1,o+i+1]
        t.stufe((0,E14,E45)[li])
    # Ortgangziegel: 3 Reihen auf 1,02 m; x = quer (0 = Dachkante, + = nach aussen), y = dachaufwaerts, z = Normale
    t=neu('ortgang')
    for li,rows in enumerate((3,3,1)):
        for r in range(rows):
            l=1.02/rows;y0=-.51+r*l;y1=y0+l+(.03 if rows==3 else 0);z0=.034 if rows==3 else .028;z1=.014 if rows==3 else .028
            xs=[-.16,-.10,-.06,.012,.022,.022];zs=[-.008,.0,.004,.004,-.004,-.13]
            if li:xs=[-.12,.022,.022];zs=[0,.004,-.13]
            A=[];B=[];nn=[]
            for x,z in zip(xs,zs):A.append((x,y0,z+z0));B.append((x,y1,z+z1))
            for i in range(len(xs)-1):
                d=np.array([xs[i+1]-xs[i],0,zs[i+1]-zs[i]]);nv=np.array([-d[2],0,d[0]]);nv/=np.linalg.norm(nv)+1e-9
                o=len(t.P)
                for q in(A[i],A[i+1],B[i+1],B[i]):t.v(q,tuple(nv),(0,0),ZIEGEL)
                t.I+=[o,o+1,o+2,o,o+2,o+3]
            if li<2:   # Stirnkanten
                o=len(t.P)
                for i in range(len(xs)):t.v(A[i],(0,-1,0),(0,0),ZIEGEL,0,0,.7);t.v((A[i][0]-(.012 if i>=len(xs)-2 else 0),y0,A[i][2]-(.018 if i<len(xs)-2 else .01)),(0,-1,0),(0,0),ZIEGEL,0,0,.5)
                for i in range(len(xs)-1):a=o+2*i;t.I+=[a,a+1,a+3,a,a+3,a+2]
        t.stufe((0,E14,E45)[li])

def dachteile():
    # Solarfeld: x = entlang Traufe, y = dachaufwaerts, z = Dachnormale; Modulraster zeichnet der Shader
    t=neu('solar')
    t.box(L(),R(),U(),O(),.04,.115,SOLAR,0,.004);t.stufe(0);t.box(L(),R(),U(),O(),.0,.115,SOLAR,0,0);t.stufe(E14);t.front(L(),R(),U(),O(),.10,SOLAR);t.stufe(E45)
    # Kamin: Grundflaeche w x (0.62 w + .2)?  -> Tiefe fest .5; y = Hoehe ueber Ursprung. Bits: 1 Blechverkleidung, 2 Klinker, 3 Edelstahlrohr
    t=neu('kamin')
    for lod in(0,1):
        b=.008 if lod==0 else 0
        t.box(L(),R(),U(),O(.06),-.25,.25,BLECH,1,b,back=True);t.box(L(),R(),U(),O(.06),-.25,.25,PUTZ,17,b,back=True)
        t.box(L(-.05),R(-.05),O(.06),O(),-.30,.30,BETON,0,b,back=True)
        if lod==0:
            t.zyl((-.12,.98,0),(-.12,1.22,0),.085,ZIEGEL if False else BETON,17,12,anc0=(0,1),anc1=(0,1));t.zyl((.13,.98,0),(.13,1.12,0),.07,DUNKEL,17,10,anc0=(0,1),anc1=(0,1))
            t.zyl((0,.98,0),(0,1.55,0),.075,METALL,1,12,anc0=(0,1),anc1=(0,1));t.zyl((0,1.60,0),(0,1.64,0),.13,METALL,1,12,anc0=(0,1),anc1=(0,1));t.zyl((0,1.5,0),(0,1.62,0),.02,METALL,1,6,anc0=(0,1),anc1=(0,1))
            t.box(L(-.12),R(-.12),U(.0),U(.55),-.37,.37,HAUBE,0,.01,back=True) if False else None
        t.stufe(0 if lod==0 else E14)
    t.box(L(),R(),U(),O(),-.25,.25,PUTZ,17,0,back=True);t.box(L(),R(),U(),O(),-.25,.25,BLECH,1,0,back=True);t.stufe(E45)
    # Lichtkuppel und Lueftungsgeraet fuer Flachdaecher (x,y = Grundriss-Ebene, z = hoch)
    t=neu('lichtkuppel')
    for lod in(0,1):
        t.rahmen(L(),R(),U(),O(),.08,0,.30,HAUBE,0,.006 if lod==0 else 0)
        n=7 if lod==0 else 2;g=np.linspace(0,1,n);G=[[(-.5+.06+.88*x,.06+.88*y,.29+.20*(1-(2*x-1)**4)*(1-(2*y-1)**4)) for x in g] for y in g];A=[[(x-.5,y) for x in g] for y in g]
        t.netz(G,TORGLAS,anc=A);t.stufe(0 if lod==0 else E14)
    t=neu('klima')
    for lod in(0,1):
        b=.02 if lod==0 else 0
        t.box(L(),R(),U(),O(),.12,1.25,BLECH,0,b);t.box(L(.1),R(.1),U(.1),O(.1),0,.14,DUNKEL,0,0)
        if lod==0:
            t.zyl((-.18,.5,1.24),(-.18,.5,1.40),.30,HAUBE,0,16);t.zyl((-.18,.5,1.40),(-.18,.5,1.41),.27,DUNKEL,0,16);t.box(L(-.02),L(.1),U(.12),O(.12),.3,1.05,DUNKEL,0,.01)
        t.stufe(0 if lod==0 else E14)
    # Satellitenschuessel mit Arm
    t=neu('schuessel')
    for li,(n,r_) in enumerate(((16,4),(8,2))):
        c=np.array([0,.55,.42]);ax=np.array([.0,.45,.89]);ax/=np.linalg.norm(ax);e=np.array([1.,0,0]);f=np.cross(ax,e)
        G=[];
        for k in range(r_+1):
            q=max(k/r_,.02);G.append([tuple(c+(e*math.cos(a)*.95+f*math.sin(a))*.40*q+ax*(.10*q*q-.10)) for a in np.linspace(0,2*math.pi,n+1)])
        t.netz(G,BLECH);t.netz(G,BLECH,flip=True,ao=[[.8]*(n+1)]*(r_+1))
        t.zyl((0,.05,.0),(0,.05,.2),.02,METALL,0,6);t.zyl((0,.05,.2),(0,.55,.32),.02,METALL,0,6)
        if li==0:t.zyl(tuple(c-f*.38),tuple(c+ax*.36-f*.05),.009,METALL,0,5);t.box(C(-.03),C(.03),V(.55+.14,0),V(.55+.2,0),.70,.80,DUNKEL,0,.006,back=True)
        t.stufe(0 if li==0 else E14)

def sonstiges():
    # Kirchenfenster mit Rundbogen: Zwickel in Wandfarbe
    t=neu('bogenfenster')
    for lod,seg in((0,12),(1,6)):
        T=.30;t.laibung(T,STEIN,unten=False)
        t.quad([(L(-.05),U(-.05),.06),(R(-.05),U(-.05),.06),(R(-.05),U(.10),-T),(L(-.05),U(.10),-T)],(0,.9,.4),STEIN)
        t.front(L(-.05),R(-.05),U(-.13),U(-.05),.06,STEIN);t.front(L(),R(),U(.05),O(),-.20,GLAS)
        # Bogen als Anteil der Breite: Mittelpunkt O(w/2) -> Anker mischt x/y; Naeherung ueber Breitenanker 0.5 je Achse ist nicht moeglich, daher Bogenhoehe fest .45
        a=np.linspace(0,math.pi,seg+1);bh=.45
        for i in range(seg):
            x0,x1=(V(.5*math.cos(a[i]),.5*math.cos(a[i])),V(.5*math.cos(a[i+1]),.5*math.cos(a[i+1])));y0,y1=O(bh*(1-math.sin(a[i]))),O(bh*(1-math.sin(a[i+1])))
            t.quad([(x1,y1,.0),(x0,y0,.0),(x0,O(),.0),(x1,O(),.0)],(0,0,1),PUTZ);n=(-math.cos((a[i]+a[i+1])/2),-math.sin((a[i]+a[i+1])/2),0)
            t.quad([(x0,y0,.0),(x1,y1,.0),(x1,y1,-T),(x0,y0,-T)],n,STEIN,0,0,(1,1,.5,.5))
            ex0,ex1=V(x0.p*1.22,x0.a),V(x1.p*1.22,x1.a);t.quad([(x1,y1,.025),(x0,y0,.025),(ex0,y0+.10*math.sin(a[i]),.025),(ex1,y1+.10*math.sin(a[i+1]),.025)],(0,0,1),STEIN)
        for x0,x1 in((L(-.11),L()),(R(),R(-.11))):t.box(x0,x1,U(-.05),O(bh),-.01,.025,STEIN,0,.004 if lod==0 else 0)
        t.stufe(0 if lod==0 else E14*1.5)
    # Hausnummernschild (emailliert); Ziffern zeichnet der Shader
    t=neu('schild');t.box(L(),R(),U(),O(),0,.012,SCHILD,0,.003);t.stufe(0);t.front(L(),R(),U(),O(),.012,SCHILD);t.stufe(E14)
    # Kellerfenster-Gitter / Lichtschacht
    t=neu('nebentuer')      # Stahltuer / Schuppentuer.  Bits: 1 Holzbretter, 2 Fenster
    for lod in(0,1):
        b=.005 if lod==0 else 0
        t.laibung(.14,unten=False);t.rahmen(L(),R(),U(),O(),.05,-.14,-.085,RAHMEN,0,b,wb=0);t.box(L(.045),R(.045),U(.01),O(.045),-.13,-.09,TUER,17,b);t.box(L(.045),R(.045),U(.01),O(.045),-.13,-.09,BRETT,1,b)
        t.front(L(.2),R(.2),O(.85),O(.25),-.088,GLAS,2)
        if lod==0:t.zyl((.36,1.03,-.09),(.36,1.03,-.045),.010,METALL,0,8,anc0=(.5,0),anc1=(.5,0));t.zyl((.36,1.03,-.045),(.25,1.03,-.045),.010,METALL,0,8,anc0=(.5,0),anc1=(.5,0));t.box(R(.16),R(.12),U(.92),U(1.12),-.09,-.083,METALL,0,.002)
        t.stufe(0 if lod==0 else E14)
def teile():
    fenster();haustuer();alttuer();garagentor();scheunentor();schaufenster();industrietor();dachfenster();balkon();ziegelkanten();dachteile();sonstiges()
    meta=[];blob=bytearray()
    for t in TEILE:
        P=np.array(t.P,np.float32);N=np.array(t.N,np.float32);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9;A=np.array(t.A,np.float32);C_=np.array(t.C,np.uint8)
        # Drehsinn pruefen: Dreiecksnormale muss zur Punktnormale passen
        lods=[]
        for I in t.lod:
            I=np.array(I,np.int32).reshape(-1,3);g=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]);L_=np.linalg.norm(g,axis=1);bad=(g*N[I].mean(1)).sum(1)<0;I[bad]=I[bad][:,::-1];lods.append(I[L_>1e-10])
        m=dict(name=t.name,nv=len(P),off=len(blob),lods=[],edge=t.edge);blob+=P.tobytes()+N.tobytes()+A.tobytes()+C_.tobytes()
        for I in lods:m['lods'].append([len(blob),int(I.size)]);blob+=I[:,::-1].astype('<i4').tobytes()     # Godot: im Uhrzeigersinn = vorn
        m['aabb']=[P.min(0).tolist(),P.max(0).tolist()];meta.append(m);print(f"{t.name:18s} Punkte {len(P):5d}  Dreiecke {[len(I) for I in lods]}")
    open(RAW+'/teile.bin','wb').write(blob);json.dump(meta,open(RAW+'/teile.json','w'));print('teile.bin',len(blob)//1024,'KB')
def raeume():
    """8 Innenraeume als Blick durch die Fensterebene (Kamera im Abstand D = 0.95 x Raumbreite) -> Atlas 4 x 2"""
    import bpy,random
    from mathutils import Vector
    import cv2
    tmp=RAW+'/raum_tmp';os.makedirs(tmp,exist_ok=True);bilder=[]
    for nr in range(8):
        if os.path.exists(f'{tmp}/{nr}.png') and '--neu' not in sys.argv:continue      # schon gerechnet
        bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;rnd=random.Random(nr*17+3);laden=nr>=6;RX,RY,RZ=(5.2,3.0,5.5) if laden else (3.6,2.55,4.0)
        sc.render.engine='CYCLES';sc.cycles.device='CPU';sc.cycles.samples=40;sc.cycles.use_denoising=True;sc.cycles.max_bounces=5;sc.render.threads_mode='FIXED';sc.render.threads=2;sc.view_settings.view_transform='Standard'
        ma={}
        def mat(c,ro=.6,me=0.,em=0.,holz=0.,muster=None):
            k=(c,ro,me,em,holz,muster)
            if k in ma:return ma[k]
            m=bpy.data.materials.new('m');m.use_nodes=True;n=m.node_tree.nodes;l=m.node_tree.links;b=n['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=ro;b.inputs['Metallic'].default_value=me
            if em:b.inputs['Emission Color'].default_value=(1,.97,.92,1);b.inputs['Emission Strength'].default_value=em
            if holz or muster:
                t=n.new('ShaderNodeTexCoord');mp=n.new('ShaderNodeMapping');l.new(t.outputs['Object'],mp.inputs[0]);r=n.new('ShaderNodeValToRGB')
                if holz:mp.inputs['Scale'].default_value=(holz,1.2,holz);w=n.new('ShaderNodeTexNoise');w.inputs['Scale'].default_value=6;w.inputs['Detail'].default_value=6
                elif muster=='karo':w=n.new('ShaderNodeTexChecker');w.inputs['Scale'].default_value=3.2
                else:w=n.new('ShaderNodeTexVoronoi');w.inputs['Scale'].default_value=9
                l.new(mp.outputs[0],w.inputs['Vector']);l.new(w.outputs['Fac'] if 'Fac' in w.outputs else w.outputs['Distance'],r.inputs[0]);r.color_ramp.elements[0].color=(*[x*.55 for x in c],1);r.color_ramp.elements[1].color=(*[min(1,x*1.35) for x in c],1);l.new(r.outputs[0],b.inputs['Base Color'])
            ma[k]=m;return m
        # Blender: x rechts, y in den Raum hinein, z hoch (Fensterebene y=0)
        def box(x0,x1,y0,y1,z0,z1,m,bv=.012):
            bpy.ops.mesh.primitive_cube_add(size=1,location=((x0+x1)/2,(y0+y1)/2,(z0+z1)/2));o=bpy.context.object;o.scale=(abs(x1-x0),abs(y1-y0),abs(z1-z0));bpy.ops.object.transform_apply(scale=True,location=False,rotation=False)
            if bv:q=o.modifiers.new('b','BEVEL');q.width=min(bv,.3*min(abs(x1-x0),abs(y1-y0),abs(z1-z0)));q.segments=2
            o.data.materials.append(m);return o
        def zyl(x,y,z0,z1,r,m,r2=None):
            bpy.ops.mesh.primitive_cone_add(vertices=28,radius1=r,radius2=r if r2 is None else r2,depth=z1-z0,location=(x,y,(z0+z1)/2));o=bpy.context.object;bpy.ops.object.shade_smooth_by_angle();o.data.materials.append(m);return o
        def kugel(x,y,z,r,m):bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=(x,y,z),segments=20,ring_count=12);o=bpy.context.object;bpy.ops.object.shade_smooth();o.data.materials.append(m);return o
        def pflanze(x,y,h):
            zyl(x,y,0,.30,.13,mat((.55,.52,.48)),.17)
            for i in range(26):
                a=rnd.random()*6.28;t=rnd.random();o=kugel(x+math.cos(a)*(.08+.22*t),y+math.sin(a)*(.08+.22*t),.35+h*t*(1-.2*rnd.random()),.10,mat((.05,.16,.04),.5));o.scale=(1.3,.35,.7);o.rotation_euler=(rnd.random()*2,rnd.random()*2,a)
        def lampe(x,y,z,r=.2,m=None):zyl(x,y,z,RY,.008,mat((.1,.1,.1)));zyl(x,y,z-.02,z+.2,r,mat((.9,.88,.82),.5,0,2.2),r*.45)
        def bild(x,z,w,h,c):box(x-w/2,x+w/2,RZ-.04,RZ-.005,z-h/2,z+h/2,mat((.08,.06,.05)));box(x-w/2+.04,x+w/2-.04,RZ-.05,RZ-.038,z-h/2+.04,z+h/2-.04,mat(c,.6,0,0,0,'v'),0)
        def regal(x0,x1,y0,y1,z1,m,fach=5,buecher=True,vorne=True):
            box(x0,x0+.03,y0,y1,0,z1,m);box(x1-.03,x1,y0,y1,0,z1,m);box(x0,x1,y1-.015,y1,0,z1,m,0)
            for i in range(fach+1):box(x0,x1,y0,y1,z1*i/fach-(.03 if i else 0),z1*i/fach+(0 if i else .06),m)
            if buecher:
                for i in range(fach):
                    x=x0+.05
                    while x<x1-.09:
                        w=rnd.uniform(.025,.055);h=rnd.uniform(.5,.86)*(z1/fach-.05)
                        if rnd.random()<.82:box(x,x+w*.95,y0+.04,y1-.04,z1*i/fach+.03,z1*i/fach+.03+h,mat(rnd.choice([(.35,.06,.05),(.06,.12,.25),(.6,.55,.45),(.08,.2,.12),(.5,.3,.08),(.15,.15,.16),(.7,.68,.64)])),.003)
                        x+=w
        wand=[(.72,.68,.60),(.75,.74,.70),(.62,.66,.68),(.74,.66,.52),(.70,.72,.66),(.76,.74,.70),(.78,.77,.74),(.72,.66,.56)][nr];bod=mat((.30,.17,.08),.35,0,0,5) if nr in(0,2,3,4) else mat((.55,.52,.47),.3,0,0,0,'karo') if nr in(1,5,7) else mat((.42,.42,.41),.35)
        W_=mat(wand,.9);HO=mat((.36,.20,.10),.45,0,0,9);WS=mat((.80,.79,.76),.4);DU=mat((.06,.055,.05),.5)
        box(-RX/2-.1,RX/2+.1,0,RZ+.1,-.1,0,bod,0);box(-RX/2-.1,RX/2+.1,0,RZ+.1,RY,RY+.1,mat((.82,.81,.79),.9),0);box(-RX/2-.1,-RX/2,0,RZ,0,RY,W_,0);box(RX/2,RX/2+.1,0,RZ,0,RY,W_,0);box(-RX/2-.1,RX/2+.1,RZ,RZ+.1,0,RY,W_,0)
        for x0,x1,y0,y1 in((-RX/2,RX/2,RZ-.015,RZ),(-RX/2,-RX/2+.015,0,RZ),(RX/2-.015,RX/2,0,RZ)):box(x0,x1,y0,y1,0,.07,WS)
        def tuer(x):box(x-.5,x+.5,RZ-.03,RZ,0,2.08,WS);box(x-.42,x+.42,RZ-.045,RZ-.02,0,2.0,mat((.70,.66,.58),.4));box(x+.30,x+.40,RZ-.09,RZ-.07,1.03,1.05,mat((.6,.6,.6),.2,1))
        if nr==0:
            so=mat((.20,.23,.27),.95);box(-1.1,.9,RZ-1.0,RZ-.15,.12,.42,so,.06);box(-1.1,.9,RZ-.35,RZ-.12,.3,.86,so,.08);box(-1.3,-1.05,RZ-1.0,RZ-.12,.1,.62,so,.07);box(.85,1.1,RZ-1.0,RZ-.12,.1,.62,so,.07)
            for x,c in((-.75,(.55,.30,.08)),(.5,(.62,.58,.5))):o=box(x-.2,x+.2,RZ-.52,RZ-.38,.45,.83,mat(c,.95),.06);o.rotation_euler[0]=-.25
            box(-.6,.4,1.7,2.3,.36,.40,HO);[box(x,x+.05,y,y+.05,0,.36,HO) for x in(-.57,.32) for y in(1.73,2.22)];box(-1.5,1.3,1.3,2.9,.0,.012,mat((.45,.38,.30),.98,0,0,0,'v'));bild(-.1,1.55,1.1,.7,(.30,.38,.42));regal(RX/2-.36,RX/2-.01,1.6,2.8,1.95,HO,5);lampe(-.1,2.0,1.75,.24);pflanze(-1.45,RZ-.6,.9)
        if nr==1:
            fr=mat((.78,.77,.73),.35);fr2=mat((.24,.30,.28),.4);box(-RX/2,RX/2-1.0,RZ-.62,RZ-.02,.1,.88,fr2);box(-RX/2,RX/2-1.0,RZ-.65,RZ-.02,.88,.92,HO);box(-RX/2,RX/2-1.0,RZ-.36,RZ-.02,1.5,2.2,fr);[box(x-.004,x+.004,RZ-.375,RZ-.355,1.5,2.2,DU,0) for x in(-1.2,-.6,0,.6)];[box(x-.004,x+.004,RZ-.635,RZ-.61,.1,.88,DU,0) for x in(-1.2,-.6,0,.6)]
            box(RX/2-.68,RX/2-.04,RZ-.66,RZ-.02,0,2.0,mat((.62,.63,.64),.25,.7));box(-.35,.25,RZ-.55,RZ-.10,.92,.935,DU);zyl(-.15,RZ-.4,.935,1.1,.11,mat((.6,.6,.62),.15,1));box(-RX/2,RX/2-1.0,RZ-.03,RZ-.015,.92,1.5,mat((.66,.70,.68),.2,0,0,0,'karo'),0);box(-1.0,.2,1.3,2.1,.71,.75,HO);[box(x,x+.05,y,y+.05,0,.71,HO) for x in(-.96,.11) for y in(1.34,2.01)]
            for x in(-.8,-.1):box(x-.2,x+.2,2.2,2.6,.42,.46,HO);box(x-.2,x+.2,2.57,2.61,.46,.92,HO)
            kugel(-.3,1.7,.83,.06,mat((.7,.2,.05)));kugel(-.42,1.66,.82,.055,mat((.6,.45,.05)));lampe(-.4,1.7,1.7,.2)
        if nr==2:
            box(-.9,.9,RZ-2.1,RZ-.1,.18,.42,HO);box(-.86,.86,RZ-2.06,RZ-.14,.4,.62,mat((.72,.70,.66),.95),.08);box(-.9,.9,RZ-2.12,RZ-.9,.5,.68,mat((.30,.38,.46),.95),.09);box(-.95,.95,RZ-.12,RZ-.02,0,1.15,HO)
            for x in(-.45,.45):box(x-.32,x+.32,RZ-.62,RZ-.18,.6,.78,mat((.82,.80,.76),.95),.08);box(x*2.7-.2,x*2.7+.2,RZ-.45,RZ-.05,0,.5,HO);zyl(x*2.7,RZ-.25,.72,.95,.12,mat((.9,.85,.72),.6,0,3.),.08);zyl(x*2.7,RZ-.25,.5,.74,.03,DU)
            box(-RX/2,-RX/2+.6,.9,2.1,0,2.15,WS);bild(0,1.7,.9,.6,(.45,.35,.30))
        if nr==3:
            box(-.8,.8,1.5,2.4,.72,.76,HO);[box(x,x+.06,y,y+.06,0,.72,HO) for x in(-.76,.7) for y in(1.54,2.3)]
            for x in(-.5,.4):
                for y,r in((1.2,-1),(2.55,1)):box(x-.21,x+.21,y-.2,y+.2,.43,.47,HO);box(x-.21,x+.21,y+r*.2-.02,y+r*.2+.02,.47,.95,HO)
            zyl(0,1.95,.76,.98,.05,mat((.75,.78,.8),.1),.08);[kugel(math.cos(i)*.09,1.95+math.sin(i)*.09,1.06+.03*(i%2),.045,mat((.75,.25,.12) if i%2 else (.8,.7,.3))) for i in range(6)];lampe(0,1.95,1.6,.28);box(-1.0,.8,RZ-.45,RZ-.03,0,.85,HO);bild(-.1,1.5,1.2,.75,(.50,.42,.25));tuer(1.25);[zyl(x,RZ-.24,.85,.85+h,.05,mat(c,.3)) for x,h,c in((-.7,.28,(.2,.3,.4)),(-.5,.2,(.6,.5,.3)),(.4,.24,(.5,.15,.1)))]
        if nr==4:
            box(-1.2,.5,RZ-.75,RZ-.05,.71,.74,HO);[box(x,x+.05,y,y+.05,0,.71,DU) for x in(-1.17,.42) for y in(RZ-.72,RZ-.12)];box(-.65,-.05,RZ-.32,RZ-.29,.86,1.22,DU);box(-.61,-.09,RZ-.325,RZ-.32,.89,1.19,mat((.2,.35,.6),.3,0,.9),0);box(-.4,-.3,RZ-.33,RZ-.28,.74,.86,DU);regal(.65,1.65,RZ-.34,RZ-.02,2.1,WS,6);st=mat((.10,.10,.11),.9);box(-.6,-.1,RZ-1.4,RZ-.95,.44,.52,st,.04);box(-.58,-.12,RZ-1.45,RZ-1.38,.6,1.15,st,.04);zyl(-.35,RZ-1.17,.05,.44,.03,mat((.5,.5,.5),.2,1));pflanze(-1.4,1.6,.8);lampe(0,1.8,2.1,.22);regal(-RX/2+.01,-RX/2+.33,2.0,2.9,1.9,HO,5)
        if nr==5:
            tuer(-.7);tuer(.75);box(RX/2-.4,RX/2-.02,1.4,2.6,0,.8,HO);zyl(RX/2-.2,2.0,.8,1.15,.09,mat((.35,.42,.5),.25),.05);pflanze(-1.35,2.6,1.1);box(-.6,.8,1.2,2.6,0,.012,mat((.40,.12,.08),.98,0,0,0,'v'));lampe(0,2.0,2.0,.2);box(-RX/2+.01,-RX/2+.04,1.2,1.8,1.1,1.9,mat((.7,.72,.74),.05,1))
        if nr>=6:
            for x in(-1.2,1.2):box(x-.7,x+.7,.8,5.0,RY-.09,RY-.05,mat((1,1,1),.5,0,3.0 if nr==6 else 2.2),0) if nr==6 else [lampe(x*1.1,1.3+1.3*i,2.1,.16) for i in range(3)]
        if nr==6:
            for sx in(-1,1):
                a,b=sorted((sx*(RX/2-.02),sx*(RX/2-.42)));[box(a,b,.7,RZ-.5,2.1*i/5-(.03 if i else 0),2.1*i/5+(0 if i else .06),WS) for i in range(6)];box(a,b,.66,.70,0,2.1,WS);box(a,b,RZ-.5,RZ-.46,0,2.1,WS);[box(a,b,q,q+.02,0,2.1,WS) for q in(1.9,3.1,4.2)]
            C=[(.65,.10,.07),(.08,.25,.5),(.75,.62,.12),(.12,.42,.18),(.75,.74,.70),(.55,.25,.55),(.80,.35,.06)]
            for sx in(-1,1):
                for i in range(5):
                    y=.75
                    while y<RZ-.65:w=rnd.uniform(.10,.28);h=rnd.uniform(.15,.34);xx=sx*(RX/2-.06);box(xx-sx*.32,xx,y,y+w*.94,2.1*i/5+.04,2.1*i/5+.04+h,mat(rnd.choice(C),.4),.01);y+=w
            for cx in(-.55,.55):
                box(cx-.32,cx+.32,1.5,4.0,0,.75,WS)
                for i in range(5):
                    for j in(-1,1):box(cx+j*.16-.13,cx+j*.16+.13,1.6+i*.48,1.6+i*.48+.36,.75,.75+rnd.uniform(.12,.4),mat(rnd.choice(C),.45),.015)
            box(-1.0,1.4,RZ-.9,RZ-.35,0,1.05,HO);box(.2,.6,RZ-.8,RZ-.5,1.05,1.35,DU)
        if nr==7:
            box(-1.9,1.2,RZ-1.7,RZ-1.05,0,1.0,HO);box(-1.9,1.2,RZ-1.75,RZ-1.0,1.0,1.04,mat((.7,.68,.62),.2));box(-1.8,1.1,RZ-1.7,RZ-1.3,1.04,1.38,mat((.75,.78,.78),.05));regal(-2.0,2.0,RZ-.35,RZ-.02,2.2,HO,4,False)
            for i in range(4):
                for j in range(11):o=kugel(-1.8+j*.36,RZ-.2,2.2*i/4+.12,.11,mat((.42+.1*(j%3),.22,.07),.7));o.scale=(1.3,.9,.7)
            for x,y in((-1.3,1.6),(1.2,1.9)):
                zyl(x,y,0,.72,.03,DU);zyl(x,y,.72,.75,.36,HO);zyl(x,y,0,.02,.24,DU);zyl(x+.1,y,.75,.84,.04,WS)
                for a in(.6,2.6,4.6):qx,qy=x+.62*math.cos(a),y+.5*math.sin(a);zyl(qx,qy,.42,.46,.19,HO);[zyl(qx+.13*math.cos(k*1.57),qy+.13*math.sin(k*1.57),0,.42,.013,DU) for k in range(4)]
        # Licht: weiche Deckenleuchte + Tageslicht vom Fenster
        def flaeche(loc,rot,sx,sy,e,c=(1,1,1)):l=bpy.data.lights.new('l','AREA');l.shape='RECTANGLE';l.size=sx;l.size_y=sy;l.energy=e;l.color=c;o=bpy.data.objects.new('l',l);o.location=loc;o.rotation_euler=rot;sc.collection.objects.link(o)
        flaeche((0,RZ*.5,RY-.06),(0,0,0),RX*.5,RZ*.4,95 if laden else 48);flaeche((0,-.4,RY*.55),(math.radians(90),0,0),RX*.8,RY*.7,60 if laden else 28)
        wo=bpy.data.worlds.new('w');sc.world=wo;wo.use_nodes=True;wo.node_tree.nodes['Background'].inputs[0].default_value=(.05,.05,.05,1)
        D=RX*.95;cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);sc.collection.objects.link(co);sc.camera=co;co.location=(0,-D,RY/2);co.rotation_euler=(math.radians(90),0,0);cam.sensor_fit='HORIZONTAL';cam.sensor_width=36;cam.lens=36*D/RX;cam.clip_start=D*.98
        for o in sc.objects:
            if o.type=='LIGHT':o.visible_camera=False
        B=640;sc.render.resolution_x=B;sc.render.resolution_y=int(round(B*RY/RX));sc.render.image_settings.file_format='PNG';sc.render.filepath=f'{tmp}/{nr}.png';bpy.ops.render.render(write_still=True);print('Raum',nr)
    for nr in range(8):im=cv2.imread(f'{tmp}/{nr}.png');m=im.mean();im=np.clip(im.astype(float)*(118/m)**.8,0,255).astype(np.uint8);bilder.append(cv2.resize(im,(512,512),interpolation=cv2.INTER_AREA))
    cv2.imwrite(RAW+'/raeume.png',np.vstack([np.hstack(bilder[:4]),np.hstack(bilder[4:])]))
if __name__=='__main__':
    if len(sys.argv)<2 or sys.argv[1]=='teile':teile()
    if len(sys.argv)<2 or sys.argv[1]=='raeume':
        raeume()
