"""Schwalbe, Star, Habicht, SR50: kleine Lagefehler direkt in der fertigen Moped-GLB beheben (nach dem Backen, einmal je Datei; Marke "vg024" in asset.extras).
  Auspuffe, die in Rahmen, Schwinge, Fussrasten oder Bremspedal steckten, weichen ab dem Kruemmeranschluss sanft nach aussen und unten aus; ihre Halter bleiben oben fest.
Aufruf: python3 blender/moped_vogel_fest.py schwalbe star habicht sr50 [--trocken]   und nach teile_zub_trennen.py sr50: ... platte;  star habicht: ... bremszug (Zug bis zum Hebel), ... staender (Laschen am Rahmen), ... kurz (kurzer Auspuff unter der Raste), zuletzt ... packen"""
import sys,os,json,struct,numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import teile_zub_trennen as T
from scipy.spatial import cKDTree
G2=T.Z.K.G2;HIN=('frame','swingarm','fussraster_l','fussraster_r','brake_pedal','fussrasten__stock__l','fussrasten__stock__r','daempfer__stock','daempfer__stock__feder','daempfer__stock__rohr','daempfer__stock__o','daempfer__stock__u','trittbrett_l','trittbrett_r')
def dicht(D,h=6.):
    """Punkte im Abstand h auf den Dreiecken D (n,3,3)"""
    P=[];L=np.linalg.norm(D-D[:,[1,2,0]],axis=2).max(1);n=np.clip(np.ceil(L/h).astype(int),1,60)
    for k in np.unique(n):
        q=D[n==k];i,j=np.meshgrid(np.arange(k+1),np.arange(k+1),indexing='ij');m=i+j<=k;u=(i[m]/k)[:,None];v=(j[m]/k)[:,None]
        for d in q:P.append(d[0]+u*(d[1]-d[0])+v*(d[2]-d[0]))
    return np.concatenate(P)
def platte():
    """SR50: Traegerplatte des Kennzeichens hinten am Kotfluegel (eigener Knoten) so breit wie der Serienhalter, vorher hing er 20 mm daneben"""
    p=T.Z.MOP+'sr50.glb';j,b=T.lies(p);ex=j['asset'].setdefault('extras',{})
    if ex.get('vg024b'):print('Platte schon gemacht');return
    i=next(k for k,q in enumerate(j['nodes']) if q['name']=='kennzeichen__stock__platte');R,t=T.welt(j)[i];n=0
    for pr in j['meshes'][j['nodes'][i]['mesh']]['primitives']:
        a=pr['attributes']['POSITION'];V=T.feld(j,b,a);X=(V@R.T+t)@G2*1000;F=T.feld(j,b,pr['indices']).reshape(-1,3).astype(int);c=T.stuecke(V,F)
        for u in np.unique(c):
            k=np.unique(F[c==u])
            if np.ptp(X[k,0])>60:X[k,0]*=60./35.;n+=1
        A=j['accessors'][a];o=j['bufferViews'][A['bufferView']].get('byteOffset',0)+A.get('byteOffset',0);V=((X/1000)@G2.T-t)@R;raw=V.astype('<f4').tobytes();b[o:o+len(raw)]=raw;A['min']=[float(x) for x in V.min(0)];A['max']=[float(x) for x in V.max(0)]
    ex['vg024b']=1;ablegen(p,j,b);print('Platte breiter:',n,'Stueck')
def anbauen(j,b,knoten,stoff,q,ao=225):
    """haengt die Teile q (mm, Fahrzeug) an die Flaeche mit dem Stoff im vorhandenen Knoten an; alle Merkmale der Flaeche bleiben erhalten"""
    from moped_kit import Node,pack_pal
    n=Node('x');n.add(q);n.build();D=pack_pal(n.surf)[0];assert D['mat']==stoff,D['mat']
    i=next(k for k,x in enumerate(j['nodes']) if x['name']==knoten);Rw,tw=T.welt(j)[i];pr=next(x for x in j['meshes'][j['nodes'][i]['mesh']]['primitives'] if j['materials'][x['material']]['name']==stoff)
    m=len(D['V']);neu=dict(POSITION=((D['V']/1000)@G2.T-tw)@Rw,NORMAL=D['N']@G2.T@Rw,TEXCOORD_0=D['UV'],COLOR_0=np.stack([np.full(m,ao),np.full(m,255),np.zeros(m),D['ID'] if stoff=='teil' else np.full(m,255)],1))
    def dazu(a,alt,ziel):
        while len(b)%4:b.append(0)
        raw=a.tobytes();j['bufferViews'].append(dict(buffer=0,byteOffset=len(b),byteLength=len(raw),target=ziel));b.extend(raw);c={k:v for k,v in alt.items() if k in('componentType','type','normalized')};c.update(bufferView=len(j['bufferViews'])-1,count=len(a) if ziel==34962 else a.size)
        if c['type']=='VEC3':c['min']=[float(x) for x in a.min(0)];c['max']=[float(x) for x in a.max(0)]
        j['accessors'].append(c);return len(j['accessors'])-1
    h=0
    for k,a in list(pr['attributes'].items()):
        F=T.feld(j,b,a);h=len(F);x=neu.get(k,np.full((m,F.shape[1]),.9985 if k=='TEXCOORD_1' else 0.));pr['attributes'][k]=dazu(np.concatenate([F,x.astype(F.dtype)]),j['accessors'][a],34962)
    I=np.r_[T.feld(j,b,pr['indices']).ravel().astype(np.int64),(D['T']+h).ravel()];a=dict(j['accessors'][pr['indices']]);t=np.uint16 if h+m<65535 else np.uint32;a['componentType']=5123 if t is np.uint16 else 5125;pr['indices']=dazu(I.astype(t),a,34963);print(knoten,stoff,'+',m,'Punkte',len(D['T']),'Dreiecke')
def staender(bike):
    """Star, Habicht: der Mittelstaender hing 16 mm unter dem Rahmen in der Luft. Zwei Laschen am Querrohr halten jetzt seine Achse"""
    from moped_kit import P,tube,ext,bolt,aim,circle
    from shapely.geometry import MultiPoint
    p=T.Z.MOP+bike+'.glb';j,b=T.lies(p);ex=j['asset'].setdefault('extras',{})
    if ex.get('vg024d'):print(bike,'Staenderlaschen gibt es schon');return
    A=np.array([-212.,196.]);Q=np.array([-226.,242.]);u=np.array(MultiPoint(np.r_[circle(11.,28,A),circle(13.,28,Q)]).convex_hull.exterior.coords)[:-1][::-1];M=np.array([[0,0,1.],[1,0,0],[0,1,0]]);l=P();t=P()
    for s in(-1,1):l.add(ext(u,-2.2,2.2,.7,k=1).xf(M,(s*54.4,0,0)),'lack');t+=bolt(8,typ='mutter').xf(aim((s,0,0)),(s*56.6,*A))
    t.add(tube([(-58,*A),(58,*A)],4.6,16),'stahl');anbauen(j,b,'frame','lack',l,205);anbauen(j,b,'frame','teil',t)
    while len(b)%4:b.append(0)
    j['buffers'][0]['byteLength']=len(b);ex['vg024d']=1;ablegen(p,j,b);print(bike,'Staenderlaschen fertig')
def bremszug(bike):
    """Star, Habicht: der vordere Bremszug hoerte vor der Ankerplatte in der Luft auf. Jetzt endet die Huelle in einer Kappe am Widerlager, der blanke Zug laeuft weiter bis zum Bolzen am Bremshebel"""
    from moped_kit import P,tube,rev,ext,aim,rrect,unit
    p=T.Z.MOP+bike+'.glb';j,b=T.lies(p);ex=j['asset'].setdefault('extras',{})
    if ex.get('vg024c'):print(bike,'Bremszug schon gemacht');return
    V3=lambda *a:np.array(a,float);E=V3(56,570,212);Z=V3(55,619,215.5);d=unit(E-V3(57.9,554.1,206.7));R=aim(d);q=P()
    q.add(rev([(3.3,-13),(4.6,-13),(5,-12.4),(5,1.6),(4.4,2.4),(1.2,2.4)],20).xf(R,E),'gelbzink')                          # Endkappe der Huelle
    q.add(rev([(3.4,-1),(6.6,-1),(6.6,3.2),(3.4,3.2)],6).xf(R,E-d*5),'gelbzink')                                         # Einstellmutter vor dem Widerlager
    q.add(ext(rrect(24,15,5)+V3(-4,0)[:2],-1.,4.,.9,k=2).xf(aim(d,(0,0,1)),E-d*10.5),'rippen')                               # Widerlager an der Ankerplatte
    q.add(tube([E,E+d*10,Z-V3(0,14,0.6),Z],1.05,10,fil=8),'stahl')
    anbauen(j,b,'bremsen__stock__v','teil',q)
    while len(b)%4:b.append(0)
    j['buffers'][0]['byteLength']=len(b);ex['vg024c']=1;ablegen(p,j,b);print(bike,'Bremszug fertig',m,'Punkte',len(D['T']),'Dreiecke')
def packen(bike):
    """wirft Datenbloecke raus, auf die nach anbauen() nichts mehr zeigt"""
    p=T.Z.MOP+bike+'.glb';j,b=T.lies(p);g=os.path.getsize(p);da=set()
    for m in j['meshes']:
        for x in m['primitives']:
            assert 'targets' not in x and 'extensions' not in x;da|={x['indices'],*x['attributes'].values()}
    assert not j.get('animations') and not j.get('skins');da=sorted(da);na={o:i for i,o in enumerate(da)};A=[j['accessors'][i] for i in da];bv=sorted({a['bufferView'] for a in A}|{x['bufferView'] for x in j.get('images',[]) if 'bufferView' in x});nv={o:i for i,o in enumerate(bv)};B=bytearray();V=[]
    for i in bv:
        v=dict(j['bufferViews'][i]);o=v.get('byteOffset',0);B+=b'\0'*(-len(B)%4);v['byteOffset']=len(B);B+=b[o:o+v['byteLength']];V.append(v)
    for a in A:a['bufferView']=nv[a['bufferView']]
    for x in j.get('images',[]):
        if 'bufferView' in x:x['bufferView']=nv[x['bufferView']]
    for m in j['meshes']:
        for x in m['primitives']:x['indices']=na[x['indices']];x['attributes']={k:na[v] for k,v in x['attributes'].items()}
    B+=b'\0'*(-len(B)%4);j['accessors']=A;j['bufferViews']=V;j['buffers'][0]['byteLength']=len(B);ablegen(p,j,B);print(bike,g,'->',os.path.getsize(p))
def ablegen(p,j,b):
    js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4);b+=b'\0'*(-len(b)%4)
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,28+len(js)+len(b))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(b),0x004E4942)+bytes(b))
    os.replace(p+'.neu',p)
def main(bike,trocken,nur=None,ab=-160,r0=-30.,rl=230.,marke='vg024'):
    p=T.Z.MOP+bike+'.glb';j,b=T.lies(p);ex=j['asset'].setdefault('extras',{})
    if ex.get(marke) and not trocken:print(bike,'schon gemacht');return
    W=T.welt(j);N={q['name']:i for i,q in enumerate(j['nodes'])}
    def netz(n):
        i=N[n];R,t=W[i]
        for pr in j['meshes'][j['nodes'][i]['mesh']]['primitives']:
            a=pr['attributes']['POSITION'];V=T.feld(j,b,a);yield a,V,T.feld(j,b,pr['indices']).reshape(-1,3).astype(int),(V@R.T+t)@G2*1000,R,t
    def schreib(a,V):
        A=j['accessors'][a];v=j['bufferViews'][A['bufferView']];assert A['componentType']==5126 and v.get('byteStride',12)==12;o=v.get('byteOffset',0)+A.get('byteOffset',0);raw=V.astype('<f4').tobytes();b[o:o+len(raw)]=raw;A['min']=[float(x) for x in V.min(0)];A['max']=[float(x) for x in V.max(0)]
    H=[]
    for n in HIN:
        if n in N and 'mesh' in j['nodes'][N[n]]:
            for a,V,F,X,R,t in netz(n):D=X[F];c=D.mean(1);D=D[(c[:,1]<40)&(c[:,1]>-900)&(c[:,2]<420)&(c[:,2]>90)&(abs(c[:,0])>40)&(abs(c[:,0])<290)];H+= [dicht(D)] if len(D) else []
    H=np.concatenate(H);g=0
    for n in sorted(N):
        if not n.startswith('auspuff__') or n.count('__')>1 or n in('auspuff__stock','auspuff__leer') or nur and n!=nur or 'mesh' not in j['nodes'][N[n]]:continue
        M=list(netz(n));C=np.concatenate([dicht(X[F],9.) for _,_,F,X,_,_ in M]);s=np.sign(C[:,0].mean());Q=[]
        for y in range(-900,-20,12):
            q=C[abs(C[:,1]-y)<8][:,[0,2]]
            if len(q)<30:continue
            lo,hi=q.min(0),q.max(0);r=(hi-lo)/2;Q.append((y,*(lo+hi)/2,r[0],r[1]))
        Q=np.array(Q);ok=abs(Q[:,3]-Q[:,4])<3.;S=Q[ok]                                       # saubere Rohrquerschnitte; wo der Halter ansetzt, wird zwischen den Nachbarn gemittelt
        if len(S)<4:continue
        S=S[np.argsort(S[:,0])];y=np.arange(S[0,0],S[-1,0]+1,8.);cx,cz,r=[np.interp(y,S[:,0],S[:,k]) for k in(1,2,3)];ramp=lambda y:(lambda t:t*t*(3-2*t))(np.clip((r0-y)/rl,0,1))
        tr=[]
        for a,cxx,czz,rr in zip(y,cx,cz,r):
            q=H[abs(H[:,1]-a)<5];q=q[(abs(q[:,0]-cxx)<rr+40)&(abs(q[:,2]-czz)<rr+40)];tr.append(q[:,[0,2]])
        def tief(dx,dz):
            m=99.
            for a,cxx,czz,rr,q in zip(y,cx,cz,r,tr):
                if len(q) and a<ab:w=ramp(a);m=min(m,float((np.hypot(q[:,0]-cxx-s*dx*w,q[:,1]-czz+dz*w)-rr).min()))
            return m
        t0=tief(0,0)
        if t0>-1.5:continue
        best=None
        for dx in range(0,22,3):
            for dz in range(0,22,3):
                k=tief(dx,dz);kost=np.hypot(dx,dz*1.2)
                if k>=2.5 and(best is None or kost<best[0]):best=(kost,dx,dz,k)
        if best is None:
            for dx in range(0,22,3):
                for dz in range(0,22,3):
                    k=tief(dx,dz);kost=np.hypot(dx,dz*1.2)-k*3
                    if best is None or kost<best[0]:best=(kost,dx,dz,k)
        _,dx,dz,k=best;print(bike,n,'steckte %.0f mm tief, jetzt %.1f mm Luft: %d aussen, %d tiefer'%(-t0,k,dx,dz));g+=1
        for a,V,F,X,R,t in M:
            c=np.stack([np.interp(X[:,1],y,cx),np.interp(X[:,1],y,cz)],1);d=X[:,[0,2]]-c;rho=np.hypot(d[:,0],d[:,1])-np.interp(X[:,1],y,r)-4.;f=np.where(X[:,2]>c[:,1],np.clip(1-rho/42.,0,1),1.)*ramp(X[:,1]);X=X.copy();X[:,0]+=s*dx*f;X[:,2]-=dz*f
            if not trocken:schreib(a,((X/1000)@G2.T-t)@R)
    if trocken:return
    ex[marke]=1;ablegen(p,j,b);print(p,os.path.getsize(p))
if __name__=='__main__':
    for b in [a for a in sys.argv[1:] if a[0]!='-']:platte() if b=='platte' else [bremszug(q) for q in('star','habicht')] if b=='bremszug' else [staender(q) for q in('star','habicht')] if b=='staender' else [main(q,'--trocken' in sys.argv,'auspuff__kurz',-85,-30.,70.,'vg024e') for q in('star','habicht')] if b=='kurz' else [packen(q) for q in('star','habicht')] if b=='packen' else main(b,'--trocken' in sys.argv)
