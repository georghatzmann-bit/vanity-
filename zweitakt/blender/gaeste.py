#!/usr/bin/env python3
"""GAESTE im Schnellrestaurant: 11 der 12 erfundenen Leute aus passanten.py (gleiche Farbblaetter), aber feinere Netze mit Fingern, Mund und Lidern und eigene Bewegungen.
Aufruf: python3 blender/gaeste.py [name ...]        (braucht $ZT_FIG/dl wie passanten.py, rund 25 s je Person; Teilstand bleibt in $ZT_GAST liegen)
Ergebnis: game/assets/models/gaeste/gaeste.json + gaeste.bin (je Person ein gepacktes Stueck). Gelesen von scripts/life/leute.gd gast(name), genutzt von scripts/shop/mcd_gaeste.gd.
Alle Haende werden auf das gerechnet, was sie halten (zwei Gelenke, genau geloest); der Weg der Sachen steht als eigene Spur im selben Stueck.
Masse der Szene (Ursprung = Boden unter der Sitzmitte, Blick -z): Sitz .45, Tischplatte .75, Tischkante .24 vor der Sitzmitte (KANTE), Tablettmitte .165 dahinter.
Auf dem Tablett (x rechts, z zum Esser): Burger (-.02,.045) · Pommes (-.125,-.075) · Becher (.140,-.070). Handy liegt rechts neben dem Tablett."""
import os,sys,json,zlib
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import figuren_koerper as KO, passanten as P
from passanten import G,Rx,Ry,Rz,kuerz,SYS,in_feld
AUS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/gaeste/');ZW=os.environ.get('ZT_GAST','/tmp/zt_gast');FPS=15.
FI=['fa_l','fb_l','ta_l','tb_l','fa_r','fb_r','ta_r','tb_r'];KN=P.KN[:22]+FI;BI={k:i for i,k in enumerate(KN)};ELT=P.ELT[:22]+[9]*4+[13]*4
SITZ,TISCH,KANTE=.45,.75,.24;TAB=np.array([0,TISCH+.012,-(KANTE+.165)]);BUR=TAB+[-.02,.036,.045];POM=TAB+[-.125,.085,-.075];BEC=TAB+[.140,.070,-.070];HAN=np.array([.275,TISCH+.006,-(KANTE+.10)])
E1=lambda v:np.asarray(v,float)/max(np.linalg.norm(v),1e-9)
def dreh(ax,w):ax=E1(ax);c,s=np.cos(w),np.sin(w);K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]);return np.eye(3)+s*K+(1-c)*K@K
def rahmen(d,n):d=E1(d);n=E1(np.asarray(n)-d*np.dot(n,d));return np.stack([d,np.cross(n,d),n],1)            # Finger, quer, Handflaeche
def weich(a,b,x):x=np.clip((x-a)/(b-a),0,1);return x*x*x*(x*(6*x-15)+10)
def misch(a,b,k):return np.asarray(a,float)*(1-k)+np.asarray(b,float)*k
def quat(R):
    t=np.trace(R)
    if t>0:s=np.sqrt(t+1)*2;q=[(R[2,1]-R[1,2])/s,(R[0,2]-R[2,0])/s,(R[1,0]-R[0,1])/s,.25*s]
    else:
        i=int(np.argmax(np.diag(R)));j,k=(i+1)%3,(i+2)%3;s=np.sqrt(max(1+R[i,i]-R[j,j]-R[k,k],1e-12))*2;q=[0,0,0,(R[k,j]-R[j,k])/s];q[i]=.25*s;q[j]=(R[j,i]+R[i,j])/s;q[k]=(R[k,i]+R[i,k])/s
    return np.array(q)

class Leib:
    """Gelenke einer Person in Ruhe, dazu: Haltung (dict) -> Knochenbild"""
    def __init__(s,m,nr):
        b=m.bones;s.J=np.zeros((len(KN),3))
        for k in KN[:22]:s.J[BI[k]]=G(b[k]['head'])
        s.nr=nr;s.gr=m.spec['height']/1.75;s.base=[np.eye(3) for _ in KN];s.hand={};s.fuss={}
        for q in 'lr':
            h=lambda k:G(b[k+'_'+q]['head']);e=lambda k:G(b[k+'_'+q]['tail'])
            for a,c,z in(('upperarm_','lowerarm_',(0,-1,0)),('lowerarm_','hand_',(0,-1,0)),('thigh_','calf_',(0,-1,0)),('calf_','foot_',(0,-1,0))):s.base[BI[a+q]]=kuerz(s.J[BI[c+q]]-s.J[BI[a+q]],np.array(z,float))
            d=E1(h('middle_01')-h('hand'));qu=h('index_01')-h('pinky_01');n=np.cross(d,qu)*(1 if q=='l' else -1);n=n if n[1]<0 else -n;F=rahmen(d,n);k1=(h('index_01')+h('pinky_01'))/2;k2=(h('index_02')+h('pinky_02'))/2
            tip=(e('index_03')+e('middle_03'))/2;ax=np.cross(F[:,0],F[:,2]);s.J[BI['fa_'+q]]=k1;s.J[BI['fb_'+q]]=k2;s.J[BI['ta_'+q]]=h('thumb_01');s.J[BI['tb_'+q]]=h('thumb_02');dau=E1(e('thumb_03')-h('thumb_02'))
            s.hand[q]=dict(F=F,ax=ax,tip=tip,dtip=e('thumb_03'),dax=E1(np.cross(dau,F[:,2]*.75+E1(tip-e('thumb_03'))*.6)),flach=(h('middle_01')-h('hand'))@F[:,0])
            s.fuss[q]=(G(m.joints['joint-%s-ankle'%q]),)
        s.l1,s.l2={},{};
        for q in 'lr':s.l1[q]=(np.linalg.norm(s.J[BI['lowerarm_'+q]]-s.J[BI['upperarm_'+q]]),np.linalg.norm(s.J[BI['hand_'+q]]-s.J[BI['lowerarm_'+q]]));s.l2[q]=(np.linalg.norm(s.J[BI['calf_'+q]]-s.J[BI['thigh_'+q]]),np.linalg.norm(s.J[BI['foot_'+q]]-s.J[BI['calf_'+q]]))
        lip=[k for k in m.joints if k=='joint-mouth'];s.mund=G(m.joints[lip[0]]) if lip else G(b['head']['head'])+[0,.035,-.115]
        v=G(m.V[:m.nb]);w=m.W[:m.nb,m.bi['head']]>.8;hv=v[w];mi=np.abs(hv[:,0])<.012;z=hv[mi];nase=z[z[:,2].argmin()];u=z[(z[:,1]<nase[1]-.012)&(z[:,1]>nase[1]-.055)];s.mund=np.array([0,nase[1]-.034,u[np.abs(u[:,1]-nase[1]+.034).argmin()][2]]);s.sohle=min(v[:,1])
    def fingerspitzen(s,q,fa,fb,ta,tb):
        """Pinzettenpunkt (Mitte Daumen/Zeigefinger) und Mitte der Fingerspitzen im Handrahmen"""
        M=s.finger(q,np.eye(3),s.J[BI['hand_'+q]],fa,fb,ta,tb);a=M['fb'][0]@(s.hand[q]['tip']-s.J[BI['fb_'+q]])+M['fb'][1];b=M['tb'][0]@(s.hand[q]['dtip']-s.J[BI['tb_'+q]])+M['tb'][1];F=s.hand[q]['F'];o=s.J[BI['hand_'+q]];return F.T@((a+b)/2-o),F.T@(a-o)
    def finger(s,q,R,p,fa,fb,ta,tb):
        h=s.hand[q];J=s.J;H=J[BI['hand_'+q]];A=R@dreh(h['ax'],np.radians(fa));pa=p+R@(J[BI['fa_'+q]]-H);B=A@dreh(h['ax'],np.radians(fb));pb=pa+A@(J[BI['fb_'+q]]-J[BI['fa_'+q]]);T=R@dreh(h['dax'],np.radians(ta));pt=p+R@(J[BI['ta_'+q]]-H);U=T@dreh(h['dax'],np.radians(tb));pu=pt+T@(J[BI['tb_'+q]]-J[BI['ta_'+q]]);return dict(fa=(A,pa),fb=(B,pb),ta=(T,pt),tb=(U,pu))
    def zwei(s,a,z,l,pol):
        """Zwei Gelenke: Ort des mittleren und des wirklich erreichten Endes"""
        d=z-a;n=np.linalg.norm(d);u=d/max(n,1e-9);n=np.clip(n,abs(l[0]-l[1])+.01,(l[0]+l[1])*.998);x=(l[0]**2-l[1]**2+n*n)/(2*n);h=np.sqrt(max(l[0]**2-x*x,0));pol=E1(pol-u*np.dot(pol,u));return a+u*x+pol*h,a+u*n
    def knochen(s,a,b,alt,neu_h=None):
        """Drehung eines Rohrknochens: Ruhe-Achse a auf Richtung b, mit moeglichst wenig Eigendrehung gegen 'alt' (Drehung des Elternteils)"""
        r=alt@E1(a);return kuerz(r,E1(b))@alt
    def bild(s,h):
        """h: becken (Ort des Hueftmittels), bneig, bdreh, neig, dreh, roll, kopf (nick,dreh,roll), hand {l,r: (handgelenk, Finger, Flaeche, pol, (fa,fb,ta,tb))}, fuss {l,r: (Knoechel, gier, kipp)}, schulter"""
        J=s.J;R=[None]*len(KN);p=np.zeros((len(KN),3));B=Ry(h.get('bdreh',0))@Rz(h.get('broll',0))@Rx(-h.get('bneig',0));R[0]=B;hm=(J[BI['thigh_l']]+J[BI['thigh_r']])/2;p[0]=np.asarray(h['becken'],float)+B@(J[0]-hm);n,dr,ro=h.get('neig',0),h.get('dreh',0),h.get('roll',0)
        for i,t in((1,.33),(2,.66),(3,1.)):R[i]=Ry(dr*t)@Rz(ro*t)@Rx(-n*t)@B;p[i]=p[i-1]+R[i-1]@(J[i]-J[i-1])
        k=h.get('kopf',(0,0,0));p[4]=p[3]+R[3]@(J[4]-J[3]);vor=R[3];R[4]=Ry(k[1]*.4)@Rz(k[2]*.4)@Rx(k[0]*.45)@Rx(n*.35)@vor;p[5]=p[4]+R[4]@(J[5]-J[4]);R[5]=Ry(k[1])@Rz(k[2])@Rx(k[0])@Rx(n*.55)@vor
        for q,sg in(('l',-1),('r',1)):
            c,o,u,ha=[BI[x+q] for x in('clavicle_','upperarm_','lowerarm_','hand_')];su=h.get('schulter',{}).get(q,0);R[c]=R[3]@Rz(sg*su*22);p[c]=p[3]+R[3]@(J[c]-J[3]);p[o]=p[c]+R[c]@(J[o]-J[c]);z,fd,fl,pol,fg=h['hand'][q];e,w=s.zwei(p[o],np.asarray(z,float),s.l1[q],np.asarray(pol,float))
            R[o]=s.knochen(J[u]-J[o],e-p[o],R[3]@s.base[o]);p[u]=e;RH=rahmen(fd,fl)@s.hand[q]['F'].T;U=s.knochen(J[ha]-J[u],w-e,R[o]);ax=E1(w-e);a=(U@s.hand[q]['F'])[:,2];b=rahmen(fd,fl)[:,2];a=a-ax*(a@ax);b=b-ax*(b@ax);tw=np.arctan2(np.dot(np.cross(a,b),ax),a@b);tw=np.clip(tw,-2.4,2.4);R[u]=dreh(ax,tw*.62)@U;R[ha]=RH;p[ha]=w
            R[o]=dreh(E1(e-p[o]),np.clip(tw*.10,-.25,.25))@R[o]
            for x,(a_,b_) in s.finger(q,RH,w,*fg).items():R[BI[x+'_'+q]]=a_;p[BI[x+'_'+q]]=b_
            t,cf,ft,ba=[BI[x+q] for x in('thigh_','calf_','foot_','ball_')];p[t]=p[0]+B@(J[t]-J[0]);f=h['fuss'][q];kn,kz=s.zwei(p[t],np.asarray(f[0],float),s.l2[q],np.array(f[3] if len(f)>3 else (sg*.12,.55,-1.)));R[t]=s.knochen(J[cf]-J[t],kn-p[t],Ry(-sg*f[4] if len(f)>4 else 0)@np.eye(3));p[cf]=kn;R[cf]=s.knochen(J[ft]-J[cf],kz-kn,R[t]);p[ft]=kz;R[ft]=Ry(-sg*f[1])@Rx(f[2]);p[ba]=kz+R[ft]@(J[ba]-J[ft]);R[ba]=Ry(-sg*f[1])@Rx(min(f[2],0)*.0 if f[2]<0 else 0)
        return np.stack([np.c_[R[i],p[i]-R[i]@J[i]] for i in range(len(KN))]),R,p
    # ---------------------------------------------------------------- Griffe: Lage der Sache -> Handgelenk
    def an(s,q,ort,d,n,lang=.078,dick=.024):F=rahmen(d,n);return np.asarray(ort,float)-F[:,0]*lang*s.gr-F[:,2]*dick
    def spitz(s,q,ort,d,n,fg,welche=0):F=rahmen(d,n);return np.asarray(ort,float)-F@s.fingerspitzen(q,*fg)[welche]

# ================================================================ Haltungen und Bewegungen
def hm(a,b,k,hub=0.):
    """zwei Handhaltungen mischen, dazwischen etwas anheben"""
    z=misch(a[0],b[0],k)+np.array([0,hub*4*k*(1-k),0]);return (z,misch(a[1],b[1],k),misch(a[2],b[2],k),misch(a[3],b[3],k),tuple(misch(a[4],b[4],k)))
def lauf(t,*k):
    """weiche Stufen: k = (t0,t1,wert) nacheinander, Start 0"""
    x=0.
    for a,b,w in k:x+=(w-x)*weich(a,b,t)
    return x
LOCKER=(16,24,8,10)
class Bewegung:
    def __init__(s,L):
        s.L=L;n=L.nr;s.g=L.gr;rn=np.random.default_rng(100+n);s.v=rn.uniform(-1,1,12);s.becken=np.array([0,SITZ+.082*s.g,.045]);s.kn=L.J[BI['foot_r']][1]-L.sohle+.010
        ab=[((.10,-.37),(.11,-.35)),((.12,-.46),(.10,-.29)),((.09,-.30),(.13,-.44)),((.17,-.36),(.17,-.38))][n%4];s.fu={}
        for q,(x,z) in zip('lr',ab):sg=-1 if q=='l' else 1;zu=max(0,-(z+.33));s.fu[q]=(np.array([sg*x,s.kn+.035*max(0,(-.30-z)*-6) if z>-.30 else s.kn,z]),10+4*s.v[2],-14*max(0,(z+.31)/.02) if z>-.31 else 0.,(sg*(.16 if x<.15 else .5),.6,-1.),0)
        s.neig=9+3*s.v[0]
    def gh(s,q,wo='tisch'):
        """Grundhaltung der Hand: locker am Tablettrand oder im Schoss"""
        sg=-1 if q=='l' else 1;v=s.v
        if wo=='tisch':x=.165+.02*v[3 if q=='l' else 4];return (np.array([sg*x,TISCH+.042,-(KANTE-.015)-.02*v[5 if q=='l' else 6]]),np.array([-sg*(.45+.12*v[7]),-.10,-.88]),np.array([-sg*.12,-1.,.05]),np.array([sg*.75,-.65,.55]),(20,30,10,14))
        if wo=='schoss':return (s.becken+[sg*.135,.118,-.27],np.array([-sg*.22,-.16,-.96]),np.array([-sg*.05,-1.,.12]),np.array([sg*.8,-.2,.7]),(18,26,8,12))
        if wo=='haengt':o=s.L.J[BI['upperarm_'+q]];return (np.array([sg*(abs(o[0])+.055),o[1]-sum(s.L.l1[q])*.985,-.035]),np.array([-sg*.04,-1.,-.12]),np.array([-sg*1.,-.05,.25]),np.array([sg*.35,-.1,1.]),(20,28,8,12))
    def sitz(s,**k):
        h=dict(becken=s.becken,bneig=-7.,neig=s.neig+7,dreh=0.,roll=0.,kopf=(-5.,0.,0.),hand={q:s.gh(q) for q in 'lr'},fuss=s.fu);h.update(k);return h
    def steh(s,z=0.,**k):
        J=s.L.J;hy=(J[BI['thigh_l']][1]-s.L.sohle)+.004;h=dict(becken=np.array([0,hy,z]),bneig=0.,neig=2.,kopf=(-2.,0,0),hand={q:s.gh(q,'haengt') for q in 'lr'},fuss={q:(np.array([sg*.105,s.kn,z+J[BI['foot_r']][2]-J[BI['thigh_r']][2]]),8.,0.,(sg*.12,.1,-1.)) for q,sg in(('l',-1),('r',1))});h.update(k);return h
    def mund(s,h):M,R,p=s.L.bild(h);return p[5]+R[5]@(s.L.mund-s.L.J[5]),R[5]
    # -------- Griffe
    def g_burger(s,q,c,B):sg=-1 if q=='l' else 1;d=B@np.array([-sg*.42,.34,-.84]);n=B@np.array([-sg*.90,.02,-.36]);return (s.L.an(q,c+B@np.array([sg*.050,-.004,.010]),d,n,.082,.020),d,n,np.array([sg*.70,-.95,.35]),(36,46,14,26))
    def g_becher(s,c,k):d=misch([-.30,.02,-.95],[-.42,.40,-.62],k);n=misch([-.95,0,.30],[-.90,-.25,.36],k);F=rahmen(d,n);return (s.L.an('r',c+np.array([.036,.0,.004]),d,n,.080,.020),d,n,np.array([.80,-.80,.45]),(38,50,16,34))
    def g_pommes(s,o,k):
        d=misch([-.36,-.70,-.62],[-.60,.36,.58],k);n=misch([-.30,-.46,.70],[-.22,-.86,.34],k)
        if .02<k<.98:d=d+np.array([-.5,0,-.25])*4*k*(1-k)
        fg=(46,44,26,24);return (s.L.spitz('r',o,d,n,fg),d,n,np.array([.80,-.75,.45]),fg)
    # -------- Ablaeufe: liefern (Haltung, {Sache:(Ort,Drehung)})
    def ruhe(s,t):
        w=2*np.pi*t;a=np.sin(w*3);h=s.sitz(neig=s.neig+7+.5*a+1.2*np.sin(w),roll=1.6*np.sin(w+1),dreh=2.5*np.sin(w+.6),kopf=(-5+2.2*np.sin(w*2+.7),3*np.sin(w+2),1.5*np.sin(w+.3)));h['hand']={q:s.gh(q) for q in 'lr'};z,d,n,p,f=h['hand']['r'];h['hand']['r']=(z,d,n,p,(f[0]+5*np.sin(w*2),f[1]+6*np.sin(w*2+.8),f[2],f[3]));return h,{}
    def _burger(s,c,B,k_l,k_r,**x):
        h=s.sitz(**x);h['hand']={q:hm(s.gh(q),s.g_burger(q,c,B),k,.03) for q,k in(('l',k_l),('r',k_r))};return h,{'burger':(c,B)}
    HALT=np.array([.0,TISCH+.175,-.315])
    def essen_nimm(s,t):k=weich(.38,1.,t);c=misch(BUR,s.HALT*[1,s.g,1],k);B=Rx(14*k);return s._burger(c,B,weich(0,.34,t),weich(.03,.38,t),neig=s.neig+7+7*lauf(t,(0,.35,1),(.4,1,.35)),kopf=(-5-13*lauf(t,(0,.3,1),(.5,1,.45)),0,0))
    def essen_halt(s,t):w=2*np.pi*t;c=s.HALT*[1,s.g,1]+np.array([.004*np.sin(w),.006*np.sin(w*2),0]);return s._burger(c,Rx(14+3*np.sin(w))@Ry(5*np.sin(w)),1,1,neig=s.neig+9.5+np.sin(w),dreh=2*np.sin(w),kopf=(-10+3*np.sin(w*2),4*np.sin(w),0))
    def essen(s,t):
        k=lauf(t,(0,.36,1),(.50,1,0));x=dict(neig=s.neig+9.5+6*k,kopf=(-10-3*k,0,0));mu,RK=s.mund(s.sitz(**x));c0=s.HALT*[1,s.g,1];B=Rx(14+10*k);zug=.012*np.sin(np.pi*np.clip((t-.38)/.12,0,1));c=misch(c0,mu+RK@np.array([0,-.006,-.040-zug]),k);return s._burger(c,B,1,1,**x)
    def pommes(s,t):
        k1=lauf(t,(0,.26,1),(.72,1,0));k=lauf(t,(.30,.56,1),(.70,.90,0));m_=lauf(t,(.1,.3,1),(.45,.58,.6),(.7,.95,0));x=dict(neig=s.neig+7+4*lauf(t,(.05,.28,1),(.4,.56,.75),(.7,1,0)),dreh=-3*k1*(1-k),kopf=(-5-14*m_*(1-.55*k),6*k1*(1-k),0));mu,RK=s.mund(s.sitz(**x));o=misch(POM,mu+RK@np.array([.006,-.008,-.030]),k)+np.array([.03,.05,.02])*4*k*(1-k)*.5
        h=s.sitz(**x);h['hand']['r']=hm(s.gh('r'),s.g_pommes(o,k),k1,.05);return h,({'happen':(o,rahmen([.1,-.9,.35] if k<.5 else RK@np.array([0,-.35,-.94]),[0,.3,1]))} if .27<t<.60 else {'happen':(np.array([0,-9.,0]),np.eye(3))})
    def trinken(s,t):
        k1=lauf(t,(0,.20,1),(.86,1,0));k=lauf(t,(.22,.44,1),(.64,.86,0));x=dict(neig=s.neig+7+2*k,kopf=(-5-6*lauf(t,(0,.2,1),(.25,.42,.2),(.66,.8,1),(.86,1,0)),0,0));mu,RK=s.mund(s.sitz(**x));B=Rx(15*k);c=misch(BEC,mu+np.array([.0,-.004,-.008])-B@np.array([.0,.128,.012]),k)+np.array([.02,.0,.03])*4*k*(1-k)
        h=s.sitz(**x);h['hand']['r']=hm(s.gh('r'),s.g_becher(c,k),k1,.05);return h,{'becher':(c,B)}
    def g_geste(s,q,art):
        sg=-1 if q=='l' else 1
        return {0:(np.array([sg*.20,.965*s.g,-.30]),np.array([-sg*.12,.30,-.94]),np.array([-sg*.45,.62,.35]),np.array([sg*.8,-.8,.4]),(10,14,2,4)),1:(np.array([sg*.27,1.06*s.g,-.24]),np.array([sg*.05,.72,-.60]),np.array([-sg*.55,.25,-.75]),np.array([sg*.9,-.7,.3]),(12,20,4,6)),2:(np.array([sg*.13,1.01*s.g,-.34]),np.array([-sg*.55,.25,-.80]),np.array([-sg*.25,.35,.85]),np.array([sg*.9,-.6,.3]),(30,34,12,20))}[art]
    def reden(s,t):
        w=2*np.pi*t;a=lauf(t,(.02,.16,1),(.86,1,0));b=lauf(t,(.30,.42,1),(.58,.70,0));c=lauf(t,(.42,.54,1),(.84,.98,0));bt=np.sin(w*5)*a;h=s.sitz(neig=s.neig+7+3*a+.8*bt,dreh=5*np.sin(w)*a,roll=1.5*np.sin(w*2)*a,kopf=(-3+3.5*bt,5*np.sin(w*2)*a,3*np.sin(w+1)*a))
        r=hm(s.g_geste('r',0),s.g_geste('r',1),b);r=(r[0]+np.array([.02*np.sin(w*3),.018*bt,.012*np.cos(w*4)]),r[1],r[2],r[3],r[4]);h['hand']['r']=hm(s.gh('r'),r,a);l=s.g_geste('l',2);h['hand']['l']=hm(s.gh('l'),(l[0]+np.array([0,.016*np.sin(w*5+1),0]),)+l[1:],c);return h,{}
    def reden2(s,t):
        w=2*np.pi*t;a=lauf(t,(.02,.18,1),(.80,.98,0));b=lauf(t,(.34,.50,1),(.62,.78,0));bt=np.sin(w*4+.5)*a;h=s.sitz(neig=s.neig+7+2*a+.8*bt,dreh=-6*a+3*np.sin(w)*a,roll=-1.5*a,kopf=(-3-4*bt,-3*a+4*np.sin(w*2)*a,-3*a))
        for q,v in(('l',0.),('r',.9)):x=hm(s.g_geste(q,2),s.g_geste(q,0),b);h['hand'][q]=hm(s.gh(q),(x[0]+np.array([.012*np.sin(w*3+v),.016*np.sin(w*4+v),0]),)+x[1:],a if q=='l' else lauf(t,(.06,.22,1),(.78,.94,0)))
        return h,{}
    def lachen(s,t):a=lauf(t,(0,.22,1),(.70,1,0));z=np.sin(2*np.pi*t*9)*a*np.clip(1.15-t,0,1);h=s.sitz(neig=s.neig+7-11*a+1.1*z,roll=2*a,kopf=(-5+13*a+1.6*z,-5*a,4*a),schulter=dict(l=.22*a+.16*z,r=.22*a+.16*z));return h,{}
    def nicken(s,t):a=np.sin(np.pi*t);z=np.sin(2*np.pi*t*2.5)*a;h=s.sitz(neig=s.neig+7+1.5*a,kopf=(-5+6*z-1*a,0,2.5*a));return h,{}
    # Handy: liegt flach, wird aufgenommen, gehalten
    def _handy(s,k,w=0.,k1=1.,neig=0.):
        ziel=np.array([.055,TISCH+.205*s.g,-.315]);nz=E1(np.array([-.02,1.24*s.g,-.02])-ziel);up=E1(np.array([.10,1,-.2])-nz*np.dot([.10,1,-.2],nz));B1=np.stack([np.cross(up,nz),up,nz],1);B0=np.stack([[1,0,0],[0,0,-1],[0,1,0]],1).astype(float);B0=Ry(12)@B0
        ax=B1@B0.T;w_=np.arccos(np.clip((np.trace(ax)-1)/2,-1,1));a=E1([ax[2,1]-ax[1,2],ax[0,2]-ax[2,0],ax[1,0]-ax[0,1]]);B=dreh(a,w_*k)@B0;c=misch(HAN,ziel+[0,.004*np.sin(w),0],k)+np.array([0,.03,0])*4*k*(1-k)
        d1=B1@E1([-.62,.76,.06]);n1=B1[:,2];d0=np.array([-.62,-.22,-.75]);n0=np.array([-.35,-.90,-.05]);d=misch(d0,d1,k);n=misch(n0,n1,k);d=d+np.array([0,0,-.35])*4*k*(1-k);o0=np.array([.030,.004,.0]);o1=-B1[:,2]*.004+B1@np.array([.004,-.022,0])
        g=(s.L.an('r',c+misch(o0,o1,k),d,n,misch(.105,.078,k),misch(.014,.022,k)),d,n,misch([.8,-.3,.6],[.75,-.95,.4],k),tuple(misch((30,40,20,30),(20,46,34+7*np.sin(w*3),18+10*np.sin(w*3+.6)),k)));h=s.sitz(neig=s.neig+7+neig,kopf=(-5-15*lauf(k1,(0,.6,1)),2*k1,0));h['hand']['r']=hm(s.gh('r'),g,k1,.03);return h,{'handy':(c,B)}
    def handy_nimm(s,t):h,d=s._handy(weich(.32,1,t),0.,weich(0,.34,t),2*weich(0,1,t));return h,d
    def handy(s,t):w=2*np.pi*t;h,d=s._handy(1.,w,1.,2+.8*np.sin(w));h['kopf']=(-20+1.8*np.sin(w*2),2+2*np.sin(w),1.5*np.sin(w+1));return h,d
    # Setzen, Aufstehen, Heranruecken
    ST=-.335
    def _auf(s,k,t,hoch):
        """k 0 = steht, 1 = sitzt; Oberkoerper beugt sich in der Mitte vor"""
        S,E=s.steh(s.ST),s.sitz();b=misch(S['becken'],E['becken'],0);ky=weich(.10,1.,k);kz=weich(0.,.86,k);b=np.array([0,misch(S['becken'][1],E['becken'][1],ky),misch(S['becken'][2],E['becken'][2],kz)]);vor=np.sin(np.pi*np.clip(k,0,1))**1.15;n=misch(2,s.neig+7,k)+(31 if hoch else 25)*vor
        h=dict(becken=b,bneig=misch(0,-7,k)+13*vor,neig=n,kopf=(misch(-2,-5,k)-6*vor,0,0),fuss={});f0,f1=S['fuss'],s.fu
        for q in 'lr':x=weich(.55,1,k);f=misch(f0[q][0],f1[q][0],x)+np.array([0,.02*4*x*(1-x),0]);h['fuss'][q]=(f,misch(f0[q][1],f1[q][1],x),misch(f0[q][2],f1[q][2],x),tuple(misch(f0[q][3],f1[q][3],k)))
        h['hand']={}
        for q in 'lr':
            sg=-1 if q=='l' else 1;auf_bein=(b+Rx(-n*.25)@np.array([sg*.15,.13,-.25])+np.array([0,.02,0]),np.array([-sg*.18,-.42,-.88]),np.array([-sg*.1,-.9,.40]),np.array([sg*.85,.0,.6]),(16,24,8,10));hg=s.gh(q,'haengt');hg=(hg[0]+np.array([0,b[1]-S['becken'][1],s.ST+(b[2]-s.ST)*.8-.10*vor]),)+hg[1:];x=weich(.12,.60,k);h['hand'][q]=hm(hm(hg,auf_bein,x),s.gh(q,'schoss'),weich(.75,1,k))
        return h,{}
    def setzen(s,t):return s._auf(weich(0,.92,t)*.86+.14*np.clip(t,0,1),t,False)
    def aufstehen(s,t):return s._auf(1-(weich(.06,1,t)*.88+.12*np.clip(t,0,1)),t,True)
    def ranruecken(s,t):
        a=np.sin(np.pi*t)**2;h=s.sitz(becken=s.becken+[0,.014*a,0],neig=s.neig+7+6*a,kopf=(-5-5*a,0,0));h['hand']={q:hm(s.gh(q,'schoss'),s.gh(q),weich(.25,1,t),.05) for q in 'lr'};h['fuss']={}
        for q,v in(('l',0),('r',.5)):f=s.fu[q];x=np.sin(2*np.pi*np.clip(t*1.6-v*.6,0,1));h['fuss'][q]=(f[0]+np.array([0,.018*max(0,x),.05*x*(1-t)]),)+f[1:]
        return h,{}
    def tablett_dreh(s,t):
        """sitzt und dreht das Tablett auf dem Tisch um 90 Grad: Haende an den Raendern, das Tablett selbst dreht mcd_gaeste.gd zwischen .22 und .80"""
        a=lauf(t,(0,.20,1),(.82,1,0));k=weich(.22,.80,t);c=np.array([0,TISCH+.004,-(KANTE+.165)]);h=s.sitz(neig=s.neig+7+6*a,dreh=8*np.sin(np.pi*2*k)*a,kopf=(-5-11*a,0,0))
        for q,sg in(('l',-1),('r',1)):
            w=np.radians(28*(np.cos(np.pi*k)))*1.;o=c+Ry(np.degrees(w))@np.array([sg*.196,.004,.03]);d=np.array([-sg*.30,-.16,-.94]);n=np.array([-sg*.62,-.76,.10]);h['hand'][q]=hm(s.gh(q),(s.L.an(q,o,d,n,.080,.018),d,n,np.array([sg*.8,-.55,.6]),(22,26,14,18)),a,.03)
        return h,{}
    # Stehend: Saeule antippen, Tablett nehmen, tragen, wegbringen
    GLAS=-.50
    def tippen(s,t):
        P_=[(.03,1.50),(.13,1.41),(-.07,1.58),(.10,1.64),(.05,1.35),(.03,1.50)];z=np.clip(t*5,0,4.999);i=int(z);u=z-i;k=weich(.10,.62,u);xy=misch(P_[i],P_[i+1],k);tief=1-weich(.70,.80,u)+weich(.86,.98,u) if u>.5 else 1.;o=np.array([xy[0],xy[1]*(.5+.5*s.g),s.GLAS+.004+.045*np.clip(tief,0,1)+.03*np.sin(np.pi*k)]);d=np.array([-.12,.42,-.90]);n=np.array([-.25,-.86,-.42]);fg=(14,16,10,16)
        w=2*np.pi*t;h=s.steh(0.,neig=5+.6*np.sin(w),dreh=5,roll=-1.,kopf=(-9+18*(xy[1]-1.5),6-30*(xy[0]-.04),0));h['hand']['r']=(s.L.spitz('r',o,d,n,fg,1),d,n,np.array([.75,-.9,.2]),fg);return h,{}
    TRAG=np.array([0,1.005,-.385])
    def g_tab(s,q,c,B,k=1.):sg=-1 if q=='l' else 1;d=B@np.array([-sg*.34,.02,-.94]);n=B@np.array([-sg*.50,.86,.02]);return (s.L.an(q,c+B@np.array([sg*.203,-.004,.045]),d,n,.085,.019),d,n,np.array([sg*.62,-.75,.75]),(14,16,34,14))
    def trag(s,h=None,**x):c=s.TRAG*[1,s.g,1];h=s.steh(0.,neig=0.,kopf=(-7,0,0),**x) if h is None else h;h['hand']={q:s.g_tab(q,c,np.eye(3)) for q in 'lr'};return h,{'tablett':(c,np.eye(3))}
    TISCHTAB=np.array([0,TISCH,-.46]);THEKE=np.array([0,1.12,-.50])
    def tablett_theke(s,t):return s.tablett_nimm(t,s.THEKE,.15)
    def tablett_nimm(s,t,von=None,tief=1.):
        von=s.TISCHTAB if von is None else von
        k1=weich(0,.36,t);k=weich(.40,1,t);vor=lauf(t,(0,.36,1),(.42,1,0))*tief;c=misch(von,s.TRAG*[1,s.g,1],k);h=s.steh(.02*vor,neig=2+27*vor,bneig=9*vor,kopf=(-3-16*vor-4*k,0,0));h['becken']=h['becken']+np.array([0,-.035*vor,.05*vor]);h['hand']={q:hm(s.gh(q,'haengt'),s.g_tab(q,c,np.eye(3)),k1) for q in 'lr'};return h,{'tablett':(c,np.eye(3))}
    def tablett_weg(s,t):
        """Rueckgabe: ueber der Klappe (rechts vorn) kippen, dann das leere Tablett links auf die Ablage. Tablettmitte am Ende bei (-.30, .985, -.56)"""
        T0=s.TRAG*[1,s.g,1];a=lauf(t,(0,.20,1),(.48,.72,0));kip=lauf(t,(.18,.30,1),(.42,.54,0));o=weich(.50,.76,t);los=weich(.80,1,t);c=misch(misch(T0,[.17,1.03,-.36],a),[-.30,.985,-.56],o)+np.array([0,.05*np.sin(np.pi*o),0]);B=Ry(18*o-14*a)@Rx(-(40*kip+4*np.sin(2*np.pi*t*9)*kip));v=max(a*.35,o)*(1-los);h=s.steh(0.,neig=2+21*v,bneig=6*v,dreh=(20*o-9*a)*(1-los),kopf=(-8-8*max(a,o)*(1-los),(14*o-10*a)*(1-los),0));h['becken']=h['becken']+np.array([0,-.02*v,.03*v]);h['hand']={q:hm(s.g_tab(q,c,B),s.gh(q,'haengt'),los) for q in 'lr'};return h,{'tablett':(c,B)}
    def steh_vor(s,t):
        """steht wie am Anfang von setzen, aber mit der Hocke im Ursprung: von hier springt der Ursprung unsichtbar auf den Sitz"""
        h=s._auf(0.,0.,False)[0];z=np.array([0,0,s.ST]);h['becken']=h['becken']-z;h['fuss']={q:(f[0]-z,)+tuple(f[1:]) for q,f in h['fuss'].items()};h['hand']={q:(x[0]-z,)+tuple(x[1:]) for q,x in h['hand'].items()};return h,{}
    # Stuhl herausziehen: steht neben dem Stuhl, Hand auf der Lehnenecke. Der Ursprung geht dabei .18 zurueck, die Hand .35 dazu (zusammen .53)
    def _ziehen(s,t,sg):
        q='l' if sg<0 else 'r';p='r' if sg<0 else 'l';an=weich(0,.26,t);k=weich(.26,.84,t);los=weich(.86,1,t);v=an*(1-los);o=np.array([sg*.262,.800,-.14+.35*k]);h=s.steh(0.,neig=3+7*v*(1-.4*k),dreh=-sg*(16*k-6)*v,roll=sg*3*v,kopf=(-10*v,-sg*(18*v),0))
        d=np.array([sg*.25,-.30,-.90+.5*k]);n=np.array([sg*.15,-.95,.25]);g=(s.L.an(q,o,d,n,.075,.018),d,n,np.array([sg*.7,-.1,1.]),(34,44,16,22));h['hand'][q]=hm(s.gh(q,'haengt'),g,v,.02)
        for i,x in enumerate((q,p)):f=h['fuss'][x];u=weich(.30+.26*i,.56+.26*i,t);h['fuss'][x]=(f[0]+np.array([0,.05*4*u*(1-u),-.18*k*0-(.18*(k-u))]),)+tuple(f[1:])
        return h,{}
    def ziehen_l(s,t):return s._ziehen(t,-1)
    def ziehen_r(s,t):return s._ziehen(t,1)
# Name, Dauer s, Schleife, Funktion
CLIPS=[('sitzen_ruhe',7.,1,'ruhe'),('sitzen_essen_nimm',1.25,0,'essen_nimm'),('sitzen_essen_halt',4.,1,'essen_halt'),('sitzen_essen',2.6,0,'essen'),('sitzen_pommes',2.7,0,'pommes'),('sitzen_trinken',3.6,0,'trinken'),('sitzen_reden',4.6,0,'reden'),('sitzen_reden2',4.0,0,'reden2'),('sitzen_lachen',2.4,0,'lachen'),('sitzen_nicken',1.6,0,'nicken'),('sitzen_handy_nimm',1.2,0,'handy_nimm'),('sitzen_handy',5.,1,'handy'),
    ('setzen',1.6,0,'setzen'),('aufstehen',1.5,0,'aufstehen'),('ranruecken',1.1,0,'ranruecken'),('tippen',5.2,1,'tippen'),('tablett_nimm',1.5,0,'tablett_nimm'),('tablett_theke',1.5,0,'tablett_theke'),('tablett_weg',3.4,0,'tablett_weg'),('steh_vor',.4,0,'steh_vor'),('tablett_dreh',1.7,0,'tablett_dreh'),('stuhl_ziehen_l',1.5,0,'ziehen_l'),('stuhl_ziehen_r',1.5,0,'ziehen_r')]

def bewegungen(m,L,sohlen):
    """alle Knochenbilder einer Person: gehen/stehen aus passanten.py (Finger dazu, mit und ohne Tablett), dann CLIPS. -> Bilder, Angaben, Spuren der Sachen"""
    J23=np.concatenate([L.J[:22],[G(m.bones['hand_r']['tail'])]]);A,inf=P.bewegung(J23,J23,sohlen);bi,info,sp=[],{},{};b=Bewegung(L)
    for neu,alt,trag in(('gehen','gehen',0),('stehen','stehen',0),('gehen_tablett','gehen',1),('stehen_tablett','stehen',1)):
        c=inf[alt];info[neu]=dict(z=len(bi),n=c['n'],rund=1,weg=c['weg'],s=round(c['n']/30/.55,2) if alt=='stehen' else 1.);spur=[]
        for i in range(c['n']+1):
            M=A[c['z']+i];R=[M[k][:,:3] for k in range(22)]+[None]*8;p=np.zeros((30,3))
            for k in range(22):p[k]=M[k][:,3]+R[k]@L.J[k]
            if trag:
                # Oberkoerper fast ruhig, Arme halten das Tablett
                h,d=b.trag();ph=i/c['n'];co=d['tablett'][0]+np.array([.4*(p[3][0]),.35*(p[3][1]-(L.J[3][1]-L.sohle)),0]);X=dict(h);X['becken']=(p[14]+p[18])/2;X['neig']=0.;X['dreh']=0.;M2,R2,p2=_mit_beinen(L,X,R,p,co,b);bi.append(M2);spur.append(np.r_[co,0,0,0,1]);continue
            for q in 'lr':
                for x,(a_,b_) in L.finger(q,R[BI['hand_'+q]]@L.base[BI['hand_'+q]]*1. if False else R[BI['hand_'+q]],p[BI['hand_'+q]],*LOCKER).items():R[BI[x+'_'+q]]=a_;p[BI[x+'_'+q]]=b_
            bi.append(np.stack([np.c_[R[k],p[k]-R[k]@L.J[k]] for k in range(30)]))
        if spur:sp[neu]={'tablett':np.array(spur,'f4')}
    for n,sek,rund,f in CLIPS:
        z=max(6,int(round(sek*FPS)));info[n]=dict(z=len(bi),n=z,rund=rund,weg=0.,s=sek);sp[n]={}
        for i in range(z+1):
            h,d=getattr(b,f)(i/z if not(rund and i==z) else 0.);bi.append(L.bild(h)[0])
            for k,(o,B) in d.items():sp[n].setdefault(k,[]).append(np.r_[o,quat(B)])
        for k in sp[n]:
            a=np.array(sp[n][k],'f4')
            for i in range(1,len(a)):
                if a[i,3:]@a[i-1,3:]<0:a[i,3:]*=-1
            sp[n][k]=a
    return np.array(bi),info,sp
def _mit_beinen(L,h,R0,p0,co,b):
    """Beine und Becken aus der Gangbewegung, Rumpf aufrecht mit halber Drehung, Arme neu auf das Tablett"""
    hh=dict(h);hh['hand']={q:b.g_tab(q,co,np.eye(3)) for q in 'lr'};B=R0[0];ga=np.degrees(np.arctan2(B[0,2],B[0,0]));M,R,p=L.bild(hh);R[0],p[0]=R0[0],p0[0]
    for i,t in((1,.75),(2,.45),(3,.2)):R[i]=Ry(ga*t)@Rx(-.5*i);p[i]=p[i-1]+R[i-1]@(L.J[i]-L.J[i-1])
    v=p[3]-(p[3]*0+L.bild(hh)[2][3]);  # Verschiebung des Brustkorbs gegen die gerechnete Haltung
    for k in (4,5,6,10,7,11):p[k]=p[k]+v
    for q,sg in(('l',-1),('r',1)):
        o,u,ha=[BI[x+q] for x in('upperarm_','lowerarm_','hand_')];z,fd,fl,pol,fg=hh['hand'][q];e,w=L.zwei(p[o],np.asarray(z,float),L.l1[q],np.asarray(pol,float));R[o]=L.knochen(L.J[u]-L.J[o],e-p[o],L.base[o]);p[u]=e;RH=rahmen(fd,fl)@L.hand[q]['F'].T;U=L.knochen(L.J[ha]-L.J[u],w-e,R[o]);ax=E1(w-e);a=(U@L.hand[q]['F'])[:,2];bb=rahmen(fd,fl)[:,2];a=a-ax*(a@ax);bb=bb-ax*(bb@ax);tw=np.clip(np.arctan2(np.dot(np.cross(a,bb),ax),a@bb),-2.4,2.4);R[u]=dreh(ax,tw*.62)@U;R[ha]=RH;p[ha]=w
        for x,(a_,b_) in L.finger(q,RH,w,*fg).items():R[BI[x+'_'+q]]=a_;p[BI[x+'_'+q]]=b_
    for k in range(14,22):R[k],p[k]=R0[k],p0[k]
    return np.stack([np.c_[R[i],p[i]-R[i]@L.J[i]] for i in range(30)]),R,p

# ================================================================ Netz: wie passanten.bauen, aber feiner, mit Fingerknochen und Gesicht (Lid, Mund, Laecheln)
MO=[KO.MORPHS['blinzeln'],{'jawOpen':.50,'mouthLowerDownLeft':.15,'mouthLowerDownRight':.15},KO.MORPHS['laecheln']]
def finger_zu(k):
    f,i,q=k.rsplit('_',2);return ('ta_' if i=='01' else 'tb_')+q if f=='thumb' else ('fa_' if i=='01' else 'fb_')+q
def netz(name,m):
    import glob
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    spec,haut,kleid,schuh,haar,hf,farbe=P.LEUTE[name];nk=len(m.order);ab=np.zeros((nk,30))
    for i,k in enumerate(m.order):
        q=k
        if k.split('_')[0] in('index','middle','ring','pinky','thumb'):q=finger_zu(k)
        while q not in BI:q=m.bones[q]['parent']
        ab[i,BI[q]]=1
    kl=[f'{SYS}/clothes/{x}/{x}.mhclo' for x in(kleid,schuh)];weg=set()
    for x in kl:weg|=P.lies_weg(x)
    T,U=P.dreiecke(m.bf,m.bft);T_=np.array(sorted(weg)) if weg else np.array([-1]);T0=~np.isin(T,T_).any(1);T,U=T[T0],U[T0];W=m.W@ab;kw=(W[:,BI['head']]+W[:,BI['neck_01']])[T].min(1)>.5
    e=np.r_[U[:,[0,1]],U[:,[1,2]]];nv=len(m.base['vt']);ins=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(nv,nv)),False)[1][U[:,0]];haupt=np.bincount(ins[kw]).argmax();kopf=ins==haupt
    mu=np.array([i for i in np.unique(ins[kw]) if i!=haupt and kw[ins==i].all() and m.base['vt'][U[ins==i]][...,1].max()<.2],int);mund=np.isin(ins,mu);uv=m.base['vt'];ku=uv[U[kopf]].reshape(-1,2);box=(max(0,ku[:,0].min()-.005),max(0,ku[:,1].min()-.005),min(1,ku[:,0].max()+.005),min(1,ku[:,1].max()+.005))
    def d_(x):
        try:return m.dwelt(m.gesicht(x))
        except Exception:return m.dwelt(m.gesicht({k:v for k,v in x.items() if k=='jawOpen'}))
    D=np.concatenate([d_(x) for x in MO],1);teile=[];Wk=np.c_[W,D[:len(W)]];null=lambda w:np.c_[w,np.zeros((len(w),9))]
    def dazu(V,T,UV,W,z0,z1,alpha=0):teile.append((V,T,UV,W,z0,z1,alpha))
    hand=(W[:,BI['hand_l']]+W[:,BI['hand_r']]+W[:,22:].sum(1))[T].min(1)>.4
    def stueck(q):i,t=np.unique(T[q],return_inverse=True);return m.V[i],t.reshape(-1,3),Wk[i]
    a,t,w=stueck(kopf);dazu(a,t,in_feld(uv[U[kopf]],'kopf',box),w,4600,500)
    if mund.any():a,t,w=stueck(mund);dazu(a,t,np.full((len(t),3,2),(.985,.74)),w,260,0)
    for q,z0,z1 in((hand,2000,90),(~kopf&~hand&~mund,1000,150)):
        if q.sum():a,t,w=stueck(q);dazu(a,t,in_feld(uv[U[q]],'haut'),w,z0,z1)
    def prox(pf,feld,z0,z1,alpha=0,dick=0.,strumpf=False):
        q=m.proxy(P.glatt(pf));t,u=P.dreiecke(q['f'],q['ft']);v=q['v']
        if dick or strumpf:
            no=P.normalen(v,t);v=v+no*dick
            if strumpf:v=v-no*(.007*np.clip((v[:,2]-.085)/.02,0,1))[:,None]          # Socken: sonst stechen sie durch die Hose
        dazu(v,t,in_feld(q['vt'][u]%1.0001,feld),null(q['W']@ab),z0,z1,alpha)
    prox(kl[0],'kleid',6200,900,0,.002);prox(kl[1],'schuh',1100,160,0,.001,kleid not in('female_elegantsuit01',));prox(f'{SYS}/hair/{haar}/{haar}.mhclo','haar',3200,480,1)
    ey=[p for p in glob.glob(f'{SYS}/eyes/low-poly/*.mhclo')+glob.glob(f'{SYS}/eyes/*/low-poly.mhclo')]
    if ey:prox(ey[0],'auge',400,40)
    br=glob.glob(f'{SYS}/eyebrows/eyebrow001/*.mhclo')
    if br:prox(br[0],'braue',300,30,1)
    st=[]
    for stufe in(0,1):
        X=[[] for _ in range(7)];IX=[[],[]];n=0
        for V,T_,UV,W_,z0,z1,al in teile:
            z=(z0,z1)[stufe]
            if z==0:continue
            v,t,u,w=P.verkleinern(V,T_,np.asarray(UV),W_,z,stufe==0 and not al);no=P.normalen(np.asarray(v,float),t);k=np.c_[t.ravel()[:,None],np.round(u.reshape(-1,2)*8192)];_,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();vi=t.ravel()[erst];d=w[:,30:];w=w[:,:30]
            o=np.argsort(-w[vi],1)[:,:4];g=np.take_along_axis(w[vi],o,1);g/=np.maximum(g.sum(1,keepdims=True),1e-9);dd=np.concatenate([G(d[:,i*3:i*3+3]) for i in range(3)],1)[vi]
            for l,x in zip(X,(G(np.asarray(v)[vi]),G(no[vi]),u.reshape(-1,2)[erst],o,g,dd[:,[1,2,4,5]],np.c_[dd[:,6:9],dd[:,3]])):l.append(x)
            IX[al].append(inv.reshape(-1,3)[:,::-1]+n);n+=len(vi)
        p,no,u,wi,wg,c2,c3=[np.concatenate(x) for x in X];g=np.round(wg*255).astype(int);g[:,0]+=255-g.sum(1);st.append([p.astype('<f4'),no.astype('<f4'),u.astype('<f4'),wi.astype('u1'),g.clip(0,255).astype('u1'),c2.astype('<f2'),c3.astype('<f2')]+[np.concatenate(x).astype('<i4') if x else np.zeros((0,3),'<i4') for x in IX])
    return st

def person(name,nr):
    m=KO.Mensch(P.LEUTE[name][0]);L=Leib(m,nr);soh=[];fv=G(m.V[:m.nb])
    for q in 'lr':
        wf=m.W[:m.nb,m.bi['foot_'+q]]>.6;wb=m.W[:m.nb,m.bi['ball_'+q]]>.6;x=fv[wf];soh.append((BI['foot_'+q],x[x[:,2].argmax()]*[1,0,1]));x=fv[wb];soh.append((BI['ball_'+q],x[x[:,2].argmin()]*[1,0,1]));soh.append((BI['foot_'+q],L.J[BI['ball_'+q]]*[1,0,1]))
    B,info,sp=bewegungen(m,L,soh);st=[] if '-n' in sys.argv else netz(name,m);bi=bytearray()
    def ab(a):o=len(bi);bi.extend(a.tobytes());bi.extend(b'\0'*(-len(bi)%8));return [o,len(a.tobytes())]
    js=dict(frau=m.spec['gender']=='female',hoehe=m.spec['height'],stufen=[dict(zip(('p','n','uv','kn','gw','c2','c3','i0','i1'),[ab(a) for a in s])) for s in st]);js['bild']=ab(np.concatenate([B[...,0,:],B[...,1,:],B[...,2,:]],-1).reshape(len(B),90,4).astype('<f2'))+[90,len(B)];js['clips']=info;js['spur']={c:{k:ab(np.asarray(a,'<f4')) for k,a in d.items()} for c,d in sp.items() if d}
    v=fv[m.W[:m.nb,m.bi['neck_01']]>.6];js['hals']=[round(float(x),4) for x in v.mean(0)];js['roh']=len(bi);return js,zlib.compress(bytes(bi),9),len(B)
if __name__=='__main__':
    os.makedirs(AUS,exist_ok=True);os.makedirs(ZW,exist_ok=True);alle=[n for n in P.LEUTE if n!='laeuferin']          # im Sportzeug setzt sich hier keiner hin
    for n in [x for x in sys.argv[1:] if x in alle] or alle:js,b,z=person(n,alle.index(n));json.dump(js,open(f'{ZW}/{n}.json','w'));open(f'{ZW}/{n}.z','wb').write(b);print(n,'Bilder',z,'roh',js['roh']//1024,'KB, gepackt',len(b)//1024,'KB',flush=True)
    bi=bytearray();ges=dict(knochen=30,leute={})
    for n in alle:
        if not os.path.exists(f'{ZW}/{n}.json'):continue
        js=json.load(open(f'{ZW}/{n}.json'));b=open(f'{ZW}/{n}.z','rb').read();js['ab']=[len(bi),len(b)];bi.extend(b);ges['leute'][n]=js
    for d,inh in(('gaeste.bin',bytes(bi)),('gaeste.json',json.dumps(ges,separators=(',',':')).encode())):open(AUS+d+'.neu','wb').write(inh);os.replace(AUS+d+'.neu',AUS+d)
    print('gaeste.bin',len(bi)//1024,'KB',len(ges['leute']),'Leute')
