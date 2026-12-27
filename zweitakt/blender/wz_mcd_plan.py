"""McDonald's innen: ORTE. Eine Quelle fuer Raum-Modell (wz_mcd_innen.py) und Spiel (game/data/mcd_plaetze.json).
Aufruf: python3 blender/wz_mcd_plan.py     schreibt game/data/mcd_plaetze.json und prueft Gaenge, Plaetze und Wege auf einem 5-cm-Raster.
Alles lokal wie im Gebaeude: x entlang der Front, y = 0 Front .. 12,2 McDrive-Seite, Hoehen ueber dem Fussboden innen (F0 = 0,20 ueber dem Modellnullpunkt).
Winkel in Grad, 0 = +x, 90 = +y, gegen den Uhrzeiger: immer die Richtung, in die die FIGUR schaut, die dort steht oder sitzt.
Zeichen im Feld "stand": B = auf den Fotos zu sehen, G = gerechnet, O = offen, nur Vorschlag (leicht zu tauschen)."""
import json,math,os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# ---------------------------------------------------------------- Moebel
# Zweisitzer: (x, y, blick, farbe, laenge, tiefe, stand)
BAENKE=[(.85,.50,90,'strich',1.2,.6,'B'),(.85,1.62,270,'gelb',1.2,.6,'B'),
        (.95,2.45,90,'strich',1.2,.6,'O'),(.95,3.65,270,'gelb',1.2,.6,'O'),
        (.95,4.45,90,'strich',1.2,.6,'B'),(.95,5.80,270,'gelb',1.2,.6,'B'),
        (1.75,10.10,270,'rot',1.2,.6,'B'),(3.00,10.10,270,'strich',1.2,.6,'O'),
        (8.79,.92,0,'strich',1.2,.5,'B'),(10.08,.92,180,'gelb',1.2,.5,'B'),(10.58,.92,0,'hell',1.2,.5,'B'),
        (11.79,.92,180,'strich',1.2,.5,'B'),(12.28,.92,0,'hell',1.2,.5,'O'),(13.53,.92,180,'gelb',1.2,.5,'B')]
# Tisch: (x, y, laenge x, tiefe y, stand)
T_ECKE=[(.85,1.06,1.2,.70,'B'),(.95,3.05,1.2,.70,'O'),(.95,5.12,1.2,.70,'B')]
T_HINTEN=[(1.75,9.62,.62,.62,'O'),(3.00,9.62,.62,.62,'O')]
IX=[6.74,7.39,8.32,8.97,9.88,10.53];IS=['B','B','B','B','G','G']
YV,YH=3.10,5.53                                             # Tischreihen vor und hinter der Bankinsel
RX=[11.95,13.10];RY=[3.45,5.55]                             # Tische zwischen Insel und Trennwand (O)
T_FRONT=[(9.44,.92,.70,1.2,'B'),(11.18,.92,.70,1.2,'B'),(12.90,.92,.70,1.2,'B')]
T_GRUPPE=(15.90,.975,3.4,.75,'O')
INSEL=dict(x0=6.27,x1=10.92,y0=3.54,y1=4.92,steg=.28,stueck=1.55)
TAFELN=[(6.99,8.14,4.23,1.19,2.81),(8.44,9.70,4.23,1.19,2.81),(4.90,6.05,8.25,1.17,2.85),(6.40,7.65,8.25,1.17,2.85)]
SAEULEN=[(3.32,3.48),(4.33,3.48),(3.27,5.70),(4.25,5.70)]
HOCKER=[(14.40,1.62),(15.02,1.80),(15.66,1.66),(17.00,1.92),(17.88,.98)];HOCKER_DEKO=[(14.60,.40),(15.60,.40),(16.60,.40)]
RUHE=.38                                                    # Stuhlmitte vor der Tischmitte, wenn keiner sitzt
SITZT=.50                                                   # ... wenn jemand sitzt
# ---------------------------------------------------------------- Hindernisse fuer die Pruefung (x0,x1,y0,y1)
def koerper():
    K=[(-.1,0.16,0,12.2),(-.1,3.86,-.1,.16),(5.94,18.9,-.1,.16),(.12,4.32,10.5,12.2),(4.32,7.82,7.96,12.2),(7.82,13.20,9.86,12.2),(13.20,14.65,10.05,12.2),(14.65,17.4,12.0,12.2),
       (14.80,14.95,3.10,8.10),(14.95,18.9,3.75,8.1),(.12,.42,4.15,4.72),(17.35,18.9,8.1,12.2),(15.57,17.35,10.6,11.1),(18.90,19.05,0,3.2),
       (INSEL['x0'],INSEL['x1'],INSEL['y0'],INSEL['y1']),(7.10,8.35,.12,.80),(8.4,13.6,.12,.30),(.12,.42,8.35,8.65),(.45,1.25,9.0,9.75)]
    for x,y,b,f,l,t,_ in BAENKE:K.append((x-l/2,x+l/2,y-t/2,y+t/2) if b in(90,270) else (x-t/2,x+t/2,y-l/2,y+l/2))
    for x,y in SAEULEN:K.append((x-.33,x+.33,y-.17,y+.17))
    for a in(3.65,5.75):K.append((a,a+.8 if a>5 else a+.70,.20,.24))
    return K
# ---------------------------------------------------------------- Plaetze
def orte():
    TI=[];P=[];ST=[]
    def tisch(x,y,lx,ly,stand,gang,stell,nummer=None,hoch=.75,ecken='tisch'):
        TI.append(dict(nr=len(TI)+1,mitte=[x,y],masse=[lx,ly],hoch=hoch,nummer=nummer or [x,y],tablett=[],gang=gang,stell=stell,stand=stand));return TI[-1]
    def platz(t,art,ort,blick,gang,tab,weg=(),hoch=.45,ruhe=None,raus=0.,stand='B',farbe=''):
        n=len(P)+1;t['tablett'].append([round(tab[0],3),round(tab[1],3),blick])
        q=dict(nr=n,tisch=t['nr'],art=art,ort=[round(v,3) for v in ort],blick=blick,hoch=hoch,gang=[round(v,3) for v in gang],weg=[[round(v,3) for v in w] for w in weg],tablett=len(t['tablett'])-1,stand=stand)
        if art in('stuhl','hocker'):
            ST.append(dict(nr=len(ST)+1,art=art,ruhe=[round(v,3) for v in ruhe],blick=blick,farbe=farbe,stand=stand));q['stuhl']=len(ST);q['raus']=raus
        P.append(q);return q
    # Fensterseite: Bank, Tisch, Bank; Einstieg vom Gang (rechts)
    for i,(x,y,lx,ly,s) in enumerate(T_ECKE):
        t=tisch(x,y,lx,ly,s,[2.02,y],[1.86,y])
        for b in(BAENKE[2*i],BAENKE[2*i+1]):
            sg=1 if b[2]==90 else -1
            for dx in(.30,-.30):platz(t,'bank',(b[0]+dx,b[1]+sg*.02),b[2],(2.02,b[1]),(x+dx,y-sg*.185),[(b[0]+.60,b[1]+sg*.02)],stand=b[6])
    for i,(x,y,lx,ly,s) in enumerate(T_HINTEN):
        t=tisch(x,y,lx,ly,s,[x,8.90],[x,9.08],[x+.255,y-.16]);b=BAENKE[6+i];g=(2.375,9.20) if i==0 else (3.72,9.35)
        platz(t,'bank',(b[0],b[1]-.02),270,g,(x,y+.155),[(b[0]+.54,b[1]-.10)],stand=b[6])
    # Bankinsel vorn (Blick -y) und hinten (Blick +y), je Tisch ein Bankplatz und ein Stuhl
    FV=['braun','gelb','braun','strich','gelb','strich'];FH=['gelb','gelb','braun','braun','gelb','strich']
    for r in(0,1):
        y=(YV,YH)[r];sg=(-1,1)[r]                            # sg: Richtung vom Bankruecken zum Tisch
        yb=INSEL['y0']+.27 if r==0 else INSEL['y1']-.27
        for i,x in enumerate(IX):
            m=(6.05,7.855,7.855,9.425,9.425,11.26)[i];rand=i in(0,5)
            t=tisch(x,y,.62,.62,IS[i],[m,(2.90,5.73)[r]] if rand else [m,(1.98,6.86)[r]],[m,(2.90,5.73)[r]] if rand else [m,(2.36,6.27)[r]],[x-.255 if i%2 else x+.255,y])
            bl=270 if r==0 else 90
            ein=[(6.33,yb)] if i<2 else [(10.86,yb)] if i>3 else [(m,(2.45,6.18)[r]),(m,yb-sg*-.02)]
            g=(5.93,yb+sg*.05) if i<2 else (11.28,yb+sg*.05) if i>3 else (m,(1.98,6.86)[r])
            platz(t,'bank',(x,yb),bl,g,(x,y-sg*.155),ein,stand=IS[i])
            platz(t,'stuhl',(x,y+sg*SITZT),(bl+180)%360,(x,(1.90,7.08)[r]),(x,y+sg*.155),ruhe=(x,y+sg*RUHE),raus=(.12,.25)[r],stand=IS[i],farbe=(FV,FH)[r][i])
    FR=[['strich','gelb'],['strich','gelb'],['strich','gelb'],['strich','gelb']];k=0
    for y in RY:
        for x in RX:
            m=(11.33,13.76)[RX.index(x)];t=tisch(x,y,.62,.62,'O',[m,y],[m-(.1 if m>12 else -.1),y],[x+(.255 if m>12 else -.255),y])
            for sg in(-1,1):
                aussen=(y<4.5)==(sg<0);g=(x,(2.12,6.95)[y>4.5]) if aussen else (m,4.50)
                platz(t,'stuhl',(x,y+sg*SITZT),90 if sg<0 else 270,g,(x,y+sg*.155),ruhe=(x,y+sg*.42),raus=.22 if aussen else .12,stand='O',farbe=FR[k][sg>0])
            k+=1
    # Fassadenreihe: Baenke quer zur Front, Einstieg vom Gang (oben)
    for i,(x,y,lx,ly,s) in enumerate(T_FRONT):
        t=tisch(x,y,lx,ly,s,[x,1.95],[x,1.80])
        for b in(BAENKE[8+2*i],BAENKE[9+2*i]):
            sg=1 if b[2]==0 else -1
            for dy in(.30,-.30):platz(t,'bank',(b[0]-sg*.02,b[1]+dy),b[2],(b[0]+sg*.16,1.95),(x-sg*.185,y+dy),[(b[0]-sg*.02,b[1]+.60)],stand=b[6])
    x,y,lx,ly,s=T_GRUPPE;t=tisch(x,y,lx,ly,s,[16.3,2.30],[16.32,1.72],[15.9,y-.1])
    for i,(hx,hy) in enumerate(HOCKER):
        if i<4:platz(t,'hocker',(hx,1.60),270,(hx,2.42),(hx,y+.20),ruhe=(hx,hy),raus=.12,stand='B',farbe='streif')
        else:platz(t,'hocker',(hx-.04,.98),180,(18.42,.98),(hx-.50,.98),ruhe=(hx,hy),raus=.08,stand='O',farbe='streif')
    return TI,P,ST
def wuerfel():
    """Feste Koerper fuer die Kollision (ohne Stuehle): [x0,x1,y0,y1,z0,z1,art]. Schirme, Tafeln und Lampen haengen frei darueber und sperren nur die Kamera."""
    I=INSEL;K=[(.0,.16,0,12.2,0,3.4,'wand'),(-.1,3.86,-.05,.16,0,3.4,'wand'),(5.94,18.95,-.05,.16,0,3.4,'wand'),(3.86,5.94,-.05,.16,2.38,3.4,'wand'),
       (.12,4.32,10.5,10.7,0,3.4,'wand'),(4.32,7.82,9.4,9.6,0,3.4,'wand'),(4.32,7.82,7.96,9.4,0,1.05,'theke'),(4.22,4.32,9.4,10.6,0,3.4,'wand'),(7.72,7.82,9.4,10.8,0,3.4,'wand'),(7.82,9.5,10.7,10.9,0,3.4,'wand'),(9.4,9.5,10.8,11.4,0,3.4,'wand'),(9.4,13.97,11.33,11.5,0,3.4,'wand'),
       (7.82,11.83,9.98,10.68,0,.90,'theke'),(11.83,13.20,9.86,10.68,0,.90,'theke'),(11.75,13.15,10.0,10.5,.9,1.5,'theke'),(13.20,13.93,10.05,10.60,0,2.47,'theke'),(13.90,14.00,10.05,12.1,0,3.0,'wand'),(14.00,14.65,10.20,10.75,0,.90,'theke'),
       (13.9,18.95,12.0,12.2,0,3.4,'wand'),(17.35,17.5,8.1,12.1,0,3.4,'wand'),(15.57,17.35,10.6,11.1,0,3.4,'wand'),(14.80,17.4,7.95,8.10,0,3.4,'wand'),(14.80,14.95,3.10,8.10,0,3.3,'wand'),(14.95,22.1,3.75,3.90,0,3.4,'wand'),
       (18.90,19.05,0,2.60,0,3.4,'wand'),(18.95,22.1,2.45,2.60,0,3.4,'wand'),(21.9,22.05,2.5,3.9,0,3.4,'wand'),(7.10,8.35,.12,.80,0,1.55,'theke'),(8.4,12.0,.12,.30,0,3.2,'wand'),(.12,.42,4.15,4.72,0,3.3,'wand'),(.12,.42,8.35,8.65,0,3.3,'wand'),(.12,.30,9.05,10.15,0,3.1,'wand'),(.12,.27,2.1,4.15,0,1.09,'wand'),(.12,.27,4.75,5.96,0,1.09,'wand'),(.12,.27,7.16,8.26,0,1.09,'wand'),(.45,1.25,9.0,9.75,0,1.6,'theke'),
       (I['x0'],I['x1'],4.09,4.37,0,.62,'bank'),(6.99,8.14,4.13,4.33,1.19,2.81,'tafel'),(8.44,9.70,4.13,4.33,1.19,2.81,'tafel'),(4.90,6.05,8.15,8.35,1.17,2.85,'tafel'),(6.40,7.65,8.15,8.35,1.17,2.85,'tafel'),
       (3.62,4.38,.19,.25,0,2.45,'glas'),(5.72,6.56,.19,.25,0,2.45,'glas'),(I['x0'],I['x1'],3.58,4.09,0,.45,'bank'),(I['x0'],I['x1'],4.37,4.88,0,.45,'bank'),(I['x0'],I['x1'],3.98,4.48,.45,.92,'bank')]
    for x,y,b,f,l,t,_ in BAENKE:
        dx,dy=(l/2,t/2) if b in(90,270) else (t/2,l/2);K.append((x-dx,x+dx,y-dy,y+dy,0,.45,'bank'));s={90:(0,-1),270:(0,1),0:(-1,0),180:(1,0)}[b]
        K.append((x-dx,x+dx,y-dy,y-dy+.08,.45,.85,'bank') if s==(0,-1) else (x-dx,x+dx,y+dy-.08,y+dy,.45,.85,'bank') if s==(0,1) else (x-dx,x-dx+.08,y-dy,y+dy,.45,.85,'bank') if s==(-1,0) else (x+dx-.08,x+dx,y-dy,y+dy,.45,.85,'bank'))
    for x,y in SAEULEN:K+=[(x-.30,x+.30,y-.135,y+.135,0,.05,'saeule'),(x-.12,x+.12,y-.05,y+.05,.05,.87,'saeule'),(x-.36,x+.31,y-.13,y+.13,.87,2.20,'saeule')]
    return [[round(v,3) for v in k[:6]]+[k[6]] for k in K]
# Aufsteller (Werbekarte, 9,6 x 4,4 cm) auf ein paar Tischen: Tischnummer, Abstand zur Tischmitte, Drehung. Immer im freien Streifen neben den Tabletts,
# gegenueber der Seite, von der die Bedienung kommt, und nie dort, wo die Tischnummer steht. pruefe_schilder() rechnet es fuer jeden Tisch nach.
SCHILD=(.096,.044);TABLETT=(.386,.272)
SCHILDER=[(3,-.545,0.,90),(18,.255,0.,90),(21,-.255,0.,90),(22,0.,-.545,180),(24,0.,-.545,180),(25,1.00,-.24,180)]
def schilder(TI):
    T={t['nr']:t for t in TI};return [dict(tisch=n,ort=[round(T[n]['mitte'][0]+x,3),round(T[n]['mitte'][1]+y,3)],hoch=T[n]['hoch'],dreh=r) for n,x,y,r in SCHILDER]
def pruefe_schilder(D):
    """Schild gegen alle Tabletts (mindestens 2,5 cm Luft), die Tischnummer (5 cm) und die Tischkante (1,5 cm)"""
    def feld(o,m,g):a,b=(m if round(g/90)%2==0 else m[::-1]);return o[0]-a/2,o[0]+a/2,o[1]-b/2,o[1]+b/2
    def luft(a,b):return math.hypot(max(0,a[0]-b[1],b[0]-a[1]),max(0,a[2]-b[3],b[2]-a[3]))
    aus=[]
    for s in D['schilder']:
        t=next(t for t in D['tische'] if t['nr']==s['tisch']);q=feld(s['ort'],SCHILD,s['dreh']);k=feld(t['mitte'],t['masse'],0)
        tab=min(luft(q,feld(a,TABLETT,a[2]-90)) for a in t['tablett']);nu=luft(q,feld(t['nummer'],(.10,.10),0));ka=min(q[0]-k[0],k[1]-q[1],q[2]-k[2],k[3]-q[3])
        aus.append((s['tisch'],round(tab,3),round(nu,3),round(ka,3),tab>=.025 and nu>=.05 and ka>=.015))
    return aus
def daten():
    TI,P,ST=orte();S=[]
    for i,(x,y) in enumerate(SAEULEN):
        for r in(0,1):
            n=len(S)+1;s=-1 if r==0 else 1
            S.append(dict(nr=n,doppel=i+1,ort=[x,round(y+s*.085,3)],blick=90 if r==0 else 270,steh=[x,round(y+s*.74,3)],schirm=f'saeule{n}_schirm',halter=f'saeule{n}_halter',halter_seite='l' if r==0 else 'r',karte=f'saeule{n}_karte',bon=f'saeule{n}_bon',code=f'saeule{n}_code',schirm_mitte=1.66,schirm_masse=[.45,.80],stand='B' if r==0 else 'G'))
    for q in HOCKER_DEKO:ST.append(dict(nr=len(ST)+1,art='hocker',ruhe=list(q),blick=90,farbe='streif',stand='O'))
    return {"_":"Von blender/wz_mcd_plan.py geschrieben, nicht von Hand aendern. Alles lokal (x entlang der Front, y nach hinten), Winkel = Blickrichtung der Figur, 0 = +x, 90 = +y. Umrechnung nur mit mcd.welt() und mcd.welt_dreh().",
      "fassung":1,"n_nach_hinstellen":20.0,"ursprung":[476.98,55.40,-1194.30],"achse_x":[.785,.6194],"boden":.20,
      "raum":[.12,18.90,.12,12.08],"decke":3.30,
      "tueren":[{"nr":1,"mitte":[4.9,0],"breit":2.08,"hoch":2.38,"offen":True},{"nr":2,"mitte":[15.125,0],"breit":1.95,"hoch":2.45,"offen":False}],
      "absetzen":{"ort":[4.9,-2.5],"blick":270},"moped_ecke":{"ort":[12.9,-3.8],"blick":270},
      "saeulen":S,"tische":TI,"schilder":schilder(TI),"plaetze":P,"stuehle":ST,
      "rueckgabe":[{"nr":1,"ort":[7.72,.46],"steh":[7.72,1.22],"blick":270,"art":"station","hoch":.96,"klappe":[7.45,.80,.78],"ablage":[7.98,.46,.98]},{"nr":2,"ort":[.85,9.37],"steh":[1.65,8.78],"blick":125,"art":"wagen","hoch":1.05}],
      "kueche":{"start":[16.70,11.55],"ausgabe":[15.30,11.60],"weg":[[16.70,11.55],[15.10,11.50],[15.10,10.40],[14.15,9.0],[14.15,7.10]],"brett":[15.10,11.86,1.0]},
      "abholung":{"steh":[13.60,9.35],"blick":90,"ablage":[13.62,10.25,1.12]},"mccafe":{"steh":[[10.6,9.30],[12.4,9.20]],"blick":90,"hinter":[[9.9,11.0],[11.6,11.0]]},
      "gaenge":[[2.0,2.0],[5.4,2.0],[5.4,7.1],[13.76,7.1],[14.15,2.3]],
      "matten":[[3.97,.25,5.96,1.62]],"koerper":wuerfel()}
# ---------------------------------------------------------------- Pruefung
def pruefe(D,laut=True):
    import numpy as np
    from scipy import ndimage as nd
    h=.05;X=np.arange(0,19.05,h)+h/2;Y=np.arange(-3,12.2,h)+h/2;GX,GY=np.meshgrid(X,Y,indexing='ij');voll=np.zeros(GX.shape,bool)
    K=koerper()+[(t['mitte'][0]-t['masse'][0]/2,t['mitte'][0]+t['masse'][0]/2,t['mitte'][1]-t['masse'][1]/2,t['mitte'][1]+t['masse'][1]/2) for t in D['tische']]
    for s in D['stuehle']:x,y=s['ruhe'];r=.24 if s['art']=='stuhl' else .19;K.append((x-r,x+r,y-r,y+r))
    for a,b,c,d in K:voll|=(GX>a)&(GX<b)&(GY>c)&(GY<d)
    abst=nd.distance_transform_edt(~voll)*h;ok=True
    def frei(p):return float(abst[int(p[0]/h),int((p[1]+3)/h)])
    for r in(.25,.38,.44):
        lab,_=nd.label(abst>r);L=lab[int(4.9/h),int(1.0/h)] if r<.4 else lab[int(4.9/h),int(1.0/h)]
        zu=lambda p:lab[int(p[0]/h),int((p[1]+3)/h)]!=L
        aus=[('Platz',p['nr'],p['gang']) for p in D['plaetze'] if zu(p['gang'])]+[('Tisch',t['nr'],t['gang']) for t in D['tische'] if zu(t['gang'])]+[('Saeule',s['nr'],s['steh']) for s in D['saeulen'] if zu(s['steh'])]+[('Rueckgabe',s['nr'],s['steh']) for s in D['rueckgabe'] if zu(s['steh'])]+[('Kueche',i,p) for i,p in enumerate(D['kueche']['weg']) if zu(p)]+[('Abholung',0,D['abholung']['steh'])]*int(zu(D['abholung']['steh']))
        print('Koerper-Radius %.2f: nicht erreichbar %d'%(r,len(aus)),aus[:12]);ok&=r>.3 or not aus
    e=[(p['nr'],p['gang'],round(frei(p['gang']),2)) for p in D['plaetze'] if frei(p['gang'])<.30];print('Gangplaetze unter 0,30 m frei:',e);ok&=not e
    e=[(t['nr'],t['gang'],round(frei(t['gang']),2)) for t in D['tische'] if frei(t['gang'])<.30];print('Tische, Gang unter 0,30 frei:',e)
    e=pruefe_schilder(D);print('Aufsteller (Tisch, Luft zum Tablett, zur Nummer, zur Kante):',e);ok&=all(q[-1] for q in e)
    print(len(D['tische']),'Tische',len(D['plaetze']),'Plaetze',len(D['stuehle']),'bewegliche Stuehle/Hocker',len(D['saeulen']),'Schirme');return ok
if __name__=='__main__':
    D=daten();p=R+'/game/data/mcd_plaetze.json';ok=pruefe(D)
    def z(v,t=0):return json.dumps(v,ensure_ascii=False)
    aus='{\n'+',\n'.join('"%s": %s'%(k,'[\n  '+',\n  '.join(z(q) for q in v)+'\n]' if isinstance(v,list) and v and isinstance(v[0],(dict,list)) and len(v)>8 else z(v)) for k,v in D.items())+'\n}\n'
    json.loads(aus);open(p+'.neu','w').write(aus);os.replace(p+'.neu',p);print('geschrieben',p,'OK' if ok else 'MIT FEHLERN')
