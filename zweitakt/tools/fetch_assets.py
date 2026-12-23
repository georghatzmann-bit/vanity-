#!/usr/bin/env python3
"""Laedt CC0-Texturen/-Modelle/-HDRIs von polyhaven.com. Aufruf:
  fetch_assets.py tex asphalt_02 grass_ground --res 2k      -> game/assets/textures/ph/<name>/{diff,nor_gl,arm}.jpg
  fetch_assets.py model street_lamp_01 --res 1k             -> $PH_MODELS/<name>/ (blend/gltf + Texturen, NICHT im Spielordner)
  fetch_assets.py hdri kloofendal_48d_partly_cloudy_puresky --res 4k"""
import sys,os,json,urllib.request,concurrent.futures as cf
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHM=os.environ.get('PH_MODELS','/tmp/claude-0/s/774785565310/scratchpad/ph_models')
UA={'User-Agent':'game-asset-builder/1.0'}
def j(u):return json.load(urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=60))
def dl(u,f):
    if os.path.exists(f) and os.path.getsize(f)>0:return f
    os.makedirs(os.path.dirname(f),exist_ok=True)
    for k in range(4):
        try:
            b=urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=180).read();open(f+'.part','wb').write(b);os.replace(f+'.part',f);return f
        except Exception as e:err=e
    raise err
def main():
    a=sys.argv[1:];res='2k'
    if '--res' in a:i=a.index('--res');res=a[i+1];del a[i:i+2]
    kind,names=a[0],a[1:];jobs=[]
    for n in names:
        F=j('https://api.polyhaven.com/files/'+n)
        if kind=='tex':
            for k,o in(('Diffuse','diff'),('nor_gl','nor_gl'),('arm','arm'),('Displacement','disp')):
                if k in F and res in F[k]:
                    e=F[k][res];x='jpg' if 'jpg' in e else 'png';jobs.append((e[x]['url'],f'{R}/game/assets/textures/ph/{n}/{o}.{x}'))
        elif kind=='model':
            e=F['gltf'].get(res) or list(F['gltf'].values())[0];e=e['gltf'];jobs.append((e['url'],f'{PHM}/{n}/{n}.gltf'))
            for p,q in e.get('include',{}).items():jobs.append((q['url'],f'{PHM}/{n}/{p}'))
        else:jobs.append((F['hdri'][res]['hdr']['url'],f'{R}/game/assets/textures/hdri/{n}.hdr'))
    with cf.ThreadPoolExecutor(6) as p:
        for f in p.map(lambda t:dl(*t),jobs):print(os.path.getsize(f)//1024,'KB',f)
main()
