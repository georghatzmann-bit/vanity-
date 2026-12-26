#!/usr/bin/env python3
"""ZWEITAKT - bringt die Haeuser aus dem amtlichen LoD2 (Stand 2019 und aelter) auf den Stand von heute.
Liest daten/gebaeude_korrektur.json (Umrisse, Dachebenen, entfernte Haeuser) und schreibt game/data/buildings.bin, buildings_meta.json und die Adresspunkte in map.json.
Nummern bleiben fuer immer gleich: entfernte Haeuser behalten ihren Platz (leer, "weg"), neue kommen hinten dran. Mehrfach ausfuehren aendert nichts mehr.
Datenschutz: Hausnummern fliegen hier raus, nur der Strassenname bleibt.
Aufruf: python3 tools/gebaeude_korrektur.py [--pruefen]     --pruefen schreibt nichts und endet mit Fehler, wenn die Daten nicht zum Korrekturblatt passen."""
import json,math,os,re,struct,sys,numpy as np,shapely,mapbox_earcut as ec
from shapely.geometry import Polygon,Point,LineString,box
from shapely.ops import unary_union
from shapely.strtree import STRtree
W_=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));DATA=W_+'/game/data/'
RT=dict(flach=1000,staffel=1000,fahrsilo=1000,pult=2100,sattel=3100,walm=3200)
def lesen(p):
    b=open(p,'rb').read();n,=struct.unpack_from('<I',b,0);o=4;L=[]
    for i in range(n):
        k=struct.unpack_from('<iiiHHHHH',b,o);a=o;o+=22;col=[]
        for _ in range(k[7]):
            ty,cr,cg,cb,v,t=struct.unpack_from('<BBBBBB',b,o);o+=6+v*6+t*3
            if ty:col.append((cr,cg,cb))
        L.append([k,b[a:o],col])
    return L
def geoms(g):return [q for q in(g.geoms if hasattr(g,'geoms') else [g]) if q.geom_type=='Polygon' and q.area>.004]
def zerlegen(P,E):
    """Umriss in Stuecke, auf denen jeweils die niedrigste Dachebene gilt (dazu das ganze Gebiet der Ebene, damit der Ueberstand nicht ueber den First laeuft)"""
    Z=[]
    for i,(a,b,c) in enumerate(E):
        q=P;F=box(-900,-900,900,900)
        for j,(d,e,f) in enumerate(E):
            if i==j:continue
            A,B,C=a-d,b-e,c-f;l=math.hypot(B,C)         # gilt, wo A+Bx+Cz <= 0
            if l<1e-6:
                if A>0 or(A==0 and i>j):q=Polygon();break
                continue
            n=np.array([B,C])/l;m=-n*(A/l);t=np.array([-n[1],n[0]])*500;k=Polygon([m+t,m-t,m-t-n*500,m+t-n*500]);q=q.intersection(k);F=F.intersection(k)
            if q.is_empty:break
        for g in geoms(q):Z.append((g,(a,b,c),F))
    return Z
def ohne_mitte(p):
    """Punkte auf gerader Strecke weglassen"""
    q=[]
    for i,b in enumerate(p):
        a,c=q[-1] if q else p[i-1],p[(i+1)%len(p)];u,v=np.subtract(b,a),np.subtract(c,b);l,m=np.hypot(*u),np.hypot(*v)
        if l<.012:continue
        if m>.012 and abs(u[0]*v[1]-u[1]*v[0])<.004*max(l*m,.05) and u@v>0:continue
        q.append(b)
    return q
def netz(Z,yb,ueber,rund,nah,c,farbe):
    """Z = [(Stueck, Ebene)] um die Hausmitte -> Flaechen (Art, Farbe, Punkte, Dreiecke): dichte Waende, Stufenwaende, Dach mit Ueberstand"""
    y=lambda e,p:e[0]+e[1]*p[0]+e[2]*p[1];S=[];F=[f for p,_,f in Z for g in geoms(shapely.set_precision(p,.001))];Z=[(g,e) for p,e,_ in Z for g in geoms(shapely.set_precision(p,.001))]
    L=shapely.unary_union([LineString(r.coords) for p,_ in Z for r in[p.exterior,*p.interiors]],grid_size=.001);W=[];tr=STRtree([p for p,_ in Z])
    def wo(q):
        for k in tr.query(Point(q)):
            if Z[k][0].contains(Point(q)):return int(k)
        return -1
    for l in(L.geoms if hasattr(L,'geoms') else [L]):
        K=np.asarray(l.coords)
        for a,b in zip(K,K[1:]):
            d=b-a;ln=math.hypot(*d)
            if ln<.004:continue
            n=np.array([d[1],-d[0]])/ln;m=(a+b)/2;r,q=wo(m+n*.006),wo(m-n*.006)          # n zeigt nach r
            if r==q:continue
            h=lambda k,p:yb if k<0 else y(Z[k][1],p)
            T=[(a,b)];da,db=h(q,a)-h(r,a),h(q,b)-h(r,b)
            if da*db<0 and min(abs(da),abs(db))>.02:x=a+d*(da/(da-db));T=[(a,x),(x,b)]
            for p0,p1 in T:
                f=(h(q,p0)-h(r,p0)+h(q,p1)-h(r,p1))/2
                if max(abs(h(q,p0)-h(r,p0)),abs(h(q,p1)-h(r,p1)))<.03:continue
                hi,lo=(q,r) if f>0 else (r,q);o=n if f>0 else -n
                if o@np.array([(p1-p0)[1],-(p1-p0)[0]])<0:p0,p1=p1,p0           # von aussen gesehen gegen den Uhrzeigersinn: aussen liegt bei (dz,-dx)
                W.append([p0,p1,[(h(lo,p0),h(hi,p0))],[(h(lo,p1),h(hi,p1))],lo,[p0,p1],[(h(lo,p0),h(hi,p0)),(h(lo,p1),h(hi,p1))]])
    # gerade fortlaufende Stuecke zusammenfassen: eine Giebelwand ist eine Flaeche
    i=0
    while i<len(W):
        w=W[i];neu=True
        while neu:
            neu=False
            for j,v in enumerate(W):
                if j==i or v[4]!=w[4] and not(v[4]<0 and w[4]<0):continue
                if np.hypot(*(v[5][0]-w[5][-1]))>.004 or max(abs(v[6][0][0]-w[6][-1][0]),abs(v[6][0][1]-w[6][-1][1]))>.02:continue
                d1,d2=w[5][-1]-w[5][0],v[5][-1]-v[5][0]
                if abs(d1[0]*d2[1]-d1[1]*d2[0])>.012*np.hypot(*d1)*np.hypot(*d2)+.002 or d1@d2<0:continue
                w[5]+=v[5][1:];w[6]+=v[6][1:];W.pop(j);i-=j<i;neu=True;break
        i+=1
    for w in W:
        P=np.array(w[5]);a=P[0];d=P[-1]-a;l=np.hypot(*d);d=d/l;s=(P-a)@d;pol=ohne_mitte([(float(x),q[0]) for x,q in zip(s,w[6])]+[(float(x),q[1]) for x,q in zip(s[::-1],w[6][::-1])])
        if len(pol)<3 or Polygon(pol).area<.02:continue
        q=np.array(pol);t=ec.triangulate_float64(q,np.array([len(q)],np.uint32)).reshape(-1,3)
        if len(t)==0:continue
        V=np.c_[a[0]+q[:,0]*d[0],q[:,1],a[1]+q[:,0]*d[1]];n=np.cross(V[t[:,1]]-V[t[:,0]],V[t[:,2]]-V[t[:,0]]).sum(0)
        if n[0]*d[1]-n[2]*d[0]<0:t=t[:,::-1]
        S.append((0,(0,0,0),V,t))
    alle=unary_union([p for p,_ in Z])
    for (p,e),f in zip(Z,F):
        g=math.hypot(e[1],e[2]);ty=2 if 1/math.sqrt(1+g*g)<.985 else 1;q=p
        if ty==2 and ueber>0:
            q=p.buffer(ueber,join_style=2,mitre_limit=1.6).difference(alle.difference(p.buffer(.002)).buffer(.01))
            if nah is not None:q=q.difference(nah)
            q=max(geoms(q.intersection(f.buffer(.001)).union(p.buffer(.001)).buffer(0)),key=lambda k:k.area).simplify(.004)
        for r in geoms(q):
            R=[np.asarray(k.coords)[:-1] for k in[r.exterior,*r.interiors]];v=np.vstack(R)
            if len(v)>250:continue
            t=ec.triangulate_float64(v,np.cumsum([len(k) for k in R]).astype(np.uint32)).reshape(-1,3)
            if len(t)==0:continue
            V=np.c_[v[:,0],[y(e,k) for k in v],v[:,1]];n=np.cross(V[t[:,1]]-V[t[:,0]],V[t[:,2]]-V[t[:,0]]).sum(0)
            S.append((ty,farbe,V,t if n[1]>0 else t[:,::-1]))
    return S
def packen(ox,oz,gz,f,rt,S):
    """gz = Meter ueber NN wie im LoD2"""
    D=[s for s in S if s[0]];top=max((s[2][:,1].max() for s in D),default=gz-380);e=min((s[2][:,1].min() for s in D),default=top);y0=round(gz*100)/100-380;o=bytearray(struct.pack('<iiiHHHHH',round(ox*100),round(oz*100),round(gz*100),f,rt,max(0,round((top-y0)*100)),max(0,round((e-y0)*100)),len(S)))
    for ty,col,V,T in S:o+=struct.pack('<BBBBBB',ty,*col,len(V),len(T))+np.round((V-[0,y0,0])*100).clip(-32767,32767).astype('<i2').tobytes()+np.asarray(T,np.uint8).tobytes()
    return bytes(o),top-y0
def strasse(a):return re.sub(r'\s+\d.*$','',a).strip()
def anwenden():
    K=json.load(open(W_+'/daten/gebaeude_korrektur.json'));B=lesen(DATA+'buildings.bin');M=json.load(open(DATA+'buildings_meta.json'));N=K['anzahl_lod2'];B=B[:N];M=M[:N];G={int(k):v for k,v in K['gebaeude'].items()}
    for m in M:
        if 'adr' in m:m['str']=strasse(m.pop('adr'))
    for nr in K['weg']:
        i=int(nr);k=B[i][0];B[i]=[k,struct.pack('<iiiHHHHH',*k[:3],0,0,0,0,0),[]];m=M[i];M[i]=dict(i=i,f=0,c=m['c'],y=m['y'],h=0,a=0,p=[],weg=True)
    assert sorted(i for i in G if i>=N)==list(range(N,N+sum(i>=N for i in G)))
    for i in sorted(i for i in G if i>=N):M.append(dict(i=i,f=0,c=G[i]['c'],y=0,h=0,a=0,p=[]));B.append([(round(G[i]['c'][0]*100),round(G[i]['c'][1]*100)),b'',[]])
    for i,g in G.items():
        if 'p' in g:M[i]['p']=g['p']
        if 'f' in g:M[i]['f']=g['f']
    fp=[Polygon(m['p']).buffer(0) if len(m['p'])>2 else Polygon() for m in M];tr=STRtree(fp)
    for i,g in sorted(G.items()):
        m=M[i];cx,cz=g['c'];ox,oz=B[i][0][0]/100,B[i][0][1]/100;farbe=tuple(g['farbe']) if 'farbe' in g else tuple(int(x) for x in np.median(B[i][2] or [(130,120,110)],0));P=fp[i]
        if g['form']=='fahrsilo':
            Z=[];da=Polygon()
            for ax,az,bx,bz,ya,yb in g['waende']:
                a,b=np.array([ax,az]),np.array([bx,bz]);l=np.hypot(*(b-a));d=(b-a)/l;q=LineString([a,b]).buffer(.27,cap_style=2).intersection(P.buffer(.005) if g.get('innen',1) else P).difference(da);s=(yb-ya)/l;da=da.union(q.buffer(.0005));e=(ya-s*(a@d),s*d[0],s*d[1]);Z+=[(k,e,k) for k in geoms(q)]
            nah=None;cx=cz=0.;ueber=0
        else:
            Z=[z for t in g['teile'] for z in zerlegen(shapely.affinity.translate(shapely.set_precision(Polygon(t['p']).buffer(0) if 'p' in t else P,.001),-cx,-cz),t['e'])];ueber=g['ueber'];nah=[]
            for j in tr.query(P.buffer(1)):
                if j==i or fp[j].is_empty:continue
                gr=g.get('gruppe',-1);nah.append(fp[j].buffer(.0 if j>i else .3,join_style=2) if gr>=0 and G.get(int(j),{}).get('gruppe',-2)==gr else fp[j].buffer(.05))
            nah=shapely.affinity.translate(unary_union(nah),-cx,-cz) if nah else None
        S=netz(Z,g['y'],ueber,0,nah,(cx,cz),farbe);S=[(ty,col,V+[cx-ox,0,cz-oz],T) for ty,col,V,T in S];B[i][1],h=packen(ox,oz,g['y']+380,m['f'],RT[g['form']],S);m['y']=round(g['y'],2);m['h']=round(h,2);m['a']=round(P.area,1)
    ka=json.load(open(DATA+'map.json'));alt=ka.get('addr',[]);W=[Polygon(p).buffer(.5) for p in K['weg'].values()];ka['addr']=[[a[0],'',a[2],a[3]] for a in alt if not any(w.contains(Point(a[2],a[3])) for w in W)]
    kurz=lambda o:json.dumps(o,ensure_ascii=False,separators=(',',':'))
    return struct.pack('<I',len(B))+b''.join(b[1] for b in B),kurz(M),kurz(ka),(len(G),len(K['weg']),len(M)-N,len(alt)-len(ka['addr']))
if __name__=='__main__':
    b,m,k,n=anwenden();Z=[('buildings.bin',b),('buildings_meta.json',m.encode()),('map.json',k.encode())]
    if '--pruefen' in sys.argv:
        falsch=[f for f,d in Z if open(DATA+f,'rb').read()!=d]
        if falsch:sys.exit('Gebaeudedaten passen nicht zu daten/gebaeude_korrektur.json: '+', '.join(falsch)+' - tools/gebaeude_korrektur.py laufen lassen')
        print('Gebaeudedaten passen zum Korrekturblatt');sys.exit()
    for f,d in Z:open(DATA+f+'.neu','wb').write(d)
    for f,d in Z:os.replace(DATA+f+'.neu',DATA+f)
    print('%d Haeuser neu geformt, %d entfernt, %d neu dazu, %d Adresspunkte weg; buildings.bin %d, buildings_meta.json %d, map.json %d Bytes'%(*n,*[len(d) for _,d in Z]))
