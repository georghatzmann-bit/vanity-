"""Yamaha R125: UV2 fuer ganze Lackdekore. Ab Werk lag nur das Schriftfeld der Flanke (y 150..700, z 555..760) und das Zeichen links an der Nase im Dekorbild, alles andere auf EINEM Punkt.
Hier bekommt der uebrige Lack eigene Felder an freien Stellen des Bildes (Ansicht von der Seite, beide Seiten teilen sich ein Feld); was vorher dort zu sehen war, wird mit hinuebergezeichnet.
Einmal nach jedem neuen Bau von r125.glb laufen lassen:  python3 blender/moped_r125_uv.py   (steht der Vermerk schon im GLB, passiert nichts)"""
import json,struct,os,sys,numpy as np
from PIL import Image
MO=os.path.dirname(os.path.abspath(__file__))+'/../game/assets/models/mopeds/'
# Feld im Bild (u0,v0,u1,v1), Ausschnitt am Moped (y hinten, y vorn, z oben, z unten), quer = y laeuft senkrecht im Bild
FELD=dict(frame=((.832,.012,.996,.228),(-225,315,980,690),1),heck_serie=((.832,.242,.996,.462),(-855,-368,964,744),1),nase_serie=((.832,.476,.996,.732),(362,780,1086,706),1),seiten_serie=((.662,.748,.946,.944),(-155,756,840,180),0))
def lage(k,y,z):
    (u0,v0,u1,v1),(y0,y1,z0,z1),q=FELD[k];a,b=(y-y0)/(y1-y0),(z0-z)/(z0-z1);a,b=(b,a) if q else (a,b);return np.stack([u0+a*(u1-u0),v0+b*(v1-v0)],-1)
class Glb:
    def __init__(s,p):
        f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];s.j=json.loads(f[20:20+n]);s.b=bytearray(f[28+n:]);s.ort={}
        def welt(i,o=np.zeros(3)):
            q=s.j['nodes'][i];o=o+np.array(q.get('translation',(0,0,0)));s.ort[q['name']]=(i,o)
            for c in q.get('children',[]):welt(c,o)
        for r in s.j['scenes'][0]['nodes']:welt(r)
    T={5126:np.float32,5123:np.uint16,5125:np.uint32,5121:np.uint8,5120:np.int8,5122:np.int16};N={'VEC2':2,'SCALAR':1,'VEC3':3,'VEC4':4}
    def acc(s,i):
        a=s.j['accessors'][i];v=s.j['bufferViews'][a['bufferView']];c=s.N[a['type']];d=np.dtype(s.T[a['componentType']]);o=v.get('byteOffset',0)+a.get('byteOffset',0);st=v.get('byteStride',0) or c*d.itemsize
        return np.ndarray((a['count'],c),d,bytes(s.b),o,(st,d.itemsize)).copy()
    def neu(s,A,wie,ziel):
        """haengt ein Feld an und gibt die Nummer des neuen accessors zurueck"""
        while len(s.b)%4:s.b.append(0)
        a=dict(s.j['accessors'][wie]);a.pop('byteOffset',None);A=np.asarray(A,s.T[a['componentType']]);v=dict(buffer=0,byteOffset=len(s.b),byteLength=A.nbytes,target=ziel);s.b+=A.tobytes();s.j['bufferViews'].append(v);a.update(bufferView=len(s.j['bufferViews'])-1,count=len(A))
        if 'min' in a:a['min'],a['max']=[float(q) for q in A.min(0)],[float(q) for q in A.max(0)]
        s.j['accessors'].append(a);return len(s.j['accessors'])-1
    def prims(s,k,m='lack'):
        i,o=s.ort[k];return [(p,o) for p in s.j['meshes'][s.j['nodes'][i]['mesh']]['primitives'] if s.j['materials'][p['material']]['name']==m]
    def schreib(s,p):
        while len(s.b)%4:s.b.append(0)
        s.j['buffers'][0]['byteLength']=len(s.b);t=json.dumps(s.j,separators=(',',':')).encode();t+=b' '*(-len(t)%4)
        with open(p+'.neu','wb') as f:f.write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(s.b))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(s.b),b'BIN\0')+bytes(s.b))
        os.replace(p+'.neu',p)
def raster(U,W,H,tu):
    """ruft tu(Zeilen, Spalten, Gewichte) je Dreieck; U in Bildpunkten, 1,5 Punkte Rand"""
    for k,u in enumerate(U):
        D=np.c_[u[1]-u[0],u[2]-u[0]]
        if abs(np.linalg.det(D))<1e-6:continue
        x0,y0=np.floor(u.min(0)-1.5).astype(int).clip(0);x1,y1=min(int(np.ceil(u[:,0].max()+1.5)),W-1),min(int(np.ceil(u[:,1].max()+1.5)),H-1)
        if x1<=x0 or y1<=y0:continue
        A,E=np.meshgrid(np.arange(x0,x1)+.5,np.arange(y0,y1)+.5);s=np.stack([A-u[0,0],E-u[0,1]],-1)@np.linalg.inv(D).T;l=np.stack([1-s.sum(-1),s[...,0],s[...,1]],-1);h=np.abs(np.linalg.inv(D)).sum()*1.5;q=(l>-min(h,.6)).all(-1)
        if q.any():a,b=np.nonzero(q);tu(k,a+y0,b+x0,l[a,b])
if __name__=='__main__':
    g=Glb(MO+'r125.glb')
    if g.j['asset'].get('extras',{}).get('uv2'):print('schon erledigt');sys.exit()
    im=Image.open(MO+'tex/dekor_r125.png').convert('RGBA');A=np.asarray(im).copy();H,W=A.shape[:2];alt=A.copy();stand=np.full((H,W),-1e9)
    for k in FELD:
        for p,o in g.prims(k):
            at=p['attributes'];U=g.acc(at['TEXCOORD_1']).astype(float);V=(g.acc(at['POSITION'])+o)*1000;T=g.acc(p['indices']).reshape(-1,3).astype(int);x,y,z=V[:,0],-V[:,2],V[:,1];t=T
            if k=='seiten_serie':bleibt=((U[t][...,0]>.004)&(U[t][...,0]<.655)&(z[t]>556)&(z[t]<759.5)).all(1)
            elif k=='nase_serie':bleibt=((x[t]<-91)&(x[t]>-214)&(z[t]>791)&(z[t]<899)).all(1)
            else:bleibt=np.zeros(len(t),bool)
            neu=lage(k,y,z);n=len(V);frei=np.unique(t[~bleibt]);um=np.full(n,-1);um[frei]=n+np.arange(len(frei));T2=np.where(bleibt[:,None],t,um[t]);px=neu*[W,H];tr=t[~bleibt];aussen=np.abs(V[tr].mean(1)[:,0])
            def tu(i,a,b,l):
                q=(U[tr[i]][None]*l[...,None]).sum(1);c=alt[(q[:,1]*H).astype(int).clip(0,H-1),(q[:,0]*W).astype(int).clip(0,W-1)];w=aussen[i]*np.ones(len(a))-(0 if V[tr[i]][:,0].mean()>0 else .01);v=w>stand[a,b];A[a[v],b[v]]=c[v];stand[a[v],b[v]]=w[v]
            raster(px[tr],W,H,tu)
            genutzt=np.unique(T2);karte=np.zeros(n+len(frei),int);karte[genutzt]=np.arange(len(genutzt));her=np.r_[np.arange(n),frei][genutzt];UU=np.concatenate([U,neu[frei]])[genutzt]
            for name in list(at):at[name]=g.neu(UU if name=='TEXCOORD_1' else g.acc(at[name])[her],at[name],34962)
            I=g.j['accessors'][p['indices']];I['componentType']=5125 if len(genutzt)>65000 else I['componentType'];p['indices']=g.neu(karte[T2].reshape(-1,1),p['indices'],34963);print(k,'Dreiecke',len(t),'neu gelegt',int((~bleibt).sum()),'Punkte',n,'->',len(genutzt))
    g.j['asset']['extras']=dict(uv2='ganzer Lack');g.schreib(MO+'r125.glb');q=MO+'tex/dekor_r125.png';Image.fromarray(A).save(q+'.neu','PNG',optimize=True);os.replace(q+'.neu',q);print(os.path.getsize(q))
