#!/usr/bin/env python3
"""S51: Technik am Fahrgestell – Lenker, Armaturen, Zuege, Tacho- und Lampenhalter, Blinkerarme, Bedienteile, Rasten, Staender, Schwinge, Abgasweg.
Lage aus den Fotos von links und rechts (Lenkeinschlag herausgerechnet), Genauigkeit 3-5 mm, am Lenker rund 10 mm. Bauzustand wie S51 B, 1987.
moped_s51.py ruft s51(globals()) auf: ersetzt dort die gleichnamigen Funktionen und Zahlen und legt neue Serienknoten ueber build(only,tausch) – Angaben des Aufrufers gehen vor."""
from moped_s51_rahmen import *
import moped_auspuff as AP
_G={}                                                                            # Namensraum von moped_s51 (SPC, FORMEN ... koennen dort wechseln)
def LP(y,z,x,ebene=115.):
    """Punkt aus dem entzerrten linken Foto (Ebene x=-ebene) -> Ort auf x=-|x|"""
    k=(3441-abs(x))/(3441-ebene);return V3([-abs(x),38+(y-38)*k,748+(z-748)*k])
def RQ(y,z,x,ebene=100.):
    """dasselbe rechts"""
    k=(3481-x)/(3481-ebene);return V3([x,6+(y-6)*k,1188+(z-1188)*k])
def kabelbinder(q,d,r,w=2.6,m='dekorw',kopf=(0,0,1)):
    """Kabelbinder um ein Rohr/Buendel: Ort, Richtung, Radius"""
    M=aim(d,kopf);p=P((lathe([(r-.2,-w/2),(r+1.1,-w/2),(r+1.1,w/2),(r-.2,w/2)],26,.4).xf(M,q),m,None));p.add(ext(rrect(5,4.4,.8),0,4,.6).xf(aim(M[:,1],d),V3(q)+M[:,1]*(r-.2)),m);p.add(ext(rrect(1.1,2.6,.3),0,5.5,.2,k=1).xf(aim(M[:,1]+M[:,0]*.5,d),V3(q)+M[:,1]*(r+3)),m);return p
def zug(q,r=2.8,n=38,m='kabel',huelsen=True,maske=None):
    """Bowdenzughuelle mit Metallhuelsen an beiden Enden"""
    c=spline(q,n);p=P((tube(c,r,-7,caps=None),m,maske))
    if huelsen:
        for a,b in((c[0],c[2]),(c[-1],c[-3])):p+=huelse(r*2+2.2,13,14).xf(aim(unit(b-a)),a-unit(b-a)*2)
    return p
# ---------------------------------------------------------------- Lenker
BC=fp(0,-30,742)                                                                  # Klemmpunkt Lenkermitte
STOPF=fp(0,-OFF,716)                                                              # Loch im Steuerrohr oben: hier tauchen Kupplungs- und Bremszug ein
def klemmbock(x,m='motor'):
    """Lenkerbock aus zwei Gussschalen, Trennfuge 1,5 mm, zwei Zylinderschrauben"""
    p=P();B=lambda x,y,z:smax(s_box(x,y,z,(0,0,-6),(13.5,16.5,30),4.5),-(np.sqrt(y*y+z*z)-10.6),.5)
    p.add(sdf_geo(lambda x,y,z:smax(smax(B(x,y,z),z+.75,.9),-s_ext(np.sqrt(x*x+(np.abs(y)-0)**2)-7,z,-60,-22,1.5),1.5),(-16,-19,-39),(16,19,2),1.5,tris=900),m);p.add(sdf_geo(lambda x,y,z:smax(smax(B(x,y,z),.75-z,.9),-(np.sqrt(x*x+(np.abs(y)-13.2)**2+(z-26)**2)-0),.1),(-16,-19,-2),(16,19,27),1.5,tris=800),m)
    for dy in(-1,1):p.add(rev([(4,-.8),(4,.8)],12).xf(t=(0,dy*12.6,0)),SCHR,.3);p+=bolt(6,10,6.2,typ='inbus').xf(t=(0,dy*11.8,23.8))
    return p.xf(FR,BC+[x,0,0])
HALB=[(0,0,0),(-74,0,0),(-126,-13,70),(-325,-111,48.5)]                            # Serienlenker, linke Haelfte ab BC (Enden x 325, z 966)
def bar(kind='stock'):
    """-> (P, Griffanfang links, Richtung nach aussen)"""
    F=_G['FORMEN']
    if kind!='stock' and kind not in F:return _G['_alt']['bar'](kind)
    if kind=='stock':half,fil=HALB,[0,56,56,0];kx=37.
    else:half,fil=F[kind][:2];kx=41.
    p=P();h=V3(half);R=(h*[-1,1,1])[1:];pts=np.concatenate([h[::-1],R])+BC;p.add(tube(pts,11,28,fil=list(fil[::-1])+list(fil[1:]),step=6),'chrom');e=pts[0];o=unit(pts[0]-pts[1])
    for s in(1,-1):
        p+=klemmbock(s*kx);p.add(lathe([(11,0),(12.4,0),(12.4,1.4),(11,1.4)],28,.3).xf(aim((s,0,0)),BC+[s*(kx+13.6),0,0]),'plastik')
        p.add(lathe([(0,-1),(8,-1),(8,0),(9.6,.6),(9.6,2.4),(0,2.4)][::1],20,.5).xf(aim(-FR[:,2]),BC+[s*kx,0,0]+FR@V3([0,0,-36])),SCHR,.3)
    if kind!='stock' and len(F[kind])>2:                                          # verschraubte Querstrebe
        zq=F[kind][2];b=[(a,c) for a,c in zip(h[:-1],h[1:]) if a[2]<zq<=c[2]][0];k=(zq-b[0][2])/(b[1][2]-b[0][2]);q=b[0]+(b[1]-b[0])*k;d=unit(b[1]-b[0]);p.add(tube([BC+q,BC+q*[-1,1,1]],6.5,18),'chrom')
        for s in(1,-1):e1=BC+q*[-s,1,1];p.add(lathe([(11,-9),(14.5,-9),(14.5,9),(11,9)],28,1).xf(aim(d*[-s,1,1]),e1),'stahl');p+=bolt(6,10,5).xf(aim((0,1,0)),e1+[0,14,0])
    return p,e-o*121,o
def bar_controls(kind):
    if kind!='stock':return _G['_alt']['bar_controls'](kind)
    p,gi,o=bar(kind);M,t=bar_frame(gi,o,unit((0,1,-.17)));mi=V3([-1,1,1.]);hb=lambda:lever('schwarz',.80,spreiz=20.)
    p+=(hb()+switch_left()).xf(M,t)+(hb()+throttle_right()).xf(M,t).mir()
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1]                                        # Kupplungs- und Bremszug: ueber den Lenker in das Steuerrohr
    p+=zug([a+d*18,a+d*34,(-88,BC[1]+4,BC[2]+56),(-44,BC[1]-14,BC[2]+30),(-15,BC[1]-25,BC[2]+2),STOPF+[-5,-3,6],STOPF+[-3,0,-16]],2.9,44)
    b=a*mi;e=d*mi;p+=zug([b+e*18,b+e*34,(92,BC[1]+8,BC[2]+61),(48,BC[1]-10,BC[2]+36),(17,BC[1]-23,BC[2]+6),STOPF+[6,-2,8],STOPF+[4,1,-16]],2.9,44)
    T=(t+M@THR_CABLE[0])*mi;Td=(M@THR_CABLE[1])*mi;ab=lambda s,k:[fp(s*(66-k*3),-40-k*2,716),fp(s*(62-k*4),-34-k,664),fp(s*(50-k*5),-22,604),fp(s*(30-k*3),-16,560)]
    p+=zug([T,T+Td*16,(150,T[1]+14,BC[2]+24),(104,BC[1]+4,BC[2]-2)]+ab(1,0),2.8,40)
    # Kabelbaeume der beiden Schalter: unter dem Rohr entlang, mit Bindern, hinter der oberen Bruecke hinab
    for s,k0 in((-1,V3([-10,4,-70])),(1,V3([-16,2,-52]))):
        q=t+M@k0;q=q if s<0 else q*mi;r=lambda x,dz:np.array([np.interp(abs(x),[74,126,240],[0,-13,-69]),np.interp(abs(x),[60,84,126,240],[0,12,66,57])+dz])+BC[1:]
        w=[q,(s*128,*r(128,-17)),(s*104,*r(104,-19)),(s*84,*r(84,-20))]+ab(s,2 if s>0 else 0);p.add(tube(spline(w,36),3.7,-8,caps=None),'kabel')
        p.add(tube(spline([V3(x)+[0,-5,-3] for x in w],34),1.7,-6,caps=None),'kabel')
        y,z=r(118,0);p+=kabelbinder((s*113,y,z-9),unit((s*.62,-.15,.76)),14.6,2.8,'plastik',(0,-1,.2))
    return p,gi,o,M,t
def brake_cable():
    """Vorderbremszug: aus dem Steuerrohr unten, rechts am Rad vorbei zur Ankerplatte; Maske B = 1 unten (Shader schiebt mit der Einfederung)"""
    w,d=BZ_VORN;w=AF+V3([33+w[2],w[0],w[1]]);d=unit(V3([d[2],d[0],d[1]]));c=[fp(0,-OFF,512),fp(1,-OFF-1,488),fp(18,-52,438),fp(50,-64,372),fp(74,-72,282),fp(80,-86,190),fp(74,-100,112),w+d*42,w+d*17]
    p=zug(c,2.9,46,'gummi_flex',False,lambda V:sstep(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/536,0,1)))
    p.add(lathe([(7,0),(10.5,0),(10.5,7),(6,11),(3,12)],22,1).xf(aim(-FR[:,2]),fp(0,-OFF,503)),'gummi');return p
# ---------------------------------------------------------------- Tacho, Scheinwerferhalter
SPC=V3([50,311.5,972.5]);SPN=unit((0,-.316,.948));SPU=unit(np.cross([1,0,0],SPN))*-1.;SPU=SPU if SPU[1]>0 else -SPU;SPS=.72
def tacho():
    """Tacho D 60 im Kunststoffbecher, der nach unten weiter wird; schmaler Chromring"""
    k=SPS;p=P();p.add(rev(fillet([(27.2,3.2),(29.4,2.6),(30.4,-1),(34.6,-46),(35.6,-52),(35.2,-55),(32.6,-56),(31.8,-58),(31.0,-76),(27,-80),(0,-80)][::-1],[0,3,3,1.5,1,1.4,1.4,3,1,1.6,0],20),48),'plastik')
    for i in range(16):a=2*math.pi*i/16;p.add(ext(ccw(fillet([(-1.7,-7.5),(1.7,-7.5),(1.7,7.5),(-1.7,7.5)],1.2,45,True)),0,1.6,.7,k=1).xf(aim((math.cos(a),math.sin(a),-.05),(0,0,1)),(31.0*math.cos(a),31.0*math.sin(a),-67.5)),'plastik')
    p.add(rev(fillet([(29.6,.6),(30.6,1.0),(30.9,2.6),(30.2,5.0),(28.6,6.6),(26.4,6.8),(25.2,5.4),(25.0,.8)],[0,.6,.8,1.2,1.2,.8,.6,0],18),52),'chrom')
    d=cap(circle(26,52),0);d.UV=(d.V[d.T][:,:,:2]/52.+.5)*[1,-1]+[0,1];p.add(d,'tacho');p.add(rev([(25.4,4.8),(20,5.9),(13,6.8),(6,7.3),(0,7.4)],44),'glas')
    p.add(lathe([(4.2,0),(6.2,0),(6.2,9),(4.6,10),(4.6,22)],16,.6).xf(aim((0,0,-1)),(0,4,-79)),SCHR,.3);return p.xf(aim(_G['SPN'],_G['SPU']),_G['SPC'])
def speedo_brk():
    """Blechhalter von der oberen Bruecke unter den Becher, Tachowelle und Kabel"""
    c,n,u=_G['SPC'],_G['SPN'],_G['SPU'];p=P();a=c-n*81
    if abs(c[0])<20:return _G['_alt']['speedo_brk']()
    f=fp(c[0]-3,-6,711);p.add(sweep(fillet([f+[0,-10,-1],f+[0,16,7],a+u*6-n*2,a-u*14-n*1.2],[0,16,14,0],10),rrect(26,2.6,.9,30),up=(0,.3,1)),'schwarz');p+=bolt(8,13,5).xf(FR,f+FR[:,2]*1.8+[0,-3,0])
    for s in(-1,1):p+=bolt(5,8,3.6,typ='mutter').xf(aim(-n),a-n*3.4+[s*9,0,0]-u*7)
    p+=zug([a+u*4-n*20,a+u*5-n*44,fp(44,16,650),fp(34,2,600),fp(24,-10,558)],3.0,34)
    for i in(-1,0,1):p.add(tube(spline([a+[i*8,0,0]+u*(9-2*i*i),a+[i*7,0,0]+u*10-n*20,a+[i*5-6,10,-54],V3([28+i*5,_G['HLC'][1]-104,_G['HLC'][2]-6])],22),1.6,-7,caps=None),'kabel')
    return p
HLC=V3([0,434,850.]);HLS=(.80,.80,.91);HLN=unit((0,1,.045))
def headlight_brk():
    """Lampenhalter der S51: Blechwinkel unten in der Mitte auf der unteren Bruecke, eine Schraube M8, dazu eine Lasche nach oben; Kabelbuendel zum Steuerkopf"""
    p=P();c=_G['HLC'];n=_G['HLN'];up=unit(np.cross([1,0,0],n));b=c-n*31-up*57.2;f=fp(0,-8,538);g=fp(0,9,541)
    w=fillet([f,g,b-n*22-up*15,b-n*13-up*1.2,b+n*15-up*1.2],[0,16,24,9,0],10);p.add(sweep(w,rrect(40,3,1.1,30),up=(0,-.2,1)),'schwarz')
    for s in(1,-1):p.add(sweep(fillet([f+[s*18.6,6,-2],g+[s*18.6,2,-3],b-n*20-up*17+[s*18.6,0,0]],[0,14,0],12),rrect(2.6,9,.9,30),up=(0,-.2,1)),'schwarz');p+=bolt(8,13,5.4).xf(FR,fp(s*30,-10,535.6))      # Kantung, Bruecke
    p+=bolt(8,13,5.6).xf(aim(-up),b-up*2.7+n*1);p.add(lathe([(4,0),(11,0),(11,3.6),(8,5)],24,.8).xf(aim(up),b-up*.4+n*1),'gummi')
    q=fp(0,6,702);r=c-n*66+up*42;p.add(sweep(fillet([q+[0,-12,0],q+[0,10,2],r-n*6+up*7,r+n*10+up*1.6],[0,10,10,0],10),rrect(24,2.6,.9,30),up=(0,.3,1)),'schwarz');p+=bolt(6,10,4.4).xf(aim(unit(up*.9-n*.45)),r+up*4.6+n*1.5)
    a=c-n*88;p.add(lathe([(7,0),(12,0),(12,3),(9,5),(8,15),(5.5,17)],22,1).xf(aim(-n),c-n*82),'gummi')
    for i in range(5):an=i*1.256;e=V3([math.cos(an),0,math.sin(an)]);p.add(tube(spline([a+e*3.2,a-n*16+e*4,fp(-16+i*3,26,640)+e*3,fp(-14+i*3,2,600),fp(-12+i*4,-16,556)],24),1.5+.35*(i%2),-7,caps=None),'kabel')
    p+=kabelbinder(fp(-10,15,622),unit(fp(-14,2,600)-fp(-16,26,640)),7.2,2.6,'plastik');return p
# ---------------------------------------------------------------- Blinkerarme
BV=fp(HX+17,0,546)                                                               # Blinkerfuss vorn rechts, am Standrohr ueber der unteren Bruecke
def front_blinker(s):
    v=2.4*s;b=V3([s*180,389,768+s*1.5]);a=fp(s*HX,0,546);M=aim((math.sin(rad(v)),1,.03+.02*s));p=blinker().xf(M,b);e=b+M@V3([0,0,-34])-[s*13,0,0]
    p.add(tube([a+[s*16,0,0],e],5.6,18),'chrom');d=unit(e-a);p.add(lathe([(5.6,0),(8.8,0),(8.8,8),(7.2,10),(5.6,10)],22,.8).xf(aim(-d),e+d*4),SCHR,.3)
    p.add(lathe([(16,-8),(19.4,-8),(19.4,8),(16,8)],44,1.1).xf(FR,a),'chrom');k=unit(FR[:,1]*-1.)                                               # Klemmring am Standrohr, Schraube hinten
    for t in(-1,1):p.add(ext(rrect(15,15,3),-1.5,1.5,.7,k=2).xf(aim((1,0,0),k),a+k*23+[t*3.6,0,0]),'chrom')
    p+=bolt(6,10,4.4).xf(aim((s,0,0)),a+k*25+[s*5.1,0,0]);p+=bolt(6,10,4.4,typ='mutter').xf(aim((-s,0,0)),a+k*25-[s*5.1,0,0])
    p.add(tube(spline([e-[s*2,14,8],e-[s*22,26,16],a+[s*18,-26,-14],fp(s*52,-30,528)],20),1.9,-7,caps=None),'kabel');return p
def rear_blinker(s):
    b=V3([s*135,-932+s*1.5,597]);M=aim((math.sin(rad(-2*s)),-1,.02));p=blinker().xf(M,b);e=b+M@V3([0,0,-35])-[s*13,0,0];a=V3([s*30,-893,603.]);d=unit(e-a);p.add(tube([a,e],5.6,18),'schwarz')
    for q,k in((a+d*4,1),(e+d*4,-1)):p.add(lathe([(5.6,0),(9,0),(9,7),(7.4,9),(5.6,9)],22,.8).xf(aim(d*k),q),SCHR,.3)
    p.add(tube(spline([e+[-s*3,16,-9],e+[-s*24,26,-14],(s*62,-880,592),(s*40,-880,597)],18),1.9,-7,caps=None),'kabel');return p
# ---------------------------------------------------------------- Bedienteile links
def fett(o,r=26.,s=.75):
    """Oelmaske um eine Welle (y,z)"""
    return lambda V,N:s*np.clip(1.25-np.hypot(V[:,1]-o[1],V[:,2]-o[2])/r,0,1)
def schalten(o):
    """Fussschalthebel: Klemmring auf der Welle, geschmiedetes Flacheisen, Gummi quer"""
    p=P();x=-122.;Q=lambda y,z:LP(y,z,abs(x));c=spline([Q(-104,293.5),Q(-82,290),Q(-50,281),Q(-14,265),Q(10,250.5),Q(24,250),Q(33,252)],34);t=np.linspace(0,1,34);b=np.interp(t,[0,.18,.42,.72,.86,1],[11,13.2,11.5,8.4,7.0,6.6]);d=np.interp(t,[0,.2,.8,1],[5.6,5.2,4.2,4.2]);m=dict(b=None,oel=fett(o,34),abrieb=lambda V,N:.7*sstep(-40,10,V[:,1]))
    p.add(flachstab(c,b,d,18,3.4),'stahl',m)
    def ring(X,y,z):h=np.sqrt((y-o[1])**2+(z-o[2])**2);k=smin(smax(h-15.2,np.abs(X-x)-8.2,1.8),s_box(X,y,z,(x,o[1]-14.5,o[2]+4),(7.6,9,9.5),2.4),4);return smax(smax(k,-(h-6.9),.5),-s_box(X,y,z,(x,o[1]-19,o[2]+4),(9,17,.9),.2),.5)
    p.add(sdf_geo(ring,(x-10,o[1]-26,o[2]-17),(x+10,o[1]+17,o[2]+17),1.5,tris=1300),'stahl',m);p.add(rev([(6.8,-108),(6.8,-131),(5.9,-132.2),(0,-132.2)],20).flip().xf(AX,(0,o[1],o[2])),'bruenier',dict(b=.2,oel=.5));p+=bolt(6,10,5).xf(aim((0,0,1)),(x,o[1]-18,o[2]+13.4));p+=bolt(6,10,4.4,typ='mutter').xf(aim((0,0,-1)),(x,o[1]-18,o[2]-5.4))
    g=Q(29,251);p.add(rev([(5,0),(5,48)],14).xf(aim((-1,0,0)),g+[3,0,0]),'stahl');pr=[(5,2),(11.6,2),(12.8,3.2),(12.8,5.6),(11.5,6.6)]
    for i in range(6):z=8+i*5.4;pr+=[(11.6,z),(12.7,z+.9),(12.7,z+3.0),(11.6,z+3.9)]
    p.add(rev(pr+[(12.2,41.4),(13.3,42.4),(13.3,45.4),(12,47),(5,47.4),(0,47.4)],26).xf(aim((-1,0,0)),g),'gummi',dict(b=None,abrieb=.6));return p
def treten(o):
    """Kickstarter: Klemmstueck mit Mutter, verchromtes Rohr, Bogen, klappbarer Tritt quer"""
    p=P();x=-104.;c=V3([x,o[1]-6,o[2]+21]);k=unit(LP(-93,374,113)-LP(-101,312,106));f=lambda X,y,z:smax(smax(smin(smax(np.sqrt((y-o[1])**2+(z-o[2])**2)-14.5,np.abs(X-x)-8.6,2),s_box(X,y,z,(x,o[1]-11,o[2]+14),(8.2,18,9.5),3.5),5),-(np.sqrt((y-o[1])**2+(z-o[2])**2)-7),.5),-s_box(X,y,z,(x,o[1]-26,o[2]+7),(10,22,.9),.2),.5)
    p.add(sdf_geo(lambda X,y,z:smin(f(X,y,z),s_cap(X,y,z,c,c+k*24,9.4,9.0),4),(x-11,o[1]-32,o[2]-17),(x+12,o[1]+18,o[2]+50),1.6,tris=1800),'stahl',dict(b=None,oel=fett(o,36)));p+=bolt(8,13,6.5).xf(aim((0,0,1)),(x,o[1]-22,o[2]+23.4));p+=bolt(8,13,6,typ='mutter').xf(aim((0,0,-1)),(x,o[1]-22,o[2]+4.6))
    q=[c+k*10,LP(-90,402,118),LP(-168,403,126),LP(-256,404,129)];p.add(tube(q,[(0,7.4),(.55,7.2),(1,6.6)],20,fil=[0,26,90,0],step=7),'chrom',dict(b=None,oel=lambda V,N:.5*np.clip(1-(V[:,2]-o[2]-34)/22,0,1)));e=q[-1];r=V3([e[0],e[1]-7,e[2]-5])
    p.add(sdf_geo(lambda X,y,z:smax(smin(s_cap(X,y,z,e+[0,6,0],r,7.6,8.6),s_cyl(X,y,z,r+[9,0,0],r-[9,0,0],9.6,1.6),3),-(np.sqrt((y-r[1])**2+(z-r[2])**2)-4),.5),r-[13,14,13],r+[13,26,17],1.6,tris=800),'chrom')
    p.add(rev([(3.9,-12),(3.9,54)],12).xf(aim((-1,0,0)),r),'stahl');pr=[(4,11),(10.2,11),(11,12)]
    for i in range(6):z=13.5+i*6.2;pr+=[(11,z),(11,z+3.6),(10.0,z+4.5),(10.0,z+5.4)]
    p.add(rev(pr+[(11,50.4),(11,53),(10,54.6),(4,54.6)],26).xf(aim((-1,0,0)),r),'gummi',dict(b=None,abrieb=.5));p+=bolt(8,15,3.4,typ='slot').xf(aim((-1,0,0)),r-[54.4,0,0]);p+=bolt(8,13,4,typ='mutter').xf(aim((1,0,0)),r+[9.4,0,0]);return p
# ---------------------------------------------------------------- Fussbremse, Staender, Rasten
PED=V3([0,-250,216.])                                                            # Bremswelle
def brakepedal():
    """Fussbremse: Welle unter dem Schwingenlager, Rundstahl mit Schwanenhals hinter dem Auspuff, Trittplatte mit Querrippen, Hebel links"""
    p=P();m='schwarz';y0,z0=PED[1:];q=[(66,y0,z0),(82,y0-2,z0+3),(88,-272,250),(90,-262,279),(93,-245,272),(97,-224,226),(100,-196,220),(101,-60,221),(112,-34,229),(120,-20,237),(121,2,250)];p.add(tube(q,5.2,18,fil=[0,9,18,12,12,26,20,30,24,20,0],step=8),m,dict(b=None,abrieb=lambda V,N:.5*sstep(-120,-20,V[:,1])))
    d=unit((0,.80,.60));n=unit((0,-.60,.80));M=np.stack([V3([1,0,0]),d,n],1);c=V3([121,-8,247.]);p.add(ext(rrect(36,29,4),0,2.8,1.0,k=2).xf(M,c+n*4),m,dict(b=None,abrieb=.5))
    for i in range(6):p.add(sweep([(-15.6,0,0),(15.6,0,0)],V3([(-1.5,0),(1.5,0),(.75,2.0),(-.75,2.0)]),up=(0,0,1)).xf(M,c+n*6.6+d*(i*4.7-11.8)),'stahl',dict(b=None,abrieb=.9))
    p+=raupe([c+n*4+d*11+[-4.5,0,0],c+n*4-d*12+[-4.5,0,0]],.9,offen=True);p.add(rev([(9,-70),(9,68)],22).xf(AX,PED),m)
    for x in(-58,56):p.add(lathe([(9,-4),(13,-4),(13,4),(9,4)],26,.8).xf(AX,(x,y0,z0)),m,dict(b=None,oel=.6))
    a=V3([-72,y0,z0]);b=V3([-74,-205,305.]);u=unit(b-a);l=np.linalg.norm(b-a);o=fillet([(-14,-10),(-6,-15),(12,-13),(14,4),(9.5,l*.5),(9,l+4),(-9,l+4),(-10,l*.5)],[9,8,9,12,30,8,8,30],12,True);v=unit(np.cross(u,[1,0,0]));N=np.cross(v,u);p.add(ext(o,-2.2,2.2,.9,[circle(4.2,14,(0,l*.42)),circle(4.2,14,(0,l*.66))],k=2).xf(np.stack([v,u,N],1),a),m);p+=bolt(8,13,5).xf(aim((-1,0,0)),a+[-2.2,0,0])
    p.add(spring((-66,-194,240),(-66,-191,274),5.6,1.1,11,5,9),SCHR,.45);p.add(tube([(-66,-194,274),(-66,-190,286),(-72,-196,294)],1.1,6,fil=5),SCHR,.45);p.add(tube([(-66,-194,240),(-66,-197,228),(-60,-200,221)],1.1,6,fil=5),SCHR,.45);return p
STO=V3([0,-150,200.])                                                            # Staenderlager
@cached
def _staender_guss():
    """Lagergabel des Staenders mit Bogen zwischen den Beinen (Guss)"""
    K=V3([27,-141,160.]);F=V3([97,-101,14.]);e=unit(F-K);n=unit(np.cross(e,V3([1.,0,0])));n=n if n[1]>0 else -n;u0=unit(V3([0,K[1]-STO[1],K[2]-STO[2]]))
    def f(x,y,z):
        X=np.abs(x);v=(y-STO[1])*u0[1]+(z-STO[2])*u0[2];c=(y-STO[1])*n[1]+(z-STO[2])*n[2]
        d=smax(smax(v-66,24-v,3),smax(X-(31+.45*np.clip(v-24,0,60)),np.abs(c)-14.5,3.5),3);d=smax(d,-(np.sqrt(x*x+((v-78)/.9)**2)-25),3);d=smax(d,-smax(smax(X-19,np.abs(v-37)-6.5,3),-(c+3.5),2),1.5)
        g=smax(smin(s_cyl(x,y,z,STO+[-36,0,0],STO+[36,0,0],19.5,2.5),smax(np.abs(c)-11,smax(-v,v-34,2),2),6),18-X,1.5);g=smax(g,X-36,2);d=smin(d,g,4);return smax(d,-(np.sqrt((y-STO[1])**2+(z-STO[2])**2)-14.3),.6)
    return sdf_geo(f,(-64,-176,118),(64,-108,224),1.9,tris=1900),K,F,e,n,u0
def mainstand():
    """Kippstaender aus Alu-Guss: Lagergabel, zwei gespreizte Beine mit U-Profil (Rinne vorn), Fuesse mit Rippen; Zugfeder und Trittnase links"""
    guss=dict(b=None,oel=lambda V,N:np.where(V[:,2]>120,.35*np.clip((V[:,2]-120)/60,0,1),-.5))
    p=P();g,K,F,e,n,u0=_staender_guss();p.add(g,'motor',guss);l=float(np.linalg.norm(F-K))
    U=ccw(fillet([(-14,-17),(14,-17),(15.5,15.5),(10.8,15.5),(8.6,-6),(-8.6,-6),(-10.8,15.5),(-15.5,15.5)],[4,4,1.6,1.6,3.4,3.4,1.6,1.6],13,True))      # Beinprofil: Rinne nach vorn
    for s in(1,-1):
        E=V3([s,1,1.]);t=np.linspace(-.07,1.05,8);p.add(sweep(np.stack([(K+(F-K)*q)*E for q in t]),U,up=tuple(n*E),scale=np.stack([1-.34*np.clip(t,0,1),1-.30*np.clip(t,0,1)],1)),'motor',guss)
        p.add(platte(fillet([(-12.5,-14),(12.5,-14),(12.5,12),(-12.5,12)],4.5,20,True),0,8,3.0,3,(),12.,True).xf(t=(s*(F[0]+2),F[1]+1,.8)),'motor',guss)
    for s in(1,-1):
        p+=bolt(8,13,5.4,typ='hex' if s>0 else 'mutter').xf(aim((s,0,0)),(s*36,STO[1]+u0[1]*24,STO[2]+u0[2]*24-2))
    a=V3([-60,-122,92.]);b=V3([-106,-126,94.]);p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,a,b,9,6.4),s_cyl(x,y,z,b+[6,0,0],b-[7,0,0],7.6,2),4),(-122,-142,78),(-46,-106,110),1.9,tris=600),'motor')
    h0=V3([-41,-161,170.]);h1=V3([-41,-262,206.]);d=unit(h1-h0);p.add(spring(h0+d*13,h1-d*12,8.4,1.75,17,5,10),SCHR,.55)
    for q,k in((h0,1),(h1,-1)):p.add(tube([q+d*k*14+[0,0,7.5],q+d*k*9+[0,0,2],q+d*k*1,q-d*k*5+[4,0,-3],q-d*k*1+[9,0,-3]],1.75,8,fil=4),SCHR,.55)
    p+=bolt(8,13,5).xf(aim((-1,0,0)),h0+[-1,0,-2]);return p
PH=V3([136,-417,288.]);PD=unit((.02,.335,.94))                                     # Gelenk der Beifahrerraste, Richtung hochgeklappt
def passpeg(s,L=96):
    """Beifahrerraste mit 19 Ringen und Blechkappe, hochgeklappt; Ursprung = Gelenk"""
    p=P();h=PH*[s,1,1];d=PD*[s,1,1];M=aim(d,(0,1,0));N=max(8,int((L-14)/4.6));st=(L-13)/N
    p.add(sdf_geo(lambda x,y,z:smax(smin(smax(np.hypot(x,z)-8.2,np.abs(y)-6.6,1.5),smax(np.hypot(x,y)-7.4,np.abs(z-10)-11,1.5),4),-(np.hypot(x,z)-4.1),.3),(-10,-9,-10),(10,9,24),1.5,tris=520).xf(np.stack([np.cross([0,1,0],d),unit(V3([0,1,0])-d*d[1]),d],1),h),'stahl')
    pr=[(7,15),(14,15.2),(16.4,16.4),(16.4,18.6)]
    for i in range(N):z=19.5+i*st;pr+=[(14.6,z),(16.2,z+st*.24),(16.2,z+st*.62)]
    e=19.5+N*st;pr+=[(14.8,e),(14.8,e+.6)];p.add(rev(pr,28).xf(M,h),'gummi',dict(b=None,abrieb=.35));p.add(rev(fillet([(14.8,e+.2),(17.8,e+.3),(18.2,e+1.6),(18.0,e+4.4),(15,e+6.6),(8,e+7.6),(0,e+7.8)],[0,1,1,2,5,6,0],22),28).xf(M,h),SCHR,.32);return p
def rasthalter():
    """Gabelbleche der Beifahrerrasten am Rastenausleger (fest am Rahmen)"""
    p=P()
    for s in(1,-1):
        h=PH*[s,1,1]
        for t in(-1,1):p.add(ext(fillet([(-26,-16),(8,-16),(11,-4),(9,10),(-8,12),(-26,14)],[2,7,8,7,8,2],14,True),-1.4,1.4,.6,k=2).xf(np.stack([V3([s,0,0]),V3([0,0,1.]),V3([0,-s,0])],1),h+[0,t*9,0]),SCHR,.28)
        p.add(ext(rrect(20.6,30,1.4),-1.4,1.4,.6,k=2).xf(aim((s,0,0),(0,0,1)),h+[-s*25,0,-1]),SCHR,.28);p+=bolt(8,13,5).xf(aim((0,1,0)),h+[0,10.4,0]);p+=bolt(8,13,5.6,typ='mutter').xf(aim((0,-1,0)),h+[0,-10.4,0]);p+=raupe([h+[-s*26,-9,-14],h+[-s*26.4,-9,12]],.8,offen=True)
    return p
RO=V3([86,-127,252.5]);RD=unit((1,-.02,.10))                                       # Fahrerraste: Anfang, Richtung
def fussraste(s):return footpeg(100).xf(aim(RD*[s,1,1]),RO*[s,1,1])
# ---------------------------------------------------------------- Schwinge
def swingarm():
    """Schwinge aus gepressten Holmen, Kettenspanner, Achse, Kettenkasten mit Schlaeuchen, Bremsstange, Bremslichtkabel"""
    p=P();m='schwarz';p.add(rev(fillet([(17,-57),(20.5,-57),(20.5,57),(17,57)],.8,40),36).xf(AX,PIV),m,dict(b=None,oel=lambda V,N:.7*np.clip(1-(57-np.abs(V[:,0]))/9.,0,1)))
    ys=[-212,-236,-300,-396,-470,-540,-582,-612,-650];zo=[318,323.5,315,303.5,295,286.5,283.5,285,284];zu=[300,300,288,268,260,256,252.5,250,250];X=[48,60,74,82,82,82,82,82,82]
    c=spline([(x,y,(a+b)/2) for x,y,a,b in zip(X,ys,zo,zu)],30);hh=np.interp(-c[:,1],-V3(ys),(V3(zo)-V3(zu)))/30.
    for s in(1,-1):
        q=c*[s,1,1];p.add(sweep(q,rrect(19,30,6.5,15),up=(0,0,1),scale=np.stack([np.interp(-c[:,1],[212,300,560,650],[1.05,1.,1.,.84]),hh],1)),m);p+=raupe([(s*57.8,-205-21*math.cos(a),307+21*math.sin(a)) for a in np.linspace(-2.2,2.2,12)],1,offen=True)
        p+=raupe([V3([s*(x+.2),y,z+h*15-.6]) for (x,y,z),h in zip(c[1:14:2],hh[1:14:2])],.55,offen=True)                    # Naht der beiden Schalen, oben
        o=fillet([(-576,286),(-576,251),(-652,250),(-656,254),(-656,280),(-652,284)],[8,6,5,3,3,5],14,True);sl=fillet([(-596,263.6),(-596,276.4),(-640,276.4),(-640,263.6)],6,20,True);p.add(ext(o,-2,2,.9,[sl],k=2).xf(SX,(s*92.4,0,0)),m)            # Ausfallende mit Langloch
        p.add(lathe([(6.6,0),(13.5,0),(13.5,2.6),(6.6,2.6)],26,.5).xf(aim((s,0,0)),(s*94.4,-WB,ZA)),SCHR,.3);p+=bolt(12,19,9.5,typ='mutter' if s<0 else 'hex',washer=False,ueber=7).xf(aim((s,0,0)),(s*97,-WB,ZA))
        p.add(tube([(s*97.6,-WB-9,ZA),(s*97.6,-668,ZA-1)],3,12),'gelbzink',.35);p.add(lathe([(5.8,-3),(9.6,-3),(9.6,3),(5.8,3)],22,.7).xf(AX,(s*97.6,-WB,ZA)),'gelbzink',.3);p.add(ext(rrect(20,24,3),-1.5,1.5,.6,k=2).xf(aim((0,-1,0)),(s*93.5,-657,ZA-2)),SCHR,.3);p+=bolt(6,10,5,typ='mutter',ueber=4).xf(aim((0,-1,0)),(s*97.6,-658.6,ZA-1))
        p.add(lathe([(13.5,74),(13.5,90),(9,91.2)],26,1).xf(aim((s,0,0)),(0,SHU[1],SHU[2])),m);p.add(ext(fillet([(-22,-14),(22,-14),(15,10),(-15,10)],[4,4,13,13],14,True),-2,2,.8,k=2).xf(SX,(s*88.6,SHU[1],SHU[2]-5)),m)
    p.add(rev([(6,-94),(6,94)],16).xf(AX,AR),'bruenier')
    for s in(1,-1):p.add(lathe([(9,33.5),(9,73)],22,0).xf(aim((s,0,0)),AR),'stahl')
    p+=chaincase(101,71,-62,90.,True,'plastik').xf(t=AR);y=AR[1]+108
    p+=chainhose((50,y,ZA+71),(50,-103,334),0,5,[(50,y+62,ZA+70),(50,-378,338),(50,-246,336),(50,-140,335)],27.0,25);p+=chainhose((50,y,ZA-62),(50,-100,271),0,5,[(50,y+62,ZA-59),(50,-378,226),(50,-262,245),(50,-138,266)],24.0,20)
    # Bremsgestaenge links: Stange, Feder, Einstellmutter am Hebel der Ankerplatte
    h=AR+V3([-33-BZ_HINTEN[2]-2.5,-BZ_HINTEN[0],BZ_HINTEN[1]]);a=V3([-80,-207,303]);d=unit(h-V3([-78,-300,286]));p.add(tube([a+[8,0,0],a,(-79,-232,299),(-78,-300,287),(-70,-560,232),h+[0,30,3],h+[0,-30,-3]],3,14,fil=[0,3,30,60,60,20,0]),SCHR,.34);p.add(gewinde(6,26).xf(aim((0,-1,-.1)),h+[0,-6,-.6]),SCHR,.3)
    p.add(spring(h+[0,40,4],h+[0,7,.7],5.6,1.1,9,5,9),SCHR,.4);p.add(lathe([(0,-7),(5.5,-7),(5.5,7),(0,7)],18,.7).xf(AX,h),'gelbzink',.3);q=P((lathe([(3,0),(6.6,0),(6.6,5),(5,9),(3,9)],18,.8),'gelbzink',.35));q.add(ext(fillet([(-13,1),(13,1),(15,8),(9,9),(-9,9),(-15,8)],[2,2,3,3,3,3],16,True),-1.3,1.3,.6).xf(rotm((1,0,0),90)),'gelbzink',.35);p+=q.xf(aim((0,-1,-.1)),h+[0,-13,-1.3])
    # beiges Bremslichtkabel oben auf dem linken Holm, drei weisse Binder
    f=lambda y:np.array([np.interp(-y,-c[:,1],c[:,k]) for k in(0,2)]);L=[(-82-(2 if i%2 else -1.5),y,f(y)[1]+np.interp(-y,-c[:,1],hh)*15+1.6+(1.8 if i%2 else 0)) for i,y in enumerate(range(-250,-606,-32))];L=[(-60,-214,326)]+L+[(-70,-622,292),(-52,-632,296)];p.add(tube(spline(L,46),1.6,-6,caps=None),'keramik',None)
    for y in(-318,-479):
        x,z=f(y);k=float(np.interp(-y,-c[:,1],hh))*15+2.2;o=fillet([(-10.6,-k),(10.6,-k),(10.6,k+1.4),(-10.6,k+1.4)],6,16,True);p.add(sweep(np.stack([-x+o[:,0],np.full(len(o),float(y)),z+o[:,1]],1),V3([(-.55,-1.8),(.55,-1.8),(.55,1.8),(-.55,1.8)]),closed=True,up=(0,1,0)),'dekorw');p.add(ext(rrect(5,5,.8),0,3.8,.5).xf(aim((-1,0,0),(0,1,0)),(-x-10.4,y,z+4)),'dekorw')
    return p
def motorzuege():
    """Kupplungszug und Tachowelle rechts am Motor, Lage nach Foto; ersetzen die beiden Zuege aus frame_bits"""
    p=P();e=EN;b=A_(52,387.5);a=e+[58,b[0]+18,b[1]+6.6];f=lambda *q:e+ZF@V3(q);c=spline([a,f(63,-50,118),f(68,-62,150),f(68,-66,190),f(64,-64,230),f(54,-46,275),f(38,-6,325),(24,262,600),(12,318,632),(6,331,664),STOPF*0+fp(-4,-OFF-2,498)],56)          # hinter dem Zylinder hoch: vorn stehen die grossen Rippen der Tuningkoepfe
    p.add(tube(c,2.9,-9,caps=None),'kabel');i=int(np.argmin(np.linalg.norm(c-f(54,-46,275),axis=1)));p.add(lathe([(2.9,-8.5),(4.4,-8.5),(4.4,8.5),(2.9,8.5)],16,.7).xf(aim(c[i+1]-c[i-1]),c[i]),'plastik')
    q=A_(-76,319);o=e+[66.5,q[0],q[1]];p.add(tube(spline([o+[0,.6,31],o+[0,3,62],(65,-69,423),(63,-57,478.5),(58,-38,530),(48,0,579),(41,41,615),(35,82,645),(29,150,680),(24,230,708),fp(18,-OFF-4,580)],44),3.0,-9,caps=None),'kabel');p.add(lathe([(3.0,0),(4.0,0),(4.0,12),(3.0,13)],14,.5).xf(aim((0,.03,1)),o+[0,.6,29]),SCHR,.2);return p
def kleinteile():
    """frame_bits der S51 ohne Kupplungszug und Tachowelle (kommen aus motorzuege), dazu Rastengabeln und Schwingenmuttern"""
    b=_G['frame_bits']();nah=lambda g,q,r=9.:np.linalg.norm(g.V-V3(q),axis=1).min()<r
    p=P(*[t for t in b.it if not((t[1]==KABEL and (nah(t[0],(60,262,480)) or nah(t[0],(46,-34,540),6.))) or (t[1]=='gummi' and np.linalg.norm((t[0].V.min(0)+t[0].V.max(0))/2-V3([65,226,440]))<8.))]);return p+motorzuege()+rasthalter()+zentralmuttern()
def zentralmuttern():
    """Schwingenbolzen: grosse gelb verzinkte Mutter und Scheibe D 28"""
    p=P()
    for s in(1,-1):p.add(lathe([(7,0),(14,0),(14,2.6),(7,2.6)],28,.5).xf(aim((s,0,0)),(s*62.6,*PIV[1:])),'gelbzink',.35)
    return p
# ---------------------------------------------------------------- Ansaugung, Abgas
def intake_hose():
    """kurzer Gummistutzen zwischen Vergaser und Luftberuhigungskasten mit Schlauchschelle"""
    ca=EN+[0,-68,144];a=ca+[0,-30,0];b=V3([0,-90,450.]);n=30;r=[(0,19.4),(.26,19.6),(.32,18),(.42,18.2),(.52,22),(.62,22.4),(.72,19),(.84,19.4),(1,22)];p=P((tube(spline([a,a*.5+b*.5,b],n),V3(r),30,caps=None),'gummi',None))
    p.add(lathe([(18.8,-4.5),(20.9,-4.5),(20.9,4.5),(18.8,4.5)],40,.6).xf(aim((0,-1,0)),a+[0,-6,0]),SCHR,.35);p+=bolt(5,8,3.6,typ='slot',washer=False).xf(aim((1,0,.2)),a+[8,-6,20]);p.add(ext(rrect(10,8,2),-6,6,1).xf(aim((1,0,.2)),a+[1,-6,21.6]),SCHR,.35);return p
PORT=EN+zp(*AUSLASS);PF=ZF[:,1]
HDR=[PORT-PF*6,PORT+PF*16,(5,178,318),(11,177,288),(24,167,252),(46,147,221),(76,113,205),(106,76,202.5),(127,42,203.5),(135,18,204.5)]
FL=V3(HDR[-1],float);_l=lambda q:V3(q,float)*[-1,1,1]
_S=[(136,-138,206),(136,-299,219),(136,-655,237),(136,-845,245),(136,-870,246.4)]
WEGE={'stock':[FL]+_S,'leer':[FL]+_S,'doppel':[FL]+_S,'_links':[(-136,-126,190),(-136,-190,205)]+[_l(q) for q in _S[1:]],'_bruecke':[(135,-12,205),(134,-38,200),(116,-63,186),(82,-76,168),(0,-80,157),(-82,-78,163),(-122,-96,180),(-135,-130,190)],
'sport':[FL,(140,-110,205),(151,-330,218),(157,-440,226),(157,-620,264),(154,-860,329)],'kurz':[FL,(137,-40,194),(143,-110,191),(155,-200,208),(154,-300,213),(150,-450,222)],'flammen':[FL,(140,-100,205),(149,-280,211),(156,-450,231),(166,-600,270)],
'resonanz':[FL,(140,-110,202),(145,-290,205),(144,-420,212),(146,-510,229),(148,-650,261),(148,-890,293)],'dreh':[FL,(144,-110,204),(151,-210,209),(146,-310,216),(144,-420,214),(143,-560,229),(143,-700,244)],'reso2':[FL,(139,-110,206),(147,-270,209),(150,-400,213),(151,-510,229),(149,-640,272),(147,-770,327),(147,-870,372)],
'titan':[FL,(139,-110,203),(142,-290,206),(139,-420,210),(144,-510,226),(149,-640,262),(151,-770,305),(154,-890,347)],'gp130':[FL,(134,-110,203),(138,-270,203),(139,-400,205),(148,-510,216),(157,-600,241),(159,-700,291),(158,-850,367)],'gp':[FL,(134,-110,203),(138,-270,203),(139,-400,205),(148,-510,216),(157,-600,241),(159,-700,291),(158,-850,367)],
'hoch':[FL,(141,-90,203),(148,-190,207),(159,-268,246),(170,-326,334),(176,-390,428),(176,-490,473),(173,-640,497),(169,-860,534)],'hochreso':[FL,(140,-90,200),(147,-190,202),(156,-258,236),(162,-303,335),(168,-342,448),(180,-418,506),(188,-520,514),(178,-660,527),(164,-845,560)]}
def halter_s51(art,b,x,r):
    """Aufhaengung am Rahmen fuer die Schelle bei Weg x (Rohrradius r): Strebe vom oberen Federbeinbolzen, unten flachgedrueckt zwischen den Schellenlappen"""
    p=P();m='schwarz'
    if art=='_spule':return _G['_alt']['halter_s51'](art,b,x,r)
    k=-1 if b.p(x)[0]<0 else 1;q=b.p(x)*[k,1,1];xk=q[0]
    if art in('stock','_links'):
        o=V3([128,SHO[1],SHO[2]]);u=V3([xk,q[1],q[2]+r+17]);v=[o+[0,-14,3],(xk-3,-522,650.5),(xk-1,-558,626),(xk,-569,580),(xk,-590,400),u+[0,0,34]];p.add(tube(v,6.9,14,fil=[0,26,40,60,160,0],step=18),m)
        for c,w,d in((o,v[0],1),(u,v[-1],1)):                                      # flachgedrueckte Enden
            w=V3(w,float);p.add(sdf_geo(lambda X,y,z:smax(smin(smax(s_cap(X,y,z,c,c+(w-c)*.55,11.5,8.5),np.abs(X-c[0])-1.7,1.2),s_cap(X,y,z,c+(w-c)*.62,w+(w-c)*.3,3.6,5.8),6),-(np.hypot(y-c[1],z-c[2])-4.2),.4),np.minimum(c,w)-[9,15,15],np.maximum(c,w)+[9,18,18],1.7,tris=420),m)
        p+=bolt(10,17,7,dreh=20).xf(aim((1,0,0)),o+[1.8,0,0]);return p if k>0 else p.mir()
    if art in('kurz','flammen'):p.add(tube([(118,-428,330),(132,-426,330),(xk,-424,322),(xk,q[1],q[2]+r+44),(xk,q[1],q[2]+r+8)],6.5,12,fil=[0,10,16,30,0],step=22),m)
    else:
        w=q[1]<-560;p.add(tube([(108,SHO[1]-6,SHO[2]-2),(xk,-512,644)]+([(xk,-566,628),(xk,min(-598,q[1]+10),560)] if w else [(xk,-540,600)])+[(xk,q[1],q[2]+r+34),(xk,q[1],q[2]+r+8)],7,12,fil=[0,12,24,30,30,0] if w else [0,14,24,30,0],step=22),m)
    p.add(ext(rrect(24,30,4,30),-1.8,1.8,.7).xf(aim((1,0,0)),(xk,q[1],q[2]+r+9)),'chrom');p+=bolt(8,13,5).xf(aim((1,0,0)),(xk+2,q[1],q[2]+r+13));p+=bolt(8,13,5,washer=False).xf(aim((-1,0,0)),(xk-2,q[1],q[2]+r+13));return p if k>0 else p.mir()
ABGAS=AP.Abgas(HDR,WEGE,halter_s51,PORT,15.2)
def spiegel(M,t):
    """Rundspiegel: Fuss auf der Kupplungsarmatur, Stange nach aussen und oben, Glas leicht nach oben zum Fahrer"""
    f=t+M@V3([14,20,-30.]);z=lambda *q:tuple(V3(q,float)-f);return mirror_round(105,[(0,0,4),(0,0,20),z(-327,204,1094),z(-347,176,1103)],z(-350,152,1111),(.12,-.97,.17),.5).xf(t=f)
# ================================================================ Anschluss an moped_s51
ERSATZ='bar bar_controls brake_cable speedo_brk headlight_brk front_blinker rear_blinker brakepedal mainstand passpeg swingarm intake_hose halter_s51 BC SPC SPN SPU HLC HLN BV PORT PF HDR FL WEGE ABGAS'.split()
def s51(G):
    """ersetzt die Technikteile im Namensraum von moped_s51 und umhuellt build()"""
    if G.get('_TK'):return
    _G.clear();alt={k:G[k] for k in ERSATZ+['build','kickstarter','gearlever']};H=globals()
    for k in ERSATZ:G[k]=H[k]
    G['kickstarter']=treten;G['gearlever']=schalten;G['_alt']=alt;G['_TK']=True;H['_G']=G
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),VDREH),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0])
    def build(only=None,tausch=None):
        eigen=dict(tausch or {});s50='anb_blinker_vl' in eigen;d={};O={}
        for q,s in(('l',-1),('r',1)):
            e=V3([s,1,1.]);d.update({'fussrasten__stock__'+q:lambda s=s:fussraste(s),'ik_foot_'+q:V3([s*138,-127,274]),'anb_raste_'+q:RO*e,'ik_pass_foot_'+q:V3([s*184,-398,313])});O.update({'fussrasten__stock__'+q:RO*e,'fussraster_'+q:PH*e})
        d.update({'bremsen__stock__v':lambda:bv(brake_plate('stock','s51v')),'bremsen__stock__h':lambda:bh(brake_plate('stock','s51h')),'tacho__stock':tacho,'frame.kleinteile':kleinteile})
        d['speedo_nadel']=lambda:needle().xf(S=(SPS,SPS,SPS)).xf(np.stack([np.cross(G['SPU'],G['SPN']),G['SPU'],G['SPN']],1),G['SPC'])
        if 'daempfer__stock' not in eigen:d['daempfer.bauart']='huelse'
        for v in('stock','led'):d['scheinwerfer__'+v]=lambda v=v:headlight(v).xf(S=HLS).xf(aim(G['HLN']),G['HLC'])
        if s50:d['steer.lampenhalter']=alt['headlight_brk'];d.pop('tacho__stock');d.pop('speedo_nadel')
        if 'lenker' not in eigen:                                                 # Spiegel passt nur zum Serienlenker der S51
            B0=bar('stock');M,t=bar_frame(B0[1],B0[2],unit((0,1,-.17)));d['spiegel__stock']=lambda:spiegel(M,t)
        if 'scheinwerfer__stock' in eigen and not s50:                              # Enduro: eigene Lampe mit Gitter auf das Mass der S51 bringen
            lp=eigen['scheinwerfer__stock'];eigen['scheinwerfer__stock']=lambda k=.82:lp().xf(t=G['HLC']*(1-k),S=(k,k,k))
        O['brake_pedal']=PED;O['kickstand']=STO;N=alt['build'](only,{**d,**eigen})
        for n in N:
            if n.name in O and n.name not in eigen:n.o=V3(O[n.name],float)
        return N
    G['build']=build
