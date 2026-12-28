#!/usr/bin/env python3
"""Zubehoer Yamaha R125, Teil 3: Lenkerhaelften, Griffe, Hebel, Spiegel, Zusatzanzeigen, Handyhalter, Ladebuchse"""
from teile_zub_yr_motor import *
import teile_zub_lib as Z_,moped_r125_vorn as VO
from teile_zub_nx import _hebel_nx,zieh,revolve_kugel
import teile_zub_allg as AL,teile_zub_sim as SI
from moped_kit import text_geo
import moped_r125_technik as TY
GG=['griffe__stock__l','griffe__stock__r'];E_=CP.GE;ALU_=['#c5c8cc',.9,.26]
def y_ring(R=32.6,b=8.6):
    """Klemmring auf dem Standrohr rechts, hinten offen mit zwei Schrauben"""
    p=P();o=CP.br(CP.HX,CP.RV,0);M=CP.FR;p.add(rev([(25.4,1),(R-1.2,1),(R,2.2),(R,16.8),(R-1.2,18),(25.4,18)],56).xf(M,o),'rot')
    for g in(-1,1):p.add(ext(rrect(b,17,2.4),1.6,17.4,1.2,k=2).xf(M,o+M@V3([12+g*(b/2+1.2),-R-4,0])),'rot')
    for h in(5.6,13.4):p+=bolt(5,typ='inbus').xf(aim((1,0,0)),o+M@V3([12+b+1.4,-R-6,h]))
    return p
def y_lenker(B,d,klemme,rohr='gefraest'):
    """d = Versatz des Griffs rechts in mm; Schalter, Kupplungsbock und Zuege kommen mit, Hebel, Griffe und Bremspumpe stellt das Spiel nach (bike_visual.gd _lenker_setzen)"""
    d=V3(d,float);l=d*[-1,1,1];s=CP.schalter_r().xf(t=d)+(CP.bock(False)+CP.schalter_l()).mir().xf(t=l);a=CP.GI-CP.GR*131+d
    p=P((tube([a,CP.GI-CP.GR*20+d,CP.GI+CP.GR*(CP.GL-14)+d],11,22),rohr,None));p.add(rev([(0,0),(9,0),(10.4,1.2),(10.4,6),(0,6)],24).xf(aim(CP.GR),a-CP.GR*4),rohr);B.an('steer',(p+klemme()).both());B.an('steer',s,'__schalter');B.an('steer',zieh(CP.zuege(),(0,d[1],d[2])),'__zuege')
    for q,g in(('l',-1),('r',1)):
        for m in('ik_hand_','anb_griff_'):n=B.M[m+q];B._kette('steer');B.N.append(Z_.Node(m+q+'__'+B.t['id'],'steer',n.o+d*[g,1,1],n.R))
@teil('lenker','yr_len_race',R_,farbe=['#b01216',.75,.28])
def _(B):
    """flache Rennstummel: gefraester Ring auf der Gabel, kurzer Arm, das Rohr einzeln geklemmt"""
    d=V3([0,6,-15.])
    def k():
        p=y_ring();m=CP.GI-CP.GR*107+d;c=CP.br(CP.HX,CP.RV,9.5);b0,b1=CP.br(CP.HX,CP.RV,-60),CP.br(CP.HX,CP.RV,60)
        p.add(sdf_geo(lambda x,y,z:smax(smin(s_cap(x,y,z,c+V3([14,20,0]),m,10.,12.5),s_cyl(x,y,z,m-CP.GR*18,m+CP.GR*18,18.,2.),7),-s_cyl(x,y,z,b0,b1,25.6,.3),1.2),(80,360,850),(200,470,960),2.4,tris=1500),'rot')
        for g in(-10,10):p+=bolt(6,typ='inbus').xf(aim(CP.GF_),m+CP.GR*g+CP.GF_*17.4)
        return p
    y_lenker(B,d,k)
@teil('lenker','yr_len_hoch',R_)
def _(B):
    """hohe Stummel: Klemmring, Turm nach oben, das Rohr sitzt 40 mm hoeher (Vorbild: hohe Lenkerhaelften von Accossato, 41 mm)"""
    d=V3([0,-8,40.])
    def k():
        p=y_ring().re(rot='kasten');m=CP.GI-CP.GR*106+d;c=CP.br(CP.HX,CP.RV,10)+V3([19,16,0]);b0,b1=CP.br(CP.HX,CP.RV,-60),CP.br(CP.HX,CP.RV,90)
        p.add(sdf_geo(lambda x,y,z:smax(smin(smin(s_cap(x,y,z,c,m-V3([0,0,24]),10.,11.5),s_box(x,y,z,m-V3([0,0,14]),(14,13,18),3.),8),s_cyl(x,y,z,m-CP.GR*18,m+CP.GR*18,17.6,2.),5),-s_cyl(x,y,z,b0,b1,26.4,.3),1.2),(80,340,860),(200,470,1010),2.4,tris=1700),'kasten')
        for g in(-10,10):p+=bolt(6,typ='inbus').xf(aim(CP.GU),m+CP.GR*g+CP.GU*17.4)
        for i in range(6):p.add(ext(rrect(8 if i%2 else 12,1.1,.3),0,.5,.1,k=1).xf(aim((0,-1,0),(0,0,1)),m+V3([0,-13.1,-30+i*4])),'dekorw')
        return p
    y_lenker(B,d,k)
# ================================================================ Griffe und Lenkerenden
def _g(q):
    return (CP.GI,CP.GR) if q=='r' else (CP.GI*[-1,1,1],CP.GR*[-1,1,1])
def y_stil(stil,L):
    """Gummi um z, z=0 innen; Bund innen, Muster nach Art, mit weniger Flaechen als AL.griff_stil"""
    st=lambda x,a,b:np.clip((x-a)/(b-a),0,1);bu=lambda z:7.5*(1-st(z,4.5,7.))+2.4*st(z,L-7,L-4);k=lambda z:(z>9)*(z<L-9)
    if stil=='rille':p=AL.gummi_rohr(L,lambda a,z:15.6+bu(z)+1.1*np.where(np.round(z/2.1).astype(int)%3==0,-.7,.8)*k(z),None,24,2.1)
    elif stil=='zwei':
        f=lambda a,z:(np.abs(np.angle(np.exp(1j*(a-1.35))))<1.05)*(z>13)*(z<L-12)>0
        p=AL.gummi_rohr(L,lambda a,z:15.6+bu(z)+np.where(f(a,z),.9,np.where((np.round(a*20/math.pi)+np.round(z/3.))%2==0,1.2,-.2)*k(z)),f,40,3.)
    elif stil=='renn':p=AL.gummi_rohr(L,lambda a,z:15.9+bu(z)+np.where((np.round(a*18/math.pi)+np.round(z/3.))%2==0,1.1,-.2)*(z>13)*(z<L-15),lambda a,z:((z>7.2)&(z<12.4))|((z>L-14)&(z<L-8.5)),36,3.)
    else:p=AL.gummi_rohr(L,lambda a,z:17.+bu(z)+1.1*np.sin((z-9)/(L-18)*math.pi).clip(0)*k(z)+.5*np.clip(np.sin(z*2*math.pi/11.)*3,-1,.6),None,28,2.8)
    p.add(rev([(11.2,-.2),(22.9,-.2),(23.1,.3)],36).flip() if 0 else rev([(23.1,.3),(22.9,-.2),(11.2,-.2)][::-1],36),'gummi');p.add(rev([(18.,L-.2),(15.,L+.6),(0,L+.6)],32),'gummi');return p
def y_griff(B,stil=None,ende=None,ringe=()):
    """stil None = Gummi der Serie; ende = P um z ab Lenkerende (z=0) oder None = Seriengewicht"""
    for q in'lr':
        o,d=_g(q);M=aim(d,(0,0,1));p=P();L=CP.GL-13.
        if stil:p+=y_stil(stil,L+22).xf(M,o-d*22)
        else:p+=kopie(B,'griffe__stock__'+q,{},nur=('gummi',))
        for z in ringe:p.add(rev([(14.6,-2.6),(18.6,-2.6),(19.,-2.2),(19.,2.2),(18.6,2.6),(14.6,2.6)],40).xf(M,o+d*z),'rot')
        if ende:p+=ende().xf(M,o+d*(L+.7))
        else:p+=kopie(B,'griffe__stock__'+q,{},nur=('bruenier',))
        B.an('steer',p,'__'+q,ang=48)
@teil('griffe','yr_gri_weich',R_)
def _(B):y_griff(B,'rille')
@teil('griffe','yr_gri_domino',R_,farbe=['#4c5056',0.,.75])
def _(B):y_griff(B,'zwei')
@teil('griffe','yr_gri_lab',R_,farbe=ALU_)
def _(B):y_griff(B,'gel',lambda:e_kurz(),ringe=(8,40,72))
def e_kurz():
    """kurz und konisch"""
    p=P((rev(fillet([(0,0),(15.6,0),(16.2,1),(16.2,4),(10.2,17),(9,18),(4,18),(4,14),(0,14)],[0,0,.5,1.5,1,1,.4,0,0],14),44),'rot',None));return p+bolt(6,typ='inbus',washer=False).xf(t=(0,0,13))
def e_schlitz():
    """schweres Gewicht: gedreht, sechs laengs gefraeste Schlitze, blanke Kante"""
    n=72;w=np.arange(n)*TAU/n;p=P();R=[]
    for z,r,k in((0,16.4,0),(5,16.4,0),(6.4,16.6,1),(26,16.6,1),(27.4,16.2,0),(31,14.8,0),(33.4,12.4,0),(34,10,0)):
        q=r-k*3.4*(np.abs(((np.degrees(w)+30)%60)-30)<9);R.append(np.stack([q*np.cos(w),q*np.sin(w),np.full(n,float(z))],1))
    g=grid(np.stack(R),False,True);c=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (c*(g.V[g.T].mean(1)*V3([1,1,0]))).sum()>0 else g.flip();p.add(g,'rot');p.add(rev([(10.1,34),(8.6,34),(7.8,33),(7.8,28),(0,28)],30),'rot');p.add(rev([(16.3,27.2),(16.7,27.6),(15.1,31),(14.7,30.6)],44),'gefraest');return p+bolt(6,typ='inbus',washer=False).xf(t=(0,0,28))
@teil('griffe','yr_gri_blaze',R_,farbe=['#1f1b9c',.6,.3])
def _(B):y_griff(B,None,e_schlitz)
@teil('griffe','yr_gri_dreh',R_,farbe=ALU_)
def _(B):y_griff(B,None,e_kurz)
@teil('griffe','jt_gri_enden',R_,bau='yr',farbe=ALU_)
def _(B):y_griff(B,'rille',lambda:AL.lenkerende('rille'))
@teil('griffe','ri_gri_gewicht',R_,bau='yr',farbe=ROT_)
def _(B):y_griff(B,None,lambda:AL.lenkerende('ring'))
@teil('griffe','jt_gri_progrip',R_,bau='yr',farbe=['#1c56c8',0.,.5])
def _(B):y_griff(B,'renn')
# ================================================================ Hebel
@teil('griffe','yr_heb_kurz',R_,farbe=['#5b5f66',.85,.3],mit=GG,aus=['armaturen__stock'])
def _(B):_hebel_nx(B,.82,blatt='rot',wurzel='schwarz',rad='gefraest')
@teil('griffe','yr_heb_klapp',R_,farbe=ROT_,mit=GG,aus=['armaturen__stock'])
def _(B):_hebel_nx(B,.74,blatt='schwarz',wurzel='rot',rad='rot')
def y_schutz(stoff,breit=1.):
    """Buegel vom Lenkerende vor den Hebel, rechte Seite"""
    E=E_;p=P();p.add(rev([(0,-1),(15.4,-1),(16.4,0),(16.4,13),(15,15),(6,15),(6,13),(0,13)],40).xf(aim(CP.GR),E),'gefraest' if stoff!='rot' else 'rot');p+=bolt(6,typ='inbus',washer=False).xf(aim(CP.GR),E+CP.GR*13)
    c=spline(V3([E+CP.GR*7+[2,6,0],E+CP.GR*8+[12,34,-3],(377,364,860),(379,416,850),(356,455,848),(312,466,858)]),32);t=np.linspace(0,1,32)
    p.add(sweep(c,superell(.5,.5,3.4,16),up=(0,0,1),scale=np.stack([np.interp(t,[0,.1,.5,1],[9,7.,6.6,5.]),np.interp(t,[0,.12,.45,.85,1],[17,19,23*breit,21*breit,11])],1)),stoff)
    if stoff=='carbon':
        for q in(c[2],):p.add(rev([(0,-1),(6,-1),(6.4,0),(5,1.6),(0,1.8)],18).xf(aim((1,-.3,.1)),q+[4.4,0,0]),'gefraest')
    else:
        for i in(10,16,22):q=c[i];d=unit(c[i+1]-c[i-1]);n=unit(np.cross(d,(0,0,1.)));n=n if n[0]+n[1]>0 else -n;p.add(ext(rrect(13,4,1.8),-.3,.5,.2,k=1).xf(aim(n,(0,0,1)),q+n*3.2),'kasten')
    return p
@teil('griffe','yr_heb_schutz',R_,mit=GG)
def _(B):B.an('steer',y_schutz('plastik'),'__r')
@teil('griffe','yr_heb_carbon',R_,mit=GG)
def _(B):p=y_schutz('carbon',1.18);B.an('steer',p,'__r');B.an('steer',p.mir(),'__l')
# ================================================================ Spiegel
def y_enden(B,o,m,unten=1.):
    """gefraester Spiegel an einer Klemme auf dem Lenkerende: Klemmring, Arm mit Fenster, Kopf"""
    auge=B.ort('cam_fp')
    for q,g in(('l',-1),('r',1)):
        a,d=_g(q);e=a+d*(CP.GL-6.);M=aim(d,(0,0,1));p=P((rev([(15.9,-6.6),(20.6,-6.6),(21.4,-5.8),(21.4,5.8),(20.6,6.6),(15.9,6.6)],44).xf(M,e),'kasten',None),(rev([(0,6.),(15.9,6.),(15.9,6.4),(13,8.),(0,8.)],30).xf(M,e),'gefraest',None))
        c=e+V3([g*40,30.,-unten*62.]);n=unit(c-e);W=AL.blick(c,auge);p+=AL.spiegelkopf(V3(o,float)*V3([g,1]),m,13.,2.2,((1,0),(1.02,-1.2),(1.02,-7),(.985,-8.5),(.80,-11),(.55,-16),(.30,-20.5),(.02,-21))).xf(W,c)
        w=V3([0,1.,0]);z=c-W[:,2]*13;h=unit(z-e);x=unit(np.cross(h,w));L=float(np.linalg.norm(z-e));p.add(ext(fillet([(-7.4,19),(7.4,19),(6,L-17),(4.5,L+3),(-4.5,L+3),(-6,L-17)],2.5,30,True),-4,4,1.1,[ccw(fillet([(-3.2,30),(3.2,30),(2.4,L-22),(-2.4,L-22)],2,30,True))],k=2).xf(np.stack([x,h,np.cross(x,h)],1),e),'kasten')
        p+=bolt(5,typ='inbus').xf(aim(w),z+w*4);p+=bolt(5,typ='inbus').xf(aim(-w),e+h*26.-w*5);B.an('steer',p,'__'+q)
E_EVO=[(-44,-17),(30,-23),(48,-6),(40,18),(-20,23),(-48,10)]
@teil('spiegel','yr_spi_rund',R_,folgt='griff',farbe=['#141416',.6,.32])
def _(B):y_enden(B,circle(40.5,60),'rot')
@teil('spiegel','yr_spi_evo',R_,folgt='griff',farbe=['#1f1b9c',.6,.3])
def _(B):y_enden(B,ccw(fillet(E_EVO,[9,9,7,9,9,7],24,True)),'rot')
@teil('spiegel','jt_spi_enden',R_,bau='yr',folgt='griff',farbe=ALU_)
def _(B):y_enden(B,circle(38,56),'rot')
@teil('spiegel','yr_spi_stopfen',R_,farbe=['#1c1d20',.6,.36])
def _(B):
    """gefraeste Platte auf jedem Spiegelsitz, zwei Schrauben in den Loechern der Serie"""
    a,b=V3([128,625,980]),V3([93,660,957]);oa,na=VO.auf('kanzel',a);ob,nb=VO.auf('kanzel',b);n=unit(na+nb);e=unit(ob-oa);e=unit(e-n*(e@n));M=np.stack([e,np.cross(n,e),n],1);mi=(oa+ob)/2;L=np.linalg.norm(ob-oa)/2+13
    p=P((ext(rrect(2*L,31,15.4),-6,1.6,.4,k=1).xf(M,mi),'gummi',None));p.add(ext(rrect(2*L-1.4,29.6,14.7),1.5,6.6,1.8,k=2).xf(M,mi),'rot');p.add(ext(rrect(2*L-48,11,5.5),6.5,7.4,.5,k=1).xf(M,mi),'rot')
    for g in(-1,1):p.add(rev([(4.6,6.2),(8.2,6.2),(8.2,6.9),(4.6,6.9)],26).xf(M,mi+e*g*(L-14.5)),'gefraest');p+=bolt(6,typ='inbus',washer=False).xf(M,mi+e*g*(L-14.5)+n*5.4)
    B.an('frame',p.both())
# ================================================================ Zusatzanzeigen auf der Schraube der Gabelbruecke
def y_halter(x,o,h=16.):
    """Blechfuss auf der M6-Schraube der Bruecke, Buegel nach oben zum Geraet; o = Mitte Geraeterueckseite"""
    f=CP.br(x,CP.RV+20,3.4);p=P((rev([(0,0),(8.6,0),(9,.4),(9,2.8),(8.6,3.2),(0,3.2)],28).xf(CP.FR,f),'kasten',None));p+=bolt(6,typ='inbus').xf(CP.FR,f+CP.FU*3.2);p.add(band([f+CP.FU*1.6,f+CP.FU*1.6-CP.FF*h,(f+CP.FU*8-CP.FF*(h+4)+o)/2,o],15,2.4,(1,0,0),10),'kasten');return p
def y_geraet(x,b,h,zeilen,hoch=46.,rot=None):
    """flaches Geraet mit dunklem Glas; zeilen = [(Text, Groesse, x, y, Stoff)]"""
    n=unit(V3([0,-.62,.785]));M=np.stack([V3([1.,0,0]),np.cross(n,(1.,0,0)),n],1);c=CP.br(x,CP.RV-4,hoch);p=y_halter(math.copysign(54.,x),c-n*9.5);p.add(ext(ccw(fillet([(-b/2,-h/2),(b/2,-h/2),(b/2,h/2),(-b/2,h/2)],7,16,True)),-10,5,2.6,k=2).xf(M,c),'plastik');p.add(ext(rrect(b-9,h-9,4),4.8,5.5,.2,k=1).xf(M,c),'schwarz')
    if rot:p.add(ext(rrect(b*.46,2.2,1),5.4,6.,.2,k=1).xf(M,c+M@V3([0,-h/2+7,0])),'rot')
    for t,g,u,v,m in zeilen:p.add(text_geo(t,FB,g,.35,.3,0,True,seg=3).xf(M,c+M@V3([u,v,5.4])),m)
    return p,c,M
@teil('tacho','yr_tac_temp',R_,mit=['tacho__stock'],farbe=['#ff5a1e',0.,.4])
def _(B):
    """kleine Doppelanzeige: Wasser oben, Motor unten, Fuehlerkabel nach vorn"""
    p,c,M=y_geraet(-60,56,37,[('H2O',5,-16,6.5,'dekorw'),('84°',11,8,6.5,'dekorw'),('MOT',5,-16,-7,'dekorw'),('97°',11,8,-7,'rot')]);p.add(tube(spline([c+M@V3([-10,12,-9]),c+V3([-10,34,-26]),V3([-86,452,880]),V3([-78,462,820]),V3([-60,452,740])],18),2.6,8),'gummi');B.an('steer',p)
@teil('tacho','yr_tac_gps',R_,mit=['tacho__stock'],farbe=['#38d430',0.,.4])
def _(B):
    """Rundenzeiten: grosse Zeit, darunter Bestzeit und Runde"""
    p,c,M=y_geraet(-49,80,50,[('1:07.42',14.5,0,8,'dekorw'),('BEST 1:06.88',5.6,0,-8.4,'rot')],58.,True);p.add(rev([(0,5),(3.4,5),(3.4,7),(2.8,7.6),(0,7.6)],18).xf(M,c+M@V3([34,-19,0])),'gummi');p.add(rev([(0,5),(3.4,5),(3.4,7),(2.8,7.6),(0,7.6)],18).xf(M,c+M@V3([-34,-19,0])),'gummi');B.an('steer',p)
@teil('deko','yr_dek_usb',R_)
def _(B):
    """Ladebuchse mit Klappdeckel auf einem Blechwinkel an der Bruecke"""
    n=unit(V3([.0,-.62,.785]));c=CP.br(58,CP.RV-10,30);p=y_halter(54,c-n*17,12.);M=aim(n,(0,0,1));p.add(rev(fillet([(0,-22),(12,-22),(13,-21),(13,-3),(15,-2),(15,4),(14,5),(0,5)],[0,1,.6,1,1,1,1,0],20),36).xf(M,c),'plastik');p.add(rev([(0,4.8),(11.4,4.8),(11.4,7.6),(10.4,8.6),(0,8.8)],34).xf(M,c),'gummi');p.add(ext(rrect(7,5,1.6),4.6,8.,.8,k=1).xf(M,c+M@V3([0,14.6,0])),'gummi')
    p.add(text_geo('USB',FB,5,.3,.3,0,True,seg=3).xf(np.stack([V3([1.,0,0]),np.cross(n,(1.,0,0)),n],1),c+n*8.7),'dekorw');p.add(tube(spline([c-n*21,c-n*30+V3([4,6,-4]),V3([72,440,880]),V3([64,452,820]),V3([50,440,740])],18),2.6,8),'gummi');B.an('steer',p)
