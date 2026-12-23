import zipfile,glob,io,numpy as np,tifffile,re
X0,Y0,W,H=488400,5404700,3072,4096   # west,south,size (m)
def load(kind):
    A=np.full((H,W),np.nan,np.float32) # row0 = NORTH
    for f in sorted(glob.glob('lgl/%s_*.zip'%kind)):
        z=zipfile.ZipFile(f)
        for n in z.namelist():
            m=re.search(r'_32_(\d+)_(\d+)_1_',n)
            if not m or not n.endswith(('.xyz','.tif')): continue
            e,no=int(m[1])*1000,int(m[2])*1000
            if e+1000<=X0 or e>=X0+W or no+1000<=Y0 or no>=Y0+H: continue
            b=z.read(n)
            if n.endswith('.tif'): t=tifffile.imread(io.BytesIO(b)).astype(np.float32)
            else:
                d=np.array(b.split(),dtype=np.float64).reshape(-1,3)
                t=np.full((1000,1000),np.nan,np.float32)
                c=np.floor(d[:,0]-e).astype(int);r=999-np.floor(d[:,1]-no).astype(int)
                t[r,c]=d[:,2]
            if t.shape!=(1000,1000): print(n,t.shape); 
            r0=(Y0+H)-(no+1000);c0=e-X0
            rs,cs=max(0,r0),max(0,c0);re_,ce=min(H,r0+1000),min(W,c0+1000)
            A[rs:re_,cs:ce]=t[rs-r0:re_-r0,cs-c0:ce-c0]
    print(kind,np.isnan(A).sum(),np.nanmin(A),np.nanmax(A)); return A
if __name__=='__main__':
    np.save('out/dgm.npy',load('dgm1'));np.save('out/dom.npy',load('dom1'))
