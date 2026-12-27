#!/usr/bin/env python3
"""SIMSON S51 ENDURO – baut auf moped_s51.build(only,tausch) auf. Anders als die S51: hochgelegter Auspuff mit schwarzem Lochblech (eigener
Abgasweg, Flansch rechts oben neben dem Motor), hoher breiter Lenker mit Querstrebe, Faltenbaelge an der Gabel, Motorschutz, Lampengitter,
Unterzugstreben, Steppbank, staerkere Federbeine, Zeichen ENDURO S51 (tex/dekor_s51e.png).
  python3 blender/moped_s51e.py [Schalter wie moped_s51.py]     Schnellbild mit Serienreifen: --v=reifen:gelaende"""
import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_bau import *
import moped_auspuff as AP
import moped_s51 as S
import moped_s50 as K
FR,AF,EN,fp,ytab,sstep,PORT,PF=S.FR,S.AF,S.EN,S.fp,S.ytab,S.sstep,S.PORT,S.PF
SX=K.SX
# ================================================================ Abgas: vorn herunter, um den Motor nach rechts, dann hoch neben dem Seitendeckel nach hinten
HDR=[PORT-PF*6,PORT+PF*18,(4,189,306),(20,204,272),(58,192,249),(97,148,253),(118,96,273),(124,50,298)];FL=V3(HDR[-1])
WEGE={'stock':[FL,(121,-20,325),(118,-110,351),(123,-180,368),(139,-262,386),(153,-360,404),(166,-480,426),(171,-600,448),(171,-834,488)],
'hoch':[FL,(126,-20,334),(127,-110,394),(133,-220,448),(148,-340,488),(166,-470,522),(172,-600,543),(170,-848,586)],
'sport':[FL,(127,-30,320),(129,-130,340),(142,-260,356),(167,-400,375),(176,-540,394),(172,-810,426)],
'resonanz':[FL,(134,-30,311),(148,-130,331),(161,-240,347),(172,-380,364),(178,-500,384),(174,-640,414),(170,-880,460)],
'titan':[FL,(135,-30,311),(150,-130,330),(163,-240,346),(175,-380,363),(181,-500,384),(176,-640,418),(170,-890,472)],
'kurz':[FL,(130,-20,316),(141,-110,332),(155,-220,350),(168,-340,372)],'flammen':[FL,(130,-30,318),(141,-150,344),(155,-290,372),(167,-430,404),(172,-590,448)],
'doppel':[FL,(130,-10,334),(135,-100,392),(144,-210,428),(157,-340,450),(170,-470,469),(174,-600,487),(172,-830,516)],
'_links':[(141,-130,318),(148,-210,328),(159,-330,341),(171,-460,357),(174,-600,376),(172,-830,404)],'_bruecke':[(124,34,305),(131,-26,300),(136,-80,307),(141,-130,318)]}
def halter(art,b,x,r):
    """Aufhaengung am Rahmen: hinten am Federbeinbolzen, kurze Rohre am Rastenausleger, zweites Rohr am oberen"""
    p=P();m='schwarz';q=b.p(x)
    if art=='_spule':
        c=V3([97,-398,476]);d=unit((.25,.30,.92));p.add(lathe([(0,-32),(14,-32),(15.5,-30),(15.5,24),(12,28),(7,29),(7,40),(4.6,42)],28,1).xf(aim(d),c),'schwarz');p.add(lathe([(15.2,-8),(16.8,-8),(16.8,4),(15.2,4)],28,.5).xf(aim(d),c),'stahl');p.add(tube([(70,-402,520),(80,-402,500),c+d*2],5,12,fil=8),'stahl');return p,c+d*40,d
    if art=='_links':                                                            # Lasche vom unteren zum oberen Topf
        w=ABGAS.w['doppel'];c=w.c[np.argmin(np.abs(w.c[:,1]-q[1]))];z0=q[2]+r-2;z1=c[2]-31;xm=(q[0]+c[0])/2;p.add(ext(fillet([(-15,z0),(15,z0),(10,(z0+z1)/2),(15,z1),(-15,z1),(-10,(z0+z1)/2)],[3,3,30,3,3,30],12,True),-2,2,.8,[circle(5,16,(0,(z0+z1)/2))]).xf(SX,(xm,q[1],0)),'schwarz')
        for z in(z0+9,z1-9):p+=bolt(8,13,5).xf(aim((1,0,0)),(xm+2,q[1],z))
        return p
    if art in('kurz','flammen'):
        z=q[2]+r+9;p.add(tube([(68,-404,515),(100,-404,506),(q[0],q[1]-24,z+42),(q[0],q[1],z+8),(q[0],q[1],z-1)],7,14,fil=[0,20,24,16,0]),m)
    else:
        xk=q[0];z=q[2]+r+9
        if z>560:p.add(tube([(68,-640,640),(118,-640,634),(xk,q[1]*.5-320,z+28),(xk,q[1],z+12),(xk,q[1],z-1)],7,14,fil=[0,16,20,8,0]),m)
        else:p.add(tube([(108,-475,640),(xk-6,-492,640),(xk,-534,616),(xk,q[1],z+26),(xk,q[1],z-1)],7,14,fil=[0,14,22,22,0]),m)
    xk=q[0];p.add(ext(rrect(24,30,4),-1.8,1.8,.7).xf(aim((1,0,0)),(xk,q[1],q[2]+r+9)),'chrom')
    for s in(1,-1):p+=bolt(8,13,5,typ='hex' if s>0 else 'mutter').xf(aim((s,0,0)),(xk+s*2,q[1],q[2]+r+13))
    return p
class Abgas(AP.Abgas):
    def auspuff(s,art='stock'):return s.enduro(s.w['stock']) if art=='stock' else super().auspuff(art)
    def enduro(s,b):
        """langer Topf mit Chromende, darueber schwarzes Lochblech mit drei versetzten Lochreihen"""
        L=b.l;p=P();r=lambda x:np.interp(x,[0,24,28,90,190,250,300,340,L-222,L-218,L-204,L-200,L-34,L-16,L-5,L],[AP.RM,AP.RM,19,19.4,20.6,24.5,30.5,33.2,34.2,36.2,36.2,34.4,34.4,32.6,28,19]);k=[0,24,28,90,140,190,220,250,275,300,320,340,420,540,L-222,L-218,L-204,L-200,L-34,L-16,L-5,L]
        p.add(AP.rohr(b,[(x,float(r(x))) for x in k],38,14,None),'chrom',lambda V:np.clip(.40-b.weg(V)/230,0,1));p.add(rev([(AP.RB-1,0),(AP.RM,0)],34).xf(b.M(0),b.p(0)),'schwarz');p+=AP.schelle(b,12,AP.RM,13,'chrom',90)
        p.add(rev([(13.4,-1.2),(19.2,.3)],36).flip().xf(b.M(L),b.p(L)),'chrom');p+=AP.muendung(b,L+14,14.5,1.8,58,'chrom',1.4);p.add(AP.naht(b,90,19.4,.8),'chrom')
        a,z=98,L-232;v=47;br=lambda c:np.interp(c,[a,a+110,a+250],[27,29,v]);n=int((z-a-34)/22.5);st=(z-a-34)/n;R=lambda x:r(x)+8.0;o=fillet([(a,-27),(a+110,-29),(a+250,-v),(z,-v),(z,v),(a+250,v),(a+110,29),(a,27)],[13,90,90,16,16,90,90,13],14,True);lo=[]
        for j,w in enumerate((-28,0,28)):
            for i in range(n+(j==1)):
                c=a+17+(i+(.5 if j!=1 else 0))*st;q=br(c)/v;e=.35+.65*q                                    # Lochbild wird nach vorn mit dem Blech schmaler
                lo.append(V3([(c+6.6*e*math.cos(t)*(.92+.08*math.cos(2*t)),w*q+8.4*e*math.sin(t)) for t in np.linspace(0,2*math.pi,12,endpoint=False)]))
        p.add(AP.blech(b,o,lo,R,1.5,8,11),'schwarz')
        for x in(a+7,(a+z)/2+st*.25,z-8):                                                         # Abstandsbolzen mit Linsenkopf
            for w in(-44,60):
                if x<a+60 and w<0:continue
                q,nn=b.lage(x,w if x>a+60 else 11,float(r(x))-1);p.add(tube([q,q+nn*9],4.2,12),'stahl');p+=bolt(5,10,3,washer=True,typ='slot').xf(aim(nn),q+nn*10.2)
        x=L-211;p+=s._halter('stock',b,x,36.2,13,'chrom');q,nn=b.lage(118,200,24)                       # vorderer Halter zum Motorlager
        p+=AP.schelle(b,66,19.4,11,'schwarz',210,False);g=b.p(66);p.add(tube([(60,-52,382),(84,-40,372),(g[0]-6,g[1],g[2]+34),(g[0],g[1],g[2]+19)],5.5,12,fil=[0,12,14,0]),'schwarz');return p
ABGAS=Abgas(HDR,AP.raus(WEGE,{'': 0, 'stock': 4, 'leer': 4, 'gp': 17, 'gp130': 17, 'reso2': 4}),halter,PORT)
# ================================================================ Rahmen: Unterzugstreben und Motorschutz
def unterzug():
    p=P();m='schwarz'
    for s in(1,-1):
        p.add(tube([(s*24,226,700),(s*62,190,657),(s*84,70,528),(s*76,-16,442),(s*57,-70,390)],8.5,16,fil=[0,40,120,60,0]),m)            # aussen an Zuendspule und Hupe vorbei;p.add(ext(fillet([(204,744),(250,744),(246,694),(212,690)],8,20,True),-1.8,1.8,.8).xf(SX,(s*28,0,0)),m);p+=bolt(8,13,5).xf(aim((s,0,0)),(s*33,226,700))
        p.add(ext(fillet([(-88,404),(-52,406),(-50,378),(-84,372)],8,20,True),-1.8,1.8,.8).xf(SX,(s*60,0,0)),m);p+=bolt(8,13,5).xf(aim((s,0,0)),(s*62,-70,390))
    return p
def motorschutz():
    """gekantetes Alublech unter dem Motor: vorn hochgezogen, laengs gesickt, Loecher zum Abfluss, vier Schrauben"""
    p=P();c=fillet([(-116,200),(74,200),(126,228),(143,292)],[0,46,40,0],8);n=len(c);c=np.concatenate([[c[0]+(c[1]-c[0])*t] for t in np.linspace(0,.96,10)]+[c[1:]]) if n<30 else c
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);n=len(c);T=np.gradient(c,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);N=np.stack([T[:,1],-T[:,0]],1)                             # N = nach aussen (unten/vorn)
    m=25;t=np.linspace(-1,1,m);O=np.empty((n,m,3));I=O.copy()
    for i in range(n):
        u=L[i]/L[-1];w=78-10*sstep(.55,1,u)-14*(1-sstep(0,.16,u));x=t*w;k=np.abs(t);kant=-15*sstep(.80,1,k)**1.4;ri=0
        for q in(-.46,0,.46):ri=ri+4.2*np.exp(-((t-q)/.085)**2)*sstep(.10,.2,u)*(1-sstep(.86,.95,u))
        h=kant+ri;O[i]=np.stack([x,c[i,0]+N[i,0]*h,c[i,1]+N[i,1]*h],1);I[i]=np.stack([x*.985,c[i,0]+N[i,0]*(h-2.6),c[i,1]+N[i,1]*(h-2.6)],1)
    def richt(Q,sg):
        g=grid(Q);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);s=np.sum(f[:,2])+(-np.sum(f[:,1]));return g if (s<0)==(sg>0) else g.flip()
    p.add(richt(O,1),'alu');p.add(richt(I,-1),'alu');M=(O+I)/2;ed=np.concatenate([M[:,0],M[-1,1:-1],M[::-1,-1],M[0,::-1][1:-1]]);p.add(tube(np.concatenate([ed,ed[:1]]),1.9,7,caps=None),'alu')
    for u in(.30,.44,.58,.84):                                                                    # Abflussloecher als dunkle, gefasste Senken
        i=int(np.argmin(np.abs(L/L[-1]-u)));nn=unit((0,*N[i]))
        for tx in(-.23,.23):q=V3([tx*2*39,*c[i]])+nn*.1;p.add(lathe([(7.6,0),(9.8,0),(9.4,1.2),(8.2,1.2)],24,.4).xf(aim(nn),q),'alu');p.add(lathe([(0,0),(7.8,0),(7.8,.45),(0,.45)],24,0).xf(aim(nn),q),'plastik')
    for s in(1,-1):
        p+=bolt(8,16,4,typ='inbus').xf(aim((0,0,-1)),(s*52,-88,200));q=V3([s*48,*c[-3]]);nn=unit((0,*N[-3]));p+=bolt(8,16,4,typ='inbus').xf(aim(nn),q)
        p.add(tube([(s*50,-88,202),(s*50,-92,214),(s*56,-120,226)],6,12,fil=8),'schwarz');p.add(tube([(s*48,138,284),(s*44,118,300),(s*30,96,318)],6,12,fil=14),'schwarz')
    return p
# ================================================================ Gabel: Faltenbaelge (Maske B: der Shader staucht sie mit der Einfederung)
def gabel_o():
    p=fork_uppers('stock');z0,z1=262.,503.;n=15;st=(z1-z0-34)/n;pr=[(23,z0-2),(29,z0-2),(29.6,z0+2),(29.6,z0+14),(28,z0+16)]
    for i in range(n):z=z0+17+i*st;R=30.2-3.4*i/n;pr+=[(R-7.4,z+st*.10),(R,z+st*.50),(R,z+st*.70)]
    pr+=[(20.5,z1-15),(23.4,z1-13),(23.4,z1-2),(21,z1),(16.4,z1)];g=lathe(pr,20,1.6,60);mk=lambda V:np.clip((z1-14-(V-AF)@FR[:,2])/(z1-z0-34),0,1);b=P()
    for s in(1,-1):
        b.add(g.xf(FR,AF+FR@V3([s*HX,0,0])),'gummi_flex',mk)
        for z,r in((z0+8,29.9),(z1-7.5,23.6)):b.add(lathe([(r-.4,-3),(r+1.0,-3),(r+1.0,3),(r-.4,3)],30,.4).xf(FR,AF+FR@V3([s*HX,0,z])),'gummi_flex',mk)
    return p.xf(FR,AF)+b
# ================================================================ Lampe mit Steinschlaggitter
def lampe():
    p=headlight('stock');m='schwarz';R=79.5;f=lambda x,y:12+20*(1-(x*x+y*y)/(R*R));k=circle(R,48);k=np.concatenate([np.c_[k,np.full(48,3.)],[[R,0,3.]]]);p.add(tube(k,3.0,9,caps=None),m)
    for w in(0,90):
        for a in(-34,0,34):
            e=math.sqrt(R*R-a*a);t=np.linspace(-e,e,15);q=[(a,u,3+(f(a,u)-3)*(1-abs(u/e)**5)) for u in t];p.add(tube(V3(q)@rotm((0,0,1),w).T,2.1,8),m)
    for a in(0,120,240):
        c,s=math.cos(rad(a+90)),math.sin(rad(a+90));p.add(ext(rrect(16,20,3),-1.2,1.2,.5).xf(aim((c,s,0),(0,0,1)),((R+2)*c,(R+2)*s,-5)),m);p+=bolt(5,8.5,4,washer=False).xf(aim((c,s,0)),((R+3)*c,(R+3)*s,-9))
    return p.xf(aim(S.HLN),S.HLC)
# ================================================================ Sitzbank: Quersteppung nur auf der Oberseite, glatte Flanken, Gurt; "lang" = Rautensteppung
@S.cached
def bank(art='stock'):
    glatt=lambda x,y,z:S.seat_sdf(x,y,z,True)
    if art=='stock':
        def f(x,y,z):q=np.abs(((y+222+.0016*x*x)/27.)%1-.5)*2;w=(1-sstep(100,116,np.abs(x)))*sstep(728,760,z)*(1-sstep(-262,-236,y))*sstep(-786,-764,y)*sstep(15,20,np.abs(y+511));kante=np.exp(-((np.abs(x)-S.seat_w(y)+17)/2.6)**2)*sstep(735,755,z)*(y<-226)*(y>-780);return S.seat_sdf(x,y,z)-1.6*w+w*5.0*q**6+2.0*kante
    else:
        def f(x,y,z):
            u=((x+y*.62)/34.);v=((x-y*.62)/34.);q=np.maximum(np.abs((u%1)-.5),np.abs((v%1)-.5))*2;w=(1-sstep(92,104,np.abs(x)))*sstep(728,760,z)*(1-sstep(-262,-236,y))*sstep(-786,-764,y);return glatt(x,y,z)+S.falten(x,y,z)*.5-2.2*w+w*5.4*q**7
    p=P((S.bankuv(sdf_geo(f,(-130,-806,670),(130,-180,808),2.6,tris=11000 if art=='stock' else 17000)),'sitz',None));fn=S.seat_sdf if art=='stock' else glatt
    p+=S.naht(S.seat_line(fn,(-711,-790),684,110,zc=728,off=.1));p+=S.naht(S.seat_line(fn,(-206,-189),704,80,zc=736,off=.1))
    if art=='stock':p.add(S.band(S.seat_line(fn,-511,682,84,zc=720,off=.1),24,3.0),'plastik')
    p+=S.heckschrift(fn,S.SCHRIFT.wort());p+=S.bankboden();return p
# ================================================================ Federbeine: dickere, progressive Feder, Gummibalg auf der Stange
def beine():
    L=S.SHL;q=shock('stock',L,S.SHO[0]);xs=S.SHO[0];o=P();u=P();f=P()
    o.add(lathe([(12,-29),(20,-26),(27,-22),(27.4,-17),(25,-13.5),(0,-12)],36,1),'alu');o.add(rev([(6,-L*.75),(6,-26)],16),'chrom');zf=(-22,-L*.66)
    u.add(lathe([(0,-L+10),(17,-L+10),(20,-L+14),(20,-L*.68-6),(28,-L*.68-3),(28.6,-L*.66-1.5),(20,-L*.66-1),(16,-L*.66),(16,-L*.44),(6.5,-L*.44+3)],36,1),'schwarz');pr=[(6.6,-L*.44+2)]
    for i in range(7):z=-L*.44+4+i*7;pr+=[(9,z),(13.6,z+2.2),(13.6,z+3.6),(9,z+6)]
    u.add(lathe(pr+[(6.6,-L*.44+54)],18,1.2,45),'gummi');c=[];n=176;N=11.
    for i in range(n+1):t=i/n;a=2*math.pi*N*t;c.append((23.6*math.cos(a),23.6*math.sin(a),zf[0]+(zf[1]-zf[0])*(.62*t+.38*t**2.1)))
    f.add(tube(V3(c),4.3,8),'feder');zwei=lambda g:g.xf(t=(xs,0,0))+g.mir().xf(t=(-xs,0,0));eye=lambda z:P((lathe([(7,-13),(13.5,-13),(13.5,13),(7,13)],28,1.2).xf(AX,(0,0,z)),'schwarz',None),(rev([(5.5,-14.5),(10.5,-14.5),(10.5,14.5),(5.5,14.5)],20).xf(AX,(0,0,z)),'gummi',None),*onx(bolt(10,17,7,typ='mutter'),(14.6,0,z)).it)
    o+=eye(0);u+=eye(-L);r=dict(o=zwei(o),u=zwei(u),f=zwei(f));return {k:K.federbein(r,k) for k in r}
# ================================================================ Lenker
S.FORMEN['s51e']=([(0,0,0),(-60,0,0),(-126,4,112),(-172,-4,136),(-234,-20,140),(-380,-70,134)],[0,34,42,58,60,0],84)
def lenker():return {'stock':S.bar_controls('s51e'),'enduro':S.bar_controls('enduro'),'stummel':S.bar_controls('stummel')}
def raste_r():
    """rechte Beifahrerraste: klappt nach hinten statt nach vorn, damit sie innen am hochgelegten Auspuff vorbeigeht"""
    h=V3(S.RASTE_H);M=aim(unit((-.06,-.26,.96)))@aim(unit((.10,.30,.95))).T;return S.passpeg(1,120).xf(M,h-M@h)
def build(only=None,tausch=None):
    bb=beine() if only is None or any('daempfer'.startswith(k[:8]) for k in only) else {}
    t={'frame.rahmen':lambda:S.frame_tubes()+unterzug()+motorschutz(),'abgas':ABGAS,'gabel__stock__o':gabel_o,
       'scheinwerfer__stock':lampe,'sitzbank__stock':bank,'sitzbank__lang':lambda:bank('lang'),'unterlicht__led':lambda:ledstrip([(-86,96,214),(-86,-40,200),(-86,-190,184)]).both(),'fussrasten__stock__r':lambda:footpeg(152).xf(aim((1,0,.035)),(88,-127,252)),'fussraster_r':raste_r,'ik_pass_foot_r':(200,-424,312),'ik_foot_l':(-150,-127,271),'ik_foot_r':(178,-127,271),'anb_bug':(0,82,180)}
    if bb:t.update({'daempfer__stock':bb['o'],'daempfer__stock__u':bb['u'],'daempfer__stock__f':bb['f']})
    if only is None or any(k.startswith(('steer','lenker','griffe','spiegel')) or 'lenker'.startswith(k) for k in only):t['lenker']=lenker()
    t.update(tausch or {});return S.build(only,t)
if __name__=='__main__':hauptprogramm('s51e',build)
