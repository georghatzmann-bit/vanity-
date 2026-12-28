#!/usr/bin/env python3
"""Zubehoer: Bauarten, die an mehreren Mopeds sitzen (Griffe, Hebel, Spiegel, Schildhalter, Blinker, Zusatzlicht, Gabeln). Masse in mm.
Der Sitz kommt immer aus dem Serienteil selbst (Achse des Griffs, Ebene des Hebels ...), darum passt dieselbe Bauart ueberall."""
from teile_zub_rad import *
def alle_punkte(n,mats=None):
    L=[d['V'][np.unique(d['T'])] for d in n.surf if mats is None or d['mat'] in mats];return np.concatenate(L) if L else np.concatenate([d['V'] for d in n.surf])
def schnitt(V,N,T,n,d):
    """behaelt die Seite V@n >= d und schneidet Dreiecke an der Ebene"""
    n=V3(n,float);s=V@n-d;a=s[T]>=0;k=a.sum(1);out=[T[k==3]];nv=[];nn=[];L=[];b=len(V)
    def pt(i,j):
        t=s[i]/(s[i]-s[j]);nv.append(V[i]+(V[j]-V[i])*t);q=N[i]+(N[j]-N[i])*t;nn.append(q/(np.linalg.norm(q)+1e-9));return b+len(nv)-1
    for t,m in zip(T[(k==1)|(k==2)],a[(k==1)|(k==2)]):
        for _ in range(3):
            if (m[0] and not m[1] and not m[2]) or (not m[0] and m[1] and m[2]):break
            t=np.roll(t,-1);m=np.roll(m,-1)
        i,j,l=t;p,q=pt(i,j),pt(i,l)
        if m[0]:L.append((i,p,q))
        else:L+=[(p,j,l),(p,l,q)]
    if L:out.append(np.array(L))
    return (np.r_[V,nv] if nv else V),(np.r_[N,nn] if nn else N),np.concatenate(out).astype(np.int64)
def eckennormalen(V,N):
    """eine gemeinsame Richtung je Ort: sonst reisst eine aufgesetzte Schicht an jeder harten Kante auf und die Farbe darunter blitzt durch"""
    k=np.unique(np.round(V,2),axis=0,return_inverse=True)[1].ravel();S=np.zeros((k.max()+1,3));np.add.at(S,k,N);n=S/np.maximum(np.linalg.norm(S,axis=1,keepdims=True),1e-9);n=np.where(np.linalg.norm(S,axis=1,keepdims=True)>1e-6,n,0)[k]
    c=np.full(len(S),1.);np.minimum.at(c,k,(n*N).sum(1));return n/np.clip(c[k],.55,1)[:,None]
def kopie(B,quelle,stoff=None,schnitte=(),xf=None,teilen=None,nur=None,dick=0.,ecken=False):
    """Serienstueck noch einmal, in anderem Stoff, beschnitten oder verformt. stoff = {alt:neu}, neu=None laesst weg. teilen(Mitten,alt)->Liste Stoffe je Dreieck. xf(V)->V (Normalen neu). dick = so viel mm ueber der Flaeche, ecken=True haelt die Schicht an harten Kanten zusammen (nur fuer runde Formen, an engen Kerben schlechter)"""
    p=P()
    for d in B.M[quelle].surf:
        m=(stoff or {}).get(d['mat'],d['mat'])
        if m is None or(nur and d['mat'] not in nur):continue
        V,N,T=d['V'],d['N'],d['T'];V=V+(eckennormalen(V,N) if ecken else N)*dick if dick else V
        for n,w in schnitte:V,N,T=schnitt(V,N,T,n,w)
        if not len(T):continue
        C=V[T].mean(1);W=xf(V) if xf else V;S=teilen(C,m) if teilen else np.full(len(T),m,object)
        for q in set(S):
            t=T[S==q]
            if q:p.add(Geo(W,t) if xf else Geo(V,t,None,N[t]),q)
    return p
def pca(V):
    c=V.mean(0);return c,np.linalg.svd(V-c,full_matrices=False)[2]
# ---------------------------------------------------------------- Griffe
def griff_achse(B,s):
    """(Anfang innen, Richtung nach aussen, Laenge) des Gummis"""
    n=B.M['griffe__stock__'+s];V=alle_punkte(n,('gummi',));c,E=pca(V);d=E[0] if E[0][0]*(1 if s=='r' else -1)>0 else -E[0];t=(V-c)@d;r=np.linalg.norm((V-c)-t[:,None]*d,axis=1);return c+d*t.min(),d,float(t.max()-t.min())
def gummi_rohr(L,fr,fm=None,nt=44,dz=2.,farbe='rot',m='gummi'):
    nz=int(L/dz);z=np.linspace(0,L,nz+1);t=np.arange(nt)*2*math.pi/nt;Z_,A=np.meshgrid(z,t,indexing='ij');R=fr(A,Z_);g=grid(np.stack([R*np.cos(A),R*np.sin(A),Z_],2),False,True);V=g.V;p=P()
    w=np.cross(V[g.T[0,1]]-V[g.T[0,0]],V[g.T[0,2]]-V[g.T[0,0]])@(V[g.T[0]].mean(0)*V3([1,1,0]));g=g if w>0 else g.flip()
    if fm is None:p.add(g,m);return p
    C=g.V[g.T].mean(1);k=fm(np.arctan2(C[:,1],C[:,0]),C[:,2]);p.add(Geo(g.V,g.T[~k]),m);p.add(Geo(g.V,g.T[k]),farbe);return p
def griff_stil(stil,L):
    """Griff um z, z=0 innen; Bund innen, Muster nach Art"""
    r0=15.6;p=P();stufe=lambda x,a,b:np.clip((x-a)/(b-a),0,1)
    bund=lambda z:7.5*(1-stufe(z,4.5,7.))+2.6*stufe(z,L-7,L-4)
    if stil=='rille':p=gummi_rohr(L,lambda a,z:r0+bund(z)+1.1*np.clip(np.sin(z*2*math.pi/6.2)*2.2,-.5,1)*(z>9)*(z<L-9),None,30,1.35)
    elif stil=='waffel':p=gummi_rohr(L,lambda a,z:r0+bund(z)+1.35*np.clip(np.sin(a*14)*2.4,-.2,1)*np.clip(np.sin(z*2*math.pi/7.4)*2.4,-.2,1)*(z>9)*(z<L-9),None,84,1.8)
    elif stil=='zwei':                                                                     # zweifarbig: Daumenseite Waffel, Handballen mit farbiger Einlage in schraegen Feldern
        inlay=lambda a,z:(np.abs(np.angle(np.exp(1j*(a-1.35))))<.92+.12*np.sin(z*.19))*(z>13)*(z<L-12)*(((z+9*np.sin(a))%26)<21)>0
        p=gummi_rohr(L,lambda a,z:r0+bund(z)+np.where(inlay(a,z),.9,1.2*np.clip(np.sin(a*13)*2.2,-.2,1)*np.clip(np.sin(z*2*math.pi/6.8)*2.2,-.2,1)*(z>9)*(z<L-9)),inlay,72,1.8)
    elif stil=='renn':                                                                     # feine Pyramiden, farbiger Ring innen und aussen
        p=gummi_rohr(L,lambda a,z:r0+.3+bund(z)+1.*np.clip(np.sin(a*16+z*.55)*1.8,-.2,1)*np.clip(np.sin(a*16-z*.55)*1.8,-.2,1)*(z>13)*(z<L-15),lambda a,z:((z>7.2)&(z<12.4))|((z>L-14)&(z<L-8.5)),80,1.7)
    elif stil=='gel':p=gummi_rohr(L,lambda a,z:r0+1.6+bund(z)+1.1*np.sin((z-9)/(L-18)*math.pi).clip(0)*(z>9)*(z<L-9)+.55*np.clip(np.sin(z*2*math.pi/11.)*3,-1,.6),None,36,1.8)
    p.add(rev([(11.2,-.2),(r0+7.3,-.2),(r0+7.5,.4)],40),'gummi');p.add(rev([(r0+2.4,L-.2),(r0-.6,L+.6),(0,L+.6)],36),'gummi');return p
def lenkerende(stil='rille'):
    """Gewicht am Lenkerende um z ab z=0"""
    if stil=='rille':p=P((rev(fillet([(0,0),(13.6,0),(15,1.4),(15,7),(13.2,7.8),(13.2,10.2),(15,11),(15,17),(13.2,17.8),(13.2,20.2),(15,21),(15,26),(12.4,29.4),(4.2,29.4),(4.2,24),(0,24)],[0,0,.8,.3,.3,.3,.3,.3,.3,.3,.3,1.5,1,0,0,0],12),44),'rot',None));return p+bolt(6,typ='inbus',washer=False).xf(t=(0,0,22.5))
    p=P((rev([(0,0),(14.6,0),(15.4,1),(15.4,8),(14.6,8.6)],44),'schwarz',None),(rev([(14.4,8.4),(16.2,9),(16.2,14.6),(14.4,15.2)],44),'rot',None),(rev([(14.6,15),(15.4,15.6),(15.4,24),(13.2,28.6),(6,30),(5,29),(5,24),(0,24)],44),'schwarz',None));return p+bolt(6,typ='inbus',washer=False).xf(t=(0,0,23))
def griffe(B,stil,ende=None,gummi=True):
    for s in'lr':
        a,d,L=griff_achse(B,s);M=aim(d,(0,0,1));p=griff_stil(stil,L) if gummi else P()
        if ende:p+=lenkerende(ende).xf(t=(0,0,L+.8))
        elif gummi:p.add(rev([(0,L+.4),(11.5,L+.4),(12.5,L+1.2),(12.5,L+4.5),(11.6,L+5.4),(0,L+5.4)],30),'schwarz')
        B.an('steer',p.xf(M,a),'__'+s,ang=48)
# ---------------------------------------------------------------- Hebel
def hebel(B,kurz=.88,quelle='armaturen__stock',eltern='steer',blatt='rot',wurzel='schwarz',rad='rot',halb=None):
    """gefraeste Klapphebel genau in der Ebene des Serienhebels: Wurzel, Gelenk mit Schraube, Blatt mit Taschen, Stellrad"""
    A=alle_punkte(B.M[quelle])
    for s,sg in(('l',-1),('r',1)):
        V=A[A[:,0]*sg>0]
        if not len(V):continue
        i,j=np.argmin(V[:,0]*sg),np.argmax(V[:,0]*sg);d0=unit(V[j]-V[i]);t=(V-V[i])@d0;a=V[t<t.min()+16].mean(0);e=V[t>t.max()-14].mean(0);d=unit(e-a);L=float(np.linalg.norm(e-a))*kurz
        _,E=pca(V);n=E[2] if E[2][2]>0 else -E[2];n=unit(n-d*(n@d));f=np.cross(n,d);f=f if f[1]>0 else -f;R=np.stack([d,f,np.cross(d,f)],1);q=P()   # Ebene: x entlang, y nach vorn
        m=np.linspace(0,1,15);mitte=lambda u:np.stack([u*L,13*np.sin(np.clip(u*1.25,0,1)*math.pi)-4*u],1)
        def streifen(u0,u1,b0,b1,knauf=0.):
            u=np.linspace(u0,u1,13);c=mitte(u);w=np.gradient(c,axis=0);w=np.stack([-w[:,1],w[:,0]],1)/np.linalg.norm(w,axis=1)[:,None];k=(u-u0)/(u1-u0);b=b0+(b1-b0)*k+knauf*np.exp(-((k-1)/.07)**2);return np.r_[c+w*b[:,None],(c-w*b[:,None])[::-1]]
        o=fillet(ccw(np.r_[streifen(.0,.30,9.5,7.2)]),0,30,True);q.add(ext(ccw(o),-5.6,5.6,1.4,[circle(4,14,mitte(V3([.03]))[0])],k=2),wurzel)
        o=ccw(streifen(.27,1.,6.8,5.1,2.4));T=[ccw(streifen(x,x+.125,2.6,2.4)) for x in(.42,.575,.73)];q.add(ext(fillet(o,[0]*len(o),30,True),-4.4,4.4,1.7,T,k=2),blatt)
        c=mitte(V3([.285]))[0];q+=bolt(6,typ='inbus',washer=False).xf(t=(c[0],c[1],5.6));q.add(circle_scheibe(c,5.2,-6.4,-4.),'schraube')
        c=mitte(V3([.13]))[0]+V3([0,12.5]);g=rev([(0,-6),(6.6,-6),(7.2,-5),(7.2,5),(6.6,6),(0,6)],18);q.add(g.xf(aim((1,0,0)),(*c,0)),rad)
        q.add(rev([(0,-7.5),(6.,-7.5),(6.6,-6),(6.6,6),(6.,7.5),(0,7.5)],24).xf(t=(*mitte(V3([.03]))[0],0)),'schraube')
        B.an(eltern,q.xf(R,a),'__'+s)
def circle_scheibe(c,r,z0,z1):return rev([(0,z0),(r-.5,z0),(r,z0+.5),(r,z1),(0,z1)],18).xf(t=(c[0],c[1],0))
# ---------------------------------------------------------------- Spiegel
def spiegelkopf(o,m='schwarz',tief=20.,rand=1.6,k=((1,0),(1.012,-1.5),(1.,-6),(.93,-13),(.74,-18),(.42,-20.5),(.02,-21.))):
    """Kopf aus einem Umriss: +z = Glas. Schale gewoelbt, Glas 1 mm vertieft"""
    o=ccw(V3(o,float));f=tief/21.;R=[np.c_[o*s,np.full(len(o),z*f)] for s,z in k];g=grid(np.stack(R[::-1]),False,True);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (n*(g.V[g.T].mean(1)*V3([1,1,0]))).sum()>0 else g.flip()
    i=inset(o,rand);r=grid(np.stack([np.c_[o,np.zeros(len(o))],np.c_[i,np.full(len(o),.2)],np.c_[i,np.full(len(o),-1.)]]),False,True);n=np.cross(r.V[r.T[:,1]]-r.V[r.T[:,0]],r.V[r.T[:,2]]-r.V[r.T[:,0]]);r=r if n[:len(o),2].sum()>=0 else r.flip()
    return P((g,m,None),(r,m,None),(cap(i,-1.,True),'spiegel',None))
def blick(c,auge):
    """Drehung, damit der Fahrer im Spiegel nach hinten sieht: z zum Fahrer hin"""
    n=unit(unit(V3(auge,float)-c)+V3([0,-1.,-.03]));return aim(n,(0,0,1))
def spiegel_paar(B,o,arm,kopf,m='schwarz',am='schwarz',r=4.6,fuss=True,tief=20.,eltern=None,schraeg=0.):
    """arm = Punkte relativ zu anb_spiegel (rechte Seite), kopf = Mitte des Glases relativ dazu"""
    auge=B.ort('cam_fp') if 'cam_fp' in B.M else V3([0,-200,1450])
    for s,sg in(('l',-1),('r',1)):
        A=B.ort('anb_spiegel_'+s);sp=lambda q:A+V3(q,float)*V3([sg,1,1]);c=sp(kopf);R=blick(c,auge);p=spiegelkopf(V3(o,float)*V3([sg,1]),m,tief)
        if schraeg:p=p.xf(rotm((0,0,1),schraeg*sg))
        p=p.xf(R,c);q=[sp(x) for x in arm]+[c-R[:,2]*(tief*.7)];p.add(tube(q,r,14,fil=14),am);p.add(rev([(0,-9),(7.5,-9),(9.5,-3),(9.5,3),(7.5,9),(0,9)],20).xf(R,c-R[:,2]*(tief+1)),am)
        if fuss:p.add(rev([(r-.4,-2),(13,-2),(13.6,0),(12,6),(8.,14),(r+.2,19)],26).xf(aim(unit(q[1]-q[0])),q[0]),'gummi');p.add(hexa(13,6).xf(aim(unit(q[1]-q[0])),q[0]+unit(q[1]-q[0])*19),'schraube')
        B.an(eltern or B.M['anb_spiegel_'+s].parent,p,'__'+s)
def spiegel_enden(B,R=41.,m='rot',unten=1.,o=None):
    """runder gefraester Spiegel an einer Klemme am Lenkerende; unten=1 haengt er unter dem Lenker, -1 steht er darueber"""
    auge=B.ort('cam_fp') if 'cam_fp' in B.M else V3([0,-200,1450])
    for s,sg in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);e=a+d*(L+9);M=aim(d,(0,0,1));p=P((rev([(11.4,-7.5),(17.5,-7.5),(18.2,-6.6),(18.2,6.6),(17.5,7.5),(11.4,7.5)],40).xf(M,e),'schwarz',None),(rev([(0,-7),(11.5,-7),(11.5,6.),(9,7.6),(0,7.6)],30).xf(M,e),'gefraest',None))
        c=e+V3([sg*46,26.,-unten*58.]);n=unit(c-e);W=blick(c,auge);k=circle(R,56) if o is None else V3(o,float)*V3([sg,1]);p+=spiegelkopf(k,m,13.,2.2,((1,0),(1.02,-1.2),(1.02,-7),(.985,-8.5),(.80,-11),(.55,-16),(.30,-20.5),(.02,-21))).xf(W,c)
        w=unit(V3([0,1.,0]));arm=ext(fillet([(-7,8),(7,8),(6,58),(4.5,76),(-4.5,76),(-6,58)],2.5,30,True),-4,4,1.1,[ccw(fillet([(-3.2,24),(3.2,24),(2.4,52),(-2.4,52)],2,30,True))],k=2);z=c-W[:,2]*13;h=unit(z-e);x=unit(np.cross(h,w));p.add(arm.xf(np.stack([x,h,np.cross(x,h)],1),e+h*8.),'schwarz');p+=bolt(5,typ='inbus').xf(aim(w),z+w*4);p+=bolt(5,typ='inbus').xf(aim(-w),e+h*18.-w*5);B.an('steer',p,'__'+s)
# ---------------------------------------------------------------- Schildhalter
def schildtraeger(w=112,h=138,dick=2.5,r=9,m='schwarz',schlitze=True):
    """Tragblech hinter dem Schild, lokal: x rechts, z oben, Schild sitzt bei y=-3 (Blick von hinten)"""
    H=[rr(22,5,2.4,(x,z)) for x in(-32,32) for z in(-h/2+22,h/2-22)]+[rr(40,16,7,(0,z)) for z in(-22,4,30)] if schlitze else []
    return P((ext(rrect(w,h,r),0,dick,.6,H,k=1).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)),m,None))
def schild_marken(B,ort,neig,eltern='frame',tiefer=26.,seit=0.):
    """neig = Neigung nach hinten oben in Grad (Schild zeigt nach hinten und etwas zum Himmel). tiefer = Mitte des grossen Schilds unter der des kleinen: 35 = gleiche Oberkante (Halter unter dem Ruecklicht), -35 = gleiche Unterkante (Halter darueber); seit = Versatz nach rechts"""
    a=math.radians(neig);v=V3([0,math.cos(a),-math.sin(a)]);u=V3([0,math.sin(a),math.cos(a)]);B._kette(eltern)
    for n,o in(('schild',V3(ort)),('schild_gross',V3(ort)-u*tiefer+V3([seit,0,0]))):
        q=Node(B.pre+'__'+n,eltern,o,dirR(v,u));B.N.append(q)
    return dirR(v,u)
def kennleuchte(p,M,o,b=62.):
    """schmale LED-Leiste ueber dem Schild, strahlt nach unten"""
    q=P((ext(rrect(b,15,5),-7,7,2,k=2).xf(np.stack([(1,0,0),(0,1,0),(0,0,1)],1).astype(float)),'schwarz',None));q.add(ext(rrect(b-10,7,2.5),-8.2,-6.6,.4,k=1),'glas');p+=q.xf(M,o)
def pfeilblinker(L=62.,h=15.,m='schwarz'):
    """kleiner LED-Blinker als Pfeil: Fuss bei 0, zeigt nach +x, leuchtet nach +y"""
    p=P();o=fillet([(8,-h*.36),(L*.45,-h/2),(L-3,-h*.12),(L,0),(L-4,h*.30),(L*.30,h/2),(8,h*.40)],[2,5,2,2,3,6,2],24,True);p.add(ext(o,-7,5.5,1.6,k=2).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)),m)
    i=inset(ccw(o),1.8);p.add(ext(i,4.5,7.6,1.2,k=2).xf(np.stack([(1,0,0),(0,0,1),(0,1,0)],1).astype(float)),'blinker') if False else p.add(ext(i[:, ::1],-9.4,-6.,1.2,k=2).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)),'blinker')
    p.add(tube([(-3,0,0),(10,0,0)],4.6,14),'gummi');p.add(rev([(4.6,-4),(9,-4),(9.5,-3),(8,1),(5,3)],20).xf(aim((1,0,0)),(0,0,0)),'gummi');return p
def blinker_an(B,name,ort,aussen,vorn,L=62.,h=15.,eltern=None):
    """aussen = Richtung vom Moped weg, vorn = +1 leuchtet nach vorn, -1 nach hinten"""
    x=unit(V3(aussen,float));y=V3([0,vorn,0.]);y=unit(y-x*(x@y));z=np.cross(x,y);R=np.stack([x,y,z],1);p=pfeilblinker(L,h)
    if z[2]<0:p=p.xf(S=(1,1,-1));p=P(*[(g,m,b) for g,m,b in p.it])
    B.an(eltern or 'frame',p.xf(R,ort),name)
# ---------------------------------------------------------------- LED-Strahler
def strahler(b=64.,h=52.,t=46.,n=2,m='schwarz'):
    """kleiner LED-Strahler: +y = Licht. Alugehaeuse mit Kuehlrippen, Linsen, Buegel mit zwei Schrauben"""
    A=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float);o=fillet([(-b/2+9,-h/2),(b/2-9,-h/2),(b/2,-h/2+9),(b/2,h/2-9),(b/2-9,h/2),(-b/2+9,h/2),(-b/2,h/2-9),(-b/2,-h/2+9)],2.5,30,True);p=P((ext(o,-t*.5,0,1.6,[inset(ccw(o),4.2)],k=2).xf(A),m,None))
    p.add(cap(inset(ccw(o),4.2),-max(t*.5-20.6,.4),False).xf(A),'schwarz')      # Boden hinter den Reflektoren, sonst verdeckt er die Leuchten
    for i in range(6):p.add(ext(rrect(b-8,2.2,.9),0,t*.42,.5,k=1).xf(A,(0,0,-h/2+7+i*(h-14)/5)),m)
    p.add(ext(rrect(b-10,h-10,5),0,4,.6,k=1).xf(A),m);nx=n;x0=[(i-(nx-1)/2)*((b-14)/nx) for i in range(nx)];r=min((b-14)/nx/2-1.,h/2-7)
    for x in x0:
        for z in((0,) if h<60 else(-h/4+1,h/4-1)):
            rr_=min(r,h/2-7 if h<60 else h/4-3);p.add(rev([(3.4,-t*.5+11+rr_*.9-16),(rr_*.62,-t*.5+rr_*.9),(rr_,-t*.5+rr_*.9+8)],22).flip().xf(aim((0,1,0)),(x,t*.5-rr_*1.8+3-(0),z)) if False else rev([(2.2,0),(rr_*.5,3),(rr_*.86,9),(rr_,14)][::-1],22).xf(aim((0,1,0)),(x,max(t*.5-20,.6),z)),'spiegel');p.add(rev([(0,2.6),(2.4,2.2),(3.6,.6),(3.6,0)][::-1],14).xf(aim((0,1,0)),(x,max(t*.5-19,1.6),z)),'licht_vorn')
    p.add(cap(inset(ccw(o),4.),t*.5-3.2,True).xf(np.stack([(1,0,0),(0,0,1),(0,1,0)],1).astype(float)),'glas') if False else p.add(cap(inset(ccw(o),4.),-(t*.5-3.2),False).xf(A),'glas')
    q=band([(-b/2-3,-4,2),(-b/2-3,-6,-h/2-9),(b/2+3,-6,-h/2-9),(b/2+3,-4,2)],14,2.4,(0,1,0),6);p.add(q,m)
    for sg in(-1,1):p+=bolt(5,typ='inbus').xf(aim((sg,0,0)),(sg*(b/2+4),-4,0))
    return p
# ---------------------------------------------------------------- Upside-Down-Gabel
def gabel_usd(B,xs,unten,oben,mitte,R=25.,r=18.5,fuss=None,brueckenhoehe=None):
    """dicke Rohre oben (farbig), duenne verchromte unten. unten/oben/mitte = Punkte auf der Gabelachse (y,z), xs = +-x"""
    u,o,m=[V3([0,*q],float) for q in(unten,oben,mitte)];d=unit(o-u);M=aim(d,(1,0,0));Lo=float(np.linalg.norm(o-m));Lu=float(np.linalg.norm(m-u))
    p=P();q=P()
    for x in xs:
        a=m+V3([x,0,0]);p.add(rev([(r+1,0),(R-1.5,0),(R+.5,1.5),(R+.5,18),(R-.8,20),(R-.8,Lo-16),(R,Lo-15),(R,Lo),(R-2,Lo+1.5),(9,Lo+1.5),(8,Lo+7),(0,Lo+7)],44).xf(M,a),'rot');p.add(rev([(r-.2,-5),(r+4,-5),(r+4.5,-3),(r+4.5,.5),(r,.5)],36).xf(M,a),'gummi')
        a=u+V3([x,0,0]);q.add(tube([a+d*6,a+d*(Lu+min(Lo-30,140))],r,34),'chrom')
    B.an('steer',p,'__o');return p,q,M,d
# ---------------------------------------------------------------- Flaechen am Moped abtasten
def dreiecke(B,namen,mats=None):
    """alle Dreiecke (n,3,3) der genannten Serienknoten"""
    L=[d['V'][d['T']] for n in ([namen] if isinstance(namen,str) else namen) for d in B.M[n].surf if mats is None or d['mat'] in mats];return np.concatenate(L)
def strahl(D,o,d):
    """erster Treffer eines Strahls: Ort oder None"""
    o,d=V3(o,float),unit(V3(d,float));a,e1,e2=D[:,0],D[:,1]-D[:,0],D[:,2]-D[:,0];h=np.cross(d,e2);q=(e1*h).sum(1);q=np.where(abs(q)<1e-9,1e-9,q);s=o-a;u=(s*h).sum(1)/q;c=np.cross(s,e1);v=(c@d)/q;t=(e2*c).sum(1)/q;k=(u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)&(t>1e-6)
    return o+d*t[k].min() if k.any() else None
def aussen(g):
    """dreht einen geschlossenen Koerper so, dass die Flaechen nach aussen zeigen"""
    a,b,c=[g.V[g.T[:,i]] for i in range(3)];return g if (np.cross(a,b)*c).sum()>0 else g.flip()
def kuehler(B,o,oben,b,h,t=17.,eltern='frame',schlauch=True):
    """Alukuehler: Netz mit Lamellen, zwei gefraeste Kaesten, Schrauben. o = Mitte, oben = Richtung (0,y,z)"""
    o=V3(o,float);u=unit(V3(oben,float));w=np.cross((1.,0,0),u);S=1. if w[1]>0 else -1.;n=w*S;M=np.stack([(1,0,0),u,w],1);p=P((ext(rrect(b,h,2),-t,t,.6,k=1).xf(M,o),'kasten',None));k=int(h/11)
    for i in range(k):p.add(ext(rrect(b-2,3.2,1.),S*t-2.4,S*t+2.4,.4,k=1).xf(M,o+M@V3([0,-h/2+6+i*(h-12)/(k-1),0])),'alu')
    k=int(b/4.9)
    for i in range(k):p.add(ext(rrect(.9,h-8,.3),S*(t-.4)-1,S*(t-.4)+1,.1,k=1).xf(M,o+M@V3([-b/2+3+i*(b-6)/(k-1),0,0])),'gefraest')
    for g in(1,-1):
        p.add(ext(rrect(26,h+10,8),-t-4,t+4,2.4,k=2).xf(M,o+M@V3([g*(b/2+12),0,0])),'gefraest')
        if schlauch:p.add(tube([o+M@V3([g*(b/2+12),h*.35,0]),o+M@V3([g*(b/2+12),h*.35,0])-n*40],15,24),'gummi')
        for y in(-h/2+3,h/2-3):p+=bolt(6,typ='inbus').xf(aim(n),o+M@V3([g*(b/2+12),y,0])+n*(t+4))
    B.an(eltern,p)
def gitter(B,o,oben,b,h,d=9.2,eltern='frame'):
    """gelochtes Alublech mit Gummikante und vier Schrauben"""
    o=V3(o,float);u=unit(V3(oben,float));w=np.cross((1.,0,0),u);S=1. if w[1]>0 else -1.;n=w*S;M=np.stack([(1,0,0),u,w],1);a=d*1.42;c=a*.87;nx,ny=int((b-16)/a),int((h-16)/c)
    H=[circle(d/2,6,(-nx*a/2+i*a+(a/2 if j%2 else 0),-(ny-1)*c/2+j*c)) for j in range(ny) for i in range(nx+(0 if j%2 else 1))]
    p=P((ext(rrect(b,h,10),0,1.6,.2,H,k=1).xf(M,o),'alu',None));q=np.c_[rrect(b-2,h-2,10),np.zeros(len(rrect(b-2,h-2,10)))];q=np.r_[q,q[:1]];p.add(tube((M@q.T).T+o+n*.8,3,8),'schwarz')
    for x in(-b/2+9,b/2-9):
        for y in(-h/2+9,h/2-9):p+=bolt(6,typ='inbus').xf(aim(n),o+M@V3([x,y,0])+n*2)
    B.an(eltern,p)
def raste(B,s,quelle='fussrasten__stock__',m='alu',farbe='rot',L=76.):
    """gefraeste, geraendelte Klappraste mit farbigem Kopf am Ort der Serienraste"""
    g=-1 if s=='l' else 1;o=B.ort(quelle+s);R=aim((g,0,0),(0,0,1));p=gummi_rohr(L,lambda a,z:9.6+.9*np.clip(np.sin(a*10+z*.8)*1.6,-1,1)*np.clip(np.sin(a*10-z*.8)*1.6,-1,1)*(z>2),None,60,2.,m=m).xf(R,o+[g*6,0,0])
    p.add(rev([(0,0),(12.4,0),(13,1),(13,6),(10,10),(0,11)],30).xf(R,o+[g*(L+5),0,0]),farbe);p.add(rev([(9,-4),(15,-4),(15.6,-3),(15.6,6),(14,8),(9,8)],30).xf(R,o),farbe);return p
