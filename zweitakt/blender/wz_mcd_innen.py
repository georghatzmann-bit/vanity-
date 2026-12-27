"""McDonald's Heimsheim INNEN: der Gastraum als eigenes Modell (Orte aus wz_mcd_plan.py, Texturen wz_mcd_tex.py, Licht eingebacken von wz_mcd_licht.py).
python3 blender/wz_mcd_innen.py      schreibt game/assets/models/mcd/mcd_innen.glb und mcd_innen.json (Stoffe, Lichter, Lampen)
Lokal: x entlang der Front, y nach hinten, z ueber dem Fussboden. Im GLB: (x, z, -y), Ursprung = Gebaeudeecke auf dem Fussboden.
Knoten: huelle (Raum, Theken, immer) · voll (Moebel und Kleinteile, nah) · grob (dieselben Moebel als einfache Koerper, fern) · glas · stuhl_<farbe>, hocker (einzeln beweglich, Ursprung am Boden)
        saeuleN_schirm / _halter / _karte / _bon / _code (leere Knoten, +Z zum Gast) · o_* = auf keinem Foto zu sehen, leicht zu tauschen
UV2 = Lichtkarte (mcd_licht.webp): jede Flaeche hat ihren eigenen Fleck. COLOR = Toenung, COLOR.a = Nummer in der Stoffliste (mcd_innen.json)."""
import sys,os,json,struct,math
import numpy as np
from wz_teile import *
import wz_mcd_plan as PL
from wz_mcd_tex import LAGEN,OUT as MCD
BI=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'wz_mcd_bilder.json')))
LN_=[q[0] for q in LAGEN];LK={q[0]:q[1] for q in LAGEN}
# Stoff -> (Flaeche, Lage, Toenung, Rauheit, Metall, Leuchten, Glanz)
ST={'boden':('boden',0,'#dcdad6',1.,0,0),'eiche':('eiche',0,'#ece8e4',1.,0,0),'eiche_decke':('eiche',0,'#e2d8cb',1.05,0,0),'eiche_dunkel':('eiche',0,'#9a8f86',1.05,0,0),
 'creme':('flaeche','creme','#ffffff',1.,0,0),'fliese_weiss':('flaeche','creme','#ffffff',1.,0,0),'dunkel':('flaeche','dunkel','#ffffff',1.,0,0),'riemchen':('flaeche','riemchen','#ffffff',1.,0,0),'raster':('flaeche','raster','#ffffff',1.,0,0),
 'strich':('flaeche','strich','#ffffff',1.,0,0),'matte':('flaeche','matte','#868a92',1.,0,0),'schicht':('flaeche','schicht','#ffffff',1.,0,0),
 'gelb':('flaeche','glatt','#b89000',.66,0,0),'braun':('flaeche','glatt','#46342a',.85,0,0),'rot':('flaeche','glatt','#8e1d15',.75,0,0),'weiss':('flaeche','glatt','#ecebe7',.55,0,0),'hell':('eiche',0,'#f0e6d8',.9,0,0),
 'schwarz':('flaeche','glatt','#1f2229',.9,0,0),'kasten':('flaeche','glatt','#2f3033',1.05,0,0),'kante':('flaeche','glatt','#c08c22',.75,0,0),'platte':('flaeche','glatt','#33322f',.6,0,0),'alu':('flaeche','glatt','#8b8a86',.75,.75,0),
 'stahl':('flaeche','glatt','#b4b4b2',.6,.9,0),'gehaeuse':('flaeche','glatt','#e6e5e1',.66,0,0),'fuss':('flaeche','glatt','#97999c',.95,0,0),'band':('flaeche','glatt','#a2a4a8',1.5,0,0),'koffer':('flaeche','glatt','#65656a',1.5,0,0),'beige':('flaeche','glatt','#cfc6b2',.9,0,0),'tafelgrund':('flaeche','glatt','#e8d8be',.9,0,0),
 'wand':('flaeche','glatt','#d8d4cb',1.5,0,0),'plastik':('flaeche','glatt','#1a1b1e',.55,0,0),'holzkern':('flaeche','glatt','#b98d5c',1.1,0,0),
 'leucht':('flaeche','glatt','#fff0dc',1.,0,9.),'leucht_weich':('flaeche','glatt','#ffe6c4',1.,0,3.2),'lampe_rot':('flaeche','glatt','#d00a05',1.,0,.75),'lampe_innen':('flaeche','glatt','#ffb890',1.,0,3.5),'lichtstreif':('flaeche','glatt','#fff2dd',1.,0,1.1),'blau':('flaeche','glatt','#3f8cff',1.,0,1.6),
 'kuchen1':('flaeche','glatt','#7a4a2a',1.4,0,0),'kuchen2':('flaeche','glatt','#e9d7ae',1.3,0,0),'kuchen3':('flaeche','glatt','#4a2415',1.1,0,0),'kuchen4':('flaeche','glatt','#d9a05a',1.3,0,0),'gruen':('flaeche','glatt','#6f7f4c',1.5,0,0),'papier':('flaeche','glatt','#e8e2d4',1.5,0,0),
 'bild':('bild',0,'#ffffff',.9,0,0),'bild_tafel':('bild',0,'#f3e7d3',.9,0,0),'bild_an':('bild',0,'#ffffff',.5,0,1.35),'bild_hell':('bild',0,'#ffffff',.9,0,2.2),'glas':('glas',0,'#ffffff',.05,0,0),'glas_dunkel':('glas',0,'#ffffff',.05,0,0)}
SN=list(ST);FORM={}
class Raum(Bau):
    def __init__(s):super().__init__((0,0,0));s.teil='huelle';s.lampen=[];s.knoten=[];s.licht_=[];s.decke=[]
    def bild(b,n,x0,x1,z0,z1,y=0.,mat='bild'):
        """Bild aus dem Atlas, Vorderseite -Y"""
        u0,v0,u1,v1,_=BI[n];b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],mat,uv=[(u0,-v1),(u1,-v1),(u1,-v0),(u0,-v0)])
    def bildb(b,n,x,z0,w,y=0.,mat='bild'):h=w/BI[n][4];b.bild(n,x-w/2,x+w/2,z0,z0+h,y,mat);return h
    def marke(b,n,p,rz):
        """leerer Knoten; +Z des Knotens zeigt lokal nach -Y (zum Gast), rz wie T"""
        M=b.M@T(*p,rz);b.knoten.append((n,M))
    def lampe(b,p,ziel,art,staerke,farbe='#ffd6a8',r=.05,w=70):
        """nur fuer das Backen"""
        q=b.M@V(*p,1);z=b.M@V(*ziel,1);b.lampen.append(dict(p=q[:3].tolist(),z=z[:3].tolist(),a=art,e=staerke,c=farbe,r=r,w=w))
Bx=Raum
def ecken(l,t,r,n=5):
    """Rechteck mit runden Ecken, mittig"""
    P=[]
    for cx,cy,a in((l/2-r,t/2-r,0),(-l/2+r,t/2-r,90),(-l/2+r,-t/2+r,180),(l/2-r,-t/2+r,270)):
        for i in range(n+1):w=math.radians(a+90*i/n);P.append((cx+r*math.cos(w),cy+r*math.sin(w)))
    return P
def bauchig(l,t,r,bu,n=4,m=5):
    """Tischform: runde Ecken, Seiten leicht nach aussen gebogen (Fotos 1-3)"""
    P=[]
    for x,y in ecken(l,t,r,n):
        P.append((x,y))
    Q=[]
    for i,(p,q) in enumerate(zip(P,P[1:]+P[:1])):
        Q.append(p)
        if math.hypot(q[0]-p[0],q[1]-p[1])>.15:
            for k in range(1,m):Q.append((p[0]+(q[0]-p[0])*k/m,p[1]+(q[1]-p[1])*k/m))
    return [(x+math.copysign(bu*max(0,1-(2*y/t)**2),x) if abs(abs(x)-l/2)<1e-6 else x,y+math.copysign(bu*max(0,1-(2*x/l)**2),y) if abs(abs(y)-t/2)<1e-6 else y) for x,y in Q]
def scheibe(b,ring,z0,z1,oben,seite,unten=None,c=None,fase=.0):
    """flache Platte ueber Ring; weiche Seiten"""
    R_=np.array(ring);n=len(R_)
    if fase:
        k=R_-R_.mean(0);inn=R_-k/np.linalg.norm(k,axis=1,keepdims=True)*fase
        b.poly([(*p,z1) for p in inn],oben,c)
        for i in range(n):j=(i+1)%n;b.poly([(*R_[i],z1-fase),(*R_[j],z1-fase),(*inn[j],z1),(*inn[i],z1)],oben,c)
        z1-=fase
    else:b.poly([(*p,z1) for p in R_],oben,c)
    if unten:b.poly([(*p,z0) for p in R_[::-1]],unten,c)
    d=np.roll(R_,-1,0)-R_;L=np.linalg.norm(d,axis=1);nn=np.c_[d[:,1],-d[:,0]]/L[:,None];vn=nn+np.roll(nn,1,0);vn/=np.linalg.norm(vn,axis=1)[:,None];u=np.r_[0,np.cumsum(L)];i=np.arange(n+1);k=i%n
    P=np.r_[np.c_[R_[k],np.full(n+1,z0)],np.c_[R_[k],np.full(n+1,z1)]];N=np.r_[np.c_[vn[k],np.zeros(n+1)],np.c_[vn[k],np.zeros(n+1)]];U=np.r_[np.c_[u,np.zeros(n+1)],np.c_[u,np.full(n+1,z1-z0)]];i=np.arange(n)
    b.tris(P,N,U,col(c),np.r_[np.c_[i,i+1,i+n+2],np.c_[i,i+n+2,i+n+1]],seite)
def schale(b,prof,l,mat,dicke=.016,r0=.10,r1=.05,rand='schicht',uvq=False,ruck=None):
    """Gebogenes Schichtholz: Profil [(y,z)] (von oben hinten nach vorn unten), Breite l entlang x, Ecken am Anfang mit r0, am Ende mit r1 gerundet"""
    P=np.asarray(prof,float);d=np.linalg.norm(np.diff(P,axis=0),axis=1);s=np.r_[0,np.cumsum(d)];S=s[-1];sa=set(np.round(s,4))
    for r,e in((r0,0),(r1,1)):
        for k in(0,.06,.18,.36,.62,1.) if r>0 else ():sa.add(round(r*k if e==0 else S-r*k,4))
    s_=np.array(sorted(q for q in sa if 0<=q<=S+1e-6));s_=s_[np.r_[True,np.diff(s_)>.0035]];Y=np.interp(s_,s,P[:,0]);Z=np.interp(s_,s,P[:,1]);tg=np.gradient(np.c_[Y,Z],s_,axis=0);tg/=np.linalg.norm(tg,axis=1)[:,None];nv=np.c_[tg[:,1],-tg[:,0]]      # Oberseite
    if nv[len(nv)//2]@V(0,1)<0:nv=-nv
    def f(q,r):return 0. if r<=0 or q>=r else r-math.sqrt(max(0,r*r-(r-q)**2))
    w=np.array([l/2-max(f(q,r0),f(S-q,r1)) for q in s_]);n=len(s_);i=np.arange(n-1)
    for sg,m_ in((1,mat),(-1,ruck or mat)):
        y=Y+nv[:,0]*dicke/2*sg;z=Z+nv[:,1]*dicke/2*sg;Q=np.r_[np.c_[-w,y,z],np.c_[w,y,z]];N=np.r_[np.c_[np.zeros(n),nv*sg],np.c_[np.zeros(n),nv*sg]];U=np.r_[np.c_[-w,-s_],np.c_[w,-s_]] if not uvq else np.r_[np.c_[-s_,-w],np.c_[-s_,w]]
        F=np.r_[np.c_[i,i+n,i+n+1],np.c_[i,i+n+1,i+1]];q=Q[F[len(F)//4]];F=F[:,::-1] if np.cross(q[1]-q[0],q[2]-q[0])@N[F[len(F)//4][0]]<0 else F;b.tris(Q,N,U,(1,1,1,1),F,m_)
    ring=[(-w[k],k) for k in range(n)]+[(w[k],k) for k in range(n)][::-1];m=len(ring);C=np.array([(x,Y[k],Z[k]) for x,k in ring]);NV=np.array([(0,*nv[k]) for x,k in ring]);mi=C.mean(0)
    d=np.roll(C,-1,0)-C;L=np.linalg.norm(d,axis=1);ok=L>1e-5;u=np.r_[0,np.cumsum(L)];A=[];N=[];U=[];F=[]
    for a in range(m):
        if not ok[a]:continue
        e=(a+1)%m;aus=np.cross(d[a]/L[a],NV[a]);aus=-aus if a<n-1 and aus[0]>0 or n<=a<m-1 and aus[0]<0 else aus
        if a==n-1 or a==m-1:t_=tg[-1] if a==n-1 else -tg[0];aus=V(0,*t_)
        k=len(A);A+=[C[a]-NV[a]*dicke/2,C[e]-NV[e]*dicke/2,C[e]+NV[e]*dicke/2,C[a]+NV[a]*dicke/2];N+=[aus]*4;U+=[(u[a],0),(u[a+1],0),(u[a+1],dicke),(u[a],dicke)];f1=(k,k+1,k+2);q=np.cross(A[k+1]-A[k],A[k+2]-A[k])
        F+=[(k,k+1,k+2),(k,k+2,k+3)] if q@aus>0 else [(k,k+2,k+1),(k,k+3,k+2)]
    b.tris(A,N,U,(1,1,1,1),F,rand)
def stab(b,pf,r,n=6,mat='schwarz',**k):b.zug([V(*p) for p in pf],r,mat,None,n,**k)
def haarnadel(b,x,y,z,aus,vor,h=.43,r=.007,sp=.085):
    """zwei Staebe laufen zu einem runden Fuss zusammen; aus/vor = Versatz des Fusses in x und y"""
    fx,fy=x+aus,y+vor;t=(1,0) if abs(aus)<abs(vor) else (0,1)
    pf=rund([V(x-t[0]*sp,y-t[1]*sp,z),V(fx-t[0]*.012,fy-t[1]*.012,.012),V(fx+t[0]*.012,fy+t[1]*.012,.012),V(x+t[0]*sp,y+t[1]*sp,z)],.03,3);b.zug(pf,r,'schwarz',None,5,deckel=False);b.dreh([(.022,0),(.022,.008),(.010,.016),(0,.017)],'schwarz',None,8,(fx,fy,0))
# ---------------------------------------------------------------- Moebel (Figur schaut nach -Y)
def zweisitzer(b,farbe,l=1.2,t=.6,rot=False):
    """breite Schale auf Haarnadel-Beinen, Foto 2/3; Ursprung = Mitte der Grundflaeche"""
    h=t/2;P=rund([V(h-.012,.845),V(h-.085,.44),V(-h+.10,.462),V(-h+.02,.45),V(-h+.006,.335)],.10,5)
    m={'gelb':'gelb','strich':'strich','rot':'rot','hell':'hell','braun':'braun'}[farbe];schale(b,P,l,m,.018,.15,.055,ruck=m)
    if rot:
        b.box(-l/2+.04,l/2-.04,-h+.10,h-.06,0,.40,'schwarz',bev=.006);return
    b.box(-l/2+.10,l/2-.10,-h+.13,-h+.155,.428,.44,'schwarz');b.box(-l/2+.10,l/2-.10,h-.15,h-.125,.420,.432,'schwarz')
    for sx in(-1,1):
        haarnadel(b,sx*(l/2-.17),-h+.14,.435,sx*.05,-.03);haarnadel(b,sx*(l/2-.17),h-.14,.425,sx*.05,.05)
def tisch(b,l,t,h=.75,gruppe=False):
    """weisse Platte, Kante aus Schichtholz, eine schwarze Saeule, flacher runder Fuss"""
    R_=bauchig(l,t,.045 if l<.7 else .06,.018 if max(l,t)<.7 else .035);scheibe(b,R_,h-.024,h,'weiss','schicht','holzkern',fase=.0)
    b.dreh([(.028,h-.006),(.028,h+.0015),(0,h+.0015)],'platte',None,12,(l*.30,t*.30,0)) if not gruppe else None
    for x in((-l*.32,l*.32) if gruppe else (0,)):
        g=max(.225,min(.31,max(l,t)*.24)) if not gruppe else .27
        b.dreh([(g,0),(g,.006),(g-.012,.012),(.06,.018),(.042,.030)],'schwarz',None,28,(x,0,0));b.rohr((x,0,.02),(x,0,h-.03),.040,'schwarz',None,14,deckel=False);b.box(x-.15,x+.15,-.02,.02,h-.036,h-.024,'schwarz');b.box(x-.02,x+.02,-.15,.15,h-.036,h-.024,'schwarz')
def stuhl(b,farbe):
    """einzelner Stuhl, Foto 1/5: Sitz mit gezogener Vorderkante, Lehne extra, Rohrgestell mit Griffbuegel oben"""
    m=farbe;schale(b,rund([V(.205,.462),V(-.155,.452),V(-.232,.425),V(-.245,.345)],.09,5),.435,m,.014,.05,.075,ruck=m)
    L=.42;P=[V(.268,.815),V(.246,.72),V(.232,.63),V(.226,.555)];schale(b,P,L,m,.013,.085,.07,ruck=m)
    for sx in(-1,1):
        x=sx*.175;stab(b,rund([(sx*.205,.275,.004),(x,.215,.44),(x,.247,.60),(x,.268,.70)],.08,4),.0105);stab(b,[(sx*.195,-.215,.004),(sx*.165,-.135,.438)],.0105)
        b.dreh([(.016,0),(.016,.010),(.011,.014)],'plastik',None,8,(sx*.205,.275,0));b.dreh([(.016,0),(.016,.010),(.011,.014)],'plastik',None,8,(sx*.195,-.215,0));stab(b,[(x,-.135,.434),(x,.205,.440)],.0095,5)
    stab(b,[(-.165,-.135,.434),(.165,-.135,.434)],.0095,5)
    stab(b,rund([(-.085,.262,.74),(-.083,.281,.885),(.083,.281,.885),(.085,.262,.74)],.038,5),.0095)
def hocker(b):
    b.dreh([(.178,0),(.178,.012),(.186,.02)],'schwarz',None,28);n=28;u0,v0,u1,v1,_=BI['streif']
    t=np.linspace(0,2*np.pi,n+1);cs=np.c_[np.cos(t),np.sin(t)];P=np.r_[np.c_[cs*.186,np.full(n+1,.02)],np.c_[cs*.186,np.full(n+1,.425)]];uu=np.abs(((t/np.pi*1.5)%2)-1);U=np.r_[np.c_[u0+(u1-u0)*uu,np.full(n+1,-v1)],np.c_[u0+(u1-u0)*uu,np.full(n+1,-v0)]];i=np.arange(n)
    b.tris(P,np.r_[np.c_[cs,np.zeros(n+1)]]*1. if 0 else np.r_[np.c_[cs,np.zeros(n+1)],np.c_[cs,np.zeros(n+1)]],U,(1,1,1,1),np.r_[np.c_[i,i+1,i+n+2],np.c_[i,i+n+2,i+n+1]],'bild')
    b.dreh([(.188,.425),(.190,.440),(.182,.452),(0,.456)],'papier',None,28)
def bankstueck(b,l=1.55):
    """ein Stueck der Bankinsel (Sitz zeigt nach -Y, Rueckenkante bei y = .28 am Steg)"""
    P=rund([V(.555,.905),V(.44,.905),V(.335,.43),V(.075,.462),V(.015,.448),V(.004,.355)],.085,6);schale(b,P,l-.006,'eiche',.020,.02,.03)
    for sx in(-1,1):haarnadel(b,sx*(l/2-.22),.12,.44,sx*.03,-.03,r=.009,sp=.10);haarnadel(b,sx*(l/2-.22),.36,.44,sx*.03,.05,r=.009,sp=.10)
    b.box(-l/2+.15,l/2-.15,.10,.13,.430,.444,'schwarz');b.box(-l/2+.15,l/2-.15,.33,.36,.412,.426,'schwarz')
def tafel_(b,x0,x1,y,z0,z1,nv,nh,pf,decke):
    """Tafel auf Pfosten: vorn und hinten weiss mit Streifenbild, Rand beige, Kern schwarz"""
    d=.10;b.box(x0,x1,y-d+.018,y+d-.018,z0+.01,z1-.01,'schwarz');
    for s in(-1,1):
        yy=y+s*d;b.box(x0,x1,min(yy,yy-s*.045),max(yy,yy-s*.045),z0,z1,'beige',bev=.004)
        with b.at(T((x0+x1)/2,yy+s*.0012,0,0 if s<0 else 180)):
            w=x1-x0-.05;h=z1-z0-.05;b.poly([(-w/2,0,z0+.025),(w/2,0,z0+.025),(w/2,0,z1-.025),(-w/2,0,z1-.025)],'tafelgrund');n=nv if s<0 else nh;bw=min(w,h*BI[n][4])*.80;b.bild(n,-bw/2,bw/2,(z0+z1)/2-bw/BI[n][4]/2,(z0+z1)/2+bw/BI[n][4]/2,-.0012,'bild_tafel')
    for x in pf:b.box(x-.03,x+.03,y-.03,y+.03,PL_Z,decke,'schwarz')
PL_Z=.91
def saeule(b,i):
    """Doppelsaeule Foto 5, Ursprung am Boden; Gast 1 steht bei -y, Gast 2 bei +y"""
    scheibe(b,ecken(.60,.27,.03,3),0,.05,'fuss','fuss',fase=.012)
    for x in(-.052,.052):b.box(x-.036,x+.036,-.038,.038,.045,.90,'fuss',bev=.005)
    b.box(-.018,.018,-.020,.020,.05,.9,'schwarz')
    for x in(-.09,.09):b.box(x-.018,x+.018,-.012,.012,2.19,3.17,'fuss')
    # Gehaeuse: Seitenansicht mit runden Ecken unten, zwei Schalen Ruecken an Ruecken
    R_=ecken(.62,1.33,.055,6);R_=[(x,z+1.535) for x,z in R_]
    b.box(-.29,.29,-.035,.035,.90,2.18,'kasten')
    for s in(-1,1):
        with b.at(T(0,0,0,0 if s<0 else 180)):
            f=.012;k=np.array(R_);m=V(0,1.535);q=k-m;inn=k-q/np.linalg.norm(q,axis=1,keepdims=True)*f
            yv=-.148;b.poly([(x,yv,z) for x,z in inn],'gehaeuse',holes=[[(-.262,yv,1.215),(.262,yv,1.215),(.262,yv,2.10),(-.262,yv,2.10)],[(-.075,yv,.965),(.075,yv,.965),(.075,yv,1.165),(-.075,yv,1.165)],[(.115,yv,.965),(.215,yv,.965),(.215,yv,1.055),(.115,yv,1.055)]])
            for a in range(len(k)):
                e=(a+1)%len(k);b.poly([(k[a][0],yv+f,k[a][1]),(k[e][0],yv+f,k[e][1]),(inn[e][0],yv,inn[e][1]),(inn[a][0],yv,inn[a][1])],'gehaeuse');b.poly([(k[a][0],-.03,k[a][1]),(k[e][0],-.03,k[e][1]),(k[e][0],yv+f,k[e][1]),(k[a][0],yv+f,k[a][1])],'gehaeuse')
            # Schirm hinter schwarzem Rand
            b.poly([(-.262,yv+.006,1.215),(.262,yv+.006,1.215),(.262,yv+.006,2.10),(-.262,yv+.006,2.10)],'plastik')
            for q0,q1 in(((-.262,1.215),(.262,1.215)),((.262,1.215),(.262,2.10)),((.262,2.10),(-.262,2.10)),((-.262,2.10),(-.262,1.215))):b.poly([(q0[0],yv,q0[1]),(q1[0],yv,q1[1]),(q1[0],yv+.006,q1[1]),(q0[0],yv+.006,q0[1])][::-1],'plastik')
            # Kartengeraet in seiner Mulde, Bonfach, Leser
            b.box(-.075,.075,-.05,-.048,.965,1.165,'kasten')
            for q0,q1 in(((-.075,.965),(.075,.965)),((.075,.965),(.075,1.165)),((.075,1.165),(-.075,1.165)),((-.075,1.165),(-.075,.965))):b.poly([(q0[0],yv,q0[1]),(q1[0],yv,q1[1]),(q1[0],-.05,q1[1]),(q0[0],-.05,q0[1])],'gehaeuse')
            for q0,q1 in(((.115,.965),(.215,.965)),((.215,.965),(.215,1.055)),((.215,1.055),(.115,1.055)),((.115,1.055),(.115,.965))):b.poly([(q0[0],yv,q0[1]),(q1[0],yv,q1[1]),(q1[0],-.08,q1[1]),(q0[0],-.08,q0[1])],'gehaeuse')
            b.poly([(.115,-.08,.965),(.215,-.08,.965),(.215,-.08,1.055),(.115,-.08,1.055)],'kasten');b.box(.13,.20,yv-.001,yv+.05,1.040,1.046,'plastik')
            with b.at(T(0,yv-.030,.985,0,-32)):b.box(-.040,.040,-.006,.026,0,.165,'plastik',bev=.006);b.bild('anzeige',-.030,.030,.095,.140,-.0072,'bild_an')
            for zz in range(3):
                for xx in range(3):
                    with b.at(T(0,yv-.030,.985,0,-32)):b.box(-.028+xx*.021,-.013+xx*.021,-.009,-.006,.016+zz*.021,.030+zz*.021,'fuss')
            b.box(-.225,-.165,yv-.003,yv+.002,1.055,1.125,'plastik',bev=.001);b.box(-.207,-.183,yv-.0036,yv-.003,1.078,1.102,'glas_dunkel' if 0 else 'kasten')
            for z in(1.19,.945):b.box(-.27,.27,yv-.0006,yv+.001,z-.0008,z+.0008,'fuss')
            b.marke(f'saeule{2*i+(1 if s<0 else 2)}_schirm',(0,yv+.0045,1.66),0);b.marke(f'saeule{2*i+(1 if s<0 else 2)}_karte',(0,yv-.05,1.08),0);b.marke(f'saeule{2*i+(1 if s<0 else 2)}_bon',(.165,yv-.02,.985),0);b.marke(f'saeule{2*i+(1 if s<0 else 2)}_code',(-.195,yv-.005,1.09),0)
    # Nummernhalter an der -x-Seite: je Gast ein weisser Halter mit Vorrat an Aufstellern
    for s in(-1,1):
        with b.at(T(-.31,s*.075,0,0 if s<0 else 180)):
            q=1 if s>0 else -1                                                # nach aussen = lokal q*x
            R2=[(q*x,z) for x,z in [(0,1.20),(.105,1.20),(.105,1.44),(.095,1.475),(.07,1.49),(.03,1.49),(0,1.47)]];R2=R2 if Polygon(R2).exterior.is_ccw else R2[::-1];b.platte(R2,.006,'gehaeuse')
            b.box(min(0,q*.11),max(0,q*.11),.0,.075,1.00,1.006,'gehaeuse')
            for k in range(2):
                with b.at(T(q*.056,-.008-k*.013,1.012-k*.012,0,-9)):
                    n=(i*2+(0 if s<0 else 1)+k)%8;b.box(-.0525,.0525,0,.003,0,.158,'papier');b.box(-.055,.055,.003,.0065,-.002,.160,'gelb')
            with b.at(T(q*.056,-.034,.988,0,-9)):b.marke(f'saeule{2*i+(1 if s<0 else 2)}_halter',(0,0,0),0)
# ---------------------------------------------------------------- Raum
Z_R=3.30;Z_H=3.15;Z_K=2.95;Z_B=3.17
def flaeche(b,p,q,z0,z1,mat,c=None):
    """senkrechte Wandflaeche von p nach q, Vorderseite rechts der Laufrichtung... von vorn gesehen links p, rechts q"""
    b.poly([(*p,z0),(*q,z0),(*q,z1),(*p,z1)],mat,c)
def sockel(b,x0,x1,y0,y1,h=.15):b.box(x0,x1,y0,y1,0,h,'schwarz',ohne='z')
def decke(b):
    b.poly([(1.0,7.37,Z_R),(18.9,7.37,Z_R),(18.9,1.0,Z_R),(1.0,1.0,Z_R)],'raster');b.poly([(1.0,10.5,Z_R),(4.32,10.5,Z_R),(4.32,7.37,Z_R),(1.0,7.37,Z_R)],'raster')
    # glattes Band vor den Fenstern
    b.poly([(.12,10.5,Z_B),(1.0,10.5,Z_B),(1.0,.12,Z_B),(.12,.12,Z_B)],'band');b.poly([(1.0,1.0,Z_B),(18.9,1.0,Z_B),(18.9,.12,Z_B),(1.0,.12,Z_B)],'band');flaeche(b,(1.0,1.0),(1.0,10.5),Z_B,Z_R,'band');flaeche(b,(18.9,1.0),(1.0,1.0),Z_B,Z_R,'band')
    # Abkofferung ueber den Theken
    b.poly([(4.32,12.,Z_K),(18.9,12.,Z_K),(18.9,7.37,Z_K),(4.32,7.37,Z_K)],'koffer');flaeche(b,(4.32,7.37),(15.86,7.37),Z_K,Z_R,'koffer');flaeche(b,(4.32,10.5),(4.32,7.37),Z_K,Z_R,'koffer')
    b.box(4.31,14.8,7.355,7.37,Z_K-.012,Z_K+.02,'schwarz')
    # Holzdecke
    x0,x1,y0,y1=6.61,14.80,3.0,6.09;b.poly([(x0,y1,Z_H),(x1,y1,Z_H),(x1,y0,Z_H),(x0,y0,Z_H)],'eiche_decke',uv=[(y1,-x0),(y1,-x1),(y0,-x1),(y0,-x0)])
    for p,q in(((x0,y0),(x1,y0)),((x1,y1),(x0,y1)),((x0,y1),(x0,y0))):flaeche(b,p,q,Z_H,Z_R,'eiche_dunkel')
    # Licht: Doppelstrahler in der Holzdecke, quadratische Strahler im Raster, kleine im Band, runde in der Abkofferung
    def strahler(x,y,z,g=.095,rund_=False,e=1.,w=75,ziel=None,farbe='#ffd6a8'):
        with b.at(None,'huelle'):
            b.box(x-g/2-.012,x+g/2+.012,y-g/2-.012,y+g/2+.012,z-.006,z,'gehaeuse' if not rund_ else 'alu',ohne='Z')
            b.poly([(x-g/2,y+g/2,z-.0075),(x+g/2,y+g/2,z-.0075),(x+g/2,y-g/2,z-.0075),(x-g/2,y-g/2,z-.0075)],'leucht')
        b.lampe((x,y,z-.03),ziel or (x,y,0),'spot',e,farbe,r=.04,w=w);b.decke.append([round(float(x),3),round(float(y),3),g])
    for x in np.arange(7.3,14.6,1.42):
        for y in(3.62,5.47):
            for d in(-.075,.075):strahler(x+d,y,Z_H,.085,e=.52,w=95)
    for x,y in((2.55,1.94),(2.55,3.81),(2.55,5.69),(2.55,7.56),(2.55,9.44),(4.44,1.94),(4.44,3.81),(4.44,5.69),(5.69,2.56),(5.69,6.94),(8.19,2.25),(10.06,2.25),(11.94,2.25),(13.81,2.25),(15.69,1.94),(17.56,1.94),(7.56,6.94),(9.44,6.94),(11.31,6.94),(13.19,6.94)):strahler(x,y,Z_R,.185,e=1.0,w=120,farbe='#ffe2c6' if x<3 else '#ffd6a8')
    # Fensterband: neutralweiss (Fotos 2 und 3), nicht warm wie im Raum; streift die Fliesen von oben
    for y in np.arange(.5,10.4,.73):strahler(.45,y,Z_B,.062,e=.50,w=62,farbe='#fff1e4',ziel=(.22,y,0.))
    for x in np.arange(1.25,18.8,.73):strahler(x,.45,Z_B,.062,e=.50,w=62,farbe='#fff1e4',ziel=(x,.22,0.))
    for x,y in((5.4,8.6),(7.2,8.6),(8.8,8.35),(10.4,8.35),(12.0,8.35),(13.6,8.35),(8.6,9.55),(10.2,9.55),(11.8,9.55),(13.4,9.55),(9.9,10.85),(11.4,10.85),(12.9,10.85),(15.1,11.3),(16.5,11.55)):strahler(x,y,Z_K,.12,True,e=.62,w=85)
    b.box(14.78,14.81,3.0,7.37,Z_B,Z_R,'schwarz')
    with b.at(None,'voll'):
        for x,y in((5.06,4.44),(12.56,7.0),(16.94,2.56),(3.19,8.19)):
            b.dreh([(0,Z_R-.012),(.105,Z_R-.012),(.125,Z_R-.004),(.125,Z_R)],'alu',None,20,(x,y,0));[b.dreh([(r,Z_R-.0135),(r+.012,Z_R-.0135)],'kasten',None,20,(x,y,0)) for r in(.03,.055,.08)]
        for x,y,z,m in((3.19,4.44,Z_R,'alu'),(5.06,8.0,Z_K,'alu'),(16.31,3.0,Z_R,'alu'),(11.3,8.95,Z_K,'alu'),(9.0,8.95,Z_K,'alu')):
            b.box(x-.29,x+.29,y-.29,y+.29,z-.010,z,m,ohne='Z')
            for k in range(1,5):
                g=.27-k*.052
                for p,q in(((x-g,y-g),(x+g,y-g)),((x+g,y-g),(x+g,y+g)),((x+g,y+g),(x-g,y+g)),((x-g,y+g),(x-g,y-g))):b.box(min(p[0],q[0])-.008,max(p[0],q[0])+.008,min(p[1],q[1])-.008,max(p[1],q[1])+.008,z-.013,z-.010,'kasten',ohne='Z')
        for x in(3.1,6.0,10.4,13.0,16.1):                                        # Gitter im Band
            b.box(x-.30,x+.30,.66,.94,Z_B-.008,Z_B,'alu',ohne='Z')
            for k in range(9):b.box(x-.285,x+.285,.685+k*.027,.697+k*.027,Z_B-.0095,Z_B-.008,'kasten',ohne='Z')
        for y in(2.7,5.2,7.7):
            b.box(.66,.94,y-.30,y+.30,Z_B-.008,Z_B,'alu',ohne='Z')
            for k in range(9):b.box(.685+k*.027,.697+k*.027,y-.285,y+.285,Z_B-.0095,Z_B-.008,'kasten',ohne='Z')
        for x,y,z in((4.9,1.5,Z_R),(6.3,7.9,Z_K),(16.9,1.3,Z_R)):b.dreh([(.055,z),(.055,z-.02),(.045,z-.035)],'gehaeuse',None,18,(x,y,0),);b.dreh([(0,z-.078),(.030,z-.066),(.045,z-.035)],'plastik',None,18,(x,y,0))
        for x,y in((2.0,.62),(9.0,.62),(.62,7.2)):b.dreh([(.05,Z_B),(.05,Z_B-.03),(.03,Z_B-.045),(0,Z_B-.047)][::-1],'gehaeuse',None,16,(x,y,0))
def fliesenwand(b,p,q,z0,z1,mat='creme'):flaeche(b,p,q,z0,z1,mat)
def waende(b):
    A=.20;B=.12
    # Front (Innenseite schaut nach +y: p rechts, q links von innen gesehen)
    def front(x0,x1,z0,z1,mat,y=A):b.poly([(x1,y,z0),(x0,y,z0),(x0,y,z1),(x1,y,z1)],mat)
    def profil_h(x,y0,y1,z0,z1):b.box(x-.012,x+.012,y0,y1,z0,z1,'schwarz')
    front(.20,2.80,.20,Z_B,'creme');b.box(.20,2.81,B,A+.012,0,.20,'schwarz',ohne='z');b.box(2.79,2.84,B-.05,A+.014,0,Z_B,'schwarz',ohne='z')
    b.box(2.80,7.0,.13,.235,2.66,Z_B,'alu',bev=.004);b.box(2.80,7.0,.12,.20,2.60,2.67,'alu')                       # Blende ueber dem Eingangsglas
    b.box(2.84,6.98,.140,.235,2.175,2.33,'alu',bev=.005);b.box(4.72,5.08,.232,.262,2.20,2.255,'plastik',bev=.006);b.box(4.86,4.94,.260,.264,2.215,2.235,'blau')      # Laufschiene mit Sensor
    front(6.98,8.45,.12,Z_B-.02,'creme');b.box(6.97,8.46,B,A+.012,0,.12,'schwarz',ohne='z');b.box(6.96,7.02,B-.04,A+.016,0,Z_B,'schwarz',ohne='z');b.box(8.40,8.46,B-.04,A+.016,0,Z_B,'schwarz',ohne='z');b.box(6.97,8.46,B,A+.014,Z_B-.10,Z_B,'schwarz')
    # Lattenfenster neben der Rueckgabe
    b.box(8.96,9.02,.13,.30,0,Z_B,'schwarz',ohne='z');b.box(11.98,12.06,.13,.30,0,Z_B,'schwarz',ohne='z');b.box(8.46,12.06,.12,.24,2.86,Z_B,'alu')
    b.box(9.0,12.0,.14,.28,.15,1.08,'eiche',ohne='zyxX');b.box(9.0,12.0,.12,.30,1.08,1.11,'eiche',bev=.004);b.box(9.0,12.0,.15,.285,0,.15,'schwarz',ohne='z');b.box(8.46,8.96,.12,.20,0,.10,'alu')
    front(12.06,13.62,.20,Z_B,'creme');b.box(12.05,13.63,B,A+.012,0,.20,'schwarz',ohne='z');b.box(13.60,13.66,B-.04,A+.014,0,Z_B,'schwarz',ohne='z');b.box(13.66,16.60,.13,.235,2.66,Z_B,'alu')
    front(16.64,18.90,.20,Z_B,'creme');b.box(16.62,18.9,B,A+.012,0,.20,'schwarz',ohne='z');b.box(16.60,16.66,B-.04,A+.014,0,Z_B,'schwarz',ohne='z');b.box(18.86,18.90,.20,.24,0,Z_B,'schwarz')
    # Fensterseite (schaut nach +x)
    def seite(y0,y1,z0,z1,mat,x=A):b.poly([(x,y0,z0),(x,y1,z0),(x,y1,z1),(x,y0,z1)],mat)
    seite(.20,1.23,.20,Z_B,'creme');b.box(B,A+.012,.20,1.24,0,.20,'schwarz',ohne='z');b.box(B,A+.014,1.225,1.255,0,Z_B,'schwarz',ohne='z');b.box(A-.01,A+.052,.19,.252,.20,Z_B,'schwarz',bev=.004,ohne='z')          # Eckleiste, auf dem Foto gut 5 cm breit
    seite(1.255,2.06,.15,Z_B,'eiche',.18);b.box(B,.19,1.25,2.08,0,.15,'schwarz',ohne='z');b.box(.04,.185,2.05,2.10,0,Z_B,'alu',ohne='z')
    for y0,y1 in((2.10,4.15),(4.72,5.96),(7.16,8.35)):
        b.box(.10,.27,y0,y1,.15,1.06,'eiche',ohne='zZ');b.box(.09,.285,y0,y1,1.06,1.09,'eiche',bev=.004);b.box(.10,.275,y0,y1,0,.15,'schwarz',ohne='z')
    b.box(.12,.42,4.15,4.72,.15,Z_B,'eiche',ohne='zZ');b.box(.13,.43,4.14,4.73,0,.15,'schwarz',ohne='z');b.box(.12,.42,8.35,8.65,.15,Z_B,'eiche',ohne='zZ');b.box(.12,.43,8.34,8.66,0,.15,'schwarz',ohne='z')
    b.box(.06,.20,2.08,8.36,2.80,Z_B,'alu',ohne='x')
    seite(8.65,9.02,.15,Z_B,'dunkel',.18);b.box(.10,.24,8.96,10.24,0,1.08,'eiche',ohne='zZ');b.box(.09,.26,8.94,10.26,1.08,1.11,'eiche',bev=.004);seite(10.22,10.5,.0,Z_B,'dunkel',.18);b.box(.05,.19,10.18,10.23,0,Z_B,'schwarz',ohne='z');b.box(.05,.19,8.98,9.03,0,Z_B,'schwarz',ohne='z');b.box(.06,.20,8.9,10.3,3.08,Z_B,'alu')
    # hinten links: dunkle Fliesen, Eichenbruestung
    flaeche(b,(.12,10.5),(4.32,10.5),0,Z_R,'dunkel');b.box(.12,4.30,10.42,10.5,.15,1.27,'eiche',ohne='zYxX');b.box(.12,4.30,10.40,10.5,1.27,1.30,'eiche',bev=.004);b.box(.12,4.30,10.415,10.5,0,.15,'schwarz',ohne='z')
    flaeche(b,(4.32,10.5),(4.32,9.4),0,Z_R,'dunkel')
    # O: neutral geschlossen
    with b.at(None,'huelle'):
        flaeche(b,(4.32,9.40),(7.82,9.40),1.0,Z_K,'eiche');flaeche(b,(7.82,9.40),(7.82,9.98) ,0,Z_K,'eiche') if 0 else None
        b.poly([(7.82,9.40,0),(7.82,10.70,0),(7.82,10.70,Z_K),(7.82,9.40,Z_K)],'eiche');flaeche(b,(7.82,10.70),(9.50,10.70),0,Z_K,'eiche');b.poly([(9.50,10.70,0),(9.50,11.33,0),(9.50,11.33,Z_K),(9.50,10.70,Z_K)],'eiche');b.box(9.49,9.52,10.69,10.72,0,Z_K,'kante')
    flaeche(b,(9.50,11.33),(13.95,11.33),0,Z_K,'riemchen');b.box(9.50,9.55,11.31,11.33,0,Z_K,'kante')
    # Durchgang zur Kueche
    flaeche(b,(13.95,12.0),(17.35,12.0),0,Z_K,'fliese_weiss');b.poly([(13.95,10.75,0),(13.95,12.,0),(13.95,12.,Z_K),(13.95,10.75,Z_K)],'riemchen');b.box(13.93,17.35,11.98,12.,0,.10,'alu')
    b.box(14.60,15.60,10.35,10.45,2.30,Z_K,'schwarz');b.box(13.93,13.97,10.6,10.77,0,Z_K,'schwarz');b.box(17.34,17.36,8.1,12.,0,Z_K,'wand') if 0 else flaeche(b,(17.35,12.),(17.35,8.1),0,Z_K,'eiche')
    # zweiter Eichenblock: Theke mit Rueckwand
    b.box(15.57,17.35,10.60,11.10,.15,.86,'eiche',ohne='zZX');b.box(15.55,17.35,10.57,11.12,.86,.90,'platte',bev=.004);b.box(15.59,17.35,10.62,11.1,0,.15,'schwarz',ohne='z');flaeche(b,(15.62,10.92),(17.35,10.92),.90,Z_K,'riemchen');b.poly([(17.35,11.1,0),(15.57,11.1,0),(15.57,11.1,Z_K),(17.35,11.1,Z_K)],'fliese_weiss');b.box(15.57,15.63,10.90,11.11,.90,Z_K,'schwarz')
    # Wand hinter der Ast-Trennwand (O, zu): dunkle Eiche, damit die Scheiben Tiefe haben
    b.poly([(14.80,8.10,0),(14.80,7.96,0),(14.80,7.96,Z_K),(14.80,8.10,Z_K)][::1],'eiche');b.poly([(17.4,8.10,0),(14.80,8.10,0),(14.80,8.10,Z_K),(17.4,8.10,Z_K)],'eiche')
    flaeche(b,(15.85,8.0),(15.85,3.75),0,Z_R,'eiche_dunkel');b.poly([(14.95,7.95,0),(15.85,7.95,0),(15.85,7.95,Z_R),(14.95,7.95,Z_R)],'eiche_dunkel');b.poly([(15.85,3.76,0),(14.95,3.76,0),(14.95,3.76,Z_R),(15.85,3.76,Z_R)],'eiche_dunkel')
    flaeche(b,(14.95,3.75),(21.9,3.75),0,Z_R,'eiche');b.box(14.95,21.9,3.72,3.75,0,.15,'schwarz',ohne='zY')
    for y in(4.6,5.9,7.2):b.box(15.32,15.42,y-.05,y+.05,Z_R-.012,Z_R-.004,'leucht');b.lampe((15.37,y,Z_R-.05),(15.6,y,0),'spot',.5,w=80,r=.04)
    # Endwand und Flur mit Tuer "privat"
    flaeche(b,(18.90,2.60),(18.90,.12),.15,Z_R,'eiche');b.box(18.885,18.90,.12,2.60,0,.15,'schwarz',ohne='z');b.box(18.88,19.06,2.58,2.62,0,Z_R,'schwarz',ohne='z')
    b.poly([(21.9,2.60,0),(18.9,2.60,0),(18.9,2.60,Z_R),(21.9,2.60,Z_R)],'wand');flaeche(b,(21.9,3.75),(21.9,2.60),0,Z_R,'wand');b.poly([(18.9,3.75,2.8),(21.9,3.75,2.8),(21.9,2.6,2.8),(18.9,2.6,2.8)],'band');b.box(18.88,18.92,2.6,3.75,2.79,Z_R,'schwarz')
    b.box(21.86,21.9,2.68,3.67,0,2.14,'schwarz',ohne='zX');b.box(21.845,21.875,2.73,3.62,.01,2.09,'kasten',ohne='zX');b.box(21.79,21.845,2.80,2.83,.98,1.12,'stahl')
    with b.at(T(21.843,3.175,0,90)) if 0 else b.at(T(21.843,3.175,0,-90)):b.bildb('privat',0,1.42,.42,0)
    b.box(20.0,20.4,3.0,3.3,2.785,2.80,'leucht_weich',ohne='Z');b.lampe((20.2,3.15,2.76),(20.2,3.15,0),'spot',.7,w=120)
def latten(b):
    for i in range(21):z=1.42+i*.071;b.box(9.02,11.98,.17,.205,z,z+.043,'eiche',ohne='xX')
    for x in(9.7,10.5,11.3):b.box(x-.012,x+.012,.205,.22,1.12,3.0,'schwarz')
    for i in range(21):z=1.18+i*.071;b.box(.15,.185,9.03,10.18,z,z+.043,'eiche',ohne='yY')
    for y in(9.35,9.85):b.box(.185,.20,y-.012,y+.012,1.11,Z_B,'schwarz')
def theken(b):
    # Thekenblock (Foto 4/5) mit zwei Tafeln darueber
    b.box(4.32,7.82,7.96,9.40,.15,1.01,'eiche',ohne='zZY');b.box(4.30,7.84,7.94,9.40,1.01,1.05,'platte',bev=.004);b.box(4.35,7.79,7.99,9.4,0,.15,'schwarz',ohne='z')
    for x in(5.49,6.66):b.box(x-.002,x+.002,7.957,7.962,.15,1.01,'schwarz')
    # McCafe-Theke
    def theke(x0,x1,y0,y1,li=True,re=True):
        b.box(x0,x1,y0,y1,.13,.835,'eiche',ohne='zZY'+('' if li else 'x')+('' if re else 'X'));b.box(x0+.02 if li else x0,x1-(.02 if re else 0),y0+.03,y1,0,.13,'schwarz',ohne='z');b.box(x0-.02 if li else x0,x1+(.02 if re else 0),y0-.02,y0+.02,.835,.875,'kante',bev=.004)
        b.box(x0-.02 if li else x0,x1+(.02 if re else 0),y0+.02,y1,.835,.872,'platte')
        if re:b.box(x1,x1+.02,y0,y1,.835,.875,'kante')
        if li:b.box(x0-.02,x0,y0,y1,.835,.875,'kante')
        b.poly([(x1,y1,0),(x0,y1,0),(x0,y1,.835),(x1,y1,.835)],'kasten')
    theke(7.83,11.83,9.98,10.68,False,False);theke(11.83,13.20,9.86,10.68);theke(14.00,14.65,10.20,10.75)
    for x in(9.16,10.49):b.box(x-.0015,x+.0015,9.977,9.982,.13,.835,'schwarz')
    with b.at(T(12.52,9.86,.40)):b.text('McCafé',.165,'gehaeuse',None,.022,'Inter-Bold',seite='gehaeuse')
    # Blende ueber der Theke, linke Ecke nach hinten
    b.box(9.65,14.80,9.86,9.93,2.49,Z_K,'eiche',ohne='zYX');b.box(9.65,14.80,9.85,9.94,2.45,2.49,'kante',bev=.004);b.poly([(9.65,11.33,2.49),(9.65,9.86,2.49),(9.65,9.86,Z_K),(9.65,11.33,Z_K)],'eiche');b.box(9.64,9.72,9.9,11.33,2.45,2.49,'kante');b.poly([(14.8,9.93,2.49),(9.72,9.93,2.49),(9.72,9.93,Z_K),(14.8,9.93,Z_K)],'kasten')
    # Bildschirme an der Riemchenwand
    for n,x0,x1 in(('preis1',10.64,11.21),('preis2',11.225,11.795)):b.box(x0,x1,11.285,11.33,1.72,2.26,'plastik',bev=.004);b.bild(n,x0+.012,x1-.012,1.732,2.248,11.2835,'bild_hell')
    b.box(12.62,13.72,11.285,11.33,1.42,2.36,'plastik',bev=.004);b.bild('werbung',12.632,13.708,1.44,2.34,11.2835,'bild_an')
    # Abholregal
    x0,x1,y0,y1=13.26,13.93,10.05,10.60
    b.box(x0,x0+.03,y0,y1,0,2.47,'schwarz',ohne='z');b.box(x1-.03,x1,y0,y1,0,2.47,'schwarz',ohne='z');b.box(x0+.03,x1-.03,y1-.02,y1,0,2.47,'schwarz',ohne='zxX');b.box(x0+.03,x1-.03,y0,y1-.02,2.40,2.47,'schwarz',ohne='xX');b.box(x0+.03,x1-.03,y0+.01,y1-.02,.02,.42,'papier',ohne='zxXY')
    for z in(.42,.80,1.18,1.56,1.90):b.box(x0+.03,x1-.03,y0+.015,y1-.02,z,z+.025,'kasten',ohne='xXY')
    b.box(x0+.02,x1-.02,y0-.02,y0+.005,1.93,2.45,'gehaeuse',bev=.003);b.bild('abholung',x0+.09,x1-.09,1.94,2.44,y0-.0212)
def insel(b):
    I=PL.INSEL;y=(I['y0']+I['y1'])/2
    b.box(I['x0'],I['x1'],y-.145,y+.145,.875,.905,'schwarz',bev=.004);b.box(I['x0']+.02,I['x1']-.02,y-.03,y+.03,.80,.875,'schwarz')
    for x in(I['x0']+.12,I['x0']+1.55,I['x0']+3.10,I['x1']-.12):b.box(x-.025,x+.025,y-.025,y+.025,0,.88,'schwarz');b.box(x-.20,x+.20,y-.05,y+.05,0,.012,'schwarz')
    b.box(I['x0'],I['x1'],y-.012,y+.012,.18,.86,'kasten')
    for i in range(3):
        x=I['x0']+.775+i*1.55
        with b.at(T(x,I['y0'],0,0)):bankstueck(b)
        with b.at(T(x,I['y1'],0,180)):bankstueck(b)
def tafeln(b):
    (a,e,y,z0,z1),(a2,e2,y2,z02,z12),T3,T4=PL.TAFELN
    tafel_(b,a,e,y,z0,z1,'moped','helm',(7.11,7.90),Z_H);tafel_(b,a2,e2,y2,z02,z12,'zahnrad','turm',(8.56,9.40),Z_H)
    global PL_Z
    PL_Z=1.05;tafel_(b,*T3,'turm','moped',(5.02,5.93),Z_K);tafel_(b,*T4,'helm','zahnrad',(6.52,7.53),Z_K);PL_Z=.91
def astwand(b):
    """schwarzer Rahmen, Glas, schraege unregelmaessige Pfosten, dazwischen helle Schraegstreifen (Foto 5); Vorderseite -x"""
    x0,x1,y0,y1,z0,z1=14.80,14.95,3.10,8.10,.95,3.17
    b.box(x0,x1,y0,y1-.13,.15,z0-.03,'eiche',ohne='zZ');b.box(x0-.02,x1+.02,y0-.02,y1-.13,z0-.03,z0,'eiche',bev=.004);b.box(x0+.01,x1-.01,y0+.01,y1-.13,0,.15,'schwarz',ohne='z')
    b.box(x0+.03,x1-.03,y0,y1-.13,z0,z0+.05,'schwarz');b.box(x0+.03,x1-.03,y0,y1-.13,z1-.05,z1+.0,'schwarz');b.box(x0+.03,x1-.03,y0,y0+.05,z0,z1,'schwarz')
    r=np.random.default_rng(3);P=[(y0+.05,y0+.05)]
    for k in range(1,5):P.append((y0+k*.98+r.uniform(-.10,.10),y0+k*.98+r.uniform(-.10,.10)+(-1)**k*.16))
    P.append((y1-.13,y1-.13));q=lambda k,z:P[k][0]+(P[k][1]-P[k][0])*(z-z0)/(z1-z0)
    for k in range(1,5):
        zk=(z0+z1)/2+r.uniform(-.3,.3);ym=q(k,zk)+(-1)**k*.07;pf=[(q(k,z0),z0),(ym,zk),(q(k,z1),z1)]
        for (ya,za),(ye,ze) in zip(pf[:-1],pf[1:]):
            d=.026
            for x,s in((x0+.035,-1),(x1-.035,1)):b.poly([(x,ya+d,za),(x,ya-d,za),(x,ye-d,ze),(x,ye+d,ze)][::1 if s<0 else -1],'schwarz')
            b.poly([(x0+.035,ya-d,za),(x1-.035,ya-d,za),(x1-.035,ye-d,ze),(x0+.035,ye-d,ze)],'schwarz');b.poly([(x1-.035,ya+d,za),(x0+.035,ya+d,za),(x0+.035,ye+d,ze),(x1-.035,ye+d,ze)],'schwarz')
    x=(x0+x1)/2
    for k in range(5):
        sg=(-1)**k;n=6
        for j in range(n):
            za=z0+.18+j*(z1-z0-.22)/n+r.uniform(-.04,.04);h=r.choice([.022,.06,.10],p=[.45,.35,.2]);st=sg*r.uniform(.10,.24);a=q(k,za)+.05;e=q(k+1,za)-.05
            c=lambda z:min(max(z,z0+.055),z1-.055)
            for s in(-1,1):b.poly([(x+s*.004,e,c(za+st)),(x+s*.004,a,c(za)),(x+s*.004,a,c(za+h)),(x+s*.004,e,c(za+st+h))][::1 if s<0 else -1],'lichtstreif' if h>.03 else 'schwarz')
    with b.at(None,'glas'):b.poly([(x,y1-.13,z0+.05),(x,y0+.05,z0+.05),(x,y0+.05,z1-.05),(x,y1-.13,z1-.05)],'glas_dunkel')
def rueckgabe(b):
    x0,x1,y0,y1=7.10,8.35,.205,.80
    b.box(x0,x1,y0,y1,.10,.94,'kasten',ohne='zy');b.box(x0+.02,x1-.02,y0,y1-.04,0,.10,'schwarz',ohne='z');b.box(x0-.012,x1+.012,y0,y1+.012,.94,.965,'plastik',bev=.004)
    for a,e in((x0+.05,x0+.60),(x0+.655,x1-.05)):
        for q in((a,e,y1-.002,y1+.012,.86,.895),(a,e,y1-.002,y1+.012,.13,.16),(a,a+.03,y1-.002,y1+.012,.16,.86),(e-.03,e,y1-.002,y1+.012,.16,.86)):b.box(*q,'schwarz')
        b.box(a+.05,e-.05,y1-.001,y1+.004,.62,.82,'plastik');b.box(a+.06,e-.06,y1+.003,y1+.010,.635,.805,'kasten',bev=.002);b.box((a+e)/2-.06,(a+e)/2+.06,y1+.010,y1+.022,.785,.797,'stahl')
    b.box(x0,x1,y0,y0+.04,.965,1.55,'eiche',ohne='zy');b.box(x0-.03,x0,y0,y0+.52,.965,1.62,'schwarz') if 0 else [b.box(x0-.015,x0+.015,y0+a,y0+e,z,o,'schwarz') for a,e,z,o in((0,.03,.96,1.62),(.50,.53,.96,1.62),(0,.53,1.59,1.62))]
    with b.at(T((x0+x1)/2,y0+.0415,0,180)):b.bildb('rueckgabe',0,1.20,.62)
    for i in range(6):b.box(x0+.12,x0+.56,y0+.10,y0+.43,.966+i*.011,.973+i*.011,'braun',bev=.002)                                            # Tablettstapel
def wagen(b):
    """Tablettwagen im Eichengehaeuse, offen nach -y (Foto 2)"""
    x0,x1,y0,y1=.45,1.25,9.0,9.75
    b.box(x0,x0+.03,y0,y1,.10,1.60,'eiche');b.box(x1-.03,x1,y0,y1,.10,1.60,'eiche');b.box(x0,x1,y0,y1,1.57,1.61,'eiche',bev=.004);b.box(x0+.03,x1-.03,y1-.03,y1,.10,1.57,'kasten',ohne='xX');b.box(x0+.01,x1-.01,y0+.02,y1,0,.10,'schwarz',ohne='z')
    for x in(x0+.03,x1-.036):b.box(x,x+.006,y0+.03,y1-.03,.10,1.57,'kasten',ohne='zZY')          # innen dunkel wie auf dem Foto
    for x in(x0+.09,x1-.09):
        for y in(y0+.05,y1-.09):b.box(x-.012,x+.012,y-.012,y+.012,.17,1.50,'stahl')
    for i in range(8):
        z=.32+i*.15
        for x,s in((x0+.10,1),(x1-.10,-1)):b.box(min(x,x+s*.045),max(x,x+s*.045),y0+.04,y1-.08,z,z+.004,'stahl');b.box(x-.002,x+.002,y0+.04,y1-.08,z,z+.03,'stahl')
        if i in(0,2,3,5,6):b.box(x0+.11,x1-.11,y0+.05,y0+.40,z+.005,z+.013,'braun',bev=.002);b.box(x0+.105,x1-.105,y0+.045,y0+.052,z+.004,z+.022,'braun')
    b.box(x0+.09,x1-.09,y0+.04,y1-.08,.16,.18,'stahl')
def vitrine(b):
    x0,x1,y0,y1,z0,z1=11.62,13.13,10.02,10.50,.875,1.50
    b.box(x0,x1,y0,y1,z0,z0+.05,'schwarz');b.box(x0,x1,y0,y1,z1-.04,z1,'schwarz');
    for x in(x0+.012,(x0+x1)/2,x1-.012):
        for y in(y0+.012,y1-.012):b.box(x-.012,x+.012,y-.012,y+.012,z0+.05,z1-.04,'schwarz')
    b.box(x0,x1,y1-.012,y1,z0+.05,z1-.04,'kasten')
    for z in(z0+.055,1.12,1.31):
        if z>1:b.box(x0+.02,x1-.02,y0+.03,y1-.02,z,z+.008,'stahl')
        b.box(x0+.03,x1-.03,y0+.03,y0+.045,z+(.172 if z<1.3 else .13),z+(.178 if z<1.3 else .136),'leucht_weich')
    b.lampe(((x0+x1)/2,y0+.1,1.44),((x0+x1)/2,y0+.25,.9),'flaeche',.35,r=.5)
    r=np.random.default_rng(8)
    def stueck(x,y,z,a):
        if a==0:b.dreh([(.0,.0),(.040,.0),(.050,.022),(.044,.042),(.0,.052)],'kuchen1',None,9,(x,y,z));b.dreh([(.046,.030),(.036,.050),(0,.056)],'kuchen3',None,9,(x,y,z))
        elif a==1:                                                              # Tortenstueck
            with b.at(T(x,y,z,r.uniform(-15,15))):
                for q,(h0,h1,m) in enumerate(((0,.02,'kuchen1'),(.02,.032,'kuchen2'),(.032,.052,'kuchen1'),(.052,.066,'kuchen2'))):b.prisma([(-.035,.05),(.0,-.06),(.035,.05)],h0,h1,m,oben=m if q==3 else None)
        elif a==2:b.box(x-.038,x+.038,y-.05,y+.05,z,z+.035,'kuchen3',bev=.005);b.box(x-.036,x+.036,y-.048,y+.048,z+.033,z+.040,'kuchen1',bev=.003)
        elif a==3:b.dreh([(.022,.0),(.052,.004),(.056,.018),(.048,.032),(.020,.034),(.016,.02),(.022,.0)],['kuchen4','kuchen3','kuchen2'][int(r.integers(3))],None,11,(x,y,z))
        else:b.dreh([(0,0),(.035,0),(.05,.03),(.052,.045),(.03,.065),(0,.07)],'kuchen4',None,9,(x,y,z))
    for zi,z in enumerate((z0+.05,1.128,1.318)):
        for i in range(9):
            x=x0+.10+i*.163
            if abs(x-(x0+x1)/2)<.05:continue
            a=(i//2+zi*2)%5;b.box(x-.07,x+.07,y0+.10,y1-.07,z,z+.006,'papier' if i%4 else 'platte')
            for y in(y0+.17,y0+.29,y1-.10-.04):stueck(x,y,z+.006,a)
            b.box(x-.022,x+.022,y0+.055,y0+.058,z,z+.03,'papier')
    with b.at(None,'glas'):
        b.poly([(x0+.02,y0+.006,z0+.05),(x1-.02,y0+.006,z0+.05),(x1-.02,y0+.006,z1-.04),(x0+.02,y0+.006,z1-.04)],'glas')
        for x,s in((x0+.006,1),(x1-.006,-1)):b.poly([(x,y1,z0+.05),(x,y0,z0+.05),(x,y0,z1-.04),(x,y1,z1-.04)][::s],'glas')
def geraete(b):
    # Kaffeemaschine, weiss, Bedienung nach hinten (+y), von vorn sieht man die Rueckseite mit runden Ecken (Foto 1)
    with b.at(T(10.0,10.33,.872)):
        scheibe(b,ecken(.46,.50,.05,5),.0,.05,'plastik','plastik');b.box(-.20,.20,-.23,-.03,.05,.42,'gehaeuse',bev=.02);b.box(-.225,.225,-.24,.22,.42,.60,'gehaeuse',bev=.03);b.box(-.226,.226,-.10,-.06,.44,.58,'rot',bev=.002) if 0 else None
        b.box(-.19,.19,.215,.225,.44,.58,'plastik');b.box(-.16,.16,-.03,.20,.045,.055,'stahl')
        with b.at(T(0,.2265,0,180)):b.bild('maschine',-.10,.10,.445,.575)
        for x in(-.09,.09):b.rohr((x,.12,.34),(x,.12,.42),.018,'stahl',None,10);b.box(x-.03,x+.03,.09,.15,.33,.35,'plastik')
        b.dreh([(.05,.60),(.075,.74),(.077,.745),(0,.75)],'glas' if 0 else 'kasten',None,16,(-.10,-.02,0));b.dreh([(.05,.60),(.075,.74),(.077,.745),(0,.75)],'kasten',None,16,(.10,-.02,0))
        b.box(-.20,.20,-.2415,-.2395,.455,.475,'kante')
        for i in range(7):b.box(-.13,.13,-.2312,-.2295,.12+i*.026,.129+i*.026,'plastik')
        for x in(-.165,.165):b.box(x-.006,x+.006,-.2315,-.2295,.07,.40,'fuss')
        b.box(-.05,.05,-.2415,-.2395,.51,.545,'fuss');b.rohr((.215,.06,.40),(.235,.11,.20),.006,'stahl',None,8)
    with b.at(T(9.45,10.32,.872)):                                              # Muehle, Milchkuehler, Tassen
        b.box(-.12,.12,-.18,.18,0,.40,'plastik',bev=.015);b.dreh([(.06,.40),(.09,.56),(.092,.57),(0,.575)],'kasten',None,16,(0,0,0))
    for i in range(7):
        x,y=8.55+(i%4)*.095,10.25+(i//4)*.10
        for k in range(3-(i%2)):b.dreh([(.024,k*.055),(.034,k*.055+.05),(.036,k*.055+.055),(.030,k*.055+.052),(0,k*.055+.02)],'gehaeuse',None,12,(x,y,.872))
    b.dreh([(.045,0),(.055,.02),(.06,.09),(.035,.15),(.028,.185),(.034,.20),(.026,.198),(0,.12)],'gelb',None,18,(11.98,10.18,1.50));r=np.random.default_rng(2)
    for i in range(9):a=r.uniform(0,6.28);q=r.uniform(.05,.12);h=r.uniform(.14,.26);stab(b,rund([(11.98,10.18,1.68),(11.98+q*.4*math.cos(a),10.18+q*.4*math.sin(a),1.70+h*.5),(11.98+q*math.cos(a),10.18+q*math.sin(a),1.70+h)],.05,2),.0022,4,'gruen');b.dreh([(0,-.02),(.014,-.006),(.012,.012),(0,.022)],['gelb','papier','kuchen4'][i%3],None,7,(11.98+q*math.cos(a),10.18+q*math.sin(a),1.70+h))
    b.dreh([(.050,0),(.050,.10),(.048,.10),(0,.02)],'stahl',None,16,(11.12,10.20,.872));[b.rohr((11.12+.02*math.cos(i*1.3),10.20+.02*math.sin(i*1.3),.89),(11.12+.045*math.cos(i*1.3),10.20+.045*math.sin(i*1.3),1.05),.004,'papier',None,5) for i in range(8)]
    b.box(10.62,10.86,10.12,10.34,.872,.96,'kasten',bev=.006);b.box(10.64,10.84,10.14,10.32,.955,.965,'papier')
    with b.at(T(11.42,10.12,.875,12)):                                            # Aufsteller
        b.bild('karte',-.075,.075,.0,.212,-.03);b.poly([(.075,.03,0),(-.075,.03,0),(-.075,-.028,.212),(.075,-.028,.212)],'platte')
    # Kasse
    with b.at(T(12.05,10.30,.875)) if 0 else b.at(T(8.95,10.25,.872)):b.box(-.16,.16,-.02,.02,.12,.36,'plastik',bev=.006);b.box(-.03,.03,-.03,.05,0,.14,'plastik');b.box(-.12,.12,-.08,.10,0,.015,'plastik')
    # Drahtregal in der Kueche
    for x in(14.02,14.52):
        for y in(11.62,11.94):b.rohr((x,y,0),(x,y,1.85),.011,'stahl',None,8)
    for z in(.25,.70,1.15,1.60):
        b.box(14.02,14.52,11.62,11.635,z,z+.02,'stahl');b.box(14.02,14.52,11.925,11.94,z,z+.02,'stahl')
        for i in range(10):b.box(14.03+i*.053,14.035+i*.053,11.63,11.93,z+.012,z+.018,'stahl')
    for x,z,g,m in((14.14,.72,.12,'gehaeuse'),(14.36,.72,.10,'papier'),(14.2,1.17,.13,'papier'),(14.4,1.62,.11,'gehaeuse'),(14.15,.27,.13,'kasten')):b.box(x-g*.7,x+g*.7,11.68,11.90,z,z+g*1.5,m,bev=.006)
    # Ausgabebrett in der Kueche fuer Tabletts
    b.box(14.68,15.52,11.72,11.98,.97,1.0,'stahl',bev=.004);[b.box(x-.012,x+.012,11.74,11.98,.80,.97,'stahl') for x in(14.8,15.4)]
def kleinkram(b):
    # Rippenmatte mit Rahmen, Glasschutz am Eingang, Bodengitter
    x0,y0,x1,y1=3.97,.25,5.96,1.62;b.poly([(x0,y0,.004),(x1,y0,.004),(x1,y1,.004),(x0,y1,.004)],'matte')
    for q in((x0-.02,x1+.02,y0-.02,y0),(x0-.02,x1+.02,y1,y1+.02),(x0-.02,x0,y0,y1),(x1,x1+.02,y0,y1)):b.box(*q,0,.006,'alu',ohne='z')
    for a,e in((3.62,4.30-.30),(5.80,6.52)):
        a,e=(3.60,3.92) if a<5 else (5.88,6.56)
        with b.at(None,'glas'):
            for s,y in((1,.226),(-1,.214)):b.poly([(e,y,.06),(a,y,.06),(a,y,2.15),(e,y,2.15)][::s],'glas')
        for z in(.045,2.12):
            for x in(a+.05,e-.05):b.box(x-.022,x+.022,.200,.240,z,z+.055,'stahl',bev=.004)
    b.box(.30,1.0,6.34,6.46,0,.005,'alu',ohne='z');[b.box(.32+i*.028,.333+i*.028,6.355,6.445,.005,.0065,'kasten',ohne='z') for i in range(24)]
    b.box(3.0,6.8,.20,.23,0,.004,'alu',ohne='z')
    # Notausgang ueber der Tuer zur Terrasse, haengt quer
    with b.at(T(.62,6.56,2.86,90)):
        b.box(-.152,.152,.0,.02,0,.205,'gehaeuse',bev=.004);b.bild('ausgang',-.148,.148,.004,.201,-.001,'bild_hell');b.rohr((-.1,.01,.205),(-.1,.01,.31),.005,'stahl',None,6);b.rohr((.1,.01,.205),(.1,.01,.31),.005,'stahl',None,6)
    with b.at(T(4.9,.24,2.42,180)):b.box(-.152,.152,.0,.02,0,.205,'gehaeuse',bev=.004);b.bild('ausgang',-.148,.148,.004,.201,-.001,'bild_hell')
    # Steckdosen
    def dose(x,y,z,rz):
        with b.at(T(x,y,z,rz)):
            b.box(-.078,.078,-.010,0,-.04,.04,'plastik',bev=.003)
            for q in(-.037,.037):b.box(q-.034,q+.034,-.013,-.010,-.034,.034,'schwarz',bev=.002);b.dreh([(0,.0),(.0195,.0),(.0215,.003)],'kasten',None,14,(0,0,0)) if 0 else b.poly([(q+.0195*math.cos(t),-.0134,.0195*math.sin(t)) for t in np.linspace(0,2*np.pi,15)[:-1]],'plastik')
    dose(.275,5.20,.82,90);dose(.205,1.06,.82,90);dose(.275,3.05,.82,90);dose(3.0,10.418,.62,0);dose(12.9,.215,.42,180)
    # kleine graue Kegelleuchten (Foto 2)
    for y in(8.7,9.7):
        b.dreh([(.05,Z_R),(.05,Z_R-.03),(.006,Z_R-.04)][::-1],'alu',None,14,(1.55,y,0));b.rohr((1.55,y,2.36),(1.55,y,Z_R),.003,'schwarz',None,4,deckel=False);b.dreh([(.105,2.10),(.108,2.105),(.040,2.31),(.022,2.36),(0,2.362)],'alu',None,24,(1.55,y,0));b.dreh([(0,2.135),(.088,2.135)][::1],'leucht_weich',None,18,(1.55,y,0));b.poly([(1.55+.092*math.cos(t),y+.092*math.sin(t),2.132) for t in np.linspace(0,-2*np.pi,19)[:-1]],'leucht_weich');b.lampe((1.55,y,2.10),(1.55,y,0),'spot',.35,w=100)
    # zwei rote Trommellampen
    for x in(15.0,16.6):
        y=1.05;b.dreh([(.50,1.98),(.50,2.36)],'lampe_rot',None,40,(x,y,0));b.dreh([(.494,2.36),(.494,1.98)],'lampe_innen',None,40,(x,y,0));b.poly([(x+.488*math.cos(t),y+.488*math.sin(t),2.02) for t in np.linspace(0,-2*np.pi,33)[:-1]],'lampe_innen')
        b.dreh([(.494,1.978),(.502,1.978),(.502,1.984)],'gehaeuse',None,40,(x,y,0))
        for a in(.5,2.6,4.7):b.rohr((x+.30*math.cos(a),y+.30*math.sin(a),2.36),(x,y,2.85),.002,'gehaeuse',None,4,deckel=False)
        b.rohr((x,y,2.85),(x,y,Z_R),.004,'gehaeuse',None,5,deckel=False);b.dreh([(.05,Z_R),(.05,Z_R-.03),(0,Z_R-.032)][::-1],'gehaeuse',None,14,(x,y,0));b.lampe((x,y,1.97),(x,y,0),'flaeche',1.0,'#ffb48c',r=.45);b.lampe((x,y,2.40),(x,y,3.3),'flaeche',.3,'#ff9a70',r=.45)
    # gerahmte Streifenbilder und Aushang an der Endwand
    for y,n in((2.10,'moped'),(1.30,'zahnrad')):
        with b.at(T(18.90,y,1.37,-90)):b.box(-.335,.335,-.028,0,0,.95,'schwarz',bev=.004);b.poly([(-.30,-.0285,.035),(.30,-.0285,.035),(.30,-.0285,.915),(-.30,-.0285,.915)],'gehaeuse');w=.58;h=w/BI[n][4];b.bild(n,-w/2,w/2,.475-h/2,.475+h/2,-.0292)
    with b.at(T(18.90,2.18,.50,-90)):b.box(-.20,.20,-.012,0,0,.56,'gehaeuse',bev=.002);b.bild('aushang',-.19,.19,.014,.546,-.0128)
    with b.at(T(17.9,.2015,0,180)):b.bildb('linien',0,1.45,1.1)
    # Aufsteller auf ein paar Tischen und dem Gruppentisch, Blumen, Serviettenspender
    for q in PL.schilder(PL.orte()[0]):                                          # Orte und Pruefung in wz_mcd_plan.py; Zelt aus zwei bedruckten Seiten
        u0,v0,u1,v1,_=BI['karte'];K=[(-.048,-.022,0),(.048,-.022,0),(.048,-.0012,.136),(-.048,-.0012,.136)];I=[(x,y+.0009,z) for x,y,z in K]
        for w in(0,180):
            with b.at(T(*q['ort'],q['hoch'],q['dreh']+w)):b.poly(K,'bild',uv=[(u0,-v1),(u1,-v1),(u1,-v0),(u0,-v0)]);b.poly(I[::-1],'platte')
    for x,y in((5.2,8.7),(6.9,8.7)):b.box(x-.10,x+.10,y-.07,y+.07,1.05,1.20,'kasten',bev=.008);b.box(x-.07,x+.07,y-.072,y-.069,1.08,1.17,'papier')
    b.box(5.75,6.30,8.55,8.90,1.05,1.075,'braun',bev=.004);b.box(5.77,6.28,8.57,8.88,1.075,1.10,'braun',bev=.004)
    # runde Deckenhaenger ueber der Theke
    for x in(11.55,13.75):
        for s in(-1,1):
            with b.at(T(x,9.60,2.40,0 if s<0 else 180)):
                u0,v0,u1,v1,_=BI['rund'];t=np.linspace(0,2*np.pi,25)[:-1];b.poly([(.155*math.cos(a),-.003,.155*math.sin(a)) for a in t],'bild',uv=[((u0+u1)/2+(u1-u0)/2*math.cos(a),-(v0+v1)/2+(v1-v0)/2*math.sin(a)) for a in t])
        b.rohr((x,9.60,2.555),(x,9.60,Z_K),.0015,'gehaeuse',None,4,deckel=False)
    # Tuerschliesser an der Terrassentuer
    b.box(.13,.175,6.10,6.38,2.20,2.26,'alu',bev=.004);b.box(.15,.165,6.36,6.72,2.27,2.285,'alu')
def moebel(b):
    for x,y,bl,f,l,t,s in PL.BAENKE:
        with b.at(T(x,y,0,bl+90)):zweisitzer(b,f,l,t,f=='rot')
    for t in PL.daten()['tische']:
        l,q=t['masse']
        with b.at(T(*t['mitte'],0,0 if l>=q or l==q else 90)):tisch(b,max(l,q),min(l,q),t['hoch'],l>3)
    insel(b)
    for i,(x,y) in enumerate(PL.SAEULEN):
        with b.at(T(x,y,0)):saeule(b,i)
def grob(b):
    """dieselben Moebel als einfache Koerper fuer den Blick von draussen (25 bis 110 m)"""
    FA={'gelb':'gelb','strich':'papier','rot':'rot','hell':'hell','braun':'braun'}
    for x,y,bl,f,l,t,s in PL.BAENKE:
        with b.at(T(x,y,0,bl+90)):b.box(-l/2,l/2,-t/2,t/2,.40,.46,FA[f]);b.box(-l/2,l/2,t/2-.05,t/2,.46,.84,FA[f],ohne='z')
    for t in PL.daten()['tische']:
        (x,y),(l,q)=t['mitte'],t['masse'];b.box(x-l/2,x+l/2,y-q/2,y+q/2,.725,.75,'weiss');b.box(x-.04,x+.04,y-.04,y+.04,0,.725,'schwarz',ohne='zZ')
    I=PL.INSEL
    for s,y0,y1 in((0,3.54,4.0),(1,4.46,4.92)):b.box(I['x0'],I['x1'],y0,y1,.42,.46,'eiche')
    b.box(I['x0'],I['x1'],4.0,4.46,.42,.90,'eiche')
    for s in PL.daten()['stuehle']:
        x,y=s['ruhe']
        with b.at(T(x,y,0,s['blick']+90)):
            f=FA.get(s['farbe'],'papier')
            if s['art']=='hocker':b.box(-.17,.17,-.17,.17,0,.45,'papier')
            else:b.box(-.21,.21,-.22,.20,.43,.46,f);b.box(-.21,.21,.22,.25,.55,.81,f)
    for x,y in PL.SAEULEN:
        b.box(x-.31,x+.31,y-.148,y+.148,.87,2.20,'gehaeuse');b.box(x-.08,x+.08,y-.04,y+.04,0,.87,'fuss')
        for s in(-1,1):b.poly([(x+s*.225,y+s*.150,1.26),(x-s*.225,y+s*.150,1.26),(x-s*.225,y+s*.150,2.06),(x+s*.225,y+s*.150,2.06)],'bild_an',uv=[(BI['start'][0 if k in(1,2) else 2],-BI['start'][3 if k<2 else 1]) for k in range(4)][::1])
    b.box(.45,1.25,9.0,9.75,0,1.6,'eiche');b.box(11.62,13.13,10.02,10.5,.875,1.5,'kasten')
def alles():
    b=Raum()
    b.poly([(.05,.05,0),(22.0,.05,0),(22.0,12.1,0),(.05,12.1,0)],'boden')
    decke(b);waende(b);theken(b);astwand(b);tafeln(b)
    with b.at(None,'voll'):latten(b);moebel(b);rueckgabe(b);wagen(b);vitrine(b);geraete(b);kleinkram(b)
    with b.at(None,'grob'):grob(b)
    b.stack=[np.eye(4)]
    for f in('gelb','braun','strich'):
        with b.at(None,'stuhl_'+f):stuhl(b,f)
    with b.at(None,'hocker'):hocker(b)
    with b.at(None,'sonde'):b.poly([(0,0,.80),(22.,0,.80),(22.,12.2,.80),(0,12.2,.80)],'wand')                  # nur fuer das Licht: waagrechtes Netz in Tischhoehe
    return b
# ---------------------------------------------------------------- Lichtkarte: Flecken packen
LICHT=1536;DICHTE={'boden':44.,'decke':20.}
def packen(b):
    """je tris()-Aufruf ein Fleck; Rueckgabe {(teil,mat,i):(u0,v0,maszstab,umin)}; Regalpacken nach Hoehe"""
    J=[]
    for (t,m),L in b.d.items():
        if t.startswith(('stuhl','hocker','grob')):continue
        for i,(P,N,U,C,F) in enumerate(L):
            k=1.
            if m.startswith('bild'):                                             # Bild-UV sind keine Meter: aus der Lage nehmen
                n=N[0];q=np.c_[P[:,0]*n[1]*-1+P[:,1]*n[0],P[:,2]] if abs(n[2])<.9 else P[:,:2];U2=q
            else:U2=np.asarray(U,float)
            a=U2.min(0);g=np.ptp(U2,0);fl=g[0]*g[1];d=44. if m=='boden' else 9. if t=='sonde' else 26. if fl>6 else 40. if fl>.02 else 34.
            J.append([(t,m,i),U2,a,g,d])
    def versuch(f):
        R_=[(max(1,math.ceil(g[0]*d*f))+3,max(1,math.ceil(g[1]*d*f))+3,k) for k,(_,_,_,g,d) in enumerate(J)];R_.sort(key=lambda q:(-q[1],-q[0]));x=y=h=0;O={}
        for w,hh,k in R_:
            if x+w>LICHT:x=0;y+=h;h=0
            if h==0:h=hh
            if y+hh>LICHT or w>LICHT:return None
            O[k]=(x,y,w,hh);x+=w
        return O,y+h
    lo,hi=.05,3.
    for _ in range(18):
        f=(lo+hi)/2
        if versuch(f):lo=f
        else:hi=f
    O,h=versuch(lo);D={}
    for k,(s,U2,a,g,d) in enumerate(J):
        x,y,w,hh=O[k];D[s]=np.c_[x+1.5+(U2[:,0]-a[0])/max(g[0],1e-6)*(w-3),y+1.5+(U2[:,1]-a[1])/max(g[1],1e-6)*(hh-3)]/LICHT
    print('Lichtkarte: %d Flecken, Faktor %.2f, Hoehe %d'%(len(J),lo,h));return D
def netze(b,uv2):
    """{teil:{flaeche:(P,N,U,U2,C,F)}} fertig fuer GLB und Backen; P in GLB-Lage"""
    E={};sg=None
    for (t,m),L in b.d.items():
        if (t,m,0) in uv2 and t=='sonde':sg=uv2[(t,m,0)];sp=L[0][0]
    if sg is not None:A=(sg[2]-sg[0])/(sp[2,:2]-sp[0,:2]);A0=sg[0]-sp[0,:2]*A
    for (t,m),L in b.d.items():
        fl,la,to,ra,me,le=ST[m];C0=np.array(srgb(to));ix=SN.index(m)
        for i,(P,N,U,C,F) in enumerate(L):
            U=np.array(U,float)
            if fl=='flaeche':U=U/np.array(LK[la])
            elif fl=='boden':U=P[:,:2]/2.8
            elif fl=='eiche':U=U/1.83
            if fl!='bild':U[:,1]=-U[:,1]
            else:U[:,1]=-U[:,1]
            c=np.c_[np.clip(C[:,:3]*C0,0,1),np.full(len(P),ix/255)]
            U2=uv2.get((t,m,i))
            if U2 is None:U2=P[:,:2]*A+A0                                        # grob: Licht aus dem waagrechten Netz
            E.setdefault(t,{}).setdefault(fl,[]).append((np.c_[P[:,0],P[:,2],-P[:,1]],np.c_[N[:,0],N[:,2],-N[:,1]],U,U2,c,F))
    Z={}
    for t,D in E.items():
        for fl,L in D.items():
            o=0;Q=[[] for _ in range(6)]
            for q in L:
                for k in range(5):Q[k].append(q[k])
                Q[5].append(q[5]+o);o+=len(q[0])
            P,N,U,U2,C,F=[np.concatenate(q) for q in Q];ar=np.linalg.norm(np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]),axis=1);Z.setdefault(t,{})[fl]=(P,N,U,U2,C,F[ar>1e-10])
    return Z,(A.tolist(),A0.tolist())
def schreiben(b,Z,sonde,name='mcd_innen'):
    bin_=bytearray();acc=[];views=[];meshes=[];nodes=[]
    fl=sorted({f for t,D in Z.items() if t!='sonde' for f in D})
    def add(a,ty,ct,tgt,mm=False,nrm=False):
        while len(bin_)%4:bin_.append(0)
        views.append(dict(buffer=0,byteOffset=len(bin_),byteLength=a.nbytes,target=tgt));bin_.extend(a.tobytes());d=dict(bufferView=len(views)-1,componentType=ct,count=len(a),type=ty)
        if mm:d['min']=[float(q) for q in a.min(0)];d['max']=[float(q) for q in a.max(0)]
        if nrm:d['normalized']=True
        acc.append(d);return len(acc)-1
    for t in sorted(Z):
        if t=='sonde':continue
        pr=[];n=0
        for f in sorted(Z[t]):
            P,N,U,U2,C,F=Z[t][f];N=N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9);T4=tangenten(P,N,U,F)
            key=np.c_[np.round(P*20000),np.round(N*300),np.round(U*8000),np.round(U2*LICHT*16),np.round(C*65535)].astype(np.int64);_,ix,inv=np.unique(key,axis=0,return_index=True,return_inverse=True);F=inv.reshape(-1)[F]
            at=dict(POSITION=add(P[ix].astype('<f4'),'VEC3',5126,34962,True),NORMAL=add(N[ix].astype('<f4'),'VEC3',5126,34962),TANGENT=add(T4[ix].astype('<f4'),'VEC4',5126,34962),TEXCOORD_0=add(U[ix].astype('<f4'),'VEC2',5126,34962),TEXCOORD_1=add(U2[ix].astype('<f4'),'VEC2',5126,34962),COLOR_0=add(np.round(C[ix]*65535).astype('<u2'),'VEC4',5123,34962,nrm=True))
            pr.append(dict(attributes=at,indices=add(F.astype('<u4').reshape(-1),'SCALAR',5125,34963),material=fl.index(f)));n+=len(F)
        meshes.append(dict(name=t,primitives=pr));nodes.append(dict(name=t,mesh=len(meshes)-1));print('  %-13s %6d Dreiecke, %d Flaechen'%(t,n,len(pr)))
    for n,M in b.knoten:                                                        # leere Knoten: x = quer, y = hoch, +z = lokal -Y
        ex,ey,ez=M[:3,0],M[:3,2],-M[:3,1];g=lambda v:[float(v[0]),float(v[2]),float(-v[1])];Q=np.array([g(ex),g(ey),g(ez)]).T;p=g(M[:3,3]);nodes.append(dict(name=n,matrix=[*Q[:,0].tolist(),0,*Q[:,1].tolist(),0,*Q[:,2].tolist(),0,*p,1]))
    J=dict(asset=dict(version='2.0',generator='zweitakt mcd'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,materials=[dict(name=f,pbrMetallicRoughness=dict(baseColorFactor=[1,1,1,1],metallicFactor=0,roughnessFactor=.8)) for f in fl],accessors=acc,bufferViews=views,buffers=[dict(byteLength=len(bin_)+(-len(bin_)%4))])
    js=json.dumps(J,separators=(',',':')).encode();js+=b' '*(-len(js)%4);bin_+=b'\0'*(-len(bin_)%4);p=f'{MCD}/{name}.glb'
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(bin_)));f.write(struct.pack('<II',len(js),0x4E4F534A)+js);f.write(struct.pack('<II',len(bin_),0x004E4942)+bin_)
    os.replace(p+'.neu',p);par=[[LN_.index(ST[m][1]) if ST[m][0]=='flaeche' else 0,ST[m][3],ST[m][4],ST[m][5]] for m in SN]
    q=f'{MCD}/{name}.json';open(q+'.neu','w').write(json.dumps(dict(_='von blender/wz_mcd_innen.py',stoffe=SN,par=par,sonde=sonde,licht_max=LICHTMAX,decke=b.decke,decke_z=3.2)));os.replace(q+'.neu',q);print(p,os.path.getsize(p)//1024,'KB')
LICHTMAX=4.
def tangenten(P,N,U,F):
    a,b_,c=P[F[:,0]],P[F[:,1]],P[F[:,2]];u=U[F[:,1]]-U[F[:,0]];v=U[F[:,2]]-U[F[:,0]];d=u[:,0]*v[:,1]-v[:,0]*u[:,1];d=np.where(np.abs(d)<1e-12,1e-12,d);t=((b_-a)*v[:,1:2]-(c-a)*u[:,1:2])/d[:,None];bt=((c-a)*u[:,0:1]-(b_-a)*v[:,0:1])/d[:,None];X=np.zeros_like(P);Y=np.zeros_like(P)
    for k in range(3):np.add.at(X,F[:,k],t);np.add.at(Y,F[:,k],bt)
    X-=N*(X*N).sum(1,keepdims=True);l=np.linalg.norm(X,axis=1,keepdims=True);e=np.cross(N,np.where(np.abs(N[:,1:2])<.9,[[0,1,0]],[[1,0,0]]));X=np.where(l>1e-9,X/np.maximum(l,1e-9),e/np.linalg.norm(e,axis=1,keepdims=True));w=np.where((np.cross(N,X)*Y).sum(1)<0,-1.,1.)
    return np.c_[X,-w]
def bauen(schreibe_=True):
    b=alles();uv=packen(b);Z,s=netze(b,uv)
    if schreibe_:schreiben(b,Z,s)
    return b,Z,s
if __name__=='__main__':
    import time;t=time.time();bauen();print('%.1f s'%(time.time()-t))
