#!/usr/bin/env python3
"""Zubehoer Jetforce, Teil 5 (0.2.4): Antrieb und Motor sichtbar (Variodeckel, Filter, Zylinder, Vergaser), Fahrwerk, Halter, Licht.
Deckel, Filterkasten, Zylinder und Vergaser der Serie sind eigene Knoten in jet.glb (teile_zub_trennen.py) und verschwinden mit dem neuen Teil."""
from teile_zub_jr import *
from shapely.geometry import Polygon as SP,Point as SO,LineString as SL,box as SB
from shapely.ops import unary_union
LI=aim((-1,0,0),(0,0,1));KWA=(-343.,285.);KUP=(-600.,258.);KICK=(-392.,287.)
VD=[(-262,322),(-268,345),(-290,366),(-330,374),(-400,366),(-489,348),(-599,333),(-660,322),(-704,296),(-724,262),(-722,224),(-700,188),(-662,168),(-610,164),(-561,180),(-473,200),(-371,216),(-313,224),(-280,250),(-266,284)]
VDS=((-370,379),(-587,344),(-665,328),(-445,199),(-609,160),(-530,184),(-307,222),(-284,360))
def eck(g,n=0):return ccw(V3(g.exterior.coords[:-1]))
def links(prof,x,yz,n=40):
    """Drehteil, das nach links aussen zeigt: Profil (Radius, Abstand) ab x"""
    return rev(prof,n).xf(LI,(x,*yz))
# ---------------------------------------------------------------- Antrieb hinter dem Deckel
def antrieb(lueft='alu',glocke='stahl',nuss='stahl',riemen='gummi'):
    """Variomatik mit Luefterrad, Keilriemen, Kupplungsglocke: das, was hinter einem offenen Deckel zu sehen ist"""
    p=P((ext(inset(ccw(resample(spline(V3(VD),160,True)[:-1],56,True)),3.),-76.5,-73.5,.4,k=1).xf(YZ),'grauguss',None));p.add(links([(0,0),(47,0),(49,1.5),(49,4),(22,14),(0,14)],-78,KWA,24),'gefraest')
    p.add(links([(14,0),(24,0),(50,9),(53,10.5),(53,14),(50,15),(24,16),(18,20),(18,25),(0,25)],-100,KWA,36),lueft)
    for i in range(16):
        w=2*math.pi*i/16;p.add(ext([(24,-1.1),(51.5,-1.1),(51.5,1.1),(24,1.1)],14.5,23.5,0,k=1).xf(rotm((0,0,1),math.degrees(w)+0)).xf(LI,(-100,*KWA)),lueft)
    p.add(links([(9,0),(13,0),(13,3),(9,3)],-124,KWA,22),'stahl');p.add(links([(0,0),(10.5,0),(11,.8),(11,10),(10,11),(0,11)],-126,KWA,6),nuss)
    a=eck(SO(*KWA).buffer(41,12).union(SO(*KUP).buffer(47,14)).convex_hull);p.add(ext(resample(a,46,True),-103,-85,1.6,[inset(resample(a,46,True),8)],k=1).xf(YZ),riemen)
    p.add(links([(0,0),(52,0),(54,2),(54,6),(20,12),(0,12)],-78,KUP,24),'gefraest')
    p.add(links([(40,0),(55.5,0),(56.5,1),(56.5,30),(54.5,32.5),(42,33),(40,31.5),(24,31.5),(22,33.5),(16,34),(16,38),(0,38)],-104,KUP,40),glocke)
    for i in range(6):w=2*math.pi*(i+.5)/6;p.add(links([(0,0),(5.2,0),(5.2,.5),(0,.5)],-135.6,(KUP[0]+32*math.cos(w),KUP[1]+32*math.sin(w)),14),'bruenier')
    p.add(links([(0,0),(9.5,0),(10,.8),(10,8),(9,9),(0,9)],-141,KUP,6),nuss);p.add(links([(0,0),(5,0),(5,3),(0,3)],-150,KUP,14),'stahl');return p
def lochplatte(o,H,x0,x1,m):
    """Stirnplatte mit Bohrungen, sparsam: Vorderseite mit kleiner Fase, Lochwaende, keine Rueckseite"""
    f=.5 if x1<x0 else -.5;q=[cap(o,x1,f<0,[inset(h,-.5) for h in H])]
    for h in H:h=h[::-1];a=np.concatenate([h,h[:1]]);b=inset(ccw(h),-.5)[::-1];b=np.concatenate([b,b[:1]]);q.append(grid(np.stack([np.c_[b,np.full(len(b),x1)],np.c_[a,np.full(len(a),x1+f)],np.c_[a,np.full(len(a),x0)]]),False,False))
    g=join(q);return g.xf(YZ),m,None
def deckel(loch,rand=16.,x=(-74,-146),stark=3.2,m='rot'):
    """Variodeckel: gerundete Schale (Umriss wie Serie) und Stirnplatte mit echten Durchbruechen loch(Flaeche)->[Umrisse]"""
    A=resample(spline(V3(VD),160,True)[:-1],52,True);A=ccw(A);x0,x1=x
    pr=[(-5.,x0),(-5.6,x0-1),(-5.6,x0-5),(-5,x0-6),(0,x0-7),(0,x1+18),(1.4,x1+11),(5,x1+4.6),(9.5,x1+1),(rand,x1)];pi=[(rand,x1+stark),(11,x1+stark+1),(7,x1+7),(4,x1+13),(3,x1+20),(3,x0)]
    R=[np.c_[np.full(len(A),xx),inset(A,e) if e else A] for e,xx in pr+pi];g=grid(np.stack(R),False,True);c=V3([-110,-480,270.])
    n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);z=(n*(g.V[g.T].mean(1)-c)).sum(1)[:len(g.T)//3].sum();g=g if z>0 else g.flip()
    B_=inset(A,rand-.6);F=SP(B_);p=P((g,m,None),lochplatte(B_,loch(F),x1+stark,x1,m))
    for y,z in VDS:p.add(links([(9.5,0),(9.5,16),(8.6,17),(0,17)],-70,(y,z),16),m);p+=bolt(6,typ='hex').xf(LI,(-87,y,z))
    p.add(links([(0,0),(23,0),(24,1),(24,8),(22.4,9.6),(13,10),(12,8),(0,8)],x1+2,KICK,36),m)                                                             # Lagerauge der Kickstarterwelle
    return p
def kreisloecher(F,r,t,frei,seg=12):
    y0,z0,y1,z1=F.bounds;H=[];n=0;G=F.buffer(-r-3.5)
    for j in range(int((z1-z0)/(t*.866))+2):
        for i in range(int((y1-y0)/t)+2):
            c=(y0+i*t+(t/2 if j%2 else 0),z0+j*t*.866)
            if G.contains(SO(c)) and all(math.hypot(c[0]-q[0],c[1]-q[1])>q[2]+r for q in frei):H.append(ccw(circle(r,seg,c)))
    return H
@teil('motordeckel','jt_mdk_loch','jet',farbe=['#c5c8cc',.95,.26],farben=dict(jt_mdk_loch_rot=['#a80f12',.6,.3],jt_mdk_loch_gold=['#c79a3c',.85,.28]))
def _(B):
    """gelochter Deckel: echte Bohrungen, dahinter laufen Variomatik, Riemen und Kupplung"""
    p=deckel(lambda F:kreisloecher(F,8.,24.,[(*KICK,28),(*KUP,33)],9)+[ccw(rr(8,20,3.8,(0,0))@V3([[math.cos(w),math.sin(w)],[-math.sin(w),math.cos(w)]])+V3([KUP[0]+0*w-19*math.sin(w),KUP[1]+19*math.cos(w)])) for w in np.arange(6)*math.pi/3])
    B.an('swingarm',p+antrieb())
def fenster(F):
    """drei grosse Fenster, Stege zum Lagerauge bleiben stehen"""
    st=[SO(*KICK).buffer(29)]+[SL([KICK,b]).buffer(9) for b in((-330,372),(-345,216),(-470,275))]+[SL([(-486,150),(-478,380)]).buffer(10)]
    g=F.buffer(-5).difference(unary_union(st)).buffer(-7).buffer(7);return [eck(q.simplify(.25)) for q in(g.geoms if hasattr(g,'geoms') else [g]) if q.area>250]
@teil('motordeckel','jt_mdk_offen','jet',farbe=['#b9bdc2',.95,.24],farben=dict(jt_mdk_offen_schwarz=['#111112',.4,.32],jt_mdk_offen_rot=['#a80f12',.6,.3]))
def _(B):B.an('swingarm',deckel(fenster)+antrieb('rot','gefraest'))
# ---------------------------------------------------------------- Luftfilter: sitzen am Ende des Ansaugrohrs, der Kasten ist ab
AR=V3([-62,-420,440.]);FD=unit(V3([-.36,-.93,.05]));FA=AR+V3([-40,-30,6.])
def stutzen(p,r=24.):
    """Gummibogen vom Ansaugrohr zum Filter mit zwei Schellen"""
    c=spline([AR+V3([14,10,-7.]),AR,AR+V3([-26,-14,5]),FA-FD*2,FA+FD*14],14);p.add(tube(c,[r-1]*3+[r]*(len(c)-3),24),'gummi')
    for q,d in((c[2],c[3]-c[1]),(FA+FD*7,FD)):p.add(rev([(r+.2,-5),(r+1.8,-4.4),(r+1.8,4.4),(r+.2,5)],30).xf(aim(d),q),'stahl');p+=bolt(4,typ='inbus').xf(aim((0,.3,1)),q+V3([-6,0,r+3]));p.add(ext(rrect(11,8,2),0,7,.8,k=1).xf(aim((0,.3,1)),q+V3([-6,0,r-1])),'stahl')
    return aim(FD,(0,0,1))
@teil('luftfilter','jt_luf_offen','jet',farbe=['#b3161a',0.,.95])
def _(B):
    """Schaumfilter: weicher Kegel mit offenen Zellen, Spannband, schwarze Kappe"""
    p=P();M=stutzen(p);rng=np.random.RandomState(3);n=44;Z_=[0,3,7]+list(np.linspace(12,92,17))+[97,101,103.5];R=[]
    for i,z in enumerate(Z_):
        r=np.interp(z,[0,4,12,80,95,103.5],[27,33,39,34,29,14]);w=np.arange(n)*2*math.pi/n;q=r+(rng.rand(n)-.5)*.7*(1 if 5<z<98 else .3);R.append(np.stack([q*np.cos(w),q*np.sin(w),np.full(n,z)+(rng.rand(n)-.5)*1.2],1))
    g=grid(np.stack(R),False,True);c=(g.V[g.T].mean(1));m_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (m_[:,:2]*c[:,:2]).sum()>0 else g.flip()
    p.add(g.xf(M,FA+FD*12),'rot',dict(b=None,abrieb=0));p.add(rev([(15.,102),(16,104),(13,107),(0,108)],24).xf(M,FA+FD*12),'schwarz');p.add(rev([(31.5,7.5),(36.8,8),(36.8,13),(35,13.5)],40).xf(M,FA+FD*12),'stahl');B.an('swingarm',p)
@teil('luftfilter','jt_luf_kegel','jet',farbe=['#8f1216',0.,.8])
def _(B):
    """Schaumfilter: roter Schaum unter verchromtem Schutzgitter, verchromter Trichter und Kappe"""
    p=P();M=stutzen(p);o=FA+FD*10;n=44;w=np.arange(2*n)*math.pi/n;f=np.where(np.arange(2*n)%2,1.,-1.)
    R=[np.stack([(r+f*a)*np.cos(w),(r+f*a)*np.sin(w),np.full(2*n,z)],1) for r,a,z in((38.2,.5,12),(37.,.6,34),(34.4,.6,58),(30.,.5,88))];g=grid(np.stack(R),False,True);c=g.V[g.T].mean(1);m_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (m_[:,:2]*c[:,:2]).sum()>0 else g.flip();p.add(g.xf(M,o),'rot',dict(b=None,abrieb=0))
    p.add(rev(fillet([(25,0),(27,0),(41,8),(42.5,10),(42.5,17),(40,18.5),(34,18.5)],[0,1,4,1.5,2,1,0],20),48).xf(M,o),'chrom');p.add(rev(fillet([(28,84),(33.5,84),(34.5,86),(34.5,92),(32,96),(0,99)],[0,1,1.5,3,3,0],20),48).xf(M,o),'chrom')
    for i in range(12):a=2*math.pi*i/12;p.add(tube([(40.8*math.cos(a),40.8*math.sin(a),16),(32.6*math.cos(a),32.6*math.sin(a),86)],.7,6).xf(M,o),'stahl')
    for z in(30,44,58,72):r=np.interp(z,[16,86],[40.8,32.6]);p.add(rev([(r-.7,z-.7),(r+.7,z-.7),(r+.7,z+.7),(r-.7,z+.7)],40).xf(M,o),'stahl')
    B.an('swingarm',p)
@teil('luftfilter','jt_luf_carbon','jet')
def _(B):B.an('swingarm',kopie(B,'luftfilter__stock',{'kasten':'carbon'}))
# ---------------------------------------------------------------- Zylinder: liegen flach vor dem Gehaeuse, Kopf zeigt nach vorn
ZO=V3([0,-262,276.]);ZE=unit((0,1,-.09));ZM=aim(ZE,(0,0,1))
def zylinder(B,rumpf,m,kopf,km,n=6,rk=40.,nuten=0,wasser=True,typ='inbus'):
    """rumpf/kopf = Drehprofile (Radius, Laenge); n Schrauben auf Lochkreis rk; nuten = gefraeste Taschen im Kopf"""
    p=P((rev(rumpf,48).xf(ZM,ZO),m,None),(rev(kopf,48).xf(ZM,ZO),km,None));ze=max(z for r,z in kopf if r>rk);zt=ze
    for i in range(n):w=2*math.pi*(i+.5)/n;p+=bolt(7,typ=typ).xf(ZM,ZO+ZM@V3([rk*math.cos(w),rk*math.sin(w),zt-.4]))
    for i in range(nuten):w=2*math.pi*i/nuten;p.add(ext(rrect(5,16,2.2),0,.5,.15,k=1).xf(rotm((0,0,1),math.degrees(w))@np.eye(3),rotm((0,0,1),math.degrees(w))@V3([0,rk-14,zt-.2])).xf(ZM,ZO),'schwarz')
    k=max(z for r,z in kopf);p.add(rev([(0,k-2),(11,k-2),(11,k+4),(9,k+5),(5,k+5),(5,k+12)],6).xf(ZM,ZO),'stahl');p.add(rev([(4.8,k+5),(6.6,k+6),(6.6,k+22),(0,k+23)],16).xf(ZM,ZO),'keramik')
    p.add(tube(fillet([ZO+ZE*(k+14),ZO+ZE*(k+40),ZO+ZE*(k+44)+V3([-46,-6,14.])],16,14),[9.5,9,7.5]+[7.5]*0 if False else 8.6,16),'rot' if km!='rot' else 'schwarz')
    if wasser:
        a=ZO+ZM@V3([0,0,0])+ZE*(zt-12);q=a+V3([-34,0,30.]);p.add(tube([a+V3([-20,0,18.]),q],10.5,18),km);p.add(tube(spline([q-V3([4,0,-3.5]),q+V3([-16,6,14]),q+V3([-26,34,20]),q+V3([-22,70,14])],12),11.4,16),'gummi');p.add(rev([(11.6,-4),(13.2,-3.6),(13.2,3.6),(11.6,4)],22).xf(aim((-34,0,30)),q+V3([-3,0,2.6])),'stahl')
    B.an('swingarm',p);return p
def rippe(r0,r1,z0,z1,n):
    o=[];s=(z1-z0)/n
    for i in range(n):a=z0+i*s;o+=[(r0,a),(r1,a+s*.18),(r1,a+s*.62),(r0,a+s*.80)]
    return o
FUSS=[(0,-30),(50,-30),(50,-9),(48,-7)]
@teil('zylinder','jt_zyl_guss','jet',farbe=['#1a1a1c',0.,.6])
def _(B):zylinder(B,FUSS+[(43,-6)]+rippe(43,48,0,48,4)+[(43,52),(0,52)],'grauguss',[(0,52),(49,52),(50,53),(50,64),(48,66),(44,67),(42,88),(36,94),(0,95)],'zinkguss',4,42.,typ='hex')
@teil('zylinder','jt_zyl_alu','jet',farbe=['#1a1a1c',0.,.6])
def _(B):zylinder(B,FUSS+[(45,-5),(45,20),(47,22),(47,30),(45,32),(45,50),(0,50)],'motor',[(0,51),(49,51),(50,52),(50,70),(48.5,71.5),(38,72),(36,74),(36,86),(30,92),(0,93)],'alu',6,43.,typ='hex')
@teil('zylinder','jt_zyl_70','jet',farbe=['#1a1a1c',0.,.6])
def _(B):zylinder(B,FUSS+[(46,-5),(46,50),(0,50)],'alu',[(0,51),(50,51),(51,52),(51,74),(49.5,75.5),(30,75.5),(28,77),(28,84),(26,86),(0,86)],'gefraest',6,42.)
@teil('zylinder','jt_zyl_evo','jet',farbe=['#b01216',.8,.27])
def _(B):zylinder(B,FUSS+[(47,-5),(47,16),(44,18),(44,34),(47,36),(47,50),(0,50)],'gefraest',[(0,51),(51,51),(52,52),(52,60),(50,61),(50,65),(52,66),(52,76),(50.5,77.5),(28,77.5),(26,79),(26,88),(24,90),(0,90)],'rot',8,43.,nuten=8)
@teil('zylinder','jt_zyl_80','jet',farbe=['#c79a3c',.85,.27])
def _(B):zylinder(B,[(0,-30),(50,-30),(50,-9),(52,-8),(52,-1),(47,0)]+rippe(46,49,4,54,6)+[(47,58),(0,58)],'motor',[(0,59),(52,59),(53,60),(53,82),(51,84),(32,84),(30,86),(30,95),(28,97),(0,97)],'rot',8,44.,nuten=8)
@teil('zylinder','jt_zyl_95','jet',farbe=['#1445b8',.8,.27])
def _(B):zylinder(B,[(0,-34),(56,-34),(57,-33),(57,-8),(55,-6),(53,-5),(53,56),(0,56)],'gefraest',[(0,57),(57,57),(58,58),(58,66),(55.5,67),(55.5,70),(58,71),(58,79),(55.5,80),(55.5,83),(58,84),(58,92),(56,94),(34,94),(32,96),(32,106),(30,108),(0,108)],'rot',10,48.,nuten=10)
# ---------------------------------------------------------------- Vergaser: haengen am Ansaugstutzen hinter dem Zylinder, Trichter zeigt zum Filter
VA=V3([-10,-352,366.]);VO=V3([-48,-361,417.]);VX=unit(V3([-.86,-.48,.12]))
def vergaser(B,bohr,art='rund',m='zinkguss',dm='schwarz',trichter=False,filter_=False):
    """bohr = Bohrung in mm. art rund = Rundschieber mit Schraubdeckel, flach = Flachschieber mit gefraester Haube"""
    M=aim(VX,(0,0,1));p=P();r=bohr/2;u=M[:,1];q=M[:,0];L=30+bohr*.5
    p.add(tube(spline([VA+V3([4,8,-18.]),VA+V3([0,2,8.]),VO-VX*(L*1.0),VO-VX*(L*.5)],14),r+6.5,20),'gummi');p.add(rev([(r+6.7,-4),(r+8.2,-3.6),(r+8.2,3.6),(r+6.7,4)],26).xf(M,VO-VX*(L*.55)),'stahl')
    p.add(rev(fillet([(r-1,-L*.6),(r+4,-L*.6),(r+4,-L*.34),(r+6,-L*.30),(r+6,L*.30),(r+4,L*.34),(r+4,L*.44),(r+7,L*.46),(r+7,L*.60),(r+.5,L*.60),(r-1,L*.4)],1,16),32).xf(M,VO),m)
    H=np.stack([q,VX,u],1);H=H if np.linalg.det(H)>0 else np.stack([-q,VX,u],1);w=bohr+9
    if art=='rund':
        p.add(rev([(0,0),(w/2,0),(w/2,r+22),(w/2+2,r+23),(w/2+2,r+26),(0,r+26)],30).xf(H,VO),m);p.add(rev([(w/2+3.4 if i%2 else w/2+2.6,r+25+i*1.7) for i in range(8)]+[(w/2,r+39),(7,r+42),(6,r+52),(0,r+52)],26).xf(H,VO),dm);top=r+52
    else:
        p.add(ext(rrect(w+8,w*.72,6),0,r+26,1.2,k=2).xf(H,VO),m);p.add(ext(rrect(w+13,w*.72+5,7),r+26,r+33,1.4,k=2).xf(H,VO),dm);p.add(rev([(0,r+33),(7.5,r+33),(7.5,r+38),(5,r+39),(5,r+50),(0,r+50)],18).xf(H,VO),'messing');top=r+50
        for a in(-1,1):
            for b in(-1,1):p+=bolt(4,typ='inbus').xf(H,VO+H@V3([a*(w/2+1.5),b*(w*.36-2),r+33.]))
    p.add(ext(rrect(w+6,w+8,9),-r-30,-r-4,2.4,k=2).xf(H,VO),m);p.add(ext(rrect(w+11,w+13,10),-r-9,-r-5,1.,k=1).xf(H,VO),m);p.add(rev([(0,-r-37),(7,-r-37),(7.6,-r-36),(7.6,-r-29),(0,-r-29)],6).xf(H,VO),'messing')
    p.add(rev([(0,0),(3.4,0),(3.4,8),(5.6,9),(5.6,16),(0,16)],14).xf(aim(-H[:,0],(0,0,1)),VO-H[:,0]*(w/2+1)+VX*-3+u*2),'messing');p.add(rev([(0,0),(3,0),(3,9),(4.6,10),(4.6,14),(0,14)],12).xf(aim(-H[:,0],(0,0,1)),VO-H[:,0]*(w/2+1)+VX*8-u*12),'messing')
    t=VO+H@V3([0,0,top]);p.add(tube(spline([t-u*3,t+u*22,t+u*30+V3([-10,44,8.]),t+V3([-6,96,10.])],16),3.2,10),'kabel');f=VO+H[:,0]*(w/2+3)-u*14;p.add(tube([f-H[:,0]*4,f+H[:,0]*9],3.2,12),'messing');p.add(tube(spline([f+H[:,0]*3,f+H[:,0]*20+V3([0,8,2.]),f+H[:,0]*26+V3([0,44,22.]),f+V3([10,90,40.])],14),4.6,12),'rot')
    e=VO+VX*L*.58
    if trichter:
        p.add(rev(fillet([(r-.5,-3),(r+4.5,-3),(r+4.5,24),(r-.5,24)],1,14),32).xf(M,e),'gefraest');e=e+VX*22+V3([-4,0,0.])                      # Distanzrohr: der Trichter steht frei neben dem Innenkotfluegel
        p.add(rev([(r,0),(r+6,0),(r+6,3),(r+5,9),(r+9,19),(r+14,24),(r+15.5,24.5),(r+15.5,23),(r+9,16),(r+2,6)][::1],40).xf(M,e-VX*2),'rot')
    elif filter_:
        n=32;R=[];rng=np.random.RandomState(5)
        for z in list(np.linspace(0,46,10)):rz=np.interp(z,[0,5,38,46],[24,30,28,17]);w_=np.arange(n)*2*math.pi/n;k=rz+(rng.rand(n)-.5)*.7;R.append(np.stack([k*np.cos(w_),k*np.sin(w_),np.full(n,z)],1))
        g=grid(np.stack(R),False,True);c=g.V[g.T].mean(1);m_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (m_[:,:2]*c[:,:2]).sum()>0 else g.flip();p.add(g.xf(M,e),'rot',dict(b=None,abrieb=0));p.add(rev([(16.5,45),(18,47),(0,49)],20).xf(M,e),'schwarz');p.add(rev([(26,4),(31.5,4.5),(31.5,8.5),(29,9)],30).xf(M,e),'stahl')
    if not filter_:
        a=e+VX*(6 if not trichter else 0)
        if not trichter:p.add(tube(spline([e-VX*4,e+VX*6,e+VX*14+V3([0,-14,4.]),AR+V3([-14,0,1.]),AR+V3([-22,-14,4.])],16),23.5,24),'gummi');p.add(rev([(23.7,-4),(25.2,-3.6),(25.2,3.6),(23.7,4)],30).xf(M,e+VX*1),'stahl')
    B.an('swingarm',p);return p
RS=['#c01418',0.,.45]
@teil('vergaser','jt_ver_17','jet',farbe=['#2a2a2c',0.,.6])
def _(B):vergaser(B,17.5)
@teil('vergaser','jt_ver_21','jet',farbe=['#b3161a',0.,.95],aus=['luftfilter__'])
def _(B):vergaser(B,21,filter_=True)
@teil('vergaser','jt_ver_21p','jet',farbe=['#1c56c8',0.,.45])
def _(B):vergaser(B,21,m='alu',dm='bruenier')
@teil('vergaser','jt_ver_24','jet',farbe=RS)
def _(B):vergaser(B,24,'flach',m='motor',dm='rot')
@teil('vergaser','jt_ver_28','jet',farbe=['#c79a3c',.85,.28],aus=['luftfilter__'])
def _(B):vergaser(B,28,'flach','schwarz','rot',trichter=True)
# ================================================================ Fahrwerk
def bock(B,w=20.,arm='schwarz'):
    """Halteboecke des Federbeins: Querrohr zwischen den Rahmenwangen, unten zwei Laschen vom Schwingenlager. w = halbe Augenbreite"""
    a,b=B.M['daempfer__stock'].o,B.M['daempfer__stock__u'].o;D=dreiecke(B,'frame');q=V3([0,16.,606.]);h=abs(strahl(D,q,(1,0,0))[0])+1;o=B.N[0];p=P((tube([q-V3([h,0,0]),q+V3([h,0,0])],11,18),'schwarz',None))
    for g in(1,-1):
        p.add(rev([(11.2,0),(19,0),(19,3),(11.2,5)],20).xf(aim((g,0,0)),q+V3([g*(h-6),0,0])),'schwarz')
        u=eck(SO(a[1],a[2]).buffer(16,8).union(SO(q[1],q[2]).buffer(17,8)).convex_hull);p.add(ext(u,g*(w+1.5),g*(w+6.5),1.,k=1).xf(YZ) if g>0 else ext(u,-w-6.5,-w-1.5,1.,k=1).xf(YZ),'schwarz');p+=bolt(10).xf(aim((g,0,0)),a+V3([g*(w+6.5),0,0]))
    o.add(p);r=P();L=V3([0,-180,468.])
    for g in(1,-1):
        x=sorted((g*(w+1.5),g*(w+6.5)));u=eck(SO(b[1],b[2]).buffer(15,8).union(SO(L[1],L[2]).buffer(30,10)).convex_hull)
        H=[ccw(circle(c,14,(b[1]+(L[1]-b[1])*t,b[2]+(L[2]-b[2])*t))) for t,c in((.27,8),(.50,11),(.76,14))];r.add(ext(u,*x,1.,H,k=1).xf(YZ),arm);r+=bolt(10).xf(aim((g,0,0)),b+V3([g*(w+6.5),0,0]))
    B.an('swingarm',r,'__arm')
def masse(rk=14.5,unten=36.,kopf=60.,gew=70.):return dict(unten=unten,rk=rk,kopf=kopf,gew=gew)
@teil('daempfer','jt_dae_stock','jet')
def _(B):
    """Serie mit weisser Feder, jetzt mit den Haltern, die es am echten Rahmen auch gibt"""
    k=B.M['daempfer__stock'];B.an('frame',kopie(B,'daempfer__stock'),o=k.o,R=k.R)
    for s in('u','f'):q=B.M['daempfer__stock__'+s];B.unter(B.pre,kopie(B,'daempfer__stock__'+s,{'gabelalu':'dekorw'}),B.pre+'__'+s,q.o,q.R)
    bock(B)
@teil('daempfer','jt_dae_sport','jet',farbe=['#c01418',0.,.3])
def _(B):federbein(B,'frame','swingarm',None,None,None,masse(13.5),'schwarz','gefraest','rot',augen=(12.5,20.),n=6.,draht=6.2,Rf=20.);bock(B)
@teil('daempfer','jt_dae_tief','jet',farbe=['#b01216',.8,.28])
def _(B):
    """Tieferlegung: Serienfeder gekuerzt, gefraeste Huelse dazwischen, unten Umlenkplatten mit drei Bohrungen"""
    federbein(B,'frame','swingarm',None,None,None,masse(13.,unten=62.,kopf=78.,gew=84.),'schwarz','rot','dekorw',augen=(12.5,20.),n=5.,draht=6.4,Rf=20.)
    a,b=B.M['daempfer__stock'].o,B.M['daempfer__stock__u'].o;d=unit(b-a);u=next(n for n in B.N if n.name.endswith('__u'));L=float(np.linalg.norm(b-a))
    u.add(rev(fillet([(14.6,L-62),(24,L-62),(25,L-61),(25,L-48),(21,L-46),(21,L-38),(25,L-36),(25,L-30),(24,L-29),(14.6,L-29)],.6,40),36).xf(aim(d,(1,0,0)),a),'rot');bock(B,arm='rot')
@teil('daempfer','jt_dae_gas','jet',farbe=['#e0600a',.35,.35],farben=dict(jt_dae_gas_rot=['#b01216',.35,.35],jt_dae_gas_blau=['#1445b8',.35,.35]))
def _(B):federbein(B,'frame','swingarm',None,None,None,masse(),'schwarz','rot','schwarz',augen=(12.5,20.),n=5.5,draht=7.,Rf=20.5);bock(B)
@teil('daempfer','jt_dae_renn','jet',farbe=['#c79a3c',.85,.28],farben=dict(jt_dae_renn_rot=['#b01216',.8,.28]))
def _(B):
    """Renn-Federbein: Ausgleichsbehaelter, eloxierte Teller, weisse Feder"""
    federbein(B,'frame','swingarm',None,None,None,masse(15.5,kopf=64.),'gefraest','rot','dekorw',behaelter=(78.,(0,44.,14.),15.5),augen=(12.5,20.),n=6.5,draht=6.4,Rf=21.);bock(B,arm='gefraest')
@teil('gabel','jt_gab_usd','jet',farbe=['#c08a24',.9,.26],farben=dict(jt_gab_usd_schwarz=['#111112',.5,.3]))
def _(B):
    """Upside-Down-Gabel: dicke Standrohre oben, geklemmte Achse mit Huelsen, Sattelhalter links"""
    x,y=jgabel(B);p,q,M,d=gabel_usd(B,(-x,x),(y(205),205),(y(606),606),(y(400),400),R=22.5,r=16.4);B.an('steer',kopie(B,'gabel__stock__o',{'chrom':None}),'__br');X=x*.94
    for g in(1,-1):
        a=V3([g*x,y(205),205]);q.add(rev(fillet([(0,-8),(15,-8),(20,-3),(21.5,8),(21.5,48),(19,62),(19,70),(16.6,72)],[0,3,4,4,6,3,1,1],12),40).xf(M,a),'schwarz')
        o=fillet([(y(262)-10,262),(y(205)-14,192),(660,222),(684,240),(680,264),(652,276),(y(262)+20,290)],[8,12,16,14,14,12,12],20,True);q.add(ext(ccw(o),-9,9,2.4,[circle(8,20,(657,247))],k=2).xf(YZ,(g*X,0,0)),'schwarz')
        q.add(ext(ccw(rr(26,4,.6,(684,239))),-9.4,9.4,.3,k=1).xf(YZ,(g*X,0,0)),'bruenier')
        for z in(231,):q+=bolt(6,typ='inbus').xf(aim((0,0,-1)),(g*X,676,z))
        q+=bolt(14).xf(aim((g,0,0)),(g*(X+9),657,247));e=43. if g<0 else 88.;q.add(rev([(8,0),(13,0),(14,1),(14,X-9-e-1),(13,X-9-e),(8,X-9-e)],26).xf(aim((g,0,0)),(g*e,657,247)),'gefraest')
    q.add(tube([(-X-10,657,247),(X+10,657,247)],7.8,20),'edelstahl');q+=kopie(B,'gabel__stock__u',nur=('plastik',))
    o=fillet([(y(275)+6,286),(y(275)-12,284),(538,282),(524,270),(528,206),(540,200),(558,206),(y(205)-6,196),(y(205)+8,210)],[4,8,8,8,8,6,10,8,4],20,True)
    q.add(ext(ccw(o),-X-5,-X+3,1.6,[circle(13,16,(566,248)),circle(8,14,(588,236))],k=2).xf(YZ),'schwarz')                                      # Aufnahme fuer den Bremssattel
    B.an('fork_lower',q,'__u')
# ================================================================ Halter und Licht
@teil('kennzeichen','jt_ken_stock','jet')
def _(B):o=B.ort('anb_kennzeichen');schild_marken(B,o,24.9,tiefer=35.);B.an('frame',kopie(B,'kennzeichen__stock',{'schraube':None}))      # ohne die Schrauben des Serienschilds: sie standen durch das Blech, das seine zwei Schrauben selbst mitbringt
def scheinw(B,g):
    V=alle_punkte(B.M['frame'],('licht_vorn',));V=V[V[:,0]*g>0];c=(V.min(0)+V.max(0))/2;C,E=pca(V);n=E[2] if E[2][1]>0 else -E[2];return c,n
@teil('scheinwerfer','jt_lic_led','jet')
def _(B):
    """LED-Umbau: im Gehaeuse sitzt eine Linse mit Leuchtring, daneben im Fernlicht ein zweiter kleiner Ring"""
    p=P()
    for g in(1,-1):
        c,n=scheinw(B,g);M=aim(n,(0,0,1));p.add(rev([(0,2.5),(31,2.5),(37,4),(44.5,4.5),(45.5,3),(45.5,0)][::-1],56).flip().xf(M,c) if False else rev([(45.5,0),(45.5,3),(44.5,4.5),(37,4),(33.5,2.5),(0,2.5)],56).xf(M,c),'schwarz')
        p.add(tube(np.stack([33.2*np.cos(np.arange(49)*math.pi/24),33.2*np.sin(np.arange(49)*math.pi/24),np.full(49,5.2)],1),2.7,10,caps=None).xf(M,c),'licht_vorn')
        p.add(rev(fillet([(22.5,2.5),(28,2.5),(28,6),(26.5,9),(24,9.6),(22.5,8)],[0,0,1,1.4,.8,0],14),48).xf(M,c),'chrom');p.add(rev([(23,5)]+[(23*math.cos(a),5+8*math.sin(a)) for a in np.linspace(.12,math.pi/2,8)],40).xf(M,c),'spiegel')
        o=V3([g*63.,583.,735.]);k=unit(V3([g*.18,1.,-.05]));M=aim(k,(0,0,1));o=o+k*4;p.add(rev([(25,0),(25,2),(0,2)],40).xf(M,o),'schwarz');p.add(tube(np.stack([20*np.cos(np.arange(37)*math.pi/18),20*np.sin(np.arange(37)*math.pi/18),np.full(37,3.6)],1),2.,8,caps=None).xf(M,o),'licht_vorn')
        for i in range(3):w=2*math.pi*i/3+math.pi/2;p.add(rev([(7,2),(7,3.4),(5.6,5.6),(0,6.4)],18).xf(M,o+M@V3([8.6*math.cos(w),8.6*math.sin(w),0])),'spiegel')
    B.an('frame',p)
def led_strahler(b,h,t,n):
    """LED-Strahler, +y = Licht: Gehaeuse mit Kuehlrippen, Blende mit offenen Linsen, darin Spiegeltopf und LED, Klarglas davor"""
    A=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float);o=ccw(fillet([(-b/2+9,-h/2),(b/2-9,-h/2),(b/2,-h/2+9),(b/2,h/2-9),(b/2-9,h/2),(-b/2+9,h/2),(-b/2,h/2-9),(-b/2,-h/2+9)],2.5,45,True));i_=ccw(inset(o,4.2))
    p=P((ext(o,-t*.5,0,1.6,[i_],k=1).xf(A),'schwarz',None));r=min((b-14)/n/2-.6,h/2-6.5 if h<60 else h/4-2.4);M_=[((i-(n-1)/2)*((b-13)/n),z) for i in range(n) for z in((0,) if h<60 else(-h/4+1,h/4-1))]
    p.add(ext(i_,-t*.5+7,-t*.5+9,.5,[circle(r,16,c) for c in M_],k=1).xf(A),'schwarz')
    for i in range(6):p.add(ext([(-b/2+4,-1.1),(b/2-4,-1.1),(b/2-4,1.1),(-b/2+4,1.1)],0,t*.42,.5,k=1).xf(A,(0,0,-h/2+7+i*(h-14)/5)),'schwarz')
    p.add(ext(rrect(b-10,h-10,5),0,4,.6,k=1).xf(A),'schwarz')
    for x,z in M_:
        p.add(rev([(r*.42,0),(r*.66,2.6),(r*.86,7),(r+.1,12.6)][::-1],16).xf(aim((0,1,0)),(x,t*.5-20,z)),'spiegel');p.add(rev([(r*.44,0),(r*.44,1.6),(r*.38,3.4),(r*.2,4.6),(0,5.)],12).xf(aim((0,1,0)),(x,t*.5-20,z)),'licht_vorn')
    p.add(cap(inset(o,4.),-(t*.5-3.2),False).xf(A),'glas');p.add(band([(-b/2-3,-4,2),(-b/2-3,-6,-h/2-9),(b/2+3,-6,-h/2-9),(b/2+3,-4,2)],14,2.4,(0,1,0),4),'schwarz')
    for g in(-1,1):p+=bolt(5,typ='inbus').xf(aim((g,0,0)),(g*(b/2+4),-4,0))
    return p
def gabellicht(B,b,h,t,X,z,n):
    """Strahler an den Tauchrohren: Schelle um das Rohr, Auslegerblech, Kabel am Rohr nach oben. Lenkt und federt mit"""
    x,y=jgabel(B);p=P();d=unit(V3([0,y(600)-y(205),395.]));R=aim(d,(1,0,0))
    for g in(-1,1):
        o=V3([g*X,y(z)+34,z]);p+=led_strahler(b,h,t,n).xf(np.eye(3),o)
        for k in(-1,1):p.add(rev([(17.6,-6),(26.5,-6),(27.5,-5),(27.5,5),(26.5,6),(17.6,6)],34).xf(R,V3([g*x,y(z),z])+d*k*13),'schwarz');p+=bolt(5,typ='inbus').xf(aim((0,-1,0)),V3([g*(x+24),y(z)-6,z])+d*k*13)
        m=V3([g*(x+27),y(z),z]);s=o+V3([-g*(b/2+4.5),-4,0]);p.add(ext(ccw(rr(34,38,5)),-2,2,.8,k=1).xf(YZ,(g*(x+27),y(z),z)),'schwarz')
        p.add(band([m+V3([0,-14,0]),m+V3([0,4,0]),V3([s[0]-g*1.6,s[1],z])],24,3.,(0,0,1),4),'schwarz') if abs(s[0]-m[0])>1 else None
        p.add(tube(spline([o+V3([0,-t*.4,0]),o+V3([-g*8,-t*.4-16,8.]),V3([g*(x+30),y(z+40)-2,z+44]),V3([g*(x+29),y(z+92),z+92])],14),2.6,8),'kabel')
    B.an('fork_lower',p)
@teil('scheinwerfer','jt_lic_zusatz','jet')
def _(B):gabellicht(B,62,46,40,174.,372.,2)
@teil('scheinwerfer','jt_lic_zusatz_xl','jet')
def _(B):gabellicht(B,84,72,46,185.,360.,2)
# ================================================================ Reifen (Muster: moped_jet_rad.py)
def reifenpaar(B,art):
    import moped_jet_rad as R
    for k,e,s in(('v','wheel_f','v'),('h','wheel_r','h')):B.an(e,ans_rad(R.reifen(k,art),B.ort(e)),'__'+s,o=B.ort(e))
for _a,_i in(('sport','jt_rei_sport'),('wetter','jt_rei_wetter'),('semi','jt_rei_semi')):teil('reifen',_i,'jet')(lambda B,a=_a:reifenpaar(B,a))
# ================================================================ Trittbrett, Scheibe, Licht am Heck und unten
@teil('fussrasten','jt_fus_alu','jet',mit=['fussrasten__stock__l','fussrasten__stock__r'])
def _(B):
    """Riffelblech aus Alu: eigene Bleche mit Traenen, Rand und Senkschrauben auf beiden Trittflaechen"""
    D=dreiecke(B,'frame');p=P()
    for g in(1,-1):
        Y=np.arange(-214,212,10.);X=np.linspace(114,206,12);H=np.full((len(Y),len(X)),np.nan)
        for i,y in enumerate(Y):
            for j,x in enumerate(X):
                t=strahl(D,(g*x,y,430 if y>-190 else 440),(0,0,-1));H[i,j]=t[2] if t is not None and 290<t[2]<408 else np.nan
        ok=np.isfinite(H);xr=np.array([X[k][-1] if k.any() else 0 for k in ok]);gl=np.array([np.nanmedian(h[:7]) if np.isfinite(h[:7]).any() else np.nan for h in H]);k=np.isfinite(gl)&(xr>140);Y,xr,gl=Y[k],xr[k],gl[k]
        gl=np.convolve(np.pad(gl,2,'edge'),np.ones(5)/5,'valid');xr=np.minimum(np.convolve(np.pad(xr,1,'edge'),np.ones(3)/3,'valid')-12,186);z=lambda y:np.interp(y,Y,gl)+3.4
        u=[(116,Y[0]+8)]+[(a,b) for a,b in zip(xr[1:-1:3],Y[1:-1:3])]+[(116,Y[-1]-8)];u=fillet(ccw(V3(u)),7,20,True);f=lambda x,y,h,g=g:np.stack([g*x,y,z(y)+h],1)
        G=SP(u);lo=[c for c in((126,Y[0]+22),(126,-60),(126,70),(126,Y[-1]-22),(np.interp(-120,Y,xr)-10,-120),(np.interp(20,Y,xr)-10,20),(np.interp(140,Y,xr)-10,140))]
        p.add(formblech(u,[],f,1.6,(40.,20.)),'alu')
        for a,b in lo:p.add(rev([(6.2,0),(6.2,.7),(5.4,1.),(3,1.),(2.6,.2),(0,.2)],16).xf(np.eye(3),(g*a,b,float(z(b))+1.5)),'stahl')
        i=0;I=G.buffer(-7)
        for b in np.arange(Y[0]+14,Y[-1]-8,15.):
            for a in np.arange(122,190,15.):
                w=math.radians(45 if (round((a-122)/15)+round((b-Y[0]-14)/15))%2 else -45);L=[(a+t*6.2*math.cos(w),b+t*6.2*math.sin(w)) for t in(-1,-.4,.4,1)]
                if I.contains(SL(L)) and all(math.hypot(a-q[0],b-q[1])>13 for q in lo):p.add(tube([V3([g*x_,y_,float(z(y_))+1.2]) for x_,y_ in (L[0],(a,b),L[-1])],[.5,2.2,.5],5,caps=None,exakt=True),'alu')
    B.an('frame',p)
@teil('verkleidung','jt_vkl_scheibe','jet',farben=dict(jt_vkl_scheibe_blau=['#1c50d8',0.,.1,.6]))
def _(B):
    """getoente Scheibe vor dem Lenker: gewoelbtes Acryl mit runder Oberkante, vier Schrauben mit Gummischeiben"""
    D=dreiecke(B,'steer');p=P();n=15;Z_=np.linspace(0,1,9);R=[]
    b=[]
    for a in np.linspace(-1,1,n):
        t=strahl(D,(a*98,460,1088+16*abs(a)),(0,-1,0));b.append(t if t is not None else V3([a*98,300-60*a*a,1088+16*abs(a)]))
    b=V3(b);b[:,1]=(b[:,1]+b[::-1,1])/2+5
    for v in Z_:R.append(np.stack([b[:,0]*(1+.12*v-.34*v**3),b[:,1]-92*v+10*v*v-6*(b[:,0]/98)**2*v,b[:,2]+(150-34*(np.abs(b[:,0])/98)**2.4)*v],1))
    R=np.stack(R);g=grid(R);h=grid(R-V3([0,3.,1.2]));p.add(g if (np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,1]).sum()>0 else g.flip(),'plexi');p.add(h if (np.cross(h.V[h.T[:,1]]-h.V[h.T[:,0]],h.V[h.T[:,2]]-h.V[h.T[:,0]])[:,1]).sum()<0 else h.flip(),'plexi')
    k=np.concatenate([R[:,0],R[-1,1:],R[::-1,-1][1:]]);p.add(tube(k-V3([0,1.5,.6]),2.1,8),'schwarz');p.add(tube(R[0]-V3([0,1.5,.6]),2.1,8),'schwarz')
    for i,v in((2,1),(5,1),(9,1),(12,1)):
        c=R[v,i];nn=unit(V3([c[0]*.004,1,.45]));p.add(rev([(9,-5),(9,.6),(8,1.4),(4.5,1.4)],20).xf(aim(nn),c),'gummi');p+=bolt(5,typ='inbus').xf(aim(nn),c+nn*1.2);p.add(tube([c-nn*4,c-nn*16],4.,10),'schwarz')
    B.an('steer',p)
@teil('ruecklicht','jt_ken_licht','jet',bau='jx')
def _(B):
    """ganzes Ruecklicht mit klarem Glas (Vorbild: LED-Ruecklicht im Lexus-Stil fuer die Jetforce, maxiscoot.com 43112): Glas ueber die volle Breite wie ab Werk, dahinter ein Spiegelbett,
    zwei runde Felder mit je 19 roten LED, aussen die Blinker als Pfeile aus gelben LED"""
    p=kopie(B,'ruecklicht__stock',{'licht_hinten':None,'blinker':None,'plastik':'spiegel'});G=dreiecke(B,'ruecklicht__stock',('glas',));I=dreiecke(B,'ruecklicht__stock',('plastik','spiegel'))
    def sitz(x,z,d):                                                                       # Punkt d mm hinter dem Glas, hoechstens knapp vor dem Spiegelbett, dazu die Richtung nach hinten aussen
        h=lambda D,a,c:strahl(D,(a,-1100.,c),(0,1.,0));q=[h(G,x+i,z+k) for i,k in((0,0),(-5,0),(5,0),(0,-5),(0,5))]
        if any(t is None for t in q):return None
        n=unit(V3([(q[2][1]-q[1][1])/10,-1,(q[4][1]-q[3][1])/10])*V3([1,1,.35]));t=h(I,x,z);y=q[0][1]+d
        return V3([x,min(y,t[1]-.6) if t is not None and t[1]>q[0][1]+2 else y,z]),n
    def led(x,z,m,r=3.3):
        t=sitz(x,z,8.)
        if t:p.add(rev([(r+.9,-1.2),(r+.9,.4),(r-.2,.7)],8).xf(aim(t[1]),t[0]),'schwarz');p.add(rev([(r,.6),(r*.8,1.8),(r*.42,2.9),(0,3.3)],10).xf(aim(t[1]),t[0]-t[1]*.6),m)
    for g in(-1,1):
        c=(g*35.,836.)
        for r,k in((0,1),(10.4,6),(20.4,12)):
            for i in range(k):w=2*math.pi*(i+.5*(k==12))/k;led(c[0]+r*math.cos(w),c[1]+r*math.sin(w),'licht_hinten')
        ring=[sitz(c[0]+26*math.cos(w),c[1]+26*math.sin(w),7.) for w in np.linspace(0,2*math.pi,33)]
        if all(ring):p.add(tube(V3([t[0] for t in ring]),1.7,8,caps=None),'chrom')
        for i in range(4):
            for z in((836.,) if i==3 else(836.-(8.4-2.4*i),836.,836.+(8.4-2.4*i))):led(g*(78.+i*9.4),z,'blinker',3.)
    B.an('frame',p)
@teil('ruecklicht','rue_led','jet',bau='jx')
def _(B):
    """schmaler LED-Streifen: die Form des Serienglases als schwarze Blende (Heck bleibt zu), darin mittig eine Reihe roter LED-Felder, aussen die Blinker als gelbe Felder"""
    p=kopie(B,'ruecklicht__stock',{'licht_hinten':None,'blinker':None,'plastik':None,'glas':'schwarz'});G=dreiecke(B,'ruecklicht__stock',('glas',))
    h=lambda a,c:strahl(G,(a,-1100.,c),(0,1.,0))
    def feld(x,z,b,m):
        t,l,r,u,o=(h(x+i,z+k) for i,k in((0,0),(-4,0),(4,0),(0,-5),(0,5)))
        if any(q is None for q in(t,l,r,u,o)):return
        e=unit(r-l);w=unit(o-u);n=unit(np.cross(e,w));n=n if n[1]<0 else -n;R=np.stack([e,unit(np.cross(n,e)),n],1)
        p.add(ext(rrect(b+3.,13.5,2.6),-2.,1.5,.5,k=1).xf(R,t),'schwarz');p.add(ext(rrect(b,9.,1.4),.6,2.2,.6,k=1).xf(R,t),m)
    for i in range(12):feld(-60.5+i*11,836.,10.2,'licht_hinten')
    for g in(-1,1):
        for i in range(4):feld(g*(77.5+i*10.4),836.,9.6,'blinker')
    B.an('frame',p)
@teil('unterlicht','jt_unt_streifen','jet',farbe='#ff1206',farben=dict(jt_unt_blau='#1446ff',jt_unt_gruen='#12e83c'))
def _(B):
    """LED-Streifen im Aluprofil unter beiden Trittbrettkanten, vorn und hinten Endkappen, Kabel nach innen"""
    D=dreiecke(B,'frame');p=P()
    for g in(1,-1):
        c=[]
        for y in np.arange(-196,232,28.):
            h=[(strahl(D,(g*x,y,60),(0,0,1)),x) for x in(168,176,184)];h=[t for t,_ in h if t is not None and t[2]<330]
            if h:q=min(h,key=lambda t:t[2]);c.append(V3([g*172,y,q[2]]))
        c=V3(c);f=np.poly1d(np.polyfit(c[:,1],c[:,2],2));h=f(c[:,1]);h-=max(0.,(h-c[:,2]).max())*.6+4.;c[:,2]=h;c=spline(c,24)                # ruhige Linie statt jeder Welle der Verkleidung
        p.add(sweep(c,V3([(-8,-4),(8,-4),(8,5),(-8,5)]),up=(0,0,1)),'gefraest');p.add(tube(c-V3([0,0,5.2]),4.2,10),'unterlicht')
        for q,d in((c[0],c[0]-c[1]),(c[-1],c[-1]-c[-2])):p.add(ext(rrect(19,13,3),-1,5,1,k=1).xf(aim(unit(d),(0,0,1)),q-V3([0,0,1.])),'schwarz')
        p.add(tube(spline([c[-1]+V3([0,0,2]),c[-1]+V3([-g*20,8,6]),c[-1]+V3([-g*70,10,14])],8),2.4,8),'kabel')
    B.an('frame',p)
HORN=167.5
def teilkopie(B,name,mat,f):
    """Serienteil kopieren, einzelne Flaechen des Stoffs mat bekommen nach f(Mitten, alter Stoff) einen anderen"""
    p=P()
    for d in B.M[name].surf:
        T=d['T'];m=f(d['V'][T].mean(1),d['mat']) if d['mat']==mat else np.full(len(T),d['mat'])
        for w in np.unique(m):p.add(Geo(d['V'].copy(),T[m==w]),str(w))
    return p
@teil('felgen','jt_fel_farbe','jet')
def _(B):
    """Serienrad frisch gepulvert (Farbe des Spielers), Felgenhorn blank gedreht, dazu ein Metallventil"""
    for s,e in(('v','wheel_f'),('h','wheel_r')):
        o=B.ort(e);f=lambda c,d:np.where((np.hypot(c[:,1]-o[1],c[:,2]-o[2])>HORN)&(np.abs(c[:,0])>40),'gefraest',d)
        q=teilkopie(B,'felgen__stock__'+s,'felge',f)
        B.an(e,q,'__'+s,o=o)
# ================================================================ Lenker ohne Haube, Sitzbezug, Sturzbuegel
def nackt(B,rohr_m,halter='gefraest'):
    """Umbau auf freien Lenker: die grosse Haube ist ab, Vorbau auf dem Lenkrohr, Oberklemme mit vier Schrauben, Traeger fuer das Serieninstrument"""
    p=P();c=fillet([(-357,148,1038),(-253,198.5,1047),(-150,226,1052),(-62,238,1012),(62,238,1012),(150,226,1052),(253,198.5,1047),(357,148,1038)],[0,120,60,44,44,60,120,0],16);c=resample(spline(V3(c),160) if False else V3(c),72,False)
    p.add(tube(c,[14.2-3.2*np.clip((abs(q[0])-70)/60,0,1) for q in c],22),rohr_m);A=V3([0,-math.sin(math.radians(26.8)),math.cos(math.radians(26.8))]);a=V3([0,285,888]);b=V3([0,238,1012.]);M=aim(unit(b-a),(0,1,0))
    p.add(rev(fillet([(0,-6),(21,-6),(23,-4),(23,30),(19,36),(17,60),(19,88),(26,96),(26,104),(0,104)],[0,1,2,3,3,8,4,3,1,0],20),36).xf(M,a),halter);L=float(np.linalg.norm(b-a))
    for g in(1,-1):
        o=ccw(fillet([(-22,-24),(22,-24),(22,0),(-22,0)],[4,4,1,1],16,True));p.add(ext(o,g*23-10,g*23+10,1.2,k=2).xf(np.stack([M[:,1]*0+V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1),b),halter)          # untere Schale
        o=ccw(fillet([(-22,.8),(22,.8),(22,12),(12,21),(-12,21),(-22,12)],[1,1,5,7,7,5],20,True));p.add(ext(o,g*23-10,g*23+10,1.2,k=2).xf(np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1),b),halter)
        for y in(17.,-17.):p+=bolt(6,typ='inbus').xf(aim((0,0,1)),b+V3([g*23,y,14.5]))
    p.add(ext(ccw(rr(62,30,6)),-31,-22,1.2,k=2).xf(np.eye(3),b+V3([0,0,2.])),halter)
    # Traeger und Gehaeuse fuer das Instrument
    G=alle_punkte(B.M['tacho__stock'],('glas',));k,E=pca(G);n=E[2] if E[2][1]<0 else -E[2];u=np.cross(n,(1,0,0));u=u if u[2]>0 else -u;R=np.stack([V3([1.,0,0]),u,n],1);R=R if np.linalg.det(R)>0 else np.stack([V3([-1.,0,0]),u,n],1);k=B.ort('tacho__stock')
    o=ccw(fillet([(-88,-4),(-74,-34),(-30,-50),(30,-50),(74,-34),(88,-4),(70,26),(36,44),(-36,44),(-70,26)],[14,16,20,20,16,14,18,20,20,18],16,True));o=resample(V3(o),90,True)
    H=[(-34,16),(-34,9),(-31,4),(-22,.6),(-6,0),(3.4,0),(4.4,1.),(4.4,3.)];Q=[np.c_[inset(o,e) if e else o,np.full(len(o),z)] for z,e in H];g=grid(np.stack(Q),False,True);m_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (m_[:,:2]*g.V[g.T].mean(1)[:,:2]).sum()>0 else g.flip()
    p.add(g.xf(R,k),'plastik');p.add(cap(inset(o,16),-34,False).xf(R,k),'plastik')
    q=inset(o,3.);p.add(cap(q,-2.,True,[circle(43,48),circle(20.5,30,(-66,0)),circle(20.5,30,(66,0)),rr(82,17,4,(0,-51)) if False else circle(.5,6,(0,-40))]).xf(R,k),'schwarz')
    for g_ in(1,-1):
        e=k+R@V3([g_*34*(1 if R[0,0]>0 else -1),-6,-33.]);p.add(band([b+V3([g_*38,12,16]),b+V3([g_*38,26,34]),e+V3([0,8,-6]),e],16,3.,(1,0,0),6),'schwarz');p+=bolt(5,typ='inbus').xf(aim((0,.2,1)),b+V3([g_*38,14,20.]))
        s=V3([g_*150,215,1095]);r=V3([g_*140,227.6,1050]);p.add(tube([r+V3([0,0,4]),r+V3([0,-3,22]),s+V3([0,0,2.])],[8,7,7],16,fil=8),'schwarz');p.add(rev([(11.4,-9),(17,-9),(18,-8),(18,8),(17,9),(11.4,9)],28).xf(aim((g_*1.,-.13,0)),r),'schwarz')                # Klemme mit Aufnahme fuer den Spiegel
    B.an('steer',p)
OHNE_HAUBE=dict(aus=['verkleidung__jt_vkl_scheibe'])
@teil('lenker','jt_len_nackt','jet',farbe=['#c79a3c',.85,.27],farben=dict(jt_len_nackt_rot=['#b01216',.75,.28],jt_len_nackt_blau=['#1445b8',.75,.28]),**OHNE_HAUBE)
def _(B):nackt(B,'rot','schwarz')
@teil('lenker','jt_len_carbon','jet',**OHNE_HAUBE)
def _(B):nackt(B,'carbon','gefraest')
@teil('sitzbank','jt_sit_grip','jet',farbe=['#a8141a',0.,.6])
def _(B):
    """Gripper-Bezug: raue Seiten, feine Querrippen auf der Sitzflaeche, farbige Doppelnaht"""
    B.an('frame',kopie(B,'sitzbank__stock',{'sitz':'gummi'}));D=dreiecke(B,'sitzbank__stock');p=P();naht={1:[],-1:[]}
    for y in np.arange(-520,30,17.):
        q=[]
        for x in np.linspace(-104,104,15):
            t=strahl(D,(x,y,960),(0,0,-1))
            if t is not None and t[2]>705:q.append(t)
        if len(q)<6:continue
        q=V3(q);k=np.abs(np.diff(q[:,2]))<17;i=len(q)//2;a=i;b=i
        while a>0 and k[a-1]:a-=1
        while b<len(q)-1 and k[b]:b+=1
        q=q[a:b+1]
        if len(q)<6:continue
        q=resample(q,11,False);r=np.full(11,5.6);r[0]=r[-1]=3.9;p.add(tube(q-V3([0,0,3.8]),r,8,caps=None,exakt=True),'gummi');naht[-1].append(q[0]);naht[1].append(q[-1])
    for g in(1,-1):
        c=V3(naht[g]);f=lambda v:np.convolve(np.pad(v,3,'edge'),np.ones(7)/7,'valid');x=f(c[:,0]);y=c[:,1];Z_=[]
        for d in(3.,8.):
            l=[]
            for a,b in zip(x,y):
                t=strahl(D,(a+g*d,b,960),(0,0,-1));l.append(t if t is not None else V3([a+g*d,b,np.nan]))
            l=V3(l);l=l[np.isfinite(l[:,2])];l[:,2]=f(l[:,2])+1.1;l[:,0]+=g*.9;p.add(tube(resample(l,30,False),1.7,6),'rot')
    B.an('frame',p,'__rippen')
@teil('buegel','jt_bue_stunt','jet',farbe=['#111112',.2,.4],farben=dict(jt_bue_stunt_rot=['#b01216',.1,.3],jt_bue_stunt_weiss=['#e9e9e6',0.,.35]))
def _(B):
    """Sturzbuegel: je Seite eine Rohrschleife vor der Flanke, drei Streben zu den Verschraubungen unter dem Trittbrett, zwei Schleifklötze"""
    D=dreiecke(B,'frame');p=P()
    for g in(1,-1):
        f=lambda y,z:(lambda t:abs(t[0]) if t is not None else 190.)(strahl(D,(g*420,y,z),(-g,0,0)));X=max(f(y,z) for y in(-170,-60,60,180,250) for z in(250,285,320))+27
        o=[(g*X,246,268),(g*X,262,330),(g*X,226,396),(g*(X-2),120,352),(g*(X-2),-150,338),(g*(X-2),-196,300),(g*(X-2),-176,262)];o=fillet(o+[o[0]],[0,34,34,70,40,34,0,0],16);p.add(tube(V3(o),12.,14),"rot")
        for y,z in((210,266),(20,262),(-46,262)):
            i=V3([g*(X-3),y,z]);u=lambda x:(lambda t:t if t is not None else V3([g*x,y,236.]))(strahl(D,(g*x,y,120),(0,0,1)));q0,q1=u(126),u(150);m=(q0+q1)/2;t=unit(q1-q0);n=np.cross(V3([0,1.,0]),t);n=n if n[2]<0 else -n          # n zeigt vom Boden weg nach unten
            m=m+n*max(0.,float((u(138)-m)@n));e=m+n*12.;p.add(tube([i,i+V3([-g*16,0,-9]),e+t*24,e-t*14],9.,10,fil=14),'rot');M_=np.stack([t,np.cross(n,t),n],1);p.add(ext(ccw(rr(66,34,8)),-.5,4.5,1.2,[circle(4.5,12,(x,0)) for x in(-25,25)],k=2).xf(M_,m),'schwarz')
            for x in(-25,25):p+=bolt(8,typ='inbus').xf(aim(n),m+t*x+n*4.5)
            d=unit(V3([-g*16,0,-9.]));p.add(rev([(9.,-2),(11.4,-.4),(9.,2)],20).xf(aim(d),i+d*12),'schwarz')
        for y in(140,-70):
            z=np.interp(y,[-150,120],[338,352]);p.add(rev([(12.4,-30),(21,-30),(24,-26),(24,26),(21,30),(12.4,30)],30).xf(aim((0,1,.05)),(g*(X-2),y,z)),'plastik')
            for s in(-20,20):p.add(rev([(24.1,s-1.2),(24.7,s-1.2),(24.7,s+1.2),(24.1,s+1.2)],30).xf(aim((0,1,.05)),(g*(X-2),y,z)),'stahl')
    B.an('frame',p)
# ================================================================ Neue Teile aus den Laeden
def huelle(D,x0,x1,luft,w0=.0):
    """Flaeche im Abstand luft ueber der Birne, aussen: f(x,y,h), x laengs, y rundum (mm)"""
    X=np.linspace(x0,x1,40);Q=V3([D.b.p(t) for t in X]);R=V3([D.r(t) for t in X]);T=V3([D.b.d(t) for t in X]);O=V3([1.,0,0])-T*T[:,:1];O/=np.linalg.norm(O,axis=1)[:,None];U=np.cross(T,O)
    def f(x,y,h):
        i=lambda A:np.stack([np.interp(x,X,A[:,k]) for k in range(3)],1);r=np.interp(x,X,R)+luft;w=y/r+w0;return i(Q)+(i(O)*np.cos(w)[:,None]+i(U)*np.sin(w)[:,None])*(r+h)[:,None]
    return f
@teil('auspuff','jt_aus_nextr','jet')
def _(B):
    """Sportauspuff mit Pruefzeichen: matt schwarze Birne, gelochtes schwarzes Hitzeblech, dicker schwarzer Alutopf mit blanker Kappe und eingeschlagenem Pruefschild"""
    import teile_zub_jet as J
    a,e=V3([188,-774,446]),V3([197,-486,324]);D=J.Birne(J.weg(J.AW[:-2],a,e),[(q,r*(.94 if .2<q<.6 else 1.)) for q,r in J.PROF]);p=P();D.koerper(p,(.02,.10,.20,.30,.40,.50,.60,.69,.765,.84,.90,.955),'schwarz',dict(b=J.anlauf(.08,.2),oel=.1),'schwarz',1.,.4,32);D.flansch(p,'schwarz')
    x0,x1=D.x(.205),D.x(.50);f=huelle(D,x0,x1,7.);l=x1-x0;m=(x0+x1)/2;u=fillet([(m-l*.47,-26),(m-l*.36,-44),(m+l*.40,-46),(m+l*.47,-28),(m+l*.47,26),(m+l*.38,42),(m-l*.34,40),(m-l*.47,24)],12,30,True)
    lo=[rr(20,5.4,2.6,(x,y)) for j,y in enumerate(np.arange(-27,28,9.)) for x in np.arange(m-l*.34+(13 if j%2 else 0),m+l*.36,26)];p.add(formblech(u,lo,f,1.3,(9,8)),'bruenier')
    for x,y in((m-l*.42,0),(m+l*.43,0)):
        k=f(V3([x]),V3([y]),V3([0.]))[0];n=unit(k-D.b.p(x));p.add(tube([k-n*9,k-n*.5],6.5,14),'stahl');p+=bolt(5,typ='inbus').xf(aim(n),k+n*1.4)
    R=37.;d,L,M=J.topf(p,a,e,R,'schwarz',vorn='schwarz',hinten='gefraest',b=.06,vl=18,hl=26);J.nietring(p,a,M,R+1.2,12,14,'alu',2.4);J.nietring(p,a,M,R+1.2,L-17,14,'schraube',2.4)
    p.add(rev([(R-.2,L-60),(R+.9,L-59),(R+.9,L-54),(R-.2,L-53)],56).xf(M,a),'gefraest')
    g=lambda x,y,h:np.stack([(R+h)*np.cos(y/R+.35),-(R+h)*np.sin(y/R+.35),x],1)@M.T+a;p.add(formblech(rr(40,18,2,(58,0)),[circle(1.3,8,(58+q,0)) for q in(-17,17)],g,.7,(200,5)),'alu');wort(p,a,d,R+.75,58,'E9',8,'schwarz',oben=-.36);wort(p,a,d,R+.05,L*.60,'NEXT R',15,'dekorw',oben=-.36)
    o=J.auslass(p,a,d,L,M,12.5,18,'edelstahl');J.halter(p,None,'schwarz');J.klemme(p,D,.16,(140,-470,258),'schwarz');z=J.topfhalter(p,a,d,M,R,L*.42,'schwarz');p.add(tube([z,(120,-566,361)],6,12),'schwarz');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,d)
@teil('auspuff','jt_aus_c10','jet')
def _(B):
    """Handgeschweisster Auspuff mit ovalem Carbon-Topf, schwarze Kappen, Pruefzeichen"""
    import teile_zub_jet as J
    W=[V3([157,-250,196.3]),V3([160,-338,189]),V3([160,-405,198]),V3([161,-490,217]),V3([161,-590,247]),V3([161,-690,294]),V3([163,-765,343]),V3([167,-818,384]),V3([175,-850,420]),V3([184,-846,452])]
    a,e=V3([190,-782,448]),V3([202,-470,322]);D=J.Birne(J.weg(W,a,e),[(q,r*(.97 if .2<q<.6 else 1.)) for q,r in J.PROF]);p=P();S=(.02,.075,.13,.185,.24,.295,.35,.42,.49,.555,.62,.68,.735,.79,.845,.895,.94,.975)
    D.koerper(p,S,'edelstahl',dict(b=J.anlauf(.03,.14),oel=.04),'heiss',1.05,.5,28);D.flansch(p)
    M,q,L=achse(a,e);n=60;t=np.linspace(0,2*math.pi,n+1)[:-1];ov=lambda k,z:np.stack([k*33*np.sign(np.cos(t))*np.abs(np.cos(t))**.82,k*45*np.sign(np.sin(t))*np.abs(np.sin(t))**.82,np.full(n,z)],1);kz=lambda l:mantel(ov,l,M,a)
    p.add(kz([(1,22)]+[(1,z) for z in np.linspace(46,L-60,7)]+[(1,L-34)]),'carbon');p.add(kz([(.02,0),(.42,0),(.74,3),(.95,10),(1.04,16),(1.045,27),(1.,27.6)]),'schwarz');p.add(kz([(1.,L-39.6),(1.045,L-39),(1.045,L-24),(.99,L-11),(.80,L-3),(.55,L),(.40,L)]),'schwarz')
    for z in(22,L-31):
        for i in range(12):
            w=2*math.pi*(i+.5)/12;c=ov(1.045,z)[int(round(w/(2*math.pi)*n))%n];k=unit(V3([c[0]/33**2,c[1]/45**2,0]));p.add(rev([(2.7,-.6),(2.7,.2),(2.2,1.1),(1.1,1.6),(0,1.7)],10).xf(M@aim(k),a+M@c),'schraube')
    wort(p,a,q,33.4,L*.71,'CARRERA 10',12,'dekorw',oben=0.);o=J.auslass(p,a,q,L,M,13,16,'schwarz')
    J.halter(p,None,'edelstahl');J.klemme(p,D,.30,(140,-512,280));p.add(kz([(1.,L*.46-11),(1.05,L*.46-10.6),(1.05,L*.46+10.6),(1.,L*.46+11)]),'edelstahl');c=a+q*L*.46;h=unit(V3([116,c[1]-6,c[2]-26])-c);h=unit(h-q*(h@q));z=c+h*43;p.add(tube([c+h*31,z],5,14),'stahl');p.add(tube([c+h*36,c+h*43],10,18),'gummi');p.add(tube([z,(120,-566,361)],6,12),'edelstahl');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,q)
@teil('gepaeck','jt_gep_koffer','jet',farbe=['#8c0d0b',0.,.14],aus=['spoiler__'])
def _(B):
    """Topcase 28 Liter auf schwarzem Rohrtraeger mit Haltegriffen; der Traeger sitzt auf den Punkten des Serienhaltegriffs"""
    from teile_zub_vg import koffer
    D=dreiecke(B,'frame');p=P();Z=lambda x,y:(lambda t:t[2] if t is not None else 868.)(strahl(D,(x,y,1000),(0,0,-1)))
    for g in(1,-1):
        z=Z(g*92,-742);h=Z(g*46,-790)
        p.add(tube([(g*92,-738,z-3),(g*92,-748,934),(g*92,-900,934),(g*58,-944,934),(0,-944,934)],9,18,fil=26),'schwarz');p.add(tube([(g*46,-790,h-3),(g*46,-796,h+22),(g*70,-850,928),(g*92,-868,934)],8,16,fil=14),'schwarz')
        p.add(tube([(g*92,-762,934),(g*136,-772,930),(g*140,-884,930),(g*92,-900,934)],8,18,fil=24),'schwarz');p.add(tube([(g*138,-800,930),(g*139.6,-858,930)],10.6,18),'gummi')
        for x,y,k in((92,-738,z),(46,-790,h)):p.add(ext(rrect(34,40,8),-2,3,1,k=2).xf(np.eye(3),V3([g*x,y,k])),'schwarz');p+=bolt(8,typ='inbus').xf(aim((0,0,1)),V3([g*x-11*g,y+12,k+3]))
    p.add(ext(ccw(rrect(196,212,16)),0,4,.8,[rr(12,52,5.8,(x,y)) for x in(-62,-31,0,31,62) for y in(-58,58)]+[rr(120,12,5.8,(0,0))],k=2).xf(np.eye(3),V3([0,-838,942])),'schwarz')
    p.add(ext(ccw(rrect(188,172,14)),0,9,2,k=2).xf(np.eye(3),V3([0,-838,946])),'plastik')
    for x in(-80,80):
        for y in(-762,-914):p+=bolt(6,typ='inbus').xf(aim((0,0,1)),V3([x,y+(8 if y>-800 else -8),946]))
    koffer(p,V3([0,-676,954.]),392.,322.,286.);B.an('frame',p);B._kette('frame');B.N.append(Node(B.pre+'__oben','frame',V3([0,-828,1240.])))
@teil('felgen','jt_fel_rand','jet',farbe=['#c40f14',0.,.35])
def _(B):
    """Serienrad mit rotem Klebestreifen auf dem Felgenhorn, beide Seiten"""
    for q,e in(('v','wheel_f'),('h','wheel_r')):
        o=B.ort(e);p=kopie(B,'felgen__stock__'+q);D=dreiecke(B,'felgen__stock__'+q)
        for g in(1,-1):
            f=[]
            for r in np.arange(158,178,1.):
                h=[strahl(D,(g*140,o[1]+r*math.cos(w),o[2]+r*math.sin(w)),(-g,0,0)) for w in(.35,1.4,2.45,3.5,4.55,5.6)];h=[abs(t[0]) for t in h if t is not None];f.append((r,float(np.median(h)) if len(h)>3 else np.nan))
            f=V3(f);f=f[np.isfinite(f[:,1])];k=f[f[:,1]>f[:,1].max()-7.];r1=k[-1,0]-.8;r0=max(k[0,0],r1-6.);rr_=np.linspace(r0,r1,5);x=np.interp(rr_,f[:,0],f[:,1])+.5
            c=g*o[0]*0;pr=[(r,h) for r,h in zip(rr_,x)];G=rev([(rr_[0],x[0]-.5)]+pr+[(rr_[-1],x[-1]-.5)],96).xf(aim((g*1.,0,0)),V3([0,o[1],o[2]]));N=np.cross(G.V[G.T[:,1]]-G.V[G.T[:,0]],G.V[G.T[:,2]]-G.V[G.T[:,0]])[:,0].sum()*g;p.add(G if N>0 else G.flip(),'rot')
        B.an(e,p,'__'+q,o=o)
@teil('sitzbank','jt_sit_carbon','jet')
def _(B):
    """Einsitzer: straffer Schaumsitz vorn, dahinter eine Hoeckerschale aus Carbon mit Lehnpolster und sechs Schrauben"""
    D=dreiecke(B,'sitzbank__stock');B.an('frame',kopie(B,'sitzbank__stock',{'sitz':'gummi'}));p=P();W=np.radians(np.linspace(4,176,41));zc=722.
    def schnitt(y):
        r=[]
        for w in W:
            t=strahl(D,(300*math.cos(w),y,zc+300*math.sin(w)),(-math.cos(w),0,-math.sin(w)));r.append(math.hypot(t[0],t[2]-zc) if t is not None else np.nan)
        r=V3(r);k=np.isfinite(r);r=np.interp(np.arange(len(r)),np.where(k)[0],r[k]) if k.sum()>5 else None
        return None if r is None else (r+r[::-1])/2
    Y=np.arange(-226,-524,-9.);R=[schnitt(y) for y in Y];g=[i for i,r in enumerate(R) if r is not None];Y=Y[g];R=np.stack([R[i] for i in g]);gl=lambda A,n:np.stack([np.convolve(np.pad(A[:,k],n,'edge'),np.ones(2*n+1)/(2*n+1),'valid') for k in range(A.shape[1])],1);R=gl(R,2)
    form=np.clip((np.sin(W)-.30)/.62,0,1);form=form*form*(3-2*form);rad=lambda y:V3([np.interp(-y,-Y,R[:,k]) for k in range(len(W))])
    def ring(y,h,auf):r=rad(y)+auf+h*form;return np.stack([r*np.cos(W),np.full(len(W),y),zc+r*np.sin(W)],1)
    H=lambda y:64*(1-np.clip((-y-258)/262.,0,1)**1.5)
    Q=[ring(-226,0,-1.),ring(-226,0,2.2),ring(-227,3,3.),ring(-231,14,3.2),ring(-240,38,3.2),ring(-247,53,3.2),ring(-253,60,3.2),ring(-262,63.6,3.2)]+[ring(y,H(y),3.2) for y in np.arange(-276,Y[-1]+8,-14.)]+[ring(Y[-1]+4,H(Y[-1]+4),3.),ring(Y[-1],H(Y[-1])-1.5,-1.)]
    f=grid(np.stack(Q));n=np.cross(f.V[f.T[:,1]]-f.V[f.T[:,0]],f.V[f.T[:,2]]-f.V[f.T[:,0]]);f=f if (n*(f.V[f.T].mean(1)-V3([0,-380,zc]))).sum()>0 else f.flip();p.add(f,'carbon')
    for e in(0,-1):c=V3([q[e] for q in Q[1:-1]]);p.add(tube(c,2.6,8),'schwarz')                                          # Kantenschutz unten
    p.add(tube(ring(-226,0,1.),2.4,8),'schwarz')
    # Lehnpolster auf der Vorderseite der Schale
    a=ring(-228,8,3.2);b=ring(-251,58,3.2);k=np.abs(np.degrees(W)-90)<34;a=a[k];b=b[k];n=unit(np.cross(V3([1.,0,0]),(b-a).mean(0)));n=n if n[1]>0 else -n;Z=[]
    for t in np.linspace(0,1,9):
        q=a+(b-a)*t;x=np.linspace(-1,1,len(q));Z.append(q+n*(1.+13*np.clip(1-np.abs(x)**5,0,1)*np.clip(1-abs(2*t-1)**5,0,1))[:,None])
    f=grid(np.stack(Z));m=np.cross(f.V[f.T[:,1]]-f.V[f.T[:,0]],f.V[f.T[:,2]]-f.V[f.T[:,0]]).sum(0);p.add(f if m@n>0 else f.flip(),'gummi')
    for y in(-262,-380,-490):
        for e in(2,-3):
            r=ring(y,0,3.2);c=r[e];d=unit(V3([c[0],0,c[2]-zc]));p.add(rev([(8,-1),(8,.8),(7,1.4),(4,1.4)],18).xf(aim(d),c),'gefraest');p+=bolt(5,typ='inbus').xf(aim(d),c+d*1.2)
    B.an('frame',p,'__hoecker')
