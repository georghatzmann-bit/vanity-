#!/usr/bin/env python3
"""Fussgaenger fuer die Stadt: 12 frei erfundene Erwachsene aus CC0-Rohdaten (MakeHuman: Koerper, Haut, Kleidung, Schuhe, Haare).
Aufruf: python3 blender/passanten.py [name ...]      (braucht $ZT_FIG/dl, siehe FIGUREN_BAUEN.md; ca. 6 s je Person)
Ergebnis: game/assets/models/leute/leute.json + leute.bin (Netze in 2 Stufen, Bewegungen als Knochenbilder) + <name>.png (Farbblatt 2048x1024)
Bewegungen: gehen, stehen, handy, rennen, sprung, schimpfen, reden. Alle selbst gerechnet (Gangkurven), Fuesse stehen fest auf dem Boden."""
import os,sys,glob,json
import re,zlib
import numpy as np
from PIL import Image,ImageFilter
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import figuren_koerper as KO
AUS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/leute/')
SYS=next(p for p in (KO.DL+'/makehuman_system_assets',KO.DL+'/x/makehuman_system_assets') if os.path.isdir(p))
ALT=lambda g,a,w=1.:{f'macrodetails/caucasian-{g}-{a}':w,f'macrodetails/caucasian-{g}-young':-w}
VOLK=lambda g,v:{f'macrodetails/{v}-{g}-young':1.,f'macrodetails/caucasian-{g}-young':-1.}
M=dict(gender='male',height=1.79,muscle=.5,weight=.52,ideal=.5,details={});F=dict(gender='female',height=1.67,muscle=.45,weight=.48,ideal=.55,cup='averagecup',details={})
# name: Koerper, Haut, Kleidung (None = genaeht, siehe leute_naehen.py), Schuhe, Haare, Haarfarbe (Farbe in linear, hell), Kleiderfarbe (Farbton oben oder None)
DE=lambda **k:{a.replace('__','/').replace('_','-'):w for a,w in k.items()}
def mi(*d):
    o={}
    for x in d:
        for k,w in x.items():o[k]=o.get(k,0)+w
    return o
AUG=lambda a=.35,b=.15:{**KO.beide('height2-decr',a),**KO.beide('bag-incr',b)}                      # Lider etwas tiefer: sonst starren alle
LEUTE=dict(
 parka=(dict(M,weight=.62,details=mi(ALT('male','old',.35),AUG(.4,.3),DE(head__head_square=.3,nose__nose_hump_incr=.25))),'middleage_caucasian_male','male_casualsuit05','shoes01','short02',(.115,.070,.042),None),
 jeans=(dict(M,height=1.84,details=mi(AUG(),DE(head__head_oval=.35,chin__chin_height_incr=.2))),'young_caucasian_male',None,'shoes04','short04',(.150,.090,.045),None),
 pulli=(dict(M,height=1.76,muscle=.6,details=mi(AUG(.3),DE(head__head_rectangular=.35,nose__nose_scale_horiz_incr=.25))),'young_caucasian_male2',None,'shoes05','short01',(.060,.036,.022),None),
 opa=(dict(M,height=1.72,weight=.70,muscle=.35,details=mi(ALT('male','old'),AUG(.45,.5))),'old_caucasian_male',None,'shoes01','short03',(.27,.26,.245),None),
 latzhose=(dict(M,height=1.80,weight=.60,muscle=.66,details=mi(ALT('male','old',.2),AUG(.35,.2),DE(head__head_square=.5,chin__chin_width_incr=.4))),'middleage_caucasian_male','male_worksuit01','shoes03','short01',(.085,.050,.028),None),
 anzug=(dict(M,height=1.82,weight=.50,details=mi(ALT('male','old',.3),AUG(.3,.25),DE(head__head_oval=.4,nose__nose_scale_vert_incr=.25))),'middleage_caucasian_male','male_elegantsuit01','shoes04','short02',(.045,.030,.020),None),
 shirt=(dict(M,height=1.81,muscle=.62,details=mi(VOLK('male','african'),AUG(.2))),'young_african_male','male_casualsuit06','shoes05','kurz',(.016,.012,.010),None),
 studentin=(dict(F,height=1.69,details=mi(AUG(.2,0),DE(head__head_oval=.35,nose__nose_scale_horiz_decr=.2))),'young_caucasian_female',None,'shoes06','ponytail01',(.260,.150,.070),None),
 buero=(dict(F,height=1.70,details=mi(ALT('female','old',.25),AUG(.3,.15),DE(head__head_oval=.3))),'middleage_caucasian_female','female_elegantsuit01','shoes04','toigo_curled_under_bob',(.095,.050,.026),None),
 oma=(dict(F,height=1.60,weight=.68,muscle=.3,details=mi(ALT('female','old'),AUG(.4,.5))),'old_caucasian_female',None,'shoes03','toigo_inverted_bob',(.30,.29,.28),None),
 laeuferin=(dict(F,height=1.68,muscle=.62,weight=.42,details=mi(AUG(.2,0),DE(head__head_oval=.2))),'young_caucasian_female2',None,'shoes05','ponytail01',(.200,.105,.048),None),
 kundin=(dict(F,height=1.63,details=mi(VOLK('female','asian'),AUG(.1,0))),'young_asian_female',None,'shoes02','long01',(.022,.015,.012),None),
 handwerker=(dict(M,height=1.78,weight=.64,muscle=.68,details=mi(ALT('male','old',.25),AUG(.35,.3),DE(head__head_round=.3,nose__nose_scale_horiz_incr=.4))),'middleage_caucasian_male',None,'shoes03','short04',(.120,.060,.028),None),
 stepp=(dict(M,height=1.86,weight=.55,details=mi(ALT('male','old',.45),AUG(.35,.35),DE(head__head_rectangular=.4,nose__nose_hump_incr=.3))),'middleage_caucasian_male',None,'shoes01','kurz',(.120,.105,.090),None),
 cargo=(dict(M,height=1.79,weight=.44,details=mi(AUG(.35,.1),DE(head__head_triangular=.25,nose__nose_point_down=.2))),'young_caucasian_male',None,'shoes05','kurz',(.160,.095,.050),None),
 bomber=(dict(M,height=1.83,muscle=.66,details=mi(VOLK('male','african'),AUG(.25,.1),DE(head__head_oval=.3))),'middleage_african_male',None,'shoes05','kurz',(.014,.011,.010),None),
 wanderin=(dict(F,height=1.71,weight=.52,details=mi(ALT('female','old',.55),AUG(.35,.35),DE(head__head_rectangular=.2))),'middleage_caucasian_female',None,'shoes03','toigo_blunt_bob',(.150,.118,.088),None),
 mutter=(dict(F,height=1.66,weight=.60,details=mi(ALT('female','old',.15),AUG(.25,.15),DE(head__head_round=.3))),'middleage_caucasian_female',None,'shoes06','rehmanpolanski_hair_bun_brown',(.140,.075,.038),None),
 dicker=(dict(M,height=1.77,weight=.92,muscle=.42,details=mi(ALT('male','old',.2),AUG(.3,.25),DE(head__head_round=.5))),'middleage_caucasian_male',None,'shoes05','short04',(.100,.060,.036),None))
KN=['pelvis','spine_01','spine_02','spine_03','neck_01','head','clavicle_l','upperarm_l','lowerarm_l','hand_l','clavicle_r','upperarm_r','lowerarm_r','hand_r','thigh_l','calf_l','foot_l','ball_l','thigh_r','calf_r','foot_r','ball_r','geraet']
ELT=[-1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,16,0,18,19,20,13];BI={k:i for i,k in enumerate(KN)}
G=lambda p:np.stack([p[...,0],p[...,2],-p[...,1]],-1)            # Blender -> Godot (x rechts, y hoch, -z vorn)

# ================================================================ Netz
def lies_weg(mhclo):
    o=set();an=False
    for l in open(mhclo,errors='ignore'):
        a=l.split()
        if a and a[0]=='delete_verts':an=True;a=a[1:]
        elif an and a and not(a[0][0].isdigit()):break
        if an:
            i=0
            while i<len(a):
                if i+2<len(a) and a[i+1]=='-':o.update(range(int(a[i]),int(a[i+2])+1));i+=3
                else:o.add(int(a[i]));i+=1
    return o
def glatt(mhclo):
    """manche Dateien haben zwischen 'verts' und den Zahlen noch andere Zeilen: umsortierte Abschrift anlegen"""
    import tempfile
    L=open(mhclo,errors='ignore').read().split('\n');i=next(k for k,l in enumerate(L) if l.startswith('verts'));zahl=lambda l:l.strip()[:1] in '-0123456789' and l.strip()!=''
    if zahl(L[i+1]):return mhclo
    k=i+1
    while not zahl(L[k]):k+=1
    d=tempfile.mkdtemp();q=os.path.dirname(mhclo)
    for f in glob.glob(q+'/*.obj'):os.symlink(f,d+'/'+os.path.basename(f))
    open(d+'/'+os.path.basename(mhclo),'w').write('\n'.join(L[:i]+L[i+1:k]+[L[i]]+L[k:]));return d+'/'+os.path.basename(mhclo)
def dreiecke(f,ft):
    A,B=[],[]
    for p,q in zip(f,ft):
        for k in range(1,len(p)-1):A.append((p[0],p[k],p[k+1]));B.append((q[0],q[k],q[k+1]))
    return np.array(A),np.array(B)
def verkleinern(V,T,UV,W,ziel,rand=False):
    """Teil auf ziel Dreiecke bringen (Blender-Decimate, UV bleiben) -> V,T,UV je Ecke,W. rand: offene Kanten bleiben, wie sie sind (sonst klafft es zum Nachbarteil), ebenso die Naht vorn in der Mitte (sonst zittert der Reissverschluss)"""
    import bpy
    if ziel>=len(T):return V,T,UV,W
    me=bpy.data.meshes.new('t');me.from_pydata(V.tolist(),[],T.tolist());u=me.uv_layers.new(name='u');u.data.foreach_set('uv',UV.reshape(-1,2).astype('f').ravel());ob=bpy.data.objects.new('t',me);bpy.context.scene.collection.objects.link(ob)
    m=ob.modifiers.new('d','DECIMATE');m.ratio=ziel/len(T);m.use_collapse_triangulate=True
    if rand:
        e,c=np.unique(np.sort(np.r_[T[:,:2],T[:,1:],T[:,[2,0]]],1),axis=0,return_counts=True);g=ob.vertex_groups.new(name='innen');fest=np.unique(e[c==1]);g_=T.ravel();u_=UV.reshape(-1,2);lo=np.full((len(V),2),9.);hi=-lo;np.minimum.at(lo,g_,u_);np.maximum.at(hi,g_,u_);fest=np.union1d(fest,np.where(((hi-lo).max(1)>.01)&(np.abs(V[:,0])<.004)&(V[:,1]>.02))[0]);g.add([int(i) for i in np.setdiff1d(np.arange(len(V)),fest)],1.,'REPLACE');m.vertex_group='innen';m.vertex_group_factor=1.
    ev=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());q=ev.to_mesh();v=np.zeros(len(q.vertices)*3,'f');q.vertices.foreach_get('co',v);v=v.reshape(-1,3);t=np.zeros(len(q.loops),'i');q.loops.foreach_get('vertex_index',t)
    uv=np.zeros(len(q.loops)*2,'f');q.uv_layers[0].data.foreach_get('uv',uv);ev.to_mesh_clear();bpy.data.objects.remove(ob);bpy.data.meshes.remove(me)
    from scipy.spatial import cKDTree
    d,i=cKDTree(V).query(v,k=min(3,len(V)));g=1/(d+1e-5);w=(W[i]*g[...,None]).sum(1)/g.sum(1)[:,None];return v,t.reshape(-1,3),uv.reshape(-1,3,2),w
def normalen(V,T):
    n=np.zeros_like(V);k=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]])
    for i in range(3):np.add.at(n,T[:,i],k)
    # Naht: gleiche Orte gemeinsam
    _,j=np.unique(np.round(V,5),axis=0,return_inverse=True);j=j.ravel();s=np.zeros((j.max()+1,3));np.add.at(s,j,n);n=s[j];return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9)

# ================================================================ Farbblatt: links Kleidung 1024, rechts Kopf, Haut / Haare, Schuhe, Augen, Farbtupfer, Brauen
FELD=dict(kleid=(0,0,1024,1024),kopf=(1024,0,512,768),haut=(1024,768,512,256),haar=(1536,0,512,512),schuh=(1536,512,384,384),auge=(1920,512,128,128),tupfer=(1920,640,128,128),strick=(1920,768,128,128),braue=(1536,896,512,128))
# Farbtupfer 4 x 4: einfarbige Kleinteile (sRGB)
TUPFER=dict(schwarz=(16,17,19),schirm=(120,170,215),gestell=(34,27,23),kappe=(38,46,62),grau=(96,98,99),rot=(118,34,30),glas=(58,64,70),mund=(88,34,32),metall=(150,150,152),sand=(150,132,104))
def tupfer(n):
    i=list(TUPFER).index(n);x,y,w,h=FELD['tupfer'];return np.array(((x+(i%4+.5)*w/4)/2048,(y+(i//4+.5)*h/4)/1024))
def in_feld(uv,f,b=(0,0,1,1)):
    x,y,w,h=FELD[f];u=(uv-np.array(b[:2]))/(np.array(b[2:])-np.array(b[:2]));u=np.clip(u,.004,.996);return np.stack([(x+u[...,0]*w)/2048,(y+(1-u[...,1])*h)/1024],-1)
def bild(ordner,muster='*diffuse*'):
    l=sorted(glob.glob(f'{ordner}/{muster}'));return Image.open(l[0]).convert('RGBA')
def fuellen(im):
    """Farbe unter die durchsichtigen Raender ziehen, sonst blitzt es an den Kanten hell"""
    a=np.array(im).astype('f4');m=a[...,3:]/255;c=a[...,:3]*m;w=m.copy()
    for r in (2,6,18,50):
        k=lambda x:np.array(Image.fromarray(np.clip(x,0,255).astype('u1')).filter(ImageFilter.GaussianBlur(r))).astype('f4')
        cb=k(c);wb=k(np.repeat(w*255,3,2))/255;f=wb[...,:1]>.004;leer=(w<.5)&f;c=np.where(leer,cb/np.maximum(wb,.004),c);w=np.where(leer,1,w)
    a[...,:3]=np.where(m>.5,a[...,:3],np.clip(c,0,255));return Image.fromarray(a.astype('u1'))
LIN=lambda x:np.asarray(x,float)**2.2
SR=lambda x:np.clip(x,0,1)**(1/2.2)
HAAR01=KO.DL+'/hair01/hair'
def haarordner(h):return next(p for p in(f'{SYS}/hair/{h}',f'{HAAR01}/{h}') if os.path.isdir(p))
def hautdatei(h):return f'{SYS}/skins/{h}/{h}.png' if os.path.exists(f'{SYS}/skins/{h}/{h}.png') else sorted(glob.glob(f'{SYS}/skins/{h}/*.png'))[0]
# Gesicht: Bart (stoppeln, voll, grau), Brille, Muetze, Augenfarbe, Hautton-Faktor. Alles erfunden
GES=dict(parka=dict(bart=.55,auge='grey'),jeans=dict(bart=.35,auge='bluegreen'),pulli=dict(bart=.25,auge='brown'),opa=dict(brille=1,auge='grey',licht=.55),latzhose=dict(bart=.8,auge='brown',rot=1.5),anzug=dict(bart=.3,auge='brownlight'),shirt=dict(auge='brown',bart=.3),studentin=dict(auge='green'),buero=dict(auge='brownlight',brille=1),oma=dict(auge='grey',brille=1),laeuferin=dict(auge='brown',rot=1.4),kundin=dict(auge='brown'),
 handwerker=dict(voll=1.,auge='brownlight',rot=1.4),stepp=dict(bart=.7,auge='grey',brille=1,licht=.45),cargo=dict(bart=.4,auge='brown',muetze='strick'),bomber=dict(voll=.7,auge='brown'),wanderin=dict(auge='green',rot=1.2),mutter=dict(auge='brown'),dicker=dict(bart=.6,auge='bluegreen',muetze='kappe',rot=1.3))
def kopfbild(name,m,h,box,F3,F2,hc):
    """Gesicht aus dem CC0-Hautbild: Rumpf weg, Wangen/Nase/Lippen, Bart, Kopfhaut in Haarfarbe -> Farbe (sRGB), Relief, Rauheit. F3/F2 = Dreiecke im Raum / im Hautbild"""
    from figuren_teile import raster,fuellen as fu
    from figuren_bau import rausch,haarlinie
    from scipy.ndimage import gaussian_filter as gf
    import cv2
    x0,y0,w,hh=FELD['kopf'];n=h.shape[0];a=h[int((1-box[3])*n):int((1-box[1])*n),int(box[0]*n):int(box[2]*n),:3];A=cv2.resize(a.astype('f4'),(w,hh),interpolation=cv2.INTER_AREA)/255
    uv=(F2-np.array(box[:2]))/(np.array(box[2:])-np.array(box[:2]));im,mk=raster(uv,m.V[F3],(w,hh));im=fu(im,mk);g_=GES.get(name,{});e=(m.joints['joint-l-eye']+m.joints['joint-r-eye'])/2;p=im-e;x,y,z=np.abs(p[...,0]),p[...,1],p[...,2];dunkel=m.spec['details'].get('macrodetails/african-male-young',0)>.5;frau=m.spec['gender']=='female'
    gl=lambda a,b,q:(lambda t:t*t*(3-2*t))(np.clip((q-a)/(b-a),0,1));R=(hh,w);kopf=(z>-.16)&(z<.16);vorn=gl(-.07,-.02,y);g=lambda cx,cz,rx,rz:np.exp(-(((x-cx)/rx)**2+((z-cz)/rz)**2))*vorn
    A=LIN(A);A*=np.array((.80,.63,.52) if not dunkel else (.80,.74,.70))*(.94 if not frau else 1.);rt=(.34*g(.042,-.044,.020,.016)+.30*g(0,-.042,.013,.013)+.12*g(0,-.095,.02,.012))*g_.get('rot',1.)*(.35 if dunkel else 1);A*=1-rt[...,None]*np.array((.02,.34,.32))
    li=g(0,-.0745,.0235,.0068);A*=1-(li*(.45 if frau else .22))[...,None]*np.array((.10,.55,.46));A*=1-.20*g(.031,.008,.017,.006)[...,None]*np.array((.6,.9,.9));A*=1-.16*g(.031,-.022,.016,.008)[...,None]*np.array((.7,.8,.5))
    A*=(1-.38*gl(-.10,-.135,z)*gl(.03,-.03,y))[...,None]                                          # Schatten unter dem Kinn
    fl=rausch(R,46,3,3);A*=(1+.035*fl)[...,None]*np.stack([1+.012*fl,1-.012*fl,1-.008*fl],-1);po=rausch(R,2,21);A*=(1+.022*po)[...,None];hc=np.asarray(hc,float);st=np.clip(.55+.35*rausch(R,2,3),0,1.2)
    ba=gl(-.048,-.080,z+.10*np.clip(.055-x,0,.02))*gl(-.100,-.062,y)*gl(-.150,-.128,z)*(1-np.clip(1.7*li,0,1));ba=np.maximum(ba,np.exp(-((z+.0605)/.0062)**2)*gl(.036,.026,x)*vorn);k=.40*g_.get('bart',0)*ba*st
    A=A*(1-k[...,None])+(hc*.7+.012)*k[...,None];ro=.50-.09*g(0,.03,.035,.03)-.10*g(0,-.03,.012,.03)-.14*li+.025*po;hoch=np.zeros(R)
    if 'voll' in g_:
        import cv2 as c2
        s_=c2.GaussianBlur(rausch(R,2,8),(0,0),sigmaX=.7,sigmaY=3);s_/=s_.std();k=np.clip(g_['voll']*gl(.12,.62,ba+.13*s_)*1.05,0,.97);A=A*(1-k[...,None])+(hc*.62*np.clip(1+.38*s_,.2,2)[...,None])*k[...,None];ro=ro*(1-k)+.72*k;hoch+=k*(.0009+.0006*s_)
    hl=haarlinie(p);lt=g_.get('licht',0);s_=gf(rausch(R,2,6),(.5,1.2));s_/=s_.std();ha=np.where(kopf,gl(-.02,.10,hl-(.55*lt*gl(-.02,.06,y))+.035*rausch(R,7,4,2)),0)*(1-.45*lt);ha=gf(ha,1.);kurz=LEUTE[name][4]=='kurz';A=A*(1-(.94*ha)[...,None])+(hc*np.clip(.62+.13*s_,.1,1.6)[...,None])*(.94*ha)[...,None];ro=ro*(1-ha)+.70*ha;hoch+=ha*(.0012 if kurz else .0002)*(.5+.5*s_)
    lum=A.mean(2)**.5;d=gf(lum,.8)-gf(lum,7);hoch+=np.clip(d,-.06,.06)*(1-ha)*.0048+.00004*po;gy,gx=np.gradient(hoch,.00075);no=np.stack([-gx,gy,np.ones_like(gx)],2);no/=np.linalg.norm(no,axis=2,keepdims=True);q=fu(np.concatenate([A,no,ro[...,None]],2),c2_dehnen(mk));return SR(q[...,:3]),q[...,3:6],q[...,6],kopf&(ha>.4)
def c2_dehnen(m):
    import cv2
    return cv2.erode(m.astype('u1'),np.ones((2,2)))>0
def relief_aus(l,b,h,umkehr=False):
    q=np.array(Image.open(l).convert('RGB').resize((b,h),Image.LANCZOS)).astype('f4')/255
    if umkehr:q[...,1]=1-q[...,1]
    return q
def mh_kleid(kleid,farbe,zone):
    """MakeHuman-Kleidung: Farben gedeckt, Aufdrucke weg, Falten bleiben als Relief -> Farbe (sRGB 0..1), Relief, Rauheit"""
    k=bild(f'{SYS}/clothes/{kleid}').resize((1024,1024),Image.LANCZOS);a=np.array(k).astype('f4')[...,:3]
    if kleid=='male_casualsuit06':                                 # weisses Hemd: Aufdruck wegfiltern
        o=Image.fromarray(a[:440].astype('u1'));f=np.array(o.resize((256,110),Image.LANCZOS).filter(ImageFilter.MedianFilter(25)).resize((1024,440),Image.BICUBIC)).astype('f4');q=np.abs(a[:440]-f).max(2)>16;q=np.array(Image.fromarray((q*255).astype('u1')).filter(ImageFilter.MaxFilter(7)))>0;q&=a[:440].min(2)<232;a[:440]=np.where(q[...,None],f,a[:440])
    A=LIN(a/255);r,g,b=a[...,0],a[...,1],a[...,2];blau=(b>1.12*r);L=A.mean(2,keepdims=True)
    if kleid=='male_worksuit01':A=np.where((b>1.25*r)[...,None],L*np.array((.17,.24,.42))/max(np.median(L[b>1.25*r]),.02),A*.62)           # verwaschenes Dunkelblau statt Knallblau
    else:
        J_=np.array((.052,.082,.135))*np.clip(L/max(np.median(L[(zone<.7)&blau]) if ((zone<.7)&blau).any() else .1,.02),.25,3.2)**.95;A=np.where(((zone<.7)&blau)[...,None],J_,A)
        if kleid=='male_casualsuit06':A=np.where((zone>.7)[...,None],.50*(A/np.median(L[zone>.7]))**1.2,A)
        if kleid=='male_casualsuit05':A=np.where((zone>.7)[...,None],A*.85,A)
        if kleid=='female_elegantsuit01':A=A*.85
    l=glob.glob(f'{SYS}/clothes/{kleid}/*_ao*')
    if l:A*=(.30+.70*np.array(Image.open(l[0]).convert('L').resize((1024,1024),Image.LANCZOS)).astype('f4')/255)[...,None]
    l=glob.glob(f'{SYS}/clothes/{kleid}/*normal*');no=relief_aus(l[0],1024,1024) if l else np.zeros((1024,1024,3))+(.5,.5,1.);return SR(A),no,np.full((1024,1024),.86)
def sichern(name,F,R):
    """Farbblatt 2048 x 1024 und Relief 1024 x 512 (R G Falten, B Rauheit, A Faerbezone); neue Datei, dann umbenennen (die alten sind Hardlinks)"""
    import cv2
    for n,b in((f'{AUS}{name}.png',F),(f'{AUS}{name}_r.png',cv2.resize(R.astype('f4'),(1024,512),interpolation=cv2.INTER_AREA))):          # im Paket 1536 breit (process/size_limit)
        Image.fromarray((np.clip(b,0,1)*255+.5).astype('u1')).save(n+'.neu',format='PNG',optimize=True);os.replace(n+'.neu',n)
        if not os.path.exists(n+'.import'):
            t=open(f'{AUS}parka.png.import').read().split('[params]')[1];res='res://assets/models/leute/'+os.path.basename(n);open(n+'.import','w').write(re.sub(r'size_limit=\d+','size_limit=0' if n.endswith('_r.png') else 'size_limit=1536',f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="{res}"\n\n[params]'+t))

# ================================================================ Bewegung
def Rx(a):a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def Ry(a):a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def Rz(a):a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def kuerz(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);c=a@b;K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]);return np.eye(3)+K+K@K/(1+c)
def kurve(k,p,rund=True):
    """glatte Kurve durch Stuetzpunkte [(t,wert)] (Catmull-Rom mit ungleichen Abstaenden)"""
    from scipy.interpolate import CubicSpline,PchipInterpolator
    t=np.array([x[0] for x in k],float);w=np.array([x[1] for x in k],float)
    return float(CubicSpline(t,w,bc_type='periodic')(p%1.)) if rund else float(PchipInterpolator(t,w)(np.clip(p,t[0],t[-1])))
GH=dict(h=[(0,27),(.12,23),(.3,5),(.5,-11),(.6,-4),(.72,17),(.85,30),(1,27)],k=[(0,4),(.13,17),(.3,8),(.42,6),(.5,13),(.62,42),(.72,60),(.82,43),(.93,10),(1,4)],a=[(0,0),(.07,-6),(.25,6),(.45,11),(.55,1),(.63,-17),(.72,-7),(.85,2),(1,0)],b=[(0,0),(.35,0),(.5,18),(.6,28),(.7,6),(.8,0),(1,0)])
RE=dict(h=[(0,36),(.14,27),(.3,-2),(.42,-13),(.55,5),(.75,46),(.88,47),(1,36)],k=[(0,15),(.13,40),(.27,24),(.37,20),(.5,62),(.66,102),(.8,72),(.93,22),(1,15)],a=[(0,4),(.13,20),(.28,10),(.38,-18),(.5,-14),(.7,0),(1,4)],b=[(0,0),(.2,0),(.33,26),(.42,10),(.6,0),(1,0)])
def bein(P,s,h,k,a,b,sp=2.,dr=0.):
    f=1 if s=='r' else -1;P['thigh_'+s]=P['pelvis']@Rz(f*sp)@Ry(-f*dr)@Rx(h);P['calf_'+s]=P['thigh_'+s]@Rx(-k);P['foot_'+s]=P['calf_'+s]@Rx(a);P['ball_'+s]=P['foot_'+s]@Rx(b)
def arm(P,s,vor,ab,ell,ein=0.,dreh=0.):
    f=1 if s=='r' else -1;P['clavicle_'+s]=P['spine_03'];P['upperarm_'+s]=P['spine_03']@Rx(vor)@Rz(f*ab)@Ry(f*dreh);P['lowerarm_'+s]=P['upperarm_'+s]@Ry(f*ein)@Rx(ell);P['hand_'+s]=P['lowerarm_'+s]
def rumpf(P,neig,dreh,roll,kopf=(0,0,0)):
    b=P['pelvis'];b=Ry(np.degrees(0))@b;q=lambda t:Ry(dreh*t)@Rz(roll*t)@Rx(-neig*t)
    P['spine_01']=P['pelvis']@q(.33);P['spine_02']=P['pelvis']@q(.66);P['spine_03']=P['pelvis']@q(1.);T=Ry(kopf[1])@Rx(kopf[0])@Rz(kopf[2]);P['neck_01']=P['spine_03']@Rx(neig*.4);P['head']=P['neck_01']@T
def haltung(clip,t):
    """t = 0..1 -> Drehungen je Knochen, Versatz der Huefte, Bodenhaftung(0..1), Zusatzhoehe, Geraet sichtbar"""
    P={};ver=np.zeros(3);haft=1.;hoch=0.;ger=0.;w=2*np.pi*t;C,S=np.cos,np.sin
    if clip in('gehen','rennen'):
        K=GH if clip=='gehen' else RE;lauf=clip=='rennen';pr=t;pl=t+.5;c=C(w);P['pelvis']=Ry(5*c if not lauf else 7*c)@Rz(-3.2*S(w+.5))@Rx(-3 if not lauf else -8);ver[0]=.018*S(w+.35)
        rumpf(P,4 if not lauf else 7,-(12 if not lauf else 20)*c,2*S(w),(3 if not lauf else 6,5*c,0))
        bein(P,'r',*[kurve(K[x],pr) for x in 'hkab']);bein(P,'l',*[kurve(K[x],pl) for x in 'hkab'])
        for s,p in(('r',1),('l',-1)):
            g=C(w-.25)*-p
            arm(P,s,(4+19*g) if not lauf else (-2+34*g),7 if not lauf else 12,(17+11*max(0,g)+5*g) if not lauf else 88+12*g,12 if not lauf else 28,0)
        if lauf:u=((t*2)%1-.74)/.26;hoch=.055*4*u*(1-u) if u>0 else 0.
    elif clip in('stehen','handy','schimpfen','reden'):
        a=S(w);P['pelvis']=Rz(2.2)@Ry(-4);ver[0]=.022+.006*a;at=1.2*S(2*w)
        if clip=='stehen':rumpf(P,2+at*.4,3+3*S(w),-2.4,(2,14*S(w+.8),0));arm(P,'r',3+at*.6,8,16,14);arm(P,'l',5-at*.6,9,20,16)
        elif clip=='handy':ger=1.;rumpf(P,5+at*.3,2,-2.4,(-24+2*S(w),-6+2*a,2));arm(P,'r',34+at,4,96+2*a,34);arm(P,'l',6,9,22+2*a,14)
        elif clip=='schimpfen':
            f=S(w*4);rumpf(P,8+2*f,6*S(w*2),-2,(0,-4+6*a,0));arm(P,'r',92+7*f,16,72+22*f,8);arm(P,'l',-18,42,92,60)
        else:
            f,g=S(w*2),S(w*3+1);rumpf(P,3,6*a,-2,(2+3*g,8*S(w+.4),2*f));arm(P,'r',18+10*f,10,62+20*g,14+10*f);arm(P,'l',12+8*g,10,52+16*f,20)
        bein(P,'r',2,3,1.0,0,3.2,7);bein(P,'l',11,20,9.5,0,4.5,12)
    elif clip=='sprung':
        k=lambda *z:kurve(z,t,False)
        P['pelvis']=Rx(-k((0,0),(.12,22),(.34,34),(.55,20),(.7,26),(1,4)))@Rz(k((0,0),(.3,7),(.6,-5),(1,0)));rumpf(P,k((0,2),(.12,20),(.34,14),(.6,26),(1,4)),k((0,0),(.35,16),(.7,-10),(1,0)),0,(k((0,0),(.3,16),(.65,10),(1,2)),k((0,0),(.35,-24),(.7,20),(1,0)),0))
        bein(P,'r',k((0,4),(.12,58),(.3,72),(.48,46),(.58,30),(.7,52),(1,5)),k((0,6),(.12,82),(.3,64),(.48,18),(.58,40),(.7,74),(1,6)),k((0,2),(.12,24),(.3,-8),(.48,4),(.6,10),(.7,22),(1,1)),0,4)
        bein(P,'l',k((0,4),(.12,50),(.3,-22),(.48,-26),(.62,10),(.75,38),(1,6)),k((0,6),(.12,84),(.3,40),(.48,66),(.62,58),(.75,66),(1,10)),k((0,2),(.12,30),(.3,-30),(.48,-20),(.62,4),(.75,24),(1,4)),k((0,0),(.12,0),(.2,24),(.4,0),(1,0)),5)
        arm(P,'r',k((0,4),(.12,-34),(.3,118),(.5,96),(.66,34),(1,6)),k((0,8),(.3,38),(.6,44),(1,9)),k((0,16),(.12,40),(.3,34),(.6,58),(1,18)));arm(P,'l',k((0,4),(.12,-38),(.3,96),(.5,128),(.66,48),(1,6)),k((0,8),(.3,52),(.6,50),(1,9)),k((0,18),(.12,44),(.3,28),(.6,62),(1,20)))
        u=(t-.17)/.36;hoch=.34*4*u*(1-u) if 0<u<1 else 0.
    return P,ver,haft,hoch,ger
CLIPS=[('gehen',32,1),('stehen',60,1),('handy',48,1),('rennen',24,1),('sprung',40,0),('schimpfen',48,1),('reden',72,1)]
def bewegung(J,Jt,sohle,clips=None):
    """J = Gelenkorte (Godot), Jt = Knochenenden, sohle = Punkte je Fuss -> Matrizen (Bilder x Knochen x 3 x 4), Angaben je Clip"""
    base=[np.eye(3)]*len(KN)
    for s,f in(('l',-1),('r',1)):
        for a,b,z in(('upperarm_','lowerarm_',(f*.02,-1,.0)),('lowerarm_','hand_',(0,-1,-.02)),('thigh_','calf_',(0,-1,0)),('calf_','foot_',(0,-1,.0))):base[BI[a+s]]=kuerz(J[BI[b+s]]-J[BI[a+s]],np.array(z,float))
        base[BI['hand_'+s]]=base[BI['lowerarm_'+s]]
    base[BI['geraet']]=base[BI['hand_r']];out=[];info={};z0=0
    for clip,n,rund in clips or CLIPS:
        roh=[];hy=[]
        for i in range(n+1):
            P,ver,haft,hoch,ger=haltung(clip,i/n);R=[None]*len(KN);p=np.zeros((len(KN),3))
            for b,k in enumerate(KN):
                F_=P['hand_r'] if k=='geraet' else P[k];R[b]=F_@base[b];e=ELT[b];p[b]=J[b]+ver if e<0 else p[e]+R[e]@(J[b]-J[e])
            unten=min(float((p[b]+R[b]@(q-J[b]))[1]) for b,q in sohle);roh.append((R,p,ger));hy.append((unten,hoch))
        u=np.array([x[0] for x in hy]);h=np.array([x[1] for x in hy])
        if clip=='rennen':                                             # Flugphase: Bodenhoehe aus der Standphase uebernehmen
            fl=h>0;x=np.arange(n+1);u[fl]=np.interp(x[fl],x[~fl],u[~fl])
        k=np.array([.25,.5,.25]);u2=np.convolve(np.r_[u[-2] if rund else u[0],u,u[1] if rund else u[-1]],k,'valid');dy=-np.minimum(u,u2)*.0-u+h if not rund else -(u*.6+u2*.4)+h
        weg=0.;vor=None
        for i,(R,p,ger) in enumerate(roh):
            p=p.copy();p[:,1]+=dy[i];mm=[]
            for b in range(len(KN)):
                Q=R[b]*(ger if KN[b]=='geraet' else 1.);mm.append(np.c_[Q,p[b]-Q@J[b]])
            out.append(mm);f=[(p[b]+R[b]@(q-J[b])) for b,q in sohle];j=int(np.argmin([x[1] for x in f]))
            if vor is not None and h[i]==0:weg+=max(0.,f[jv][2]-vor[jv][2])
            vor=f;jv=j
        info[clip]=dict(z=z0,n=n,rund=rund,weg=round(weg*(n/max(1,(h[1:]==0).sum())),3));z0+=n+1
    return np.array(out),info

# ================================================================ Person bauen
def muetze(m,art):
    """Strickmuetze oder Schirmkappe -> [(V,T,UV je Ecke,N)], Unterkante relativ zur Augenmitte"""
    e=(m.joints['joint-l-eye']+m.joints['joint-r-eye'])/2;kc=e+np.array((0,-.088,.012));o=[]
    def netz_(X,uvf,kipp,innen=False):
        nz,n=X.shape[:2];X=np.concatenate([X[...,:2],X[...,2:]+X[...,1:2]*kipp],-1).reshape(-1,3)+kc;g=np.arange(nz*n).reshape(nz,n);T=[];U=[]
        for r in range(nz-1):
            for c in range(n-1):
                q=[g[r,c],g[r,c+1],g[r+1,c+1],g[r+1,c]];u=[uvf(r,c,0,0),uvf(r,c,1,0),uvf(r,c,1,1),uvf(r,c,0,1)]
                for t in((0,1,2),(0,2,3)):T.append([q[i] for i in t]);U.append([u[i] for i in t])
        T=np.array(T);U=np.array(U);N=normalen(X,T);mi=kc+np.array((0,0,.05))
        if (N*(X-mi)).sum()<0:T=T[:,::-1];U=U[:,::-1];N=-N
        if innen:T=T[:,::-1];U=U[:,::-1];N=-N
        o.append((X,T,U,N))
    # Kopfumfang in jeder Hoehe einzeln messen (in der schraegen Lage der Muetze), damit sie ueberall anliegt
    kp=.24 if art=='strick' else .20;q=m.V[:m.nb][m.W[:m.nb][:,m.bi['head']]>.5]-kc;q=np.c_[q[:,:2],q[:,2]-q[:,1]*kp];q=q[(q[:,2]>-.01)&~((np.abs(q[:,0])>.062)&(q[:,2]<.035)&(np.abs(q[:,1])<.045))];top=q[:,2].max();qa=np.arctan2(q[:,0],q[:,1]);qr=np.hypot(q[:,0],q[:,1]);az=np.linspace(0,2*np.pi,49)
    def ring(a,z):
        a=np.asarray(a,float);w=np.abs(np.angle(np.exp(1j*(qa[None]-a[:,None]))));o_=(w<.24)&(np.abs(q[:,2]-z)<.011);r=np.where(o_.any(1),np.where(o_,qr[None],0).max(1),np.nan);ok=~np.isnan(r);r=np.interp(a,a[ok],r[ok]) if ok.sum()>3 else np.full(len(a),.02);k=np.exp(-((np.arange(-3,4))/1.4)**2);k/=k.sum();f=np.pad(r[:-1],3,'wrap') if len(a)==49 else np.pad(r,3,'edge');g=np.convolve(f,k,'valid');return np.r_[g,g[0]] if len(a)==49 else g
    def reihe(z,d,ein=1.,zu=0.):r=(ring(az,min(z,top-.012))+d)*ein;return np.stack([np.sin(az)*r,np.cos(az)*r-zu,z+0*az],1)
    def kuppel(z0,hoch,d,bauch,hang,n):                                 # vom Rand ueber die Kopfform bis zum Wirbel
        Z=[]
        for u in np.linspace(.06,1,n):
            w_=u*np.pi/2;z=z0+(top+hoch-z0)*np.sin(w_)**1.04;f=np.clip((z-(top-.012))/(hoch+.012),0,1);Z.append(reihe(z,d+bauch*np.sin(2*w_),np.sqrt(max(1-f**2,0)) if u<1 else 0.,hang*u**2*np.sin(2*w_)))
        return Z
    if art=='strick':
        x,y,w,h=FELD['strick'];uv=lambda r,c,i,j:((x+12+((c%6+i)/6)*(w-24))/2048,(y+h-12-(min(r+j,13)/14)*(h-24))/1024);z0=.006
        Z=[reihe(z0+z,d) for z,d in((0,.0015),(.001,.0075),(.014,.0095),(.040,.0095),(.046,.0065))]+kuppel(z0+.044,.016,.0065,.007,.020,10)
        netz_(np.stack(Z),uv,kp);return o,kc,z0+.006,kp
    ch=tupfer('kappe');uv=lambda r,c,i,j:ch;z0=.030
    netz_(np.stack([reihe(z0,.001),reihe(z0,.004)]+kuppel(z0,.010,.0042,.005,0.,11)),uv,kp)
    for u,inn in((0,False),(.0032,True)):
        Z=[];a=np.linspace(-1.02,1.02,21);r=ring(a,z0+.004)+.003
        for t in np.linspace(0,1,7):l=.070*np.sqrt(np.clip(1-(np.abs(a/1.021))**2.8,0,1));q_=t*l;Z.append(np.stack([np.sin(a)*(r+.28*q_),np.cos(a)*r+q_*.95,z0+.004-.016*t-3.6*(np.sin(a)*r)**2*t-u],-1))
        X=np.stack(Z);netz_(X,uv,kp);V_,T_,U_,N_=o[-1]
        if (N_[:,2].mean()>0)==inn:o[-1]=(V_,T_[:,::-1],U_[:,::-1],-N_)
    return o,kc,z0+.006,kp
def brillennetz(m):
    from figuren_crew_bau import lesebrille
    e=(m.joints['joint-l-eye']+m.joints['joint-r-eye'])/2;g,_=lesebrille(m,e,e+np.array((0,-.088,.012)));f=np.asarray(g['f']);f=f if f.shape[1]==3 else np.concatenate([f[:,[0,1,2]],f[:,[0,2,3]]]);return g['v'],f,g['n']
# Dreiecke je Teil: nah (bis 14 m), mitte (bis 32 m), fern
ZIEL=dict(kopf=(3000,900,260),hand=(900,240,40),haut=(700,240,90),kleid=(4300,1700,520),jacke=(2700,1050,330),hose=(1900,700,240),kapuze=(420,170,60),jacke_innen=(330,110,0),hose_innen=(150,60,0),kapuze_innen=(260,90,0),schuh=(850,280,90),haar=(2700,1100,330),auge=(300,70,24),braue=(260,60,0),muetze=(900,420,130),brille=(620,200,0),handy=(12,12,0))
def ueber_schuh(teile,v,t):
    """Hosenbeine liegen ueber dem Schuh, nie darin: Stoffpunkte aus dem Schuh herausschieben"""
    from scipy.spatial import cKDTree
    n=normalen(v,t);e=np.concatenate([v[t].mean(1)]+[(v[t[:,i]]+v[t[:,(i+1)%3]])/2 for i in range(3)]+[v]);ne=np.concatenate([n[t].mean(1)]+[(n[t[:,i]]+n[t[:,(i+1)%3]])/2 for i in range(3)]+[n]);ne/=np.maximum(np.linalg.norm(ne,axis=1,keepdims=True),1e-9);B=cKDTree(e)
    for i,(art,V,T,U,W,N,al) in enumerate(teile):
        if not art.startswith('hose'):continue
        luft=.0055 if art=='hose' else .003;V=V.copy();u=np.where(V[:,2]<v[:,2].max()+.02)[0]
        for _ in range(4):
            d,j=B.query(V[u],k=3);s=((V[u][:,None]-e[j])*ne[j]).sum(2).mean(1);no=ne[j].mean(1);no/=np.maximum(np.linalg.norm(no,axis=1,keepdims=True),1e-9);k=(d[:,0]<.035)&(s<luft);V[u[k]]+=no[k]*(luft-s[k])[:,None]
        teile[i]=(art,V,T,U,W,N,al)
def oberflaeche(name,m,mund_dazu=False):
    """Alle Teile einer Person ueber m.order, UV schon auf dem Blatt: [(art,V,T,UV,W,N oder None,alpha)] und die beiden Blaetter. Auch fuer gaeste.py"""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    from figuren_teile import raster
    import cv2
    spec,haut,kleid,schuh,haar,hc,farbe=LEUTE[name];ge=GES.get(name,{});nk=len(m.order);W=m.W;bi=m.bi;B_=lambda *k:W[:,[bi[x] for x in k]].sum(1);kl=[f'{SYS}/clothes/{x}/{x}.mhclo' for x in(kleid,schuh) if x];weg=set()
    for x in kl:weg|=lies_weg(x)
    hd=[k for k in m.order if k.split('_')[0] in('hand','index','middle','ring','pinky','thumb')];hw=W[:,[bi[k] for k in hd]].sum(1);T,U=dreiecke(m.bf,m.bft);nz=m.bones['neck_01']['head'][2]
    if kleid is None:
        ar=B_('lowerarm_l','lowerarm_r','upperarm_l','upperarm_r')*(np.maximum(*[(m.V-m.bones['upperarm_'+q]['head'])@(lambda d:d/np.linalg.norm(d))(m.bones['lowerarm_'+q]['head']-m.bones['upperarm_'+q]['head']) for q in 'lr'])>.05+NA.NAHT[name]['j']['aermel']-.075);kurz_=ar if NA.NAHT[name]['o']=='shirt' else B_('lowerarm_l','lowerarm_r')*(np.minimum(*[np.linalg.norm(m.V-m.bones['hand_'+q]['head'],axis=1) for q in 'lr'])<.06);weg|=set(np.where((hw+kurz_<.35)&~((B_('head','neck_01')>.3)|((m.V[:,2]>nz-.075)&(np.abs(m.V[:,0])<.10)&(B_('spine_03','clavicle_l','clavicle_r','neck_01')>.3))))[0].tolist())
    T_=np.array(sorted(weg)) if weg else np.array([-1]);T0=~np.isin(T,T_).any(1);T,U=T[T0],U[T0];kw=B_('head','neck_01')[T].min(1)>.5
    e=np.r_[U[:,[0,1]],U[:,[1,2]]];nv=len(m.base['vt']);ins=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(nv,nv)),False)[1][U[:,0]];haupt=np.bincount(ins[kw]).argmax();kopf=ins==haupt
    mu=np.array([i for i in np.unique(ins[kw]) if i!=haupt and kw[ins==i].all() and m.base['vt'][U[ins==i]][...,1].max()<.2],int);mund=np.isin(ins,mu);uv=m.base['vt'];ku=uv[U[kopf]].reshape(-1,2);box=(max(0,ku[:,0].min()-.005),max(0,ku[:,1].min()-.005),min(1,ku[:,0].max()+.005),min(1,ku[:,1].max()+.005));teile=[]
    F=np.zeros((1024,2048,4),float)+(.35,.31,.29,1);R=np.zeros((1024,2048,4),float)+(.5,.5,.6,0);legen=lambda f,B,x,k=None:B.__setitem__((slice(FELD[f][1],FELD[f][1]+FELD[f][3]),slice(FELD[f][0],FELD[f][0]+FELD[f][2]))+((k,) if k is not None else ()),x);gr=lambda im,f:cv2.resize(np.asarray(im).astype('f4'),FELD[f][2:],interpolation=cv2.INTER_AREA)
    def dazu(art,V,T,UV,W,N=None,alpha=0):teile.append((art,np.asarray(V,float),np.asarray(T),np.asarray(UV,float),W,N,alpha))
    hand=hw[T].min(1)>.4
    def stueck(q):i,t=np.unique(T[q],return_inverse=True);return i,m.V[i],t.reshape(-1,3),W[i]
    # Gesicht und Haut
    h=np.array(Image.open(hautdatei(haut)).convert('RGB'));c,no,ro,kh=kopfbild(name,m,h,box,T[kopf],uv[U[kopf]],hc);legen('kopf',F,c,slice(0,3));legen('kopf',R,no*.5+.5,slice(0,3));legen('kopf',R,ro,2)
    dunkel=spec['details'].get('macrodetails/african-male-young',0)>.5;n=h.shape[0];q=h.copy();x=q[:int(n*.80),:int(n*.63)];q[:int(n*.80),:int(n*.63)]=cv2.resize(cv2.GaussianBlur(cv2.resize(x,(126,160)),(0,0),6),(x.shape[1],x.shape[0]));hf_=LIN(gr(q,'haut')/255)*np.array((.80,.63,.52) if not dunkel else (.80,.74,.70));legen('haut',F,SR(hf_),slice(0,3));legen('haut',R,.56,2)
    i,a,t,w=stueck(kopf);no_=normalen(m.V[:m.nb],np.array([(f[0],f[k],f[k+1]) for f in m.bf for k in range(1,len(f)-1)]))
    if haar=='kurz':                                               # Stoppelschnitt: Kopfhaut 3 mm heraus
        from figuren_bau import haarlinie
        e_=(m.joints['joint-l-eye']+m.joints['joint-r-eye'])/2;s=np.clip((haarlinie(a-e_)-.02)/.12,0,1);a=a+no_[i]*(.0035*s)[:,None]
    dazu('kopf',a,t,in_feld(uv[U[kopf]],'kopf',box),w)
    if mund_dazu and mund.any():i,a,t,w=stueck(mund);dazu('mund',a,t,np.broadcast_to(tupfer('mund'),(len(t),3,2)),w)
    for art,q in(('hand',hand&~mund&~kopf),('haut',~kopf&~hand&~mund)):
        if q.sum():i,a,t,w=stueck(q);dazu(art,a,t,in_feld(uv[U[q]],'haut'),w)
    # Kleidung
    def prox(pf,art,feld,alpha=0,dick=0.,strumpf=False):
        q=m.proxy(glatt(pf));t,u=dreiecke(q['f'],q['ft']);v=q['v'];no=normalen(v,t)
        if dick:v=v+no*dick
        if strumpf:v=v-no*(.007*np.clip((v[:,2]-.085)/.02,0,1))[:,None]                          # Socken: sonst stechen sie durch die Hose
        return v,t,q['vt'][u]%1.0001,q['W']
    if kleid:
        v,t,u,w=prox(kl[0],'kleid','kleid',0,.002);k_=connected_components(coo_matrix((np.ones(2*len(t)),(np.r_[t[:,0],t[:,1]],np.r_[t[:,1],t[:,2]])),(len(v),len(v))),False)[1];unt=np.array([v[k_==i][:,2].min()<.55 for i in range(k_.max()+1)]);z=np.where(unt[k_],.5,1.)
        if kleid=='male_worksuit01':z[:]=0
        im,mk=raster(u,np.repeat(z[t][:,:,None],1,2),1024);from figuren_teile import fuellen as fu;zo=fu(im,mk)[...,0];c,no,ro=mh_kleid(kleid,farbe,zo);dazu('kleid',v,t,in_feld(u,'kleid'),w)
        if kleid=='male_worksuit01':bl_=(c[...,2]>c[...,0]*1.2)[...,None];c=np.where(bl_,c*np.array((.36,.36,.40)),c*.8)          # gewaschenes Arbeitsblau statt Himmelblau
        if kleid in('male_elegantsuit01','female_elegantsuit01','male_casualsuit05'):zo=np.where(zo>.7,0,zo)
    else:
        k=NA.kleid(name,m);c,no,ro,zo=k['farbe'],k['relief'],k['rauh'],k['zone']
        for art,v,t,u,w,n_ in k['teile']:dazu(art,v,t,in_feld(u,'kleid'),w,n_)
    legen('kleid',F,c,slice(0,3));legen('kleid',R,no[...,:2],slice(0,2));legen('kleid',R,ro,2);legen('kleid',R,zo,3)
    v,t,u,w=prox(kl[-1],'schuh','schuh',0,.001,kleid not in('female_elegantsuit01',));dazu('schuh',v,t,in_feld(u,'schuh'),w);ueber_schuh(teile,v,t);s=np.array(bild(f'{SYS}/clothes/{schuh}'))[...,:3];s_=LIN(gr(s,'schuh')/255);s_=np.where(s_.mean(2,keepdims=True)>.35,s_*.72,s_)
    if schuh=='shoes01':s_=s_*np.array((.34,.36,.42))                                           # dunkles Leder statt Orange
    if schuh=='shoes06':s_=s_*.45+s_.mean(2,keepdims=True)*.35
    if schuh=='shoes05':q=cv2.morphologyEx(s_[150:].astype('f4'),cv2.MORPH_CLOSE,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(41,41)));s_[150:]=np.where((np.abs(np.arange(384)[None,:]-176)>32)[...,None],cv2.GaussianBlur(q,(0,0),2)*.8,s_[150:]);s_[...]=s_.mean(2,keepdims=True)*np.array((1.,.98,.95))          # glatte Seiten ohne Streifen, kein Gruen
    legen('schuh',F,SR(s_),slice(0,3));legen('schuh',R,.55,2);l=glob.glob(f'{SYS}/clothes/{schuh}/*normal*')
    if l:legen('schuh',R,relief_aus(l[0],384,384)[...,:2],slice(0,2))
    # Haare: Helligkeit aus dem Bild, Farbe von hier
    mz=ge.get('muetze');mu_=muetze(m,mz) if mz else None
    if haar!='kurz':
        ho=haarordner(haar);v,t,u,w=prox(glob.glob(ho+'/*.mhclo')[0],'haar','haar');pn=[x for x in sorted(glob.glob(ho+'/*.png')) if not any(k in x.lower() for k in('normal','_nm','bump','spec','_ao','thumb'))];pn=[x for x in pn if 'diffuse' in x.lower()] or pn;q=np.array(Image.open(pn[0]).convert('RGBA').resize((512,512),Image.LANCZOS)).astype('f4')/255;L=LIN(q[...,:3]).mean(2);al=q[...,3];d=L[al>.5];mi_=np.median(d);sp=max(np.percentile(d,92)/max(mi_,1e-4),1.15);k=np.clip((np.maximum(L,1e-5)/mi_)**(np.log(1.9)/np.log(sp)),.28,2.6);k=straehnen(k,hc);c=np.clip(np.asarray(hc)*k[...,None],0,1);b=fuellen(Image.fromarray((np.dstack([SR(c),np.clip(al,0,1)]).clip(0,1)*255).astype('u1')));b=np.array(b).astype('f4')/255;legen('haar',F,b)
        g=cv2.GaussianBlur(np.clip(k,0,2.2).astype('f4'),(0,0),.8);gy,gx=np.gradient(g*.9);legen('haar',R,np.stack([.5-.5*np.clip(gx,-.8,.8),.5+.5*np.clip(gy,-.8,.8)],-1),slice(0,2));legen('haar',R,.46+.14*(max(hc)>.14),2);legen('haar',R,1.,3);dick=t
        if mu_:
            kc,z0,kipp=mu_[1:];hz=v[:,2]-kc[2]-(v[:,1]-kc[1])*kipp;t0=~(hz[t]>z0-.004).all(1);t,u=t[t0],u[t0];r=v-kc;ob=np.clip((hz-z0+.05)/.05,0,1);v=v-np.c_[r[:,:2],0*r[:,2]]*(.10*ob)[:,None]
        dazu('haar',v,t,in_feld(u,'haar'),w,None,1)
    if mu_:
        ew=np.zeros((1,nk));ew[0,bi['head']]=1
        for V,T_2,U_,N in mu_[0]:dazu('muetze',V,T_2,U_,np.repeat(ew,len(V),0),N)
        yy,xx=np.mgrid[0:128,0:128];rp=np.abs(np.sin(np.pi*(xx-3)/122*18));fc=np.array((.055,.062,.075));legen('strick',F,SR(fc*(.55+.65*rp[...,None]**.6)),slice(0,3));legen('strick',R,.5+.38*np.cos(np.pi*(xx-3)/122*18)*np.sign(np.sin(np.pi*(xx-3)/122*18)),0);legen('strick',R,.95,2)
    # Augen: weiss ist nie weiss, Iris gedeckt, oben Schatten vom Lid
    ey=[p for p in glob.glob(f'{SYS}/eyes/low-poly/*.mhclo')];v,t,u,w=prox(ey[0],'auge','auge');dazu('auge',v,t,in_feld(u,'auge'),w);q=LIN(gr(np.array(Image.open(f"{SYS}/eyes/materials/{ge.get('auge','brown')}_eye.png").convert('RGB')),'auge')/255);sk=np.clip((q.min(2)-.25)/.25,0,1)[...,None];q=q*(1-sk)*np.array((.62,.60,.58))+q*sk*np.array((.50,.45,.41));legen('auge',F,SR(q),slice(0,3));legen('auge',R,.16,2)
    br=sorted(glob.glob(f"{SYS}/eyebrows/eyebrow0{'01' if spec['gender']=='male' else '09'}/*.mhclo"))
    if br:v,t,u,w=prox(br[0],'braue','braue');dazu('braue',v,t,in_feld(u,'braue'),w,None,1);q=np.array(bild(os.path.dirname(br[0]),'*.png').resize((512,128),Image.LANCZOS)).astype('f4')/255;al=np.clip(q[...,3]*(.72 if spec['gender']=='male' else .56),0,1);b=np.dstack([np.broadcast_to(SR(np.asarray(hc)*.62+.010),(128,512,3)),al]);legen('braue',F,b);legen('braue',R,.6,2);legen('braue',R,1.,3)
    if ge.get('brille'):v,t,n_=brillennetz(m);ew=np.zeros((len(v),nk));ew[:,bi['head']]=1;dazu('brille',v,t,np.broadcast_to(tupfer('gestell'),(len(t),3,2)),ew,n_)
    for i,(k,c) in enumerate(TUPFER.items()):x,y=FELD['tupfer'][0]+(i%4)*32,FELD['tupfer'][1]+(i//4)*32;F[y:y+32,x:x+32,:3]=np.array(c)/255;R[y:y+32,x:x+32]=(.5,.5,dict(gestell=.3,schirm=.2,glas=.15,metall=.3,schwarz=.4).get(k,.85),0)
    return teile,F,R
import leute_naehen as NA
def schultern(teile,B,info,umrechnen,J):
    """Genaeht wird mit schraeg abstehenden Armen. Haengen sie (fast immer), staucht sich der Stoff oben am Aermel zu einem Polster. Also: Person hinstellen, dort die Schulter glatt streichen
    und das Ergebnis in die Bauhaltung zurueckrechnen. So stimmt genau die Haltung, die man sieht.
    Kragen, Saeume und Brustmitte bleiben fest: Offene Kanten ziehen sich beim Glattstreichen sonst zusammen (Kragen franst aus, Streifen knicken)"""
    from scipy.sparse import coo_matrix,diags
    z=info['stehen']['z'];M=B[z+info['stehen']['n']//2];neu=[];zug=None
    for art,V,T_,UV,W_,N0,al in teile:
        if art not in('jacke','hemd'):neu.append((art,V,T_,UV,W_,N0,al));continue
        w=umrechnen(W_)[:,:len(KN)];w=w/np.maximum(w.sum(1,keepdims=True),1e-9);A=np.einsum('vk,kij->vij',w,M);v=G(np.asarray(V,float));p=np.einsum('vij,vj->vi',A[...,:3],v)+A[...,3]
        arm=np.maximum(w[:,BI['upperarm_l']]+w[:,BI['lowerarm_l']],w[:,BI['upperarm_r']]+w[:,BI['lowerarm_r']]);k=np.clip(4*arm*(1-arm)*1.4,0,1)
        _,e,i=np.unique(np.round(v*2e4),axis=0,return_index=True,return_inverse=True);i=i.ravel();t=i[T_];n=len(e);a=np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]);L=coo_matrix((np.ones(len(a)*2),(np.r_[a[:,0],a[:,1]],np.r_[a[:,1],a[:,0]])),shape=(n,n)).tocsr();L.data[:]=1;L=diags(1/np.maximum(np.asarray(L.sum(1)).ravel(),1))@L
        q=p[e];nr=normalen(q,t);k=k[e]
        for _ in range(4):k=np.maximum(k,.86*(L@k))
        k=k*np.clip((nr[:,1]+.45)/.5,0,1);k=L@(L@k)
        xs=abs(J[BI['upperarm_l']][0]);kn,kz=np.unique(np.sort(a,1),axis=0,return_counts=True);kn=kn[(kz==1)&(kn[:,0]!=kn[:,1])];rand=np.zeros(n);rand[kn.ravel()]=1;h=rand.copy()
        for r in range(1,5):h=np.maximum(h,(np.asarray(L@h)>0)*(1-r/5))
        zone=np.clip((np.abs(v[e][:,0])/xs-.30)/.45,0,1);zone=zone*zone*(3-2*zone)*(1-h);k=k*np.clip((np.abs(v[e][:,0])/xs-.35)/.3,0,1)*(1-h);q0=q.copy()                    # nur oben und aussen, die Achsel behaelt ihre Falten
        for _ in range(60):q=q+(.6*k)[:,None]*(L@q-q)
        zu=q-q0;zu-=nr*np.maximum((zu*nr).sum(1),0)[:,None];weg=np.linalg.norm(zu,axis=1,keepdims=True);zu=zu*np.minimum(1,.035/np.maximum(weg,1e-9))
        for _ in range(12):zu=.35*zu+.65*(L@zu);zu*=(zone**.25)[:,None]                # der Weg laeuft zum Kragen weich aus, keine Stufe
        q=q0+zu;k=np.maximum(k,np.clip(np.linalg.norm(zu,axis=1)/.004,0,1));V2=np.linalg.solve(A[...,:3],(q[i]-A[...,3])[...,None])[...,0]
        V2=np.stack([V2[:,0],-V2[:,2],V2[:,1]],-1);fest=(k[i]<.01);V2[fest]=np.asarray(V,float)[fest]
        if N0 is not None:n2=np.zeros((n,3));w2=V2[e];n2=normalen(w2,t)[i];n2*=np.where((n2*N0).sum(1)<0,-1,1)[:,None];g=np.clip(k[i]*4,0,1)[:,None];N0=N0*(1-g)+n2*g;N0=N0/np.maximum(np.linalg.norm(N0,axis=1,keepdims=True),1e-9)
        print(' ',art,'Schulter geglaettet, groesster Weg',round(float(np.linalg.norm(q-q0,axis=1).max())*1000),'mm');neu.append((art,V2,T_,UV,W_,N0,al))
        if art=='jacke':zug=(np.asarray(V,float),V2-np.asarray(V,float))
    if zug is not None:                                                          # das Futter geht mit der Aussenseite mit
        from scipy.spatial import cKDTree
        for j,(art,V,*r) in enumerate(neu):
            if art=='jacke_innen':d,i=cKDTree(zug[0]).query(V,k=3);g=1/(d+1e-4);neu[j]=(art,np.asarray(V,float)+(zug[1][i]*g[...,None]).sum(1)/g.sum(1)[:,None],*r)
    return neu
def stufen(name,teile,umrechnen,ziel=ZIEL,anzahl=3):
    """Teile verkleinern und zu Netzen je Entfernung zusammensetzen"""
    from scipy.spatial import cKDTree
    st=[]
    for stufe in range(anzahl):
        P,N,UVs,WI,WG,IX,X=[],[],[],[],[],[[],[]],[];n=0
        for art,V,T_,UV,W_,N0,al in teile:
            z=ziel.get(art,(300,60,0))[stufe]
            if z==0:continue
            w_=umrechnen(W_);v,t,u,w=verkleinern(V,T_,UV,w_,z,stufe<2 and art in('jacke','hose','kapuze','kopf','hand','haut'));no=normalen(np.asarray(v,float),t)
            if N0 is not None and stufe<2:
                d,i=cKDTree(V).query(v,k=min(3,len(V)));g=1/(d+1e-4);q=(N0[i]*g[...,None]).sum(1);q/=np.maximum(np.linalg.norm(q,axis=1,keepdims=True),1e-9);no=np.where(((q*no).sum(1)>-.2)[:,None],q,no) if art!='jacke_innen' else q
            k=np.c_[t.ravel()[:,None],np.round(u.reshape(-1,2)*8192)];_,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();vi=t.ravel()[erst]
            zus=w[vi][:,len(KN) if umrechnen.__name__!='gast' else 30:];w=w[:,:len(KN) if umrechnen.__name__!='gast' else 30]
            P.append(G(np.asarray(v)[vi]));N.append(G(no[vi]));UVs.append(u.reshape(-1,2)[erst]);o=np.argsort(-w[vi],1)[:,:4];g=np.take_along_axis(w[vi],o,1);g/=np.maximum(g.sum(1,keepdims=True),1e-9);WI.append(o);WG.append(g);X.append(zus);IX[al].append(inv.reshape(-1,3)[:,::-1]+n);n+=len(vi)
        P,N,UVs,WI,WG=[np.concatenate(x) for x in(P,N,UVs,WI,WG)];g=np.round(WG*255).astype(int);g[:,0]+=255-g.sum(1);st.append((P.astype('<f4'),N.astype('<f4'),UVs.astype('<f4'),WI.astype('u1'),g.clip(0,255).astype('u1'),[np.concatenate(x).astype('<i4') if x else np.zeros((0,3),'<i4') for x in IX],np.concatenate(X)))
    return st
def straehnen(k,hc):
    """Helle und graue Haare wirkten wie ein lackierter Helm: Straehnen verschieden hell und dunkel, feine Haare laengs (V), Ansatz dunkler"""
    import cv2
    r=np.random.default_rng(7);n=k.shape[0];h=np.clip((max(hc)-.05)/.12,0,1)
    if h<=0:return k
    a=cv2.GaussianBlur(r.standard_normal((n,n)).astype('f4'),(0,0),sigmaX=5,sigmaY=60);b=cv2.GaussianBlur(r.standard_normal((n,n)).astype('f4'),(0,0),sigmaX=.9,sigmaY=22)
    return k*np.clip(1+h*(.24*a/a.std()+.17*b/b.std()),.35,1.7)*(1-.22*h)
def hand_locker(m,wie=1.):
    """Finger im Ruhezustand: leicht gekruemmt und aneinander statt gespreizt (die Leute auf der Strasse haben keine Fingerknochen). Aendert nur das Koerpernetz"""
    V=m.V.copy();n=len(m.W)
    for q in 'lr':
        o=lambda k,e='head':np.asarray(m.bones[k+'_'+q][e],float);e1=lambda v:v/max(np.linalg.norm(v),1e-9);hd=o('hand')
        quer=e1(o('index_01')-o('pinky_01'));mitte=e1(o('middle_01','tail')-o('middle_01'));innen=e1(np.cross(mitte,quer))*(1 if q=='l' else -1);quer=e1(np.cross(innen,mitte)*(1 if q=='l' else -1))
        for f,beug,heran in(('index',(16,24,14),.75),('middle',(21,30,18),0),('ring',(26,34,20),.75),('pinky',(30,36,22),.75),('thumb',(6,12,16),0)):
            R=np.eye(3);p=o(f+'_01');k0=e1(o(f+'_01','tail')-p);D={}
            if heran:                                                    # Spreizung heraus: in der Handebene zum Mittelfinger hin
                fl=e1(k0-innen*(k0@innen));w=np.arctan2(np.cross(fl,mitte)@innen,fl@mitte);R=_dreh(innen,w*heran*wie)
            if f=='thumb':                                               # Daumen an den Zeigefinger heran, nicht nach vorn weggestreckt
                def hin(v,w):c=[_dreh(np.cross(k0,v),x) for x in(w,-w)];return max(c,key=lambda M:(M@k0)@v)
                R=hin(-innen,np.radians(20)*wie)@hin(mitte,np.radians(12)*wie)
            alt=p
            for i,g in enumerate(beug):
                b=f'{f}_0{i+1}';h=o(b);r=e1(R@(o(b,'tail')-h));achse=np.cross(r,innen if f!='thumb' else e1(mitte*.6-quer));achse=e1(achse);p=p+R@(h-alt);alt=h;R=_dreh(achse,np.radians(g)*wie)@R;D[b]=(R,h,p)
            for b,(R_,h,p_) in D.items():
                w=m.W[:,m.bi[b+'_'+q]][:,None];V[:n]+=w*((m.V[:n]-h)@R_.T+p_-m.V[:n])
    m.V=V;return m
def _dreh(ax,w):
    ax=np.asarray(ax,float);ax=ax/max(np.linalg.norm(ax),1e-9);K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]);return np.eye(3)+np.sin(w)*K+(1-np.cos(w))*K@K
def bauen(name):
    m=hand_locker(KO.Mensch(LEUTE[name][0]));spec=m.spec;nk=len(m.order);ab=np.zeros((nk,len(KN)))
    for i,k in enumerate(m.order):
        q=k
        while q not in BI:q=m.bones[q]['parent']
        ab[i,BI[q]]=1
    J=np.array([G(m.bones[k]['head']) if k!='geraet' else G(m.bones['hand_r']['tail']) for k in KN]);Jt=np.array([G(m.bones[k]['tail']) if k!='geraet' else G(m.bones['hand_r']['tail']) for k in KN]);W=m.W@ab
    teile,F,R=oberflaeche(name,m)
    # Handy (Kasten) an der rechten Hand
    hr=J[BI['hand_r']];d=J[BI['hand_r']]-J[BI['lowerarm_r']];d/=np.linalg.norm(d);x=np.cross(d,[0,0,1.]);x/=np.linalg.norm(x);z=np.cross(x,d);c=hr+d*.105-x*.0;E=[]
    ck=c+z*-.035
    for i in range(8):E.append(ck+d*(.075 if i&1 else -.075)*.95+x*(.036 if i&2 else -.036)+z*(.0045 if i&4 else -.0045))
    E=np.array(E);qt=[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)];t=np.array([y for a,b,c_,d_ in qt for y in((a,b,c_),(a,c_,d_))]);mi=E.mean(0)
    for i in range(len(t)):
        a,b,c_=E[t[i]]
        if np.cross(b-a,c_-a)@((a+b+c_)/3-mi)<0:t[i]=t[i][::-1]
    hu=np.zeros((len(t),3,2))+tupfer('schwarz');hu[:4]=tupfer('schirm');Eb=np.stack([E[:,0],-E[:,2],E[:,1]],-1);teile.append(('handy',Eb,t,hu,None,None,0))
    def fuss(w):
        if w is None:w=np.zeros((8,len(KN)));w[:,BI['geraet']]=1;return w
        return w@ab
    soh=[]
    for s in 'lr':
        fv=G(m.V[:m.nb]);wf=W[:m.nb,BI['foot_'+s]]>.6;wb=W[:m.nb,BI['ball_'+s]]>.6;q=fv[wf];soh.append((BI['foot_'+s],q[q[:,2].argmax()]*[1,0,1]));q=fv[wb];soh.append((BI['ball_'+s],q[q[:,2].argmin()]*[1,0,1]));soh.append((BI['foot_'+s],J[BI['ball_'+s]]*[1,0,1]))
    import leute_bewegung as LB
    sv=np.concatenate([V for art,V,*_ in teile if art=='schuh']);tief=max(0.,-float(sv[:,2].min()));kv=[(V,W_) for art,V,_,_,W_,*_ in teile if art in('jacke','hose','kleid')];kx=np.concatenate([V for V,_ in kv]);kw_=np.concatenate([fuss(W_)[:,[BI[k] for k in('pelvis','spine_01','spine_02','spine_03','thigh_l','thigh_r')]].sum(1) for _,W_ in kv]);kx=G(kx[kw_>.75])
    # halbe Breite der Kleidung je Hoehe und Tiefe (5 cm Felder), damit die Arme daran vorbei gehen
    gb=np.zeros((60,24));hi_=np.clip((kx[:,1]/.04).astype(int),0,59);ti_=np.clip(((kx[:,2]+.48)/.04).astype(int),0,23);np.maximum.at(gb,(hi_,ti_),np.abs(kx[:,0]));gb=np.maximum(gb,np.maximum(np.roll(gb,1,0),np.roll(gb,1,1)));breite=lambda y,z:gb[np.clip((y/.04).astype(int),0,59),np.clip(((z+.48)/.04).astype(int),0,23)]
    B,info=LB.fuer(name,KN,ELT,J,Jt,tief,breite);B2,i2=bewegung(J,Jt,soh,[('sprung',40,0)]);B2=np.array(B2);B2[...,1,3]+=tief;i2['sprung']['z']=len(B);info.update(i2);B=np.concatenate([B,B2]);st=stufen(name,schultern(teile,B,info,fuss,J),fuss);sichern(name,F,R);print(name,len(B),'Bilder, Sohle',round(tief,3),'Dreiecke',[sum(len(x) for x in s[5]) for s in st],'Schritt',info['gehen']['weg'],info['rennen']['weg'],flush=True)
    return dict(frau=spec['gender']=='female',hoehe=spec['height']),st,B,info
ZW=os.environ.get('ZT_LEUTE',KO.S+'/../leute_fig')+'/netz'
if __name__=='__main__':
    # Jede Person liegt fertig in ZW, zum Schluss wird alles zu leute.bin zusammengesetzt: einzelne Namen neu bauen genuegt
    os.makedirs(AUS,exist_ok=True);os.makedirs(ZW,exist_ok=True);wer=[a for a in sys.argv[1:] if a in LEUTE] or ([] if 'binden' in sys.argv else list(LEUTE))
    for n in wer:
        d,st,B,info=bauen(n);bi=bytearray()
        def ab(a):o=len(bi);bi.extend(a.tobytes());bi.extend(b'\0'*(-len(bi)%4));return [o,int(a.size)]
        M4=np.concatenate([B[...,0,:],B[...,1,:],B[...,2,:]],-1).reshape(len(B),len(KN)*3,4).astype('<f2')
        d['stufen']=[dict(p=ab(s[0]),n=ab(s[1]),uv=ab(s[2]),kn=ab(s[3]),gw=ab(s[4]),i0=ab(s[5][0]),i1=ab(s[5][1])) for s in st];d['bild']=ab(M4)+[len(KN)*3,len(B)];d['clips']=info;json.dump(d,open(f'{ZW}/{n}.json','w'));open(f'{ZW}/{n}.bin','wb').write(bi)
    js=dict(knochen=len(KN),leute={});bi=bytearray()
    for n in LEUTE:
        if not os.path.exists(f'{ZW}/{n}.json'):continue
        d=json.load(open(f'{ZW}/{n}.json'));b=bytearray(open(f'{ZW}/{n}.bin','rb').read())
        # je Person ein gepacktes Stueck; unnoetige Nachkommastellen weg (0,2 mm), dann ist es nur noch ein Drittel so gross
        for s in d['stufen']:
            for k,g in(('p',4096),('n',64),('uv',8192)):o,z=s[k];x=np.frombuffer(b,'<f4',z,o);b[o:o+z*4]=(np.round(x*g)/g).astype('<f4').tobytes()
        o,z=d['bild'][:2];x=np.frombuffer(b,'<f2',z,o).astype('f4');b[o:o+z*2]=(np.round(x*2048)/2048).astype('<f2').tobytes()
        c=zlib.compress(bytes(b),9);d['ab']=[len(bi),len(c)];d['roh']=len(b);bi.extend(c);js['leute'][n]=d
    for f,x in(('leute.bin',bytes(bi)),('leute.json',json.dumps(js,separators=(',',':')).encode())):open(AUS+f+'.neu','wb').write(x);os.replace(AUS+f+'.neu',AUS+f)
    print('leute.bin',len(bi)//1024,'KB',len(js['leute']),'Leute')
