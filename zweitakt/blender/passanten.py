#!/usr/bin/env python3
"""Fussgaenger fuer die Stadt: 12 frei erfundene Erwachsene aus CC0-Rohdaten (MakeHuman: Koerper, Haut, Kleidung, Schuhe, Haare).
Aufruf: python3 blender/passanten.py [name ...]      (braucht $ZT_FIG/dl, siehe FIGUREN_BAUEN.md; ca. 6 s je Person)
Ergebnis: game/assets/models/leute/leute.json + leute.bin (Netze in 2 Stufen, Bewegungen als Knochenbilder) + <name>.png (Farbblatt 2048x1024)
Bewegungen: gehen, stehen, handy, rennen, sprung, schimpfen, reden. Alle selbst gerechnet (Gangkurven), Fuesse stehen fest auf dem Boden."""
import os,sys,glob,json
import numpy as np
from PIL import Image,ImageFilter
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import figuren_koerper as KO
AUS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/leute/')
SYS=next(p for p in (KO.DL+'/makehuman_system_assets',KO.DL+'/x/makehuman_system_assets') if os.path.isdir(p))
ALT=lambda g,a,w=1.:{f'macrodetails/caucasian-{g}-{a}':w,f'macrodetails/caucasian-{g}-young':-w}
VOLK=lambda g,v:{f'macrodetails/{v}-{g}-young':1.,f'macrodetails/caucasian-{g}-young':-1.}
M=dict(gender='male',height=1.79,muscle=.5,weight=.52,ideal=.5,details={});F=dict(gender='female',height=1.67,muscle=.45,weight=.48,ideal=.55,cup='averagecup',details={})
# name: Koerper, Haut, Kleidung, Schuhe, Haare, Haarfarbe (Faktor), Kleiderfarbe (Farbton oben oder None)
LEUTE=dict(
 parka=(dict(M,weight=.58,details=ALT('male','old',.3)),'middleage_caucasian_male','male_casualsuit05','shoes01','short02',(1,1,1),None),
 jeans=(dict(M,height=1.84),'young_caucasian_male','male_casualsuit01','shoes04','short04',(1.5,1.2,.9),None),
 pulli=(dict(M,height=1.76,muscle=.6),'young_caucasian_male2','male_casualsuit02','shoes05','short01',(1.6,1.2,.8),(.42,.50,.40)),
 opa=(dict(M,height=1.72,weight=.62,muscle=.35,details=ALT('male','old')),'old_caucasian_male','male_casualsuit03','shoes01','short03',(2.6,2.7,2.8),None),
 latzhose=(dict(M,height=1.80,weight=.60,muscle=.66),'middleage_caucasian_male','male_worksuit01','shoes03','short01',(1.2,1,.8),None),
 anzug=(dict(M,height=1.82,weight=.50),'middleage_caucasian_male','male_elegantsuit01','shoes04','short02',(.7,.6,.5),None),
 shirt=(dict(M,height=1.81,muscle=.62,details=VOLK('male','african')),'young_african_male','male_casualsuit06','shoes05','afro01',(1,1,1),None),
 studentin=(dict(F,height=1.69),'young_caucasian_female','female_casualsuit01','shoes06','ponytail01',(1.15,1.05,.9),(.62,.24,.27)),
 buero=(dict(F,height=1.70),'middleage_caucasian_female','female_elegantsuit01','shoes04','bob01',(1.5,1.1,.9),None),
 oma=(dict(F,height=1.60,weight=.66,muscle=.3,details=ALT('female','old')),'old_caucasian_female','female_elegantsuit01','shoes03','bob02',(1,1,1),(.30,.36,.52)),
 laeuferin=(dict(F,height=1.68,muscle=.62,weight=.42),'young_caucasian_female2','female_sportsuit01','shoes05','braid01',(1.8,1.3,.9),(.86,.36,.22)),
 kundin=(dict(F,height=1.63,details=VOLK('female','asian')),'young_asian_female','female_casualsuit01','shoes02','long01',(.6,.5,.5),(.80,.78,.72)))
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
    """Teil auf ziel Dreiecke bringen (Blender-Decimate, UV bleiben) -> V,T,UV je Ecke,W. rand: offene Kanten bleiben, wie sie sind (sonst klafft es zum Nachbarteil)"""
    import bpy
    if ziel>=len(T):return V,T,UV,W
    me=bpy.data.meshes.new('t');me.from_pydata(V.tolist(),[],T.tolist());u=me.uv_layers.new(name='u');u.data.foreach_set('uv',UV.reshape(-1,2).astype('f').ravel());ob=bpy.data.objects.new('t',me);bpy.context.scene.collection.objects.link(ob)
    m=ob.modifiers.new('d','DECIMATE');m.ratio=ziel/len(T);m.use_collapse_triangulate=True
    if rand:
        e,c=np.unique(np.sort(np.r_[T[:,:2],T[:,1:],T[:,[2,0]]],1),axis=0,return_counts=True);g=ob.vertex_groups.new(name='innen');fest=np.unique(e[c==1]);g.add([int(i) for i in np.setdiff1d(np.arange(len(V)),fest)],1.,'REPLACE');m.vertex_group='innen';m.vertex_group_factor=1.
    ev=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());q=ev.to_mesh();v=np.zeros(len(q.vertices)*3,'f');q.vertices.foreach_get('co',v);v=v.reshape(-1,3);t=np.zeros(len(q.loops),'i');q.loops.foreach_get('vertex_index',t)
    uv=np.zeros(len(q.loops)*2,'f');q.uv_layers[0].data.foreach_get('uv',uv);ev.to_mesh_clear();bpy.data.objects.remove(ob);bpy.data.meshes.remove(me)
    from scipy.spatial import cKDTree
    d,i=cKDTree(V).query(v,k=min(3,len(V)));g=1/(d+1e-5);w=(W[i]*g[...,None]).sum(1)/g.sum(1)[:,None];return v,t.reshape(-1,3),uv.reshape(-1,3,2),w
def normalen(V,T):
    n=np.zeros_like(V);k=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]])
    for i in range(3):np.add.at(n,T[:,i],k)
    # Naht: gleiche Orte gemeinsam
    _,j=np.unique(np.round(V,5),axis=0,return_inverse=True);j=j.ravel();s=np.zeros((j.max()+1,3));np.add.at(s,j,n);n=s[j];return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9)

# ================================================================ Farbblatt: links Kleidung 1024, rechts Kopf / Haare / Haut / Schuhe, Augen, Brauen
FELD=dict(kleid=(0,0,1024,1024),kopf=(1024,0,512,512),haar=(1536,0,512,512),haut=(1024,512,512,512),schuh=(1536,512,384,384),auge=(1920,512,128,128),schwarz=(1920,640,128,128),braue=(1536,896,512,128))
def in_feld(uv,f,b=(0,0,1,1)):
    x,y,w,h=FELD[f];u=(uv-np.array(b[:2]))/(np.array(b[2:])-np.array(b[:2]));u=np.clip(u,.002,.998);return np.stack([(x+u[...,0]*w)/2048,(y+(1-u[...,1])*h)/1024],-1)
def bild(ordner,muster='*diffuse*'):
    l=sorted(glob.glob(f'{ordner}/{muster}'));return Image.open(l[0]).convert('RGBA')
def fuellen(im):
    """Farbe unter die durchsichtigen Raender ziehen, sonst blitzt es an den Kanten hell"""
    a=np.array(im).astype('f4');m=a[...,3:]/255;c=a[...,:3]*m;w=m.copy()
    for r in (2,6,18,50):
        k=lambda x:np.array(Image.fromarray(np.clip(x,0,255).astype('u1')).filter(ImageFilter.GaussianBlur(r))).astype('f4')
        cb=k(c);wb=k(np.repeat(w*255,3,2))/255;f=wb[...,:1]>.004;leer=(w<.5)&f;c=np.where(leer,cb/np.maximum(wb,.004),c);w=np.where(leer,1,w)
    a[...,:3]=np.where(m>.5,a[...,:3],np.clip(c,0,255));return Image.fromarray(a.astype('u1'))
def blatt(name,haut,kleid,schuh,haar,hf,farbe,box,braue):
    B=Image.new('RGBA',(2048,1024),(90,80,75,255));put=lambda f,im:B.paste(im.resize(FELD[f][2:],Image.LANCZOS),FELD[f][:2])
    k=bild(f'{SYS}/clothes/{kleid}').resize((1024,1024),Image.LANCZOS);a=np.array(k).astype('f4')
    r,g,b=a[...,0],a[...,1],a[...,2]
    if kleid in('male_casualsuit02','male_casualsuit04','female_casualsuit01','female_casualsuit02'):
        # Aufdruck entfernen, einfarbiges Oberteil: Stoff ist kraeftig blau, Aufdruck orange/hell
        blau=(b>1.55*r)&(b>90)&(g<b*.75);M_=Image.fromarray((blau*255).astype('u1')).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MaxFilter(21)).filter(ImageFilter.MinFilter(21)).filter(ImageFilter.MinFilter(7));Z=np.array(M_)>128;yy,xx=np.mgrid[0:1024,0:1024];ob=(yy<.43*1024)|(xx>.735*1024);Z=ob if kleid.startswith('female') or kleid.endswith('02') or kleid.endswith('04') else Z&ob
        L=a[...,:3].mean(2);gl=np.array(Image.fromarray(np.where(blau,L,np.median(L[blau])).astype('u1')).filter(ImageFilter.GaussianBlur(3))).astype('f4');T=gl/np.median(L[blau]);F_=np.array(farbe or (.2,.3,.6))*255
        for i in range(3):a[...,i]=np.where(Z,np.clip(F_[i]*T**.9,0,255),a[...,i])
    elif kleid=='male_casualsuit06':                             # weisses Hemd: Aufdruck wegfiltern
        o=Image.fromarray(a[:440,:,:3].astype('u1'));f=np.array(o.resize((256,110),Image.LANCZOS).filter(ImageFilter.MedianFilter(25)).resize((1024,440),Image.BICUBIC)).astype('f4');q=np.abs(a[:440,:,:3]-f).max(2)>16;q=np.array(Image.fromarray((q*255).astype('u1')).filter(ImageFilter.MaxFilter(7)))>0;q&=a[:440,:,:3].min(2)<232;a[:440,:,:3]=np.where(q[...,None],f,a[:440,:,:3])
    elif farbe:
        L=a[...,:3].mean(2);oben=(r>g*1.05)&(r>30)|(L>120);T=L/max(np.median(L),1);F_=np.array(farbe)*255
        for i in range(3):a[...,i]=np.where(oben,np.clip(F_[i]*(.35+.65*T/2.2),0,255),a[...,i])
    for mu,st in(('*_ao*',.75),):
        l=glob.glob(f'{SYS}/clothes/{kleid}/{mu}')
        if l:q=np.array(Image.open(l[0]).convert('L').resize((1024,1024),Image.LANCZOS)).astype('f4')/255;a[...,:3]*=(1-st+st*q)[...,None]
    l=glob.glob(f'{SYS}/clothes/{kleid}/*normal*')
    if l:q=np.array(Image.open(l[0]).convert('RGB').resize((1024,1024),Image.LANCZOS)).astype('f4')/255;a[...,:3]*=(1+.55*(q[...,1]-.5)*2)[...,None].clip(.55,1.4)
    a[...,3]=255;put('kleid',Image.fromarray(np.clip(a,0,255).astype('u1')))
    h=Image.open(f'{SYS}/skins/{haut}/{haut}.png' if os.path.exists(f'{SYS}/skins/{haut}/{haut}.png') else sorted(glob.glob(f'{SYS}/skins/{haut}/*.png'))[0]).convert('RGBA');n=h.size[0];hx=np.array(h).astype('f4');hx[...,:3]*=(np.array((.95,.86,.80)) if haut!='young_african_male' else 1.);h=Image.fromarray(hx.clip(0,255).astype('u1'))
    hk=h.crop((0,0,int(n*.63),int(n*.80)));h2=h.copy();h2.paste(hk.resize((126,160)).filter(ImageFilter.GaussianBlur(9)).resize(hk.size,Image.BICUBIC),(0,0))      # Rumpf nur als Hautton
    put('kopf',h.crop((int(box[0]*n),int((1-box[3])*n),int(box[2]*n),int((1-box[1])*n))));put('haut',h2)
    q=np.array(bild(f'{SYS}/hair/{haar}').resize((512,512),Image.LANCZOS)).astype('f4');q[...,:3]=np.clip((q[...,:3].mean(2,keepdims=True) if max(hf)>2 else q[...,:3])*np.array(hf),0,225);put('haar',fuellen(Image.fromarray(q.astype('u1'))))
    put('schuh',bild(f'{SYS}/clothes/{schuh}'))
    e=sorted(glob.glob(f'{SYS}/eyes/materials/*brown*.png')+glob.glob(f'{SYS}/eyes/**/*eye*.png',recursive=True))[0];put('auge',Image.open(e).convert('RGBA'))
    B.paste((16,17,19,255),(1920,640,2048,768));B.paste((120,170,215,255),(1930,650,1990,758))
    q=np.array(braue.resize((512,128),Image.LANCZOS)).astype('f4');q[...,:3]=np.clip(q[...,:3]*.25+np.median(np.array(hf))*22,0,255);B.paste(fuellen(Image.fromarray(q.astype('u1'))),FELD['braue'][:2])
    B.save(f'{AUS}{name}.png',optimize=True)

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
def bewegung(J,Jt,sohle):
    """J = Gelenkorte (Godot), Jt = Knochenenden, sohle = Punkte je Fuss -> Matrizen (Bilder x Knochen x 3 x 4), Angaben je Clip"""
    base=[np.eye(3)]*len(KN)
    for s,f in(('l',-1),('r',1)):
        for a,b,z in(('upperarm_','lowerarm_',(f*.02,-1,.0)),('lowerarm_','hand_',(0,-1,-.02)),('thigh_','calf_',(0,-1,0)),('calf_','foot_',(0,-1,.0))):base[BI[a+s]]=kuerz(J[BI[b+s]]-J[BI[a+s]],np.array(z,float))
        base[BI['hand_'+s]]=base[BI['lowerarm_'+s]]
    base[BI['geraet']]=base[BI['hand_r']];out=[];info={};z0=0
    for clip,n,rund in CLIPS:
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
def bauen(name):
    spec,haut,kleid,schuh,haar,hf,farbe=LEUTE[name];m=KO.Mensch(spec);nk=len(m.order);ab=np.zeros((nk,len(KN)))
    for i,k in enumerate(m.order):
        q=k
        while q not in BI:q=m.bones[q]['parent']
        ab[i,BI[q]]=1
    J=np.array([G(m.bones[k]['head']) if k!='geraet' else G(m.bones['hand_r']['tail']) for k in KN]);Jt=np.array([G(m.bones[k]['tail']) if k!='geraet' else G(m.bones['hand_r']['tail']) for k in KN])
    kl=[f'{SYS}/clothes/{x}/{x}.mhclo' for x in(kleid,schuh)];weg=set()
    for x in kl:weg|=lies_weg(x)
    T,U=dreiecke(m.bf,m.bft);T_=np.array(sorted(weg)) if weg else np.array([-1]);T0=~np.isin(T,T_).any(1);T,U=T[T0],U[T0];W=m.W@ab;kw=(W[:,BI['head']]+W[:,BI['neck_01']])[T].min(1)>.5
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    e=np.r_[U[:,[0,1]],U[:,[1,2]]];nv=len(m.base['vt']);ins=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(nv,nv)),False)[1][U[:,0]];haupt=np.bincount(ins[kw]).argmax();kopf=ins==haupt
    mund=np.array([i for i in np.unique(ins[kw]) if i!=haupt and kw[ins==i].all() and m.base['vt'][U[ins==i]][...,1].max()<.2],int);T,U,kopf=[x[~np.isin(ins,mund)] for x in(T,U,kopf)]      # Mundinneres weg
    uv=m.base['vt'];ku=uv[U[kopf]].reshape(-1,2);box=(max(0,ku[:,0].min()-.005),max(0,ku[:,1].min()-.005),min(1,ku[:,0].max()+.005),min(1,ku[:,1].max()+.005))
    teile=[]
    def dazu(V,T,UV,W,z0,z1,alpha=0):teile.append((V,T,UV,W,z0,z1,alpha))
    hand=(W[:,BI['hand_l']]+W[:,BI['hand_r']])[T].min(1)>.4
    def stueck(q):i,t=np.unique(T[q],return_inverse=True);return m.V[i],t.reshape(-1,3),W[i]
    a,t,w=stueck(kopf);dazu(a,t,in_feld(uv[U[kopf]],'kopf',box),w,2300,300)
    for q,z0,z1 in((hand,620,60),(~kopf&~hand,900,160)):
        if q.sum():a,t,w=stueck(q);dazu(a,t,in_feld(uv[U[q]],'haut'),w,z0,z1)
    def prox(pf,feld,z0,z1,alpha=0,dick=0.):
        q=m.proxy(glatt(pf));t,u=dreiecke(q['f'],q['ft']);v=q['v'];
        if dick:v=v+normalen(v,t)*dick
        dazu(v,t,in_feld(q['vt'][u]%1.0001,feld),q['W']@ab,z0,z1,alpha)
    prox(kl[0],'kleid',3600,620,0,.002);prox(kl[1],'schuh',900,150,0,.001);prox(f'{SYS}/hair/{haar}/{haar}.mhclo','haar',2600,360,1)
    ey=[p for p in glob.glob(f'{SYS}/eyes/low-poly/*.mhclo')+glob.glob(f'{SYS}/eyes/*/low-poly.mhclo')]
    if ey:prox(ey[0],'auge',400,40)
    br=glob.glob(f'{SYS}/eyebrows/eyebrow001/*.mhclo')
    braue=Image.new('RGBA',(512,128),(0,0,0,0))
    if br:prox(br[0],'braue',300,30,1);braue=bild(os.path.dirname(br[0]),'*.png')
    # Handy (Kasten) an der rechten Hand
    hr=J[BI['hand_r']];d=J[BI['hand_r']]-J[BI['lowerarm_r']];d/=np.linalg.norm(d);x=np.cross(d,[0,0,1.]);x/=np.linalg.norm(x);z=np.cross(x,d);c=hr+d*.105-x*.0;E=[]
    ck=c+z*-.035
    for i in range(8):E.append(ck+d*(.075 if i&1 else -.075)*.95+x*(.036 if i&2 else -.036)+z*(.0045 if i&4 else -.0045))
    E=np.array(E);qt=[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)];t=np.array([y for a,b,c_,d_ in qt for y in((a,b,c_),(a,c_,d_))]);mi=E.mean(0)
    for i in range(len(t)):
        a,b,c_=E[t[i]]
        if np.cross(b-a,c_-a)@((a+b+c_)/3-mi)<0:t[i]=t[i][::-1]
    w=np.zeros((8,len(KN)));w[:,BI['geraet']]=1;hu=np.full((len(t),3,2),(.985,.72));hu[:4]=(.952,.70);Eb=np.stack([E[:,0],-E[:,2],E[:,1]],-1);dazu(Eb,t,hu,w,99,0)
    soh=[];
    for s in 'lr':
        fv=G(m.V[:m.nb]);wf=W[:m.nb,BI['foot_'+s]]>.6;wb=W[:m.nb,BI['ball_'+s]]>.6;q=fv[wf];soh.append((BI['foot_'+s],q[q[:,2].argmax()]*[1,0,1]));q=fv[wb];soh.append((BI['ball_'+s],q[q[:,2].argmin()]*[1,0,1]));soh.append((BI['foot_'+s],J[BI['ball_'+s]]*[1,0,1]))
    B,info=bewegung(J,Jt,soh);st=[]
    for stufe in(0,1):
        P,N,UVs,WI,WG,IX=[],[],[],[],[],[[],[]];n=0
        for V,T_,UV,W_,z0,z1,al in teile:
            z=(z0,z1)[stufe]
            if z==0:continue
            v,t,u,w=verkleinern(V,T_,np.asarray(UV),W_,z);no=normalen(np.asarray(v,float),t);k=np.c_[np.repeat(t.ravel()[:,None],1,1),np.round(u.reshape(-1,2)*8192)];_,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();vi=t.ravel()[erst]
            P.append(G(np.asarray(v)[vi]));N.append(G(no[vi]));UVs.append(u.reshape(-1,2)[erst]);o=np.argsort(-w[vi],1)[:,:4];g=np.take_along_axis(w[vi],o,1);g/=np.maximum(g.sum(1,keepdims=True),1e-9);WI.append(o);WG.append(g);IX[al].append(inv.reshape(-1,3)[:,::-1]+n);n+=len(vi)
        P,N,UVs,WI,WG=[np.concatenate(x) for x in(P,N,UVs,WI,WG)];g=np.round(WG*255).astype(int);g[:,0]+=255-g.sum(1);st.append((P.astype('<f4'),N.astype('<f4'),UVs.astype('<f4'),WI.astype('u1'),g.clip(0,255).astype('u1'),[np.concatenate(x).astype('<i4') if x else np.zeros((0,3),'<i4') for x in IX]))
    blatt(name,haut,kleid,schuh,haar,hf,farbe,box,braue);print(name,'Dreiecke',[sum(len(x) for x in s[5]) for s in st],'Schritt',info['gehen']['weg'],info['rennen']['weg'],'Kopffeld',np.round(box,2),flush=True)
    return dict(frau=spec['gender']=='female',hoehe=spec['height']),st,B,info
if __name__=='__main__':
    os.makedirs(AUS,exist_ok=True);wer=sys.argv[1:] or list(LEUTE);js=dict(knochen=len(KN),leute={});bi=bytearray()
    def ab(a):o=len(bi);bi.extend(a.tobytes());bi.extend(b'\0'*(-len(bi)%4));return [o,int(a.size)]
    for n in wer:
        d,st,B,info=bauen(n);M4=np.concatenate([B[...,0,:],B[...,1,:],B[...,2,:]],-1).reshape(len(B),len(KN)*3,4).astype('<f2')
        d['stufen']=[dict(p=ab(s[0]),n=ab(s[1]),uv=ab(s[2]),kn=ab(s[3]),gw=ab(s[4]),i0=ab(s[5][0]),i1=ab(s[5][1])) for s in st];d['bild']=ab(M4)+[len(KN)*3,len(B)];d['clips']=info;js['leute'][n]=d
    open(AUS+'leute.bin','wb').write(bi);json.dump(js,open(AUS+'leute.json','w'),separators=(',',':'));print('leute.bin',len(bi)//1024,'KB')
