#!/usr/bin/env python3
"""BODEN-Bakery (Gelaende + Strassen). Aufruf: bake_ground.py <stufe> [...]   Stufen: ortho | tex | fields | net | mesh | all
Rohdaten: $ZT_RAW (Standard: Scratchpad). Zwischenstaende: $ZT_RAW/boden. Endgueltige Dateien schreibt game/dev/bake_ground.gd nach game/baked/."""
import os,sys,json,math,time
import numpy as np,cv2
from scipy import ndimage as nd
import ground_robust                                                   # vor allen ground_*: Verschneiden bricht auf keinem Prozessor ab
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S=os.environ.get('ZT_RAW') or os.path.expanduser('~/zt_roh')            # Rohdaten, wie in ci_backen.sh
B=S+'/boden';G=R+'/game';BK=G+'/baked'
W,H=3072,4096;X0,Y0=488400,5404700
for d in('ortho','mesh','tex'):os.makedirs(f'{B}/{d}',exist_ok=True)
os.makedirs(BK,exist_ok=True)
T0=time.time()
def log(*a):print(f'[{time.time()-T0:6.1f}s]',*a,flush=True)

# ---------------------------------------------------------------- Luftbild
_C=None
def corr_params():
    """Farbangleich Nord/Sued wie tools/ground.py"""
    global _C
    if _C:return _C
    f=B+'/corr.json'
    if os.path.exists(f):
        d=json.load(open(f));_C=(d['s'],np.array(d['gain']),np.array(d['off']));return _C
    big=np.zeros((H*2,W*2,3),np.uint8)
    for i in range(6):
        for j in range(8):
            r=(7-j)*1024;big[r:r+1024,i*1024:i*1024+1024]=cv2.resize(cv2.imread(f'{S}/dop/t_{i}_{j}.jpg'),(1024,1024),interpolation=cv2.INTER_AREA)
    seam=(Y0+H-5407000)*2
    df=np.abs(big[seam-300:seam+300].astype(int)-big[seam-301:seam+299].astype(int)).mean((1,2));s=seam-300+int(df.argmax())
    a=big[s-120:s].reshape(-1,3).astype(float);b=big[s:s+120].reshape(-1,3).astype(float)
    gain=np.clip(a.std(0)/b.std(0),.8,1.5);off=np.median(a,0)-np.median(b,0)*gain
    json.dump(dict(s=s,gain=list(gain),off=list(off)),open(f,'w'));log('Naht Zeile',s,'gain',gain,'off',off)
    _C=(s,gain,off);return _C
def corr(img,row0,scale):
    s,gain,off=corr_params()
    rows=row0+np.arange(img.shape[0])*scale;w=(rows>=s)[:,None,None]
    o=img.astype(np.float32);o=np.where(w,o*gain+off,o).astype(np.float32)
    o=255*np.clip(o/255,0,1)**1.12
    l=o.mean(2,keepdims=True);o=l+(o-l)*1.28
    return np.clip(o,0,255).astype(np.uint8)
def ortho_tile(col,row):
    """col 0..5 von West, row 0..7 von NORD; BGR 2048x2048, 0,25 m"""
    return corr(cv2.imread(f'{S}/dop/t_{col}_{7-row}.jpg'),row*1024,.5)
def st_ortho():
    for row in range(8):
        for col in range(6):
            cv2.imwrite(f'{B}/ortho/{row*6+col:02d}.png',ortho_tile(col,row),[cv2.IMWRITE_PNG_COMPRESSION,1])
        log('Luftbild Zeile',row)

# ---------------------------------------------------------------- Strassennetz
import pickle
def load_map():return json.load(open(G+'/data/map.json')),json.load(open(G+'/data/buildings_meta.json'))
def st_net():
    sys.path.insert(0,R+'/tools');import ground_net as gn
    m,b=load_map();c=dict(B=B);import ground_hof as gh;dg=haus_glatt(np.load(S+'/out/dgm.npy')-380.,np.load(S+'/out/bm.npy'));n=gn.build(m,b,S,c,lambda n_:gh.hoefe(n_,b,B,S,log,dg));n['BU']=c['BU'];pickle.dump(n,open(B+'/net.pkl','wb'));log('net',[(int(k),round(g.area)) for k,g,_ in n['reg']])
def st_netview():
    """Kontrollbild: netview x z r datei"""
# ---------------------------------------------------------------- Rasterfelder (1 m): Hoehen, Farbton, Steuerkarte, Normalen
GA,GB,GC,GH=0,1,2,3
GRP={1:GA,3:GA,6:GA,7:GA,8:GA,11:GA,12:GA,2:GH,15:GB,4:GC,5:GC,9:GC,10:GC,14:GA}
def net():return pickle.load(open(B+'/net.pkl','rb'))
def ring(co,sc):return np.ascontiguousarray(np.round((np.asarray(co)[:,:2]+[W/2,H/2])*sc*16-8).astype(np.int32).reshape(-1,1,2))
def geoms(g):return [p for q in getattr(g,'geoms',[g]) for p in getattr(q,'geoms',[q])]
def fill(im,g,v,sc=1.):
    for p in geoms(g):
        if p.geom_type=='Polygon' and not p.is_empty:cv2.fillPoly(im,[ring(p.exterior.coords,sc)]+[ring(i.coords,sc) for i in p.interiors],v,cv2.LINE_8,4)
    return im
def cov(g,ss=4):
    """Flaechenanteil je 1-m-Zelle"""
    return cv2.resize(fill(np.zeros((H*ss,W*ss),np.uint8),g,255,ss),(W,H),interpolation=cv2.INTER_AREA).astype(np.float32)/255
def llr(h,w,s):
    """lokale Ebenenanpassung (gewichtet, Gauss s): glaettet laengs und quer ohne Neigungen zu verfaelschen"""
    r=int(3.2*s)+1;u=np.arange(-r,r+1.);g=np.exp(-u*u/(2*s*s));g/=g.sum();F=lambda a,kx,ky:cv2.sepFilter2D(a,cv2.CV_64F,kx,ky,borderType=cv2.BORDER_REFLECT)
    w=w.astype(np.float64);b=cv2.GaussianBlur(h.astype(np.float64),(0,0),8);q=w*(h-b)
    k0,k1,k2=g,g*u,g*u*u
    m00,mx,my,mxx,mxy,myy=F(w,k0,k0),F(w,k1,k0),F(w,k0,k1),F(w,k2,k0),F(w,k1,k1),F(w,k0,k2);t0,tx,ty=F(q,k0,k0),F(q,k1,k0),F(q,k0,k1)
    e=1e-9+m00*.35;mxx+=e;myy+=e                                                                    # leicht regularisiert (Rand)
    d=m00*(mxx*myy-mxy*mxy)-mx*(mx*myy-mxy*my)+my*(mx*mxy-mxx*my)
    a=(t0*(mxx*myy-mxy*mxy)-mx*(tx*myy-mxy*ty)+my*(tx*mxy-mxx*ty))/np.where(np.abs(d)<1e-30,1,d)
    ok=m00>1e-7;return np.where(ok,a+b,h).astype(np.float32),ok
def geo_blend(Sb,mb,Sa,ma,n):
    """Sb innerhalb der Maske mb an Sa (Maske ma) anschliessen: Differenz laeuft ueber n Meter IM Band aus"""
    k=np.ones((3,3),np.float32);k[::2,::2]=.7
    vis=ma.copy();dl=np.where(ma,Sa-Sb,0).astype(np.float32);out=np.zeros_like(Sb);
    for i in range(n):
        v=vis.astype(np.float32);c=cv2.filter2D(v,-1,k,borderType=0);nw=(~vis)&mb&(c>0)
        if not nw.any():break
        s=cv2.filter2D(dl*v,-1,k,borderType=0);dl[nw]=s[nw]/c[nw];t=1-(i+.5)/n;out[nw]=dl[nw]*(t*t*(3-2*t));vis|=nw
    return Sb+out
def ss(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def low_factor(x,z,low,r=1.35):
    """1 = voller Bordstein, 0 = abgesenkt"""
    from scipy.spatial import cKDTree
    f=np.ones(len(x));T=cKDTree(np.c_[x,z])
    for q in low:
        i=T.query_ball_point(q[:2],q[2]+r)
        if i:i=np.array(i);d=np.hypot(x[i]-q[0],z[i]-q[1]);f[i]=np.minimum(f[i],ss(q[2],q[2]+r,d))
    return f
CURB=.115;CURB_LOW=.022
def underpass(dg,n):
    """L1134 unter der A8 freiraeumen; liefert bereinigtes DGM + Maske"""
    c=n['cor'];p,s=c['line'],c['s'];s0,s1=c['s0'],c['s1'];u=np.arange(s0-40,s1+40,1.);q=np.c_[np.interp(u,s,p[:,0]),np.interp(u,s,p[:,1])]
    d=np.gradient(q,axis=0);d/=np.hypot(*d.T)[:,None];nn=np.c_[d[:,1],-d[:,0]];v=[]
    for o in np.linspace(-c['hw']+1,c['hw']-1,9):
        a=q+nn*o;v.append(nd.map_coordinates(dg,[a[:,1]+H/2-.5,a[:,0]+W/2-.5],order=1))
    v=np.percentile(v,20,axis=0);out=(u<s0-11)|(u>s1+11);fit=np.polyfit(u[out],v[out],2);base=np.interp(u,u[out],nd.gaussian_filter1d(v[out],3));good=out|(v<base+.35)
    pr=nd.gaussian_filter1d(np.interp(u,u[good],v[good]),4);log('Unterfuehrung Profil',pr[::12].round(2))
    m=fill(np.zeros((H,W),np.uint8),c['COR'].buffer(.6),1)>0;zz,xx=np.nonzero(m);X=np.c_[xx+.5-W/2,zz+.5-H/2]
    from scipy.spatial import cKDTree
    i=cKDTree(q).query(X)[1];sm=u[i];w=ss(s0-9,s0-6,sm)*(1-ss(s1+6,s1+9,sm));o=dg.copy();o[zz,xx]=dg[zz,xx]*(1-w)+pr[i]*w
    return o,m
def haus_glatt(dg,bm):
    """Das Laser-Gelaende ist an Hauswaenden aus dem Hausinneren hochgezogen: der Vorplatz waere ein Schutthaufen vor der Wand. Bis 2,5 m vor der Wand
    gilt deshalb die Ebene, die weiter draussen liegt. Nur nach unten, und nie unter den Hausfuss."""
    d,(iz,ix)=nd.distance_transform_edt(bm==0,return_indices=True);a,ok=llr(dg,((d>2.2)&(d<9)).astype(np.float32),2.4)
    f=np.full((H,W),-1e3,np.float32)
    for b in load_map()[1]:
        if len(b['p'])>2:cv2.fillPoly(f,[ring(b['p'],1.)],float(b['y'])-.03,cv2.LINE_8,4)
    fu=f[iz,ix];fu=np.maximum(fu,cv2.dilate(f,np.ones((5,5),np.uint8)));fu=np.where(fu<-900,1e3,fu)                # unbekannter Fuss: nichts aendern
    w=(1-ss(2.2,3.6,d))*ok;n=np.minimum(dg,np.maximum(dg+(np.minimum(a,dg)-dg)*w,np.minimum(fu,dg)));g=(d>0)&(d<3.6);log('Buckel an Hauswaenden: %d m2 mehr als 0,3 m tiefer, Mittel %.2f m'%((((dg-n)>.3)&g).sum(),(dg-n)[g].mean()));return n
def eben(dg):
    """daten/boden.json 'eben': Flaechen, die seit dem Laserflug umgebaut sind. Ausgleichsebene durch die Hoehen darin, am Rand 3 m weich angeschlossen"""
    dg=dg.copy()
    for q in json.load(open(os.path.join(os.path.dirname(G),"daten","boden.json")))['eben']['flaechen']:
        m=np.zeros((H,W),np.uint8);cv2.fillPoly(m,[ring(q,1.)],1,cv2.LINE_8,4);d=cv2.distanceTransform(m,cv2.DIST_L2,5);z,x=np.nonzero(m);v=dg[z,x];A=np.c_[x-x.mean(),z-z.mean(),np.ones(len(x))];f=A@np.linalg.lstsq(A,v,rcond=None)[0];t=ss(0,3,d[z,x]);dg[z,x]=v+(f-v)*t;log('Eben',len(x),'m2, hoechstens geaendert %.2f m'%np.abs((f-v)*t).max())
    return dg
def st_fields():
    n=net();bm=np.load(S+'/out/bm.npy');dg0=eben(haus_glatt(np.load(S+'/out/dgm.npy')-380.,bm));dg,cm=underpass(dg0,n)
    H0=cv2.GaussianBlur(dg,(0,0),.6)
    cov_={};Z=np.zeros((H,W),np.float32);gm=[np.zeros((H,W),np.float32) for _ in range(4)]
    for k,g,_ in n['reg']:
        c=cov(g);cov_[k]=np.maximum(cov_.get(k,0),c);gm[GRP[k]]=np.maximum(gm[GRP[k]],c*(.35 if k in(6,11,12) else 1))
    log('Deckung');SG=[];ok=[]
    corb=cv2.dilate(fill(np.zeros((H,W),np.uint8),n['cor']['CORD'],1),np.ones((9,9),np.uint8))>0
    wh=gm[GH]*(gm[GH]>.95);h_=dg0.copy();wh[corb]=0
    for g,s_,w_,h in((GA,2.6,gm[GA]*(gm[GA]>.3),dg),(GB,1.8,gm[GB],dg),(GC,1.9,gm[GC],dg),(GH,6.,wh,h_)):
        a,b=llr(h,w_,s_);SG.append(a);ok.append(b);log('Gruppe',g)
    ma,mb,mc,mh=[x>.02 for x in gm]
    # A8 ueber der Unterfuehrung: Das DGM ist dort bis ~14 m weit abgesenkt -> Flaeche 2. Ordnung aus den ungestoerten Abschnitten beiderseits
    C_=n['cor'];r0,r1,c0,c1=[int(v) for v in(-1708+H/2-130,-1708+H/2+130,470+W/2-130,470+W/2+130)];zz,xx=np.mgrid[r0:r1,c0:c1];import shapely
    P_=np.c_[xx.ravel()+.5-W/2,zz.ravel()+.5-H/2];dc=shapely.distance(C_['CORD'],shapely.points(P_)).reshape(zz.shape);ax=[c for c in n['ch'] if c['k']=='motorway'];q_=np.vstack([c['p'] for c in ax]);q_=q_[np.hypot(q_[:,0]-470,q_[:,1]+1708)<90];e_=np.linalg.svd(q_-q_.mean(0),full_matrices=False)[2][0];u=((P_-[470,-1708])@e_).reshape(zz.shape)/50;v=((P_-[470,-1708])@np.array([-e_[1],e_[0]])).reshape(zz.shape)/20
    M_=np.stack([np.ones_like(u),u,u*u,v,u*v,v*v],2);use=(gm[GH][r0:r1,c0:c1]>.95)&(dc>17)&(dc<85)&(np.abs(v)<1.1);k_,*_=np.linalg.lstsq(M_[use],dg0[r0:r1,c0:c1][use],rcond=None);fit=M_@k_;w_=1-ss(17,30,dc);sh=SG[GH][r0:r1,c0:c1];SG[GH][r0:r1,c0:c1]=np.where(np.abs(v)<1.25,fit*w_+sh*(1-w_),sh).astype(np.float32);log('A8-Deck Hoehe',round(float(k_[0]),2),'Restfehler',round(float(np.abs(fit-dg0[r0:r1,c0:c1])[use].mean()),3))
    # Gehwegerhoehung im Raster
    wk=cov_[6]>.5;zz,xx=np.nonzero(wk);lf=low_factor(xx+.5-W/2,zz+.5-H/2,n['low']);cu=np.zeros((H,W),np.float32);cu[zz,xx]=CURB_LOW+(CURB-CURB_LOW)*lf
    for k in(11,12):cu[cov_[k]>.5]=.1
    SAu=SG[GA]+cu                                                                            # Einfahrten/Fusswege treffen auf den (abgesenkten) Gehweg
    # Anschluesse: Autobahnrampe an Strasse, Hof an Strasse, Wege an alles
    mu=ma&~corb;SG[GH]=np.where(mu,SG[GA],geo_blend(SG[GH],mh&~ma,SG[GA],mu,26));SG[GB]=np.where(ma,SG[GA],geo_blend(SG[GB],mb&~ma,SAu,ma,7))
    Sab=np.where(ma,SAu,np.where(mh,SG[GH],SG[GB]));SG[GC]=np.where(ma|mb|(mh&~corb),Sab,geo_blend(SG[GC],mc&~(ma|mb|mh),Sab,(ma|mb|mh)&~(mh&corb),8))
    pv=np.maximum.reduce(gm)>.12;Sp=np.where(ma,SG[GA],np.where(mh,SG[GH],np.where(mb,SG[GB],SG[GC])))+cu
    dist,(iz,ix)=nd.distance_transform_edt(~pv,return_indices=True);dl=(Sp-H0)[iz,ix];dl=cv2.GaussianBlur(dl,(0,0),1.)
    T=H0+dl*(1-ss(.6,4.,dist)).astype(np.float32);
    # Mittelinseln der Kreisel leicht woelben
    for c,ra in n['disc']:
        if ra>5.5:
            zz,xx=np.mgrid[0:H,0:W][:, int(c[1]+H/2)-20:int(c[1]+H/2)+20, int(c[0]+W/2)-20:int(c[0]+W/2)+20];d=np.hypot(xx+.5-W/2-c[0],zz+.5-H/2-c[1]);T[zz,xx]+=(.55*(1-ss(0,ra-1.9,d))).astype(np.float32)
    # ---- Baeche
    st=[]
    for p,tun,kind in n['osm']['stream']:
        if tun:continue
        p=np.array(p,float);L=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))];u=np.arange(0,L[-1],2.);u=np.r_[u,L[-1]];q=np.c_[np.interp(u,L,p[:,0]),np.interp(u,L,p[:,1])]
        q=nd.gaussian_filter1d(q,1.2,axis=0,mode='nearest');kp=(np.abs(q[:,0])<W/2-1)&(np.abs(q[:,1])<H/2-1)
        if kp.sum()<4:continue
        q=q[kp];d=np.gradient(q,axis=0);d/=np.maximum(np.hypot(*d.T),1e-6)[:,None];nn=np.c_[d[:,1],-d[:,0]]
        # Bachbett im DGM suchen (OSM-Linie liegt oft 1-2 m daneben)
        of=np.linspace(-3,3,13);V=np.array([nd.map_coordinates(H0,[(q+nn*o)[:,1]+H/2-.5,(q+nn*o)[:,0]+W/2-.5],order=1,mode='nearest') for o in of])
        V2=nd.gaussian_filter1d(V,3,axis=1,mode='nearest')+np.abs(of)[:,None]*.03;b=nd.gaussian_filter1d(of[V2.argmin(0)],4,mode='nearest');q=q+nn*b[:,None]
        lv=nd.gaussian_filter1d(V.min(0),3,mode='nearest');
        if lv[:5].mean()<lv[-5:].mean():lv=np.minimum.accumulate(lv[::-1])[::-1]
        else:lv=np.minimum.accumulate(lv)
        st.append((q,lv-.12))
    if st:
        from scipy.spatial import cKDTree
        Q=np.vstack([q for q,_ in st]);LV=np.concatenate([l for _,l in st]);D=[];
        f=lambda a:np.vstack([np.c_[np.interp(np.arange(0,len(x)-1+.01,.2),np.arange(len(x)),x[:,0]),np.interp(np.arange(0,len(x)-1+.01,.2),np.arange(len(x)),x[:,1]),np.interp(np.arange(0,len(x)-1+.01,.2),np.arange(len(x)),y)] for x,y in a])
        QF=f(st);t=cKDTree(QF[:,:2]);near=np.zeros((H,W),np.uint8);
        for q,_ in st:cv2.polylines(near,[ring(q,1)],False,1,13,4,4)
        zz,xx=np.nonzero(near);d,i=t.query(np.c_[xx+.5-W/2,zz+.5-H/2]);bed=QF[i,2]-.28+np.maximum(0,d-.55)*.75;T[zz,xx]=np.minimum(T[zz,xx],bed)
    log('Baeche',len(st))
    # ---- Becken
    m,_=load_map();wat=[]
    for k,p in m['areas']:
        if k!='W':continue
        import shapely
        g=shapely.Polygon(p).buffer(0);c=fill(np.zeros((H,W),np.uint8),g,1)>0
        if c.sum()<6:continue
        lv=float(np.percentile(dg0[c],25));dd=nd.distance_transform_edt(c);T[c]=np.minimum(T[c],lv-.15-np.minimum(dd[c]*.45,1.6));wat.append((g,lv-.02));log('Becken',p[0],round(lv,2),int(c.sum()))
    os.makedirs(B+'/f',exist_ok=True)
    for k,a in dict(H0=H0,T=T,SA=SG[0],SB=SG[1],SC=SG[2],SH=SG[3],dist=dist).items():np.save(f'{B}/f/{k}.npy',a.astype(np.float32));pickle.dump(dict(streams=st,water=wat),open(B+'/water.pkl','wb'))
    np.savez(B+'/fields.npz',T=T.astype(np.float32))                                          # lesen bake_nature.py, bake_props.py und bake_life.py
    log('Hoehenfelder')
def garten(c,n):
    """Wohngrundstuecke: Was befestigt ist, steht als Flaeche im Netz (ground_hof.py). Alles andere ist Garten, also Rasen statt grauer Flaeche"""
    if n.get('hofg') is None or n['hofg'].is_empty:return c
    w=cov(n['hofg'],3)*.97;c=c.copy();pv=c[...,2].copy();c[...,0]+=pv*w;c[...,2]=pv*(1-w);log('Garten statt Hofgrau: %d m2'%(pv*w).sum());return c
def streifen(c,seal,bm,T):
    """Im Luftbild blasse Streifen zwischen Gehweg und Garten sind kein Pflaster (Bildunschaerfe, trockener Rasen), steile Boeschungen auch nicht:
    schmaler als 5 m und ohne Haus daneben -> Rasen. Ohne das wachsen die Halme aus Pflastersteinen. c = [Gras, Erde, befestigt, Wald]"""
    el=lambda d:cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(d,d));hart=seal>.5;haus=cv2.dilate((bm>0).astype(np.uint8),el(3));pv=c[...,2]
    M=(((pv>.35)|(haus>0))&~hart).astype(np.uint8);O=cv2.dilate(cv2.morphologyEx(M,cv2.MORPH_OPEN,el(7)),el(3));weg=(M>0)&(O==0)&(haus==0)
    gz,gx=np.gradient(cv2.GaussianBlur(T.astype(np.float32),(0,0),1.2));weg|=(np.hypot(gx,gz)>.31)&(cv2.dilate(haus,el(5))==0)&~hart&(pv>.1)
    weg&=cv2.GaussianBlur((hart|(haus>0)|(pv>.5)).astype(np.float32),(0,0),12)<.84      # im dicht gepflasterten Ortskern bleibt es Pflaster
    weg|=(np.hypot(gx,gz)>.42)&(cv2.dilate(haus,el(3))==0)&~hart&(pv>.1)                     # so steil pflastert niemand, auch nicht im Ortskern
    # weitab von Haus und Strasse (Gaerten, Feldwege) ist eine graue Flaeche im Luftbild trockene Erde oder Schotter, kein Hof
    _,lb,st,_=cv2.connectedComponentsWithStats(haus);gross=(st[:,4]>70)&(np.arange(len(st))>0);wohn=gross[lb]                 # Gartenhuetten zaehlen nicht
    fern=(cv2.distanceTransform((~wohn).astype(np.uint8),cv2.DIST_L2,5)>15)&(cv2.distanceTransform((~hart).astype(np.uint8),cv2.DIST_L2,5)>7)&(pv>.1);weg|=fern
    w=np.clip(cv2.GaussianBlur(cv2.dilate(weg.astype(np.uint8),el(3)).astype(np.float32),(0,0),.7)*1.25,0,1)*(1-np.clip(seal,0,1)*.5);log('Streifen zu Rasen: %d m2'%weg.sum())
    c=c.copy();c[...,0]+=pv*w;c[...,2]=pv*(1-w)
    # Strassenrand ausserhalb der Felder: Im Luftbild faerbt der graue Asphalt bis 1 m weit ab, dort stand 'Erde' und sah aus wie Schotter. In echt waechst Gras bis an die Kante
    ac=np.zeros((H,W),np.uint8)
    for k,p in load_map()[0]['areas']:
        if k=='A':cv2.fillPoly(ac,[ring(p,1)],1,cv2.LINE_8,4)
    nah=cv2.distanceTransform((~hart).astype(np.uint8),cv2.DIST_L2,5);w=np.clip((9-nah)/3,0,1)*np.where(ac>0,np.clip((2.2-nah)/.8,0,1),1);so=c[...,1].copy();c[...,0]+=so*w;c[...,1]=so*(1-w);log('Erde am Strassenrand zu Rasen: %d m2'%(so*w)[~hart].sum())
    return c
def rand_sauber(c,seal):
    """Unter Fahrbahn, Gehweg und Hof steht in der Karte dieselbe Bodenart wie gleich daneben. Vorher stand dort 'befestigt', und beim weichen Ablesen lief ein blaugrauer Saum bis 1 m weit in den Rasen"""
    hart=seal>.12;d,(iz,ix)=nd.distance_transform_edt(hart,return_indices=True);m=hart&(d<5);c=c.copy();c[m]=c[iz[m],ix[m]];log('Saum am Belag bereinigt m2',int(m.sum()));return c
def st_ctrl():
    """nur die Steuerkarte nachbessern (streifen); danach dev/bake_ground.gd --stage=maps"""
    n=net();seal=np.zeros((H,W),np.float32)
    for k,g,_ in n['reg']:
        if k in(1,2,3,6,7,8,9,12,15):seal=np.maximum(seal,cov(g,3))
    q=cv2.imread(B+'/tex/ctrl.png',-1).astype(np.float32)/255;c=rand_sauber(streifen(garten(q[...,[2,1,0,3]],n),seal,np.load(S+'/out/bm.npy'),np.load(B+'/f/T.npy')),seal)
    cv2.imwrite(B+'/tex/ctrl.png',np.clip(c[...,[2,1,0,3]]*255,0,255).astype(np.uint8))
def st_maps(n=None,cov_=None,bm=None,T=None):
    """Farbton (entschattet), Steuerkarte, Makronormalen"""
    if n is None:
        n=net();cov_={}
        for k,g,_ in n['reg']:cov_[k]=np.maximum(cov_.get(k,0),cov(g,3))
        bm=np.load(S+'/out/bm.npy');T=np.load(B+'/f/T.npy')
    im=np.zeros((H,W,3),np.uint8)
    for r in range(8):
        for c in range(6):im[r*512:r*512+512,c*512:c*512+512]=cv2.resize(cv2.imread(f'{B}/ortho/{r*6+c:02d}.png'),(512,512),interpolation=cv2.INTER_AREA)
    chm=np.load(S+'/out/chm.npy');f=im.astype(np.float32)/255;lin=f**2.2;Bl,Gr,Re=lin[...,0],lin[...,1],lin[...,2];lum=.2*Re+.7*Gr+.1*Bl
    exg=(2*f[...,1]-f[...,0]-f[...,2])/(f.sum(2)+.02);sm=cv2.GaussianBlur(chm,(0,0),.9)
    seal=sum(cov_.get(k,0) for k in(1,2,3,6,7,8,9,12,15));trk=sum(cov_.get(k,0) for k in(4,5,10));hw=cov_[2]
    forest=cv2.GaussianBlur((sm>4.5).astype(np.float32),(0,0),3.);tree=cv2.dilate((chm>1.1).astype(np.uint8),np.ones((3,3),np.uint8))>0;bd=cv2.dilate(bm,np.ones((5,5),np.uint8))>0
    # Schatten: deutlich dunkler als die Umgebung gleicher Art und blaeulich
    loc=cv2.GaussianBlur(lum,(0,0),14);blue=f[...,0]-f[...,2]
    sh=(lum<.62*loc)|((blue>.035)&(lum<.9*loc))|(lum<.03)
    sh=cv2.dilate(sh.astype(np.uint8),np.ones((3,3),np.uint8))>0
    def flood(q,k,sig):
        """q = Farbe*Maske, k = Maske; Luecken mehrstufig fuellen"""
        h,w0=k.shape;out=np.zeros_like(q);wt=np.zeros((h,w0),np.float32)
        for s_ in sig:
            w=cv2.GaussianBlur(k,(0,0),s_);v=cv2.GaussianBlur(q,(0,0),s_)/np.maximum(w,1e-5)[...,None];a=(1-wt)*np.clip((w-.1)*5,0,1);out+=v*a[...,None];wt+=a
        k=cv2.resize(k,(w0//4,h//4),interpolation=cv2.INTER_AREA);q=cv2.resize(q,(w0//4,h//4),interpolation=cv2.INTER_AREA)
        for s_ in(5,14,60):
            w=cv2.GaussianBlur(k,(0,0),s_);v=cv2.resize(cv2.GaussianBlur(q,(0,0),s_)/np.maximum(w,1e-6)[...,None],(w0,h));w=cv2.resize(w,(w0,h));a=(1-wt)*np.clip(w*(8 if s_<60 else 1e5),0,1);out+=v*a[...,None];wt+=a
        return out/np.maximum(wt,1e-4)[...,None]
    # ---- Steuerkarte: R Gras, G Erde/Acker, B befestigt, A Wald (Schatten stoeren den Gruenindex kaum)
    mx=f.max(2);sa=(mx-f.min(2))/(mx+.01);town=cv2.GaussianBlur(cv2.dilate(bm[::4,::4],cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(11,11))).astype(np.float32).repeat(4,0).repeat(4,1),(0,0),5)
    inv=cv2.dilate(bm,np.ones((3,3),np.uint8))>0;v_=(~inv).astype(np.float32);e2=cv2.GaussianBlur(exg*v_,(0,0),.8)/np.maximum(cv2.GaussianBlur(v_,(0,0),.8),.05)
    grass=ss(.035,.085,e2);grass=np.maximum(grass,(tree&(chm>1.9)).astype(np.float32));warm=ss(.12,.22,(f[...,2]-f[...,0])/(mx+.01))
    pv=(1-grass)*np.clip(1-warm*1.3,0,1)*ss(.15,.5,town);pv=np.where(sh&(town>.4),(1-grass)*.95,pv);
    pv=pv*(1-ss(.35,.55,sa));grass=cv2.medianBlur((grass*255).astype(np.uint8),3)/255.;pv=cv2.medianBlur((np.clip(pv,0,1)*255).astype(np.uint8),5)/255.
    soil=np.clip(1-grass-pv,0,1);t3=town>.55;grass=np.where(t3,grass+soil*.5,grass);pv=np.where(t3,pv+soil*.5,pv);soil=np.where(t3,0,soil);fo=ss(.35,.7,forest)*(1-seal*0)
    c=np.stack([grass*(1-fo),soil*(1-fo),pv*(1-fo),fo],2).astype(np.float32);c/=c.sum(2,keepdims=True)+1e-5
    if os.path.exists(B+'/water.pkl'):                                                              # Bachbett: Schlamm/Kies statt Rasen
        bb=np.zeros((H,W),np.uint8)
        for q,_ in pickle.load(open(B+'/water.pkl','rb'))['streams']:cv2.polylines(bb,[ring(q,1)],False,255,2,cv2.LINE_AA,4)
        bb=(bb/255.*(seal<.3))[...,None].astype(np.float32);c=c*(1-bb)+bb*np.array([0,1,0,0],np.float32)
    c=np.stack([cv2.GaussianBlur(c[...,i],(0,0),.75) for i in range(4)],2)
    c=rand_sauber(streifen(garten(c,n),seal,bm,T),seal)
    cv2.imwrite(B+'/tex/ctrl.png',np.clip(c[...,[2,1,0,3]]*255,0,255).astype(np.uint8));cv2.imwrite(B+'/tex/ctrl_prev.png',np.clip(c[...,[2,1,0]]*255,0,255).astype(np.uint8)[::2,::2]);log('Steuerkarte')
    # ---- Farbton je Bodenart (2-m-Raster) aus sauberen Pixeln (ohne Schatten/Autos/Daecher/Kronen) fluten und nach Steuerkarte mischen
    grey=np.abs(f[...,1]-f[...,2])<.06;free=~(tree|bd|sh)&(seal<.05);okr=(seal>.9)&~tree&~sh&~bd&grey
    masks=[free&(grass>.8)&(trk<.2),free&(soil>.8)&(trk<.2),free&(pv>.8)&(sa<.3),okr]
    del f,im,exg,sm,forest,tree,bd,loc,blue,sh,mx,sa,town,inv,v_,e2,warm,pv,soil,grass,fo,grey,free,okr,lum,Bl,Gr,Re,hw
    h2=(W//2,H//2);dn=lambda a:cv2.resize(a.astype(np.float32),h2,interpolation=cv2.INTER_AREA);num=[];
    LIN=lin;lin=None;ti=np.zeros((H//2,W//2,3),np.float32);c2=dn(c);del c;l=lambda x:(x@np.array([.1,.7,.2],np.float32))[...,None]
    def fl(m,sig):
        k=dn(m);q=dn(LIN*m[...,None]);return flood(q,k,sig)
    a=cv2.GaussianBlur(np.clip(dn(seal)*1.4,0,1),(0,0),.5)[...,None]
    for i in range(3):
        v=fl(masks[i],(.6,1.3,3,7.5));v=l(v)+(v-l(v))*1.25 if i==0 else v;ti+=v*c2[...,i:i+1]                # dunstiges Luftbild: Gruen etwas kraeftiger
    ti+=np.array([.028,.052,.072],np.float32)*c2[...,3:4];ti=ti*(1-a)+fl(masks[3],(1.3,2.5,6,15))*a
    cv2.imwrite(B+'/tex/tint.png',np.clip(255*np.clip(ti,0,1)**(1/2.2),0,255).astype(np.uint8));log('Farbton')
    # Makronormalen aus dem endgueltigen Gelaende
    gz,gx=np.gradient(cv2.GaussianBlur(T,(0,0),.7));nrm=np.stack([-gx,np.ones_like(gx),-gz],2);nrm/=np.linalg.norm(nrm,axis=2,keepdims=True)
    cv2.imwrite(B+'/tex/nrm.png',np.stack([np.full((H,W),255,np.uint8),np.clip(nrm[...,2]*127.5+127.5,0,255).astype(np.uint8),np.clip(nrm[...,0]*127.5+127.5,0,255).astype(np.uint8)],2));log('Normalen')
# ---------------------------------------------------------------- PBR-Detailschichten (2048^2, 16 Lagen)
LAYERS=[ # (Quelle, Name, Kantenlaenge m, Saettigung, Verstaerkung)
 ('acg','Grass001',1.4,.95,1.0),('acg','Ground037',2.1,.9,1.),('ph','leafy_grass',2.0,.9,1.),('ph','dry_decay_leaves',0,.75,1.),('ph','brown_mud_leaves_01',0,.85,1.),
 ('ph','farm_soil',2.0,.8,1.),('ph','brown_mud_02',1.3,1.,1.),('ph','gravel_ground_01',0,.55,1.),('ph','gravel_floor_02',2.0,.8,1.),
 ('acg','Asphalt020L',2.4,.5,1.),('acg','Asphalt031',2.2,.5,1.),('acg','Asphalt026C',3.0,.6,1.),
 ('ph','concrete_pavers_02',2.0,.35,1.15),('ph','brick_pavement_02',0,.6,1.2),('ph','cobblestone_floor_08',2.0,.8,1.),('ph','concrete_floor_worn_001',0,.6,1.)]
def _get(u,f):
    import urllib.request
    if os.path.exists(f) and os.path.getsize(f)>1000:return f
    os.makedirs(os.path.dirname(f),exist_ok=True)
    for k in range(4):
        try:
            b=urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'game-asset-builder/1.0'}),timeout=240).read();open(f,'wb').write(b);return f
        except Exception as e:err=e;time.sleep(2)
    raise err
def layer_src(src,n):
    d=f'{B}/src/{n}'
    if src=='ph':
        j=json.load(open(_get('https://api.polyhaven.com/files/'+n,d+'/files.json')));i=json.load(open(_get('https://api.polyhaven.com/info/'+n,d+'/info.json')))
        o={k:_get((j[q]['2k'].get('jpg') or j[q]['2k']['png'])['url'],f'{d}/{k}.jpg') for k,q in(('diff','Diffuse'),('nor','nor_gl'),('arm','arm'),('disp','Displacement'))}
        return o,i['dimensions'][0]/1000
    da={k:f'{d}/{k}.jpg' for k in('diff','nor','rough','ao','disp') if os.path.exists(f'{d}/{k}.jpg')}          # liegt im Rohdaten-Paket (tools/ci_rohdaten.py texturen)
    if len(da)>=4 and 'diff' in da and 'nor' in da:return da,0
    import zipfile
    z=zipfile.ZipFile(_get(f'https://ambientcg.com/get?file={n}_2K-JPG.zip',d+'/a.zip'));o={}
    for m in z.namelist():
        for k,q in(('diff','_Color'),('nor','_NormalGL'),('rough','_Roughness'),('ao','_AmbientOcclusion'),('disp','_Displacement')):
            if m.endswith(q+'.jpg'):
                f=f'{d}/{k}.jpg'
                if not os.path.exists(f):open(f,'wb').write(z.read(m))
                o[k]=f
    return o,0
def st_tex():
    only=[int(q) for q in os.environ.get('ZT_LAYERS','').split(',') if q];old=json.load(open(BK+'/ground_layers.json')) if only else []
    info=[];N_=2048;rd=lambda f,fl=1:cv2.resize(cv2.imread(f,fl),(N_,N_),interpolation=cv2.INTER_AREA)
    for i,(src,n,sz,sat,gain) in enumerate(LAYERS):
        if only and i not in only:info.append(old[i]);continue
        o,dim=layer_src(src,n);sz=sz or dim;c=rd(o['diff']).astype(np.float32)/255;l=(c@np.array([.11,.6,.29],np.float32))[...,None];c=np.clip(l+(c-l)*sat,0,1)
        # grossflaechige Helligkeitsunterschiede daempfen -> Kachelung faellt weniger auf
        q=cv2.resize(c,(128,128),interpolation=cv2.INTER_AREA);lo=cv2.resize(cv2.GaussianBlur(np.tile(q,(3,3,1)),(0,0),5 if i in(9,10,11) else 14),(3*N_,3*N_),interpolation=cv2.INTER_LINEAR)[N_:2*N_,N_:2*N_];k=.88 if i in(9,10,11) else .75 if i<12 else .5;c=np.clip(c*(1-k)+c*k*(c.mean((0,1))/np.maximum(lo,.02)),0,1)
        nr=rd(o['nor']);h=rd(o['disp'],0).astype(np.float32);a,b=np.percentile(h,(.5,99.5));h=np.clip((h-a)/(b-a+1e-3),0,1)
        if 'arm' in o:q=rd(o['arm']);ao,ro=q[...,2],q[...,1]
        else:ro=rd(o['rough'],0);ao=rd(o['ao'],0) if 'ao' in o else np.full_like(ro,255)
        cv2.imwrite(f'{B}/tex/a{i:02d}.png',np.dstack([(c*255).astype(np.uint8),(h*255).astype(np.uint8)]),[cv2.IMWRITE_PNG_COMPRESSION,1])
        cv2.imwrite(f'{B}/tex/n{i:02d}.png',np.dstack([ro,nr[...,1],nr[...,2],ao]),[cv2.IMWRITE_PNG_COMPRESSION,1])      # R=nx G=ny B=rauh A=ao
        lin=(c**2.2).mean((0,1))[::-1];info.append(dict(name=n,size=round(float(sz),3),mean=[round(float(v),4) for v in lin],hmean=round(float(h.mean()),3)));log(i,n,sz,info[-1]['mean'])
    json.dump(info,open(BK+'/ground_layers.json','w'));cracks();atlas()
def tnoise(n,f,seed,oct_=5,p=.5):
    """kachelbares Rauschen 0..1"""
    r=np.random.default_rng(seed);o=np.zeros((n,n),np.float32);a=1.;t=0
    for k in range(oct_):
        m=f*2**k
        if m>n//2:break
        g=r.random((m,m)).astype(np.float32);g=np.pad(g,((2,3),(2,3)),mode='wrap');u=(np.arange(n)+.5)/n*m+2-.5;xx,yy=np.meshgrid(u,u);o+=a*cv2.remap(g,xx.astype(np.float32),yy.astype(np.float32),cv2.INTER_CUBIC);t+=a;a*=p
    return np.clip(o/t,0,1)
def cracks():
    """12-m-Kachel: R Risse (fein), G Bitumenverguss, B Flecken/Alterung, A Mulden (Pfuetzen)"""
    from scipy.spatial import cKDTree
    n=2048;S_=12.;r=np.random.default_rng(5);yy,xx=np.mgrid[0:n,0:n].astype(np.float32)/n
    def vor(cnt,seed,warp,wf):
        q=np.random.default_rng(seed).random((cnt,2));Q=np.vstack([q+[i,j] for i in(-1,0,1) for j in(-1,0,1)]);wx=(tnoise(n,wf,seed+1,6,.6)-.5)*warp;wy=(tnoise(n,wf,seed+2,6,.6)-.5)*warp
        d,_=cKDTree(Q).query(np.c_[(xx+wx).ravel(),(yy+wy).ravel()],k=2,workers=2);return (d[:,1]-d[:,0]).reshape(n,n)*S_
    big=vor(16,11,.10,6);fine=vor(620,12,.03,12)
    w=.012+.016*tnoise(n,24,31,4);keep=ss(.50,.60,tnoise(n,5,32,4));c1=np.clip(1-big/w/1.4,0,1)*keep
    area=ss(.60,.70,tnoise(n,4,33,4));c2=np.clip(1-fine/.014,0,1)*area*ss(.3,.5,tnoise(n,40,34,3))
    seal=np.clip((.045+.02*tnoise(n,30,35,3)-big)/.012,0,1)*ss(.56,.60,tnoise(n,4,36,3))*(1-keep*.0)
    st=tnoise(n,3,37,7,.62);pu=tnoise(n,4,38,5,.45)
    for k in range(26):                                                                                  # Oelflecken
        x,y=r.random(2);d=np.hypot((xx-x+.5)%1-.5,(yy-y+.5)%1-.5)*S_;st=np.maximum(st,np.clip(1.15-d/r.uniform(.08,.35),0,1)*(.6+.4*tnoise(n,30,40+k%3,3)))
    im=np.dstack([np.maximum(c1,c2),seal,st,pu]);cv2.imwrite(B+'/tex/cracks.png',(np.clip(im[...,[2,1,0,3]],0,1)*255).astype(np.uint8));log('Risskachel',im.mean((0,1)))
def atlas():
    """Abziehbild-Atlas 2048: [0,0] Kanaldeckel, [1,0] Strassenablauf, [0,1] Schieberkappe, [1,1] Fahrbahnzeichen 30. a: rgb+Deckung, b: nx ny rauh metall"""
    n=1024;ym,xm=np.mgrid[0:n,0:n].astype(np.float32);u=(xm+.5)/n*2-1;v=(ym+.5)/n*2-1;rr=np.hypot(u,v);th=np.arctan2(v,u);AT=np.zeros((2*n,2*n,4),np.float32);NT=np.zeros((2*n,2*n,4),np.float32)
    def put(i,j,h,col,al,ro,me,sc):
        gy,gx=np.gradient(cv2.GaussianBlur(h.astype(np.float32),(0,0),1.6));nx=-gx*sc;ny=gy*sc;l=np.sqrt(nx*nx+ny*ny+1);AT[j*n:j*n+n,i*n:i*n+n]=np.dstack([col,al]);NT[j*n:j*n+n,i*n:i*n+n]=np.dstack([nx/l*.5+.5,ny/l*.5+.5,ro,me])
    g=tnoise(n,16,3,6,.6);g2=tnoise(n,200,4,2)
    # Kanaldeckel DN 625 mit Betonfuellung + Gussrahmen
    fr=ss(.80,.81,rr)*(1-ss(.93,.945,rr));rim=ss(.785,.79,rr)*(1-ss(.80,.805,rr));lid=1-ss(.785,.79,rr);h=fr*.8+lid*.75-rim*.6;iron=np.clip(fr+(lid*ss(.70,.71,rr)),0,1)
    # Gussstege + Lueftungsloecher
    rib=(np.abs(((th/(2*np.pi)*16)%1)-.5)<.07)*lid*ss(.42,.43,rr);cen=lid*(1-ss(.24,.25,rr));iron=np.maximum(iron,np.maximum(rib,cen));conc=lid*(1-np.clip(iron,0,1));h+=iron*lid*.15-conc*.05+g2*conc*.12
    ho=np.zeros_like(rr)
    for k in range(16):
        a=(k+.5)/16*2*np.pi;d=np.hypot(u-np.cos(a)*.62,v-np.sin(a)*.62);ho=np.maximum(ho,1-ss(.035,.042,d))
    sq=np.maximum(np.abs(((u*9)%1)-.5),np.abs(((v*9)%1)-.5));tread=(sq<.32)*cen;h+=tread*.14-ho*1.2
    ci=np.dstack([.115+.05*g,.105+.045*g,.10+.04*g]);cc=np.dstack([.33+.13*g,.32+.13*g,.305+.12*g]);m=np.clip(iron,0,1)[...,None];col=ci*m+cc*(1-m);col*=(1-.8*np.clip(rim+ho,0,1))[...,None]*(.75+.5*g[...,None])
    al=1-ss(.945,.985,rr+.02*(g-.5));put(0,0,h,col,al,np.clip(.9-.42*iron*(.5+g),.3,1),iron*.55*(1-ho),14.)
    # Strassenablauf 50x50 mit Laengsrost
    q=np.maximum(np.abs(u),np.abs(v));fr=ss(.80,.805,q)*(1-ss(.93,.935,q))
    ins=1-ss(.80,.805,q);slot=(np.abs(((u*4.5+.0)%1)-.5)<.27)*(np.abs(v)<.72)*(np.abs(v)>.05)*(np.abs(u)<.76)*ins;ir=np.clip(fr+ins*(1-slot),0,1);h=ir*.9-slot*1.6;col=ci*(1-.92*slot[...,None])*(.7+.7*g[...,None]);put(1,0,h,col,1-ss(.935,.975,q+.02*(g-.5)),np.clip(.85-.4*ir*(.4+g),.3,1),ir*.6,14.)
    # Schieberkappe (Wasser/Gas), oval
    e=np.hypot(u,v*1.0);l=1-ss(.7,.71,e);f=ss(.71,.72,e)*(1-ss(.88,.89,e));h=f*.8+l*.7+(np.abs(u)<.08)*l*(np.abs(v)<.4)*.2;put(0,1,h,ci*(.8+.6*g[...,None]),1-ss(.89,.93,e),np.clip(.8-.3*g,.3,1),(l+f)*.6,14.)
    z=np.zeros((n,n),np.uint8);q=lambda x,y:(int(x*n),int(y*n));t_=int(.105*n)
    cv2.ellipse(z,q(.75,.30),q(.155,.21),0,180,360,255,t_,cv2.LINE_AA);cv2.ellipse(z,q(.75,.70),q(.155,.21),0,0,180,255,t_,cv2.LINE_AA);cv2.line(z,q(.595,.30),q(.595,.70),255,t_);cv2.line(z,q(.905,.30),q(.905,.70),255,t_)
    cv2.ellipse(z,q(.25,.29),q(.155,.20),0,-170,90,255,t_,cv2.LINE_AA);cv2.ellipse(z,q(.25,.70),q(.155,.21),0,-90,170,255,t_,cv2.LINE_AA)
    put(1,1,g2,cc,cv2.GaussianBlur(z,(0,0),1.5).astype(np.float32)/255,np.full_like(rr,.9),np.zeros_like(rr),4.)
    cv2.imwrite(B+'/tex/atlas_a.png',(np.clip(AT[...,[2,1,0,3]],0,1)*255).astype(np.uint8));cv2.imwrite(B+'/tex/atlas_n.png',(np.clip(NT[...,[2,1,0,3]],0,1)*255).astype(np.uint8));log('Atlas')
# ---------------------------------------------------------------- Kachelnetze
_ctx=None
def _init():
    global _ctx
    sys.path.insert(0,R+'/tools');import ground_mesh as gm,ground_marks as gk
    from types import SimpleNamespace
    me=SimpleNamespace(**{k:globals()[k] for k in('geoms','log','load_map','CURB','CURB_LOW')});c=gm.Ctx(B,me);c.curbs=gm.build_curbs(c);c.marks=gk.build(c);_ctx=(gm,c);return _ctx
def write_blob(path,surfs,phy=None,extra=None):
    '''[u32 Laenge][JSON][Daten]; Flaechen: v n uv uv2 col (float32) + idx (int32)'''
    hd=dict(surf=[],phy=[],**(extra or {}));bl=[];o=0
    def put(a):
        nonlocal o
        b=np.ascontiguousarray(a).tobytes();bl.append(b);r=[o,len(b)];o+=len(b);return r
    for i,g in enumerate(surfs):
        if g is not None:hd['surf'].append(dict(id=i,n=len(g[0]),a=[put(x) for x in g]))
    for k,p in (phy or {}).items():hd['phy'].append(dict(id=int(k),a=put(p)))
    h=json.dumps(hd).encode();h+=b' '*((4-len(h)%4)%4)
    with open(path,'wb') as f_:f_.write(np.uint32(len(h)).tobytes());f_.write(h);[f_.write(b) for b in bl]
def _tile(a):
    gm,c=_ctx;col,row=a
    try:sf,phy,Y,C,inf=gm.make_tile(c,col,row)
    except Exception as e:
        import traceback;traceback.print_exc();return (col,row,None,None,None)
    write_blob(f'{B}/mesh/t_{col}_{row}.bin',sf,phy,dict(tris=inf['ntri']));return col,row,Y,C,inf['ntri']
def extras(gm,c):
    a,b,r,ph=gm.build_bridge(c);write_blob(B+'/mesh/bridge.bin',[None,a,None,b,None,r],{1:ph[0],3:ph[1]});write_blob(B+'/mesh/water.bin',[gm.build_water(c)]);log('Bruecke, Wasser')
def st_extra():extras(*_init())
def st_raster():
    '''nur Raster/mittel/fern neu aus vorhandenen f/Z05.npy, K05.npy'''
    gm,c=_init();fields_bin(np.load(B+'/f/Z05.npy'),np.load(B+'/f/K05.npy'),c)
def st_mesh():
    import multiprocessing as mp
    gm,c=_init();only=os.environ.get('ZT_TILES');T_=[(a,b) for b in range(gm.NR) for a in range(gm.NC)]
    if only:T_=[tuple(int(q) for q in p.split(',')) for p in only.split(';')]
    extras(gm,c)
    n5=257;ys={};cl={};nt=np.zeros(5,int)
    with mp.get_context('fork').Pool(3) as p:
        for i,(col,row,Y,C,t) in enumerate(p.imap_unordered(_tile,T_,chunksize=4)):
            if Y is None:print('FEHLER Kachel',col,row);continue
            ys[col,row]=Y;cl[col,row]=C;nt+=np.array(t)
            if i%96==95:log('Kachel',i+1,nt)
    log('Dreiecke Gelaende/Asphalt/Pflaster/Beton/Marken',nt)
    if only:return
    rasters(gm,c,ys,cl)
def rasters(gm,c,ys,cl):
    '''Hoehen-/Artenraster + mittlere und ferne Netze'''
    NC,NR,TS=gm.NC,gm.NR,gm.TS
    Z=np.zeros((H*2+1,W*2+1),np.float32);K=np.zeros((H*2+1,W*2+1),np.uint8)
    for (a,b),y in ys.items():Z[b*256:b*256+257,a*256:a*256+257]=y;K[b*256:b*256+257,a*256:a*256+257]=cl[a,b]
    np.save(B+'/f/Z05.npy',Z);np.save(B+'/f/K05.npy',K)
    zz=cv2.GaussianBlur(Z,(0,0),1.5);far=cv2.GaussianBlur(Z,(0,0),10)
    mid=[]
    for b in range(NR):
        for a in range(NC):
            v,i=gm.grid_mesh(zz[b*256:b*256+257:8,a*256:a*256+257:8],-W/2+a*TS,-H/2+b*TS,4.,.12,2.5);mid.append((v,i))
    hd=[];bl=[];o=0
    for v,i in mid:hd.append([o,v.nbytes,o+v.nbytes,i.nbytes]);bl+=[v.tobytes(),i.tobytes()];o+=v.nbytes+i.nbytes
    h=json.dumps(hd).encode();h+=b' '*((4-len(h)%4)%4);open(B+'/mesh/mid.bin','wb').write(np.uint32(len(h)).tobytes()+h+b''.join(bl));log('mittel Dreiecke',sum(len(i)//3 for _,i in mid))
    hd=[];bl=[];o=0;nf=0
    for b in range(8):
        for a in range(6):
            v,i=gm.grid_mesh(far[b*1024:b*1024+1025:32,a*1024:a*1024+1025:32],-W/2+a*512,-H/2+b*512,16.,.5,14.);hd.append([o,v.nbytes,o+v.nbytes,i.nbytes]);bl+=[v.tobytes(),i.tobytes()];o+=v.nbytes+i.nbytes;nf+=len(i)//3
    h=json.dumps(hd).encode();h+=b' '*((4-len(h)%4)%4);open(B+'/mesh/far.bin','wb').write(np.uint32(len(h)).tobytes()+h+b''.join(bl));log('fern Dreiecke',nf)
    fields_bin(Z,K,c)
def fields_bin(Z,K,c):
    '''mesh/fields.bin: 2-m-Hoehen gesamt (int16, 5 mm) + 0,5-m-Kacheln (Abweichung int16, Art u8) nur wo befestigt'''
    import shapely
    ctrl=cv2.imread(B+'/tex/ctrl.png',-1);dom=np.argmax(ctrl[...,[2,1,0,3]],2)                      # 0 Gras 1 Erde 2 befestigt 3 Wald
    base=np.round(Z[::4,::4]*200).astype(np.int16);bf=base.astype(np.float32)/200;fine=np.empty_like(Z);i_=np.arange(H*2+1);r0=np.minimum(i_//4,H//2-1);rf=(i_/4-r0).astype(np.float32)[:,None];j_=np.arange(W*2+1);c0=np.minimum(j_//4,W//2-1);cf=(j_/4-c0).astype(np.float32);row=bf[:,c0]*(1-cf)+bf[:,c0+1]*cf;fine=row[r0]*(1-rf)+row[r0+1]*rf;q=np.clip(np.round((Z-fine)*200),-32000,32000).astype(np.int16);art=np.zeros((H,W),np.uint8)
    # Arten: 0 grass 1 asphalt 2 cobble 3 concrete 4 gravel 5 dirt 6 forest
    mp_=np.array([0,1,2,4,5,3,1,2,1,4,0,3,0,0,3,2],np.uint8);k=(K&15);sur=mp_[k];tr_=np.repeat(np.repeat(np.array([0,5,1,6],np.uint8)[dom],2,0),2,1);tr_=np.pad(tr_,((0,1),(0,1)),mode='edge');sur=np.where((k==0)|(k==11),tr_,sur).astype(np.uint8)
    tiles=[];bl=[]
    for b in range(32):
        for a in range(24):
            kk=k[b*256:b*256+257,a*256:a*256+257]
            if ((kk!=0)&(kk!=11)).mean()>.002:tiles.append([a,b]);bl.append(q[b*256:b*256+257,a*256:a*256+257].tobytes()+sur[b*256:b*256+257,a*256:a*256+257].tobytes())
    co=c.n['cor'];DE=co['DECK'];gx,gz=np.meshgrid(np.arange(math.floor(DE.bounds[0]),math.ceil(DE.bounds[2])+1.),np.arange(math.floor(DE.bounds[1]),math.ceil(DE.bounds[3])+1.));SH=np.load(B+'/f/SH.npy',mmap_mode='r');import ground_mesh as gm
    dy=np.where(shapely.contains_xy(DE.buffer(.7),gx,gz),gm.samp(SH,gx.ravel(),gz.ravel()).reshape(gx.shape),-1000).astype(np.float32)
    h=json.dumps(dict(base=[1537,2049],scale=.005,art1m=True,tiles=tiles,deck=dict(x0=float(gx[0,0]),z0=float(gz[0,0]),nx=gx.shape[1],nz=gx.shape[0]))).encode();h+=b' '*((4-len(h)%4)%4)
    open(B+'/mesh/fields.bin','wb').write(np.uint32(len(h)).tobytes()+h+base.tobytes()+sur[:-1:2,:-1:2].tobytes()+dy.tobytes()+b''.join(bl));log('fields.bin',os.path.getsize(B+'/mesh/fields.bin')//1000,'kB',len(tiles),'Feinkacheln')
# ---------------------------------------------------------------- Umland (16 x 16 km um die Karte)
UM=8192
def utm_ll(E,N):
    '''UTM 32N (ETRS89) -> Laenge/Breite (Reihenentwicklung nach Snyder)'''
    a,e2=6378137.,.00669438;k0=.9996;ep=e2/(1-e2);x=E-500000.;M=N/k0;mu=M/(a*(1-e2/4-3*e2**2/64-5*e2**3/256));e1=(1-math.sqrt(1-e2))/(1+math.sqrt(1-e2))
    p=mu+(3*e1/2-27*e1**3/32)*np.sin(2*mu)+(21*e1**2/16-55*e1**4/32)*np.sin(4*mu)+151*e1**3/96*np.sin(6*mu);C=ep*np.cos(p)**2;T=np.tan(p)**2;N1=a/np.sqrt(1-e2*np.sin(p)**2);R1=a*(1-e2)/(1-e2*np.sin(p)**2)**1.5;D=x/(N1*k0)
    la=p-N1*np.tan(p)/R1*(D**2/2-(5+3*T+10*C-4*C*C-9*ep)*D**4/24);lo=math.radians(9)+(D-(1+2*T+C)*D**3/6)/np.cos(p);return np.degrees(lo),np.degrees(la)
def st_umland():
    import ground_mesh as gm
    d=B+'/um';os.makedirs(d,exist_ok=True);U=np.zeros((4096,4096,3),np.uint8);E0,N0=489936-UM,5406748+UM
    from concurrent.futures import ThreadPoolExecutor
    def dop(q):
        i,j=q;f=f'{d}/d_{i}_{j}.jpg';e,n=E0+i*2048,N0-j*2048
        if not os.path.exists(f):_get('https://owsproxy.lgl-bw.de/owsproxy/ows/WMS_LGL-BW_ATKIS_DOP_20_C?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&LAYERS=IMAGES_DOP_20_RGB&STYLES=&CRS=EPSG:25832&BBOX=%d,%d,%d,%d&WIDTH=1024&HEIGHT=1024&FORMAT=image/jpeg'%(e,n-2048,e+2048,n),f)
        return i,j,cv2.imread(f)
    with ThreadPoolExecutor(3) as p:
        for i,j,im in p.map(dop,[(i,j) for j in range(8) for i in range(8)]):
            if im is not None:U[j*512:j*512+512,i*512:i*512+512]=cv2.resize(im,(512,512),interpolation=cv2.INTER_AREA)
            else:log('fehlt',i,j)
    log('Luftbild Umland')
    # Hoehen aus Terrarium-Kacheln (AWS Terrain Tiles)
    g=np.arange(257)*64.;XX,ZZ=np.meshgrid(g-UM,g-UM);lo,la=utm_ll(XX+489936.,5406748.-ZZ);z=12;n=2**z;px=(lo+180)/360*n*256;py=(1-np.arcsinh(np.tan(np.radians(la)))/math.pi)/2*n*256;x0,x1,y0,y1=int(px.min()//256),int(px.max()//256),int(py.min()//256),int(py.max()//256);D=np.zeros(((y1-y0+1)*256,(x1-x0+1)*256),np.float32)
    for a in range(x0,x1+1):
        for b in range(y0,y1+1):
            t=cv2.imread(_get(f'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{a}/{b}.png',f'{d}/h_{a}_{b}.png')).astype(np.float32);D[(b-y0)*256:(b-y0+1)*256,(a-x0)*256:(a-x0+1)*256]=t[...,2]*256+t[...,1]+t[...,0]/256-32768
    h=nd.map_coordinates(cv2.GaussianBlur(D,(0,0),1.2),[py-y0*256-.5,px-x0*256-.5],order=1,mode='nearest')-380.
    # Kartenrand exakt anschliessen, Abweichung laeuft ueber 900 m aus
    Z=np.load(B+'/f/Z05.npy',mmap_mode='r');cx=np.clip(XX,-W/2,W/2);cz=np.clip(ZZ,-H/2,H/2);dz=nd.map_coordinates(cv2.GaussianBlur(np.array(Z[::4,::4]),(0,0),5),[(cz+H/2)/2,(cx+W/2)/2],order=1,mode='nearest');hb=nd.map_coordinates(h,[(cz+UM)/64,(cx+UM)/64],order=1);ds=np.hypot(XX-cx,ZZ-cz);log('Hoehen Umland Abweichung am Rand',np.round(np.percentile((dz-hb)[ds==0],[5,50,95]),1));h=h+(dz-hb)*(1-ss(0,900,ds))
    # Wald aus dem Luftbild als Kronendach anheben
    im=cv2.GaussianBlur(U,(0,0),3).astype(np.float32);b_,g_,r_=im[...,0],im[...,1],im[...,2];wald=((g_>r_*.98)&(r_+g_+b_<215)).astype(np.float32);wald=cv2.GaussianBlur(wald,(0,0),5);w=nd.map_coordinates(wald,[(ZZ+UM)/4,(XX+UM)/4],order=1,mode='nearest');rng=np.random.default_rng(3);h=h+ss(.45,.75,w)*(13+4*rng.random(h.shape))*ss(20,200,ds)
    inn=(np.abs(XX)<W/2-1)&(np.abs(ZZ)<H/2-1);h2=h.astype(np.float32);er=gm.rtin_err(h2,256);force=(ds<80)&(ds>=0)&~inn;
    for k in range(8):force|=cv2.dilate(force.astype(np.uint8),np.ones((3,3),np.uint8))>0 if k==0 else force
    er[force]=1e6;N_=256
    # Zwang nach oben weiterreichen: Fehlerkarte neu aufbauen
    er=_rtin_up(er,N_);t=gm.rtin_mesh(er,N_,2.);v=np.c_[XX.ravel(),h2.ravel(),ZZ.ravel()];ce=v[t].mean(1);t=t[~((np.abs(ce[:,0])<W/2-.5)&(np.abs(ce[:,2])<H/2-.5))];u,i=np.unique(t,return_inverse=True);i=i.reshape(-1,3);v=v[u];a=v[i];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,2]-a[:,0,2])-(a[:,2,0]-a[:,0,0])*(a[:,1,2]-a[:,0,2]);i=np.where((ar>0)[:,None],i,i[:,[0,2,1]])
    nx=(np.roll(h,1,1)-np.roll(h,-1,1)).ravel()[u];nz=(np.roll(h,1,0)-np.roll(h,-1,0)).ravel()[u];N=np.c_[nx,np.full(len(u),128.),nz];N/=np.linalg.norm(N,axis=1,keepdims=True);m=len(v)
    cv2.imwrite(B+'/tex/umland.png',U);write_blob(B+'/mesh/umland.bin',[(v.astype(np.float32),N.astype(np.float32),((v[:,[0,2]]+UM)/(2*UM)).astype(np.float32),np.zeros((m,2),np.float32),np.ones((m,4),np.float32),i.astype(np.int32).ravel())]);log('Umland Dreiecke',len(i))
def _rtin_up(e,n):
    '''Fehler der Kinder an die Eltern weiterreichen (wie rtin_err, ohne Hoehen)'''
    nt=n*n*2-2;np_=nt-n*n
    for i in range(np_-1,-1,-1):
        d=i+2;ax=ay=bx=by=cx=cy=0
        if d&1:bx=by=cx=n
        else:ax=ay=cy=n
        d>>=1
        while d>1:
            mx,my=(ax+bx)>>1,(ay+by)>>1
            if d&1:bx,by,ax,ay=ax,ay,cx,cy
            else:ax,ay,bx,by=bx,by,cx,cy
            cx,cy=mx,my;d>>=1
        mx,my=(ax+bx)>>1,(ay+by)>>1;e[my,mx]=max(e[my,mx],e[(ay+cy)>>1,(ax+cx)>>1],e[(by+cy)>>1,(bx+cx)>>1])
    return e
if __name__=='__main__':
    st=sys.argv[1:] or ['all']
    if st==['all']:st=['ortho','tex','net','fields','maps','mesh','umland']
    for s in st:log('==',s);globals()['st_'+s]()
    log('fertig')
