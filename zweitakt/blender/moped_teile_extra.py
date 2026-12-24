#!/usr/bin/env python3
"""Teile-Bausatz: Deko (Fuchsschwanz, Fahne, Antenne, Wuerfel) und Spass-Extras (Turbo, Mini-Triebwerk, Hydraulik)."""
from moped_teile_lib import *
# ================================================================ Deko.  Biegsame Teile: UV2.x = Lage auf der Kette (0 Fuss .. 1 Spitze), Biegung macht der Shader
def _rute(L,r0,r1,m='chrom',n=8,seg=26,z0=0):
    z=np.linspace(0,1,seg)**1.0*L+z0;return tube(np.stack([0*z,0*z,z],1),np.linspace(r0,r1,seg),n,caps='flat',exakt=True) if 0 else tube(np.stack([0*z,0*z,z],1),np.linspace(r0,r1,seg),n,caps='flat')
def _fuss():
    p=P((rev([(0,-16),(11,-16),(11,-12),(7,-12),(7,0),(15,0),(15,5),(12,9),(8,11),(8,20),(0,20)],16),'chrom',None));p.add(rev([(7.5,-6),(17,-6),(18,-3),(17,0),(7.5,0)],18),'gummi');p.add(spring((0,0,20),(0,0,66),6.2,1.9,7,n=5,per=9),'chrom');p.add(lathe([(0,62),(6.6,62),(6.6,74),(4,80),(0,80)],16,.8,45),'chrom');return p
def antenne():
    """-> (Fuss, Rute mit Kugel)"""
    r=P((_rute(880,3.4,1.9,n=8,z0=76),'dekorw',None));r.add(lathe([(0,70),(4.6,70),(4.6,118),(3.6,121)],12,.6),'chrom');r.add(rev([(1.8,938),(3.6,939),(3.6,950),(1.8,951)],10),'chrom');c=V3([0,0,976.]);n=20;a=np.linspace(0,np.pi,13);g=rev([(27*math.sin(t),-27*math.cos(t)) for t in a],n).xf(t=c);r.add(g,'rot')
    # Naht wie beim Tennisball
    t=np.linspace(0,2*np.pi,49)[:-1];q=np.stack([np.cos(t)*.86+np.cos(3*t)*.14,np.sin(t)*.86-np.sin(3*t)*.14,.0*t+.52*np.sin(2*t)],1);q/=np.linalg.norm(q,axis=1,keepdims=True);r.add(sweep(c+q*27.0,circle(.9,5),closed=True),'dekorw');return _fuss(),r
def fahne():
    """-> (Fuss, Rute, Stoff). Stoff: Wimpel 420 x 260, u = vom Mast weg, v = nach unten"""
    r=P((_rute(1130,3.2,1.8,n=7,z0=76),'dekorw',None));r.add(rev([(0,1204),(4.5,1205),(5.5,1210),(4,1215),(0,1217)],10),'rot');nu,nv=18,9;u=np.linspace(0,1,nu);v=np.linspace(0,1,nv);Q=np.empty((nu,nv,3));UV=np.empty((nu,nv,2))
    for i in range(nu):
        for j in range(nv):Q[i,j]=(0,-4-u[i]*420,1190-(.5+(v[j]-.5)*(1-.62*u[i]))*260);UV[i,j]=(u[i],.5+(v[j]-.5)*(1-.62*u[i]))
    s=P((gridq(Q,UV),'stoff',None));
    for z in(1186,1060,936):r.add(ring((0,-1,z),(0,0,1),4.4,1.0,12,5),'schwarz')
    return _fuss(),r,s
def fuchs():
    """Fuchsschwanz: gebogene Rute, daran an einer Kette der Schweif. -> (Fuss+Rute, Haengeteil).
    Haengeteil: Ursprung = Aufhaengung, haengt nach -z; Fell = Huellen (Maske B = Hoehe) + Strähnenkarten (B = 1, UV = Karte)"""
    r=P((_rute(560,3.0,1.6,n=7,z0=76),'chrom',None));r.add(ring((0,0,641),(1,0,0),5.5,1.5,14,6),'chrom')
    h=P();
    for i in range(5):h.add(ring((0,0,-4-i*7.5),(1,0,0) if i%2 else (0,1,0),4.6,1.2,10,5),'stahl')
    h.add(lathe([(0,-34),(7,-36),(10,-42),(11,-56),(9,-60),(0,-60)][::-1],14,.8,50),'messing');h.add(rev([(9,-62),(12,-58),(12,-48),(9.5,-46)],14),'sitz')
    L=360.;prof=PchipInterpolator([0,.06,.2,.45,.7,.88,1],[8,18,32,42,38,22,3]);HL=PchipInterpolator([0,.1,.4,.8,1],[9,19,31,34,22])
    nz,na=15,12;S=9;fell=[]
    for k in range(S+1):
        h_=k/S;Q=np.empty((nz,na,3))
        for i in range(nz):
            t=i/(nz-1);R=float(prof(t))*.62+h_*float(HL(t))*.78;z=-56-t*L-h_*h_*float(HL(t))*1.05;a=np.arange(na)*2*np.pi/na;Q[i]=np.stack([R*np.cos(a),R*np.sin(a),np.full(na,z)],1)
        Q=np.concatenate([Q,Q[:,:1]],1);W=np.stack([np.repeat(np.arange(na+1)[None]/na*4.,nz,0),np.repeat(np.linspace(0,1,nz)[:,None],na+1,1)*5.],2);g=rutenachse(gridq(Q,W))
        fell.append((g,'fell',float(h_)))
    rng=np.random.default_rng(5);K=[]
    for i in range(420):
        t=rng.uniform(.0,1)**.85;a=rng.uniform(0,2*np.pi);ln=float(HL(t))*rng.uniform(1.6,2.7)+10;w=rng.uniform(5,9);R=float(prof(t))*.72;o=V3([R*math.cos(a),R*math.sin(a),-56-t*L]);d=V3([math.cos(a),math.sin(a),0]);e=V3([-math.sin(a),math.cos(a),0])*w/2;P_=[]
        tilt=rng.uniform(.45,.8)*(1-.55*t)
        for s in(0,.5,1):P_.append(o+d*ln*tilt*(s-.42*s*s)+V3([0,0,-1])*ln*(s*.55+.42*s*s)+e*0)
        ww=(1,.9,.55);V=V3([P_[j]+q*e*ww[j] for j in range(3) for q in(-1,1)]);T=V3([[0,1,3],[0,3,2],[2,3,5],[2,5,4]]);c=rng.integers(0,4);uv=V3([(c+ (0 if q<0 else 1),j/2.) for j in range(3) for q in(-1,1)])*[.25,1];K.append(Geo(V,T,uv[T]))
    return r,h,fell,join(K)
def wuerfel():
    """ein Plueschwuerfel an der Schnur; Ursprung = Aufhaengung. Fell-Huellen wie Fuchsschwanz, Augen als eigene Kissen"""
    S=33.;L=70.;c=V3([0,0,-L-S*1.25]);p=P((tube(spline([(0,0,0),(1.5,.5,-L*.5),(0,0,-L-2)],8),1.1,6,caps=None),'dekorw',None));p.add(ring((0,0,-1),(0,1,0),3.4,.9,12,5),'chrom');R=rotm((1,1,0),12)@rotm((0,0,1),28);hu=[]
    b=sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,0),(S,S,S),12),(-S,-S,-S),(S,S,S),4.0,tris=420);n=b.V/np.linalg.norm(b.V,axis=1,keepdims=True)
    nn=np.sign(b.V)*np.maximum(np.abs(b.V)-(S-12),0);nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9
    for k in range(6):
        h_=k/5;V=b.V+nn*h_*4.4;q=V[b.T];ax=np.argmax(np.abs(nn[b.T].sum(1)),1);uv=np.empty((len(b.T),3,2))
        for i,(u,v) in enumerate(((1,2),(0,2),(0,1))):m=ax==i;uv[m]=np.stack([q[m][:,:,u],q[m][:,:,v]],2)/52.+i*.37
        hu.append((Geo(V,b.T,uv).xf(R,c),'pluesch',float(h_)))
    au={1:[(0,0)],2:[(-1,-1),(1,1)],3:[(-1,-1),(0,0),(1,1)],4:[(-1,-1),(1,1),(-1,1),(1,-1)],5:[(-1,-1),(1,1),(-1,1),(1,-1),(0,0)],6:[(-1,-1),(-1,0),(-1,1),(1,-1),(1,0),(1,1)]};D={1:(1,0,0),6:(-1,0,0),2:(0,1,0),5:(0,-1,0),3:(0,0,1),4:(0,0,-1)};e=P()
    for k,l in au.items():
        M=aim(D[k],(0,0,1) if abs(D[k][2])<.5 else (0,1,0))
        for u,v in l:e.add(rev([(6.4,-1),(5.6,2.0),(3.2,3.6),(0,4.2)],10).xf(M,M@V3([u*15.5,v*15.5,S+1.6])),'sitz')
    p+=e.xf(R,c);return p,hu
# ================================================================ Turbo (Ursprung (0,60,330) im Motorraum, sitzt links vor dem Zylinder)
TC=V3([-150.,118.,66.])
def turbo():
    """-> (Gehaeuse, Verdichterrad). Schnecke, heisses Turbinenhaus, Ladeluftrohr mit blauen Schlaeuchen, Abblaseventil, Druckuhr"""
    p=P();
    def schnecke(R0,r0,r1,x,m,b,dreh,aus,n=30,w=12):   # Spirale in der y-z-Ebene bei x
        a=np.linspace(0,2*np.pi*.94,n);rr=r0+(r1-r0)*(a/a[-1]);c=np.stack([np.full(n,x),(R0+rr*.62)*np.cos(a+dreh),(R0+rr*.62)*np.sin(a+dreh)],1);t=unit(c[-1]-c[-2]);c=np.concatenate([c,[c[-1]+t*aus*.5,c[-1]+t*aus]]);rr=np.concatenate([rr,[r1,r1]]);g=tube(c,rr,w,caps='flat');return g,c[-1],t
    # Verdichter (aussen, Alu) und Turbine (innen, heisser Guss)
    g,ce,ct=schnecke(30,8,17.5,-14,'alu',None,rad(200),40);p.add(g.xf(t=TC),'alu');p.add(rev([(46,-24),(46,-6),(40,-3),(0,-3)],28).xf(aim((1,0,0)),TC),'alu')
    p.add(lathe([(24,14),(24,48),(27,52),(30,52),(31,47),(28,40),(28,22),(38,12),(38,4)],30,1,40).xf(aim((-1,0,0)),TC).flip(),'alu')
    g,te,tt=schnecke(27,8,17,34,'heiss',None,rad(-138),22);p.add(g.xf(t=TC),'heiss',.75);p.add(rev([(0,8),(40,8),(40,30),(38,38),(20,42),(0,42)],26).xf(aim((1,0,0)),TC),'heiss',.6)
    p.add(rev([(15,-3),(24,-3),(24,4),(16,8),(16,14),(24,18),(24,22)],22).xf(aim((1,0,0)),TC),'motor');p.add(ring(TC+[13,0,0],(1,0,0),41,3.0,30,6),'stahl')
    for k in range(6):a=k*np.pi/3;p+=bolt(4,7,3,washer=False).xf(aim((-1,0,0)),TC+[-6-20+18,43*math.cos(a),43*math.sin(a)]) if 0 else bolt(4,7,3,washer=False).xf(aim((-1,0,0)),TC+[-8,41*math.cos(a),41*math.sin(a)])
    # Abgas: vom Kruemmer (vorn Mitte) in die Turbine, Hosenrohr nach hinten unten
    # Zulauf am Kruemmer: Sattel mit zwei Schellen sitzt vorn am Rohr (Kruemmerachse bei (4,122,-16), Radius 14), daneben Flansch der Turbine
    ein=TC+te;p.add(tube(spline([ein-tt*4,ein+tt*16,(-104,112,-14),(-62,121,-24),(7,118,-17)],24),list(np.interp(np.arange(24),[0,18,23],[14.5,14.2,12.8])),14,caps=None),'heiss',.9);p.add(lathe([(13,-4),(23,-4),(23,4),(13,4)],22,.7,50,closed_prof=True).xf(aim(tt),ein+tt*6),'stahl')
    p.add(lathe([(13,-3.5),(21,-3.5),(21,3.5),(13,3.5)],22,.7,50,closed_prof=True).xf(aim((1,0,.12)),(-26,119.6,-20)),'stahl')
    for a in range(4):b=a*np.pi/2+.78;p+=bolt(4,6,3,washer=False).xf(aim(-tt),ein+tt*2+aim(tt)@V3([19*math.cos(b),19*math.sin(b),0]))
    q=[TC+[40,0,0],TC+[62,-2,-6],TC+[60,-40,-60],TC+[34,-120,-104],TC+[10,-190,-112]];p.add(tube(spline(q,24),16.5,16,caps=None),'heiss',.35);e=V3(q[-1]);p.add(tube([e+[2,8,0],e+[-14,-62,4]],[16.5,20],16,caps=None),'chrom');q_=tube([e+[2,8,0],e+[-14,-62,4]],[14.8,18.6],16,caps=None).flip();p.add(q_,'heiss',.5);p.add(ring(e+[-14,-62,4],(-16,-70,4),19.3,.9,22,5),'chrom')
    p.add(lathe([(15.5,-3),(24,-3),(24,3),(15.5,3)],22,.7,50,closed_prof=True).xf(aim((1,0,0)),TC+[42,0,0]),'stahl')
    # Ladeluft: Verdichterausgang -> hoch, hinter dem Zylinder zum Vergaser
    a=TC+ce;W=spline([a-ct*4,a+ct*22,a+ct*50+[2,-14,6],(-128,20,190),(-86,-62,176),(-38,-128,128)],44);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(W,axis=0),axis=1))]);W=resample(W,60);p.add(tube(W[::2],16,16,caps=None),'chrom')
    def muffe(i,j,m='nitro'):
        s=W[i:j+1:2] if (j-i)%2==0 else W[i:j+1];p.add(tube(s,19.2,16,caps='flat',bev=1),m)
        for k in(i+1,j-1):d=unit(W[k+1]-W[k-1]);p.add(rev([(19,-4.5),(20.6,-4.2),(20.6,4.2),(19,4.5)],20).xf(aim(d),W[k]),'stahl');M=aim(d,(0,-1,.3));p.add(ext(rrect(9,13,2),18.5,26,1).xf(M@V3([[1,0,0],[0,0,1],[0,-1.,0]]) if 0 else aim(M[:,0],d),W[k]),'stahl')
    muffe(1,7);muffe(27,34);muffe(51,58)
    # Abblaseventil auf dem Rohr
    k=20;d=unit(W[k+1]-W[k-1]);u=unit(np.cross(d,(1,.2,0)));u=u if u[2]>0 else -u;u=unit(V3([-.75,.15,.6]));u=unit(u-d*np.dot(u,d));B=W[k];M=aim(u,d);p+=P((lathe([(10,12),(10,26),(20,28),(21,32),(21,52),(23,54),(23,60),(20,62),(14,66),(0,66)],26,1,40),'alu',None),(ring((0,0,44),(0,0,1),21.2,1.2,26,5),'rot',None),(lathe([(0,64),(5,64),(5,74),(3.4,75),(0,75)],14,.5,60),'messing',None)).xf(M,B)
    t=tube([(16,0,40),(30,0,40),(44,0,30)],[8,8,15],14,fil=0,caps=None);p.add(t.xf(M,B),'alu');p.add(t.flip().xf(M,B),'schwarz');p.add(tube(spline([B+u*74,B+u*92+[0,20,6],TC+[-30,40,70],TC+[-22,30,40]],16),2.6,7,caps=None),'rot')
    # Halter
    p.add(platte(fillet([(-30,-14),(30,-14),(30,8),(10,34),(-10,34),(-30,8)],6,24,True),4,0,.8,[circle(4,10,(0,22))],np.stack([[0,1,0],[0,0,1],[1.,0,0]],1)).xf(t=(-86,96,36)) if 0 else tube([(-60,70,40),(-104,92,46),(-126,112,58)],7,12,fil=20),'schwarz')
    # Verdichterrad
    r=P((rev([(8,14),(7,24),(4,30),(0,32)],14),'alu',None))
    for i in range(9):
        for q_,h0 in((0,30),(.35,24)):
            a0=2*np.pi*(i+q_)/9;Q=np.stack([np.stack([V3([rr*math.cos(a0+zz*.022),rr*math.sin(a0+zz*.022),zz]) for zz in np.linspace(13,h0-(1-rr/22.5)*0,4)]) for rr in(6,22.5)]);g=grid(Q);r.add(g,'alu');r.add(g.flip(),'alu')
    return p,r.xf(aim((-1,0,0)))
# ================================================================ Mini-Triebwerk (Ursprung = Traegerplatte, Achse nach hinten)
DC=V3([0,-70.,213.])
def duese():
    """-> (Triebwerk, Schaufelrad, Flamme). Einlauf vorn (+y), Schubduese hinten"""
    p=P();n=36;f=lambda y:DC+[0,y,0];Mx=aim((0,1,0))   # z lokal = vorwaerts
    p.add(rev([(74,150),(78,196),(82,208),(89,213),(95,208),(97,196),(97,120),(97,116)],n).xf(Mx,DC).flip(),'alu')                     # Einlauflippe
    p.add(rev([(97,116),(94,114),(94,60),(97,58),(97,52),(94,50),(94,34),(94,22),(94,-10),(94,-42),(94,-54),(94,-70),(97,-72),(97,-80),(92,-84),(90,-95),(80,-150),(66,-196)],n).xf(Mx,DC).flip(),'lack')
    p.add(rev([(74,150),(74,-60),(56,-150),(56,-214),(49,-246),(51,-250),(54,-246),(67,-204),(66,-196)],n).xf(Mx,DC),'heiss',lambda c:np.clip((-(c[...,1]-DC[1])-60)/170,0,1))
    p.add(rev([(20,-40),(24,-100),(22,-180),(0,-232)][::-1],20).xf(Mx,DC),'heiss',.95);p.add(rev([(74,128),(20,128)],n).xf(Mx,DC) if 0 else rev([(74,20),(20,20)],24).xf(Mx,DC),'schwarz')
    for i in range(9):   # Leitschaufeln
        a=2*np.pi*i/9;g=ext(V3([(-1.4,-26),(1.4,-26),(1.4,26),(-1.4,26)]),20,75,0,bot=False).xf(aim((math.cos(a),math.sin(a),0),(0,0,1)),(0,0,72)).xf(Mx,DC);p.add(g,'stahl')
    for i in range(8):   # Nieten/Schrauben am Flansch
        a=2*np.pi*(i+.5)/8;p+=bolt(4,7,3,washer=False).xf(aim((math.cos(a),0,math.sin(a))),f(55)+97*V3([math.cos(a),0,math.sin(a)]))
        p+=bolt(4,7,3,washer=False).xf(aim((math.cos(a),0,math.sin(a))),f(-76)+97*V3([math.cos(a),0,math.sin(a)]))
    # Leitungen, Steuerkasten, Halteboecke
    p.add(ext(rrect(56,84,7),0,26,2).xf(aim((-.9,0,.42),(0,1,0)),f(0)+92*unit((-.9,0,.42))),'schwarz');p.add(text_geo('SCHUB',FS,11,.7,1,0).xf(aim((-.9,0,.42),(0,0,1))@rotm((0,0,1),0),f(0)+118.2*unit((-.9,0,.42))),'dekorw')
    for q,m in(([(-60,36,92),(-40,70,104),(10,60,112),(64,40,86),(92,10,40)],'messing'),([(-70,-36,84),(-30,-60,106),(30,-66,104),(78,-60,60)],'stahl'),([(96,30,-10),(104,0,-20),(100,-60,-14),(80,-108,-6)],'chrom')):p.add(tube(spline([DC+q_ for q_ in q],22),3.0,8,caps='flat'),m)
    p.add(tube([(60,60,6),(70,90,22),(82,60,60),(94,40,96)],4.5,8,fil=20),'gummi')
    for y in(44,-64):
        for s in(-1,1):p.add(platte(fillet([(-30,0),(30,0),(15,142),(-15,142)],[6,6,12,12],24,True),5,0,.9,[ccw(fillet([(-17,14),(17,14),(0,52)],5,24,True)),ccw(fillet([(-13,74),(13,74),(8,116),(-8,116)],5,24,True))]).xf(rotm((0,1,0),-s*4),(s*72,DC[1]+y,2)),'alu')
        p.add(tube([(-84,DC[1]+y,4),(84,DC[1]+y,4)],6,10),'stahl');p.add(sweep(np.stack([DC[0]+98*np.cos(np.linspace(0,2*np.pi,41)[:-1]),np.full(40,DC[1]+y+0.),DC[2]+98*np.sin(np.linspace(0,2*np.pi,41)[:-1])],1),rrect(2.4,16,1,60),closed=True,up=(0,1,0)),'stahl')
    # Schaufelrad
    r=P((rev([(20,18),(20,26),(17,40),(9,54),(0,60)],22),'alu',None));r.add(sweep(np.stack([np.cos(np.linspace(.2,5.4,20))*np.linspace(3,17,20),np.sin(np.linspace(.2,5.4,20))*np.linspace(3,17,20),np.linspace(60,36,20)],1),circle(1.3,5)),'dekorw')
    for i in range(16):
        a0=2*np.pi*i/16;Q=[]
        for rr in np.linspace(18,72,5):
            tw=rad(28+34*(rr-18)/54);c=17+5*(rr-18)/54;Q.append([V3([rr*math.cos(a0+s*c*math.sin(tw)/rr),rr*math.sin(a0+s*c*math.sin(tw)/rr),14+s*c*math.cos(tw)*-1+3*(1-s*s)]) for s in(-1,-.3,.4,1)])
        g=grid(V3(Q));r.add(g,'stahl');r.add(g.flip(),'stahl')
    k=12;fl=rev([(46,0),(50,-60),(44,-150),(30,-260),(14,-380),(0,-470)],20);q=fl.V[fl.T];fl.UV=np.stack([np.arctan2(q[:,:,1],q[:,:,0])/(2*np.pi)+.5,-q[:,:,2]/470],2);fk=rev([(26,0),(28,-60),(20,-140),(0,-230)],14);q=fk.V[fk.T];fk.UV=np.stack([np.arctan2(q[:,:,1],q[:,:,0])/(2*np.pi)+.5,-q[:,:,2]/230],2)
    return p,r.xf(Mx),P((fl,'flamme',0.),(fk,'flamme',1.)).xf(Mx)
# ================================================================ Hydraulik "Sprung"
def sprung_pumpe():
    """Pumpenaggregat fuer den Traeger: Chromtank, Motor, Ventilblock mit vier Leitungen"""
    p=P();p.add(ext(rrect(190,150,10),0,5,1.2,k=1).xf(t=(0,-6,0)),'alu')
    for s in(-1,1):
        p.add(lathe([(0,-66),(16,-65),(27,-56),(30,-40),(30,40),(27,56),(16,65),(0,66)],26,3,24).xf(aim((0,1,0)),(s*62,-10,37)),'chrom')
        for y in(-40,28):p.add(tube([(s*62-31,y-10,5),(s*62-31,y-10,40),(s*62-26,y-10,58),(s*62,y-10,69),(s*62+26,y-10,58),(s*62+31,y-10,40),(s*62+31,y-10,5)],2.6,6,fil=14),'schwarz')
    p.add(lathe([(0,-52),(20,-52),(22,-48),(22,10),(19,12),(19,34),(0,34)],24,1,45).xf(aim((0,1,0)),(0,-20,34)),'schwarz');p.add(ext(rrect(52,40,4),-20,20,2,k=1).xf(t=(0,42,28)),'alu')
    for i in range(4):x=-19+i*12.7;p.add(lathe([(0,0),(5,0),(5,10),(3.4,12),(3.4,17),(0,17)],10,.5,60).xf(t=(x,42,48)),'messing');p.add(ext(rrect(9,12,1.5),0,16,.8,k=1).xf(aim((0,1,0)),(x,62,30)),'rot')
    for x in(-84,84):
        for y in(-70,58):p+=schraube((x,y,5),(0,0,1),'inbus',n=6)
    p.add(lathe([(0,-56),(9,-56),(9,-52),(0,-52)],14,.4,60).xf(aim((0,1,0)),(0,-20,34)),'messing');return p
def sprung_zyl():
    """Hydraulikzylinder: Ursprung = obere Lagerung, Zylinder nach -z (Laenge 190). Kolbenstange ist ein eigener Knoten"""
    p=P();p.add(lathe([(8,-13),(15,-13),(15,13),(8,13)],20,1,45,closed_prof=True).xf(AX),'stahl');p.add(lathe([(0,-10),(12,-12),(17,-18),(20,-20),(20,-186),(23,-187),(23,-202),(17,-205),(10,-205),(10,-200)][::-1],22,.8,45),'chrom');p+=bolt(8,typ='mutter').xf(AX,(13,0,0))
    for z in(-34,-172):p.add(ring((0,0,z),(0,0,1),20.2,2.2,22,6),'rot')
    p.add(lathe([(0,0),(5.5,0),(5.5,12),(0,12)],12,.6,60).xf(aim((0,1,0)),(0,18,-44)),'messing');return p
def sprung_stange():
    """Kolbenstange: Ursprung = unteres Lager, Stange nach +z (Laenge 236)"""
    p=P();p.add(lathe([(8,-13),(15,-13),(15,13),(8,13)],20,1,45,closed_prof=True).xf(AX),'stahl');p.add(rev([(0,10),(11,12),(12,22),(9.2,26),(9.2,236),(0,236)],18),'chrom');p+=bolt(8,typ='mutter').xf(AX,(13,0,0));return p
def sprung_schlauch():
    """vier Leitungen vom Ventilblock zu den Zylindern (Masse S51; Ursprung = Traegerplatte)"""
    p=P()
    for s in(-1,1):
        for x,dz,m in((s*6.4,0,'gummi'),(s*19,-14,'rot')):p.add(tube(spline([(x,66,30+dz*.5),(x*1.5,84,27+dz*.5),(s*62,89,16+dz),(s*120,96,-6+dz),(s*150,160,-34+dz),(s*156,300,-52+dz),(s*152,430,-98+dz)],40),4.0 if m=='gummi' else 3.2,8,caps=None),m)
    return p
