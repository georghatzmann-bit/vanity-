#!/usr/bin/env python3
"""Fabians Hund, Teil 2: Netz, Fell und Farbe. Frei erfunden, ganz aus Rechnung (Form in hund_form.py), keine fremden Daten.
Aufruf: python3 blender/hund.py [schnell]   (ca. 3 min) -> game/assets/models/hund/hund.json + hund.bin (Netze, Knochen) und hund_haut.png, hund_haut_n.png, hund_fell.png, hund_haar.png. Danach tools/import.sh.
Stufen: nah = Haut + Fell aus Huellen und Straehnen + Auge/Halsband (hoechstens 25000 Dreiecke), mittel, fern (nur Haut).
Farbe und Strich des Fells werden je Bildpunkt am Ort im Koerper gerechnet (Haarstrich = Rauschen, entlang der Strichrichtung verwischt), darum gibt es keine Naehte."""
import os,sys,json,time
import numpy as np,numba as nb
from PIL import Image,ImageDraw,ImageFilter
from scipy.ndimage import map_coordinates,gaussian_filter
from scipy.spatial import cKDTree
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import hund_form as H
from hund_form import A,C,S,Rx,Ry,Rz,J,ELT,NAMEN,B,kp,KOPF_P,KOPF_N,KG
AUS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/hund/');SCHNELL='schnell' in sys.argv
rng=np.random.default_rng(7);T0=time.time()
def sag(*a):print('%4.0fs'%(time.time()-T0),*a,flush=True)
TE=H.teile();NB=len(NAMEN)
weich=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
kopfmass=lambda p:(p-KOPF_P)@Rx(KOPF_N)/KG
# ================================================================ Netze
def bl_netz(V,T,ziel,gewicht=None,uv=False,rand=.004,winkel=66,seite=1.):
    """Dreiecke verringern (Blender) und abwickeln. gewicht: 0..1 je Punkt, 1 = dort feiner lassen"""
    import bpy
    me=bpy.data.meshes.new('t');me.from_pydata(V.tolist(),[],T.tolist());ob=bpy.data.objects.new('t',me);bpy.context.scene.collection.objects.link(ob);bpy.context.view_layer.objects.active=ob;ob.select_set(True)
    if ziel<len(T):
        m=ob.modifiers.new('d','DECIMATE');m.ratio=ziel/len(T);m.use_collapse_triangulate=True
        if gewicht is not None:
            g=ob.vertex_groups.new(name='g');q=np.round(gewicht*8).astype(int)
            for i in np.unique(q):g.add([int(x) for x in np.nonzero(q==i)[0]],float(i)/8,'REPLACE')
            m.vertex_group='g';m.vertex_group_factor=1.;m.invert_vertex_group=True
        bpy.ops.object.modifier_apply(modifier='d')
    if uv:
        bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.uv.smart_project(angle_limit=np.radians(winkel),island_margin=rand,scale_to_bounds=False);bpy.ops.object.mode_set(mode='OBJECT')
    me=ob.data;v=np.zeros(len(me.vertices)*3,'f');me.vertices.foreach_get('co',v);t=np.zeros(len(me.loops),'i');me.loops.foreach_get('vertex_index',t);u=np.zeros(len(me.loops)*2,'f')
    if uv:me.uv_layers.active.data.foreach_get('uv',u)
    bpy.data.objects.remove(ob);bpy.data.meshes.remove(me);v,t,u=v.reshape(-1,3).astype(float),t.reshape(-1,3),u.reshape(-1,3,2).astype(float);return v,t,(packen(v,t,u,rand,seite) if uv else u)
def mit_bild(V,T,U,ziel):
    """Dreiecke verringern, Bildkoordinaten bleiben am Netz haengen (keine Risse)"""
    import bpy
    me=bpy.data.meshes.new('t');me.from_pydata(V.tolist(),[],T.tolist());me.uv_layers.new(name='u').data.foreach_set('uv',U.reshape(-1).astype('f'));ob=bpy.data.objects.new('t',me);bpy.context.scene.collection.objects.link(ob);bpy.context.view_layer.objects.active=ob;ob.select_set(True)
    m=ob.modifiers.new('d','DECIMATE');m.ratio=ziel/len(T);m.use_collapse_triangulate=True;bpy.ops.object.modifier_apply(modifier='d');me=ob.data
    v=np.zeros(len(me.vertices)*3,'f');me.vertices.foreach_get('co',v);t=np.zeros(len(me.loops),'i');me.loops.foreach_get('vertex_index',t);u=np.zeros(len(me.loops)*2,'f');me.uv_layers.active.data.foreach_get('uv',u);bpy.data.objects.remove(ob);bpy.data.meshes.remove(me);return v.reshape(-1,3).astype(float),t.reshape(-1,3),u.reshape(-1,3,2).astype(float)
def packen(V,T,U,rand,seite=1.):
    """Inseln in echter Groesse dicht ins Feld 0..1 legen (Blenders eigenes Packen legt ohne Fenster alles in eine Spalte). seite = Breite/Hoehe des Zielfelds"""
    from scipy.sparse import coo_matrix;from scipy.sparse.csgraph import connected_components
    k=np.c_[T.ravel(),np.round(U.reshape(-1,2)*1e6)];_,i=np.unique(k,axis=0,return_inverse=True);i=i.reshape(-1,3);n=i.max()+1;_,l=connected_components(coo_matrix((np.ones(len(i)*2),(np.r_[i[:,0],i[:,1]],np.r_[i[:,1],i[:,2]])),(n,n)));l=l[i[:,0]];W=[]
    for j in np.unique(l):
        m=l==j;u=U[m];e,f=u[:,1]-u[:,0],u[:,2]-u[:,0];a=np.abs(e[:,0]*f[:,1]-e[:,1]*f[:,0]).sum();w=np.linalg.norm(np.cross(V[T[m][:,1]]-V[T[m][:,0]],V[T[m][:,2]]-V[T[m][:,0]]),axis=1).sum();u=u*np.sqrt(w/max(a,1e-12));q=u.reshape(-1,2);b=None
        for x in np.linspace(0,np.pi/2,31):
            R=A([[C(x),-S(x)],[S(x),C(x)]]);r=q@R.T;g=np.ptp(r,axis=0)
            if b is None or g[0]*g[1]<b[0]:b=(g[0]*g[1],r)
        r=b[1];r=r-r.min(0);r=r[:,::-1]*A([1,-1.])+A([0,np.ptp(r[:,0])]) if np.ptp(r[:,0])<np.ptp(r[:,1]) else r;W.append((m,r,np.ptp(r,axis=0)*A([1/seite,1.])))
    W.sort(key=lambda x:-x[2][1])
    def lege(s):
        N=256;hoehe=np.zeros(N);o=[]
        for m,r,g in W:
            b=int(np.ceil((g[0]*s+rand)*N));h=g[1]*s+rand
            if b>N:return None
            oben=np.lib.stride_tricks.sliding_window_view(hoehe,b).max(1);x=int(np.argmin(oben));y=oben[x]
            if y+h>1:return None
            hoehe[x:x+b]=y+h;o.append((x/N+rand/2,y+rand/2))
        return o
    a,b=.01,40.
    for _ in range(26):
        m_=(a*b)**.5
        if lege(m_) is None:b=m_
        else:a=m_
    O=np.zeros_like(U)
    for (m,r,g),o in zip(W,lege(a)):O[m]=(r*a*A([1/seite,1.])+A(o)).reshape(-1,3,2)
    e,f=O[:,1]-O[:,0],O[:,2]-O[:,0];print('   Bild',len(W),'Inseln, gefuellt %.2f, 1 m = %.2f'%(np.abs(e[:,0]*f[:,1]-e[:,1]*f[:,0]).sum()/2,a));return O
def normal(V,T):
    n=np.zeros_like(V);k=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]])
    for i in range(3):np.add.at(n,T[:,i],k)
    return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12)
def nur_groesstes(V,T):
    from scipy.sparse import coo_matrix;from scipy.sparse.csgraph import connected_components
    n,l=connected_components(coo_matrix((np.ones(len(T)*2),(np.r_[T[:,0],T[:,1]],np.r_[T[:,1],T[:,2]])),(len(V),len(V))));g=np.bincount(l[T[:,0]]);k=l[T[:,0]]==g.argmax();T=T[k];u,i=np.unique(T,return_inverse=True);return V[u],i.reshape(-1,3)
SCHN_P,SCHN_N=A([0,.512,-.118]),A([0,.76,-.65])                       # Schnitt quer durch den Hals, liegt unter dem Halsband
def halb(f,vz):return lambda p:np.maximum(f(p),vz*((p-SCHN_P)@SCHN_N)-.004)
def grundnetze():
    c=os.path.join(os.environ.get('ZT_HUND_ZW','/tmp'),'hund_zw%s.npz'%('s' if SCHNELL else ''));q=os.path.getmtime(H.__file__)
    if os.path.exists(c) and os.path.getmtime(c)>q:z=np.load(c);return [(z['v%d'%i],z['t%d'%i]) for i in range(4)]
    k=lambda p:H.koerper(p,TE);h=.0045 if SCHNELL else .0032
    L=[nur_groesstes(*H.netz(halb(k,1),(-.14,-.008,-.17),(.14,.60,.66),h))];sag('Rumpf',len(L[0][1]))
    m=kp((0,.01,-.08))[0];L.append(nur_groesstes(*H.netz(halb(k,-1),m-(.085,.125,.155),m+(.085,.105,.125),.0026 if SCHNELL else .0017)));sag('Kopf',len(L[1][1]))
    m=kp((0,-.02,-.11))[0];L.append(nur_groesstes(*H.netz(H.kiefer,m-.075,m+.075,.0017)));sag('Kiefer',len(L[2][1]));L.append(nur_groesstes(*H.netz(k,(-.14,-.008,-.47),(.14,.75,.66),.0055 if SCHNELL else .0042)));sag('ganz',len(L[3][1]));np.savez(c,**{a+str(i):x for i,vt in enumerate(L) for a,x in zip('vt',vt)});return L
def ohr(v):
    """Ohr als weich gebogenes Blatt mit Innen- und Aussenseite: steigt auf, kippt im oberen Drittel nach vorn. Links (v<0) steht es hoeher"""
    kipp=0. if v<0 else 1.;P_=[A([v*.030,.030,-.026]),A([v*.042,.053,-.030]),A([v*.053,.072-.004*kipp,-.038]),A([v*(.062+.003*kipp),.0790-.008*kipp,-.055]),A([v*(.068+.005*kipp),.068-.014*kipp,-.076]),A([v*(.070+.006*kipp),.047-.016*kipp,-.090+.003*kipp])]
    P_=A(P_);s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P_,axis=0),axis=1))];s/=s[-1];from scipy.interpolate import CubicSpline;cs=CubicSpline(s,P_);u=A([0,.13,.26,.38,.48,.57,.66,.76,.87,.96,1.]);m=cs(u);d=cs(u,1);d/=np.linalg.norm(d,axis=1,keepdims=True)
    br=np.interp(u,[0,.15,.32,.5,.7,.88,.96,1],[.0235,.0290,.0315,.0300,.0245,.0140,.0070,.0012]);qx=A([v*.80,0,.62]);qx=np.tile(qx/np.linalg.norm(qx),(len(u),1));n=np.cross(d,qx);n/=np.linalg.norm(n,axis=1,keepdims=True);qx=np.cross(n,d)
    aus=np.sign(n[2]@A([v,.3,.6]));n*=aus;w=np.linspace(-1,1,9);V=[];W=[];ST=[]
    for seite in(1,-1):
        for i in range(len(u)):
            for x in w:
                V.append(m[i]+qx[i]*x*br[i]*(1-.10*(1-u[i]))+n[i]*(seite*.0026*(1-x**6)*(1-u[i]**8)-.0125*x*x*min(1,br[i]/.02)*(1-.75*u[i])));o2=weich(.30,.55,u[i]);kk=1-weich(.0,.16,u[i]);W.append((kk,(1-kk)*(1-o2),(1-kk)*o2));ST.append(d[i]+qx[i]*x*.25)
    nu,nw=len(u),len(w);T=[];q=nu*nw
    for s_ in(0,1):
        for i in range(nu-1):
            for j in range(nw-1):
                a=s_*q+i*nw+j;f=[(a,a+1,a+nw+1),(a,a+nw+1,a+nw)];T+=[x[::-1] for x in f] if (s_==0) else f
    V=A(V);T=A(T);n0=normal(V,T);
    if (n0[:q]*np.repeat(n,nw,0)).sum()<0:T=T[:,::-1]
    G=np.zeros((len(V),NB));se='l' if v<0 else 'r'
    for i,b in enumerate(('kopf','ohr_'+se,'ohrs_'+se)):G[:,B[b]]=A(W)[:,i]
    U=np.stack([np.tile(np.tile(w,nu),2)*.5+.5,np.tile(np.repeat(u,nw),2)],-1);innen=np.r_[np.zeros(q),np.ones(q)];V=kp(V);return V,T,U,G,A(ST)@Rx(KOPF_N).T,innen
def lider():
    """Ober- und Unterlid: Kugelschale mit mandelfoermiger Oeffnung. Das Oberlid haengt am Knochen lid und klappt beim Blinzeln zu"""
    L=[]
    for v,q in((-1,'l'),(1,'r')):
        m=H.AUGE[0 if v<0 else 1];f=Rx(KOPF_N)@Ry(-v*24)@Rx(4)@A([0,0,-1.]);r=np.cross(f,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,f);n=20;V=[];W=[];T=[];rand=[]
        for k,(rr,) in enumerate([(0.,),(.28,),(1.,)]):
            for i in range(n):
                a=2*np.pi*i/n;c,s=C(a),S(a);ea=.80;eb=.50 if s>0 else .44;ho=np.hypot(ea*c,eb*abs(s)**1.15);wi=ho*(1-rr)+1.42*rr;R=H.AUGE_R+(.0010 if k else .0004)+(.0005 if k==1 else 0);aa=np.arctan2(eb*np.sign(s)*abs(s)**1.15,ea*c) if rr<1 else a
                V.append(m+R*(f*C(wi)+(r*C(aa)+u*S(aa))*S(wi)));W.append(max(0.,s)**.7*(1-rr*.9) if s>0 else 0.);rand.append(1.-rr)
        for k in range(2):
            for i in range(n):a,b=k*n+i,k*n+(i+1)%n;T+=[(a,b,b+n),(a,b+n,a+n)]
        V=A(V);T=A(T);N_=normal(V,T)
        if (N_*(V-m)).sum()<0:T=T[:,::-1]
        G=np.zeros((len(V),NB));G[:,B['lid_'+q]]=W;G[:,B['kopf']]=1-A(W);L.append((V,T,G,A(rand)))
    return L
# ================================================================ Bild: jeder Bildpunkt kennt seinen Ort im Koerper
@nb.njit(cache=True)
def male_uv(U,P,N,K,W,HO):
    O=np.zeros((HO,W,3));M=np.zeros((HO,W,3));Z=np.zeros((HO,W));I=np.full((HO,W),-1)
    for i in range(len(U)):
        a,b,c=U[i,0]*np.array([W,HO]),U[i,1]*np.array([W,HO]),U[i,2]*np.array([W,HO]);d=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
        if abs(d)<1e-12:continue
        for y in range(max(int(min(a[1],b[1],c[1]))-2,0),min(int(max(a[1],b[1],c[1]))+3,HO)):
            for x in range(max(int(min(a[0],b[0],c[0]))-2,0),min(int(max(a[0],b[0],c[0]))+3,W)):
                X,Y=x+.5,y+.5;u=((b[0]-X)*(c[1]-Y)-(c[0]-X)*(b[1]-Y))/d;v=((c[0]-X)*(a[1]-Y)-(a[0]-X)*(c[1]-Y))/d;w=1-u-v;m=min(u,v,w)
                if m<0:                                             # Rand: bis 2 Punkte ueberstehen lassen
                    if I[y,x]>=0 or m<-.6:continue
                    s=max(u,0)+max(v,0)+max(w,0);u,v,w=max(u,0)/s,max(v,0)/s,max(w,0)/s;q=a*u+b*v+c*w
                    if (q[0]-X)**2+(q[1]-Y)**2>7:continue
                    if I[y,x]<-1 and False:continue
                else:I[y,x]=i
                O[y,x]=u*P[i,0]+v*P[i,1]+w*P[i,2];M[y,x]=u*N[i,0]+v*N[i,1]+w*N[i,2];Z[y,x]=u*K[i,0]+v*K[i,1]+w*K[i,2]+1.
    return O,M,Z,I
_R=gaussian_filter(rng.random((160,160,160)).astype('f4'),.75,mode='wrap');_R=(_R-_R.mean())/_R.std()
def rausch(p,zelle):return map_coordinates(_R,(p/zelle).T%160,order=1,mode='grid-wrap')
def wolke(p,g):return (rausch(p,g/2.2)+.5*rausch(p+7.7,g/4.4)+.25*rausch(p+3.1,g/8.8))/1.6
def strich(p,st,zelle,lang,n=9):
    """Rauschen entlang des Haarstrichs verwischt = einzelne Haare"""
    s=0.;k=0.;lang=np.broadcast_to(lang,len(p))[:,None]
    for x in np.linspace(-1,1,n):g=1-abs(x)*.6;s=s+g*rausch(p+st*(x*lang),zelle);k+=g*g
    return s/np.sqrt(k)/1.25
F_=lambda *a:A(a)/255.
DUNKEL,LOH,HELL,WEISS=F_(46,39,35),F_(136,98,64),F_(186,156,118),F_(232,226,215)
def farbe(p,n,art):
    """art: 0 Fell, 1 Ohr innen, 2 Lidrand 0..1, 3 Kiefer. -> Farbe (sRGB 0..1), Rauheit, Fell 0..1"""
    q=kopfmass(p);x=np.abs(p[:,0]);y,z=p[:,1],p[:,2];r1=wolke(p,.055)*.5;r2=wolke(p+1.3,.016)*.5;r=r1*.6+r2*.55;m=lambda a,b,t:a+(b-a)*np.clip(t,0,1)[:,None]
    c=np.tile(LOH,(len(p),1));c=c*(1+.10*r1+.06*r2)[:,None]
    kopf=weich(-.004,.010,(p-SCHN_P)@SCHN_N)                                                    # 1 = vor dem Halsschnitt
    c=m(c,HELL,weich(.0,-.55,n[:,1])*.75*(y>.2));hinten=weich(.44,.50,z)*(y<.44);c=m(c,HELL*1.03,hinten*.55)
    sattel=np.interp(z,[-.15,-.08,0,.1,.25,.36,.46,.60],[.470,.440,.375,.360,.372,.392,.412,.43])+.020*r;su=weich(-.018,.022,y-sattel)*(1-kopf);bein=weich(.055,.075,x)*weich(.30,.26,y);su*=1-bein;c=m(c,DUNKEL*(1+.12*r2)[:,None],su*.96)
    sch=np.interp(z,[.47,.52,.60],[0,1,1])*weich(.50,.46,y)*(x<.05);c=m(c,DUNKEL*1.12,sch*weich(-.2,.6,n[:,1]*.5+n[:,2]+.45)*.9);c=m(c,WEISS,weich(.232,.212,y+.010*r2)*(z>.52))
    latz=weich(.052,.036,x+.012*r-.03*weich(.30,.46,y)*(z<0))*weich(.10,-.02,z)*weich(.09,-.09,n[:,1]*.8+n[:,2]*.9+.10*r)*(1-kopf);latz=np.maximum(latz,weich(.050,.034,x+.010*r)*weich(.30,.22,y)*weich(.26,.15,z)*weich(.1,-.4,n[:,1])*.8);c=m(c,WEISS,latz)
    vb=(z<.10)*weich(.155,.125,y+.014*r+.03*(p[:,0]>0));hb=(z>.30)*weich(.085,.060,y+.012*r-.02*(p[:,0]>0));c=m(c,WEISS,np.maximum(vb,hb)*weich(.030,.045,x))
    # Kopf: dunkle Kappe, helle Blesse, lohfarbene Backen und Brauenpunkte
    qx,qy,qz=np.abs(q[:,0]),q[:,1],q[:,2];cap=weich(.004,.022,qy+.006*r+.22*(qz+.09)*(qz<-.09))*weich(-.150,-.118,qz);ck=m(np.tile(LOH,(len(p),1))*(1+.08*r2)[:,None],DUNKEL*(1+.10*r2)[:,None],cap*.95);ck=m(ck,DUNKEL,weich(.024,.014,np.hypot(qx-.031,(qy-.022)*1.2,)+ (np.abs(qz+.095)>.03)*.1)*.9)
    ck=m(ck,LOH*1.15,weich(.0085,.0055,np.hypot(np.hypot(qx-.0195,qy-.0430),(qz+.0960)*.7)+.0015*r2)*.95);bl=np.interp(qz,[-.21,-.17,-.13,-.10,-.07,-.03],[.030,.026,.0125,.0060,.0050,.0025])+.0018*r2;ck=m(ck,WEISS,weich(.0020,-.0020,qx-bl)*weich(-.004,.010,qy+.35*(qz<-.13)*.05+(qz<-.14)*.05)*weich(-.028,-.045,qz))
    ck=m(ck,HELL*1.05,weich(-.010,-.024,qy)*weich(-.060,-.10,qz)*.7);ck=m(ck,WEISS,weich(-.13,-.16,qz)*.9);ck=m(ck,HELL,weich(-.02,-.045,qy)*(qz>-.10)*.6);ck=m(ck,WEISS*.97,weich(.022,.012,qx+.004*r)*weich(-.030,-.042,qy)*.8)
    c=m(c,ck,kopf);fell=np.ones(len(p));rau=np.full(len(p),.86)
    # nackte Stellen: Nase, Lefzenrand, Rachen, Ballen, Krallen, Lidrand, Ohr innen
    na=weich(.0025,.0,np.linalg.norm((q-A([0,.0055,-.1965]))/A([1.02,.98,.95]),axis=1)-.0128-.0015*(qx<.004))*(qz<-.190)*(art!=3);
    lip=weich(.0030,.0008,np.abs(qy-H.mundhoehe(qz)))*(qz<-.088)*(qx>.004)*(art==0)*(1-na);lip=np.maximum(lip,(art==3)*weich(.0032,.0010,np.abs(qy-H.mundhoehe(qz)+.0012)));rachen=((H.mund(q)<.0016)&(qy>H.mundhoehe(qz)+.0022)&(art==0)|(art==3)&(qy<H.mundhoehe(qz)-.0022)&(n@Rx(KOPF_N)[:,1]>.15)&(qx<.0145))&(kopf>.5)
    c=m(c,F_(30,26,27),lip*.92);c=m(c,F_(24,22,24)*(1+.25*wolke(p,.0022))[:,None],na);c=np.where(rachen[:,None],m(np.tile(F_(118,52,54),(len(p),1)),F_(36,26,26),weich(-.122,-.106,qz))*(1+.05*r2)[:,None],c)
    ba=weich(.0068,.0030,y)*(n[:,1]<-.35)*(y<.02);kr=np.zeros(len(p))
    for t in TE:
        if t[1]=='k' and t[5]==0. and t[0].endswith(('zeh_l','zeh_r')):kr=np.maximum(kr,weich(.0009,.0001,H.d_teil(p,t)+np.maximum(0,(p[:,2]-t[2][0][2])*1.2+.001)))
    c=m(c,F_(42,37,37),ba);c=m(c,F_(48,42,40),kr);oi=(art==1)*1.;c=m(c,m(np.tile(F_(176,122,108),(len(p),1)),DUNKEL,.45+.4*r2),oi*.8);li=(art==2)*1.
    ohr_aus=(art==4)*1.;c=m(c,DUNKEL*(1.05+.12*r2)[:,None],ohr_aus)
    nackt=np.clip(na+lip+rachen+ba+kr,0,1);fell=fell*(1-nackt)*(1-oi*.6);rau=rau-(rau-.30)*na-(rau-.42)*lip-(rau-.35)*rachen-(rau-.55)*kr-(rau-.75)*ba;return np.clip(c,0,1),rau,fell
def rund_dreiecke(U,T,V,N):return U.astype(float),V[T],N[T]
def bemalen(teile,G,groesse,strichweite=1.):
    """teile: [(V,T,U,N,ST,art je Punkt)] mit fertigen Bildkoordinaten -> Farbe+Rauheit, Normalen"""
    RGB=np.zeros((groesse,groesse,4));NO=np.zeros((groesse,groesse,3));NO[...]=(.5,.5,1);voll=np.zeros((groesse,groesse),bool)
    for V,T,U,N,ST,ART,HA in teile:
        O,M,K,I=male_uv(U,V[T],N[T],np.repeat(ART[T].max(1)[:,None],3,1).astype(float),groesse,groesse);m=(K>0)&~voll;p=O[m];n=M[m]/np.maximum(np.linalg.norm(M[m],axis=1,keepdims=True),1e-9);art=np.round(K[m]-1).astype(int)
        d,i=cKDTree(V).query(p,k=4,workers=2);g=1/(d+1e-4);g/=g.sum(1,keepdims=True);st=(ST[i]*g[...,None]).sum(1);st-=n*(st*n).sum(1,keepdims=True);st/=np.maximum(np.linalg.norm(st,axis=1,keepdims=True),1e-9);hl=(HA[i]*g).sum(1);c,rau,fell=farbe(p,n,art)
        st=st+.30*np.stack([wolke(p,.02),wolke(p+2,.02),wolke(p+4,.02)],-1)*.5;h=strich(p,st,.00085*strichweite,np.clip(hl,.003,.014)*.75)*.62+strich(p+5.,st,.0022*strichweite,.012)*.48;h=h*fell
        c=c*(1+.17*h*(1+.0*fell))[:,None];hell=c.mean(1);c+= (np.clip(h-1.1,0,2)*.05*(1-hell))[:,None]*A([1.,.86,.68]);RGB[m]=np.c_[np.clip(c,0,1),rau]
        # Bumps: Steigung quer zum Strich im Bild (aus der Hoehe selbst, ueber Nachbarpunkte)
        Hh=np.zeros((groesse,groesse));Hh[m]=h+fell*0;gy,gx=np.gradient(Hh);ok=m&np.roll(m,1,0)&np.roll(m,-1,0)&np.roll(m,1,1)&np.roll(m,-1,1);nn=np.stack([-gx*.55,gy*.55,np.ones_like(gx)],-1);nn/=np.linalg.norm(nn,axis=2,keepdims=True);NO[ok]=nn[ok]*.5+.5;voll|=m
    # Rand nach aussen ziehen
    leer=~voll;d,i=__import__('scipy.ndimage',fromlist=['x']).distance_transform_edt(leer,return_indices=True);RGB[leer]=RGB[i[0][leer],i[1][leer]];return RGB,NO
# ================================================================ Fell: Kachel mit Haarhoehen, Straehnenkarten
def haarbild(n=512):
    """r = Hoehe der einzelnen Haare (Kachel), g = Ton je Haar; b = Straehnen auf 4 Karten nebeneinander (Deckung), a = Ton der Straehnen"""
    y,x=np.mgrid[0:n,0:n].astype(float);hh=np.zeros((n,n));to=np.full((n,n),.5);k=np.random.default_rng(3)
    for _ in range(5200):
        cx,cy=k.random(2)*n;r=k.uniform(3.4,6.2);h=k.beta(2.2,1.5);t=k.random();R_=int(r)+2;ix=(np.arange(int(cx)-R_,int(cx)+R_+1));iy=(np.arange(int(cy)-R_,int(cy)+R_+1));d=np.hypot(*(np.meshgrid(ix-cx,iy-cy)))/r;v=h*(1-d**1.6);IX,IY=np.meshgrid(ix%n,iy%n);b=v>hh[IY,IX];hh[IY[b],IX[b]]=v[b];to[IY[b],IX[b]]=t
    al=Image.new('L',(n*2,n*2),0);tn=Image.new('L',(n*2,n*2),128);da,dt=ImageDraw.Draw(al),ImageDraw.Draw(tn);w=n*2//4
    for f in range(4):
        for _ in range(46):
            x0=f*w+w*(.5+k.normal()*.20);x1=f*w+w*np.clip(.5+(x0/w-f-.5)*k.uniform(.5,1.35)+k.normal()*.07,.06,.94);bo=k.normal()*w*.10;l=k.uniform(.55,.98);to_=int(k.uniform(40,235));P_=[]
            for s in np.linspace(0,1,14):P_.append((np.clip(x0+(x1-x0)*s+bo*np.sin(s*3.1),f*w+4,(f+1)*w-5),s*l*n*2))
            for i in range(13):
                b=max(1,int(round((1-i/13)**.7*6.5)));da.line(P_[i:i+2],fill=255,width=b);dt.line(P_[i:i+2],fill=to_,width=b)
    al=np.asarray(al.resize((n,n),Image.LANCZOS)).astype(float)/255;tn=np.asarray(tn.resize((n,n),Image.LANCZOS)).astype(float)/255;return np.stack([np.clip(hh,0,1),to,al,tn],-1)
# ================================================================ Alles zusammen
def glatte_gewichte(V,T,G,n=6):
    E=np.unique(np.sort(np.r_[T[:,:2],T[:,1:],T[:,[2,0]]],1),axis=0);g=np.bincount(E.ravel(),minlength=len(V)).astype(float)
    for _ in range(n):N=np.zeros_like(G);np.add.at(N,E[:,0],G[E[:,1]]);np.add.at(N,E[:,1],G[E[:,0]]);G=G*.5+N/np.maximum(g,1)[:,None]*.5
    return G/G.sum(1,keepdims=True)
def ecken(V,T,U,N,G,F):
    """Punkte an Bildnaehten trennen"""
    k=np.c_[T.ravel(),np.round(U.reshape(-1,2)*16384)];_,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);i=T.ravel()[erst];return V[i],N[i],U.reshape(-1,2)[erst],G[i],F[i],inv.ravel().reshape(-1,3)
def platz(L,rand=.004):
    """Bildinseln mehrerer Teile in Felder (x,y,w,h) legen"""
    return [(V,T,np.stack([x+rand+np.clip(U[...,0],0,1)*(w-2*rand),y+rand+np.clip(U[...,1],0,1)*(h-2*rand)],-1)) for (V,T,U),(x,y,w,h) in L]
def main():
    (Vr,Tr),(Vk,Tk),(Vj,Tj),(Vg,Tg)=grundnetze();par=A([B['kopf']])
    # --- nah: Haut
    gz=np.clip(weich(.10,.06,Vr[:,1])*.8,0,1);r=bl_netz(Vr,Tr,2900,gz,True,seite=.66);q=kopfmass(Vk);gk=np.clip(weich(-.02,-.07,q[:,2])*.75,0,1);k=bl_netz(Vk,Tk,1700,gk,True,seite=.34/.58);j=bl_netz(Vj,Tj,300,None,True);sag('verringert',len(r[1]),len(k[1]),len(j[1]))
    (r,k,j)=platz([(r,(0,0,.66,1.)),(k,(.66,0,.34,.58)),(j,(.66,.58,.20,.18))]);T=[]
    def fertig(V,T_,U,art,G=None,ST=None,HA=None):
        g,st,h=H.gewichte(V,TE)
        if G is None:G=glatte_gewichte(V,T_,g)
        return [V,T_,U,normal(V,T_),ST if ST is not None else st,np.full(len(V),art) if np.isscalar(art) else art,HA if HA is not None else h,G]
    R=fertig(*r,0);K_=fertig(*k,0);kg=np.zeros((len(j[0]),NB));kg[:,B['kiefer']]=1;JW=fertig(*j,3,kg,np.tile(Rx(KOPF_N)@A([0,-.2,1.]),(len(j[0]),1)),np.full(len(j[0]),.003))
    # Halsnaht: beide Seiten dieselben Gewichte aus der Formel (kein Klaffen unter dem Halsband)
    for x in(R,K_):s=np.abs((x[0]-SCHN_P)@SCHN_N)<.02;x[7][s]=H.gewichte(x[0][s],TE)[0]
    L=[R,K_,JW];y=.58
    for v,ox in((-1,.862),(1,.93)):
        V,Tt,U,G,ST,inn=ohr(v);U3=U[Tt];U3=np.stack([ox+.004+U3[...,0]*.058,(.584+U3[...,1]*.10)+np.where(inn[Tt].max(1)>.5,.104,0.)[:,None]],-1);L.append([V,Tt,U3,normal(V,Tt),ST,np.where(inn>.5,1,4),np.full(len(V),.007),G])
    for i,(V,Tt,G,rd) in enumerate(lider()):
        U=np.zeros((len(Tt),3,2));f=Rx(KOPF_N);qq=(V-V.mean(0))@f;U=np.stack([.664+.044+i*.09+qq[:,0]*2.4,.82+qq[:,1]*2.4],-1)[Tt];L.append([V,Tt,U,normal(V,Tt),np.tile(f@A([0,.4,1.]),(len(V),1)),np.zeros(len(V),int),np.full(len(V),.0025),G])
    g=1024;RGB,NO=bemalen([x[:7] for x in L],None,g);sag('Haut gemalt')
    # Lidrand dunkel: direkt in die Punktfarbe
    FA=[np.tile(A([1.,1,1,0]),(len(x[0]),1)) for x in L]
    for i,(V,Tt,G,rd) in enumerate(lider()):FA[5+i]=np.c_[np.repeat((1-.86*weich(.45,.85,rd))[:,None],3,1),np.zeros(len(V))]
    def abdunkeln(x):                                                 # Schatten in Falten und unterm Bauch
        d=H.feld(x[0]+x[3]*.022,TE);return np.clip(.62+.38*d/.022,.62,1.)
    for i in(0,1):a=abdunkeln(L[i]);FA[i][:,:3]*=a[:,None]
    haut=[ecken(x[0],x[1],x[2],x[3],x[7],f) for x,f in zip(L,FA)]
    # --- Fellhuellen auf einem groeberen Netz mit eigenem Bild
    nh=8;q=kopfmass(Vg);v,t,_=bl_netz(Vg,Tg,1640,np.clip(weich(-.02,.02,(Vg-SCHN_P)@SCHN_N)*.55,0,1),False);n=normal(v,t);g_,st,h=H.gewichte(v,TE);c,rau,fe=farbe(v,n,np.zeros(len(v),int));h=h*np.where(fe>.75,1,0);q=kopfmass(v);h=np.where((q[:,2]<-.165)&(v[:,1]>.45)|(H.mund(q)<.003)&(v[:,1]>.45),0,h);h=h*(1-.35*np.exp(-(((v-SCHN_P)@SCHN_N/np.linalg.norm(SCHN_N))/.016)**2));ok=h[t].min(1)>.0018
    V,Tt,U=bl_netz(v,t[ok],10**9,None,True,.004,80);x=fertig(V,Tt,U,0);x[6]=h[cKDTree(v).query(V)[1]];HL=[x]
    RF,_=bemalen([x[:7] for x in HL],None,g,1.5);sag('Fell gemalt, Huellen',[len(x[1]) for x in HL])
    huell=[]
    for x in HL:
        V,Tt,U,N,ST,AR,HA,G=x;st=ST-N*(ST*N).sum(1,keepdims=True);st/=np.maximum(np.linalg.norm(st,axis=1,keepdims=True),1e-9);a=np.clip(.62+.38*H.feld(V+N*.022,TE)/.022,.62,1);rand=np.zeros(len(V));e,c=np.unique(np.sort(np.r_[Tt[:,:2],Tt[:,1:],Tt[:,[2,0]]],1),axis=0,return_counts=True);rand[np.unique(e[c==1])]=1
        for s in range(nh):
            t=(s+1)/nh;h=HA*(1-rand*.85);W=V+N*(h*(.10+.90*t)*.62)[:,None]+st*(h*t**1.5*.95)[:,None];W[:,1]=np.maximum(W[:,1],.002);nn=N+st*.25*t;nn/=np.linalg.norm(nn,axis=1,keepdims=True);huell.append(ecken(W,Tt,U,nn,G,np.c_[a,np.clip(HA/.03,0,1),np.full(len(V),t*.9),np.zeros(len(V))]))
    # --- Straehnen: wo das Fell lang ist
    KA=[];kk=np.random.default_rng(11);ziel=800
    V,Tt,U,N,ST,_,HA,G=HL[0]
    fl=np.linalg.norm(np.cross(V[Tt[:,1]]-V[Tt[:,0]],V[Tt[:,2]]-V[Tt[:,0]]),axis=1);hm=HA[Tt].mean(1);w=fl*np.clip((hm-.0055)/.008,0,3.)**1.1;w[V[Tt].mean(1)[:,1]<.05]=0;w/=w.sum();tr=kk.choice(len(Tt),ziel,p=w);b=kk.dirichlet((1,1,1),ziel);mi=lambda X:(X[Tt[tr]]*b[...,None]).sum(1) if X.ndim==2 else (X[Tt[tr]]*b).sum(1)
    P0,N0,S0,H0,G0=mi(V),mi(N),mi(ST),mi(HA),mi(G);U0=(U[tr]*b[...,None]).sum(1);N0/=np.linalg.norm(N0,axis=1,keepdims=True);S0-=N0*(S0*N0).sum(1,keepdims=True);S0/=np.linalg.norm(S0,axis=1,keepdims=True)
    pv,pn,pu,pg,pf,pt=[],[],[],[],[],[]
    for i in range(ziel):
        l=H0[i]*kk.uniform(1.05,1.45);bq=np.cross(N0[i],S0[i]);dr=kk.normal()*.35;q=bq*C(dr)+N0[i]*S(dr)*.5;s_=S0[i]+bq*kk.normal()*.22;s_/=np.linalg.norm(s_);br=np.clip(l*.42,.006,.0105);v0=kk.integers(4);heb=kk.uniform(.20,.38);a=.76 if N0[i][1]<-.3 else .92
        for s in range(3):
            t=s/2.;m=P0[i]-N0[i]*.0012+N0[i]*l*heb*(t-.42*t*t)+s_*l*(t*.55+.45*t*t)
            for v in(-1,1):pv.append(m+q*v*br*(1-.25*t));pn.append(N0[i]+q*v*.35+s_*.2*t);pu.append(U0[i]);pg.append(G0[i]);pf.append([a,(v0+.5+v*.46)/4.,1.,t])
        o=i*6
        for s in range(2):pt+=[(o+2*s,o+2*s+1,o+2*s+3),(o+2*s,o+2*s+3,o+2*s+2)]
    for v in(-1,1):                                                      # Ohren: kurze Haare am Rand und am Ansatz, damit sie nicht wie Blech aussehen
        Vo,To,Uo,Go,So,inn=ohr(v);No=normal(Vo,To);cand=np.nonzero((np.abs(Uo[:,0]-.5)>.36)|(Uo[:,1]<.30)&(inn>.5))[0]
        for i_ in kk.choice(cand,62):
            l=kk.uniform(.010,.017)*(1.35 if Uo[i_,1]<.3 else 1.);n0=No[i_];aussen=(So[i_]*1.);aussen-=n0*(aussen@n0);aussen/=np.linalg.norm(aussen);bq=np.cross(n0,aussen);uz=U[tr[0],0];o=len(pv);v0=kk.integers(4);ds=cKDTree(V).query(kp((v*.03,.030,-.05))[0])[1];ut=U.reshape(-1,2)[np.argmax(Tt.ravel()==ds)]
            for s in range(3):
                t=s/2.;m=Vo[i_]-aussen*.003+aussen*l*t+n0*l*.18*t
                for vv in(-1,1):pv.append(m+bq*vv*.0045*(1-.3*t));pn.append(n0);pu.append(ut);pg.append(Go[i_]);pf.append([1.,(v0+.5+vv*.46)/4.,1.,t])
            for s in range(2):pt+=[(o+2*s,o+2*s+1,o+2*s+3),(o+2*s,o+2*s+3,o+2*s+2)]
    pn=A(pn);pn/=np.linalg.norm(pn,axis=1,keepdims=True);karten=(A(pv),pn,A(pu),A(pg),A(pf),A(pt));sag('Huellen',sum(len(x[5]) for x in huell),'Straehnen',len(pt))
    kram=kleinteile();sag('Auge, Zaehne, Zunge, Halsband',len(kram[5]))
    def zusammen(L):
        n=0;O=[[] for _ in range(6)]
        for x in L:
            for i in range(5):O[i].append(x[i])
            O[5].append(x[5]+n);n+=len(x[0])
        return [np.concatenate(o) for o in O]
    # --- mittel und fern: ein geschlossenes Netz ohne Schnitt am Hals, so dick wie mit Fell, eigenes kleines Bild (hund_fern.png). Verkleinert wird mit den Bildkoordinaten, darum reisst keine Naht
    import passanten as PA
    q=kopfmass(Vg);v,t,u=bl_netz(Vg,Tg,2500,np.clip(weich(-.02,.02,(Vg-SCHN_P)@SCHN_N)*.55+weich(.16,.08,Vg[:,1])*.35,0,1),True,.006,seite=1/.84);(v,t,u),=platz([((v,t,u),(0,0,1.,.84))],.004)
    def dicker(v,t):g_,st,h=H.gewichte(v,TE);n=normal(v,t);return v+n*(h*.50)[:,None]*(kopfmass(v)[:,2]>-.165)[:,None],n,st,h,glatte_gewichte(v,t,g_,3)
    def hell(v,n):return np.clip(.62+.38*H.feld(v+n*.022,TE)/.022,.62,1.)
    v1,n1,st1,h1,g1=dicker(v,t);TL=[(v,t,u,n1,st1,np.zeros(len(v),int),h1)];OH=[]
    for o_,x0 in((3,.01),(4,.26)):
        x=L[o_];lo=x[2].reshape(-1,2).min(0);sp=np.ptp(x[2].reshape(-1,2),axis=0);ue=(x[2]-lo)/sp*A([.22,.14])+A([x0,.85]);TL.append((x[0],x[1],ue,x[3],x[4],x[5],x[6]));OH.append((x[0],x[1],ue,x[3],x[7]))
    FE,_=bemalen(TL,None,512,2.);sag('Fern gemalt')
    def weiss(n):return np.c_[np.ones((n,3)),np.zeros(n)]
    st=[zusammen(haut)]
    for ziel,oz in((None,150),(480,34)):
        if ziel is None:a,b_,c_,n_,g_=v1,t,u,n1,g1
        else:a0,b_,c_=mit_bild(v,t,u,ziel);a,n_,_1,_2,g_=dicker(a0,b_)
        f=np.c_[np.repeat(hell(a,n_)[:,None],3,1),np.zeros(len(a))];M=[ecken(a,b_,c_,n_,g_,f)]
        for x in OH:
            y=ecken(x[0],x[1],x[2],x[3],x[4],weiss(len(x[0])));vo,to,uo,go=PA.verkleinern(y[0],y[5],np.clip(y[2],0,1)[y[5]],y[3],oz);M.append(ecken(np.asarray(vo,float),to,uo,normal(np.asarray(vo,float),to),go,weiss(len(vo))))
        st.append(zusammen(M))
    speichern(st,zusammen(huell+[karten]),kram,RGB,NO,RF,FE)
def roehre(M,D,ho,ti,hoch,n_quer=6):
    """Band um eine geschlossene Mittellinie M: D aussen, hoch = Richtung quer"""
    n=len(M);V=[];pr=[(-1,-.6),(-.86,.8),(0,1),(.86,.8),(1,-.6),(0,-1)]
    for a,b in pr:V.append(M+hoch*ho*a+D*ti*b)
    V=np.concatenate(V);T=[]
    for i in range(len(pr)):
        for j in range(n):a,b,c,d=i*n+j,i*n+(j+1)%n,((i+1)%len(pr))*n+(j+1)%n,((i+1)%len(pr))*n+j;T+=[(a,b,c),(a,c,d)]
    return V,A(T)
def ausrichten(V,T,m):
    N_=normal(V,T);return (T[:,::-1] if (N_*(V-m)).sum()<0 else T)
def kleinteile():
    """Augen, Zaehne, Zunge, Halsband mit Ring und Marke. Farbe je Punkt, Bildkoordinate = (Rauheit, Metall)"""
    L=[]
    def dazu(V,T,bone,f,rau,met=0.,G=None,N_=None):
        n=len(V)
        if G is None:G=np.zeros((n,NB));G[:,B[bone]]=1
        f=A(f,float);f=np.tile(f,(n,1)) if f.ndim==1 else f;L.append((V,normal(V,T) if N_ is None else N_,np.tile(A([rau,met]),(n,1)),G,np.c_[f,np.zeros(n)],T))
    for v,m in zip((-1,1),H.AUGE):
        f=Rx(KOPF_N)@Ry(-v*22)@Rx(3)@A([0,0,-1.]);r=np.cross(f,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,f);n=18;ri=[0,.23,.26,.44,.67,.73,.90,1.5];fa=[F_(5,4,5),F_(5,4,5),F_(46,26,13),F_(96,56,27),F_(72,41,20),F_(20,13,11),F_(58,42,36),F_(24,20,19)];V=[m+f*(H.AUGE_R+.0006)];F=[fa[0]];T=[]
        for k,w in enumerate(ri[1:]):
            R_=H.AUGE_R+.0006*max(0,1-(w/.70)**2)
            for i in range(n):a=2*np.pi*i/n;V.append(m+R_*(f*C(w)+(r*C(a)+u*S(a))*S(w)));F.append(fa[k+1]*(1+.18*(k in(2,3))*np.cos(a*5+k)))
        for i in range(n):T.append((0,1+i,1+(i+1)%n))
        for k in range(len(ri)-2):
            for i in range(n):a,b=1+k*n+i,1+k*n+(i+1)%n;T+=[(a,a+n,b+n),(a,b+n,b)]
        V=A(V);T=ausrichten(V,A(T),m);dazu(V,T,'kopf',A(F),.04)
    def kegel(p,r,h,n=5):
        p,h=A(p,float),A(h,float);w=[A([C(a),0,S(a)])*r for a in np.linspace(0,2*np.pi,n,endpoint=False)];V=A([p+x for x in w]+[p+h*.6+x*.62 for x in w]+[p+h]);T=[]
        for i in range(n):j=(i+1)%n;T+=[(i,j,n+j),(i,n+j,n+i),(n+i,n+j,2*n)]
        return V,ausrichten(V,A(T),V.mean(0))
    for v in(-1,1):
        for (p,r,h),b in(((( v*.0112,-.0085,-.1690),.0024,(0,-.0125,-.0010)),'kopf'),((( v*.0082,-.0290,-.1660),.0021,(0,.0115,-.0008)),'kiefer')):V,T=kegel(p,r,h);dazu(kp(V),T,b,F_(222,212,190),.28)
        for i,x in enumerate((.0025,.0068)):
            V,T=kegel((v*x,-.0095,-.1785+i*.002),.0019,(0,-.0050,0),4);dazu(kp(V),T,'kopf',F_(224,214,194),.28);V,T=kegel((v*x*.9,-.0285,-.1715+i*.002),.0017,(0,.0040,0),4);dazu(kp(V),T,'kiefer',F_(224,214,194),.28)
        for z,h in((-.150,.006),(-.138,.008),(-.124,.009)):V,T=kegel((v*np.interp(z,[-.15,-.12],[.0118,.0145]),-.0085,z),.0028,(0,-h,0),4);dazu(kp(V),T,'kopf',F_(218,206,184),.3)
    # Zunge: liegt im Unterkiefer, vorn breiter; die Spitze haengt am Knochen zunge
    nx,nz=5,9;V=[];G=[];F=[]
    for i,t in enumerate(np.linspace(0,1,nz)):
        z=-.066-.092*t;b=np.interp(t,[0,.5,.85,.96,1],[.0095,.0110,.0088,.0050,.0012])
        for x in np.linspace(-1,1,nx):V.append((x*b,-.0262-.0015*(1-x*x)+.0030*t,z));w=weich(.25,.75,t);g=np.zeros(NB);g[B['zunge']]=w;g[B['kiefer']]=1-w;G.append(g);F.append(F_(196,92,96)*(1-.18*(abs(x)<.1)))
    n=len(V);V=np.r_[A(V),A(V)-[0,.0035,0]];T=[]
    for i in range(nz-1):
        for k in range(nx-1):a=i*nx+k;T+=[(a,a+1,a+nx+1),(a,a+nx+1,a+nx)];T+=[(n+a+nx+1,n+a+1,n+a),(n+a+nx,n+a+nx+1,n+a)]
        for a,b in((i*nx,(i+1)*nx),((i+1)*nx+nx-1,i*nx+nx-1)):T+=[(a,b,n+b),(a,n+b,n+a)]
    T=A(T);N_=normal(V,T);T=T[:,::-1] if N_[nx*4+2][1]<0 else T;dazu(kp(V),T,'kiefer',A(F+F),.32,0.,np.r_[A(G),A(G)])
    # Halsband: liegt auf dem Fell, folgt dem Hals
    ax=SCHN_N/np.linalg.norm(SCHN_N);e1=A([1.,0,0]);e2=np.cross(ax,e1);n=30;M=[]
    for i in range(n):
        a=2*np.pi*i/n;d=e1*C(a)+e2*S(a);t=np.linspace(.02,.13,240);w=H.feld(SCHN_P-ax*.004+d*t[:,None],TE);M.append(SCHN_P-ax*.004+d*(t[np.argmax(w>0)]+.0078))
    M=A(M);Z=M.mean(0);D=(M-Z);D/=np.linalg.norm(D,axis=1,keepdims=True);V,T=roehre(M,D,.0095,.0016,ax);g=H.gewichte(M,TE)[0];g=(g+np.roll(g,1,0)+np.roll(g,-1,0)+np.roll(g,2,0)+np.roll(g,-2,0))/5;gm=g.mean(0);g=g*.4+gm*.6;T=ausrichten(V,T,Z) if 0 else T;N_=normal(V,T);q=np.tile(D,(6,1));T=T[:,::-1] if (N_[2*n:3*n]*D).sum()<0 else T
    dazu(V,T,None,F_(150,28,26),.62,0.,np.tile(g,(6,1)));iu=np.argmin(M@(ax*.0+A([0,1.,.0])));u0=M[iu];dn=D[iu];w=np.linspace(0,2*np.pi,12,endpoint=False);RM=u0+dn*.009+np.stack([C(w)*.0095*A([1.,0,0])[i]+S(w)*.0095*dn[i] for i in range(3)],-1);DD=RM-RM.mean(0);DD/=np.linalg.norm(DD,axis=1,keepdims=True);V,T=roehre(RM,DD,.0012,.0012,np.cross(e1,dn));gr=np.tile(g[iu],(len(V),1));N_=normal(V,T);T=T[:,::-1] if (N_[24:36]*DD).sum()<0 else T;dazu(V,T,None,F_(196,198,202),.25,1.,gr)
    mm=u0+dn*.031;w=np.linspace(0,2*np.pi,14,endpoint=False);q3=np.cross(e1,dn);sc=np.stack([mm+(e1*C(a)+dn*S(a))*.0135 for a in w]);V=np.r_[[mm+q3*.0009],sc+q3*.0009,[mm-q3*.0009],sc-q3*.0009];T=[]
    for i in range(14):k=(i+1)%14;T+=[(0,1+i,1+k),(15,16+k,16+i),(1+i,16+i,16+k),(1+i,16+k,1+k)]
    T=ausrichten(V,A(T),mm);dazu(V,T,None,F_(212,176,92),.28,1.,np.tile(g[iu],(len(V),1)));global OESE;OESE=(u0+dn*.017).tolist()
    n=0;O=[[] for _ in range(6)]
    for x in L:
        for i in range(5):O[i].append(x[i])
        O[5].append(x[5]+n);n+=len(x[0])
    return [np.concatenate(o) for o in O]
def speichern(stufen,fell,kram,RGB,NO,RF,FE):
    os.makedirs(AUS,exist_ok=True);bi=bytearray();js=dict(knochen=NAMEN,eltern=ELT.tolist(),gelenk=np.round(J,5).tolist(),vl=H.VL,vw=H.VW,hl=H.HL,hw=H.HW,kopf_neigung=KOPF_N,oese=np.round(OESE,4).tolist(),nase=np.round(kp((0,.006,-.204))[0],4).tolist(),auge=np.round(A(H.AUGE),4).tolist(),netze={})
    def ab(a):o=len(bi);bi.extend(a.tobytes());bi.extend(b'\0'*(-len(bi)%4));return [o,len(a.tobytes())]
    for n,x in [('haut0',stufen[0]),('haut1',stufen[1]),('haut2',stufen[2]),('fell',fell),('kram',kram)]:
        V,N,U,G,F,T=x;o=np.argsort(-G,1)[:,:4];w=np.take_along_axis(G,o,1);w/=w.sum(1,keepdims=True)
        js['netze'][n]=dict(p=ab(V.astype('<f4')),n=ab(N.astype('<f4')),uv=ab(U.astype('<f4')),k=ab(o.astype('<i4')),g=ab(w.astype('<f4')),c=ab(np.clip(np.round(F*255),0,255).astype('u1')),i=ab(T[:,::-1].astype('<i4')));print(n,'Punkte',len(V),'Dreiecke',len(T))
    print('nah zusammen',sum(len(x[5]) for x in(stufen[0],fell,kram)))
    def neu(n,f):p=AUS+n;f(p+'.neu');os.replace(p+'.neu',p)
    im=lambda a:Image.fromarray(np.clip(np.round(a*255),0,255).astype('u1'))
    neu('hund.bin',lambda p:open(p,'wb').write(bi));neu('hund.json',lambda p:json.dump(js,open(p,'w'),separators=(',',':')))
    for n,a in(('hund_haut.png',RGB),('hund_haut_n.png',NO),('hund_fell.png',RF[...,:3]),('hund_haar.png',haarbild()),('hund_fern.png',FE)):neu(n,lambda p,a=a:im(a).save(p,format='PNG',optimize=True))
    sag('fertig',len(bi)//1024,'KB',[(n,os.path.getsize(AUS+n)//1024) for n in sorted(os.listdir(AUS))])
if __name__=='__main__':main()
