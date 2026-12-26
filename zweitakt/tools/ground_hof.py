"""BODEN: Einfahrten und Hoefe je Grundstueck (nur von bake_ground.py benutzt).
Was im Luftbild auf einem Wohngrundstueck befestigt ist, wird zur Flaeche mit geraden Kanten parallel zum Haus und endet genau an der amtlichen Grundstuecksgrenze. Der Rest ist Garten (Rasen).
Belag (Art) kommt aus der Farbe im Luftbild: 0 grauer Betonstein, 1 dunkler Betonstein, 2 roetlicher Betonstein, 3 heller Betonstein, 4 Asphalt."""
import json,gzip,math,os,numpy as np,cv2,shapely
from shapely.ops import polygonize
import ground_net as gn
W,H=3072,4096;Q=2                                  # Raster 0,5 m
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WOHN={1010,1123,1131,1121,1122,1100};GEWERBE={2112,2140,2020,2120,2050,2111,3065,3210,2000,2010}
def grenzen():
    L=[np.array(l,float).reshape(-1,2)/10 for l in json.load(gzip.open(R+'/daten/grenzen.json.gz'))['linien']]
    return [p for p in polygonize(shapely.get_parts(shapely.unary_union([shapely.LineString(l) for l in L if len(l)>1],grid_size=.05))) if p.area>12]
def _ss(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def luftbild(B):
    im=np.zeros((H*Q,W*Q,3),np.uint8);k=512*Q
    for r in range(8):
        for c in range(6):im[r*k:r*k+k,c*k:c*k+k]=cv2.resize(cv2.imread(f'{B}/ortho/{r*6+c:02d}.png'),(k,k),interpolation=cv2.INTER_AREA)
    return im
def befestigt(f):
    """0..1 je Bildpunkt: grau und farblos = befestigt, gruen oder braun = Garten"""
    f=f.astype(np.float32)/255;mx=f.max(2);sa=(mx-f.min(2))/(mx+.01);ex=cv2.GaussianBlur((2*f[...,1]-f[...,0]-f[...,2])/(f.sum(2)+.02),(0,0),1.4);wa=_ss(.13,.24,(f[...,2]-f[...,0])/(mx+.01))
    return (1-_ss(.035,.085,ex))*(1-wa*.9)*(1-_ss(.36,.55,sa))
def hoefe(n,bld,B,S,log,dg):
    """-> [(Flaeche, Art, Richtung des Hauses)], Vereinigung der bearbeiteten Grundstuecke"""
    G=grenzen();BP=[shapely.Polygon(b['p']).buffer(0) if len(b['p'])>2 else shapely.Polygon() for b in bld];ok=[i for i,p in enumerate(BP) if not p.is_empty];BT=shapely.STRtree([BP[i] for i in ok])
    FEST=gn.stuecke(n['fest']);FT=shapely.STRtree(FEST);im=luftbild(B);chm=np.load(S+'/out/chm.npy').astype(np.float32);gz,gx=np.gradient(cv2.GaussianBlur(dg.astype(np.float32),(0,0),1.1));steil=np.hypot(gx,gz).astype(np.float32);out=[];fert=[];art=np.zeros(5,int);hell=[]
    for P in G:
        if P.area>2600 or not P.is_valid:continue
        ix=[ok[k] for k in BT.query(P,predicate='intersects')];ix=[i for i in ix if BP[i].intersection(P).area>.5*BP[i].area or BP[i].intersection(P).area>25]
        if not ix or sum(BP[i].intersection(P).area for i in ix if bld[i]['f'] in GEWERBE)>140:continue
        wohn=[i for i in ix if bld[i]['f'] in WOHN and bld[i]['a']>35];gar=[i for i in ix if bld[i]['f'] in(2463,2461,2465)]
        if not wohn and not gar:continue
        haus=max(wohn or gar,key=lambda i:bld[i]['a']);fert.append(P)
        # Raster parallel zum Haus
        e=shapely.get_coordinates(BP[haus].minimum_rotated_rectangle);d=e[1]-e[0];a=math.atan2(d[1],d[0]);ca,sa=math.cos(a),math.sin(a);c0=np.array(P.centroid.coords[0]);RO=np.array([[ca,sa],[-sa,ca]])   # Welt -> Haus
        q=(shapely.get_coordinates(P)-c0)@RO.T;lo=np.floor(q.min(0))-1.;m_=np.ceil((q.max(0)-lo)*Q).astype(int)+2
        u,v=np.meshgrid(lo[0]+(np.arange(m_[0])+.5)/Q,lo[1]+(np.arange(m_[1])+.5)/Q);X=np.stack([u,v],-1)@RO+c0;px=((X+[W/2,H/2])*Q-.5).astype(np.float32)
        f=cv2.remap(im,px[...,0],px[...,1],cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE);h=cv2.remap(chm,(px[...,0]+.5)/Q-.5,(px[...,1]+.5)/Q-.5,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
        b=befestigt(f);b=np.where(h>1.6,.25,b);hang=cv2.remap(steil,(px[...,0]+.5)/Q-.5,(px[...,1]+.5)/Q-.5,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE);b*=1-_ss(.24,.34,hang)  # Boeschungen pflastert niemand
                                                                             # unter Kronen und Hecken sieht man nichts
        nb=[BP[ok[k]] for k in BT.query(P.buffer(1.5),predicate='intersects')];HB=shapely.unary_union(nb);inh=shapely.contains_xy(HB.buffer(.3),X[...,0],X[...,1]);ine=shapely.contains_xy(P,X[...,0],X[...,1])
        g=(ine&~inh).astype(np.float32);b=cv2.blur(b*g,(3,3))/np.maximum(cv2.blur(g,(3,3)),.05);M=((b>.5)&(inh|ine)).astype(np.uint8);M[inh]=2
        K=lambda k:np.ones((k,k),np.uint8);F=(M>0).astype(np.uint8);F=cv2.morphologyEx(cv2.morphologyEx(F,cv2.MORPH_OPEN,K(5)),cv2.MORPH_CLOSE,K(4));F[inh]=0;F=cv2.morphologyEx(F,cv2.MORPH_OPEN,K(3));F[~ine&~inh]&=1
        frei=float(g.sum())/Q/Q;fl=float((F*g).sum())/Q/Q
        if frei>30 and fl>.86*frei:F=(hang<.30).astype(np.uint8)                                                                             # Hof, ganz befestigt
        _,lb,st,_=cv2.connectedComponentsWithStats(F,connectivity=4)
        for k in range(1,len(st)):
            if st[k,4]<9*Q*Q:F[lb==k]=0
        if not F.any():continue
        bx=[]
        for j in range(F.shape[0]):
            r=np.flatnonzero(np.diff(np.r_[0,F[j],0]))
            bx+=[(s,j,t_,j+1) for s,t_ in zip(r[::2],r[1::2])]
        bx=np.array(bx,float)/Q+np.r_[lo,lo];g_=shapely.unary_union(shapely.box(*bx.T));g_=shapely.transform(g_,lambda c:c@RO+c0)
        # Luecken bis 1,1 m zu Hauswand, Gehweg und Strasse schliessen, dann an der Grenze abschneiden
        z=P.buffer(1.2);fe=[FEST[k] for k in FT.query(z,predicate='intersects')];al=shapely.unary_union([g_,HB.intersection(z),*[x.intersection(z) for x in fe]]);zu=al.buffer(1.05,join_style=2).buffer(-1.05,join_style=2).difference(al)
        zu=[x for x in gn.polys(zu,.03) if x.distance(g_)<.02];g_=shapely.unary_union([g_,*zu]).intersection(P.buffer(.9) if zu else P).difference(shapely.unary_union([HB,*fe]))
        nah=P.buffer(.03);g_=shapely.unary_union([g_.intersection(nah),*[x for x in zu if not x.within(nah)]]) if zu else g_.intersection(nah)
        g_=gn.opening(g_.difference(HB),.3).simplify(.12);l=[p for p in gn.polys(g_,6.)]
        if not l:continue
        s=(F>0)&(g>0)&(h<1.);k=0
        if s.sum()>20:
            w=f[s].astype(np.float32);lu=w.mean(1);w=w[(lu>=np.percentile(lu,55))&(lu<=np.percentile(lu,92))].mean(0);L=float(w.mean());rot=float(w[2]/max(w[0],1.));hell.append((L,rot))      # nur der besonnte Teil zaehlt
            k=2 if rot>1.06 else 1 if L<104 else 3 if L>178 else 0
            if fl>240 and k in(0,1):k=4
        art[k]+=1;out+=[(p,k,a%math.pi) for p in l]
    log('Hoefe und Einfahrten',len(out),'m2',round(sum(p.area for p,*_ in out)),'Grundstuecke',len(fert),'Belag',art.tolist(),'Helligkeit',np.percentile(np.array(hell)[:,0],[10,25,50,75,90]).round().tolist(),'rot/blau',np.percentile(np.array(hell)[:,1],[10,50,75,90,95]).round(2).tolist());return out,shapely.unary_union(fert)
