#!/usr/bin/env python3
"""Hoehe der fertigen Bodennetze (boden/mesh/t_*.bin: Rasen, Asphalt, Pflaster) auf 25 cm genau. Laternen, Schilder und Zaeune stehen darauf.
Das Hoehenraster (1 m) weicht am Strassenrand und an Boeschungen bis zu 40 cm ab, danach gestellte Masten und Zaeune schwebten (27.12.: 74 von 909 Laternen).
Netz(ordner boden).hoehe(x, z, sonst): tiefster Punkt im Umkreis von 12 cm, so steckt ein Fuss hoechstens im Boden und haengt nie darueber; ohne Netz gilt sonst.
Auf GitHub liegen beim Setzen der Laternen nur noch die Felder (fields.npz), nicht die Netze: tools/gras_hoehe.py legt darum mit feld() den Abstand zum Hoehenraster dazu (D, Zentimeter, -128 = nichts)."""
import os,json,numpy as np
from numba import njit
Q=4;N=128*Q
@njit(cache=False)
def _ras(V,I,x0,z0,n,o):
    for a in range(len(I)//3):
        i,j,k=I[3*a],I[3*a+1],I[3*a+2];ax=(V[i,0]-x0)*4-.5;az=(V[i,2]-z0)*4-.5;bx=(V[j,0]-x0)*4-.5;bz=(V[j,2]-z0)*4-.5;cx=(V[k,0]-x0)*4-.5;cz=(V[k,2]-z0)*4-.5;d=(bx-ax)*(cz-az)-(cx-ax)*(bz-az)
        if abs(d)<1e-7:continue
        for q in range(max(0,int(np.ceil(min(az,bz,cz)-1e-6))),min(n-1,int(np.floor(max(az,bz,cz)+1e-6)))+1):
            for p in range(max(0,int(np.ceil(min(ax,bx,cx)-1e-6))),min(n-1,int(np.floor(max(ax,bx,cx)+1e-6)))+1):
                u=((p-ax)*(cz-az)-(cx-ax)*(q-az))/d;v=((bx-ax)*(q-az)-(p-ax)*(bz-az))/d
                if u>=-1e-4 and v>=-1e-4 and u+v<=1.0002:
                    y=V[i,1]*(1-u-v)+V[j,1]*u+V[k,1]*v
                    if not (o[q,p]>y):o[q,p]=y          # Schuerzen am Kachelrand liegen tiefer
def raster(T,c,r):
    """Hoehenraster (1 m) auf die 25-cm-Punkte der Kachel gerechnet, wie hoehe() in bake_props.py"""
    H,W=T.shape;u=np.clip(c*128+(np.arange(N)+.5)/Q-.5,0,W-1.001);v=np.clip(r*128+(np.arange(N)+.5)/Q-.5,0,H-1.001);i,j=u.astype(int),v.astype(int);a,b=(u-i)[None],(v-j)[:,None]
    return ((T[j][:,i]*(1-a)+T[j][:,i+1]*a)*(1-b)+(T[j+1][:,i]*(1-a)+T[j+1][:,i+1]*a)*b).astype(np.float32)
def feld(ordner,T):
    H,W=T.shape;D=np.full((H*Q,W*Q),-128,np.int8);n=Netz(ordner,W,H)
    for r in range(H//128):
        for c in range(W//128):
            k=n.kachel(c,r);n.K.clear()
            if k is not None:e=(k-raster(T,c,r))*100;ok=np.isfinite(e)&(np.abs(e)<126);D[r*N:r*N+N,c*N:c*N+N]=np.where(ok,np.round(np.where(ok,e,0)),-128).astype(np.int8)
    return D
class Netz:
    def __init__(s,ordner,W=3072,H=4096,T=None,D=None):s.o,s.W,s.H,s.T,s.D,s.K=ordner+'/mesh/',W,H,T,D,{}
    def kachel(s,c,r):
        if (c,r) not in s.K and s.D is not None:
            d=s.D[r*N:r*N+N,c*N:c*N+N];s.K[c,r]=np.where(d==-128,np.nan,raster(s.T,c,r)+d*np.float32(.01)) if d.shape==(N,N) else None
        if (c,r) not in s.K:
            f=f'{s.o}t_{c}_{r}.bin';o=None
            if os.path.exists(f):
                b=open(f,'rb').read();n=int(np.frombuffer(b,'<u4',1)[0]);h=json.loads(b[4:4+n]);D=memoryview(b)[4+n:];o=np.full((N,N),np.nan,np.float32)
                for g in h['surf']:
                    if g['id'] in(0,1,2):a=g['a'];_ras(np.frombuffer(D,'<f4',a[0][1]//4,a[0][0]).reshape(-1,3).astype(np.float64),np.frombuffer(D,'<i4',a[-1][1]//4,a[-1][0]),-s.W/2+c*128.,-s.H/2+r*128.,N,o)
            s.K[c,r]=o
        return s.K[c,r]
    def hoehe(s,x,z,sonst):
        u,v=(x+s.W/2)*Q,(z+s.H/2)*Q;w=np.inf
        for a in(u-.5,u+.5):
            for b in(v-.5,v+.5):
                i,j=int(np.floor(a)),int(np.floor(b));k=s.kachel(i//N,j//N)
                if k is not None and np.isfinite(k[j%N,i%N]):w=min(w,float(k[j%N,i%N]))
        return w if abs(w-sonst)<1.5 else sonst          # Bruecken und Loecher: Raster gilt
