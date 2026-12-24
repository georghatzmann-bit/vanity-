"""Parkplatz rund um den EDEKA (gemeinsam mit dem Nachbarmarkt), Buchten, Inseln, Wagenhaeuschen, Masten und Einfahrt nach dem amtlichen Luftbild.
Lokaler Rahmen wie wz_edeka.py: x entlang der Front (Sued -> Nord), y nach hinten, Parkplatz bei y < 0.
wz_edeka.py ruft parkplatz(b,r). Hoehen aus dem fertigen Bodennetz: wz_edeka_boden.f32 (schreibt game/dev/shop_boden.gd).
Einzeln:  python3 blender/wz_edeka_park.py autos   parkende Autos in die echten Buchten stellen (aendert baked/leben/parkend.bin, nach tools/bake_life.py aufrufen);  autos <datei>  schreibt stattdessen nur <datei>"""
from wz_shop_lib import *
import sys
from scipy.ndimage import gaussian_filter,maximum_filter
S0=np.array([-178.19,454.25]);EX=np.array([-.2965093,-.95502996]);EY=np.array([-.95502996,.2965093]);Y0=28.32
_T=np.fromfile(R+'/blender/wz_edeka_boden.f32','<f4').reshape(81,153)-Y0;_T=np.where(_T<-20,np.nan,_T);_G=gaussian_filter(maximum_filter(np.nan_to_num(_T,nan=-1.),3),1.1);_G=np.maximum(_G,maximum_filter(np.nan_to_num(_T,nan=-1.),2)+.004)
ASP=srgb('#57585c');ASP2=srgb('#47484c');RASEN=(.42,.66,.30);GRUEN=srgb('#2f7d4a');WEISS=srgb('#d6d6d0')
def _bil(G,x,y):
    u=np.clip(x+26,0,151.99);v=np.clip(y+50,0,79.99);i,j=int(u),int(v);a,c=u-i,v-j;return float((G[j,i]*(1-a)+G[j,i+1]*a)*(1-c)+(G[j+1,i]*(1-a)+G[j+1,i+1]*a)*c)
# ---- Grundriss
PLATZ=Polygon([(-15.0,-3.9),(-15.0,13.6),(-10.2,13.6),(-9.4,23.4),(-.1,23.4),(-.1,-.3),(49.0,-.3),(49.0,-4.2),(73.4,-4.2),(73.6,-5.35),(117.1,-5.35),(120.2,-4.6),(122.6,-10.3),(121.1,-16.),(118.4,-30.2),(116.7,-33.4),(111.9,-38.4),(108.4,-40.1),(57.0,-37.3),(50.2,-37.6),(50.9,-41.2),(39.3,-41.2),(40.0,-37.6),(-10.3,-37.6),(-10.3,-17.),(-10.9,-5.4)])
INSELN=dict(sued=Polygon([(-10.2,-37.5),(-10.2,-32.9),(-6.3,-32.9),(-6.0,-37.5)]),mitte=Polygon([(39.0,-20.6),(40.7,-20.6),(40.9,-37.4),(34.2,-37.4),(34.2,-33.2),(38.9,-33.0)]),nord=Polygon([(49.9,-15.4),(51.6,-15.4),(51.7,-32.8),(56.2,-32.8),(56.0,-37.1),(50.0,-37.4)]),kopf=Polygon([(119.0,-8.2),(121.7,-9.9),(120.6,-15.7),(118.2,-29.8),(117.,-29.4),(119.6,-15.)]))
_SAUM=PLATZ.exterior
def hz(x,y):
    """Oberkante des neuen Belags: knapp ueber dem Boden, am Rand auslaufend"""
    d=_SAUM.distance(Point(x,y));t=min(1.,d/1.6);return _bil(_G,x,y)+.006+.020*t*t*(3-2*t)
def zeile(x,y,dx,dy,nx,ny,n,w=2.5,l=5.,art=''):
    """n Buchten ab Ecke (x,y) entlang (dx,dy); (nx,ny) zeigt in die Bucht hinein"""
    return [dict(m=(x+dx*w*(i+.5)+nx*l/2,y+dy*w*(i+.5)+ny*l/2),h=(nx,ny),w=w,l=l,art=art,ecke=(x+dx*w*i,y+dy*w*i),d=(dx,dy)) for i in range(n)]
def buchten():
    B=dict(vorn=zeile(0.,-5.95,1,0,0,1,19),wand=zeile(-10.05,-17.7,0,-1,1,0,5,l=4.6),a_w=zeile(5.75,-13.4,0,-1,-1,0,5),a_o=zeile(5.75,-13.4,0,-1,1,0,5),b_w=zeile(22.65,-13.4,0,-1,-1,0,5),b_o=zeile(22.65,-13.4,0,-1,1,0,5),
        ost=zeile(38.85,-22.7,0,-1,-1,0,4,l=4.7),strasse=zeile(-5.7,-32.6,1,0,0,-1,15,w=2.52,l=4.7),insel=zeile(51.8,-15.3,0,-1,1,0,6,l=4.7),c_w=zeile(68.25,-18.8,0,-1,-1,0,3),c_o=zeile(68.25,-18.8,0,-1,1,0,3),c_wg=zeile(68.25,-11.8,0,-1,-1,0,2,w=3.5,art='rolli'),c_og=zeile(68.25,-11.8,0,-1,1,0,2,w=3.5,art='kind'),
        d_w=zeile(85.3,-19.4,0,-1,-1,0,3),d_o=zeile(85.3,-19.4,0,-1,1,0,3),e_w=zeile(102.2,-11.8,0,-1,-1,0,6),e_o=zeile(102.2,-11.8,0,-1,1,0,6),
        strasse2=[dict(m=(57.5+2.46*(i+.5),-32.7-2.35-.048*2.46*(i+.5)),h=(0.,-1.),w=2.46,l=4.6,art='',ecke=(57.5+2.46*i,-32.7-.048*2.46*i),d=(1.,-.048)) for i in range(20)])
    for i,q in enumerate(B['vorn']):
        if i==18:q['art']='moped'
        if i in(1,2):q['art']='lade'
        if i==7:q['art']='sperr'
    for q in B['b_w'][1:3]:q['art']='wagen'                                                                      # hier steht das Wagenhaeuschen
    return B
def _figur(b,x,y,w,F,s=1.,c=None,mat='markierung',dz=.014):
    a=math.radians(w);belag(b,affine_transform(F,[s*math.cos(a),-s*math.sin(a),s*math.sin(a),s*math.cos(a),x,y]),mat,hz,c,dz,raster=50.)
def rollstuhl():
    P=Point(0,0).buffer;k=[Point(-.08,.78).buffer(.13,12),LineString([(-.08,.55),(-.05,.10),(.32,.10),(.46,-.42),(.62,-.38)]).buffer(.065,4),LineString([(-.06,.36),(.24,.36)]).buffer(.05,4)]
    rad=Point(.0,-.10).buffer(.46,24).difference(Point(.0,-.10).buffer(.36,24)).difference(Polygon([(-.02,.4),(.6,.4),(.6,-.02),(.10,-.02),(-.02,.16)]));return unary_union(k+[rad])
def familie():
    def mensch(x,h):return unary_union([Point(x,h*.88).buffer(h*.115,10),LineString([(x,h*.70),(x,h*.40)]).buffer(h*.125,4),LineString([(x-h*.055,h*.40),(x-h*.055,.02)]).buffer(h*.052,3),LineString([(x+h*.055,h*.40),(x+h*.055,.02)]).buffer(h*.052,3)])
    return unary_union([mensch(-.28,1.25),mensch(.26,.78),LineString([(-.12,.74),(.16,.50)]).buffer(.05,3)])
def stecker():
    return unary_union([sbox(-.22,.10,.22,.42).buffer(.06),LineString([(-.12,.45),(-.12,.72)]).buffer(.045,3),LineString([(.12,.45),(.12,.72)]).buffer(.045,3),LineString([(0,.08),(0,-.18),(.26,-.30),(.20,-.62),(-.18,-.66)]).buffer(.05,4)])
def kugelbaum(b,x,y,z,h=2.1,rad=1.15,seed=1):
    """Kugelahorn am Pfahl: glatter Stamm, dichte runde Krone aus Blattkarten"""
    r=random.Random(seed);b.dreh([(.10,-.1),(.075,.12),(.062,h),(.05,h+rad*.7)],'holz_alt',srgb('#8d8478'),10,(x,y,z))
    for k in range(6):a=k*1.05+r.random();b.rohr((x,y,z+h-.05),(x+.62*rad*math.cos(a),y+.62*rad*math.sin(a),z+h+rad*r.uniform(.5,1.1)),.026,'holz_alt',srgb('#7a7064'),5,r1=.01)
    c=V(x,y,z+h+rad*.82);b.dreh([(rad*.72*math.cos(t),rad*.72*math.sin(t)) for t in np.linspace(-1.5,1.5,9)],'pflanze',(.38,.46,.32),14,tuple(c))
    for _ in range(620):
        N=unit((r.gauss(0,1),r.gauss(0,1),r.gauss(.12,1)));p=c+N*rad*V(1,1,.90)*r.uniform(.70,1.04);karte(b,p,N+V(r.gauss(0,.55),r.gauss(0,.55),r.gauss(0,.45)),r.uniform(.24,.40),'laub',r,[q*(.62+.38*(N[2]*.5+.5)) for q in (.86,1.,.72)],unit(N+V(0,0,.3)))
def wagen_ein(b,x,y,z,rz,griff=srgb('#1b4a96')):
    """eingeschobener Wagen: nur was man in der Reihe sieht"""
    c=srgb('#c9ccce')
    with b.at(T(x,y,z,rz)):
        u=[(-.42,-.27,.94),(.40,-.21,.88),(.40,.21,.88),(-.42,.27,.94)];o=[(-.30,-.22,.52),(.34,-.17,.56),(.34,.17,.56),(-.30,.22,.52)]
        for i in range(4):b.rohr(u[i],u[(i+1)%4],.007,'chrom',c,3,deckel=False)
        for i in(0,2):
            a0,a1,b0,b1=(V(*q) for q in(o[i],o[(i+1)%4],u[i],u[(i+1)%4]))
            for k in range(6):t=k/5;b.rohr(a0+(a1-a0)*t,b0+(b1-b0)*t,.0035,'chrom',c,3,deckel=False)
            b.rohr(a0+(b0-a0)*.5,a1+(b1-a1)*.5,.0035,'chrom',c,3,deckel=False)
        b.rohr((-.48,-.27,1.0),(-.48,.27,1.0),.014,'kunststoff',griff,6)
        for s in(-1,1):b.zug([V(-.42,s*.27,.94),V(-.48,s*.27,1.0)],.009,'chrom',c,4);b.zug([V(-.38,s*.25,.90),V(-.38,s*.25,.16),V(.44,s*.18,.17)],.011,'chrom',c,4);b.rohr((-.36,s*.24-.012,.055),(-.36,s*.24+.012,.055),.055,'gummi',GU,8);b.rohr((.42,s*.18-.012,.055),(.42,s*.18+.012,.055),.055,'gummi',GU,8)
def haeuschen(b,x,y,l,t,rz,reihen,seed,wagen):
    """Einkaufswagen-Unterstand: Stahlrahmen, Glasdach, Seitenscheiben, Schilder; offen nach -Y (lokal)"""
    with b.at(T(x,y,hz(x,y),rz)):
        hi=lambda u,v:0.
        for px in np.linspace(-l/2,l/2,3):
            b.box(px-.04,px+.04,t/2-.08,t/2,-.2,2.30,'lack',ANT,bev=.006);b.box(px-.04,px+.04,-t/2,-t/2+.08,-.2,2.55,'lack',ANT,bev=.006)
            with b.at(frame((px,-t/2-.35,2.63),(0,t+.6,-.27))):b.box(0,t+.65,-.035,.035,-.10,0,'lack',ANT)
        b.poly([(-l/2-.18,-t/2-.33,2.655),(l/2+.18,-t/2-.33,2.655),(l/2+.18,t/2+.28,2.38),(-l/2-.18,t/2+.28,2.38)],'glas_klar');b.poly([(-l/2-.18,-t/2-.33,2.650),(l/2+.18,-t/2-.33,2.650),(l/2+.18,t/2+.28,2.375),(-l/2-.18,t/2+.28,2.375)][::-1],'glas_klar')
        for q in np.linspace(-l/2-.18,l/2+.18,6):
            with b.at(frame((q,-t/2-.33,2.665),(0,t+.6,-.27))):b.box(0,t+.67,-.02,.02,-.012,.012,'metall_matt',ANT)
        b.box(-l/2-.2,l/2+.2,-t/2-.40,-t/2-.33,2.50,2.74,'lack',srgb('#1b4a96'),bev=.01);b.rohr((-l/2-.18,t/2+.33,2.36),(l/2+.18,t/2+.33,2.36),.05,'metall_matt',ANT,8);b.rohr((l/2+.05,t/2+.33,2.36),(l/2+.05,t/2+.10,.05),.035,'metall_matt',ANT,8)
        b.text('Einkaufswagen',.12,'leucht_nacht',WEI,.006,'Inter-Bold',x=0,y=-t/2-.401,z=2.555)
        for q in(-l/2,l/2):
            b.poly([(q,-t/2+.08,.22),(q,t/2-.08,.22),(q,t/2-.08,2.05),(q,-t/2+.08,2.05)],'glas_klar');[b.box(q-.025,q+.025,-t/2+.08,t/2-.08,v-.025,v+.025,'lack',ANT) for v in(.20,1.12,2.07)]
            b.box(q-.012,q+.012,-.42,.42,1.25,1.72,'lack',srgb('#1b4a96'))
            for s in(-1,1):
                with b.at(T(q+s*.013,0,0,90*s)):b.text('Bitte',.075,'lack',WEI,.002,'Inter-Bold',x=0,y=0,z=1.56);b.text('zurückbringen',.075,'lack',GELB_,.002,'Inter-Bold',x=0,y=0,z=1.42);b.text('sonst rollen sie weg',.045,'lack',WEI,.002,'Inter-Medium',x=0,y=0,z=1.32)
        [b.box(-l/2,l/2,t/2-.055,t/2-.025,v-.025,v+.025,'lack',ANT) for v in(.20,1.12,2.07)];b.poly([(-l/2,t/2-.04,.22),(l/2,t/2-.04,.22),(l/2,t/2-.04,2.05),(-l/2,t/2-.04,2.05)],'glas_klar')
        q=random.Random(seed)
        with b.at(None,'nah'):
            for k in range(reihen):
                X=-l/2+(k+.5)*l/reihen
                for s in(-1,1):b.zug(rund([V(X+s*.36,-t/2+.1,0),V(X+s*.36,-t/2+.1,.62),V(X+s*.36,t/2-.2,.62)],.12,3),.021,'metall',None,6)
                n=wagen[k%len(wagen)]
                for i in range(n):(wagen_ein if 0<i<n-1 else wagen_voll)(b,X,t/2-.62-i*.27,0,90+q.uniform(-1.5,1.5))
        b.licht((0,-.2,2.2),'#fff0d8',6.5,2.2,name='wagen')
        kol(b,-l/2-.05,l/2+.05,t/2-.75-max(wagen)*.27,t/2,-.2,2.1)
        for s in(-1,1):kol(b,s*l/2-.05,s*l/2+.05,-t/2,t/2,-.2,2.4)
GELB_=srgb('#ffdd1a')
def wagen_voll(b,x,y,z,rz):
    import wz_edeka;wz_edeka.wagen(b,x,y,z,rz)
def erdbeerbude(b,x,y,rz,r):
    """Verkaufshaeuschen fuer Erdbeeren und Spargel (Saison Mai/Juni)"""
    z=min(hz(x+a,y+c) for a in(-2,2) for c in(-1.3,1.3));H_=srgb('#c9402f');HL=srgb('#efe6d2');NU=srgb('#9a6a40')
    with b.at(T(x,y,z,rz)):
        for q in(-1.9,0,1.9):b.box(q-.1,q+.1,-1.1,1.1,-.25,.10,'beton',srgb('#97948d'))
        b.box(-2.1,2.1,-1.2,1.2,.10,.18,'holz',NU)
        n=30
        for i in range(n):                                                                                       # senkrechte Bretter hinten und an den Seiten
            k=r.uniform(.86,1.08);c=[q*k for q in H_];a=-2.1+i*4.2/n;b.box(a+.004,a+4.2/n-.004,1.16,1.20,.18,2.36,'holz',c)
        for s in(-1,1):
            for i in range(17):k=r.uniform(.86,1.08);a=-1.2+i*2.4/17;b.box(s*2.08-.02,s*2.08+.02,a+.004,a+2.4/17-.004,.18,2.36+(.0 if 1 else 0),'holz',[q*k for q in H_])
        for i in range(n):k=r.uniform(.86,1.08);a=-2.1+i*4.2/n;b.box(a+.004,a+4.2/n-.004,-1.20,-1.16,.18,1.02,'holz',[q*k for q in H_])
        for q in(-2.06,2.06):b.box(q-.05,q+.05,-1.22,-1.12,.18,2.40,'holz_glatt',HL)
        b.box(-2.2,2.2,-1.52,-1.02,1.02,1.07,'holz_glatt',EICHE,bev=.008);b.box(-2.12,2.12,-1.22,-1.12,2.18,2.40,'holz_glatt',HL)
        with b.at(None,'innen' if 0 else None):b.poly([(-2.06,1.15,.18),(2.06,1.15,.18),(2.06,1.15,2.36),(-2.06,1.15,2.36)],'holz',srgb('#d8c3a0'));[b.poly([(s*2.05,-1.15,.18),(s*2.05,1.15,.18),(s*2.05,1.15,2.36),(s*2.05,-1.15,2.36)][::s],'holz',srgb('#d8c3a0')) for s in(-1,1)]
        # Dach mit rot-weisser Markise
        for s in(-1,1):b.poly([(-2.35,s*1.45,2.36),(2.35,s*1.45,2.36),(2.35,0,3.02),(-2.35,0,3.02)][::-s],'biber',(.9,.55,.45));b.poly([(-2.35,s*1.45,2.33),(2.35,s*1.45,2.33),(2.35,0,2.99),(-2.35,0,2.99)][::s],'holz',HL)
        for s in(-1,1):
            b.poly([(s*2.10,-1.2,2.34),(s*2.10,1.2,2.34),(s*2.10,0,2.92)][::s],'holz',H_)
            for t in(-1,1):b.zug([V(s*2.36,t*1.47,2.34),V(s*2.36,0,3.01)],.035,'holz_glatt',HL,4)
        m=14
        for i in range(m):
            a,e=-2.1+i*4.2/m,-2.1+(i+1)*4.2/m;c=srgb('#c8321f') if i%2 else srgb('#f5f1e6');b.poly([(a,-2.05,1.98),(e,-2.05,1.98),(e,-1.21,2.32),(a,-1.21,2.32)],'stoff',c);b.poly([(a,-2.05,1.975),(e,-2.05,1.975),(e,-1.21,2.315),(a,-1.21,2.315)][::-1],'stoff',c);b.poly([(a,-2.05,1.82),((a+e)/2,-2.05,1.77),(e,-2.05,1.82),(e,-2.05,1.98),(a,-2.05,1.98)],'stoff',c);b.poly([(a,-2.049,1.82),((a+e)/2,-2.049,1.77),(e,-2.049,1.82),(e,-2.049,1.98),(a,-2.049,1.98)][::-1],'stoff',c)
        for q in(-2.05,2.05):b.rohr((q,-2.04,1.98),(q,-1.22,1.72),.012,'metall_matt',None,5)
        # Schild auf dem Dach
        b.box(-1.75,1.75,-.30,-.24,2.86,3.52,'lack_matt',HL,bev=.012);b.text('ERDBEEREN',.27,'lack',srgb('#b8281c'),.012,'Inter-Black',x=0,y=-.30,z=3.17);b.text('& SPARGEL AUS DER REGION',.115,'lack',srgb('#2f5b32'),.008,'Inter-Bold',x=0,y=-.30,z=2.98);[b.box(q-.03,q+.03,-.26,-.20,2.6,3.0,'holz_glatt',NU) for q in(-1.3,1.3)]
        # Auslage: Schalen mit Erdbeeren, Kisten mit Spargel
        for i in range(10):
            for j in range(2):
                X,Y=-1.95+i*.235,-1.40+j*.21;b.box(X-.095,X+.095,Y-.075,Y+.075,1.07,1.12,'kunststoff',srgb('#3d8a5a'))
                with b.at(None,'nah'):
                    for k in range(7):b.dreh([(0,-.022),(.014,-.012),(.020,.006),(.012,.020),(0,.022)],'kunststoff',[q*r.uniform(.8,1.15) for q in srgb('#c4231b')],6,(X+r.uniform(-.065,.065),Y+r.uniform(-.045,.045),1.128+r.uniform(0,.028)))
        for i in range(3):
            X=.70+i*.55;b.box(X-.23,X+.23,-1.45,-1.10,1.07,1.13,'holz_glatt',EICHE)
            for k in range(11):b.rohr((X-.20+k*.040,-1.43,1.145+(k%2)*.02),(X-.20+k*.040,-1.17,1.145+(k%2)*.02),.013,'kunststoff',srgb('#efe6cf') if i<2 else srgb('#6f9a48'),6)
        b.cbox(1.75,.2,.18,.35,.35,.9,'holz_glatt',EICHE);b.cbox(-.4,-1.2,1.07,.30,.22,.10,'lack',ANT,bev=.01);b.dreh([(.13,0),(.13,.012),(0,.012)],'metall',None,16,(-.4,-1.2,1.17))
        with b.at(T(-1.45,-2.35,-.02,-12)):b.box(-.30,.30,-.03,.0,.05,.98,'holz_glatt',NU,bev=.01);b.box(-.26,.26,-.036,-.03,.12,.92,'lack_matt',srgb('#22282b'));[b.text(t,h,'lack_matt',c,.002,'Inter-Bold',x=0,y=-.037,z=q) for t,h,c,q in(('Heute',.075,WEI,.78),('500 g',.10,WEI,.60),('3,50 €',.12,GELB_,.42),('Naschen kostet',.045,WEI,.28),('auch.',.045,WEI,.21))]
        b.licht((0,-1.0,2.15),'#ffdca8',5.5,2.0,name='bude');kol(b,-2.15,2.15,-1.5,1.25,-.3,2.6)
def parkplatz(b,r):
    IN=unary_union(list(INSELN.values()));FL=PLATZ.difference(IN.buffer(-.10));B=buchten();alle=[q for v in B.values() for q in v]
    belag(b,FL,'asphalt',hz,ASP,raster=2.,kante=.20)
    with b.at(None,'kol_asphalt'):belag(b,PLATZ,'k',hz,raster=2.)
    b.frei(PLATZ.buffer(.4))
    # Ausgebesserte Stellen und Oelflecken: matte dunkle Flicken
    with b.at(None,'nah'):
        for x,y,w,l,a in((14.2,-9.4,2.2,6.5,3),(30.6,-24.,1.5,9.,0),(76.4,-13.,1.8,7.5,-2),(92.5,-30.2,8.,1.6,2),(-3.,-24.,1.3,5.,0),(45.,-22.,1.6,8.5,1)):belag(b,affine_transform(sbox(-w/2,-l/2,w/2,l/2),[math.cos(math.radians(a)),-math.sin(math.radians(a)),math.sin(math.radians(a)),math.cos(math.radians(a)),x,y]),'asphalt',hz,ASP2,.004,rot=.7)
        for q in alle:
            if r.random()<.55 and q['art'] not in('wagen','lade'):
                h=np.array(q['h']);p=np.array(q['m'])+h*r.uniform(.6,1.5);e=[]
                for k in range(11):a=k*.571;e.append(p+r.uniform(.10,.30)*np.array([math.cos(a),math.sin(a)*r.uniform(.8,1.3)]))
                belag(b,Polygon(e).buffer(.05).buffer(0),'asphalt',hz,srgb('#3f3f43'),.005)
        # Ablaeufe
        for x,y in((14.2,-20.),(31.,-13.5),(60.2,-22.),(76.8,-24.),(93.6,-14.),(-2.6,-14.),(45.3,-13.5)):b.box(x-.25,x+.25,y-.17,y+.17,hz(x,y)-.05,hz(x,y)+.006,'metall_matt',srgb('#4a4c4e'));[b.box(x-.21+k*.06,x-.185+k*.06,y-.13,y+.13,hz(x,y)+.005,hz(x,y)+.009,'lack_matt',ANT2) for k in range(8)]
    # ---- Linien
    LI=[]
    for v in B.values():
        for i,q in enumerate(v):
            e=np.array(q['ecke']);d,h=np.array(q['d']),np.array(q['h']);LI.append(LineString([e,e+h*q['l']]))
            if i==len(v)-1:LI.append(LineString([e+d*q['w'],e+d*q['w']+h*q['l']]))
    for x,y0,y1 in((5.75,-13.4,-25.9),(22.65,-13.4,-25.9),(68.25,-11.8,-26.3),(85.3,-19.4,-26.9),(102.2,-11.8,-26.8)):LI.append(LineString([(x,y0),(x,y1)]))
    belag(b,unary_union([q.buffer(.055,cap_style=2) for q in LI]),'markierung',hz,WEISS,.011,raster=8.)
    # Sperrflaeche, Lade- und Mopedplaetze, Symbole
    for v in B.values():
        for q in v:
            x,y=q['m'];w=math.degrees(math.atan2(q['h'][1],q['h'][0]))-90
            if q['art']=='sperr':
                R_=sbox(x-1.2,y-2.4,x+1.2,y+2.4);belag(b,unary_union([LineString([(x-4+k*.9,y-3.6),(x+3.2+k*.9,y+3.6)]).buffer(.07,cap_style=2) for k in range(-6,8)]).intersection(R_),'markierung',hz,WEISS,.012,raster=50.)
            if q['art']=='lade':belag(b,sbox(x-1.15,y-2.40,x+1.15,y+2.40),'markierung',hz,GRUEN,.008);_figur(b,x,y+.35,0,stecker(),1.15,WEISS);bodentext(b,'E-Auto',.30,(x,y-1.25,0),hz,.014,c=WEISS)
            if q['art']=='moped':belag(b,sbox(x-1.15,y-2.40,x+1.15,y+2.40),'markierung',hz,srgb('#c4571c'),.008);bodentext(b,'MOPED',.42,(x,y-1.75,0),hz,.014,'Inter-Black',c=WEISS)
            if q['art']=='rolli':_figur(b,x,y,w,rollstuhl(),1.15,WEISS)
            if q['art']=='kind':_figur(b,x,y-.0,w,affine_transform(familie(),[1,0,0,1,0,-.6]),1.05,WEISS)
    # Zebrastreifen: vom Eingang und am Nachbarmarkt
    for x0,x1,y0,n in((56.4,59.2,-5.1,7),(79.0,81.4,-5.6,14)):[belag(b,sbox(x0,y0-.95*k-.5,x1,y0-.95*k),'markierung',hz,WEISS,.012,raster=50.) for k in range(n)]
    # Fahrpfeile
    for x,y,w in((43.4,-35.,90),(47.6,-29.6,-90),(43.4,-24.,90),(47.6,-18.5,-90),(20.,-9.3,180),(33.,-9.3,180),(12.,-7.6,0),(27.,-7.6,0),(14.2,-17.,-90),(31.,-21.,90),(-2.6,-22.,-90),(60.,-17.,90),(76.6,-20.,-90),(93.4,-21.,90),(5.,-30.3,0),(22.,-28.2,180),(72.,-30.6,0),(90.,-28.8,180)):pfeil(b,x,y,w,hz,2.2,.012,c=WEISS)
    linie(b,[(45.5,-27.),(45.5,-40.6)],.12,hz,.012,strich=(1.2,.8),c=WEISS);belag(b,unary_union([sbox(45.8+k*.62,-41.0,46.16+k*.62,-40.55) for k in range(6)]),'markierung',hz,WEISS,.012,raster=50.)
    # ---- Inseln: Bord, Rasen, Buesche, Kugelbaeume
    hi=lambda x,y:_bil(_G,x,y)+.13
    for n,P in INSELN.items():
        P=P.buffer(-.3).buffer(.3,6);belag(b,P.buffer(-.10),'gras',hi,RASEN,raster=1.5)
        q=np.array(P.exterior.coords)[:-1];q=q if P.exterior.is_ccw else q[::-1]
        with b.at(None,'nah'):bord(b,list(map(tuple,q)),lambda x,y:_bil(_G,x,y)+.01,.12,.125,'bordstein',srgb('#b0ada6'),1.,zu=True)
        belag(b,P.difference(P.buffer(-.13)),'bordstein',lambda x,y:_bil(_G,x,y)+.128,srgb('#b0ada6'),raster=3.,kante=.16)
        with b.at(None,'kol_grass'):belag(b,P,'k',hi,raster=3.,kante=.3)
    with b.at(None,'nah'):
        for n,m in(('sued',60),('mitte',190),('nord',200),('kopf',110)):
            P=INSELN[n].buffer(-.28);x0,y0,x1,y1=P.bounds;k=0
            while k<m:
                x,y=r.uniform(x0,x1),r.uniform(y0,y1)
                if not P.contains(Point(x,y)):continue
                k+=1;z=hi(x,y);t=r.random()
                if t<.84:grasbusch(b,x,y,z-.02,r.uniform(.22,.52),r,3)
                else:busch(b,x,y,z-.03,r.uniform(.28,.46),r,r.choice(['bluete','bluete','laub','buchs']),34)
        for n,pf in(('mitte',[(39.8,-21.6),(39.95,-29.2)]),('nord',[(50.8,-20.5),(50.85,-31.4)])):hecke(b,pf,.75,.62,lambda x,y:hi(x,y)-.02,'buchs',.55,7)
    for x,y,s in((36.6,-35.4,1),(50.9,-17.0,2),(53.3,-35.2,3),(-8.1,-34.9,4),(120.1,-12.6,5),(118.6,-22.,6)):kugelbaum(b,x,y,hi(x,y),2.0+.1*(s%3),1.05+.07*(s%3),s);zylkol(b,x,y,hi(x,y)-.3,.11,2.2)
    # niedrige Mauer zur Suedzufahrt
    b.box(-10.36,-10.12,-32.8,-17.6,-.8,max(hz(-10,-18),hz(-10,-32))+.30,'betonwand',srgb('#9b978f'),bev=.012);kol(b,-10.36,-10.12,-32.8,-17.6,-.8,.6)
    # ---- Masten nach Luftbild
    for x,y,rz,a in((5.75,-19.7,90,2),(27.9,-19.7,90,1),(35.4,-34.4,180,1),(50.75,-33.9,-90,2),(68.25,-15.35,90,2),(85.3,-23.2,90,2),(102.2,-19.3,90,2),(-8.9,-33.6,180,1),(118.4,-27.3,90,1)):
        auf=any(P.contains(Point(x,y)) for P in INSELN.values());z=hi(x,y) if auf else hz(x,y);lampe(b,x,y,z-.02,7.0,rz,a,name='parkplatz',e=36.,r=20.,aus=1.0);zylkol(b,x,y,z-.3,.13,6.)
        if not auf:b.dreh([(.24,-.2),(.24,.55),(.21,.60),(0,.60)],'betonwand',srgb('#a6a29a'),16,(x,y,z));b.dreh([(.243,.30),(.243,.45)],'lack',GELB_,16,(x,y,z))
    # ---- Wagenhaeuschen, Verkaufsbude
    haeuschen(b,20.25,-18.4,4.9,4.5,90,4,3,(9,6,10,4));haeuschen(b,85.6,-14.1,6.2,5.0,0,6,4,(8,11,5,9,7,3));erdbeerbude(b,36.7,-17.9,0,r)
    # ---- Ladesaeule
    x=5.0;z=hz(x,-1.2)
    with b.at(T(x,-1.05,z)):
        b.box(-.34,.34,-.24,.24,-.1,.14,'betonwand',srgb('#9b978f'),bev=.015);b.box(-.21,.21,-.13,.13,.14,1.62,'lack',WEI,bev=.03);b.box(-.17,.17,-.139,-.12,1.10,1.42,'lack',ANT2);b.box(-.14,.14,-.143,-.138,1.14,1.38,'leucht_weich',srgb('#8fd0ff'));b.box(-.212,.212,-.132,.132,.86,.93,'leucht_nacht',srgb('#3dd07a'));b.text('STROM',.06,'lack',srgb('#1f5a3a'),.004,'Inter-Black',x=0,y=-.131,z=.70)
        for s in(-1,1):b.rohr((s*.20,0,.78),(s*.27,0,.78),.045,'lack',ANT2,10);b.zug([V(s*.26,0,.74),V(s*.40,-.05,.30),V(s*.36,-.08,.18),V(s*.27,-.02,.45),V(s*.23,0,1.02)],.014,'gummi',GU,6)
        kol(b,-.34,.34,-.24,.24,-.1,1.6)
    # ---- Schilder: Parkscheibe, Einfahrt
    def mast(x,y,rz,Z):
        z=hi(x,y) if any(P.contains(Point(x,y)) for P in INSELN.values()) else hz(x,y)
        with b.at(T(x,y,z,rz)):
            b.rohr((0,0,-.2),(0,0,2.72),.030,'metall',None,10);b.box(-.30,.30,-.045,-.025,2.02,2.62,'lack',srgb('#1552a0'),bev=.004);b.text('P',.38,'lack',srgb('#ffffff'),.003,'Inter-Bold',x=0,y=-.046,z=2.13);b.box(-.30,.30,-.045,-.025,1.52,1.98,'lack',WEI,bev=.004)
            for k,(t,h) in enumerate(Z):b.text(t,h,'lack_matt',SCHW,.003,'Inter-Bold',x=0,y=-.046,z=1.86-k*.105)
            b.poly([(-.30,-.0245,1.52),(-.30,-.0245,2.62),(.30,-.0245,2.62),(.30,-.0245,1.52)],'metall_matt',None)
        zylkol(b,x,y,z-.2,.06,2.4)
    mast(40.0,-31.0,-90+180,(('Nur für Kunden',.055),('mit Parkscheibe',.055),('90 Minuten',.07),('Mopeds: 91',.05)));mast(51.0,-28.4,90,(('Schritt fahren',.058),('Gilt auch',.055),('auf einem Rad',.055)))
def freie_autos():
    """Buchten, in denen ein Auto stehen darf, in Weltkoordinaten: [(x,z,yaw,nr)]"""
    L=[]
    for k,v in buchten().items():
        for q in v:
            if q['art'] in('moped','sperr','wagen'):continue
            L.append((q['m'],q['h'],k,q['art']))
    return L
def autos(ziel=None):
    pf=R+'/game/baked/leben/parkend.bin';F=np.fromfile(pf,'<f4').reshape(-1,5);d=F[:,:2]-S0;x,y=d@EX,d@EY;import shapely
    U=PLATZ.buffer(1.4);drin=shapely.contains_xy(U,x,y);r=random.Random(71);N=[];W=dict(vorn=.72,b_w=.6,b_o=.6,a_o=.5,a_w=.4,insel=.75,c_w=.8,c_o=.8,c_wg=.5,c_og=.75,d_w=.75,d_o=.7,e_w=.6,e_o=.5,ost=.5,strasse=.28,strasse2=.42,wand=.3)
    for m,h,k,art in freie_autos():
        if r.random()>W[k]*(1. if art!='lade' else .7):continue
        s=1 if r.random()<.66 else -1;hx,hy=h[0]*s,h[1]*s;q=np.array(m)+np.array(h)*r.uniform(-.18,.22)+np.array([-h[1],h[0]])*r.uniform(-.14,.14);w=r.gauss(0,.022);hx,hy=hx*math.cos(w)-hy*math.sin(w),hx*math.sin(w)+hy*math.cos(w);p=S0+EX*q[0]+EY*q[1];v=EX*hx+EY*hy
        typ=r.choices((0,1,2,3,4,5),(22,24,20,20,9,3))[0]
        if typ==5 and k in('vorn',):typ=3
        N.append((p[0],p[1],math.atan2(-v[0],-v[1]),typ,2))
    G=np.concatenate([F[~drin],np.array(N,'<f4').reshape(-1,5)]).astype('<f4');G.tofile(ziel or pf);print(f'Edeka-Parkplatz: {int(drin.sum())} alte Autos weg, {len(N)} in echten Buchten, gesamt {len(G)}')
if __name__=='__main__':
    if 'autos' in sys.argv[1:]:autos(sys.argv[2] if len(sys.argv)>2 else None)
    else:print(__doc__)
