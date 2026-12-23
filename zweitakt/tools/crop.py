import sys
from PIL import Image
X0,Y0=488400,5404700
def crop(e,n,r,out,px=1000):
    im=Image.new('RGB',(r*8,r*8))
    for i in range(6):
        for j in range(8):
            l=(X0+i*512-(e-r))*4;t=((n+r)-(Y0+j*512+512))*4
            if l<r*8 and t<r*8 and l+2048>0 and t+2048>0: im.paste(Image.open(f'dop/t_{i}_{j}.jpg'),(int(l),int(t)))
    im.resize((px,px),Image.LANCZOS).save(out)
if __name__=='__main__': a=sys.argv;crop(float(a[1]),float(a[2]),int(a[3]),a[4])
