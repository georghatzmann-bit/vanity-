#!/usr/bin/env python3
"""Pruefbilder fuer das E Ride Pro SR: gleiche Kamera wie die Fotos, Umriss gegen die Werkszeichnung, Cycles-Studio. Nur Entwicklung."""
import math,os,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
import moped_preview as pv
SP='/tmp/claude-0/s/774785565310/scratchpad/';REF=SP+'ref/eride/';AUS=SP+'shots/bikes/eride/'
# Farbwerte wie PALETTE in bike_visual.gd (dunkle Toene) und Katalogfarben: sRGB, Metall, Rauheit, Klarlack
SRGB={'lack':((.093,.097,.108),0,.50,0),'lack2':((.047,.051,.059),0,.12,.9),'felge':((.075,.077,.082),.3,.30,.4),'schwarz':((.063,.067,.073),0,.19,.6),'plastik':((.169,.173,.18),0,.46,0),'gummi':((.15,.15,.15),0,.78,0),'reifen':((.178,.183,.192),0,.8,0),'sitz':((.105,.108,.114),0,.40,0),'feder':((.075,.076,.08),0,.24,.4),
 'bruenier':((.14,.14,.145),.55,.42,0),'kasten':((.12,.12,.124),0,.52,0),'kabel':((.105,.105,.108),0,.4,0),'naht':((.07,.072,.076),0,.34,0),'gummi_flex':((.15,.15,.15),0,.72,0),'gefraest':((.78,.79,.80),1,.27,0),'schraube':((.72,.72,.715),1,.32,0),'gelbzink':((.74,.63,.37),1,.36,0),'messing':((.74,.60,.38),1,.30,0),'stahl':((.70,.70,.69),1,.36,0),
 'gabelalu':((.647,.659,.667),.85,.42,0),'rot':((.62,.035,.03),.75,.27,0),'nitro':((.03,.16,.56),.65,.22,0),'zeiger':((.95,.28,.06),0,.4,0),'dekorw':((.9,.9,.885),0,.42,0),'spiegel':((.96,.97,.98),1,.02,0),'alu':((.8,.81,.82),1,.3,0),'edelstahl':((.84,.83,.81),1,.15,0),'keramik':((.9,.895,.87),0,.2,0),'chrom':((.9,.9,.915),1,.05,0),'schlauch':((.5,.3,.1),0,.2,0)}
lin=lambda c:tuple(((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in c)
def farben():
    for k,(c,m,r,cc) in SRGB.items():pv.MAT[k]=(lin(c),m,r,cc)
    pv.MAT['tacho']=((.004,.004,.005),0,.15,0);pv.MAT['licht_vorn']=((.8,.82,.84),.9,.1,0)
def rot(r):
    t=np.linalg.norm(r);k=r/t;K=np.array([[0,-k[2],k[1]],[k[2],0,-k[0]],[-k[1],k[0],0]]);return np.eye(3)+np.sin(t)*K+(1-np.cos(t))*K@K
FOTO={'w4':('werk_4.jpg','kam_w4.npy',2400,1600,(150,60,2280,1420),1.),'u':('nutzer_seite_links.webp','kam_u.npy',990,1795,(0,640,990,1700),1.)}
def szene(nodes):
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    Vs=[];Ts=[];Ns=[];As=[];Mi=[];o=0;names=[]
    for n in nodes:
        for d in n.surf:
            if d['mat'] in('glas','glas2'):continue
            if d['mat'] not in names:names.append(d['mat'])
            Vs.append(d['V']);Ns.append(d['N']);As.append(d.get('AO',np.ones(len(d['V']))));Ts.append(d['T']+o);Mi.append(np.full(len(d['T']),names.index(d['mat'])));o+=len(d['V'])
    V,T,N,A,Mi=map(np.concatenate,(Vs,Ts,Ns,As,Mi));sc=rs.EmbreeScene();TriangleMesh(sc,V[T].astype(np.float32));m=np.array([list(pv.MAT.get(k,((.8,0,.8),0,.5,0))[0])+list(pv.MAT.get(k,((.8,0,.8),0,.5,0))[1:]) for k in names],float);return dict(sc=sc,V=V,T=T,N=N,A=A,Mi=Mi,m=m)
def strahlen(S,O,D,form,ss,bg=.30,licht=1.):
    """schattiert wie pv.quick, aber mit beliebigen Strahlen; -> Bild, Maske"""
    D=D/np.linalg.norm(D,axis=1,keepdims=True);sc=S['sc'];q=sc.run(O.astype(np.float32),D.astype(np.float32),output=1);h=q['primID']>=0;pi=q['primID'][h];u=q['u'][h][:,None];v=q['v'][h][:,None];t=S['T'][pi];n=S['N'][t[:,0]]*(1-u-v)+S['N'][t[:,1]]*u+S['N'][t[:,2]]*v;n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;d=D[h]
    A=S['A'];ao=A[t[:,0]]*(1-u[:,0]-v[:,0])+A[t[:,1]]*u[:,0]+A[t[:,2]]*v[:,0];pos=O[h]+d*q['tfar'][h][:,None];m=S['m'][S['Mi'][pi]];alb=m[:,:3];me=m[:,3:4];ro=m[:,4];cc=m[:,5];n=np.where((np.sum(n*d,1)>.15)[:,None],-n,n);R=d-2*np.sum(n*d,1,keepdims=True)*n;tr=sc.run((pos+n*1.2).astype(np.float32),R.astype(np.float32),query='DISTANCE');occ=np.clip(tr/250,0,1);fr=np.clip(1+np.sum(n*d,1),0,1)**5
    e=pv.env(n,np.full(len(n),1.))*.75*ao[:,None];sp=pv.env(R,ro)*(.15+.85*np.where(ro<.5,occ,.5+.5*occ))[:,None]*(.35+.65*ao[:,None]);F0=.04+(alb-.04)*me;F=F0+(1-F0)*(fr*(1-ro)**1.5)[:,None];c=alb*(1-me)*e+F*sp;c=c*(1-.04*cc[:,None])+pv.env(R,np.full(len(n),.04))*(cc*(.04+.96*fr)*(.2+.8*occ))[:,None]
    img=np.full((len(D),3),bg);img[h]=c*licht;x=img*1.25;x=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14);x=np.clip(x,0,1)**(1/2.2);H,W=form;x=x.reshape(H,ss,W,ss,3).mean((1,3));M=h.reshape(H,ss,W,ss).mean((1,3));return Image.fromarray((x*255).astype(np.uint8)),M
def foto(nodes,welche,out,breite=1000,ss=2,licht=2.2,gamma=.6,ausfeder=0.):
    """Foto oben, Modell mit derselben Kamera darunter (bzw. daneben), Umriss des Modells rot im Foto"""
    f,k,W,H,(x0,y0,x1,y1),_=FOTO[welche];p=np.load(REF+'_arbeit/'+k);R=rot(p[:3]);s=breite/(x1-x0);w=breite;h=int((y1-y0)*s);px,py=np.meshgrid((np.arange(w*ss)+.5)/ss/s+x0,(np.arange(h*ss)+.5)/ss/s+y0);d=np.stack([(px-W/2)/p[6],(py-H/2)/p[6],np.ones_like(px)],2).reshape(-1,3)@R;O=np.repeat(p[3:6][None],len(d),0);S=szene(nodes);im,M=strahlen(S,O,d,(h,w),ss,.05 if welche=='w4' else .25,licht)
    F=Image.open(REF+f).convert('RGB').crop((x0,y0,x1,y1)).resize((w,h),Image.LANCZOS).point(lambda v:min(255,int((v/255)**gamma*255)));m=Image.fromarray(((M>.5)*255).astype(np.uint8));r=np.asarray(m.filter(ImageFilter.MaxFilter(3))).astype(int)-np.asarray(m.filter(ImageFilter.MinFilter(3))).astype(int);G=np.asarray(F).copy();G[r>0]=(255,40,40)
    B=Image.new('RGB',(w,h*2) if w>h*.9 else (w*2,h));B.paste(Image.fromarray(G),(0,0));B.paste(im,(0,h) if w>h*.9 else (w,0));B.save(out,quality=90);return im
def zeichnung(nodes,out,seite='l',y0=-1000,y1=1000,z0=-20,z1=1130,s=.78,hinten=()):
    """rechtwinkliger Umriss gegen die Werkszeichnung (Linien schwarz, Modell durchscheinend rot)"""
    sys.path.insert(0,SP+'ref')
    w=int((y1-y0)*s);h=int((z1-z0)*s);yy,zz=np.meshgrid(y1-(np.arange(w)+.5)/s if seite=='l' else y0+(np.arange(w)+.5)/s,z1-(np.arange(h)+.5)/s);sx=-1 if seite=='l' else 1;O=np.stack([np.full(yy.size,sx*3000.),yy.ravel(),zz.ravel()],1);D=np.repeat([[-sx,0.,0]],len(O),0);S=szene(nodes);im,M=strahlen(S,O,D,(h,w),1,.8,1.6)
    if seite=='l':
        import eride_mass as em;n=em.karte('l');I=np.asarray(Image.open(REF+n[0]).convert('L')).astype(float);P=np.array([em.mm2px('l',a,b) for a,b in((0,0),(1,0),(0,1))]);q=P[0]+yy[...,None]*(P[1]-P[0])+zz[...,None]*(P[2]-P[0]);X,Y=q[...,0],q[...,1]
    else:
        I=np.asarray(Image.open(REF+'zeichnung_rechts.jpg').convert('L')).astype(float);m=1260/775.;X=745.5+yy/m;Y=613-(zz-326)/m
    from scipy.ndimage import map_coordinates
    L=map_coordinates(I,[Y.ravel(),X.ravel()],order=1,mode='nearest').reshape(h,w);G=np.stack([L,L,L],2);G[M>.5]=G[M>.5]*.72+np.array([255,70,60])*.28;r=np.asarray(Image.fromarray(((M>.5)*255).astype(np.uint8)).filter(ImageFilter.FIND_EDGES))>0;G[r]=(230,0,0)
    B=Image.new('RGB',(w,h*2));B.paste(Image.fromarray(G.astype(np.uint8)),(0,0));B.paste(im,(0,h));B.save(out,quality=88);return im
def frei(nodes,out,cam,look,lens=60,w=1200,h=800,ss=2,licht=2.0,bg=.45):
    O=np.asarray(cam,float);f=np.asarray(look,float)-O;f/=np.linalg.norm(f);r=np.cross(f,[0,0,1]);r/=np.linalg.norm(r);u=np.cross(r,f);k=36/lens/w/ss;px,py=np.meshgrid(np.arange(w*ss)+.5-w*ss/2,np.arange(h*ss)+.5-h*ss/2);d=f+(px*k).reshape(-1)[:,None]*r-(py*k).reshape(-1)[:,None]*u;im,_=strahlen(szene(nodes),np.repeat(O[None],len(d),0),d,(h,w),ss,bg,licht);im.save(out,quality=90) if out else None;return im
def cycles(bilder,out,groesse='1000x660',spp=24,ort='strasse',v='reifen:gelaende',lenken=0.,ausfeder=0.,glb=None,faeden=2):
    """fertiges GLB mit Blender/Cycles in den Farben der E Ride Pro. bilder: Namen aus moped_render.ANSICHT, 'foto:<name>' (Kamera des Fotos) oder (Name,Kamera,Blick,Brennweite); lenken in Grad, ausfeder in mm"""
    import bpy,moped_render as mr;from mathutils import Matrix,Vector
    class B(mr.Bild):
        def stoff(s,n,rgb,me,ro,*a,**k):
            k['staub']=k.get('staub',0.)*.3
            if n.startswith('pal_') and s.pal[int(n[4:])][0]=='edelstahl':rgb,me,ro=mr.srgb('#6b5638'),1.,.26                       # duenne Gabelrohre: Maske 0,43 = Bronze
            return mr.Bild.stoff(s,n,rgb,me,ro,*a,**k)
    o=dict(id='eride',groesse=groesse,spp=str(spp),ort=ort,v=v,farben='lack:#17181b,lack2:#0c0d0f,felge:#141416,sitz:#121213',lackrau='.5',lackklar='0',felgemetall='.2',out=out)
    if glb:o['glb']=glb
    b=B(o);b.szene();bpy=b.bpy;sc=bpy.context.scene;sc.render.threads_mode='FIXED';sc.render.threads=faeden
    if lenken or ausfeder:
        u=Vector((0,-.42262,.90631));a=Matrix.Translation((0,.360,.762));bpy.context.view_layer.update();f=bpy.data.objects['fork_lower'];f.matrix_world=Matrix.Translation(-u*ausfeder*.001)@f.matrix_world;bpy.context.view_layer.update();s=bpy.data.objects['steer'];s.matrix_world=a@Matrix.Rotation(np.radians(lenken),4,u)@a.inverted()@s.matrix_world
    if ausfeder:                                                                       # Vorderrad haengt tiefer: Boden durch beide Aufstandspunkte legen
        g=bpy.data.objects['boden'];w=float(np.arctan2(ausfeder*.92,1270.));g.rotation_euler=(-w,0,0);g.location=(0,0,-.630*np.tan(w)-.004)
    for k in bilder:
        if isinstance(k,str) and k.startswith('foto:'):
            n=k[5:];_,kam,W,H,(x0,y0,x1,y1),_=FOTO[n];p=np.load(REF+'_arbeit/'+kam);R=rot(p[:3]);g=int(groesse.split('x')[0]);sc.render.resolution_x=g;sc.render.resolution_y=int((y1-y0)*g/(x1-x0));c=bpy.data.cameras.new('c');m=max(x1-x0,y1-y0)
            c.sensor_width=36.;c.lens=p[6]*36./m;c.shift_x=((x0+x1)/2-W/2)/m;c.shift_y=-((y0+y1)/2-H/2)/m;c.clip_start=.01;q=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(q);M=np.eye(4);M[:3,0]=R[0];M[:3,1]=-R[1];M[:3,2]=-R[2];M[:3,3]=p[3:6]*.001;q.matrix_world=Matrix(M.tolist());sc.camera=q;sc.render.filepath=out+'foto_'+n+'.png';bpy.ops.render.render(write_still=True);print('Bild',sc.render.filepath,flush=True)
        else:
            z=(k,*mr.ANSICHT[k]) if isinstance(k,str) else k;b.schuss(*z)
