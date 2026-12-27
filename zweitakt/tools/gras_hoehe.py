#!/usr/bin/env python3
"""Hoehe, auf der das Gras wirklich steht: aus den fertigen Bodennetzen (mesh/t_*.bin) auf 1 m gerastert, daneben 3 m weitergezogen.
Das Gelaende-Netz weicht vom Hoehenraster um bis zu 20 cm ab, Inseln und Beete liegen 10 cm hoeher. Ohne das hier stecken kurze Halme im Boden (8 % ganz) oder schweben.
grashoehe(ordner boden, T) -> Feld 4096 x 3072 oder None, wenn die Netze fehlen.   Aufruf als Programm (tools/ci_backen.sh): gras_hoehe.py <rohordner>  schreibt boden/fields.npz mit T, G und D (genaue Hoehe fuer Laternen und Zaeune, tools/ground_netz.py)."""
import sys,os,glob,re,json,numpy as np
from numba import njit
@njit(cache=False)
def _ras(V,I,x0,z0,n,o):
    for a in range(len(I)//3):
        i,j,k=I[3*a],I[3*a+1],I[3*a+2];ax=V[i,0]-x0-.5;az=V[i,2]-z0-.5;bx=V[j,0]-x0-.5;bz=V[j,2]-z0-.5;cx=V[k,0]-x0-.5;cz=V[k,2]-z0-.5;d=(bx-ax)*(cz-az)-(cx-ax)*(bz-az)
        if abs(d)<1e-6:continue
        for q in range(max(0,int(np.ceil(min(az,bz,cz)-1e-6))),min(n-1,int(np.floor(max(az,bz,cz)+1e-6)))+1):
            for p in range(max(0,int(np.ceil(min(ax,bx,cx)-1e-6))),min(n-1,int(np.floor(max(ax,bx,cx)+1e-6)))+1):
                u=((p-ax)*(cz-az)-(cx-ax)*(q-az))/d;v=((bx-ax)*(q-az)-(p-ax)*(bz-az))/d
                if u>=-1e-4 and v>=-1e-4 and u+v<=1.0002:
                    y=V[i,1]*(1-u-v)+V[j,1]*u+V[k,1]*v
                    if not (o[q,p]>y):o[q,p]=y          # Schuerzen am Kachelrand liegen tiefer
def grashoehe(boden,T):
    import scipy.ndimage as nd
    F=sorted(glob.glob(boden+'/mesh/t_*.bin'));H,W=T.shape
    if len(F)<300 and not os.environ.get('GRAS_TEIL'):return None          # Netze fehlen oder werden gerade gerechnet
    G=np.full((H,W),np.nan,np.float32)
    for f in F:
        c,r=map(int,re.findall(r'\d+',os.path.basename(f)));b=open(f,'rb').read();n=int(np.frombuffer(b,'<u4',1)[0]);h=json.loads(b[4:4+n]);D=memoryview(b)[4+n:];g=[s for s in h['surf'] if s['id']==0]
        if not g:continue
        a=g[0]['a'];V=np.frombuffer(D,'<f4',a[0][1]//4,a[0][0]).reshape(-1,3).astype(np.float64);I=np.frombuffer(D,'<i4',a[-1][1]//4,a[-1][0]);o=np.full((128,128),np.nan);_ras(V,I,-W/2+c*128.,-H/2+r*128.,128,o);G[r*128:r*128+128,c*128:c*128+128]=o
    ok=np.isfinite(G);ok&=np.abs(np.where(ok,G,T)-T)<1.2;d,ix=nd.distance_transform_edt(~ok,return_indices=True);dy=np.where(ok,G-T,0.);return (T+np.where(d<3.5,dy[ix[0],ix[1]],0.)).astype(np.float32)
if __name__=='__main__':
    b=sys.argv[1]+'/boden/';T=np.load(b+'f/T.npy').astype(np.float32);G=grashoehe(b,T)
    if G is None:print('gras_hoehe: Bodennetze fehlen, Gras nimmt das Hoehenraster');np.savez(b+'fields.npz',T=T)
    else:
        sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));from ground_netz import feld
        np.savez_compressed(b+'fields.npz',T=T,G=G,D=feld(b,T));print('gras_hoehe: Abweichung vom Raster 5/50/95 %%: %s m'%np.percentile(G-T,[5,50,95]).round(3))
