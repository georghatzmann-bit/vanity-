#!/usr/bin/env python3
"""Beta 50 Supermoto: Maße, Räder (17 Zoll Guss, 5 Doppelspeichen), Reifen 100/80 und 130/70, Scheiben, Sättel, Kettenrad, Kette.
Lokal wie moped_lib: Achse = z, rechts = +z, x = vorwärts, y = hoch. Alle Höhen AUSGEFEDERT (0 = Boden), so erwartet es bike_visual.gd (susp = 0)."""
from moped_lib import *
from moped_lib import _crown
from shapely.geometry import Polygon,LineString,box
from shapely.ops import unary_union
AF=V3([0,705,296.]);AR=V3([0,-705,307.]);PIV=V3([0,-149,442.])                    # Achsen, Schwingenlager
RAKE=25.5;FU=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,FU],1)
HX=97.;OFF=44.                                                                    # halber Gabelabstand, Versatz zur Lenkachse
def fp(x,f,u):return AF+FF*f+FU*u+V3([x,0,0])
def fk(p):return p.xf(FR,AF)
def mit(a,b,t):return V3(a,float)*(1-t)+V3(b,float)*t
RAD={'v':dict(R=296.,rc=54.,T=49.,b=50.,fl=35.,N=20,flanke=[(265,48.4),(254,50.),(243,47.5),(236,43.),(231.8,38.),(226,35.),(218,34.5)],txt='100/80-17  M/C 52 H'),
     'h':dict(R=307.,rc=74.,T=71.,b=65.,fl=44.5,N=20,flanke=[(265,64.6),(253,65.2),(243,61.6),(236,55.6),(231.8,48.6),(226,45.2),(218,44.8)],txt='130/70-17  M/C 62 H')}
# ================================================================ Reifen
def _lauf(R,rc,s,t,h):
    a=s/R;b=t/rc;q=rc+h;r=R-rc+q*np.cos(b);return np.stack([r*np.cos(a),r*np.sin(a),q*np.sin(b)],-1)
def _zellen(fl,xs,ys):
    """Fläche auf Rasterlinien schneiden -> Dreiecke (2D), ohne lange Splitter"""
    G=[]
    for i in range(len(xs)-1):
        st=fl.intersection(box(xs[i],ys[0]-1,xs[i+1],ys[-1]+1))
        for j in range(len(ys)-1):
            c=st.intersection(box(xs[i],ys[j],xs[i+1],ys[j+1]))
            for q in([c] if c.geom_type=='Polygon' else [k for k in getattr(c,'geoms',[]) if k.geom_type=='Polygon']):
                if q.area<.4:continue
                G.append(cap(ccw(V3(q.exterior.coords)[:-1]),0.,True,[ccw(V3(h.coords)[:-1])[::-1] for h in q.interiors]))
    return clean(join(G),1e-3)
@cached
def reifen_beta(sei,kind='strasse',n=64):
    """Straßenreifen mit langen schrägen Rillen und Zickzack in der Mitte (echte Geometrie, 4 mm tief); 'slick' ohne Rillen"""
    k=RAD[sei];R,rc,T,N=k['R'],k['rc'],k['T'],k['N'];n=N*4;p=P();P_=2*math.pi*R/N;r0,w0=_crown(R,rc,T);W=spline([(r0+2.2,w0-1.7),(r0,w0)]+k['flanke'],90);o=np.argsort(W[:,0]);w=lambda r:np.interp(r,W[o,0],W[o,1])
    ringe=[(247.5,.7,.6),(261.,.8,.5)];rs=set(np.round([218,224,229,231.8,236,243.5,253,265,r0-1.2],2))
    for c,b,h in ringe:rs|={round(c-b,2),round(c+b,2),c}
    sei_=[(r,w(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<=r0-1]
    for sg in(1,-1):
        g=rev([(r0,w0)]+sei_,-n);g=g if sg<0 else g;q=g.V*[1,1,sg];g=Geo(q,g.T if sg<0 else g.T[:,::-1],g.UV);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    m=24 if sei=='v' else 28;ys=np.linspace(-T,T,11 if sei=='v' else 15);xs=np.linspace(0,P_,5);d=4.;F=box(0,-T,P_,T)
    if kind=='slick':rl=Polygon()
    else:
        L=[]
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;q=spline([(x+4,sg*T*.17),(x+P_*.24,sg*T*.36),(x+P_*.56,sg*T*.62),(x+P_*.98,sg*T*.88)],6);dq=np.gradient(q,axis=0);nn=np.stack([-dq[:,1],dq[:,0]],1);nn/=np.linalg.norm(nn,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,6),[0,.2,.6,1],[.6,2.9,2.5,.7])[:,None];L.append(Polygon(np.concatenate([q+nn*b,(q-nn*b)[::-1]])).buffer(0))
                q=V3([(x+P_*.62,sg*T*.20),(x+P_*.80,sg*T*.42)]);L.append(LineString(q).buffer(1.5,quad_segs=2))
                q=V3([(x+P_*.20,sg*T*.70),(x+P_*.42,sg*T*.92)]);L.append(LineString(q).buffer(1.3,quad_segs=2))
        z=[(i*P_/4,(4.2 if i%2 else -4.2)) for i in range(-1,6)];L.append(LineString(z).buffer(1.7,join_style=2,cap_style=2));rl=unary_union(L).intersection(F).simplify(.12)
    if kind=='sport':                                                                # weicher Sportreifen: glatte Mitte und glatte Schulter, je Seite ein langer Bogen mit Haken
        L=[]
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;q=spline([(x+2,sg*T*.10),(x+P_*.10,sg*T*.26),(x+P_*.40,sg*T*.44),(x+P_*.86,sg*T*.60)],7);dq=np.gradient(q,axis=0);nn=np.stack([-dq[:,1],dq[:,0]],1);nn/=np.linalg.norm(nn,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,7),[0,.25,.7,1],[1.,3.0,2.4,.6])[:,None];L.append(Polygon(np.concatenate([q+nn*b,(q-nn*b)[::-1]])).buffer(0))
        rl=unary_union(L).intersection(F).simplify(.12)
    if kind=='regen':                                                                # Regenreifen: Rille in der Mitte, viele breite Pfeilrillen bis zur Schulter
        L=[box(-9,-2.6,P_+9,2.6)]
        for sg in(1,-1):
            L.append(box(-9,min(sg*T*.40-2.,sg*T*.40+2.),P_+9,max(sg*T*.40-2.,sg*T*.40+2.)))
            for j in(-2,-1,0,1,2,3):
                x=j*P_/2;q=spline([(x,sg*2.),(x+P_*.12,sg*T*.30),(x+P_*.34,sg*T*.62),(x+P_*.60,sg*T*.97)],5);L.append(LineString(q).buffer(2.3,cap_style=2))
        rl=unary_union(L).intersection(F).simplify(.12)
    oben=_zellen(F.difference(rl),xs,ys);gs=[Geo(_lauf(R,rc,oben.V[:,0],oben.V[:,1],0.),oben.T)]
    if not rl.is_empty:
        u=_zellen(rl,xs,ys);gs.append(Geo(_lauf(R,rc,u.V[:,0],u.V[:,1],-d),u.T))
        for q in(rl.geoms if hasattr(rl,'geoms') else [rl]):
            for l in[q.exterior]+list(q.interiors):
                c=V3(l.coords);c=c if area2(c[:-1])>0 else c[::-1];c=c[::-1] if l is not q.exterior else c
                for a,b in zip(c[:-1],c[1:]):
                    if abs(a[0]-b[0])<1e-6 and(abs(a[0])<1e-6 or abs(a[0]-P_)<1e-6):continue
                    t=np.unique(np.round([0.,1.]+[(g_-a[k_])/(b[k_]-a[k_]) for k_,G_ in((0,xs),(1,ys)) if abs(b[k_]-a[k_])>1e-9 for g_ in G_ if 1e-6<(g_-a[k_])/(b[k_]-a[k_])<1-1e-6],9))[:,None];s=a+(b-a)*t;gs.append(grid(np.stack([_lauf(R,rc,s[:,0],s[:,1],0.),_lauf(R,rc,s[:,0],s[:,1],-d)],1)))
    e=join(gs)
    # Wände der Rillen zeigen in die Rille: Orientierung über die Kontur, Lauf nach außen
    if not _nach_aussen(gs[0]):gs[:2]=[g.flip() for g in gs[:2]]
    else:gs[2:]=[g.flip() for g in gs[2:]]
    e=join(gs);p.add(join([e.xf(rotm((0,0,1),360/N*i)) for i in range(N)]),'reifen')
    def ring(txt,size,a0,rr,sg,h=.6):
        g=text_geo(txt,FX,size,h,.8,0,True,seg=2);x,y,z=g.V.T;a=a0-x/rr;r=rr+y;return Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*(w(r)+z-.1)],1),g.T,g.UV)
    for sg in(1,-1):
        for j in range(1):
            for t,s,a0 in(({'slick':'RACE SLICK','sport':'SOFT RACE','regen':'RAIN'}.get(kind,'SPORT MOTARD'),12.,math.pi/2+j*math.pi),(k['txt'],6.6,-math.pi/2)):p.add(ring(t,s,a0,254.,sg),'reifen',1.0 if kind=='slick' else .30)
    return p
def _nach_aussen(g):
    q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.linalg.norm(c[:,:2],axis=1);z=V3([0,0,1.]);m=np.stack([c[:,0]/r*245,c[:,1]/r*245,c[:,2]*0],1);return np.sum(f*(c-m))>0
# ================================================================ Gussfelge
@cached
def speiche():
    """ein Speichenpaar (V, außen zusammenlaufend): gegossen, gefaste Kanten, Ausläufe an Nabe und Felge"""
    L=[(44,10.5),(73,11.5),(109,27.5),(206,8.8)]
    def fn(x,y,z):
        d=1e9;v=np.abs(y)
        for (a,b),(c,e) in zip(L[:-1],L[1:]):t=np.clip(((x-a)*(c-a)+(v-b)*(e-b))/((c-a)**2+(e-b)**2),0,1);d=np.minimum(d,np.sqrt((x-a-(c-a)*t)**2+(v-b-(e-b)*t)**2))
        r=np.sqrt(x*x+y*y);b=np.interp(np.clip(x,40,212),[40,60,109,170,196,206],[8.8,7.6,7.0,5.0,5.6,9.5]);h=np.interp(np.clip(x,40,212),[40,109,206],[19,15.5,14]);q=np.abs(z)-h;d=d-b
        s=smax(smax(d,q,1.),(d+q)*.7071+3.4,1.);k=smax(smax(np.abs(y)-14,44-r,2),r-62,3);s=smin(s,smax(k,np.abs(z)-16,2),5);return smax(s,r-207.5,.5)
    return sdf_geo(fn,(38,-42,-21),(210,42,21),2.1,tris=950)
def felge_beta(sei):
    """Felgenbett mit Hörnern, 5 Doppelspeichen; Nabe sitzt am Radknoten"""
    f=RAD[sei]['fl'];hf=[(221,f-1.2),(226,f),(231,f+1.6),(232.6,f+3.6),(231.6,f+5.9),(228,f+6.8),(224,f+6.0),(221.5,f+3.2),(217.5,f+1.2),(215.5,f-2.5),(211.5,f-5.5),(210.3,f-10),(206.6,f-13),(205.6,f-18)]
    pr=[(221,-f+1.2)]+hf+[(r,-z) for r,z in hf[::-1][:-1]];p=P((rev(fillet(pr,.6,60,True),56,closed_prof=True),'felge',None));g=speiche()
    for i in range(5):p.add(g.xf(rotm((0,0,1),i*72+(10 if sei=='v' else 54))),'felge')
    p+=valve(118 if sei=='v' else 90,204);return p
def felge_draht(sei):
    """Speichenrad mit schwarzer Felge (Zubehör)"""
    f=RAD[sei]['fl'];hf=[(221,f-1.2),(226,f),(231,f+1.6),(232.6,f+3.6),(231.6,f+5.9),(228,f+6.8),(224,f+6.0),(219,f+1.2),(212,f-6),(207,f-16),(205.6,f-26)]
    p=P((rev(fillet([(221,-f+1.2)]+hf+[(r,-z) for r,z in hf[::-1][:-1]],.6,60,True),84,closed_prof=True),'felge',None))
    for i in range(36):
        s=1 if i%2 else -1;a0=rad(i*10);a1=a0+rad(26 if (i//2)%2 else -26);a=V3([math.cos(a0)*206.5,math.sin(a0)*206.5,s*4.]);b=V3([math.cos(a1)*46,math.sin(a1)*46,s*24.]);p.add(tube([b,a],1.7,6,caps=None),'edelstahl');d=unit(b-a);p.add(tube([a-d*2,a+d*13],3.,6),'edelstahl')
    p.add(rev(fillet([(28,-27),(49,-27),(51,-25),(51,-21),(34,-17),(34,17),(51,21),(51,25),(49,27),(28,27)],.6,60),40),'gefraest');p+=valve(95,204);return p
def nabe_v():
    """vordere Nabe: Deckscheibe rechts, Scheibenträger links, Lagerdichtungen"""
    pr=[(0,-62),(17,-62),(18,-61),(18,-52),(45,-51.5),(46,-50),(46,-44),(33,-41),(31,-36),(31,-26),(44,-22),(47,-18),(47,16),(50,18),(51,20),(51,27),(49.4,29),(40,30),(38,32),(28,33),(26,35),(18,36),(18,60),(17,61),(0,61)]
    p=P((rev(fillet(pr,.7,60),40),'felge',None));p.add(rev([(45.6,29.7),(44.8,30.6),(41.2,30.8),(40.4,29.9)],52),'schwarz')
    for i in range(5):
        a=rad(i*72+20);p.add(rev([(4.6,29.3),(4.6,31.4),(3.6,32.2),(0,32.2)],12).xf(t=(44*math.cos(a)*.76,44*math.sin(a)*.76,1.2)),'schwarz')
    return p
def nabe_h():
    """hintere Nabe: links Kettenradträger (5 Arme mit Ruckdämpfer), rechts Scheibenträger"""
    pr=[(0,-80),(17,-80),(18,-79),(18,-75),(60,-74.6),(63,-73),(63,-66),(60,-64),(46,-60),(42,-54),(42,-32),(42,-20),(47,-17),(47,17),(42,20),(36,30),(36,44),(43,47),(44,49),(44,53),(42,54.5),(24,55),(22,60),(18,64),(17,65),(0,65)]
    return P((rev(fillet(pr,.8,60),40),'felge',None))
# ================================================================ Bremsscheiben
def _welle(R,n,tief,m=8):
    a=np.linspace(0,2*np.pi,n*m,endpoint=False);w=np.abs(np.cos(a*n/2))**.55;return np.stack([(R-tief*(1-w))*np.cos(a),(R-tief*(1-w))*np.sin(a)],1)
def _loch(r0,r1,a,b0,b1,rr=3.,s=0.):
    """Durchbruch zwischen zwei Radien, Winkelbreiten in mm innen/außen, s = Schräge (Grad)"""
    P0=[(r0,-b0/2/r0),(r0,b0/2/r0),((r0+r1)/2,(b0+b1)/4/((r0+r1)/2)),(r1,b1/2/r1),(r1,-b1/2/r1),((r0+r1)/2,-(b0+b1)/4/((r0+r1)/2))];q=[(r*math.cos(rad(a)+t+rad(s)*(r-r0)/(r1-r0)),r*math.sin(rad(a)+t+rad(s)*(r-r0)/(r1-r0))) for r,t in P0];return fillet(q,rr,40,True)
@cached
def scheibe_v():
    """schwimmende Wellenscheibe Ø 260: dünner Ring mit großen ovalen Fenstern, dunkler Träger, sechs kleine helle Schrauben; z = Mitte, +z = außen"""
    o=_welle(130,12,6,6);a=np.linspace(0,360,60,endpoint=False)+.01;b=np.abs((a+30)%60-30);H=[np.stack([np.where(b<5.5,92.,98.)*np.cos(np.radians(a)),np.where(b<5.5,92.,98.)*np.sin(np.radians(a))],1)[::1]]
    for i in range(16):H.append(_loch(104,121,i*22.5+11,29,34,8.2,7)[::2])
    p=P((ext(o,-1.9,1.9,.4,H,k=1),'gefraest',None));T=[]
    for i in range(6):T+=[(91.5*math.cos(rad(i*60+w)),91.5*math.sin(rad(i*60+w))) for w in(-5.4,5.4)]+[(r_*math.cos(rad(i*60+w)),r_*math.sin(rad(i*60+w))) for w,r_ in((13,70),(30,58),(47,70))]
    p.add(ext(fillet(T,[2,2,10,16,10]*6,24,True),-2.,1.8,.7,[circle(27,32)]+[circle(6.5,14,(54*math.cos(rad(i*60)),54*math.sin(rad(i*60)))) for i in range(6)],k=1),'schwarz')
    for i in range(6):c=(92*math.cos(rad(i*60)),92*math.sin(rad(i*60)),0);p.add(rev([(0,-3),(6.6,-3),(6.6,2.6),(5.8,3.3),(3.4,3.3),(3.0,2.2),(0,2.2)],14).xf(t=c),'edelstahl')
    for i in range(5):a_=rad(i*72+36);p+=bolt(8,13,4.4,typ='inbus').xf(t=(38.5*math.cos(a_),38.5*math.sin(a_),1.8))
    return p
@cached
def scheibe_h():
    """Wellenscheibe Ø 220 auf schwarzem Träger mit sechs Schrauben"""
    o=_welle(110,12,6.5,6);H=[circle(66,44)]
    for i in range(12):H.append(_loch(84,99,i*30,9,15,3.,6)[::2])
    for i in range(6):H.append(_loch(70.5,76.5,i*60+30,40,42,2.6))
    p=P((ext(o,-2,2,.4,H,k=1),'gefraest',None));T=[circle(24,24)]+[_loch(42,60,i*60+30,30,46,6) for i in range(6)];p.add(ext(circle(72,48),-7,-2,1.,T,k=2),'felge')
    for i in range(6):a=rad(i*60);p+=bolt(6,10.5,3.4,typ='inbus').xf(t=(69*math.cos(a)*1.0,69*math.sin(a)*1.0,2));
    return p
@cached
def _sattel_guss(gross):
    """Schwimmsattel um eine Scheibe bei z = 0; u = tangential, v = radial (Mitte 0), Kolbenseite +z"""
    def fn(x,y,z):
        d=s_box(x,y,z,(0,1,2),(40,23,25),7);d=smax(d,-s_box(x,y,z,(0,-10,0),(60,26,5.2),1.),1.5)                                        # Brücke mit Scheibenschlitz
        d=smax(d,-s_box(x,y,z,(0,-4,0),(27,40,9),2),2.);d=smin(d,s_cyl(x,y,z,(0,-4,8),(0,-4,38),19.5,3),4)                            # Kolbenzylinder
        for s in(-1,1):d=smin(d,s_cyl(x,y,z,(s*37,10,6),(s*37,10,36),8.5,2),5)
        d=smin(d,s_cap(x,y,z,(12,16,26),(22,26,28),7),5);r=np.sqrt(x*x+(y+4)**2);d=smax(d,-smax(np.abs(r-12)-3.2,36.4-z,.4),.8);return d
    return sdf_geo(fn,(-54,-32,-26),(54,36,42),1.9,tris=2200)
def sattel(R,winkel,kolben=1):
    """fertiger Sattel; lokal Achse z (rechts); R = Radius Sattelmitte, winkel = Lage (Grad, 0 = vorn, 90 = oben), kolben = Seite (+1 rechts/-1 links)"""
    p=P((_sattel_guss(1),'motor',dict(b=None,abrieb=.2)));p.add(ext(rrect(50,9,2),-9,-5,.6,k=1).xf(t=(0,-26,0)),'heiss',.2);p.add(ext(rrect(50,9,2),5,9,.6,k=1).xf(t=(0,-26,0)),'heiss',.2)
    for s in(-1,1):
        p+=bolt(8,13,6,typ='hex').xf(t=(s*37,10,36));p.add(rev([(6.2,-14),(7.6,-12),(7.6,-6),(6.8,-3),(7.6,0),(7.6,5)],14).xf(t=(s*37,10,0)),'gummi')
    p.add(rev([(4.2,0),(4.2,5),(3.2,6),(3.2,12),(0,12.5)],10).xf(aim((-.35,.9,.2)),(-20,20,24)),'stahl');p.add(rev([(4.6,4),(4.8,10),(3.6,14),(0,14.5)],10).xf(aim((-.35,.9,.2)),(-20,20,24)),'gummi')
    if kolben<0:p=p.xf(S=(1,1,-1))
    a=rad(winkel);er=V3([math.cos(a),math.sin(a),0]);et=V3([-er[1],er[0],0]);M=np.stack([-et,er,[0,0,1.]],1);M=M if np.linalg.det(M)>0 else np.stack([et,er,[0,0,1.]],1)
    g=p.xf(M,er*R);return g
# ================================================================ Kette 420
KR=dict(z=60,r=121.3,x=-77.);RI=dict(z=11,r=22.5,o=V3([0,-92,440.]))              # Kettenrad, Ritzel
@cached
def kettenrad():
    """60 Zähne, fünf große Durchbrüche, lokal z = 0 Mitte"""
    n=60;o=[]
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,r in((-.036,117.4),(-.014,122.6),(-.0055,125.6),(.0055,125.6),(.014,122.6),(.036,117.4)):o.append((r*math.cos(a+da),r*math.sin(a+da)))
    H=[circle(31,36)]+[_loch(72,107,i*72+36,64,94,9,-6) for i in range(5)]+[circle(5,12,(92*math.cos(rad(i*72)),92*math.sin(rad(i*72)))) for i in range(5)]
    p=P((ext(V3(o),-2.6,2.6,.7,H,k=1),'bruenier',dict(b=None,abrieb=.35)))
    for i in range(5):a=rad(i*72);p+=bolt(8,13,5,typ='inbus').xf(aim((0,0,-1)),(54*math.cos(a),54*math.sin(a),-2.6))
    return p
def kettenbahn():
    """geschlossene Linie um Kettenrad und Ritzel (y,z), gleichmäßig in Glieder geteilt; unten leichter Durchhang"""
    A=AR[1:];B=RI['o'][1:];ra,rb=KR['r'],RI['r'];d=B-A;L=np.linalg.norm(d);w=math.atan2(d[1],d[0]);be=math.acos((ra-rb)/L);pa=lambda c,r,t:c+r*V3([math.cos(t),math.sin(t)])
    o1,o2=pa(A,ra,w+be),pa(B,rb,w+be);u1,u2=pa(A,ra,w-be),pa(B,rb,w-be);t=np.linspace(0,1,40)[:,None];q=[o1+(o2-o1)*t+V3([0,-3.])*np.sin(t*np.pi)]
    a=np.linspace(w+be,w-be,14)[1:-1];q.append(np.stack([B[0]+rb*np.cos(a),B[1]+rb*np.sin(a)],1));q.append(u2+(u1-u2)*t+V3([0,-15.])*np.sin(t*np.pi))
    a=np.linspace(w-be,w+be-2*np.pi,60)[1:-1];q.append(np.stack([A[0]+ra*np.cos(a),A[1]+ra*np.sin(a)],1));c=np.concatenate(q);l=np.linalg.norm(np.diff(np.concatenate([c,c[:1]]),axis=0),axis=1).sum();n=2*int(round(l/25.4));return resample(c,n,True)
def _lasche(h,b):
    t=np.radians([115,155,205,245]);e=12.7/2;q=np.stack([-e+h*np.cos(t),h*np.sin(t)],1);q=np.concatenate([q,-q]);return ccw(q)
@cached
def kette():
    """420er Kette als echte Glieder: außen/innen abwechselnd, Rollen, Bolzen (in Fahrzeugkoordinaten)"""
    c=kettenbahn();n=len(c);V=[];g=[];B=[]
    aus=ext(_lasche(5.9,0),0,1.5,0);inn=ext(_lasche(5.6,0),0,1.4,0)
    for i in range(n):
        a=c[i];b=c[(i+1)%n];m=(a+b)/2;d=unit(b-a);M=np.stack([[0,d[0],d[1]],[0,-d[1],d[0]],[1.,0,0]],1);k=aus if i%2 else inn;x=(6.6 if i%2 else 4.9)
        g.append(k.xf(M,(KR['x']+x,m[0],m[1])));g.append(k.xf(M,(KR['x']-x-1.5,m[0],m[1])))
        g.append(rev([(3.9,-4.8),(3.9,4.8)],5).xf(M,(KR['x'],a[0],a[1])));B.append(rev([(1.9,8.0),(0,8.9)],-6).xf(M,(KR['x'],a[0],a[1])));B.append(rev([(0,-8.9),(1.9,-8.0)],-6).xf(M,(KR['x'],a[0],a[1])))
    return P((join(g),KETTE,.55),(join(B),KETTE,.2))
def ritzel():
    n=11;o=[]
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,r in((-.20,18.4),(-.07,24),(.07,24),(.20,18.4)):o.append((r*math.cos(a+da),r*math.sin(a+da)))
    p=P((ext(V3(o),-3,3,.6,[circle(8,16)],k=1),'bruenier',None));p+=bolt(10,17,7,typ='mutter').xf(aim((0,0,-1)),(0,0,-3));p.add(rev([(9,-8),(9,30)],16),'stahl');return onx(p,RI['o']+[KR['x'],0,0])
