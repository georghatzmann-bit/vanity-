#!/usr/bin/env python3
"""Zubehoer Ninja 125, zweiter Teil (Update 0.2.4): Endtoepfe, Kruemmer, Scheiben, Hebelschutz, Raster, Sturzpads, Kette ... nach echten Laden-Bildern.
Gebaut am fertigen ninja.glb. Eintraege hier ersetzen gleichnamige aus teile_zub_nin.py und teile_zub_jn.py (diese Datei wird danach geladen)."""
from teile_zub_nin import *
from moped_kit import s_cap,s_cyl,s_box,smin,smax,sdf_geo
from moped_auspuff import wickel
TAU=2*math.pi
# ================================================================ Auspuff
# Alle Toepfe stecken auf dem offenen Rohr der Serie (ENDE) und haengen an den zwei Laschen des Rahmens (LA, LB), wie der Serientopf.
ENDE=V3([156.,-313.,284.]);ED=unit(V3([.335,-.772,.540]));LA=V3([136.,-353.,617.]);LB=V3([136.,-270.,574.])
def achs(a,e):
    a,e=V3(a,float),V3(e,float);M,d,L=achse(a,e);return a,e,M,d,L
def zwischenrohr(p,a,d,r0=21.6,r1=None,m='edelstahl',b=None,muffe=True,n=36,ra=None):
    """Steckmuffe mit Schlitz und Bandschelle auf dem Serienrohr, dann ein weich gebogenes Rohr bis zum Topf. Rueckgabe: Bahn"""
    r1=r1 or r0;s0=ENDE-ED*34;q=[s0,ENDE+ED*14,ENDE+ED*34,V3(a)-d*46,V3(a)-d*20,V3(a)+d*4];w=Bahn(q,glatt=14)
    f=lambda s:r0+(r1-r0)*sstep(46,w.l-10,s)
    S=np.r_[np.linspace(0,40,3),np.linspace(48,w.l,26)];p.add(tube(V3([w.p(s) for s in S]),[(23.4 if s<41 else float(f(s))) for s in S],n,caps='flat',exakt=True),m,b)
    if muffe:
        p.add(rev([(21.3,-.4),(23.4,-.4),(23.9,1.),(23.9,3.4),(23.3,4.4)],n).xf(w.M(0),w.p(0)),m,.0);p+=schelle(w,17,23.4,12,'edelstahl',winkel=235)
        p.add(raupe(w,44,22.6,.75),m,b)
    return w
def schweif(p,w,s,r,m,b=None,k=.75):p.add(raupe(w,s,r,k),m,b)
def taschen(R0,R1,z0,z1,n=6,breit=.62,tief=1.9,seg=6,rund=0.,quer=None):
    """Konus mit gefraesten Taschen: Ringfunktion fuer mantel(). Winkel dicht an den Taschenkanten"""
    a=[];e=.018
    for i in range(n):
        c=TAU*(i+rund)/n;h=TAU/n*breit/2;a+=[c-h-e,c-h]+list(np.linspace(c-h,c+h,seg)[1:-1])+[c+h,c+h+e]+list(np.linspace(c+h+e,c+TAU/n-h-e,4)[1:-1])
    a=np.sort(np.mod(a,TAU));i=(np.mod((a/TAU*n-rund)+.5,1)-.5);drin=np.abs(i)<=breit/2+1e-6;l=z1-z0
    def ring(k,z):
        u=(z-z0)/l;r=R0+(R1-R0)*u;t=tief if .16<u<.84 else 0.
        r=r-np.where(drin,t,0.);x,y=r*np.cos(a),r*np.sin(a)
        if quer is not None:x,y=quer(x,y)
        return np.stack([x*k,y*k,np.full(len(a),z)],1)
    Z=[(1,z0)]+[(1,z0+l*q) for q in(.15,.17,.5,.83,.85)]+[(1,z1)];return ring,Z,a
def gitterkuppel(p,a0,M,R,z,h=10.,n=9,r=.85,m='edelstahl'):
    """Drahtgitter, leicht gewoelbt, in einer Oeffnung mit Radius R"""
    for q in(0,1):
        for i in range(n):
            x=(i-(n-1)/2)*2*R/n;l=math.sqrt(max(R*R-x*x,1.));t=np.linspace(-l,l,9);zz=z+h*(1-(t*t+x*x)/(R*R))+(.7 if (i+q)%2 else -.0)
            P_=np.stack([np.full(9,x),t,zz],1) if q else np.stack([t,np.full(9,x),zz],1);p.add(tube(P_,r,5,caps=None).xf(M,a0),m)
def wabe(p,a0,M,R,z,w=8.2,steg=1.5,dick=1.6,m='edelstahl'):
    """Wabengitter als gelochte Scheibe"""
    H=[];r=(w-steg)/2/math.cos(math.pi/6);k=int(R/w)+2
    for i in range(-k,k+1):
        for j in range(-k,k+1):
            c=(i*w+(w/2 if j%2 else 0),j*w*.866)
            if math.hypot(*c)+r<R-1.2:H.append([(c[0]+r*math.cos(rad(60*q+30)),c[1]+r*math.sin(rad(60*q+30))) for q in range(6)])
    p.add(ext(circle(R,40),z,z+dick,.2,H,k=1).xf(M,a0),m)
def innen(p,a0,M,R,z0,z1,m='grauguss',boden='gummi'):
    """Innenwand einer Oeffnung (von hinten sichtbar) mit dunklem Boden"""
    p.add(rev([(R,z0),(0,z0)],36).xf(M,a0),boden);p.add(rev([(R,z1),(R,z0)],36).xf(M,a0),m)
def ohr(p,c,nach,d,m='edelstahl',R=11.,b=30.,l=62.,loch=4.6,seite=None):
    """angeschweisste Halterung: Fussblech laengs am Topf (c = Mitte auf dem Mantel, d = Topfachse), Ohr mit Loch bei nach. Rueckgabe: Achse des Lochs"""
    c,nach=V3(c,float),V3(nach,float);u=nach-c;u=u-d*(u@d);h=float(np.linalg.norm(u));u=u/h;n=np.cross(d,u);n=n if n[0]>0 else -n;s=float((nach-c)@d);A=np.stack([d,u,n],1);A=A if np.linalg.det(A)>0 else np.stack([-d,u,n],1);sg=1 if A[:,0]@d>0 else -1
    o=fillet([(-l/2,-3),(l/2,-3),(l/2-2,4),(sg*s+R+1,h-R*.9),(sg*s+R,h+R*.2),(sg*s,h+R),(sg*s-R,h+R*.2),(sg*s-R-1,h-R*.9),(-l/2+2,4)],[2,2,7,9,7,9,7,9,7],20,True)
    p.add(ext(ccw(o),-1.5,1.5,.6,[circle(loch,16,(sg*s,h))],k=2).xf(A,c),m,.05);p.add(tube([c-d*(l/2-2)+n*1.6-u*.6,c+d*(l/2-2)+n*1.6-u*.6],1.5,6),m,.2);return n
def strebe(p,q,n=(1,0,0),m='schwarz'):
    """zwei Rohre von den Rahmenlaschen zu einem Gummilager bei q, Schraube durch das Ohr des Topfes"""
    q=V3(q,float);n=unit(V3(n,float));f=q-n*13
    for a in(LA,LB):
        v=f-a;p.add(tube(fillet([a+V3([4,0,0]),a+V3([12,0,0])+v*.18,f-unit(v)*16+V3([0,0,0])],22,8),7.2,16),m);p.add(rev([(0,-5),(11,-5),(12,-4),(12,3),(11,4),(0,4)],22).xf(AX,a+V3([3,0,0])),m);p+=bolt(8,typ='inbus').xf(aim((1,0,0)),a+V3([7,0,0]))
    p.add(rev([(9,-9),(16.4,-9),(17,-8.2),(17,6.2),(16.4,7),(9,7)],30).xf(aim(n),f),m);p.add(rev([(4,-10.4),(11,-10.4),(12.6,-8),(12.6,8),(11,11.2),(4,11.2)],24).xf(aim(n),f),'gummi')
    p+=bolt(8,typ='inbus').xf(aim(n),q+n*1.6);p+=bolt(8,typ='mutter').xf(aim(-n),f-n*10.5)
def punkt(a,M,R,z,w):
    """Punkt auf dem Mantel: Hoehe z, Winkel w (0 = aussen, 90 = oben) -> Ort, Richtung"""
    n=M@V3([math.cos(rad(w)),math.sin(rad(w)),0]);return a+M@V3([0,0,z])+n*R,n
def schild(p,a,M,R,z,w,l,h,texte,m='schwarz',tm='dekorw',dick=.7,ring=None):
    """Schildchen auf dem Mantel (Laenge l entlang der Achse), Schrift von rechts lesbar. texte = [(text,hoehe,versatz oben)]"""
    f=ring or (lambda t,zz:R);o=rrect(l,h,min(l,h)*.22,24);O=lambda x,y,d_:(lambda t:np.stack([(f(t,z+x)+d_)*np.cos(t),(f(t,z+x)+d_)*np.sin(t),z+x],1)@M.T+a)(rad(w)+y/R)
    if m:p.add(formblech(o,[],O,dick,(400,7.)),m)
    for t,hh,v in texte:
        g=text_geo(t,FB,hh,.25,1.,0,False,seg=3);x,y,zz=g.V.T;x=x-(x.min()+x.max())/2;y=y-(y.min()+y.max())/2+v;V=O(-x,y,dick+.12+zz);T=g.T;q=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]]);c=V[T].mean(1);cc=a+((c-a)@M[:,2])[:,None]*M[:,2]
        p.add(Geo(V,T if (q*(c-cc)).sum()>0 else T[:,::-1]),tm)
def federn_an(p,w,s,R,wk,l=30.,m='stahl'):
    """Haltefedern zwischen Rohr und Topf mit Haken"""
    for k in wk:
        a,n=w.lage(s-l,k,R[0]);c,_=w.lage(s+6,k,R[1]);a=a+n*4;c=c+n*3.4;d=unit(c-a);p.add(spring(a+d*5,c-d*5,3.1,.8,9,6,7),m)
        for q,r in((a,-1),(c,1)):p.add(tube([q-n*5,q+n*.6,q+n*.6-d*r*6],1.3,6,fil=2),m)
def dreh(p,a,M,prof,m,b=None,n=60):p.add(rev(prof,n).xf(M,a),m,b)
DT=unit(V3([.030,-.779,.626]))
def platz(R,L,innen_x=151.,vor=0.):
    """Anfang und Ende eines Topfes mit Halbmesser R: gleiche Neigung wie der Serientopf, Innenseite frei von Schwinge und Bremse"""
    a=V3([innen_x+R,-452.,392.])+DT*vor;return achs(a,a+DT*L)
def abschluss(B,p,o,d):B.an('frame',p,ang=34);B.mk('fx_exhaust','frame',o,d)
def kegelstutzen(p,a,M,R,z1,l,m,r0=19.,b=None):
    """vordere Kappe: vom Zwischenrohr auf den Topf, mit Rundnaht"""
    dreh(p,a,M,fillet([(r0,z1-l),(r0+3,z1-l+1),(R-6,z1-6),(R,z1+1)],[0,3,8,0],20),m,b)
# ---------------------------------------------------------------- 1 kegeliger Edelstahltopf mit gefraester Endkappe (Vorbild: Arrow Pro-Race 71897PRI, 250 mm Koerper, 68 mm Auslass)
@teil('auspuff','ni_aus_sport','ninja')
def _(B):
    p=P();R0,R1,L=34.,49.,252.;a,e,M,d,L=platz(R1,L);w=zwischenrohr(p,a,d,21.4,19.4,'edelstahl',lambda V:np.clip(.42-(np.linalg.norm(V-ENDE,axis=1))/160,0,.42))
    RR=lambda z:R0+(R1-R0)*np.clip(z/(L-34),0,1)
    dreh(p,a,M,[(18.6,-1),(24,-.5),(R0-5,2),(R0-1,6),(R0,12)]+[(float(RR(z)),z) for z in np.linspace(24,L-36,7)],'edelstahl',.03,72)
    p.add(tube([a-d*4,a+d*1.5],21.2,36),'edelstahl',.15);p.add(raupe(Bahn([a-d*20,a,a+d*20]),19.5,20.,.9),'edelstahl',.35)
    # Endkappe: Ring mit acht gefraesten Taschen, grosser Auslass
    g,Z,t=taschen(R1+1.2,R1-7.,L-36,L-2,8,.60,1.7);p.add(mantel(g,[(k,z) for k,z in Z],M,a),'gefraest')
    dreh(p,a,M,[(R1-1,L-39),(R1+1.2,L-38.5),(R1+1.2,L-36)],'gefraest',None,72);dreh(p,a,M,fillet([(R1-7,L-2),(R1-8,L),(36.6,L),(35.4,L-1.5),(35.4,L-12)],[0,.8,.8,.8,0],8),'gefraest',None,72)
    innen(p,a,M,35.4,L-70,L-11.8);dreh(p,a,M,[(13,L-66),(16.4,L-66),(16.4,L-16),(15,L-15),(14.2,L-16),(14.2,L-60)],'edelstahl',.3,30);dreh(p,a,M,[(14.2,L-59),(0,L-59)],'gummi');gitterkuppel(p,a,M,34.6,L-20,8.,9,.8)
    nietring(p,a,M,R1+.2,L-44,8,'schraube',2.6)
    # Halter mit Ohr, Schild, Carbonschutz auf dem Rohr
    c,n=punkt(a,M,float(RR(96))-.6,96,68);q=c+n*34+d*4-V3([0,0,0]);k=ohr(p,c,q,d);strebe(p,q,k)
    schild(p,a,M,44.,150,16,74,30,[('PRO RACE',9.,3.5),('STAINLESS',5.,-7.5)],'schwarz','dekorw',.6,ring=lambda t,z:RR(z))
    r0=22.6;S0=np.linspace(54,w.l-26,12);W=np.linspace(-92,78,15)
    def sch(s,u,h):q_,n_=w.lage(s,u,r0+h);return q_
    Q=np.stack([[sch(s,u,2.8*math.cos(rad((u+7)*.7))**.4) for u in W] for s in S0]);Qi=np.stack([[sch(s,u,.6) for u in W] for s in S0]);nn=grid(Q);v=np.cross(nn.V[nn.T[:,1]]-nn.V[nn.T[:,0]],nn.V[nn.T[:,2]]-nn.V[nn.T[:,0]]);mid=nn.V[nn.T].mean(1);ax=V3([w.p(s) for s in w.weg(mid)]);aus=(v*(mid-ax)).sum()>0
    p.add(nn if aus else nn.flip(),'carbon');h_=grid(Qi);p.add(h_.flip() if aus else h_,'carbon')
    for A,C in((Q[0],Qi[0]),(Q[-1],Qi[-1]),(Q[:,0],Qi[:,0]),(Q[:,-1],Qi[:,-1])):x=grid(np.stack([A,C]));p.add(x,'carbon');p.add(x.flip(),'carbon')
    for s in(70,w.l-42):q_,n_=w.lage(s,-4,r0+3.0);p+=bolt(5,typ='inbus').xf(aim(n_),q_)
    abschluss(B,p,a+d*(L+2),d)
# ---------------------------------------------------------------- 2 schwarzer Sechskant mit Carbonkappe (Vorbild: MIVV Delta Race schwarz)
SECHS=fillet([(-46,30),(-20,54),(24,50),(47,18),(38,-44),(-8,-60),(-44,-30)],[14,14,14,13,13,13,13],14,True)
def polar_r(o,n=112):
    """Umriss als Halbmesser je Winkel, gleichmaessig nach Winkel abgetastet"""
    o=V3(o,float)[:,:2];q=np.r_[o,o[:1]];q=np.concatenate([np.linspace(q[i],q[i+1],9)[:-1] for i in range(len(q)-1)]);w=np.arctan2(q[:,1],q[:,0]);k=np.argsort(w);t=np.arange(n)*TAU/n-math.pi;r=np.hypot(*q.T)[k];return t,np.interp(t,np.r_[w[k][-1]-TAU,w[k],w[k][0]+TAU],np.r_[r[-1],r,r[0]])
@teil('auspuff','ni_aus_schwarz','ninja')
def _(B):
    p=P();L=286.;a,e,M,d,L=platz(48.,L,152.);w=zwischenrohr(p,a,d,21.4,20.,'edelstahl',lambda V:np.clip(.45-(np.linalg.norm(V-ENDE,axis=1))/170,0,.45));t,r1=polar_r(SECHS)
    zK=L-58
    def ring(k,z):
        u=float(sstep(10,zK-10,z));q=(1-u)*36.+u*r1;return np.stack([q*k*np.cos(t),q*k*np.sin(t),np.full(len(t),z)],1)
    p.add(mantel(ring,[(.56,0),(.88,1.5),(.97,5),(1,11)]+[(1,z) for z in np.linspace(24,zK,11)],M,a),'schwarz',dict(b=.05,oel=0.))
    p.add(rev([(24,-1),(35.8,-1),(36.8,.5),(36.8,14),(36,15)],60).xf(M,a),'edelstahl',.06);p.add(tube([a-d*8,a+d*2],21.8,36),'edelstahl',.2);p.add(raupe(Bahn([a-d*20,a,a+d*20]),12.5,21.6,.9),'edelstahl',.4)
    federn_an(p,w,w.l-4,(20.4,24.),(35,215))
    # Blechrahmen mit doppelter Nietreihe
    for za,zb,h in((zK-13,zK+5,1.5),):
        p.add(mantel(lambda k,z:ring(1,zK)*[1,1,0]*(1+(k-1)/50)+[0,0,z],[(1,za),(1+h,za+.5),(1+h,zb-.5),(1,zb)],M,a),'edelstahl',.04)
    for i in range(0,112,8):
        for z in(zK-9,zK+1):
            v=ring(1,zK)[i][:2];n=ring(1,zK)[(i+1)%112][:2]-ring(1,zK)[(i-1)%112][:2];n=unit(V3([n[1],-n[0],0]));p.add(rev([(2.1,0),(1.8,.7),(1,1.1),(0,1.2)],8).xf(M@aim(n),a+M@(V3([v[0],v[1],z])+n*1.4)),'schraube')
    # Carbonkappe: zieht sich in zwei Stufen zu, Stirnflaeche schraeg
    f=lambda k,z:ring(k,zK)*[1,1,0]+[0,0,z]
    p.add(mantel(f,[(.99,zK+4.6),(1.01,zK+5.2),(1.005,zK+16),(.93,L-14),(.86,L-3),(.835,L),(.70,L),(.685,L-1.4),(.68,L-9)],M,a),'carbon')
    g=mantel(f,[(.68,L-9),(.64,L-26)],M,a);p.add(g,'edelstahl',.15);p.add(cap(ccw(f(.64,0)[:,:2]),L-26,True,[circle(20.4,30)]).xf(M,a),'edelstahl',.12)
    dreh(p,a,M,[(20.4,L-27),(20.4,L-12),(20,L-11.2),(19.2,L-12),(19.,L-60)],'edelstahl',.35,36);dreh(p,a,M,[(19.2,L-60),(0,L-60)],'gummi')
    for x,y in((-24,-24),(24,-32)):p+=bolt(5,typ='inbus').xf(M,a+M@V3([x,y,L-26]))
    # Halter
    zz=92;R=float(np.interp(rad(70),t,(1-float(sstep(10,zK-10,zz)))*36.+float(sstep(10,zK-10,zz))*r1));c,n=punkt(a,M,R-.8,zz,70);q=c+n*32+d*2;k=ohr(p,c,q,d,'schwarz');strebe(p,q,k)
    rr_=lambda T,z:np.interp(np.mod(np.asarray(T)+math.pi,TAU)-math.pi,t,(1-float(sstep(10,zK-10,150)))*36.+float(sstep(10,zK-10,150))*r1)
    schild(p,a,M,46.,150,8,92,24,[('DELTA 125',13.,0.)],None,'dekorw',.0,ring=lambda T,z:np.array([np.interp((x+math.pi)%TAU-math.pi,t,(1-float(sstep(10,zK-10,zz_)))*36.+float(sstep(10,zK-10,zz_))*r1) for x,zz_ in zip(np.ravel(T),np.ravel(z)+0*np.ravel(T))]).reshape(np.shape(T)))
    abschluss(B,p,a+d*(L-8),d)
# ---------------------------------------------------------------- 3 kurzer runder Topf aus gebuerstetem Stahl mit Drahtgitter (Vorbild: MIVV MK3)
@teil('auspuff','ni_aus_billig','ninja')
def _(B):
    p=P();R,L=48.,226.;a,e,M,d,L=platz(R,L);w=zwischenrohr(p,a,d,21.4,22.,'edelstahl',lambda V:np.clip(.40-(np.linalg.norm(V-ENDE,axis=1))/170,0,.4))
    dreh(p,a,M,[(23,-20),(25.4,-19.6),(25.4,2)],'edelstahl',.1,40);dreh(p,a,M,fillet([(24,1),(31,1),(R-3,10),(R+.6,16),(R+.6,24),(R-.4,24.4)],[0,3,5,3,.5,0],10),'edelstahl',.05,64)
    dreh(p,a,M,[(R,z) for z in np.linspace(24,L-42,7)],'stahl',dict(b=.10,oel=0.),64)
    dreh(p,a,M,[(R-.4,L-42.4),(R+1.,L-42),(R+1.,L-34)],'gefraest',None,72);g,Z,t=taschen(R+1.,37.,L-34,L-4,6,.44,2.);p.add(mantel(g,Z,M,a),'gefraest')
    dreh(p,a,M,fillet([(37.,L-4),(35.,L),(33.4,L),(32.,L-1.6),(32.,L-10)],[0,1.5,.8,.8,0],8),'gefraest',None,72);innen(p,a,M,32.,L-60,L-9.8);gitterkuppel(p,a,M,32.6,L-8,9.,10,.85)
    for w_,z in((90,36),(210,36),(330,36),(30,L-48),(150,L-48),(270,L-48)):c,n=punkt(a,M,R,z,w_);p+=bolt(5,typ='inbus').xf(aim(n),c)
    # Flachhalter mit zwei Schrauben oben
    c,n=punkt(a,M,R,96,66);q=c+n*32+d*6
    for z in(82,112):c_,n_=punkt(a,M,R+2.4,z,66);p+=bolt(6,typ='inbus').xf(aim(n_),c_)
    k=ohr(p,c-n*.4,q,d,'edelstahl');strebe(p,q,k);schild(p,a,M,R,126,12,84,30,[('SPORT 125',12.,2.),('SLIP-ON',5.5,-9.)],None,'schwarz',.0)
    abschluss(B,p,a+d*(L+2),d)
# ---------------------------------------------------------------- 4 GP: schwarzer Koerper, dicker titanfarbener Auslass mit Waben (Vorbild: MIVV GP Pro schwarz)
@teil('auspuff','ni_aus_gp','ninja')
def _(B):
    p=P();R,L=45.,238.;a,e,M,d,L=platz(R,L);w=zwischenrohr(p,a,d,21.4,21.,'edelstahl',lambda V:np.clip(.45-(np.linalg.norm(V-ENDE,axis=1))/170,0,.45))
    dreh(p,a,M,[(21.4,-26),(25.6,-24),(25.6,-10),(30,0),(R-5,7),(R-1,13)],'titan',lambda V:np.clip(.55-np.abs((V-a)@d-8)/34,.10,.55),48);p.add(raupe(Bahn([a-d*20,a,a+d*40]),30.5,R-3.6,.8),'titan',.45)
    dreh(p,a,M,[(R-1.4,12),(R,13),(R,20)]+[(R,z) for z in np.linspace(40,L-24,6)]+[(R,L-13),(R-1.4,L-12)],'schwarz',dict(b=.05,oel=0.),64)
    dreh(p,a,M,[(R-1,L-13),(R-4.5,L-7),(39.6,L-3),(38.6,L+2),(38.6,L+44),(39.6,L+46),(39.6,L+49),(38.6,L+50),(36.6,L+50),(36.6,L+38)],'titan',lambda V:np.clip(.50-np.abs((V-a)@d-(L-4))/38,.08,.5),64);p.add(raupe(Bahn([a+d*(L-20),a+d*L,a+d*(L+20)]),16.5,40.2,.8),'titan',.5)
    innen(p,a,M,36.6,L-20,L+38.2,'titan');wabe(p,a,M,36.4,L+40,8.4,1.3,1.4,'schwarz');nietring(p,a,M,R,26,6,'schraube',2.6);nietring(p,a,M,R,L-24,6,'schraube',2.6)
    c,n=punkt(a,M,R-.6,96,68);q=c+n*34+d*4;k=ohr(p,c,q,d,'schwarz');strebe(p,q,k);schild(p,a,M,R,128,10,104,28,[('GP 125',17.,1.)],None,'dekorw',.0)
    abschluss(B,p,a+d*(L+52),d)

# ---------------------------------------------------------------- 5 Moto3-Rohr aus Titan mit Schelle (Vorbild: GPR M3 Titanium Natural, 100 mm rund)
@teil('auspuff','ni_aus_rund','ninja')
def _(B):
    p=P();R,L=49.,262.;a,e,M,d,L=platz(R,L);w=zwischenrohr(p,a,d,21.4,22.,'titan',lambda V:np.clip(1.-(np.linalg.norm(V-ENDE,axis=1))/150,.03,.95));bb=lambda V:np.clip(.42-((V-a)@d)/120,.02,.42)
    for s in(58,w.l*.55,w.l-30):schweif(p,w,s,21.7,'titan',.5)
    dreh(p,a,M,fillet([(22,-3),(30,-1),(R-7,1),(R-1,5),(R,10)],[0,2,4,3,0],10),'titan',.42,48)
    dreh(p,a,M,[(R,z) for z in np.linspace(10,L-14,8)],'titan',bb,72)
    dreh(p,a,M,fillet([(R,L-14),(R+1.6,L-13),(R+1.6,L-6),(R-3,L),(R-10,L),(R-16,L-9),(33,L-20)],[0,1.2,4,3,4,6,0],8),'edelstahl',.03,72);innen(p,a,M,33.,L-70,L-20,'edelstahl');gitterkuppel(p,a,M,33.2,L-24,6.,10,.8)
    nietring(p,a,M,R,17,6,'schraube',2.8);nietring(p,a,M,R,L-22,6,'schraube',2.8)
    # Bandschelle mit Gummi
    z=104;dreh(p,a,M,[(R-.2,z-15),(R+2.2,z-14.6),(R+2.2,z+14.6),(R-.2,z+15)],'gummi',None,64);dreh(p,a,M,[(R+2.1,z-11),(R+3.6,z-10.6),(R+3.6,z+10.6),(R+2.1,z+11)],'schwarz',None,64)
    c,n=punkt(a,M,R+3.4,z,68);q=c+n*24;t=unit(np.cross(d,n));t=t if t[0]>0 else -t
    for g in(-1,1):p.add(ext(ccw(fillet([(-11,-3),(11,-3),(11,22),(6,34),(-6,34),(-11,22)],[1,1,6,6,6,6],14,True)),-1.6,1.6,.6,[circle(4.4,14,(0,24))],k=1).xf(np.stack([d,n,np.cross(d,n)],1),c+t*g*4.),'schwarz')
    strebe(p,q+t*6.2,t);schild(p,a,M,R,178,10,88,34,[('M 125',17.,3.),('TITANIUM',6.,-11.)],'schwarz','dekorw',.9)
    abschluss(B,p,a+d*(L+2),d)
# ---------------------------------------------------------------- 6 grosser ovaler Topf, schwarz, schraege Endkappe (Vorbild: GPR Furore Nero, 90 x 120 mm)
@teil('auspuff','ni_aus_oval','ninja')
def _(B):
    p=P();L=330.;a,e,M,d,L=platz(45.,L,150.);w=zwischenrohr(p,a,d,21.4,21.4,'edelstahl',lambda V:np.clip(.42-(np.linalg.norm(V-ENDE,axis=1))/170,0,.42));T=np.arange(80)*TAU/80
    ov=lambda k,z,da=0.:np.stack([(45+da)*k*np.sign(np.cos(T))*np.abs(np.cos(T))**.9,(60+da)*k*np.sign(np.sin(T))*np.abs(np.sin(T))**.9,np.full(80,z)],1)
    zK=L-92;p.add(mantel(ov,[(.46,0),(.90,0),(.985,3),(1.0,9)]+[(1.,z) for z in np.linspace(30,zK,7)],M,a),'schwarz',dict(b=.05,oel=0.))
    for z in(7,zK-2):p.add(mantel(lambda k,zz:ov(1,zz,k-1),[(1.0,z-4),(1.9,z-3.4),(1.9,z+3.4),(1.0,z+4)],M,a),'schwarz')
    # Endkappe: schraeg abgeschnitten, unten laenger
    def kap(k,u,da=0.):
        q=ov(k,0,da);y=q[:,1];q[:,2]=zK+u*(L-zK-26+26*(-y/60.));return q
    p.add(mantel(lambda k,z:kap(k,z),[(1.012,.0),(1.012,.06),(.99,.4),(.90,.93),(.86,.99),(.80,1.0),(.70,.985),(.66,.93)],M,a),'schwarz',dict(b=.05,oel=0.))
    p.add(mantel(lambda k,z:kap(k,z),[(.66,.93),(.58,.30)],M,a),'gefraest');q=kap(.58,.30);g=cap(ccw(q[:,:2]),0.,True,[circle(20.6,30,(0,-6))]);V=g.V.copy();V[:,2]=zK+.30*(L-zK-26-26*V[:,1]/60);p.add(Geo(V@M.T+a,g.T),'gefraest')
    o=a+M@V3([0,-6.,0]);dreh(p,o,M,[(20.8,zK+4),(20.8,zK+42),(20.2,zK+43),(19.,zK+42),(19.,zK-30)],'edelstahl',.3,36);dreh(p,o,M,[(19.,zK-30),(0,zK-30)],'gummi')
    for w_ in(-52,-8,8,52,128,172,188,232):
        k=int(round(w_/360*80))%80
        for z in(7,zK-2):v=ov(1,z,1.4)[k];n=unit(V3([ov(1,0)[(k+1)%80][1]-ov(1,0)[k-1][1],-(ov(1,0)[(k+1)%80][0]-ov(1,0)[k-1][0]),0]));p.add(rev([(2.8,0),(2.4,1.),(1.2,1.5),(0,1.6)],10).xf(M@aim(n),a+M@v),'schraube')
    federn_an(p,w,w.l-2,(21.6,30.),(20,200),30.)
    z=112;p.add(mantel(lambda k,zz:ov(1,zz,k-1),[(1.0,z-13),(2.6,z-12.6),(2.6,z+12.6),(1.0,z+13)],M,a),'gummi');p.add(mantel(lambda k,zz:ov(1,zz,k-1),[(3.4,z-9),(4.6,z-8.6),(4.6,z+8.6),(3.4,z+9)],M,a),'edelstahl',.03)
    c=a+M@V3([13.,60.5,z]);n=unit(M@V3([.12,1,0]));t=unit(np.cross(d,n));t=t if t[0]>0 else -t;q=c+n*22
    for g in(-1,1):p.add(ext(ccw(fillet([(-9,-3),(9,-3),(9,20),(5,31),(-5,31),(-9,20)],[1,1,5,5,5,5],14,True)),-1.6,1.6,.6,[circle(4.4,14,(0,22))],k=1).xf(np.stack([d,n,np.cross(d,n)],1),c+t*g*4.),'edelstahl',.03)
    strebe(p,q+t*6.2,t);rr_=lambda t_,z_:1./np.sqrt((np.cos(t_)/45)**2+(np.sin(t_)/60)**2)
    schild(p,a,M,46.,176,6,82,34,[('FURIA',17.,3.),('OVAL 125',6.,-11.)],'gefraest','schwarz',1.,ring=lambda t_,z_:rr_(t_,z_)*1.006)
    abschluss(B,p,o+d*(zK+60),d)
# ---------------------------------------------------------------- 7 langer Titantopf, sechs weiche Kanten, silberne Kappe (Vorbild: Akrapovic S-K2SO8-CUBT)
@teil('auspuff','ni_aus_akra','ninja',farbe=['#c1121a',0.,.35])
def _(B):
    p=P();L=300.;a,e,M,d,L=platz(48.,L,152.);w=zwischenrohr(p,a,d,21.4,20.4,'titan',lambda V:np.clip(.55-(np.linalg.norm(V-ENDE,axis=1))/150,.02,.55));N=96;T=np.arange(N)*TAU/N;hx=1/np.cos((np.mod(T+math.pi/6,TAU/6)-TAU/12)*.80);hx=hx/hx.max();hx=.5*hx+.5*np.convolve(np.r_[hx[-3:],hx,hx[:3]],np.ones(7)/7,'valid')
    zK=L-46;R0,R1=36.,51.;rf=lambda z:R0+(R1-R0)*np.clip((z-4)/(zK-4),0,1)
    def ring(k,z):u=float(np.clip(z/120,0,1));r=rf(z)*(1-u+u*hx*1.02);return np.stack([r*k*np.cos(T),r*k*np.sin(T),np.full(N,z)],1)
    dreh(p,a,M,fillet([(20,-2),(27,-1),(R0-2,1),(R0,5)],[0,2,3,0],10),'titan',.32,48);p.add(raupe(Bahn([a-d*20,a,a+d*20]),18.6,21.2,.9),'titan',.55)
    p.add(mantel(ring,[(1,5)]+[(1,z) for z in np.linspace(24,zK,10)],M,a),'titan',lambda V:np.clip(.20-((V-a)@d)/160,.0,.2))
    p.add(mantel(ring,[(.99,zK-.6),(1.022,zK),(1.022,zK+6)],M,a),'gefraest')
    # Kappe: gezogener Konus mit Pressungen
    q=lambda k,z:(lambda u:np.stack([((1-u)*ring(1.022,zK)[:,0]+u*38*np.cos(T))*k,((1-u)*ring(1.022,zK)[:,1]+u*38*np.sin(T))*k,np.full(N,z)],1))(float(np.clip((z-zK-6)/(L-zK-10),0,1))**1.25)
    i=np.mod(T/(TAU/6)+.5,1)-.5;de=(np.abs(i)<.20)
    def kapp(k,z):v=q(k,z);t=1.8 if zK+11<z<L-12 else 0.;s=1-t/np.hypot(v[:,0],v[:,1]);v[:,:2]*=np.where(de,s,1.)[:,None];return v
    p.add(mantel(kapp,[(1,zK+6),(1,zK+10.6),(1,zK+12),(1,zK+20),(1,L-13),(1,L-11.6),(1,L-4)],M,a),'gefraest');dreh(p,a,M,fillet([(38,L-4),(37,L),(34.4,L),(33.,L-2),(33.,L-14)],[0,2,1.4,1,0],8),'gefraest',None,64);innen(p,a,M,33.,L-96,L-13.6,'grauguss');dreh(p,a,M,[(33,L-40),(24,L-60)],'edelstahl',.4,48)
    for k in range(6):
        w_=60*k+30;c,n=punkt(a,M,float(np.linalg.norm(ring(1,zK-7)[int(round(w_/360*N))%N][:2])),zK-7,w_);p.add(rev([(2.8,0),(2.4,1.),(1.2,1.5),(0,1.6)],10).xf(aim(n),c),'schraube');c,n=punkt(a,M,float(np.linalg.norm(ring(1,16)[int(round(w_/360*N))%N][:2])),16,w_);p.add(rev([(2.4,0),(2,.9),(1,1.3),(0,1.4)],10).xf(aim(n),c),'schraube')
    zz=108;Rz=float(np.linalg.norm(ring(1,zz)[int(68/360*N)][:2]));c,n=punkt(a,M,Rz-.6,zz,68);k_=ohr(p,c,c+n*33+d*2,d,'titan');strebe(p,c+n*33+d*2,k_)
    rr_=lambda t_,z_:np.array([np.interp(x%TAU,np.r_[T,TAU],np.r_[np.linalg.norm(ring(1,zz_)[:,:2],axis=1),np.linalg.norm(ring(1,zz_)[0][:2])]) for x,zz_ in zip(np.ravel(t_),np.ravel(z_))]).reshape(np.shape(t_))
    schild(p,a,M,49.,184,6,52,50,[('TITAN',10.,8.),('SLIP-ON',6.,-8.)],'rot','schwarz',.35,ring=rr_)
    abschluss(B,p,a+d*(L+2),d)
# ---------------------------------------------------------------- 8 zwei Rohre uebereinander, schwarz mit schraegen Alukappen (Vorbild: IXIL L3X Hyperlow)
@teil('auspuff','ni_aus_doppel','ninja')
def _(B):
    p=P();L=262.;R=31.;a,e,M,d,L=platz(R,L,154.,-6.);w=zwischenrohr(p,a,d,21.4,23.,'schwarz',dict(b=.25,oel=0.));mit=[]
    # Sammler: aus einem Rohr werden zwei
    T=np.arange(56)*TAU/56
    def acht(u,z,k=1.):
        """Querschnitt: Kreis (u=0) bis zwei Rohre uebereinander (u=1) als Langform"""
        h=u*33.;r=23.+(R-23.)*u;x=r*np.cos(T);y=r*np.sin(T)+np.sign(np.sin(T))*h;return np.stack([x*k,y*k,np.full(56,z)],1)
    p.add(mantel(lambda k,z:acht(float(sstep(0,1,k)),z),[(.001,-24)]+[(float(u),float(-22+78*u)) for u in np.linspace(.08,1,10)],M,a),'schwarz',dict(b=.05,oel=0.));p.add(raupe(Bahn([a-d*60,a-d*24,a+d*20]),36.5,23.,.9),'schwarz',.2)
    q=acht(1.,55.8);g=cap(ccw(q[:,:2]),56.,True);p.add(g.xf(M,a),'schwarz')
    for g_ in(1,-1):
        o=a+M@V3([0,g_*33.,0]);z0,z1=(40.,L-4) if g_>0 else (40.,L-30);zK=z1-52
        dreh(p,o,M,[(R-.6,z0),(R,z0+4)]+[(R,z) for z in np.linspace(z0+20,zK,5)],'schwarz',dict(b=.05,oel=0.),48)
        # Alukappe, schraeg abgeschnitten (unten kuerzer)
        TT=np.arange(48)*TAU/48;f=lambda k,z,s=0.:np.stack([R*k*np.cos(TT),R*k*np.sin(TT),z+s*np.sin(TT)*18.],1)
        p.add(mantel(lambda k,z:f(k,z,0. if z<=zK+4 else (z-zK-4)/(z1-zK-4)),[(1.0,zK-1),(1.045,zK-.4),(1.045,zK+4),(1.03,zK+20),(.99,z1-4),(.965,z1-.6),(.90,z1),(.84,z1-1.6),(.82,z1-7)],M,o),'gefraest')
        p.add(mantel(lambda k,z:f(k,z,(z-zK+60)/(z1-zK+53)*1.),[(.82,z1-7),(.80,zK-60)],M,o),'alu');dreh(p,o,M,[(R*.80,zK-56),(0,zK-56)],'gummi')
        for w_ in(20,-60,150):c,n=punkt(o,M,R*1.0,zK-9,w_);p+=bolt(5,typ='inbus').xf(aim(n),c)
    for z in(80,150):p.add(ext(rrect(46,30,3),0,2.4,.6,k=1).xf(np.stack([M[:,1],d,M[:,0]],1),a+M@V3([R-9.,0,z])),'schwarz')
    o=a+M@V3([0,33.,0]);c,n=punkt(o,M,R-.6,100,66);q=c+n*46+d*2;k=ohr(p,c,q,d,'schwarz');strebe(p,q,k)
    schild(p,o,M,R,122,6,84,20,[('DUAL 125',11.,0.)],None,'dekorw',.0)
    abschluss(B,p,a+d*(L-10),d)
# ---------------------------------------------------------------- 9 kurzer dicker Carbonstummel (Vorbild: SP Engineering Carbon Stubby Big Bore)
@teil('auspuff','ni_aus_stummel','ninja')
def _(B):
    p=P();R,L=45.,158.;a,e,M,d,L=platz(R,L,151.,14.);w=zwischenrohr(p,a,d,21.4,23.,'edelstahl',lambda V:np.clip(.50-(np.linalg.norm(V-ENDE,axis=1))/170,.02,.5));schweif(p,w,62,21.8,'edelstahl',.4)
    dreh(p,a,M,fillet([(23,-8),(27,-7),(27,0),(R-3,4),(R+1.2,9),(R+1.2,18),(R,18.4)],[0,1,2,4,2,.4,0],10),'gefraest',None,64)
    dreh(p,a,M,[(R,z) for z in np.linspace(18,L-18,5)],'carbon',None,64);dreh(p,a,M,fillet([(R,L-18.4),(R+1.2,L-18),(R+1.2,L-8),(R-4,L),(35,L),(33.4,L-1.6),(33.4,L-10)],[0,.4,5,2,1,1,0],10),'gefraest',None,64)
    innen(p,a,M,33.4,L-96,L-9.8,'edelstahl');nietring(p,a,M,R+1.2,13,8,'schraube',2.4);nietring(p,a,M,R+1.2,L-13,8,'schraube',2.4)
    z=62;dreh(p,a,M,[(R-.2,z-12),(R+1.6,z-11.6),(R+1.6,z+11.6),(R-.2,z+12)],'gummi',None,64);dreh(p,a,M,[(R+1.5,z-8),(R+2.8,z-7.6),(R+2.8,z+7.6),(R+1.5,z+8)],'edelstahl',.03,64)
    c,n=punkt(a,M,R+2.6,z,68);q=c+n*40;t=unit(np.cross(d,n));t=t if t[0]>0 else -t
    for g in(-1,1):p.add(ext(ccw(fillet([(-8,-3),(8,-3),(8,38),(5,49),(-5,49),(-8,38)],[1,1,5,5,5,5],14,True)),-1.5,1.5,.6,[circle(4.4,14,(0,40))],k=1).xf(np.stack([d,n,np.cross(d,n)],1),c+t*g*4.),'edelstahl',.03)
    strebe(p,q+t*6.1,t);schild(p,a,M,R,106,6,62,20,[('STUBBY',11.,0.)],None,'dekorw',.0)
    abschluss(B,p,a+d*(L+2),d)

# ---------------------------------------------------------------- 10 Titan-Rennanlage: blau angelaufenes Rohr aus Segmenten, dreikantiger Titankoerper, Carbonkappe
@teil('auspuff','ni_aus_titan','ninja')
def _(B):
    p=P();L=292.;a,e,M,d,L=platz(51.,L,151.);bl=lambda V:np.clip(1.-(np.linalg.norm(V-ENDE,axis=1))/190.+.10*np.sin(np.linalg.norm(V-ENDE,axis=1)/9.),.04,1.);w=zwischenrohr(p,a,d,22.4,24.5,'titan',bl)
    for s in np.linspace(58,w.l-26,5):schweif(p,w,float(s),float(22.4+2.1*sstep(46,w.l-10,s)),'titan',lambda V:np.clip(bl(V)+.15,0,1),.8)
    N=96;T=np.arange(N)*TAU/N;K3=lambda k,z:np.stack([k*(51+4.5*np.cos(3*T))*np.cos(T),k*(47+4.*np.cos(3*T))*np.sin(T),np.full(N,z)],1);zK=L-62;f=lambda z:.60+.40*float(sstep(0,88,z))
    g_=lambda z:float(sstep(-2,46,z))
    p.add(mantel(lambda k,z:(1-g_(z))*np.stack([26*np.cos(T),26*np.sin(T),0*T],1)+g_(z)*K3(f(z),0.)+[0,0,z],[(1,-3),(1,2),(1,8),(1,16),(1,26),(1,38),(1,52),(1,68),(1,86)]+[(1,z) for z in np.linspace(108,zK,6)],M,a),'titan',lambda V:np.clip(.62-((V-a)@d)/120,.02,.62))
    p.add(raupe(Bahn([a-d*20,a,a+d*20]),18.5,25.8,1.),'titan',.8)
    p.add(mantel(K3,[(.995,zK-.5),(1.026,zK),(1.032,zK+14),(1.02,L-26),(.95,L-9),(.86,L-1.6),(.82,L),(.70,L),(.68,L-1.6),(.675,L-9)],M,a),'carbon')
    p.add(mantel(K3,[(.675,L-9),(.64,L-24)],M,a),'titan',.05);q=K3(.64,0)[:,:2];p.add(cap(ccw(q),L-24,True,[circle(25.4,36)]).xf(M,a),'titan',.05)
    dreh(p,a,M,[(25.6,L-25),(25.6,L-6),(25,L-5),(23.8,L-6),(23.8,L-80)],'titan',lambda V:np.clip(((V-a)@d-L+40)/60,.05,.5),40);dreh(p,a,M,[(23.8,L-80),(0,L-80)],'gummi')
    for z in(zK-7,98):
        r=K3(1.,z)
        for i in range(0,N,8):n=r[(i+1)%N][:2]-r[i-1][:2];n=unit(V3([n[1],-n[0],0]));p.add(rev([(2.3,-.4),(2.,.7),(1.1,1.1),(0,1.2)],8).xf(M@aim(n),a+M@r[i]),'schraube')
    zz=112;i=int(68/360*N);c=a+M@K3(1.,zz)[i];n=M@V3([math.cos(rad(68)),math.sin(rad(68)),0]);q=c+n*33+d*2;k=ohr(p,c-n*.8,q,d,'titan');strebe(p,q,k,'carbon')
    rr_=lambda t_,z_:1./np.sqrt((np.cos(t_)/(51+4.5*np.cos(3*t_)))**2+(np.sin(t_)/(47+4.*np.cos(3*t_)))**2)
    schild(p,a,M,52.,168,4,104,30,[('TITAN 125',15.,3.),('FULL SYSTEM',5.5,-11.)],None,'schwarz',.0,ring=rr_)
    abschluss(B,p,a+d*(L+1),d)
# ================================================================ Kruemmer: Verlauf wie Serie, ohne Kasten unter dem Motor
KRP=[(0,172,541),(0,216,541),(0,248,524),(1,252,470),(4,224,378),(12,190,290),(32,142,243),(52,60,231),(62,-50,231),(72,-122,232),(98,-192,235),(134,-262,250),(156,-313,284)]
def kruemmer_neu(B,r,m,farbe,naehte,nm=None,flansch='gefraest'):
    b=Bahn(KRP,glatt=9);L=b.l;p=P();h=lambda V:farbe(b.weg(V))
    p.add(tube(V3([b.p(s) for s in np.r_[np.linspace(7,L-36,78)]]),[r]*78,28,caps=None,exakt=True),m,h);p.add(tube(V3([b.p(s) for s in(L-37,L-34,L-3)]),[r,21.0,21.0],28,caps=None,exakt=True),m,h)
    for s in naehte:p.add(raupe(b,s,r,.85),m,lambda V:np.clip(h(V)+.18,0,1))
    p.add(raupe(b,L-36,r+.6,.9),m,h);M_,o=b.M(L-1),b.p(L);ri=r-1.1;p.add(rev(fillet([(ri,-5),(ri,.6),(19.8,1.2),(20.8,1.2),(21.3,.4),(21.3,-5)],.3,20),32).flip().xf(M_,o),m,.15)
    q=tube([b.p(s) for s in np.linspace(L-120,L-1.2,9)],ri,20,caps=None);p.add(q.flip(),'kasten',dict(oel=1.));p.add(rev([(ri+.2,0),(0,0)],20).xf(b.M(L-118),b.p(L-118)),'kasten',dict(oel=1.))
    # Bund am Flansch des Zylinderkopfs (Flansch und Muttern gehoeren zum Motor)
    p.add(rev([(r-.4,13.2),(r+2.6,13.2),(r+3.4,14.),(r+3.4,17.4),(r+2.6,18.4),(r-.2,20.4)],28).xf(b.M(16),b.p(0)+b.M(16)@V3([0,0,0])),m,.4)
    # Lambdasonde im Rohr
    s=float(b.weg(V3([[52.,30.,231.]]))[0]);u,n=b.lage(s,118,r);p.add(rev([(0,-3),(9.5,-3),(9.5,6),(8,7.4),(8,17),(5.4,20),(5.,30),(0,30)],18).xf(aim(n),u),'stahl');p.add(tube(spline([u+n*28,u+n*42,V3([32,52,284]),V3([44,-10,282])],14),2.6,8),'gummi')
    c=b.p(float(b.weg(V3([[66.,-86.,231.]]))[0]));p.add(tube([c+V3([2,0,r-4]),c+V3([4,4,60])],6,10),'stahl')
    # Abzweig fuer den Halter: Lasche am hinteren Bogen
    B.an('frame',p,ang=34);return b
@teil('kruemmer','ni_krm_sport','ninja')
def _(B):
    """blanker Edelstahl ohne Katalysator, vorn am Kopf goldgelb angelaufen (Vorbild: MIVV-Rohr ohne Kat, Arrow 71711MI)"""
    kruemmer_neu(B,18.2,'edelstahl',lambda s:np.clip(.62-s/300.,.0,.62),(118,300,470,690))
@teil('kruemmer','ni_krm_renn','ninja')
def _(B):
    """dickes Titanrohr aus geschweissten Segmenten, vorn tiefblau, unten golden"""
    kruemmer_neu(B,19.6,'titan',lambda s:np.clip(.98-s/520.+.06*np.sin(s/17.),.03,1.),(62,92,122,152,196,250,300,346,420,560,690,730,764),flansch='gefraest')
# ================================================================ Lenker: die Serienstummel sind ein eigener Knoten (teile_zub_trennen.py) und verschwinden; Schalter, Hebelboecke und Zuege wandern mit
import moped_ninja as NI
import teile_zub_lib as Z_
KL,TE=NI.KLEID,NI.TECH
def _sst(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def zieh(p,d,z0=790.,z1=925.):
    """Zuege: oben um d versetzt, unten fest"""
    q=P()
    for g,m,k in p.it:V=g.V+_sst(z0,z1,g.V[:,2])[:,None]*V3(d);q.it.append((Geo(V,g.T),m,k))
    return q
def lenker_neu(B,d,klemme,farbe_rohr):
    """d = Versatz des Griffs (rechts, mm). klemme(rechte Seite) -> P in Fahrzeugkoordinaten"""
    d=V3(d,float);l=d*[-1,1,1];sch=(KL.bock(True)+KL.schalter_r()).xf(t=d)+(KL.bock(False).mir()+KL.schalter_l().mir()+KL.kupplungsteil().mir()).xf(t=l)
    ro=P((tube([KL.GI-KL.GR*150+d,KL.GI-KL.GR*20+d,KL.GI+KL.GR*98+d],11,22),farbe_rohr,None));ro.add(rev([(0,0),(9,0),(10.4,1.2),(10.4,6),(0,6)],24).xf(aim(KL.GR),KL.GI-KL.GR*155+d),farbe_rohr)
    B.an('steer',sch,'__schalter');B.an('steer',(ro+klemme()).both());B.an('steer',zieh(TE.zuege(),(0,d[1],d[2])),'__zuege')
    for s,g in(('l',-1),('r',1)):
        v=d*[g,1,1]
        for m in('ik_hand_','anb_griff_'):
            n=B.M[m+s] if m+s in B.M else None
            if n is not None:B._kette('steer');B.N.append(Z_.Node(m+s+'__'+B.t['id'],'steer',n.o+v,n.R))
def ring(u0,u1,R,b=9.,r=18.7):
    """Klemmring um das Standrohr rechts zwischen den Hoehen u0..u1 (entlang der Gabel ab Lenkkopf), Schlitz hinten mit zwei Schrauben"""
    F0=NI.ST+NI.FF*33.4+V3([89,0,0]);M=NI.FR;p=P();o=[(R*math.cos(t),R*math.sin(t)) for t in np.radians(np.linspace(-90+9,270-9,56))];o+=[(-4,-R-13),(-1.4,-R-13),(-1.4,-r)] if 0 else []
    p.add(rev([(r,u0),(R-1.2,u0),(R,u0+1.2),(R,u1-1.2),(R-1.2,u1),(r,u1)],56).xf(M,F0),'rot')
    for g in(-1,1):p.add(ext(rrect(b,19,2.4),u0+1,u1-1,1.2,k=2).xf(M,F0+M@V3([g*(b/2+1.2),-R-5,0])),'rot')
    for h in((u0*.72+u1*.28),(u0*.28+u1*.72)):p+=bolt(6,typ='inbus').xf(aim((1,0,0)),F0+M@V3([b+1.4,-R-7,h]))
    return p,F0
@teil('lenker','ni_len_race','ninja',farbe=['#b01216',.75,.28],farben=dict(ni_len_race_blau=['#1445b8',.75,.28]))
def _(B):
    """tiefe Rennstummel: gefraester Klemmring direkt auf der Gabelbruecke, kurzer Arm, Rohr einzeln geklemmt (Vorbild: verstellbare Clip-ons, 22er Rohr)"""
    d=V3([0,6,-26.])
    def k():
        p,F0=ring(6.,31.,26.5);m=KL.GI-KL.GR*116+d;c=F0+NI.FU*19
        p.add(sdf_geo(lambda x,y,z:smax(smin(smin(s_cap(x,y,z,c+V3([6,16,0]),m,12.5,13.5),s_cyl(x,y,z,m-KL.GR*17,m+KL.GR*17,18.,2.),7),1e3+0*x,1.),-s_cyl(x,y,z,c-NI.FU*60,c+NI.FU*60,19.,.5),1.2),(60,330,850),(160,440,960),2.4,tris=1500),'rot')
        for g in(-9,9):p+=bolt(6,typ='inbus').xf(aim(KL.GF_),m+KL.GR*g+KL.GF_*17.4+KL.GU*0)
        return p
    lenker_neu(B,d,k,'gefraest')
@teil('lenker','ni_len_hoch','ninja')
def _(B):
    """hohe Stummel: Klemmring, Turm mit Skala und Langloch, Rohr sitzt auf einem Schlitten (Vorbild: verstellbare hohe Lenkerstummel)"""
    d=V3([0,-10,28.])
    def k():
        p,F0=ring(6.,29.,26.5);p=p.re(rot='schwarz');m=KL.GI-KL.GR*118+d;c=F0+NI.FU*18+V3([4,17,0])
        p.add(sdf_geo(lambda x,y,z:smax(smin(smin(s_cap(x,y,z,c,m-V3([0,0,20]),12.5,12.5),s_box(x,y,z,m-V3([0,0,16]),(15,13,20),3.),6),1e3+0*x,1.),-s_cyl(x,y,z,F0,F0+NI.FU*60,19.,.5),1.2),(60,310,860),(160,440,1010),2.4,tris=1500),'schwarz')
        p.add(rev([(11.3,-18),(17,-18),(18,-17),(18,17),(17,18),(11.3,18)],44).xf(aim(KL.GR),m),'gefraest')
        for i in range(6):p.add(ext(rrect(8 if i%2 else 12,1.1,.3),0,.5,.1,k=1).xf(aim((0,-1,0),(0,0,1)),m+V3([0,-13.2,-34+i*5])),'dekorw')
        for g in(-9,9):p+=bolt(6,typ='inbus').xf(aim(KL.GU),m+KL.GR*g+KL.GU*17.6)
        return p
    lenker_neu(B,d,k,'gefraest')
# ================================================================ Kuehler: der Serienkuehler (eigener Knoten) verschwindet oder bleibt hinter dem Gitter
@teil('kuehlung','ni_kue_gross','ninja')
def _(B):
    """Alu-Kuehler mit doppelt dickem Netz: polierte, geschweisste Kaesten, Halter an den Punkten der Serie, dicker Deckel"""
    T=TE;M,KD,H=T.KM,T.KD,T.KL;q=lambda a,b,c:T.KC+M@V3([a,b,c]);p=P();V,HI=36.,-13.;mi=(V+HI)/2
    p.add(ext(rrect(196,H-10,2),HI+2,V-2,.6,k=1).xf(M,T.KC),'kasten');n=61;v=np.linspace(-H/2+8,H/2-8,n)
    for c,s in((V-1.4,1),(HI+1.4,-1)):
        zz=c+s*1.6*(np.arange(n)%2)
        g=grid(np.stack([np.stack([np.full(n,x),v,zz],1) for x in(-97,97)]));w=g.V[g.T];k=np.cross(w[:,1]-w[:,0],w[:,2]-w[:,0])[:,2].sum();p.add((g if k*s>0 else g.flip()).xf(M,T.KC),'stahl')
    for i in range(15):b=-H/2+11+i*(H-22)/14;p.add(ext(rrect(196,3.,1.2,45),HI-1.4,V+1.6,.6,k=1).xf(M,q(0,b,0)),'gabelalu')
    for s in(1,-1):
        p.add(ext(rrect(25,H+10,8),HI-6,V+6,3.4,k=2).xf(M,q(s*108.5,0,0)),'gefraest')
        for c in(HI-6,V+6):                                                      # Schweissnaht rund um den Kasten
            o=rrect(27.4,H+12.4,9);o=np.c_[o,np.full(len(o),c-(3.2 if c>0 else -3.2))];o=np.r_[o,o[:1]];p.add(tube((M@o.T).T+q(s*108.5,0,0),1.1,6),'edelstahl',.25)
    for b in(-1,1):p.add(ext(rrect(196,8,2),HI-2,V+3,1,k=1).xf(M,q(0,b*(H/2-3),0)),'gefraest')
    p.add(ext(rrect(150,122,18),-37,HI,3,k=1).xf(M,T.KC),'plastik');p.add(ext(circle(33,30),-51,-36,2,k=1).xf(M,T.KC),'plastik')
    a=q(96,H/2+2,0);p.add(tube([a,a+KD*17],13,22),'gefraest');p.add(rev(fillet([(0,0),(18.5,0),(19.5,2),(19.5,9),(15,12),(0,12)],1,40),26).xf(aim(KD),a+KD*15),'rot' if 0 else 'gefraest')
    for i in range(12):t=TAU*i/12;p.add(rev([(0,0),(1.7,0),(1.7,7),(0,7)],6).xf(aim(KD),a+KD*17+M[:,0]*19.4*math.cos(t)+M[:,2]*19.4*math.sin(t)),'gefraest')
    for s in(1,-1):
        o=V3([s*108,363,690]);p.add(tube([q(s*108,H/2+3,0),o],7,12),'gefraest');p.add(rev([(4,-7),(11,-7),(12,-5),(12,5),(11,7),(4,7)],20).xf(AX,o),'gummi');p.add(tube([o,V3([s*92,322,701])],7,12),'schwarz')
        b=V3([s*110,280,498]);p.add(tube([q(s*108,-H/2-3,0),b],6,12),'gefraest');p.add(rev([(0,-6),(10,-6),(11,-4),(11,4),(10,6),(0,6)],20).xf(AX,b),'gummi');p+=bolt(8,typ='hex').xf(aim((s,0,0)),(s*116,280,498))
        p.add(sweep([b,V3([s*102,232,452]),V3([s*100,214,440])],rrect(5,16,1.6,30),up=(1,0,0)),'schwarz')
    B.an('frame',p)
@teil('kuehlung','ni_kue_gitter','ninja',farbe=['#111113',.3,.42],mit=['kuehlung__stock'])
def _(B):
    """Schutzgitter mit Waben, 1,5 mm Alu schwarz, vier Schrauben auf den Kuehlerkaesten (Vorbild: Kuehlerschutz von R&G und Evotech)"""
    T=TE;M,H=T.KM,T.KL;w,s=13.2,2.3;r=(w-s)/2/math.cos(math.pi/6);L=[];b,h=226.,H-4
    for j in range(-8,9):
        for i in range(-10,11):
            c=(i*w+(w/2 if j%2 else 0),j*w*.866)
            if abs(c[0])<b/2-15 and abs(c[1])<h/2-9.5:L.append([(c[0]+r*math.cos(rad(60*k+30)),c[1]+r*math.sin(rad(60*k+30))) for k in range(6)])
    o=fillet([(-b/2,-h/2),(b/2,-h/2),(b/2,h/2),(-b/2,h/2)],13,20,True);z=33.;p=P((ext(ccw(o),z,z+1.6,.4,L,k=1).xf(M,T.KC),'rot',None));q=np.c_[inset(ccw(o),1.2),np.full(len(o),z+.8)];q=np.r_[q,q[:1]];p.add(tube((M@q.T).T+T.KC,2.2,8),'rot')
    for x in(-1,1):
        for y in(-1,1):
            c=T.KC+M@V3([x*106,y*(h/2-14),0]);p.add(rev([(3,24),(6.5,24),(6.5,z),(3,z)],16).xf(M,c),'gummi');p+=bolt(6,typ='inbus').xf(M,c+M[:,2]*(z+1.7))
    B.an('frame',p)
# ================================================================ Kette und Kettenrad
import moped_ninja_rad as NR_
def nkette(z):
    """428er Kette, passend abgelaengt: oben ueber das Schleifstueck der Schwinge, unten mit Durchhang (Glieder wie Serie)"""
    from moped_kit import resample
    A=V3([-665.,300.]);C=V3([-70.,398.]);R=12.7/(2*math.sin(math.pi/z));r=32.6;pa=lambda c,q,t:c+q*V3([math.cos(t),math.sin(t)]);d=C-A;l=np.linalg.norm(d);w=math.atan2(d[1],d[0])
    be=math.acos((R-r)/l);G=V3([-196.,425.5]);o1,o2=pa(A,R,w+be),pa(C,r,w+be);h=o1+(o2-o1)*((G[0]-o1[0])/(o2[0]-o1[0]))
    if h[1]<G[1]:                                                                # Kette liegt auf dem Schleifstueck auf
        e=G-A;le=np.linalg.norm(e);wg=math.atan2(e[1],e[0]);a1=wg+math.acos(R/le);o1=pa(A,R,a1);t=np.linspace(0,1,30)[:,None];oben=np.r_[o1+(G-o1)*t+V3([0,-1.2])*np.sin(t*np.pi),(G+(o2-G)*np.linspace(0,1,12)[1:,None])]
    else:a1=w+be;t=np.linspace(0,1,40)[:,None];oben=o1+(o2-o1)*t+V3([0,-2.])*np.sin(t*np.pi)
    u1,u2=pa(A,R,w-be),pa(C,r,w-be);t=np.linspace(0,1,40)[:,None];a=np.linspace(w+be,w-be,14)[1:-1];b=np.linspace(w-be,a1-TAU,60)[1:-1]
    c=np.concatenate([oben,np.stack([C[0]+r*np.cos(a),C[1]+r*np.sin(a)],1),u2+(u1-u2)*t+V3([0,-14.])*np.sin(t*np.pi),np.stack([A[0]+R*np.cos(b),A[1]+R*np.sin(b)],1)]);L=np.linalg.norm(np.diff(np.r_[c,c[:1]],axis=0),axis=1).sum();c=resample(c,2*int(round(L/25.4)),True)
    n=len(c);g=[];S=[];au=ext(NR_._lasche(5.9),0,1.5,0);inn=ext(NR_._lasche(5.6),0,1.4,0)
    for i in range(n):
        q=c[i];f=c[(i+1)%n];m=(q+f)/2;e=unit(f-q);M=np.stack([[0,e[0],e[1]],[0,-e[1],e[0]],[1.,0,0]],1);k=au if i%2 else inn;x=7.2 if i%2 else 5.4
        g+=[k.xf(M,(-89+x,m[0],m[1])),k.xf(M,(-89-x-1.5,m[0],m[1])),rev([(4.2,-5.3),(4.2,5.3)],5).xf(M,(-89.,q[0],q[1]))];S.append(rev([(0,-9.5),(2.1,-8.6)],-6).xf(M,(-89.,q[0],q[1])))
    j=lambda L_:Geo(np.concatenate([x.V for x in L_]),np.concatenate([x.T+o for x,o in zip(L_,np.cumsum([0]+[len(x.V) for x in L_[:-1]]))]));return P((j(g),'kette',.15),(j(S),'stahl',.05))
def nkrad(z,m,stil):
    """Kettenrad 428 mit z Zaehnen auf dem Sechsloch-Kranz der Nabe (Lochkreis 122): Stahl mit runden Taschen oder Alu mit gefraesten Dreiecken"""
    R=12.7/(2*math.sin(math.pi/z));o=[]
    for i in range(z):
        a=TAU*(i+.5)/z;s=TAU/z
        for t,q in((-.5,R-4.2),(-.30,R-3.4),(-.07,R+3.8),(.07,R+3.8),(.30,R-3.4)):o.append((q*math.cos(a+t*s),q*math.sin(a+t*s)))
    ri=R-10.5;H=[];bog=lambda a0,a1,r0,r1,n=7:ccw([(r0*math.cos(t),r0*math.sin(t)) for t in np.radians(np.linspace(a0,a1,n))]+[(r1*math.cos(t),r1*math.sin(t)) for t in np.radians(np.linspace(a1,a0,n))])
    Lk=61. if R>84 else 58.
    for i in range(6):
        c=60*i+30
        if R<84:continue
        if stil=='stahl':
            if ri-68>8:H+=[fillet(bog(c-17,c+17,70,ri),3.4,30,True)]
            if ri-68>26:H+=[]
        elif stil=='alu':
            if ri-68>8:H+=[fillet(ccw([(69*math.cos(rad(c+k)),69*math.sin(rad(c+k))) for k in(-15,-3)]+[(ri*math.cos(rad(c+k)),ri*math.sin(rad(c+k))) for k in(-3,-19)]),2.6,30,True),fillet(ccw([(69*math.cos(rad(c+k)),69*math.sin(rad(c+k))) for k in(3,15)]+[(ri*math.cos(rad(c+k)),ri*math.sin(rad(c+k))) for k in(19,3)]),2.6,30,True)]
    p=P((ext(V3(o),-3,3,.5,[circle(50.5,54)]+[ccw(h) for h in H],k=1),m,None))
    if m=='rot':p.add(rev([(R-10.2,-3.05),(R-9.4,-3.5),(R-8,-3.5),(R-7,-3.05)],72),m)
    for i in range(6):p+=bolt(8,14,5.6,typ='mutter',ueber=.8,washer=False).xf(aim((0,0,-1)),(Lk*math.cos(rad(60*i)),Lk*math.sin(rad(60*i)),-3))
    return p
for z_,m_,st_,f_ in((60,'edelstahl','stahl',None),(50,'rot','alu',['#c79a3c',.85,.28]),(44,'rot','alu',['#1d1e21',.75,.34]),(36,'rot','voll',['#b01216',.8,.28])):
    @teil('kettenrad','ni_kra_%d'%z_,'ninja',aus=['kette__'],**({'farbe':f_} if f_ else {}))
    def _(B,z=z_,m=m_,st=st_):
        k=nkrad(z,m,st);M=np.stack([(0,1.,0),(0,0,1.),(1.,0,0)],1);p=P()
        for g,mm,mk in k.it:p.it.append((g.xf(M,(-89,-665,300)),mm,mk))
        B.an('wheel_r',p);B.an('swingarm',nkette(z),'__kette')
ohne_netz('kette','ni_ket_verst','ninja',wie='stock',kette=[['#c3c6ca',1.,.24],['#6a6c70',.9,.34]])
ohne_netz('kette','ni_ket_renn','ninja',wie='stock',kette=[['#f0b428',1.,.16],['#26272a',.8,.35]])
# ================================================================ Schwinge
@teil('schwinge','ni_schw_alu','ninja')
def _(B):
    """gebuerstete Aluschwinge: Kastenarme wie Serie in blank, dazu verschweisster Oberzug links und Unterzug beidseitig mit Knotenblechen"""
    p=P()
    for d in B.M['schwinge__stock'].surf:p.add(Geo(d['V'],d['T']),'gefraest' if d['mat']=='kasten' else d['mat'])
    for g in(1,-1):
        u=[(g*108,-268,350),(g*114,-322,268),(g*117,-430,250),(g*118,-560,266),(g*118,-640,284)];p.add(tube(u,12,20,fil=46),'gefraest')
        for y,z,h in((-360,262,46),(-500,257,56)):p.add(ext(ccw(fillet([(y-34,z+4),(y+34,z+4),(y+16,z+h),(y-16,z+h)],[3,3,9,9],14,True)),-2,2,.8,[circle(8,16,(y,z+h*.5))],k=1).xf(YZ,(g*115,0,0)),'gefraest')
        for q in(u[1],u[-2]):p.add(rev([(12.1,-1.6),(13.4,0),(12.1,1.6)],20).xf(aim(unit(V3(u[2])-V3(q))),q),'edelstahl',.3)
    B.an('swingarm',p)
# ================================================================ Tankdeckel (Seriendeckel ist ein eigener Knoten)
def tank(B):
    D=dreiecke(B,['frame','tankdeckel__stock'],('lack','lack2','grauguss','gefraest','chrom','dekor2','schwarz'));return lambda x,y:(lambda t:0. if t is None else float(t[2]))(strahl(D,(x,y,1300),(0,0,-1)))
@teil('tankdeckel','ni_tnk_cnc','ninja',farbe=['#b01216',.8,.26])
def _(B):
    """Schnellverschluss aus Alu: Ring mit sechs Schrauben auf dem Lochkreis der Serie, runder Deckel mit Griffmulden, halb gedreht zum Oeffnen"""
    o=V3([0,106.,971.]);n=unit(V3([0,.012,1.]));M=aim(n,(0,1,0));h=3.
    p=P((rev(fillet([(35,-8),(50.5,-8),(51,-6),(51,h),(49,h+2.6),(38,h+3.2),(35.4,h+2.4),(35.,h)],[0,1,.6,1.6,2,1,.4,0],8),72).xf(M,o),'schwarz',None))
    a=np.linspace(0,TAU,97)[:-1];R=34.4-1.7*np.clip(np.cos(a*12)*2.4,-1,1);u=np.stack([R*np.cos(a),R*np.sin(a)],1);p.add(ext(ccw(u),h-6,h+13,1.8,k=2).xf(M,o),'rot');p.add(rev([(27,h+12.9),(26,h+13.6),(24.6,h+13.6),(23.4,h+12.2),(0,h+11.4)],56).xf(M,o),'rot')
    p.add(ext(rrect(41,11,5),h+11.2,h+17,1.8,k=2).xf(M,o),'gefraest')
    for i in range(6):t=rad(60*i+30);p+=bolt(5,typ='inbus',washer=False).xf(M,o+M@V3([43.6*math.cos(t),43.6*math.sin(t),h+2.8]))
    for i in range(24):t=TAU*i/24;p.add(ext(rrect(.9,2.6 if i%6 else 4.4,.2),0,.25,.05,k=1).xf(M@rotm((0,0,1),math.degrees(t)-90),o+M@V3([39.5*math.cos(t),39.5*math.sin(t),h+3.0])),'dekorw') if i%2==0 else None
    B.an('frame',p)
@teil('tankdeckel','ni_tnk_ring','ninja',mit=['tankdeckel__stock'])
def _(B):
    """Schutzaufkleber um den Tankdeckel: duennes Carbon-Harzkissen mit Aussparungen (Vorbild: Tankdeckel-Pad von Puig)"""
    z=tank(B);N=112;t=np.linspace(0,TAU,N+1)[:-1];cx,cy=0.,106.;w=np.mod(np.degrees(t),60)-30;ra=np.where(np.abs(w)<17,76.,66.)+0*t;ra=np.convolve(np.r_[ra[-4:],ra,ra[:4]],np.ones(5)/5,'same')[4:-4]
    H=lambda r:V3([z(cx+q*math.cos(k),cy+q*math.sin(k)) for q,k in zip(r,t)]);Q=[]
    ri=np.full(N,52.);za=H(ra);zi=H(ri);
    for f,h in((0.,.1),(.02,1.3),(.10,1.7),(.35,1.8),(.65,1.8),(.90,1.7),(.98,1.3),(1.,.1)):r=ri+(ra-ri)*f;Q.append(np.stack([cx+r*np.cos(t),cy+r*np.sin(t),(zi+(za-zi)*f if f in(0.,1.) else H(r))+h],1))
    g=grid(np.stack(Q),False,True);k=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,2].sum();B.an('frame',P((g if k>0 else g.flip(),'carbon',None)))
@teil('tankdeckel','ni_tnk_pad','ninja',mit=['tankpad__stock','tankdeckel__stock'])
def _(B):B.an('frame',kopie(B,'tankpad__stock',{'gummi':'carbon'},nur=('gummi',),dick=1.4))
# ================================================================ Schutz: Sturzpads, Sturzkaefig, Motordeckelschutz, Achsschutz, Staenderrollen
from shapely.geometry import Point as _Pt,LineString as _LS,Polygon as _Pg
from shapely.ops import unary_union as _uu
def _rand(g):return ccw(V3(g.exterior.coords)[:-1])
@teil('buegel','ni_bue_pads','ninja',aus=['sturzpad_serie'])
def _(B):
    """Sturzpads in Tropfenform auf einem Alurohr, Schraube tief versenkt (Vorbild: R&G Aero Crash Protectors)"""
    p=P();x0,x1=162.,236.;c=V3([0,122,564.]);n=16;m=40;t=np.arange(m)*TAU/m
    def ri(f):
        """f = 0 innen .. 1 aussen: vorn rund, nach hinten lang ausgezogen"""
        b=np.interp(f,[0,.10,.32,.62,.86,1.],[.80,.90,.98,1.,.93,.70]);y=np.cos(t);h=np.sin(t);v=np.where(y>0,27.,50.-14*f);y_=y*v*b;return y_,h*25.*b*(1-.20*np.clip(-y,0,1)**2)
    R=[]
    for f in np.r_[0,.03,np.linspace(.10,.90,n),.965,1.]:
        y,h=ri(f);k=.93 if f in(0,1.) else 1.;R.append(np.stack([np.full(m,x0+(x1-x0)*f-(0 if f<1 else -.6)),c[1]+y*k,c[2]+h*k],1))
    i=np.arange(m)*TAU/m;L=lambda r,x:np.stack([np.full(m,x),c[1]+r*np.cos(i),c[2]+r*np.sin(i)],1)
    Q=[L(12.4,x0)]+R+[L(13.4,x1+.8),L(12.4,x1-.6),L(12.2,x1-24),L(.4,x1-24)];p.add(aussen(grid(np.stack(Q),False,True)),'plastik')
    p.add(rev([(6.6,x1-24),(11.4,x1-24),(11.4,x1-22),(6.6,x1-22)],24).xf(AX,(0,*c[1:])),'gefraest');p+=bolt(10,typ='inbus',washer=False).xf(AX,(x1-22,*c[1:]))
    p.add(rev([(8,104),(14,104),(14.8,105),(14.8,x0-6),(21,x0-5.4),(21.6,x0-4.6),(21.6,x0-.6),(21,x0),(8,x0)],36).xf(AX,(0,*c[1:])),'gefraest');p.add(ext(rrect(46,36,9),98,104,1.2,k=2).xf(YZ,(0,*c[1:])),'schwarz')
    B.an('frame',p.both())
@teil('buegel','ni_bue_stunt','ninja',farbe=['#1b1b1d',.2,.4],farben=dict(ni_bue_stunt_rot=['#b01216',.1,.3],ni_bue_stunt_gruen=['#2f9e1c',.1,.3]),aus=['sturzpad_serie'])
def _(B):
    """Sturzkaefig aussen um die Verkleidung: durch das Padfenster an den Motorhalter, hinten an die Rastenplatte; Buegel vorn, Schleifer aus Kunststoff"""
    p=P();a=[(108,124,562),(212,124,562),(217,60,470),(214,-60,428),(188,-150,414),(168,-187,414)];p.add(tube(a,13.,24,fil=[0,34,60,60,30,0] if 0 else 36),'rot')
    b=[(214,112,545),(218,214,508),(216,236,452),(208,206,372),(206,110,352),(215,-8,446)];p.add(tube(b,11.,22,fil=44),'rot');d=[(217,60,470),(219,150,440),(216,234,452)];p.add(tube(d,9.5,18,fil=50),'rot')
    for q,e in((V3([214.6,92,516.]),V3(a[2])-V3(a[1])),(V3([217.6,222,480.]),V3([-1,14,-34.]))):
        M=aim(unit(e));p.add(rev([(13.2,-27),(19.6,-27),(21.4,-25),(21.4,25),(19.6,27),(13.2,27)],36).xf(M,q),'plastik')
        for z in(-17,17):p+=bolt(5,typ='inbus',washer=False).xf(aim((1,0,0)),q+unit(e)*z+[20.6,0,0])
    for q,(u,v) in((V3([104,124,562.]),(52,40)),(V3([164.4,-187,413.]),(34,40))):p.add(ext(rrect(u,v,8),-3,3,1,k=2).xf(YZ,q),'rot')
    for y,z in((104,574),(144,550)):p+=bolt(8,typ='inbus').xf(AX,(107,y,z))
    for y,z in((-187,428),(-187,398)):p+=bolt(6,typ='inbus').xf(AX,(167.4,y,z))
    for q,e in((V3(a[1])*[0,1,1]+[121,0,0],V3([1,0,0.])),):p.add(rev([(13.05,-5),(14.6,-4),(15.2,-2),(13.05,0)],24).xf(aim(e),q),'rot')
    B.an('frame',p.both())
@teil('motordeckel','ni_sch_motor','ninja',farbe=['#c5c8cc',.9,.3])
def _(B):
    """zweite Haut aus dickem Kunststoff ueber Kupplungs- und Lichtmaschinendeckel, an den Schrauben der Serie (Vorbild: Engine Case Covers von R&G)"""
    p=P();Ml=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1)
    p.add(rev([(76.2,114),(81.2,114),(82,115),(82,120.6),(80,123.6),(76.6,125.6),(75.2,127),(73.6,137),(71,142.6),(66,145.6),(47,151.6),(44,152.6),(34,153.2),(33,152.8),(24,152.8),(23,153.2),(0,153.6)],84).xf(YZ,(0,-15,417)),'kasten')
    for w in(0,120,240):                                                         # Schleifrippen
        for i in(-1,0,1):a=rad(w+30+i*13);p.add(ext(rrect(21,4.4,2),-1.4,2.2,1.,k=2).xf(YZ@rotm((0,0,1),math.degrees(a)),V3([149.4,-15+57*math.cos(a),417+57*math.sin(a)])),'kasten')
    p.add(rev([(24.6,152.4),(32.2,152.4),(32.2,153.6),(31.6,154.2),(25.2,154.2),(24.6,153.6)],60).xf(YZ,(0,-15,417)),'rot')
    for a in(20,116,205,335):
        y,z=-15+75.6*math.cos(rad(a)),417+75.6*math.sin(rad(a));p.add(rev([(0,120),(10,120),(10.6,121),(10.6,127),(9.8,128),(0,128)],26).xf(YZ,(0,y,z)),'kasten');p+=bolt(6,typ='inbus').xf(AX,(128,y,z))
    p.add(rev([(71.8,106),(76.6,106),(77.4,107),(77.4,113),(75.6,116.4),(70,118.4),(67.6,119.6),(66.6,125),(63,129.8),(48,134.6),(29,135.4),(28,135),(26.8,137),(25,138.4),(0,138.8)],84).xf(Ml,(0,58,386)),'kasten')
    p.add(rev([(31,134.8),(45,134.4),(45,135.6),(44.2,136.2),(31.8,136.4),(31,135.8)],72).xf(Ml,(0,58,386)),'rot')
    for y,z in((130,440),(128,366),(9,340)):
        w=_uu([_Pt(y,z).buffer(10,quad_segs=8),_LS([(y,z),(58+(y-58)*.72,386+(z-386)*.72)]).buffer(8)]).difference(_Pt(58,386).buffer(72.6,quad_segs=20));w=max(getattr(w,'geoms',[w]),key=lambda g:g.area);p.add(aussen(ext(_rand(w),-112,-106,1.2,k=2).xf(YZ)),'kasten');p+=bolt(6,typ='inbus').xf(aim((-1,0,0)),(-112,y,z))
    B.an('frame',p)
@teil('faltenbalg','ni_sch_gabel','ninja',farbe=['#1c1c1e',0.,.55],farben=dict(ni_sch_gabel_rot=['#b01216',.0,.5]))
def _(B):
    """Achsschutz: gedrehte Rollen mit Taille, sitzen ueber Achsmutter und Achskopf, lange Schraube durch die hohle Achse"""
    p=P()
    for g in(1,-1):
        M,o=aim((g,0,0)),V3([g*113.4,665,285]);p.add(rev([(16.6,0),(20,0),(21,1),(21,5),(18.4,10),(17.8,17),(19.6,25),(21.4,29),(21.4,38),(19,43),(13.4,46),(12.6,45),(12.4,37),(0,37)],48).xf(M,o),'rot');p.add(rev([(16.6,0),(16.6,16),(0,16)],24).xf(M,o),'gummi')
        p.add(rev([(4,37),(11.6,37),(11.6,38.6),(4,38.6)],24).xf(M,o),'gefraest');p+=bolt(8,typ='inbus',washer=False).xf(M,o+[g*38.6,0,0])
    B.an('fork_lower',p)
@teil('staender','ni_sta_rollen','ninja',farbe=['#b01216',.75,.28],farben=dict(ni_sta_rollen_gruen=['#2f9e1c',.6,.3],ni_sta_rollen_gold=['#c79a3c',.85,.28]),mit=['kickstand'])
def _(B):
    """Staenderrollen: gedrehte Alurollen auf einer Scheibe an der Schwinge, fuer den Montagestaender"""
    p=P();D=dreiecke(B,['schwinge__stock'],('kasten',))
    for g in(1,-1):
        t=strahl(D,(g*400,-604,322),(-g,0,0));x=abs(t[0])+.15 if t is not None else 134.6;M,o=aim((g,0,0)),V3([g*x,-604,322])
        p.add(rev([(4,0),(13,0),(13.4,.4),(13.4,3),(13,3.4),(4,3.4)],32).xf(M,o),'gefraest');p.add(rev(fillet([(4,3.4),(17,3.4),(18,4.4),(18,8),(10.5,13),(10.5,25),(18,30),(18,34),(16.6,35.4),(9,35.4),(8.6,31),(0,31)],[0,.6,.6,2,3,3,2,.6,.6,.6,0,0],8),44).xf(M,o),'rot');p+=bolt(8,typ='inbus',washer=False).xf(M,o+[g*31,0,0])
    B.an('swingarm',p)
# ================================================================ Rastenanlage
def raste_n(B,s,L=76.):
    """Klappraste mit gefraesten Zaehnen, weniger Flaechen als raste()"""
    g=-1 if s=='l' else 1;o=B.ort('fussrasten__stock__'+s);R=aim((g,0,0),(0,0,1));p=gummi_rohr(L,lambda a,z:9.6+.9*np.clip(np.sin(a*8)*2.2,-1,1)*(np.mod(z,7.6)>1.6),None,32,1.9,m='gefraest').xf(R,o+[g*6,0,0])
    p.add(rev([(0,0),(12.4,0),(13,1),(13,6),(10,10),(0,11)],30).xf(R,o+[g*(L+5),0,0]),'rot');p.add(rev([(9,-4),(15,-4),(15.6,-3),(15.6,6),(14,8),(9,8)],30).xf(R,o),'rot');return p
@teil('fussrasten','ni_fus_race','ninja',farbe=['#b01216',.75,.28],aus=['rastenplatte_serie'])
def _(B):
    """gefraeste Rastenanlage statt der Gussplatte: gleiche vier Schrauben, Lochreihe zum Verstellen, Fersenschutz aus Carbon, geraendelte Raste"""
    for s,g in(('l',-1),('r',1)):
        o=B.ort('fussrasten__stock__'+s);oy,oz=o[1],o[2]
        a=_uu([_LS([(-191,416),(-181,347)]).buffer(15),_LS([(-181,347),(oy,oz)]).buffer(16),_LS([(-191,416),(-250,408),(-328,417)]).buffer(11),_LS([(-328,417),(-306,389)]).buffer(11),_LS([(oy,oz),(-306,389)]).buffer(10),_LS([(oy,oz),(-250,408)]).buffer(9)]).buffer(6,quad_segs=6).buffer(-6,quad_segs=6).simplify(.22)
        H=[ccw(V3(r.coords)[:-1]) for r in a.interiors if _Pg(r).area>60]+[circle(3.3,12,(oy+u,oz+v)) for u in(-13,0,13) for v in(18,)]
        p=P((ext(_rand(a),0,9,1.5,H,k=2).xf(YZ,((144.6 if g>0 else -153.6),0,0)),'kasten',None))
        for y,z in((-191,416),(-181,347),(-328,417),(-306,389)):
            p.add(rev([(4,0),(9.4,0),(10,.6),(10,1.6),(9.4,2.2),(4,2.2)],26).xf(aim((g,0,0)),(g*153.6,y,z)),'rot');p+=bolt(8,typ='inbus',washer=False).xf(aim((g,0,0)),(g*155.8,y,z));p.add(tube([(g*134,y,z),(g*145,y,z)],8,16),'gefraest')
        f=fillet([(-318,370),(-226,392),(-214,432),(-236,470),(-300,476),(-330,440)],[16,10,14,22,22,14],18,True);p.add(aussen(ext(ccw(f),0,2.4,.7,[ccw(fillet([(-300+i*17,414),(-292+i*17,414),(-284+i*17,446),(-292+i*17,446)],3,14,True)) for i in range(4)],k=1).xf(YZ,(154.4 if g>0 else -156.8,0,0))),'carbon')
        for y,z in((-236,408),(-308,408)):p+=bolt(5,typ='inbus').xf(aim((g,0,0)),(g*156.8,y,z))
        p+=raste_n(B,s);p.add(rev([(6,-10),(17,-10),(18,-9),(18,0),(17,1),(6,1)],36).xf(aim((g,0,0)),V3([g*163.4,oy,oz])),'rot');B.an('frame',p,'__'+s)
# ================================================================ Verkleidungen: der Bug ist ein eigener Knoten
@teil('verkleidung','ni_vkl_carbon','ninja',aus=['nase_serie'])
def _(B):
    for n in VK:B.an('frame',kopie(B,n,{'lack':'carbon','lack2':'carbon'}),'__'+n.split('__')[2])
    B.an('frame',kopie(B,'nase_serie',{'lack':'carbon','lack2':'carbon'}),'__nase')
@teil('verkleidung','ni_vkl_gfk','ninja',farbe=['#e9e7e0',0.,.42],aus=['scheinwerfer__stock','nase_serie'])
def _(B):
    """Rennverkleidung: weisses GFK, Lampe zu, Schnellverschluesse am Rand"""
    for n in VK:B.an('frame',kopie(B,n,{'lack':'rot','lack2':'rot'}),'__'+n.split('__')[2])
    p=kopie(B,'nase_serie',{'lack':'rot','lack2':'rot'});p+=kopie(B,'scheinwerfer__stock',{'glas':'rot'},nur=('glas',));D=dreiecke(B,VK+['nase_serie'])
    for g in(1,-1):
        for y,z in((600,760),(560,742),(420,720),(250,560),(330,420),(150,440)):
            t=strahl(D,(g*400,y,z),(-g,0,0))
            if t is not None:p.add(rev([(0,0),(8,0),(8.6,.6),(8,2.2),(2.2,2.6),(2.2,1.6),(0,1.6)],20).xf(aim((g,0,0)),t),'gefraest')
    B.an('frame',p,'__nase')
# ================================================================ Gabel
@teil('gabel','ni_gab_patrone','ninja',farbe=['#1445b8',.75,.28],mit=['gabel__stock__o','gabel__stock__u'])
def _(B):
    """Einstellpatronen: farbige Sechskantkappen in den Klemmen, Einstellschraube mit Strichen, Zeiger"""
    p=P();F0=NI.ST+NI.FF*33.4
    for g in(1,-1):
        a=F0+V3([g*89,0,0])+NI.FU*19;p.add(rev([(0,0),(16.4,0),(16.4,5),(16.2,6)],36).xf(NI.FR,a),'rot');p.add(rev([(0,5),(15.4,5),(16.4,6),(16.4,13),(15.2,14.2),(11.4,14.2),(11.4,13),(0,13)],6).xf(NI.FR,a),'rot')
        k=[(10.2+.7*(i%2))*V3([math.cos(TAU*i/36),math.sin(TAU*i/36)]) for i in range(36)];p.add(ext(V3(k),13,21,1.,k=2).xf(NI.FR,a),'gefraest');p.add(rev([(0,20.8),(5,20.8),(5,22),(4.4,22.6),(1.6,22.6),(1.6,21.4),(0,21.4)],20).xf(NI.FR,a),'messing')
        for i in range(12):t=TAU*i/12;p.add(ext(rrect(.7,2.6,.2),14.1,14.4,.05,k=1).xf(NI.FR@rotm((0,0,1),math.degrees(t)-90),a+NI.FR@V3([13.4*math.cos(t),13.4*math.sin(t),0])),'dekorw')
    B.an('steer',p)
# ================================================================ Motor: Zylinder, Drosselklappe, Luftfilter (Serienstuecke sind eigene Knoten)
def _zk(p,b,t,z0,z1,r,m,bev=1.6,k=1,dy=0,dx=0):p.add(ext(rrect(b,t,r),z0,z1,bev,k=k).xf(TE.ZM,TE.ZC+TE.ZM@V3([dx,dy,0])),m)
def _zstutzen(p,m='gefraest'):
    prof=rev(fillet([(16,-60),(30,-58),(30,-2),(28,0),(16,0)],2.,40),26);p.add(prof.xf(aim((0,1,0)),(0,176,541)),m);p.add(prof.xf(aim((0,-1,0)),(0,26,612)),m)
def _zkerze(p,x,y=0.,m='gummi'):
    """Kerzenstecker mit Kabel nach hinten"""
    a=TE.ZC+TE.ZM@V3([x,y,232]);n=TE.ZM[:,2];p.add(rev([(0,0),(14,0),(14.6,1),(14.6,5),(11,7),(9.6,20),(11,22),(11,30),(8,33),(0,33)],24).xf(aim(n),a),m)
    p.add(tube(spline([a+n*30,a+n*36+[0,-14,0],a+n*22+[0,-46,-2],a+n*4+[0,-74,-10]],14),3.4,8),'gummi')
def zyl_neu(stil):
    p=P();Z=lambda *a,**k:_zk(p,*a,**k)
    if stil in('150','183'):
        g=stil=='183';w=6 if g else 0;al='gabelalu' if not g else 'gefraest'
        Z(112,94,-6,108,16,al);Z(126,108,-4,4,14,'gefraest');n=9 if g else 7
        for i in range(n):h=12+i*(86/(n-1));Z(126+w*1.5,106+w,h,h+3.2,15,al,.9)                     # duenne Kuehlrippen
        Z(130+w,112+w,104,107,12,'messing',.6);Z(132+w,114+w,107,122,12,al,2.)                    # Kopfdichtung, Kopf
        Z(122,106,121,188,14,al,3.,k=2);Z(133,118,185,194,12,al,2.);Z(116,104,193,236,22,'rot' if g else 'kasten',10.,k=3);Z(74,66,234,246,16,'rot' if g else 'kasten',4.,k=2)
        for x in(-1,1):
            p.add(ext(rrect(40,46,10),0,6,2,k=1).xf(aim((x,0,0),(0,0,1)),TE.ZC+TE.ZM@V3([x*60,0,152])),al)
            for y in(-1,1):p+=bolt(6,10,6,typ='inbus',washer=False).xf(aim((x,0,0)),TE.ZC+TE.ZM@V3([x*66,y*17,152+y*12]))
        for i in range(-2,3):
            if g:Z(76,3.,244.5,247.,1.2,'gefraest',.6,dy=i*10.)                                   # blank gefraeste Linien auf dem roten Deckel
        for y in(-1,1):
            for x in(-44,0,44):p+=bolt(6,10,6,typ='inbus' if g else 'hex').xf(TE.ZM,TE.ZC+TE.ZM@V3([x,y*52,194]))
        for x in(-1,1):
            for y in(-1,1):p.add(rev(fillet([(9,100),(9,118),(8,120),(0,120)],1.2,40),16).xf(TE.ZM,TE.ZC+TE.ZM@V3([x*56,y*46,4])),al);p+=bolt(8,13,7,typ='mutter',ueber=4).xf(TE.ZM,TE.ZC+TE.ZM@V3([x*56,y*46,124]))
        _zstutzen(p,al)
        if g:_zkerze(p,0.)
    elif stil=='250':                                                            # Reihen-Zweizylinder: breiter Block, zwei Kerzen, ein Sammelrohr vorn
        Z(150,98,-6,112,14,'gabelalu',2.);Z(158,110,-4,8,12,'gefraest')
        for i in range(3):Z(153,101,34+i*24,37+i*24,14,'gabelalu',1.)
        Z(158,116,110,124,10,'gabelalu',2.);Z(154,108,123,190,12,'gabelalu',3.,k=2);Z(160,114,187,196,12,'gefraest',1.6);Z(152,100,195,228,20,'kasten',9.,k=3)
        for x in(-38,38):Z(52,82,226,236,12,'kasten',4.,k=2,dx=x);_zkerze(p,x)
        for y in(-1,1):
            for x in(-64,-22,22,64):p+=bolt(6,10,6,typ='hex').xf(TE.ZM,TE.ZC+TE.ZM@V3([x,y*51,196]))
        for x in(-1,1):p.add(tube(fillet([(x*38,150,548),(x*36,176,546),(x*8,186,541)],22,12),17,18),'grauguss')
        _zstutzen(p,'grauguss')
    else:                                                                        # 450er aus dem Motocross: glatter Wasserzylinder, Magnesiumdeckel, blauer Silikonschlauch
        Z(124,108,-6,120,22,'gefraest',2.4);Z(134,118,-4,9,16,'gefraest')
        for x in(-1,1):p.add(ext(rrect(64,58,12),0,5,2,k=1).xf(aim((x,0,0),(0,.055,1)),TE.ZC+TE.ZM@V3([x*61,0,62])),'gefraest')
        Z(140,122,118,132,14,'gefraest',2.);Z(130,114,131,196,16,'gefraest',4.,k=2);Z(140,122,192,202,14,'bruenier',1.6);Z(130,106,201,238,24,'messing',12.,k=3);Z(58,84,236,244,14,'messing',3.,k=2)
        for x in(-1,1):
            for i in range(3):Z(3,64-i*8,202,240-i*4,1.2,'messing',.8,dx=x*(38+i*8))
        for y in(-1,1):
            for x in(-54,54):p+=bolt(6,13,8,typ='hex').re(schraube='nitro').xf(TE.ZM,TE.ZC+TE.ZM@V3([x,y*46,203]))
        a=TE.ZC+TE.ZM@V3([-64,0,160]);p.add(tube([a,a+V3([-14,0,0])],13,20),'gefraest');p.add(tube(spline([a+V3([-8,0,0]),a+V3([-24,10,2]),a+V3([-28,44,18]),a+V3([-22,78,30])],18),15.,20),'nitro')
        p.add(rev([(15.2,-4),(17,-4),(17,4),(15.2,4)],24).xf(aim((-1,.2,0)),a+V3([-13,2,0])),'edelstahl');_zkerze(p,0.,m='nitro');_zstutzen(p,'gefraest')
    return p
for st_,f_ in(('150',None),('183',['#b01216',.55,.32]),('250',None),('450',None)):
    @teil('zylinder','ni_zyl_'+st_,'ninja',**({'farbe':f_} if f_ else {}))
    def _(B,st=st_):B.an('frame',zyl_neu(st))
def klappe(r,gross):
    """Drosselklappengehaeuse aus dem Vollen: Gummi zum Zylinder, blanker Koerper mit Farbring, Seilscheibe rechts, Sensor links, Einspritzduese"""
    ax=aim(unit(V3([0,-1.,.05])));o=V3([0,6.,612.8]);p=P((tube([(0,30,612),(0,4,613)],[25,r+3],24),'gummi',None));R=r+3.4
    p.add(rev(fillet([(r,0),(R,0),(R,9),(R-2,11),(R-2,28),(R+1,30),(R+1,42),(r,42)],[0,1,1,1,1,1,1,0],20),44).xf(ax,o),'gefraest');p.add(rev([(R-2.1,13),(R-.6,13.6),(R-.6,17.4),(R-2.1,18)],44).xf(ax,o),'rot');p.add(rev([(0,18),(r+.2,18),(r+.2,19),(0,19)],36).xf(ax,o),'messing')
    p.add(rev([(R+.1,3),(R+2.2,3),(R+2.2,9),(R+.1,9)],36).xf(ax,o),'edelstahl');c=V3([0,-13,613.8])
    p.add(rev(fillet([(0,0),(17,0),(17,5),(14,6.4),(14,9),(17,10.4),(17,14),(0,14)],[0,1,.6,1,1,.6,1,0],20),32).xf(aim((1,0,0)),c+[R+3,0,0]),'kasten');p.add(tube([c+[R-3,0,0],c+[R+19,0,0]],4,12),'edelstahl');p.add(tube(spline([c+[R+10,-14,8],c+[R+11,-2,30],c+[R+8,30,60],c+[R+2,60,82]],14),2.8,8),'gummi')
    p.add(ext(rrect(26,34,5),0,14,2.4,k=2).xf(aim((-1,0,0),(0,0,1)),c-[R-2,0,0]),'kasten');p.add(ext(rrect(15,11,3),14,24,1.2,k=1).xf(aim((-1,0,0),(0,0,1)),c+[-(R-2),0,-6]),'kasten')
    for z in(-13,13):p+=bolt(4,typ='inbus',washer=False).xf(aim((-1,0,0)),c+[-(R+12),0,z])
    e=c+[4,17,R-2];p.add(rev([(0,0),(8,0),(8.6,1),(8.6,12),(6,14),(6,26),(9,28),(9,38),(0,38)],22).xf(aim(unit(V3([0,-.45,.9]))),e),'kasten');p.add(rev([(6.1,18),(7.6,18.6),(7.6,20.4),(6.1,21)],20).xf(aim(unit(V3([0,-.45,.9]))),e),'gelbzink')
    if gross:                                                                    # offener Trichter mit Wulst statt Gummi zum Kasten
        p.add(rev([(r,41),(R-1,41),(R-1,48),(r+4.4,56),(r+8,63),(r+12,66),(r+13.4,64.6),(r+13.4,62.8),(r+11.6,62.6),(r+7,58.6),(r+3.6,52),(r+3.4,44)][::-1],52).xf(ax,o),'rot')
    else:p.add(tube([(0,-32,615),(0,-62,622),(0,-86,632)],[r+4,30,32],24),'gummi');p.add(rev([(r+4.4,-3.4),(r+6.2,-3.4),(r+6.2,3.4),(r+4.4,3.4)],32).xf(ax,V3([0,-36,615.6])),'edelstahl')
    return p
@teil('vergaser','ni_ver_40','ninja',farbe=['#1445b8',.75,.28])
def _(B):B.an('frame',klappe(24.4,False))
@teil('vergaser','ni_ver_46','ninja',farbe=['#b01216',.75,.28])
def _(B):B.an('frame',klappe(28.,True))
@teil('luftfilter','ni_luf_race','ninja',farbe=['#a01014',0.,.85])
def _(B):
    """offener Kasten: nur noch die Wanne, darin der rote Faltenfilter mit Drahtgitter und Gummirahmen"""
    q=V3([(-104,676),(-104,612),(-118,604),(-200,606),(-262,628),(-324,634),(-328,676)]);p=P();a=ccw(q)
    for x in(-84,80.6):p.add(ext(a,x,x+3.4,1.2,k=1).xf(YZ),'plastik')
    p.add(aussen(ext(_rand(_LS(q[:,:2]).buffer(1.7,cap_style=2,join_style=1,quad_segs=4)),-82,82,.4,k=1).xf(YZ)),'plastik')
    for x in(-81,81):
        for y in(-150,-200,-250):p.add(ext(rrect(3,46,1.2),-.2,2.2,.8,k=1).xf(aim((np.sign(x),0,0),(0,0,1)),(x+np.sign(x)*2.6,y,650)),'plastik')
    y0,y1,b,z=-318.,-114.,140.,680.;n=34;Y=np.linspace(y0+12,y1-12,2*n+1);H=np.where(np.arange(2*n+1)%2,z+22,z+4);g=grid(np.stack([np.stack([np.full(2*n+1,x),Y,H],1) for x in np.linspace(-b/2,b/2,3)]));w=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,2].sum();p.add(g if w>0 else g.flip(),'rot')
    r=fillet([(-b/2-12,y0),(b/2+12,y0),(b/2+12,y1),(-b/2-12,y1)],12,20,True);h=fillet([(-b/2,y0+12),(b/2,y0+12),(b/2,y1-12),(-b/2,y1-12)],6,20,True);p.add(ext(ccw(r),z-6,z+20,3,[ccw(h)],k=2),'gummi')
    for x in np.linspace(-b/2+7,b/2-7,9):p.add(tube([(x,y0+10,z+23),(x,y1-10,z+23)],.8,5),'edelstahl')
    for y in np.linspace(y0+18,y1-18,13):p.add(tube([(-b/2-1,y,z+23.6),(b/2+1,y,z+23.6)],.8,5),'edelstahl')
    for x in(-1,1):
        for y in(y0+6,y1-6):p+=bolt(5,typ='inbus').xf(t=(x*(b/2+4),y,z+20.2))
    B.an('frame',p)
# ================================================================ Scheibe, Stahlflex
def scheibe_neu(B,hoch,blase,breit=0.,m='scheibe',nach=0.):
    """Serienscheibe hoeher gezogen, mit Doppelwoelbung in der Mitte (Vorbild: Racing-Scheiben von Puig)"""
    V=alle_punkte(B.M['scheibe__stock']);z0,z1=V[:,2].min(),V[:,2].max()
    def f(q):
        t=np.clip((q[:,2]-z0)/(z1-z0),0,1);s=_sst(.18,1.,t);w=_sst(.12,.45,t)*(1-.25*_sst(.8,1.,t));c=np.exp(-(q[:,0]/46.)**2)-.55*np.exp(-((np.abs(q[:,0])-78)/20.)**2);n=V3([0,.62,.78]);return q+V3([0,0,1.])*(hoch*s*(1-.35*(q[:,0]/110.)**2))[:,None]+V3([0,-1.,0])*(nach*s)[:,None]+n*(blase*w*c)[:,None]+V3([1.,0,0])*(q[:,0]*breit*s)[:,None]
    return kopie(B,'scheibe__stock',{'scheibe':m},xf=f)
@teil('verkleidung','ni_vkl_race','ninja',mit=VK,aus=['scheibe__stock'])
def _(B):B.an('frame',scheibe_neu(B,34.,17.,nach=10.),'__scheibe')
@teil('bremsen','ni_bre_stahl','ninja',mit=['bremsen__stock__rv','bremsen__stock__v','bremsen__stock__rh','bremsen__stock__h'])
def _(B):
    """Stahlgeflecht ueber den Leitungen vorn und hinten, blanke Pressfittings"""
    v=spline([(92,528,492),(90,522,456),(86,520,420),(80,528,392),(70,540,372)],22);p=P((tube(v,4.7,12),'edelstahl',None))
    for i,k in((0,5),(-1,-5)):d=unit(v[i]-v[i+(2 if i==0 else -2)]);p.add(rev([(4.8,-13),(6.6,-13),(7,-12),(7,-2),(6.2,-1),(4.8,-1)],20).xf(aim(d),v[i]),'rot' if 0 else 'gefraest')
    B.an('fork_lower',p,'__v');s=spline([(149,460,931),(137,452,900),(118,436,856),(112,424,790),(112,436,705),(114,466,612),(106,500,540),(92,528,492)],46);s=s[s[:,2]<792];B.an('steer',P((tube(s,4.7,12),'edelstahl',None)),'__o')
# ================================================================ neue Teile aus den Laeden (Update 0.2.4)
@teil('verkleidung','ni_vkl_klar','ninja',mit=VK,aus=['scheibe__stock'])
def _(B):B.an('frame',scheibe_neu(B,46.,14.,.0004,m='glas',nach=16.),'__scheibe')
def saum(p,t):
    """schliesst den Rand aufgesetzter Haeute: jede offene Kante bekommt einen Streifen t mm nach innen"""
    r=P()
    for g,m,k in p.it:
        u,i=np.unique(g.V.round(2),axis=0,return_inverse=True);i=i.ravel()[g.T];n=np.zeros(u.shape);c=np.cross(u[i[:,1]]-u[i[:,0]],u[i[:,2]]-u[i[:,0]])
        for j in range(3):np.add.at(n,i[:,j],c)
        n/=np.maximum(np.linalg.norm(n,axis=1),1e-9)[:,None];e=np.concatenate([i[:,[0,1]],i[:,[1,2]],i[:,[2,0]]]);w=set(map(tuple,e.tolist()));e=np.array([q for q in w if q[::-1] not in w])
        if len(e):a,b=e[:,0],e[:,1];z=len(e);V=np.concatenate([u[a],u[b],u[b]-n[b]*t,u[a]-n[a]*t]);x=np.arange(z);r.add(Geo(V,np.concatenate([np.c_[x+z,x,x+3*z],np.c_[x+z,x+3*z,x+2*z]])),m)
    p+=r;return p
@teil('tankdeckel','ni_tnk_grip','ninja',mit=['tankpad__stock','tankdeckel__stock'])
def _(B):
    """seitliche Knieschluss-Pads mit Noppen, geklebt (Vorbild: Traction Grips von R&G)"""
    D=dreiecke(B,'frame',('lack2',));o=V3([(-163,800),(-146,852),(-112,880),(-60,902),(6,890),(34,870),(32,850),(-60,817),(-138,789)]);o=ccw(o);p=P()
    for g in(1,-1):
        S=[((g*1.,0,0),30.)]
        for i in range(len(o)):
            a,b=o[i],o[(i+1)%len(o)];e=unit(np.r_[b-a]);n=V3([0,-e[1],e[0]]);S.append((n,float(n[1]*a[0]+n[2]*a[1])))
        p+=saum(kopie(B,'frame',{'lack2':'gummi'},S,nur=('lack2',),dick=1.3),1.8)
        P_=_Pg(o).buffer(-7)
        for i in range(24):
            for k in range(12):
                y,z=-172+i*9.6+(4.8 if k%2 else 0),776+k*10.4
                if not P_.contains(_Pt(y,z)):continue
                t=strahl(D,(g*400,y,z),(-g,0,0));u=strahl(D,(g*400,y+4,z),(-g,0,0));w=strahl(D,(g*400,y,z+4),(-g,0,0))
                if t is None or u is None or w is None or abs(t[0])<60:continue
                n=unit(np.cross(u-t,w-t));n=n if n[0]*g>0 else -n;p.add(rev([(3.4,0),(3.1,1.4),(2.0,2.1),(0,2.3)],8).xf(aim(n),t+n*1.2),'gummi')
    B.an('frame',p)
@teil('spiegel','ni_spi_schutz','ninja',folgt='griff')
def _(B):
    """Hebelschuetzer am Lenkerende mit kleinem Spiegel (Vorbild: Bremshebelschutz mit Pro-Spiegel von Puig)"""
    E=KL.GI+KL.GR*146.;p=P();p.add(rev([(0,-1),(15,-1),(16,0),(16,15),(14.6,17),(6,17),(6,15),(0,15)],36).xf(aim(KL.GR),E),'gefraest');p+=bolt(6,typ='inbus',washer=False).xf(aim(KL.GR),E+KL.GR*15)
    c=spline(V3([E+KL.GR*8+[2,4,0],E+KL.GR*9+[14,34,2],(352,322,853),(354,392,855),(328,436,864),(278,453,878)]),30);t=np.linspace(0,1,30);p.add(sweep(c,superell(.5,.5,3.2,16),up=(0,0,1),scale=np.stack([np.interp(t,[0,.1,.5,1],[9,7.5,7.5,6.]),np.interp(t,[0,.12,.45,.85,1],[17,19,24,21,12])],1)),'plastik')
    for i in(8,14,20):q=c[i];d=unit(c[i+1]-c[i-1]);n=unit(np.cross(d,(0,0,1.)));n=n if n[0]+n[1]>0 else -n;p.add(ext(rrect(13,4,1.8),-.3,.5,.2,k=1).xf(aim(n,(0,0,1)),q+n*3.7),'kasten')
    m=E+V3([52,-4,30.]);p.add(tube(fillet([E+KL.GR*8,E+V3([30,2,8]),m+V3([-6,6,-8])],12,12),5.4,14),'gefraest');p.add(revolve_kugel(m+V3([-6,6,-8]),7.6),'gefraest')
    N_=unit(unit(V3([0,-200,1450])-m)+V3([0,-1.,0]));X=unit(np.cross((0,0,1.),N_));G=np.stack([X,np.cross(N_,X),N_],1);o=fillet([(-46,-23),(34,-27),(50,-7),(43,23),(-30,27),(-50,9)],[14,14,12,14,14,12],24,True)   # Glas schaut halb zum Auge, halb nach hinten
    p.add(ext(ccw(V3(o)),-10,3,3.,k=3).xf(G,m),'plastik');p.add(ext(inset(ccw(V3(o)),3.6),2.6,3.5,.3,k=1).xf(G,m),'spiegel')
    B.an('steer',p,'__r');B.an('steer',p.mir(),'__l')
def revolve_kugel(o,r):return rev([(0,-r)]+[(r*math.cos(t),r*math.sin(t)) for t in np.linspace(-1.3,1.3,9)]+[(0,r)],22).xf(np.eye(3),o)
@teil('kennzeichen','ni_ken_alu','ninja')
def _(B):
    """verstellbarer Halter aus gefraestem Alu: Grundplatte, zwei Arme mit Gelenk und Skala, Tragplatte, LED-Leuchte (Vorbild: einstellbarer Halter von Lightech)"""
    o=V3([0,-812,792.]);M=schild_marken(B,o,34);p=P();A=V3([0,-676,840.]);J=V3([0,-748,834.]);K_=o+M@V3([0,20,34]);n=V3([0,.10,-1.])
    p.add(ext(ccw(fillet([(-40,-34),(40,-34),(40,20),(24,34),(-24,34),(-40,20)],[8,8,10,8,8,10],20,True)),-4,0,1.,[circle(3.4,12,(x,y)) for x in(-28,28) for y in(-22,10)],k=1).xf(XZ if 0 else np.stack([(1.,0,0),(0,1.,0),(0,0,1.)],1),A),'kasten')
    for x in(-28,28):
        for y in(-22,10):p+=bolt(5,typ='inbus').xf(aim((0,0,-1)),A+V3([x,y,-4]))
    for g in(1,-1):
        for a,b,x in((A+V3([0,-14,-10]),J,g*19.),(J,K_,g*13.)):
            y=_LS([a[1:],b[1:]]).buffer(9.5,quad_segs=8);m=(a+b)/2;d=unit(b-a);H=[circle(3.6,14,tuple((m+d*k)[1:])) for k in(-14,0,14)] if np.linalg.norm(b-a)>52 else []
            p.add(aussen(ext(_rand(y),x-2.5,x+2.5,1.,H,k=2).xf(YZ)),'gefraest')
        for q,R in((J,12.5),(K_,10.)):p.add(rev([(4,0),(R,0),(R+.6,.6),(R+.6,3),(R,3.6),(4,3.6)],32).xf(aim((g,0,0)),q+V3([g*21.6,0,0])),'kasten');p+=bolt(6,typ='inbus',washer=False).xf(aim((g,0,0)),q+V3([g*25.,0,0]))
        for i in range(-3,4):a=rad(i*14+90);p.add(ext(rrect(.7,2.4,.2),0,.3,.05,k=1).xf(aim((g,0,0),(0,math.cos(a),math.sin(a))),J+V3([g*25.2,10.*math.cos(a),10.*math.sin(a)])),'dekorw')
    for q in(J,K_,A+V3([0,-14,-10])):p.add(tube([q-[24,0,0],q+[24,0,0]],5,16),'schraube')
    p.add(ext(rrect(48,8,2),-9,9,1.4,k=2).xf(np.stack([(1.,0,0),(0,0,1.),(0,-1.,0)],1),A+V3([0,-14,-6])),'gefraest')
    v=ccw(V3(fillet([(-62,-46),(-17,-46),(-17,-96),(17,-96),(17,-46),(62,-46),(62,46),(30,60),(-30,60),(-62,46)],[10,6,15,15,6,10,10,12,12,10],20,True)));H=[ccw(V3(fillet([(-46+i*52,-32),(-6+i*52,-32),(-6+i*52,8),(-46+i*52,8)],8,20,True))) for i in(0,1)]+[circle(3.2,12,(x,30)) for x in(-44,44)]
    X=np.stack([M[:,0],M[:,2],np.cross(M[:,0],M[:,2])],1);p.add(ext(v,-1.5,1.5,.6,H,k=1).xf(X,o+M@V3([0,5,0])),'kasten');p.add(ext(rrect(36,26,4),-7,7,1.4,k=2).xf(X,o+M@V3([0,13,34])),'gefraest')
    kennleuchte(p,M,o+M@V3([0,-10,72]),70);p.add(band([o+M@V3([0,5,50]),o+M@V3([0,5,66]),o+M@V3([0,-6,72])],22,2,(1,0,0),5),'kasten')
    p.add(rev([(0,0),(12.6,0),(13.4,.8),(13.4,3.),(12.4,3.8),(0,4.2)],32).xf(aim(-M[:,1]),o+M@V3([0,3.4,-80])),'rot')
    B.an('frame',p)
@teil('verkleidung','ni_vkl_fluegel','ninja',mit=VK)
def _(B):
    """Kastenfluegel links und rechts: Traegerplatte folgt der Verkleidung, oberes und unteres Blatt laufen in einem Bogen zusammen (Vorbild: Downforce-Spoiler von Puig, Carbon)"""
    N='verkleidung__stock__r';D=dreiecke(B,N);p=P();o=ccw(V3([(588,742),(572,756),(500,776),(470,768),(456,712),(466,678),(546,676),(582,700)]));S=[((1.,0,0),120.)]
    for i in range(len(o)):a,b=o[i],o[(i+1)%len(o)];e=unit(np.r_[b-a]);n=V3([0,-e[1],e[0]]);S.append((n,float(n[1]*a[0]+n[2]*a[1])))
    p+=saum(kopie(B,N,{'lack':'carbon','lack2':'carbon'},S,nur=('lack','lack2'),dick=2.6),3.2)
    def auf(y,z,h=0.):
        t,u,w=[strahl(D,(400,y+a,z+b),(-1,0,0)) for a,b in((0,0),(4,0),(0,4))];n=unit(np.cross(u-t,w-t));n=n if n[0]>0 else -n;return t+n*h,n
    a,_=auf(528,752,-3.);b,_=auf(516,694,-3.);c=spline(V3([a,a+[34,-6,6],a+[74,-16,9],(a[0]+97,508,746),(b[0]+101,498,718),(b[0]+82,496,696),b+[42,-10,-4],b]),46);t=np.linspace(0,1,46);up=unit(V3([0,1.,-.16]))
    w=2*np.pi*np.arange(28)/28;f=np.stack([.5*np.sin(w)*(1-.35*np.cos(w)),.5*np.cos(w)],1);p.add(aussen(sweep(c,f,up=tuple(up),scale=np.stack([np.interp(t,[0,.1,.5,.9,1],[13,9,7,9,13]),np.interp(t,[0,.12,.5,.88,1],[92,82,62,74,86])],1))),'carbon')
    for y,z in((570,743),(486,764),(472,690),(562,690)):
        q,n=auf(y,z,2.6);p+=bolt(5,typ='inbus').xf(aim(n),q)
    B.an('frame',p,'__fluegel_r');B.an('frame',p.mir(),'__fluegel_l')
# ================================================================ kurze Hebel: im Katalog auf dem Platz "griffe" (alte Spielstaende), deshalb hier dieselbe Ecke: Seriengummis bleiben, Serienhebel weg
def _hebel_nx(B,*a,**k):
    n=B.M['armaturen__stock__l'];g=type(n)('armaturen__stock',n.parent,n.o,n.R);g.surf=[d for q in 'lr' for d in B.M['armaturen__stock__'+q].surf];B.M['armaturen__stock']=g
    try:hebel(B,*a,**k)
    finally:del B.M['armaturen__stock']
@teil('griffe','ni_heb_klapp','ninja',farbe=ROT,mit=['griffe__stock__l','griffe__stock__r'],aus=['armaturen__stock'])
def _(B):_hebel_nx(B,.86,blatt='schwarz',wurzel='schwarz',rad='rot')
@teil('griffe','ni_heb_farbe','ninja',farbe=GOLD,mit=['griffe__stock__l','griffe__stock__r'],aus=['armaturen__stock'])
def _(B):_hebel_nx(B,.78,blatt='rot',wurzel='rot',rad='schwarz')
# ================================================================ Sportreifen: gleicher Reifen wie Serie, eigenes Profil und eigene Schrift (moped_ninja_rad.reifen_ninja)
def _reifen_nx(B,art):
    for q,e in(('v','wheel_f'),('h','wheel_r')):B.an(e,ans_rad(NR_.reifen_ninja(q,art),B.ort(e)),'__'+q)
@teil('reifen','ni_rei_sport','ninja')
def _(B):
    """Sportreifen: grosse geschwungene Rillen, Schulter glatt"""
    _reifen_nx(B,'sport')
@teil('reifen','ni_rei_sport2','ninja')
def _(B):
    """weicher Sportreifen: nur kurze Blitze in der Mitte, fast wie ein Slick"""
    _reifen_nx(B,'weich')
# ================================================================ dunkles Ruecklicht: gerade geschnittene Blinkerfelder (vorher nach Dreiecken sortiert, dadurch gezackt)
@teil('ruecklicht','ni_rue_dunkel','ninja',farbe=['#0b0b0d',0.,.08,.62])
def _(B):
    """Rauchglas ueber dem ganzen Licht, die Blinker sitzen aussen im selben Glas"""
    q='ruecklicht__stock';A=np.concatenate([d['V'] for d in B.M[q].surf]);lo,hi=A.min(0),A.max(0);p=P()
    if os.environ.get('NX_MASS'):print('ruecklicht',lo,hi,[(d['mat'],len(d['T'])) for d in B.M[q].surf])
    n=[unit(V3([g*.95,0.,.31])) for g in(1,-1)];w=float(n[0]@V3([hi[0]*.74,0,lo[2]+(hi[2]-lo[2])*.5]))
    for m in n:p+=kopie(B,q,{'licht_hinten':'blinker'},[(m,w)])                      # aussen oben
    p+=kopie(B,q,None,[(-n[0],-w),(-n[1],-w)]);p+=kopie(B,q,{'licht_hinten':'plexi'},dick=.35);B.an('frame',p)
