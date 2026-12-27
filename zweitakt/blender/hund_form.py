#!/usr/bin/env python3
"""Fabians Hund, Teil 1: die Form. Frei erfundener mittelgrosser Mischling, Widerrist 0,50 m. Koerper aus weich verschmolzenen Teilen (Kegel, Ellipsoide, Querschnitte) in Godot-Achsen: x rechts, y hoch, -z vorn.
Gebraucht von hund.py. Jedes Teil kennt seinen Knochen, die Strichrichtung des Fells und die Haarlaenge."""
import numpy as np
A=np.array;C,S=np.cos,np.sin
def Rx(a):a=np.radians(a);return A([[1,0,0],[0,C(a),-S(a)],[0,S(a),C(a)]])
def Ry(a):a=np.radians(a);return A([[C(a),0,S(a)],[0,1,0],[-S(a),0,C(a)]])
def Rz(a):a=np.radians(a);return A([[C(a),-S(a),0],[S(a),C(a),0],[0,0,1]])
runter=lambda a:A([0,-C(np.radians(a)),-S(np.radians(a))])          # Glied mit Winkel a gegen die Senkrechte, + = nach vorn
# ---------------------------------------------------------------- Gelenke. Beinwinkel im Stand: vorn Schulterblatt, Oberarm, Unterarm, Mittelhand, Zehen; hinten Ober-, Unterschenkel, Mittelfuss, Zehen
VL=[.128,.128,.158,.062,.050];VW=[27,-40,3,12,70];HL=[.165,.165,.108,.050];HW=[22,-42,8,72]
NAMEN=['becken','lende','brust','hals1','hals2','kopf','kiefer','zunge','ohr_l','ohrs_l','ohr_r','ohrs_r','schwanz1','schwanz2','schwanz3','schwanz4','schwanz5',
 'blatt_l','oarm_l','uarm_l','hand_l','vzeh_l','blatt_r','oarm_r','uarm_r','hand_r','vzeh_r','ober_l','unter_l','fuss_l','hzeh_l','ober_r','unter_r','fuss_r','hzeh_r','lid_l','lid_r']
B={n:i for i,n in enumerate(NAMEN)}
KOPF_P=A([0,.588,-.178]);KOPF_N=-14.                                 # Drehpunkt am Hinterkopf, Nase etwas nach unten
KG=1.07;kp=lambda p:KOPF_P+KG*(Rx(KOPF_N)@np.atleast_2d(A(p,float)).T).T        # Kopfmasse -> Welt
SCHW=[(.448,.472),(.404,.520),(.344,.546),(.284,.558),(.228,.570),(.176,.592)]          # Schwanz (y,z)
def gelenke():
    J=np.zeros((len(NAMEN),3));E=np.zeros(len(NAMEN),int)-1
    def s(n,p,e):J[B[n]]=p;E[B[n]]=B[e] if e else -1
    s('becken',(0,.452,.350),None);s('lende',(0,.455,.205),'becken');s('brust',(0,.450,.09),'lende');s('hals1',(0,.420,-.045),'brust');s('hals2',(0,.505,-.112),'hals1');s('kopf',KOPF_P,'hals2')
    s('kiefer',kp((0,-.016,-.050))[0],'kopf');s('zunge',kp((0,-.030,-.105))[0],'kiefer')
    for q,v in(('l',-1),('r',1)):
        s('ohr_'+q,kp((v*.040,.052,-.032))[0],'kopf');s('ohrs_'+q,kp((v*.063,.094,-.040))[0],'ohr_'+q);s('lid_'+q,kp((v*.0300,.0235,-.0905))[0],'kopf')
        p=A([v*.052,.478,-.004]);x=[v*.052,v*.074,v*.078,v*.068,v*.064,v*.064]
        for i,n in enumerate(('blatt_','oarm_','uarm_','hand_','vzeh_')):s(n+q,(x[i],p[1],p[2]),'brust' if i==0 else ('blatt_','oarm_','uarm_','hand_')[i-1]+q);p=p+runter(VW[i])*VL[i]
        p=A([v*.055,.418,.415]);x=[v*.055,v*.078,v*.070,v*.066]
        for i,n in enumerate(('ober_','unter_','fuss_','hzeh_')):s(n+q,(x[i],p[1],p[2]),'becken' if i==0 else ('ober_','unter_','fuss_')[i-1]+q);p=p+runter(HW[i])*HL[i]
    for i in range(5):s('schwanz%d'%(i+1),(0,)+SCHW[i],'becken' if i==0 else 'schwanz%d'%i)
    return J,E
J,ELT=gelenke()
# ---------------------------------------------------------------- Teile
def teile():
    """(Knochen, Art, Masse, weich, Strich, Haarlaenge m)"""
    T=[]
    def k(b,a,c,ra,rb,s=(1,1,1),w=.020,st=None,h=.006):a,c=A(a,float),A(c,float);T.append((b,'k',(a,c,ra,rb,A(s,float)),w,A(st if st is not None else (c-a)/max(np.linalg.norm(c-a),1e-9),float),h))
    def e(b,m,r,R=np.eye(3),w=.020,st=(0,0,1),h=.006):T.append((b,'e',(A(m,float),A(r,float)*(KG if b=='kopf' else 1.),R),w,A(st,float),h))
    # Rumpf: z, oben, unten, halbe Breite (unten schmaler: Ei)
    R=A([(-.112,.410,.345,.014),(-.096,.440,.302,.046),(-.066,.470,.262,.074),(-.02,.494,.238,.090),(.035,.497,.232,.100),(.09,.490,.240,.105),(.155,.484,.258,.104),(.215,.482,.284,.095),(.270,.483,.308,.086),(.325,.485,.326,.083),(.38,.481,.338,.084),(.43,.466,.350,.076),(.472,.444,.368,.054),(.498,.426,.388,.018)])
    T.append(('brust','r',(R,-.112,.498),.03,A([0,-.25,1.]),.010))
    # Hals: kraeftig, Kehle nicht zu duenn
    k('hals1',(0,.410,-.030),(0,.494,-.104),.099,.083,(.82,1,1),.05,(0,-.75,.65),.017);k('hals2',(0,.494,-.104),(0,.572,-.160),.083,.066,(.86,1,1),.010,(0,-.7,.7),.014);e('hals1',(0,.392,-.070),(.062,.075,.045),np.eye(3),.045,(0,-1,.2),.018)
    # ---- Kopf (Masse des Kopfes, dann gedreht)
    Rk=Rx(KOPF_N);K=lambda p:kp(p)[0];D=lambda v:Rk@A(v,float)
    e('kopf',K((0,.026,-.046)),(.050,.041,.058),Rk,.018,D((0,.35,1)),.0045)                       # Schaedel
    e('kopf',K((0,.032,-.082)),(.034,.027,.026),Rk,.016,D((0,.5,1)),.003)                         # Stirn
    e('kopf',K((0,.050,-.006)),(.020,.016,.024),Rk,.020,D((0,-.2,1)),.006)                        # Hinterhaupt
    for v in(-1,1):
        e('kopf',K((v*.033,.001,-.062)),(.021,.029,.036),Rk,.018,D((v*.3,-.45,.9)),.006)           # Backe
        e('kopf',K((v*.0225,.0395,-.0900)),(.0125,.0075,.012),Rk@Ry(-v*20),.010,D((v*.3,.7,.6)),.0025)    # Augenbraue
        e('kopf',K((v*.026,.0085,-.098)),(.0115,.008,.018),Rk,.010,D((v*.5,-.3,.9)),.0025)        # Jochbein
        e('kopf',K((v*.0125,-.013,-.150)),(.0145,.0160,.038),Rk,.010,D((v*.4,-.6,.7)),.002)        # Lefze
        e('kopf',K((v*.0095,-.006,-.180)),(.0115,.0115,.0135),Rk,.008,D((v*.5,-.4,.7)),.0012)      # Schnauzenpolster
    k('kopf',K((0,.004,-.095)),K((0,-.0015,-.174)),.0262,.0190,(.95,1,1),.016,D((0,.1,1)),.002)      # Schnauze
    k('kopf',K((0,.0155,-.105)),K((0,.0095,-.181)),.0130,.0105,(1.08,1,1),.010,D((0,.1,1)),.0014)   # Nasenruecken
    e('kopf',K((0,.0055,-.1955)),(.0145,.0115,.0095),Rk,.004,D((0,.1,1)),.0)                         # Nasenspiegel
    for v in(-1,1):e('kopf',K((v*.036,.046,-.030)),(.012,.014,.020),Rk@Rz(v*-25),.014,D((v*.5,.6,.3)),.004)      # Ohransatz
    # ---- Vorderbeine
    for v,q in((-1,'l'),(1,'r')):
        g=lambda n:J[B[n+q]]
        s_,o,u,h,z=g('blatt_'),g('oarm_'),g('uarm_'),g('hand_'),g('vzeh_')
        k('blatt_'+q,s_+A([v*.004,-.012,.012]),o+A([-v*.012,.018,.018]),.034,.050,(.62,1,1),.034,(0,-.8,.6),.011)
        k('oarm_'+q,o+A([-v*.006,0,.006]),u+A([-v*.006,.006,-.004]),.044,.036,(.66,1,1),.032,(0,-.8,.6),.010)
        k('uarm_'+q,u+A([0,.004,-.002]),u*.45+h*.55,.0315,.0215,(.80,1,1),.016,(0,-1,.15),.006);k('uarm_'+q,u+A([0,.012,.014]),u+A([0,-.012,.008]),.0165,.012,(.8,1,1),.014,(0,-.6,.8),.010)
        k('uarm_'+q,u*.45+h*.55,h+A([0,.010,0]),.0215,.0172,(.86,1,1),.004,(0,-1,.1),.004);e('uarm_'+q,h+A([0,0,-.002]),(.0168,.0180,.0182),np.eye(3),.006,(0,-1,.1),.003)
        k('hand_'+q,h,z+A([0,-.004,-.004]),.0165,.0172,(1.05,1,.95),.006,(0,-1,0),.003);pfote(T,'vzeh_'+q,'hand_'+q,z,v,1.);e('hand_'+q,h+A([0,-.014,.0135]),(.006,.007,.005),np.eye(3),.004,(0,-1,0),0.)
        # ---- Hinterbeine
        H,kn,sg,mz=g('ober_'),g('unter_'),g('fuss_'),g('hzeh_')
        k('ober_'+q,H+A([-v*.004,-.012,-.006]),kn+A([-v*.010,.030,.012]),.072,.044,(.52,1,1),.034,(0,-.85,.5),.011);k('ober_'+q,H+A([-v*.006,-.045,.040]),kn+A([-v*.006,-.012,.055]),.046,.026,(.50,1,1),.030,(0,-.9,.4),.016)
        k('ober_'+q,kn*.55+H*.45,kn+A([0,.002,.004]),.044,.0330,(.64,1,1),.014,(0,-.9,.3),.008)
        k('unter_'+q,kn+A([0,-.004,.010]),kn*.42+sg*.58,.0345,.0200,(.68,1,1),.010,(0,-.9,.4),.008);k('unter_'+q,kn*.45+sg*.55,sg+A([0,.004,-.004]),.0200,.0150,(.78,1,1),.004,(0,-1,.2),.004)
        k('unter_'+q,kn*.48+sg*.52+A([0,.008,.024]),sg+A([0,.020,.013]),.0120,.0085,(.62,1,1),.014,(0,-1,.2),.009)
        k('fuss_'+q,sg+A([0,.016,.012]),sg+A([0,-.012,.004]),.0115,.0130,(.78,1,1),.010,(0,-1,.2),.004);k('fuss_'+q,sg,mz+A([0,-.004,-.004]),.0155,.0158,(.98,1,1),.005,(0,-1,0),.0035);pfote(T,'hzeh_'+q,'fuss_'+q,mz,v,.92)
    # ---- Schwanz
    for i in range(5):
        a,c=A((0,)+SCHW[i]),A((0,)+SCHW[i+1]);r=[.0240,.0175,.0135,.0110,.0090,.0060];k('schwanz%d'%(i+1),a,c,r[i],r[i+1],(1,1,1),.034 if i==0 else .0025,None,(.016,.026,.032,.034,.030)[i])
    return T
def pfote(T,b,bh,z,v,g):
    """Ballen und vier Zehen mit Krallen. z = Grundgelenk"""
    P_=lambda x,y,zz:A([z[0]+x*g,y*g,z[2]+zz*g])
    T.append((b,'e',(P_(0,.0195,-.011),A([.0235,.0190,.0265])*g,np.eye(3)),.014,A([0,-.3,-1.]),.003))
    T.append((bh,'e',(P_(0,.0125,.004),A([.0150,.0110,.0130])*g,np.eye(3)),.006,A([0,-1.,0]),0.))                      # Ballen
    for x,zz,r in((-.0195,-.026,.0098),(-.0072,-.0405,.0108),(.0072,-.0405,.0108),(.0195,-.026,.0098)):
        T.append((b,'k',(P_(x*.75,.0225,zz+.018),P_(x,.0128,zz),.0100*g,r*g,A([.95,1.,1.])),.0045,A([0,-.4,-1.]),.002))
        T.append((b,'k',(P_(x*1.03,.0115,zz-.0085),P_(x*1.06,.0060,zz-.0165),.0040*g,.0014*g,A([.8,1.,1.])),.0015,A([0,-.4,-1.]),0.))
# ---------------------------------------------------------------- Abstand
def d_teil(p,t):
    art,m=t[1],t[2]
    if art=='k':
        a,b,ra,rb,s=m;mi=(a+b)/2;q=(p-mi)/s+mi;a_=(a-mi)/s+mi;b_=(b-mi)/s+mi;d=b_-a_;h=np.clip(((q-a_)@d)/max(d@d,1e-9),0,1);return (np.linalg.norm(q-a_-h[:,None]*d,axis=1)-(ra+(rb-ra)*h))*s.min()**.6
    if art=='e':
        c,r,R=m;q=(p-c)@R;k0=np.linalg.norm(q/r,axis=1);k1=np.linalg.norm(q/(r*r),axis=1);return np.where(k0<1e-6,-r.min(),k0*(k0-1)/np.maximum(k1,1e-9))
    if art=='r':
        R,a,b=m;z=np.clip(p[:,2],a,b);o,u,w=(np.interp(z,R[:,0],R[:,i]) for i in(1,2,3));c=(o*.46+u*.54);hy=np.where(p[:,1]>c,o-c,c-u);y=(p[:,1]-c)/hy;yy=np.clip(y,-1.1,1.1)**2;w=w*np.where(y<0,1-.30*yy,1-.18*yy);k0=np.sqrt((np.abs(p[:,0])/w)**2.15+np.abs(y)**2.15+1e-12)
        d=(k0**(2/2.15)-1)*np.minimum(w,(o-u)*.5);dz=np.abs(p[:,2]-z);return np.where(dz>0,np.hypot(np.maximum(d,0),dz)+np.minimum(d,0),d)
    if art=='o':                                                     # Ohr: flaches Blatt, quer gestreckt
        a,b,ra,rb,qx,dick=m;d=b-a;l=np.linalg.norm(d);d=d/l;n=np.cross(d,qx);n/=np.linalg.norm(n);qx=np.cross(n,d);r=p-a;h=r@d;t=np.clip(h/l,0,1);w=np.maximum(ra+(rb-ra)*t**(1. if rb>.01 else 2.6),.003);x=r@qx;y=r@n-np.sign(n[1]+1e-9)*.006*(1-np.clip(x/w,-1,1)**2)
        ex=np.maximum(np.abs(x)-w,0);eh=np.maximum(np.abs(h-l/2)-l/2,0);return np.sqrt(ex**2+eh**2+y**2)-dick
def feld(p,T,je=False):
    D=np.stack([d_teil(p,t) for t in T])
    if je:return D
    r=D[0]
    for d,t in zip(D[1:],T[1:]):k=t[3];q=np.clip(.5+.5*(r-d)/k,0,1);r=r+(d-r)*q-k*q*(1-q)
    return r
AUGE=[kp((v*.0291,.0222,-.0890))[0] for v in(-1,1)];AUGE_R=.0121
def koerper(p,T):
    """Koerper ohne Unterkiefer: Mund ausgehoehlt, Augenhoehlen"""
    d=feld(p,T);q=(p-KOPF_P)@Rx(KOPF_N)/KG                              # Kopfmasse
    for a in AUGE:                                                   # Hoehle, Lidrand bleibt stehen
        e=np.linalg.norm(p-a,axis=1)-(AUGE_R+.0012);k=.0025;h=np.clip(.5-.5*(d+e)/k,0,1);d=d+(-e-d)*h+k*h*(1-h)
    # Mundspalte und Rachen: unterhalb der Lefzenkante alles vor den Backen weg (dort liegt der Unterkiefer)
    spalt=mund(q);k=.0025;h=np.clip(.5-.5*(d+spalt)/k,0,1);d=d+(-spalt-d)*h+k*h*(1-h);n=np.linalg.norm((q-A([0,.0050,-.2040]))*A([1,1,1.])-np.sign(q[:,:1])*A([.0068,0,0]),axis=1)-.0030;return np.maximum(d,-n)
def mundhoehe(z):return np.interp(z,[-.200,-.180,-.150,-.115,-.092,-.080],[-.0165,-.0215,-.0240,-.0210,-.0150,-.0120])          # Unterkante der Lefze (Kopfmasse)
def mund(q):
    """< 0 = Mundraum: Gaumen bis zum Unterkiefer"""
    x,y,z=np.abs(q[:,0]),q[:,1],q[:,2];w=np.interp(z,[-.190,-.150,-.10,-.062],[.0095,.0125,.0165,.0150])
    innen=np.maximum(np.maximum(x-w,y-(-.0085)),np.maximum(-.182-z,z+.066));unten=np.maximum(y-mundhoehe(z)-.18*np.maximum(x-.010,0),np.maximum(z+.086+np.maximum(-y-.016,0)*.55,-.215-z));return np.minimum(innen,unten)
def kiefer(p):
    """Unterkiefer: Bogen mit Mundboden, vorn rund. Passt in den Mundraum"""
    q=(p-KOPF_P)@Rx(KOPF_N)/KG;T=[(0,'k',(A([0,-.0235,-.070]),A([0,-.0270,-.166]),.0190,.0105,A([1.05,1.,1.])),.01),(0,'k',(A([0,-.0170,-.045]),A([0,-.0250,-.110]),.0230,.0155,A([1.05,1.,1.])),.012),(0,'e',(A([0,-.0265,-.171]),A([.0115,.0100,.0100]),np.eye(3)),.008)]
    d=feld(q,T);o=q[:,1]-(mundhoehe(q[:,2])-.0012);d=np.maximum(d,o)
    w=np.interp(q[:,2],[-.180,-.150,-.10,-.06],[.004,.0072,.0118,.0130]);mulde=np.maximum(np.maximum(np.abs(q[:,0])-w,-(q[:,1]+.0325)),np.maximum(-.158-q[:,2]+.6*np.abs(q[:,0]),q[:,2]+.055));return np.maximum(d,-mulde)
def netz(f,lo,hi,h,grob=4):
    """Marching Cubes im schmalen Band: grob abtasten, nur nahe der Haut fein rechnen"""
    from skimage.measure import marching_cubes
    from scipy.ndimage import map_coordinates
    lo,hi=A(lo,float),A(hi,float);n=np.ceil((hi-lo)/(h*grob)).astype(int)+1;f_=lambda q:np.concatenate([f(q[i:i+200000]) for i in range(0,len(q),200000)])
    g=np.stack(np.meshgrid(*[np.arange(m) for m in n],indexing='ij'),-1).reshape(-1,3);G=f_(lo+g*h*grob).reshape(n);N=(n-1)*grob+1
    i=np.stack(np.meshgrid(*[np.arange(m) for m in N],indexing='ij'),-1).reshape(-1,3).astype('f4');W=map_coordinates(G,(i/grob).T,order=1).reshape(N);b=np.abs(W.ravel())<h*grob*1.8;W.ravel()[b]=f_(lo+i[b]*h);v,t,_,_=marching_cubes(W,0.);return v*h+lo,t
def gewichte(p,T):
    """je Punkt: Knochengewichte, Strichrichtung, Haarlaenge (weich gemischt)"""
    D=feld(p,T,True);w=np.exp(-np.maximum(D-D.min(0),0)/np.maximum(.010,np.minimum(A([t[3] for t in T])[:,None]*.45,.016)));G=np.zeros((len(p),len(NAMEN)))
    z=p[:,2];be=np.clip((z-.235)/.12,0,1);be=be*be*(3-2*be);br=np.clip((.195-z)/.13,0,1);br=br*br*(3-2*br)
    for i,t in enumerate(T):
        if t[1]=='r':G[:,B['becken']]+=w[i]*be;G[:,B['brust']]+=w[i]*br;G[:,B['lende']]+=w[i]*np.clip(1-be-br,0,1)
        else:G[:,B[t[0]]]=np.maximum(G[:,B[t[0]]],w[i])
    v=w**1.5;st=(v.T@A([t[4] for t in T]));h=(v.T@A([t[5] for t in T]))/v.sum(0);return G/G.sum(1,keepdims=True),st/np.maximum(np.linalg.norm(st,axis=1,keepdims=True),1e-9),h
