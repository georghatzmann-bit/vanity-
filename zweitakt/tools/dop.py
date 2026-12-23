import urllib.request,concurrent.futures as cf,os
X0,Y0,W,H=488400,5404700,3072,4096
def g(a):
    i,j=a;f=f'dop/t_{i}_{j}.jpg'
    if os.path.exists(f) and os.path.getsize(f)>50000: return
    b=(X0+i*512,Y0+j*512,X0+i*512+512,Y0+j*512+512)
    u='https://owsproxy.lgl-bw.de/owsproxy/ows/WMS_LGL-BW_ATKIS_DOP_20_C?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&LAYERS=IMAGES_DOP_20_RGB&STYLES=&CRS=EPSG:25832&BBOX=%d,%d,%d,%d&WIDTH=2048&HEIGHT=2048&FORMAT=image/jpeg'%b
    for k in range(4):
        try:
            d=urllib.request.urlopen(u,timeout=120).read()
            if d[:2]==b'\xff\xd8': open(f,'wb').write(d);return
            print(d[:300])
        except Exception as e: print(a,e)
with cf.ThreadPoolExecutor(4) as p: list(p.map(g,[(i,j) for i in range(6) for j in range(8)]))
