#!/usr/bin/env python3
"""Zubehoer Simson, E Ride, Beta: gebaut an den fertigen Mopeds; dieselbe Bauart passt an mehrere"""
from teile_zub_jn import *
from teile_zub_jr import JF
S5E=['s51','s50','s51e'];VOGEL=['schwalbe','star','habicht'];MITTE=lambda B:(B.ort('griffe__stock__l')+B.ort('griffe__stock__r'))/2
# ---------------------------------------------------------------- Griffe, Spiegel
@teil('griffe','gri_gel',S5E+['beta'],gleich=False)
def _(B):griffe(B,'gel')
@teil('griffe','gri_waffel',S5E+['beta','eride'])
def _(B):griffe(B,'waffel')
@teil('griffe','gri_elox',S5E,farbe=ROT)
def _(B):griffe(B,'renn')
@teil('spiegel','spi_steck',S5E+VOGEL,farbe=['#121214',.5,.3])
def _(B):spiegel_enden(B,36.,'rot',-1.)
@teil('spiegel','spi_klemm',S5E+VOGEL,farbe=['#121214',.5,.3])
def _(B):
    """zwei gefraeste Spiegel an Schellen: schmaler sechseckiger Kopf, runder Arm"""
    spiegel_paar(B,fillet([(-58,-8),(-44,24),(34,30),(62,16),(60,-14),(-34,-27)],[8,9,9,7,9,9],20,True),[(0,0,0),(6,6,40),(26,8,96)],(74,-4,132),'rot','schwarz',5.,tief=16.)
def handschutz(B,schale,zu=True,hoch=92.):
    """Handschuetzer: gewoelbte Schale mit runder Kontur vor der Hand, Wulst am Rand; geschlossen mit Alubuegel bis zum Lenkerende"""
    from scipy.interpolate import CubicSpline
    for s,g in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);f=unit(V3([0,1.,0])-d*d[1]);u=np.cross(d,f)*g;u=u if u[2]>0 else -u;e=a+d*(L+9);i=a-d*46;q=[i+f*10,i+f*48,a+f*76+d*6,a+f*84+d*(L*.55),e+f*56-d*2]
        K=CubicSpline([0,.24,.5,.78,1.],V3(q),axis=0);n1,n2=33,13;Q=np.zeros((n1,n2,3));T=np.linspace(.16,1,n1)
        for k,t in enumerate(T):
            w=(t-.16)/.84;hh=hoch*(.50+.50*math.sin(min(w*1.5,1)*math.pi/2))*min(1.,math.sqrt(max(1-((w-.80)/.205)**2,.0)) if w>.80 else 1.)*min(1.,math.sqrt(max(1-((.10-w)/.105)**2,0)) if w<.10 else 1.);hh=max(hh,9.);c=K(t);ta=unit(K(t,1));n=np.cross(ta,u);n=unit(n if n@f>-.2 and (n@f>0 or n@d>0) else -n)
            for m,v in enumerate(np.linspace(-1,1,n2)):Q[k,m]=c+u*(hh*(.54*v+.06))+n*(7-13*v*v)
        p=P()
        for off in(0,1):
            G=grid(Q+(f*-2.4 if off else 0));no=np.cross(G.V[G.T[:,1]]-G.V[G.T[:,0]],G.V[G.T[:,2]]-G.V[G.T[:,0]]);p.add(G if ((no@f).sum()>0)==(off==0) else G.flip(),schale)
        rd=np.concatenate([Q[0],Q[1:,-1],Q[-1,::-1][1:],Q[::-1,0][1:-1]])-f*1.2;p.add(tube(np.r_[rd,rd[:1]],2.2,8),schale)
        p.add(band([K(t)-f*6 for t in np.linspace(0,1 if zu else .62,14)]+([e+f*4] if zu else []),14,5.,u,26),'alu' if zu else 'schwarz')
        if zu:p.add(rev([(0,0),(12,0),(13,1),(13,9),(12,10),(0,10)],26).xf(aim(d),e-d*5),'schwarz');p+=bolt(6,typ='inbus').xf(aim(d),e+d*5)
        p.add(tube([i+f*44,i+f*2],6,14),'schwarz');p.add(rev([(11.5,-7),(17,-7),(17.6,-6),(17.6,6),(17,7),(11.5,7)],30).xf(aim(d),i),'schwarz')
        for t in(.34,.60):p+=bolt(6,typ='inbus').xf(aim(f),K(t)+f*6.4)
        B.an('steer',p,'__'+s)
@teil('griffe','bt_gri_schutz','beta',farbe=['#eeeeea',0.,.4],mit=['griffe__stock'])
def _(B):handschutz(B,'rot')
@teil('griffe','er_gri_schutz',['eride','beta'],mit=['griffe__stock'])
def _(B):handschutz(B,'carbon',False)
# ---------------------------------------------------------------- Handyhalter am Lenker
HANDY=dict(s51=(-66,298,1014),s51e=(-70,300,1060),s50=(-92,286,1006),schwalbe=(-78,196,1040),star=(-78,220,1040),habicht=(-78,220,1040),sr50=(84,214,1004),eride=(104,282,1104),beta=(112,318,1164),jet=(-138,196,1096),ninja=(0,452,962))
@teil('deko','hlt_handy_cnc',list(HANDY),farbe=['#c5c8cc',.9,.26])
def _(B):
    """gefraester Handyhalter: Platte mit vier Krallen, Kugelgelenk, Schelle; Handy steckt drin und zeigt eine Karte"""
    o=V3(HANDY[B.bike],float);auge=B.ort('cam_fp') if 'cam_fp' in B.M else o+V3([0,-420,420]);n=unit(auge*V3([.35,1,1])+o*V3([.65,0,0])-o);r=unit(np.cross((0,1.,0),n));r=r if r[0]>0 else -r;u=np.cross(n,r);M=np.stack([r,u,n],1);p=P()
    k=fillet([(-34,-52),(-20,-58),(20,-58),(34,-52),(24,-20),(24,20),(34,52),(20,58),(-20,58),(-34,52),(-24,20),(-24,-20)],[5,5,5,5,12,12,5,5,5,5,12,12],20,True);p.add(ext(ccw(k),-9,-4,1.4,[rr(18,30,6,(0,0)),circle(5,16,(0,36)),circle(5,16,(0,-36))],k=2).xf(M,o),'rot')
    p.add(ext(rrect(73,150,10),-4,4.6,2.2,k=3).xf(M,o),'schwarz');p.add(ext(rrect(69,146,8),4.5,5.1,.2,k=1).xf(M,o),'lack3' if False else 'schwarz')
    for q,b,m in(([(-32,-40),(-6,-26),(6,4),(33,18)],2.4,'dekorw'),([(-20,-66),(-8,-26),(-24,20),(-14,62)],1.8,'dekorw'),([(6,4),(20,-30),(33,-44)],1.6,'dekorw'),([(-24,20),(8,34),(33,36)],1.6,'dekorw'),([(-12,-60),(-7,-26),(5,5),(8,33),(26,60)],4.6,'blinker')):  # Karte mit Route
        for a,c in zip(q[:-1],q[1:]):
            a,c=V3(a,float),V3(c,float);w=unit(c-a);k_=V3([-w[1],w[0]])*b/2;h_=5.45 if m=='blinker' else 5.3;p.add(ext(ccw([a-k_-w*b*.4,c-k_+w*b*.4,c+k_+w*b*.4,a+k_-w*b*.4]),5.,h_,.05,k=1).xf(M,o),m)
    p.add(rev([(0,5.),(4.6,5.),(4.6,5.8),(0,5.9)],20).xf(M,o+M@V3([-7,-26,0])),'licht_hinten')
    for x in(-1,1):
        for y in(-44,44):p.add(ext(rrect(8,22,3),-8,8.4,1.4,k=1).xf(M,o+M@V3([x*41,y,0])),'rot');p.add(ext(rrect(6,20,2.4),6,9.4,1.2,k=1).xf(M,o+M@V3([x*37.4,y,0])),'gummi')
    z=B.ort('griffe__stock__l')*V3([0,.0,0])+V3([o[0],o[1]+(8 if B.bike!='ninja' else -6),o[2]-44]);p.add(rev([(0,-9),(9,-9),(12,-6),(12,3),(8,8),(0,9)],24).xf(M,o-n*17),'schwarz');p.add(tube([o-n*24,z+V3([0,0,14]),z],6,14,fil=8),'schwarz');p.add(tube([z-V3([10,0,0]),z+V3([10,0,0])],16.,28),'rot');p+=bolt(5,typ='inbus').xf(aim(n),o-n*4+u*0) if False else P()
    B.an('steer' if B.bike!='jet' else 'steer',p)
# ---------------------------------------------------------------- Gepaeck Simson
def rohrschleife(b,y0,y1,z0,z1,r=6.5,ecke=46.):
    """offene Schleife: von (±b,y0,z0) nach hinten (y1,z1)"""
    return tube([(-b,y0,z0),(-b,y1,z1),(b,y1,z1),(b,y0,z0)],r,16,fil=ecke)
@teil('gepaeck','gep_lang',S5E)
def _(B):
    """langer Chromtraeger: doppelter Rahmen, vier Querstege, Streben zu den Federbeinen, Spannbuegel"""
    p=P((rohrschleife(92,-742,-1094,792,800),'chrom',None),(rohrschleife(56,-748,-1088,793,800,5.,30.),'chrom',None))
    for y in(-770,-850,-930,-1010):p.add(tube([(-92,y,793+(-742-y)*.023),(92,y,793+(-742-y)*.023)],4.4,12),'chrom')
    for g in(1,-1):
        p.add(tube([(g*92,-746,792),(g*92,-722,770),(g*94,-560,690),(g*112,-484,648)],6.5,16,fil=26),'chrom');p.add(tube([(g*92,-1004,798),(g*90,-900,700),(g*74,-862,664)],5.5,14,fil=20),'chrom')
        for c in((g*112,-484,648),(g*74,-862,664)):p.add(tube([V3(c)-V3([g*5,0,0]),V3(c)+V3([g*5,0,0])],11,20),'chrom');p+=bolt(8).xf(aim((g,0,0)),V3(c)+V3([g*5,0,0]))
    p.add(rohrschleife(66,-764,-980,806,812,2.6,18.),'chrom');p.add(spring((-66,-766,804),(66,-766,804),5.5,1.3,16,10,6),'stahl');B.an('frame',p)
def seitentraeger(B,p):
    for g in(1,-1):
        x=g*(196 if g>0 else 168);o=fillet([(-812,392),(-812,612),(-516,612),(-516,392)],38,14,True);q=np.c_[np.full(len(o),x),o];p.add(tube(np.r_[q,q[:1]],6.,14),'chrom')
        for y in(-740,-588):p.add(tube([(x,y,392),(x,y,612)],4.4,10),'chrom')
        for a in([(x,-516,560),(g*126,-486,640)],[(x,-812,590),(g*100,-812,652),(g*74,-850,664)],[(x,-664,612),(x,-664,650),(g*70,-664,652)]):p.add(tube(a,5.5,12,fil=16),'chrom');p+=bolt(8).xf(aim((g,0,0)),V3(a[-1])+V3([g*6,0,0]))
    p.add(tube([(-78,-664,652),(78,-664,652)],5.5,12),'chrom');return p
@teil('gepaeck','gep_seite',S5E,mit=['gepaeck__stock'])
def _(B):B.an('frame',seitentraeger(B,P()))
@teil('gepaeck','gep_seitenkoffer',S5E,mit=['gepaeck__stock'])
def _(B):
    """zwei Hartkoffer, je 13 Liter: gewoelbte Schalen, Dichtnaht, Schloesser, Rueckstrahler"""
    p=seitentraeger(B,P())
    for g in(1,-1):
        x=g*(204 if g>0 else 176);R=np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float) if g>0 else np.stack([(0,-1,0),(0,0,1),(-1,0,0)],1).astype(float);o=V3([x,-664,500]);U=fillet([(-176,-138),(150,-138),(176,-96),(176,120),(160,136),(-176,136)] if g>0 else [(-150,-138),(176,-138),(176,136),(-160,136),(-176,120),(-176,-96)],[34,30,34,26,26,34] if g>0 else [30,34,34,26,26,34],14,True)
        p.add(ext(ccw(U),0,74,10,k=4).xf(R,o),'plastik');p.add(ext(ccw(U)*.992,72,150,26,k=6).xf(R,o),'plastik');q=ccw(U)*1.006;q=np.c_[q,np.full(len(q),74.)]@R.T+o;p.add(tube(np.r_[q,q[:1]],3.4,8),'schwarz')
        for a in(-96,96):p.add(ext(rrect(34,46,7),146,156,3,k=2).xf(R,o+R@V3([a,58,0])),'schwarz');p.add(ext(rrect(22,14,3),155,158,1,k=1).xf(R,o+R@V3([a,66,0])),'chrom')
        p.add(ext(rrect(64,26,6),149,153,1.4,k=2).xf(R,o+R@V3([(-118 if g>0 else 118),-84,0])),'licht_hinten')
    B.an('frame',p)
@teil('buegel','sch_pads',S5E,farbe=['#1c1c1e',0.,.55])
def _(B):achspads(B,[('rear','swingarm')])
def achspads(B,wo):
    for w,e in wo:
        o=B.ort('wheel_r' if w=='rear' else 'wheel_f');D=dreiecke(B,[n for n in('swingarm','wheel_r','bremsen__stock__h') if n in B.M] if w=='rear' else [n for n in('gabel__stock__u','wheel_f') if n in B.M]);p=P()
        for g in(1,-1):
            t=strahl(D,o+V3([g*400,0,0]),(-g,0,0));x=abs(t[0]) if t is not None else 110;p.add(rev([(0,0),(14,0),(20,2),(21,5),(21,30),(18,36),(12,38),(12,32),(0,32)],36).xf(aim((g,0,0)),o+V3([g*(x-2),0,0])),'rot');p.add(rev([(20.8,8),(21.8,8.4),(21.8,13),(20.8,13.4)],36).xf(aim((g,0,0)),o+V3([g*(x-2),0,0])),'gefraest');p+=bolt(8,typ='inbus').xf(aim((g,0,0)),o+V3([g*(x+30),0,0]))
        B.an(e,p,'__'+w[0])
@teil('buegel','bt_bue_pads','beta',farbe=['#1c1c1e',0.,.55])
def _(B):achspads(B,[('rear','swingarm'),('front','fork_lower')])
# ---------------------------------------------------------------- Sitzbaenke
def bank_flach(B,k=.55,mats=('sitz',)):
    V=alle_punkte(B.M['sitzbank__stock'],mats);y=np.arange(V[:,1].min()-10,V[:,1].max()+20,20.);u=V3([np.percentile(V[abs(V[:,1]-q)<30][:,2],12) if (abs(V[:,1]-q)<30).any() else np.nan for q in y]);m=np.isfinite(u);u=np.interp(y,y[m],u[m])
    def f(W):
        X=W.copy();b=np.interp(W[:,1],y,u);h=W[:,2]-b;X[:,2]=np.where(h>0,b+h*k,W[:,2]);return X
    return f
def netz_naht(p,D,linien,m='rot',r=1.15):
    """Naht aus kurzen Rohrstuecken auf der Oberseite. linien = [(x0,y0,x1,y1)]"""
    for x0,y0,x1,y1 in linien:
        q=[]
        for t in(0.,.5,1.):
            z=strahl(D,(x0+(x1-x0)*t,y0+(y1-y0)*t,1300),(0,0,-1))
            if z is not None:q.append(z+V3([0,0,.2]))
        if len(q)==3 and abs(q[0][2]-q[2][2])<26:p.add(tube(q,r,5),m)
def bank_muster(B,art):
    p=kopie(B,'sitzbank__stock',{'dekorw':None,'hitzeband':None},xf=bank_flach(B,.52));D=np.concatenate([g.V[g.T] for g,m,_ in p.it if m=='sitz']);V=D.reshape(-1,3);y0,y1=V[:,1].min()+26,V[:,1].max()-20;L=[]
    if art=='waben':
        s=24.;h=s*math.sqrt(3)
        for i in range(-3,4):
            for j in range(int((y1-y0)/h)+2):
                cx,cy=i*s*1.5,y0+j*h+(h/2 if i%2 else 0)
                for a in range(3):
                    w0,w1=rad(60*a),rad(60*a+60);A_=(cx+s*math.cos(w0),cy+s*math.sin(w0));E_=(cx+s*math.cos(w1),cy+s*math.sin(w1))
                    if max(abs(A_[0]),abs(E_[0]))<100 and min(A_[1],E_[1])>y0 and max(A_[1],E_[1])<y1:L.append((*A_,*E_))
    else:
        s=44.
        for i in range(-4,5):
            for j in range(int((y1-y0)/s)+1):
                for g in(1,-1):
                    a=(i*s*.62,y0+j*s,i*s*.62+g*s*.31,y0+j*s+s/2);b=(a[2],a[3],a[0],y0+(j+1)*s)
                    for q in(a,b):
                        if max(abs(q[0]),abs(q[2]))<98 and max(q[1],q[3])<y1:L.append(q)
    netz_naht(p,D,L);B.an('frame',p)
@teil('sitzbank','sit_waben',S5E,farbe=['#c4141a',0.,.6])
def _(B):bank_muster(B,'waben')
@teil('sitzbank','sit_karo',S5E,farbe=['#b9bcc0',0.,.6])
def _(B):bank_muster(B,'karo')
def bank_rippen(B,mitte=60.,mats=('sitz',)):
    """Bezug mit farbiger Mittelbahn und aufgesetzten Querrippen"""
    V=alle_punkte(B.M['sitzbank__stock'],mats);yy=np.arange(V[:,1].min(),V[:,1].max(),14.);oz=V3([V[(abs(V[:,1]-y)<16)&(abs(V[:,0])<mitte+8)][:,2].max(initial=-1) for y in yy]);yy,oz=yy[oz>0],oz[oz>0];ob=lambda y:np.interp(y,yy,oz);y0,y1=V[:,1].min()+34,V[:,1].max()-30
    p=kopie(B,'sitzbank__stock',teilen=lambda C,m:np.where((abs(C[:,0])<mitte)&(C[:,2]>ob(C[:,1])-13),'rot','gummi') if m in mats else np.full(len(C),m,object));D=np.concatenate([g.V[g.T] for g,m,_ in p.it if m in('rot','gummi')])
    for k in range(int((y1-y0)/26)+1):
        y=y0+k*26;q=[]
        for x in np.linspace(-mitte+4,mitte-4,9):
            z=strahl(D,(x,y,1300),(0,0,-1))
            if z is not None:q.append(z+V3([0,0,.8]))
        if len(q)==9 and max(abs(np.diff([a[2] for a in q])))<9:p.add(tube(q,3.4,8),'rot')
    B.an('frame',p)
@teil('sitzbank','sit_enduro',S5E,farbe=['#26262a',0.,.8])
def _(B):bank_rippen(B)
@teil('sitzbank','er_sit_rippen',['eride','beta'],farbe=['#1f63d6',0.,.7])
def _(B):bank_rippen(B,40. if B.bike=='eride' else 52.)
@teil('sitzbank','bt_sit_bezug','beta',farbe=['#c4141a',0.,.7])
def _(B):bank_rippen(B,52.)
@teil('sitzbank','bt_sit_flach','beta')
def _(B):B.an('frame',kopie(B,'sitzbank__stock',{'sitz':'gummi'},xf=bank_flach(B,.55)))
@teil('sitzbank','er_sit_dick','eride')
def _(B):B.an('frame',kopie(B,'sitzbank__stock',xf=bank_flach(B,1.75)))
# ---------------------------------------------------------------- Licht
def lampe_mitte(B):
    V=alle_punkte(B.M['scheinwerfer__stock'],('glas','licht_vorn'));return V3([0,V[:,1].max(),(V[:,2].min()+V[:,2].max())/2]),float(V[:,0].max())
@teil('scheinwerfer','lic_kugel',S5E)
def _(B):
    """schwarze Kugellampe mit H4-Einsatz: runde Schale, Chromring, gewoelbtes Glas, zwei Laschen zur Gabel"""
    c,r=lampe_mitte(B);R=max(r+2,62.);o=c+V3([0,-6,0]);A=aim((0,1,0),(0,0,1));t=np.linspace(0,math.pi/2,12);p=P((rev([(max(R*math.sin(a),0),-R*1.02*math.cos(a)) for a in t]+[(R,4)],52).xf(A,o),'schwarz',None))
    p.add(rev([(R-7,3),(R+1,3),(R+3,5),(R+3,11),(R,15),(R-5,16),(R-7,14)],56).xf(A,o),'chrom');p.add(rev([(5,-24),(R*.45,-16),(R*.75,-4),(R-7,10)],44).xf(A,o),'spiegel');p.add(rev([(R-6,13),(R*.72,18),(R*.36,21.5),(0,22.5)],44).xf(A,o),'glas');p.add(rev([(8,-22),(8,2),(6,5),(0,6)],20).xf(A,o),'licht_vorn')
    x,g_=88.,1
    for g in(1,-1):p.add(band([o+V3([g*(R-2),-4,0]),o+V3([g*(R+9),-4,0]),o+V3([g*(R+13),-66,-4])],26,3,(0,0,1),6),'schwarz');p+=bolt(8,typ='inbus').xf(aim((g,0,0)),o+V3([g*(R+1),-4,0]))
    for z in(-9,9):p.add(tube([o+V3([-R-10,-66,z*2]),o+V3([R+10,-66,z*2])],4,10),'schwarz')
    B.an('steer',p)
@teil('scheinwerfer','fa_lic_gitter',['s51','s50'],mit=['scheinwerfer__stock'])
def _(B):
    """Lampengitter: Ring mit fuenf Staeben, drei Klammern"""
    c,r=lampe_mitte(B);o=c+V3([0,8,0]);R=r+3;p=P();q=np.c_[R*np.cos(np.linspace(0,2*math.pi,49)),np.zeros(49),R*np.sin(np.linspace(0,2*math.pi,49))]+o;p.add(tube(q,3.,10),'schwarz')
    for i in range(-2,3):
        x=i*R*.36;h=math.sqrt(R*R-x*x);p.add(tube([o+V3([x,0,-h]),o+V3([x,13*(1-(i/3.2)**2),-h*.5]),o+V3([x,16*(1-(i/3.2)**2),0]),o+V3([x,13*(1-(i/3.2)**2),h*.5]),o+V3([x,0,h])],2.2,8),'schwarz')
    for a in(90,210,330):w=rad(a);d=V3([math.cos(w),0,math.sin(w)]);p.add(band([o+d*(R+1),o+d*(R+3)-V3([0,22,0])],12,2,np.cross(d,(0,1,0)),2),'schwarz')
    B.an('steer',p)
@teil('scheinwerfer','lic_ring',S5E,farbe=['#7a2bd0',.8,.26])
def _(B):B.an('steer',kopie(B,'scheinwerfer__stock',{'chrom':'rot','rot':'licht_hinten'}))
@teil('scheinwerfer','er_lic_s2',['eride','beta','s51e'],mit=['scheinwerfer__stock'])
def _(B):
    """zwei kleine Zusatzstrahler unter dem Scheinwerfer"""
    c,r=lampe_mitte(B);z=B.M['scheinwerfer__stock'];V=alle_punkte(z);p=P();zz=V[:,2].min()-30;y=c[1]-22
    for g in(1,-1):p+=strahler(56,42,38,1).xf(t=(g*36,y,zz))
    p.add(ext(rrect(120,14,4),-2,2,.8,k=1).xf(t=(0,y-6,zz-31)),'schwarz');p.add(band([(0,y-6,zz-29),(0,y-30,zz-20),(0,y-44,zz+22)],24,3,(1,0,0),8),'schwarz');B.an('steer',p)
def led_lampe(B,b,h,t,n):
    c,r=lampe_mitte(B);p=strahler(b,h,t,n).xf(rotm((1,0,0),-6),c+V3([0,-t*.5+4,0]))
    for g in(1,-1):p.add(band([c+V3([g*(b/2+3),-t*.5,-8]),c+V3([g*(b/2+4),-t-24,-8])],20,3,(0,0,1),4),'schwarz')
    B.an('steer',p)
@teil('scheinwerfer','er_lic_squad',['eride'])
def _(B):led_lampe(B,96,92,52,2)
@teil('scheinwerfer','er_lic_gross',['eride'])
def _(B):led_lampe(B,128,58,48,3)
# ---------------------------------------------------------------- Umfaerben: Seitendeckel, Bleche, Kappen
for i,s in dict(sde_farbe='lack2',sde_carbon='carbon').items():
    @teil('seitendeckel',i,S5E)
    def _(B,s=s):B.an('frame',kopie(B,'frame',{'lack':s},[((0,-1,0),60.),((0,0,-1),-642.)],nur=('lack',),dick=.7))
@teil('kotfluegel','kot_farbe',S5E)
def _(B):
    for q,e in(('v','fork_lower'),('h','frame')):B.an(e,kopie(B,'kotfluegel__stock__'+q,{'lack2':'lack'}),'__'+q)
@teil('ruecklicht','rue_rauch',S5E+VOGEL)
def _(B):B.an('frame',kopie(B,'ruecklicht__stock')+kopie(B,'ruecklicht__stock',{'licht_hinten':'scheibe'},nur=('licht_hinten',),dick=1.1))
@teil('ruecklicht','rue_klar',S5E)
def _(B):B.an('frame',kopie(B,'ruecklicht__stock',{'licht_hinten':'glas'})+kopie(B,'ruecklicht__stock',nur=('licht_hinten',),dick=-6.))
@teil('blinker','bli_rauch',S5E)
def _(B):
    for q,e in(('vl','steer'),('vr','steer'),('hl','frame'),('hr','frame')):n='blinker__stock__'+q;B.an(e,kopie(B,n)+kopie(B,n,{'blinker':'scheibe'},nur=('blinker',),dick=1.1),'__'+q)
def feder_neu(B,stoff):
    M=B.M;ko,ku,kf=M['daempfer__stock'],M['daempfer__stock__u'],M['daempfer__stock__f'];nm=B.pre;B.an('frame',kopie(B,'daempfer__stock',stoff),o=ko.o,R=ko.R);B.unter(nm,kopie(B,'daempfer__stock__u',stoff),nm+'__u',ku.o,ku.R);B.unter(nm,kopie(B,'daempfer__stock__f',stoff),nm+'__f',kf.o,kf.R)
@teil('daempfer','dae_chrom',S5E+VOGEL)
def _(B):feder_neu(B,{'feder':'chrom','schwarz':'chrom'})
for i,m,f,st in(('er_dae_arma','eride',['#e0a21a',.7,.3],{'feder':'rot','nitro':'rot'}),('bt_dae_renn','beta',['#c79a3c',.85,.28],{'alu':'rot','schwarz':'rot','feder':'dekorw'})):
    @teil('daempfer',i,m,farbe=f)
    def _(B,st=st):feder_neu(B,st)
@teil('fussrasten','fus_gummi',S5E,farbe=['#c4141a',0.,.65])
def _(B):
    for s in'lr':B.an('frame',kopie(B,'fussrasten__stock__'+s,{'gummi':'rot'}),'__'+s)
@teil('fussrasten','fus_klapp',S5E,farbe=['#b01216',.75,.28])
def _(B):
    for s in'lr':B.an('frame',raste(B,s,L=84.),'__'+s)
def zackenraste(B,s,L=62.):
    """breite Cross-Raste: Rahmen mit Zacken, Mittelstege, Bolzen mit Feder"""
    g=-1 if s=='l' else 1;o=B.ort('fussrasten__stock__'+s);R=np.stack([(g,0,0),(0,g,0),(0,0,1)],1).astype(float) if g>0 else np.stack([(-1,0,0),(0,-1,0),(0,0,1)],1).astype(float);p=P();U=fillet([(6,-15),(18,-26),(L+22,-27),(L+30,-18),(L+30,18),(L+22,27),(18,26),(6,15)],[4,8,8,8,8,8,8,4],20,True)
    p.add(ext(ccw(U),-7,3,1.2,[rr(L*.42,20,4,(18+L*.24,-9.5)),rr(L*.42,20,4,(18+L*.24,11.)),rr(L*.38,20,4,(22+L*.76,-9.5)),rr(L*.38,20,4,(22+L*.76,11.))],k=1).xf(R,o),'edelstahl')
    for q in(-24,-8,8,24):
        for i in range(int(L/11)+1):p.add(ext([(-3.6,0),(3.6,0),(0,7)],-1.6,1.6,.2,k=1).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float),(20+i*11,q,2.4)).xf(R,o),'edelstahl')
    p.add(tube([o+V3([0,-18,0]),o+V3([0,18,0])],7,16),'stahl');p.add(spring(o+V3([0,-14,0]),o+V3([0,14,0]),10,1.4,5,12,6),'stahl');return p
@teil('fussrasten','fus_mx',S5E)
def _(B):
    for s in'lr':B.an('frame',zackenraste(B,s),'__'+s)
@teil('fussrasten','er_fus_mx','eride')
def _(B):
    for s in'lr':B.an('frame',zackenraste(B,s,72.),'__'+s)
# ---------------------------------------------------------------- Faltenbaelge, Tankdeckel, Staender, Knieblech
def gabelachse(B):
    V=alle_punkte(B.M['gabel__stock__o'],('chrom',));V=V[V[:,0]>30];c,E=pca(V);d=E[0] if E[0][2]>0 else -E[0];return V3([float(np.median(V[:,0])),c[1],c[2]]),unit(d*V3([0,1,1]))
for i,f in dict(bal_schwarz=['#111113',0.,.7],bal_farbe=['#c4141a',0.,.6]).items():
    @teil('faltenbalg',i,['s51','s50'],farbe=f)
    def _(B):
        """Faltenbaelge: zwoelf Falten, Schellen oben und unten"""
        c,d=gabelachse(B);M=aim(d,(1,0,0));z0,z1=552.,722.;p=P()
        for g in(1,-1):
            a=V3([g*abs(c[0]),c[1]+(z0-c[2])*d[1]/d[2],z0]);L=(z1-z0)/d[2];n=12;q=[(20,0),(27,0),(27,10)]
            for k in range(n):h=(L-22)/n;q+=[(30.5-k*.25,11+h*(k+.45)),(24.6-k*.2,11+h*(k+1))]
            p.add(rev(q+[(24.6,L-2),(20,L)],40).xf(M,a),'rot')
            for t in(3.,L-9):p.add(rev([(24 if t>9 else 27,t),(28.6 if t<9 else 25.8,t),(28.6 if t<9 else 25.8,t+5),(24 if t>9 else 27,t+5)],36).xf(M,a),'stahl')
        B.an('steer',p)
def deckel(B):
    V=np.concatenate([d['V'] for d in B.M['frame'].surf if d['mat'] in('chrom','alu','motor','stahl','schraube','gefraest')]);V=V[(V[:,2]>V[:,2].max()-60)&(abs(V[:,0])<45)&(V[:,1]>-50)&(V[:,1]<330)];t=V[V[:,2]>V[:,2].max()-10];c=(t.min(0)+t.max(0))/2;return V3([c[0],c[1],t[:,2].max()]),float(max(np.ptp(t[:,0]),np.ptp(t[:,1]))/2)
@teil('tankdeckel','tnk_cnc',S5E,farbe=['#b01216',.8,.26])
def _(B):
    """gefraester Tankdeckel: Kerben am Rand, Fase, Schriftring"""
    o,r=deckel(B);R=max(r+3.5,31.);t=np.linspace(0,2*math.pi,121)[:-1];k=R-2.2*np.clip(np.cos(t*12)*2.2-1.0,0,1);U=np.stack([k*np.cos(t),k*np.sin(t)],1);n=V3([0,0,1.]);p=P((ext(U,-19,3,2.,k=2).xf(t=o),'rot',None),(rev([(0,2.8),(R*.62,2.8),(R*.62,4.4),(R*.56,5.4),(0,5.4)],48).xf(t=o),'gefraest',None));p+=bolt(6,typ='inbus',washer=False).xf(t=o+V3([0,0,5.2]))
    for i in range(3):p.add(rev([(R*(.70+i*.075),2.9),(R*(.715+i*.075),3.5),(R*(.73+i*.075),2.9)],56).xf(t=o),'gefraest')
    B.an('frame',p)
@teil('staender','sta_seite',S5E,mit=['kickstand'])
def _(B):
    """Seitenstaender, eingeklappt: Bock am Rahmenrohr, Rohr, Feder, Fuss"""
    p=P((ext(ccw(fillet([(-30,-16),(26,-16),(30,14),(12,30),(-24,30)],8,20,True)),-4,4,1.2,k=2).xf(YZ,(-92,-188,214)),'schwarz',None),(tube(fillet([(-102,-194,210),(-120,-230,202),(-138,-392,212),(-140,-446,222)],34,14),9,18),'schwarz',None));p+=bolt(10).xf(aim((-1,0,0)),(-97,-192,212))
    p.add(ext(rrect(52,36,11),-3,3,1.2,k=2).xf(rotm((0,1,0),76),(-144,-454,226)),'stahl');p.add(spring((-106,-206,222),(-128,-340,224),5.5,1.2,14,10,6),'stahl');B.an('frame',p)
@teil('verkleidung','vkl_knie',['s51','s50'])
def _(B):
    """Knieblech: zwei gewoelbte Bleche vor den Beinen, umgelegter Rand, Halter und Rohr am Rahmen"""
    p=P()
    for g in(1,-1):
        X=np.linspace(0,1,15);Z_=np.linspace(0,1,17);Q=np.zeros((17,15,3))
        for i,v in enumerate(Z_):
            z=330+v*335;b=150+38*math.sin(min(v*1.15,1)*math.pi)**.8-26*v;x0=62+22*v
            for j,u in enumerate(X):Q[i,j]=(g*(x0+u*b),232-(z-330)*.20-52*u*u-10*math.sin(v*math.pi)*0,z)
        a=np.concatenate([Q[0],Q[1:,-1],Q[-1,::-1][1:],Q[::-1,0][1:-1]])
        for s in(0,1):
            G=grid(Q+V3([0,s*2.4,0]));n=np.cross(G.V[G.T[:,1]]-G.V[G.T[:,0]],G.V[G.T[:,2]]-G.V[G.T[:,0]])[:,1].sum();p.add(G if (n>0)==(s==1) else G.flip(),'lack')
        p.add(tube(np.r_[a+V3([0,1.2,0]),a[:1]+V3([0,1.2,0])],3.2,8),'schwarz')
        for z in(400,600):y=232-(z-330)*.20;p.add(band([(g*26,y-34,z),(g*60,y-12,z),(g*96,y-7,z)],22,3,(0,0,1),8),'schwarz');p+=bolt(8,typ='inbus').xf(aim((0,1,0)),(g*88,y-1,z))
    B.an('frame',p)
# ---------------------------------------------------------------- Schildhalter
KEN=dict(s51=((0,-958,446),12,(0,-884,556)),s50=((0,-958,446),12,(0,-884,556)),s51e=((0,-958,446),12,(0,-884,556)),schwalbe=((0,-972,322),10,(0,-930,398)),star=((0,-972,322),10,(0,-930,398)),habicht=((0,-972,322),10,(0,-930,398)),beta=((0,-950,836),24,(0,-868,923)),eride=((0,-880,770),24,(0,-812,868)))
@teil('kennzeichen','ken_klein',S5E+VOGEL)
def _(B):o,w,b=KEN[B.bike];B.an('frame',ken_flach(B,o,w,b,breit=98,hoch=112))
@teil('kennzeichen','ken_carbon',S5E+VOGEL)
def _(B):o,w,b=KEN[B.bike];B.an('frame',ken_flach(B,o,w,b,breit=112,hoch=138,carbon=True))
@teil('kennzeichen','bt_ken_enduro',['beta','s51e'])
def _(B):o,w,b=KEN[B.bike];B.an('frame',ken_flach(B,o,w+8,b,True,104,120))
@teil('kennzeichen','er_ken_kurz','eride')
def _(B):o,w,b=KEN['eride'];B.an('frame',ken_flach(B,o,w+10,b,breit=98,hoch=112))
# ---------------------------------------------------------------- E Ride: Controller, Akku, Motor, Kuehlung, Schutz
def vorderrohr(B,z):
    t=strahl(dreiecke(B,['frame','akku__stock']),(0,340,z),(0,-1,0));return float(t[1]) if t is not None else 170.
for i,(f,text,b,h) in dict(er_con_tc500=(['#1c1c1e',.4,.35],'TC500',104,118),er_con_tc1000=(['#1445b8',.75,.28],'TC1000',116,132),er_con_x9000=(['#b01216',.75,.28],'X9000',122,142),er_con_aetos=(['#c79a3c',.85,.28],'76 kW',128,156)).items():
    @teil('controller',i,'eride',farbe=f)
    def _(B,text=text,b=b,h=h):
        """Controller vor dem Akku: gefraestes Gehaeuse mit Kuehlrippen, drei dicke Phasenkabel in Orange"""
        z=574.;y0,y1=vorderrohr(B,z-h/2+10),vorderrohr(B,z+h/2-10);u=unit(V3([0,y1-y0,h-20.]));n=np.cross((-1.,0,0),u);n=n if n[1]>0 else -n;o=V3([0,(y0+y1)/2,z])+n*26;R=np.stack([(-1,0,0),u,np.cross((-1.,0,0),u)],1);s=1. if R[:,2]@n>0 else -1.;p=P((ext(rrect(b,h,9),-20,14,2,k=2).xf(R,o) if s>0 else ext(rrect(b,h,9),-14,20,2,k=2).xf(R,o),'rot',None))
        for k in range(9):x=(k-4)*(b-16)/8;p.add(ext(rrect(3.4,h-34,1.6),s*20-6.5,s*20+6.5,1,k=1).xf(R,o+u*13+V3([x,0,0])),'rot')
        g=text_geo(text,FB,17,.6,.4,0,True,seg=3);p.add(g.xf(np.stack([(-1,0,0),u,n],1),o+n*14.2-u*(h/2-15)),'dekorw')
        for x in(-1,0,1):q=o-u*(h/2)+V3([x*26,0,0]);p.add(tube([q+u*4,q-u*22,q-u*44+V3([x*8,-24,0]),q-u*84+V3([x*12,-52,0])],6.4,14,fil=18),'blinker');p.add(rev([(6.4,0),(9.5,0),(9.5,14),(7,17)],18).xf(aim(-u),q),'schwarz')
        for a in(-1,1):
            for c in(-1,1):p+=bolt(5,typ='inbus').xf(aim(n),o+V3([a*(b/2-7),0,0])+u*c*(h/2-7)+n*14)
        B.an('frame',p)
for i,(t1,t2,f) in dict(er_akk_chi60=('72 V','60 Ah',['#2b7de0',.2,.35]),er_akk_comp=('72 V','COMP',['#e0600a',.1,.35]),er_akk_pouch=('72 V','PRO',['#3fa81c',.1,.35]),er_akk_max=('72 V','TITAN',['#b9bdc2',.9,.3]),er_akk_chi81=('81 V','40 Ah',['#d8b400',.1,.35]),er_akk_ewatt=('81 V','45 Ah',['#a02bd0',.2,.35]),er_akk_96=('96 V','RACE',['#d01218',.1,.35])).items():
    @teil('akku',i,'eride',farbe=f,mit=['akku__stock'])
    def _(B,t1=t1,t2=t2):
        """groesserer Akku: farbiger Deckelrahmen und Schild mit Spannung auf beiden Seiten"""
        D=dreiecke(B,['frame','akku__stock']);p=P()
        for g in(1,-1):
            t=strahl(D,(g*400,92,640),(-g,0,0));t=t if t is not None else V3([g*66,92,640]);k=strahl(D,(g*400,92,680),(-g,0,0));k=k if k is not None else t+V3([0,0,40]);u=unit(V3([k[0]-t[0],0,40.])) if abs(k[0]-t[0])<14 else V3([0,0,1.]);r=V3([0,float(g),0]);n=np.cross(r,u);n=n if n[0]*g>0 else -n;R=np.stack([r,u,n],1);o=t+n*1.
            p.add(ext(rrect(92,58,7),0,3.4,1,k=1).xf(R,o),'rot');p.add(ext(rrect(86,52,5),3.3,3.9,.2,k=1).xf(R,o),'schwarz');p.add(text_geo(t1,FB,23,.5,.4,0,True,seg=3).xf(R,o+n*3.9+u*9),'dekorw');p.add(text_geo(t2,FB,14,.5,.4,0,True,seg=3).xf(R,o+n*3.9-u*14),'rot')
        B.an('frame',p)
def emotor(B,R,rippen,text=None):
    D=dreiecke(B,'frame');V=D.reshape(-1,3);p=P();y,z=MOT
    for g in(1,-1):
        T=[strahl(D,(g*400,y+R*.6*math.cos(a),z+R*.6*math.sin(a)),(-g,0,0)) for a in np.linspace(0,6.28,13)];x=max([abs(t[0]) for t in T if t is not None and abs(t[0])<118] or [70.]);M=aim((g,0,0),(0,0,1));o=V3([g*(x-6),y,z]);p.add(rev([(R,-14),(R,8),(R-4,13),(R*.62,17),(R*.60,15),(0,15)],60).xf(M,o),'rot')
        for i in range(rippen):w=2*math.pi*i/rippen;p.add(ext(rrect(3.2,R*.34,1.2),10,19,1,k=1).xf(np.stack([(-math.sin(w),math.cos(w),0),(math.cos(w),math.sin(w),0),(0,0,1)],1)@np.diag([1.,1,1.]),V3([*pol(R*.79,math.degrees(w)),0])).xf(M,o) if False else ext(ccw([pol(R*.62,360/rippen*i-2.2),pol(R*.97,360/rippen*i-1.5),pol(R*.97,360/rippen*i+1.5),pol(R*.62,360/rippen*i+2.2)]),9,18.5,.8,k=1).xf(M,o),'rot')
        p.add(rev([(R*.56,15),(R*.56,18),(R*.50,20),(0,20)],48).xf(M,o),'gefraest')
        for i in range(6):p+=bolt(5,typ='inbus',washer=False).xf(M,o+M@V3([*pol(R*.42,60*i),20.]))
    B.an('frame',p)
MOT=(-21.,359.)
for i,f,R,k in(('er_mot_deckel',['#a02bd0',.8,.26],62.,0),('er_mot_xlb',['#1445b8',.7,.3],64.,18),('er_mot_tm40',['#c5c8cc',.95,.3],68.,24),('er_mot_ryuga',['#c79a3c',.85,.28],69.,30),('er_mot_ryuga81',['#b01216',.75,.28],71.,36)):
    @teil('motor',i,'eride',farbe=f)
    def _(B,R=R,k=k):emotor(B,R,k)
@teil('kuehlung','er_kue_lamellen','eride',farbe=['#c5c8cc',.95,.3])
def _(B):
    z=462.;y=vorderrohr(B,z);p=P((ext(rrect(112,62,4),0,7,1,k=1).xf(np.stack([(-1,0,0),(0,0,1),(0,1,0)],1).astype(float),(0,y,z)),'rot',None))
    for k in range(13):p.add(ext(rrect(2.6,60,1.2),6,30,.8,k=1).xf(np.stack([(-1,0,0),(0,0,1),(0,1,0)],1).astype(float),((k-6)*8.6,y,z)),'rot')
    B.an('frame',p)
@teil('kuehlung','er_kue_luefter','eride')
def _(B):
    """zwei Luefter nebeneinander"""
    z=462.;y=vorderrohr(B,z)+6;p=P();R=np.stack([(-1,0,0),(0,0,1),(0,1,0)],1).astype(float)
    for x in(-34,34):
        p.add(ext(rrect(64,64,7),0,24,1.6,[circle(28,40)],k=1).xf(R,(x,y,z)),'schwarz');p.add(rev([(0,3),(11,3),(11,20),(9,21.5),(0,21.5)],24).xf(R,(x,y,z)),'schwarz')
        for i in range(7):w=360/7*i;p.add(ext(ccw([pol(10,w),pol(27,w+6),pol(27,w+34),pol(10,w+26)]),12,15,.6,k=1).xf(R,(x,y,z)),'alu')
        for a in(-27,27):
            for b in(-27,27):p+=bolt(4,typ='inbus').xf(aim((0,1,0)),(x+a,y+24,z+b))
    B.an('frame',p)
@teil('kuehlung','er_kue_wasser','eride')
def _(B):kuehler(B,(0,vorderrohr(B,470)+22,470),(0,.12,1),112,96,12.,schlauch=True)
for i,f in dict(er_sch_bash=['#c5c8cc',.95,.3],er_sch_bash_bunt=['#7a2bd0',.8,.26]).items():
    @teil('buegel',i,'eride',farbe=f)
    def _(B):
        """Unterfahrschutz: gekantetes Alublech mit Langloechern und Senkschrauben"""
        D=dreiecke(B,['frame','akku__stock']);C=V3([0,60,470]);Q=[]
        for w in range(-122,-26,8):
            d=V3([0,math.cos(rad(w)),math.sin(rad(w))]);t=[strahl(D,C+d*600+V3([x,0,0]),-d) for x in(-45,0,45)];Q.append(C+d*(max(float((k-C)@d) for k in t if k is not None)+7))
        Q=[(Q[max(i-1,0)]+Q[i]*2+Q[min(i+1,len(Q)-1)])/4+unit(Q[i]-C)*2 for i in range(len(Q))];p=P((band(Q,166,3.2,(1,0,0),14),'rot',None))
        for i in(2,4,6,8):
            t=unit(Q[i+1]-Q[i-1]);n=unit(np.cross((1.,0,0),t));n=n if n@(Q[i]-C)>0 else -n;R=np.stack([(1,0,0),np.cross(n,(1.,0,0)),n],1)
            for x in(-46,0,46):p.add(ext(rrect(30,11,5.4),1.2,2.1,.2,k=1).xf(R,Q[i]+V3([x,0,0])),'schwarz')
            if i in(2,8):
                for x in(-72,72):p+=bolt(6,typ='inbus').xf(aim(n),Q[i]+V3([x,0,0])+n*1.6)
        B.an('frame',p)
def tafel_vorn(B,o,b,h,n_,neig,eltern='steer',m='dekorw'):
    a=rad(neig);n=V3([0,math.cos(a),math.sin(a)]);u=V3([0,-math.sin(a),math.cos(a)]);R=np.stack([(-1,0,0),u,n],1);o=V3(o,float);U=fillet([(-b*.36,-h/2),(b*.36,-h/2),(b/2,-h*.1),(b/2,h*.36),(b*.40,h/2),(-b*.40,h/2),(-b/2,h*.36),(-b/2,-h*.1)],[16,16,30,18,16,16,18,30],16,True);p=P((ext(ccw(U),-1.6,1.6,1,k=2).xf(R,o),m,None));p.add(text_geo(n_,FB,h*.52,.5,.4,0,True,seg=5).xf(R,o+n*1.7),'schwarz')
    for x in(-1,1):
        for y in(-1,1):p.add(rev([(0,0),(7,0),(7.4,.8),(6,3),(0,3.6)],16).xf(aim(n),o+R@V3([x*b*.30,y*h*.38,1.6])),'gummi')
    p.add(band([o-n*3+u*20,o-n*30+u*24,o-n*44+u*10],30,3,(1,0,0),10),'schwarz');return p
@teil('verkleidung','er_num_tafel','eride')
def _(B):
    V=alle_punkte(B.M['steer'],('schwarz','plastik','kasten','lack'));t=strahl(dreiecke(B,'steer'),(0,800,890),(0,-1,0));y=t[1] if t is not None else 440.;B.an('steer',tafel_vorn(B,(0,y+22,858),190,206,'96',14))
@teil('blinker','er_bli_kit','eride')
def _(B):
    for q,sg in(('l',-1),('r',1)):blinker_an(B,'__v'+q,B.ort('anb_blinker_v'+q),(sg,0,0),1,78,20,'steer');blinker_an(B,'__h'+q,B.ort('anb_blinker_h'+q)+V3([0,-190,18]),(sg,-.15,0),-1,78,20)
@teil('gepaeck','er_gep_heck','eride')
def _(B):
    """Alutraeger hinter der Sitzbank"""
    D=dreiecke(B,[n for n in B.M if n.startswith(('sitzbank__stock','kotfluegel__stock','frame','ruecklicht__stock'))]);h=lambda x,y:(lambda t:float(t[2]) if t is not None else None)(strahl(D,(x,y,1300),(0,0,-1)));a,b=-560.,-790.;za,zb=[(h(0,y) or 930)+34 for y in(a,b)]
    zz=lambda y:za+(zb-za)*(y-a)/(b-a);p=P((tube([(-58,a,za),(-58,b,zb),(58,b,zb),(58,a,za),(-58,a,za)],6.5,16,fil=30),'schwarz',None))
    for y in(-610,-665,-720):p.add(ext(rrect(114,16,4),-2,2,.8,k=1).xf(rotm((1,0,0),math.degrees(math.atan2(zb-za,b-a))+(180 if False else 0)),(0,y,zz(y))),'schwarz')
    for y in(-590,-750):
        for x in(-34,34):
            q=h(x,y)
            if q:p.add(tube([(x,y,zz(y)),(x,y,q-2)],5.5,14),'schwarz');p.add(rev([(0,0),(13,0),(13,3),(6,5)],24).xf(t=(x,y,q-1)),'gefraest')
        p.add(ext(rrect(114,16,4),-2,2,.8,k=1).xf(t=(0,y,zz(y))),'schwarz')
    B.an('frame',p)
def farbe_kopie(B,n,e,st,**k):B.an(e,kopie(B,n,st,**k),'__'+n.split('__')[-1] if n.count('__')>1 else '')
for i,f in dict(er_gab_ferro=['#c08a24',.9,.26],er_gab_formula=['#2a2a2e',.7,.3]).items():
    @teil('gabel',i,'eride',farbe=f)
    def _(B):B.an('steer',kopie(B,'gabel__stock__o',{'schwarz':'rot'}),'__o');B.an('fork_lower',kopie(B,'gabel__stock__u',{'gabelalu':'rot','schwarz':'schwarz'}),'__u')
for i,m,q,z in(('er_dae_schwinge','eride','lack','gefraest'),('er_schw_carbon','eride','lack','carbon'),('bt_schw_alu','beta',None,'gefraest')):
    @teil('schwinge',i,m)
    def _(B,q=q,z=z):
        n=B.M['swingarm'];k=q if q and any(d['mat']==q for d in n.surf) else max([d for d in n.surf if d['mat'] in('stahl','schwarz','gabelalu','lack','gefraest')],key=lambda d:len(d['T']) if d['mat']!='gummi' else 0)['mat'];B.an('swingarm',kopie(B,'swingarm',{k:z},nur=(k,),dick=.6))
@teil('lenker','er_len_70','eride',farbe=ROT)
def _(B):B.an('steer',kopie(B,'lenker__stock',{'rot':'licht_hinten'},teilen=lambda C,m:np.where(abs(C[:,0])<212,'rot',m) if m in('plastik','bruenier') else np.full(len(C),{'rot':'licht_hinten'}.get(m,m),object)))
# ---------------------------------------------------------------- Bremsen E Ride und Beta
def bremse(B,R,Rk,win,kolben,wellen,stern,xv,m='rot',loch=((9,24,2.8,0.),(17,24,2.8,7.5))):
    o=B.ort('wheel_f');rg=R-34;q=scheibe(R,0,wellen,5. if wellen else 0.,[(R-a,k,r,v) for a,k,r,v in loch],4.4,ring=rg,m='edelstahl',stern=(stern,30,12,6.),nr=rg+1,mast='gefraest');ansatz(q,0,3,6,42);B.an('wheel_f',ans_rad(q,o+V3([xv,0,0])),'__rv')
    if kolben:B.an('fork_lower',ans_rad(zange(Rk,win,m,kolben,1 if xv>0 else -1,None),o+V3([xv,0,0])),'__v')
@teil('bremsen','er_bre_scheibe','eride',mit=['bremsen__stock__v','bremsen__stock__h'])
def _(B):bremse(B,125.,0,0,0,12,6,-56.)
@teil('bremsen','er_bre_magura','eride',farbe=['#d8e000',.1,.35],mit=['bremsen__stock__h'])
def _(B):bremse(B,118.,92.,194.,2,0,6,-56.)
@teil('bremsen','er_bre_renn','eride',farbe=['#b08a3a',.8,.3],mit=['bremsen__stock__h'])
def _(B):bremse(B,160.,130.,194.,3,0,8,-56.)
@teil('bremsen','bt_bre_schwimm','beta',mit=['bremsen__stock__v','bremsen__stock__h','bremsen__stock__rh'])
def _(B):bremse(B,130.,0,0,0,14,6,-57.)
@teil('bremsen','bt_bre_renn','beta',farbe=['#b08a3a',.8,.3],mit=['bremsen__stock__h','bremsen__stock__rh'])
def _(B):bremse(B,150.,121.,163.,2,0,8,-57.)
# ---------------------------------------------------------------- Beta
def rad_beta(B,bett,w,n,carbon):
    for s,k,f,Hr in(('v','wheel_f',34.6,34.),('h','wheel_r',43.6,43.)):
        H=lambda r:np.interp(r,[0,50,110,176,202,221],[22,21,17.5,16,24,Hr]);p=P((felgenbett(f,232.),bett,None));A,F=speichen(n,46,200,0,0,w,rk=8.,nabe=50.,ring=208.,innen=18.);p.add(guss(A,F,H,3.4 if carbon else 2.2),bett,None)
        for g in(1,-1):
            if not carbon:p.add(rev([(219.,f+5.6),(220.9,f+7.05),(227.9,f+7.75),(230.3,f+7.2)],100).xf(M_s(g)),'gefraest')
        p+=ventil(60 if s=='v' else 200,203);B.an(k,ans_rad(p,B.ort(k)),'__'+s)
@teil('felgen','bt_fel_alu','beta',farbe=['#101012',.4,.32])
def _(B):rad_beta(B,'rot',lambda i:[(0,-15),(70,-12),(116,-20),(200,-48),(226,-54),(226,-36),(200,-31),(134,-5),(128,0),(134,5),(200,31),(226,36),(226,54),(200,48),(116,20),(70,12),(0,15)],5,False)
@teil('felgen','bt_fel_carbon','beta')
def _(B):
    def w(i):
        a=np.linspace(0,1,9);r=46+a*180;m=26*a*a;b=11+4*np.cos(a*math.pi*1.1)**2+14*np.clip(a-.8,0,1);return [(0,-14)]+[(x,y-c) for x,y,c in zip(r,m,b)]+[(x,y+c) for x,y,c in list(zip(r,m,b))[::-1]]+[(0,14)]
    rad_beta(B,'carbon',w,5,True)
ohne_netz('felgen','bt_fel_farbe',['beta'],wie='stock',felge=['#c9973a',.85,.30])
def plastik(B,m,extra=True):
    B.an('frame',kopie(B,'frame',{'lack':m,'dekorw':m},nur=('lack','dekorw'),dick=.5));p=kopie(B,'scheinwerfer__stock',{'lack':m},nur=('lack',),dick=.6)+kopie(B,'kotfluegel__stock__v',{'lack':m},nur=('lack',),dick=.6);B.an('steer',p,'__v')
@teil('verkleidung','bt_vkl_carbon','beta')
def _(B):plastik(B,'carbon')
@teil('verkleidung','bt_vkl_kit','beta',farbe=['#f0f0ec',0.,.3])
def _(B):plastik(B,'rot')
@teil('gabel','bt_gab_usd','beta',farbe=['#c08a24',.9,.26])
def _(B):B.an('steer',kopie(B,'gabel__stock__o',{'chrom':'rot'},dick=1.6),'__o');B.an('fork_lower',kopie(B,'gabel__stock__u'),'__u')
@teil('lenker','bt_len_cross','beta',farbe=['#c79a3c',.85,.27])
def _(B):B.an('steer',kopie(B,'lenker__stock',teilen=lambda C,m:np.where(abs(C[:,0])<205,'rot',m) if m in('alu','schwarz') else np.full(len(C),{'rot':'licht_hinten'}.get(m,m),object)))
def auspuff_neu(B,st):B.an('frame',kopie(B,'auspuff__stock',st));B.mk('fx_exhaust','frame',B.ort('fx_exhaust'),(0,-1,.1))
@teil('auspuff','bt_aus_95','beta')
def _(B):auspuff_neu(B,{'stahl':'titan','grauguss':'titan','bruenier':'titan','schwarz':'carbon','plastik':'carbon','kasten':'carbon'})
@teil('auspuff','bt_aus_tief','beta',farbe=['#b01216',.7,.3])
def _(B):auspuff_neu(B,{'kasten':'rot'})
@teil('scheinwerfer','bt_lic_cross','beta')
def _(B):
    """Startnummer-Maske mit kleiner Lampe"""
    c,r=lampe_mitte(B);p=tafel_vorn(B,(0,c[1]-10,c[2]+44),226,250,'50',16);p+=strahler(92,40,34,2).xf(rotm((1,0,0),-6),(0,c[1]+20,c[2]-26));B.an('steer',p)
@teil('kotfluegel','bt_kot_sm','beta')
def _(B):B.an('steer',kopie(B,'kotfluegel__stock__v',None,[((0,-1,0),-790.)]),'__v')
@teil('griffe','gri_hell',VOGEL,farbe=['#b4b4ab',0.,.7])
def _(B):
    for s in'lr':B.an('steer',kopie(B,'griffe__stock__'+s,{'gummi':'rot'}),'__'+s)
@teil('spiegel','spi_muschel',S5E+VOGEL,farbe=['#d9dce0',1.,.12])
def _(B):spiegel_paar(B,circle(48,44),[(0,0,0),(4,4,46),(20,8,120)],(46,-4,158),'rot','chrom',5.,tief=24.)
