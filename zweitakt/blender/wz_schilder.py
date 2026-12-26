"""Schilder-Atlas (4096x4096): alle Aufdrucke, Menuetafeln, Preistafeln, Ladenschilder. -> tex/schilder.png + tex/schilder.json {name:[u0,v0,u1,v1,breite/hoehe]}
Echte Orte tragen ihren echten Namen, immer als Wort in EINER Schrift (Inter Bold, Zusatz Inter Medium). Firmenlogos und Bildmarken werden nicht gezeichnet und
nicht durch andere Zeichen ersetzt. ACHTUNG: Namen, Reihenfolge und Groessen bestimmen die Lage im Atlas; wer sie aendert, muss alle Wahrzeichen neu backen.
Nur den Inhalt eines Schildes aendern ist frei."""
import os,json,math,random
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageEnhance,ImageOps
from wz_lib import OUT,RAW,MAP
D=OUT+'/tex';SP=RAW+'/wz_raw/speise_';ROT='#c8102e';GELB='#ffbc0d';ANT='#26282b'
INTER='/usr/share/fonts/opentype/inter/Inter-';FF={}
def F(st,px):
    if (st,px) not in FF:
        P={'b':INTER+'Bold.otf','m':INTER+'Medium.otf'};P['x']=P['k']=P['b'];P['r']=P['m']                       # nur zwei Schnitte
        import subprocess
        p=P.get(st) or subprocess.run(['fc-match','-f','%{file}',st],capture_output=True,text=True).stdout
        if not os.path.exists(p):p=subprocess.run(['fc-match','-f','%{file}','Inter:style=Bold'],capture_output=True,text=True).stdout
        FF[(st,px)]=ImageFont.truetype(p,px)
    return FF[(st,px)]
SCH={}
def schild(n,w,h):
    def f(fn):SCH[n]=(w,h,fn);return fn
    return f
def txt(d,xy,t,st,px,c='#ffffff',an='mm',maxw=None):
    f=F(st,px)
    while maxw and px>6 and d.textlength(t,font=f)>maxw:px-=2;f=F(st,px)
    d.text(xy,t,font=f,fill=c,anchor=an);return d.textlength(t,font=f)
def verl(w,h,a,b,hor=False):
    a=np.array(Image.new('RGB',(1,1),a).getpixel((0,0)),float);b=np.array(Image.new('RGB',(1,1),b).getpixel((0,0)),float);t=np.linspace(0,1,w if hor else h)[:,None];c=(a*(1-t)+b*t);im=np.tile(c[None] if hor else c[:,None],(h,1,1) if hor else (1,w,1));return Image.fromarray(im.astype(np.uint8))
def essen(im,n,cx,cy,s,sat=1.55):
    p=Image.open(SP+n+'.png').convert('RGBA');p=p.crop(p.getbbox());k=s/max(p.size);p=p.resize((max(1,int(p.width*k)),max(1,int(p.height*k))),Image.LANCZOS);a=p.getchannel('A');q=ImageEnhance.Contrast(ImageEnhance.Color(p.convert('RGB')).enhance(sat)).enhance(1.12);q.putalpha(a)
    sh=Image.new('RGBA',im.size,(0,0,0,0));e=ImageDraw.Draw(sh);e.ellipse((cx-p.width*.42,cy+p.height*.42,cx+p.width*.42,cy+p.height*.56),fill=(0,0,0,110));sh=sh.filter(ImageFilter.GaussianBlur(s*.04));im.paste(Image.alpha_composite(im.convert('RGBA'),sh).convert('RGB'),(0,0));im.paste(q,(int(cx-p.width/2),int(cy-p.height/2)),q)
def preis(d,x,y,p,px,c='#ffffff',an='rm'):txt(d,(x,y),p+' €','x',px,c,an)

# --- McDonald's innen: 5 Bildschirme
MENU=[[('burger2','Doppel-Cheese','6,49'),('pommes','Pommes groß','3,79')],[('burger1','Hamburger Royal','5,29'),('cola','Cola 0,4 l','2,99')],[('eis','Eisbecher Schoko','2,79'),('kaffee','Kaffee groß','2,49')],[('burger1','Chicken Classic','4,99'),('burger2','Big Doppel','6,99')],[('pommes','Pommes & Dip','3,49'),('burger1','Veggie Burger','5,19')]]
for k in range(5):
    @schild(f'mcd_menu{k}',512,288)
    def _(im,d,k=k):
        w,h=im.size;im.paste(verl(w,h,['#2a1c14','#8f1017','#3b2413','#1d2a1d','#8f1017'][k],['#120c09','#4e060b','#170d07','#0c130c','#4e060b'][k]))
        for j,(b,t,p) in enumerate(MENU[k]):
            x=w*(.27+.46*j);essen(im,b,x,h*.42,h*.60);d=ImageDraw.Draw(im);txt(d,(x,h*.80),t,'b',int(h*.075),maxw=w*.42);txt(d,(x,h*.91),p+' €','x',int(h*.095),GELB)
        txt(d,(w*.5,h*.075),['MENÜS','BURGER','SÜSSES','NEU BEI UNS','SNACKS'][k],'x',int(h*.075),GELB)
@schild('mcd_kiosk',216,384)
def _(im,d):
    w,h=im.size;im.paste(verl(w,h,'#ffffff','#f1ede6'));d=ImageDraw.Draw(im);d.rectangle((0,0,w,h*.13),fill=ROT);txt(d,(w*.5,h*.068),'Hier bestellen','b',int(h*.040))
    for i,(n,t) in enumerate((('burger2','Burger'),('pommes','Beilagen'),('cola','Getränke'),('eis','Desserts'),('kaffee','Kaffee'),('burger1','Menüs'))):
        x=w*(.27+.46*(i%2));y=h*(.255+.235*(i//2));d.rounded_rectangle((x-w*.21,y-h*.105,x+w*.21,y+h*.115),8,fill='#ffffff',outline='#ded8ce');essen(im,n,x,y-h*.015,h*.145);d=ImageDraw.Draw(im);txt(d,(x,y+h*.092),t,'b',int(h*.030),'#292929')
    d.rounded_rectangle((w*.06,h*.875,w*.94,h*.965),10,fill=GELB);txt(d,(w*.5,h*.92),'Bestellung starten','b',int(h*.036),'#292929')
for k in range(3):
    @schild(f'mcd_drive{k}',360,640)
    def _(im,d,k=k):
        w,h=im.size;im.paste(verl(w,h,'#1f1f21','#0f0f10'));d=ImageDraw.Draw(im);d.rectangle((0,0,w,h*.075),fill=[GELB,ROT,GELB][k]);txt(d,(w*.5,h*.039),['MENÜS','BURGER & SNACKS','SÜSSES & KAFFEE'][k],'x',int(h*.034),['#292929','#ffffff','#292929'][k])
        L=[[('burger2','Doppel-Cheese-Menü','9,99'),('burger1','Royal-Menü','9,49'),('pommes','Pommes groß','3,79')],[('burger1','Hamburger Royal','5,29'),('burger2','Big Doppel','6,99'),('cola','Cola 0,4 l','2,99')],[('eis','Eisbecher Schoko','2,79'),('kaffee','Kaffee groß','2,49'),('cola','Eistee Pfirsich','2,99')]][k]
        for j,(b,t,p) in enumerate(L):
            y=h*(.215+.285*j);essen(im,b,w*.30,y,h*.215);d=ImageDraw.Draw(im);txt(d,(w*.55,y-h*.035),t,'b',int(h*.027),an='lm',maxw=w*.43);txt(d,(w*.57,y+h*.022),p+' €','x',int(h*.050),GELB,'lm');d.line((w*.06,y+h*.140,w*.94,y+h*.140),fill='#3a3a3c',width=2)
        txt(d,(w*.5,h*.965),'Alle Preise inkl. MwSt.','r',int(h*.017),'#9a9a9a')
@schild('mcd_terminal',256,320)
def _(im,d):
    w,h=im.size;im.paste(verl(w,h,'#153d24','#0c2616'));d=ImageDraw.Draw(im);txt(d,(w*.5,h*.10),'Deine Bestellung','b',int(h*.065));z=[('1x Doppel-Cheese-Menü','9,99'),('1x Pommes groß','3,79'),('1x Eisbecher Schoko','2,79')]
    for i,(a,b) in enumerate(z):txt(d,(w*.06,h*(.26+.12*i)),a,'m',int(h*.044),an='lm');txt(d,(w*.94,h*(.26+.12*i)),b,'m',int(h*.044),an='rm')
    d.line((w*.06,h*.62,w*.94,h*.62),fill='#ffffff',width=2);txt(d,(w*.06,h*.72),'Summe','x',int(h*.07),an='lm');txt(d,(w*.94,h*.72),'16,57 €','x',int(h*.075),GELB,'rm');txt(d,(w*.5,h*.90),'Bitte weiterfahren','b',int(h*.055),GELB)
def tafel(n,w,h,bg,t,c='#ffffff',st='b',px=.5,rand=None,rad=0,pf=None):
    @schild(n,w,h)
    def _(im,d):
        w,h=im.size;d.rectangle((0,0,w,h),fill=bg)
        if rand:d.rounded_rectangle((h*.05,h*.05,w-h*.05,h*.95),rad,outline=rand,width=max(2,int(h*.03)))
        z=t if isinstance(t,list) else [t];x=w*.5;mw=w*.92
        if pf:
            s=h*.30;px_=w-h*.55 if pf in('r','g','l2') else h*.55
            if pf=='l':P=[(px_-s,h/2),(px_,h/2-s),(px_,h/2-s*.35),(px_+s,h/2-s*.35),(px_+s,h/2+s*.35),(px_,h/2+s*.35),(px_,h/2+s)]
            else:P=[(px_+s,h/2),(px_,h/2-s),(px_,h/2-s*.35),(px_-s,h/2-s*.35),(px_-s,h/2+s*.35),(px_,h/2+s*.35),(px_,h/2+s)]
            d.polygon(P,fill=c);x=(w-h*1.0)/2 if pf!='l' else (w+h*1.0)/2;mw=w-h*1.35
        for i,q in enumerate(z):txt(d,(x,h*(i+.5)/len(z)*(.9 if len(z)>1 else 1)+(h*.05 if len(z)>1 else 0)),q,st,int(h*px/len(z)*(1.35 if len(z)>1 else 1)),c,maxw=mw)
tafel('mcd_drivepfeil',512,112,ANT,'McDrive','#ffffff','b',.56,pf='r');tafel('mcd_einfahrt',420,96,ROT,'Einfahrt',px=.55,pf='r');tafel('mcd_ausfahrt',420,96,ANT,'Ausfahrt',px=.55,pf='l')
tafel('mcd_hoehe',900,72,GELB,'Durchfahrtshöhe max. 2,80 m','#1c1c1c','x',.60);tafel('mcd_hier',420,120,GELB,['Bitte hier','bestellen'],'#1c1c1c','x',.62);tafel('mcd_f1',300,96,ANT,'1  Bezahlen',GELB,'x',.48);tafel('mcd_f2',300,96,ANT,'2  Abholen',GELB,'x',.48);tafel('mcd_danke',512,96,ANT,'Danke & gute Fahrt!',px=.48)
@schild('mcd_zeiten',240,320)
def _(im,d):
    w,h=im.size;d.rectangle((0,0,w,h),fill='#f7f4ee');d.rectangle((0,0,w,h*.20),fill=ANT);txt(d,(w*.5,h*.10),"McDonald's",'b',int(h*.090));txt(d,(w*.5,h*.31),'Geöffnet','m',int(h*.072),'#222')
    for i,(a,b) in enumerate((('Mo – Do','7 – 24'),('Fr + Sa','7 – 2'),('Sonntag','8 – 24'),('McDrive','24 h'))):txt(d,(w*.10,h*(.47+.12*i)),a,'m',int(h*.058),'#333','lm');txt(d,(w*.90,h*(.47+.12*i)),b,'b',int(h*.058),'#333','rm')
for k,(b,t,u,bg) in enumerate((('burger2','Doppelt lecker.','Jetzt probieren!',(ROT,'#6d0713')),('kaffee','Frisch gebrüht.','Kaffee ab 1,99 €',('#d9b48a','#7c5230')),('eis','Eiskalt.','Nur im Sommer',('#59b7d8','#1f6f98')))):
    @schild(f'mcd_plakat{k}',300,420)
    def _(im,d,b=b,t=t,u=u,bg=bg):
        w,h=im.size;im.paste(verl(w,h,*bg));essen(im,b,w*.5,h*.52,h*.52);d=ImageDraw.Draw(im);txt(d,(w*.5,h*.12),t,'x',int(h*.085),maxw=w*.9);txt(d,(w*.5,h*.90),u,'b',int(h*.052),'#fff3cf')
@schild('mcd_fahne',220,440)
def _(im,d):                                                                                                  # Name laeuft wie auf Hochformat-Fahnen von unten nach oben
    w,h=im.size;d.rectangle((0,0,w,h),fill=ROT);q=Image.new('RGB',(h,w),ROT);e=ImageDraw.Draw(q);txt(e,(h*.5,w*.42),"McDonald's",'b',int(w*.36),maxw=h*.86);txt(e,(h*.5,w*.76),'McDrive  24 h','m',int(w*.13));im.paste(q.rotate(90,expand=True),(0,0))
@schild('mcd_wand',720,300)
def _(im,d):
    w,h=im.size;im.paste(verl(w,h,'#e7dfd2','#d6cab8',True));d=ImageDraw.Draw(im);r=random.Random(2)
    for c,x,y,q in(('#d9a227',.10,.75,.40),('#b23b2e',.42,.15,.34),('#6f8f5b',.70,.85,.42),('#4a5a63',.92,.10,.30),('#e2c27a',.55,.60,.20)):d.ellipse((w*x-h*q,h*y-h*q,w*x+h*q,h*y+h*q),fill=c)
    txt(d,(w*.5,h*.45),'Heimsheim','b',int(h*.26),'#3a332a');txt(d,(w*.5,h*.66),'schön, dass du da bist','m',int(h*.080),'#3a332a')
# --- Tankstelle
EB='#0a3d91';ER='#e4002b'
@schild('esso_oval',360,200)
def _(im,d):w,h=im.size;d.rectangle((0,0,w,h),fill='#f4f6f8');txt(d,(w*.5,h*.51),'Esso','b',int(h*.56),EB)     # Leuchtfeld am Preismast
def seg(d,x,y,t,h,c='#ffffff',aus='#26282c'):
    S={'0':'abcdef','1':'bc','2':'abged','3':'abgcd','4':'fgbc','5':'afgcd','6':'afgedc','7':'abc','8':'abcdefg','9':'abcdfg','-':'g'};w=h*.52;b=h*.105
    for ch in t:
        if ch in',.':d.rectangle((x-b*.2,y+h-b,x+b*.8,y+h),fill=c);x+=b*1.6;continue
        k=1. if ch!='9' or not t.endswith(ch) else 1.
        for s,(x0,y0,x1,y1) in dict(a=(b*.6,0,w-b*.6,b),g=(b*.6,h/2-b/2,w-b*.6,h/2+b/2),d=(b*.6,h-b,w-b*.6,h),f=(0,b*.6,b,h/2-b*.2),e=(0,h/2+b*.2,b,h-b*.6),b=(w-b,b*.6,w,h/2-b*.2),c=(w-b,h/2+b*.2,w,h-b*.6)).items():d.rounded_rectangle((x+x0,y+y0,x+x1,y+y1),b*.35,fill=c if s in S.get(ch,'') else aus)
        x+=w+b*1.5
def preismast(n,kopf,zeilen,fk,bgk):
    @schild(n,360,560)
    def _(im,d):
        w,h=im.size;d.rectangle((0,0,w,h),fill='#101216');k=h/len(zeilen);z7=min(k*.56,h*.115)
        for i,(s,p) in enumerate(zeilen):
            y=i*k;d.rectangle((4,y+4,w*.44,y+k-4),fill=bgk);txt(d,(w*.22,y+k*.5),s,'x',int(z7*.46),fk,maxw=w*.37);seg(d,w*.475,y+k*.5-z7*.5,p[:-1],z7);seg(d,w*.885,y+k*.5-z7*.5,p[-1],z7*.6)
SPRIT=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/data/sprit.json')))['preise']
def _sprit(k):return f'{SPRIT[k]:.3f}'.replace('.',',')      # derselbe Preis wie beim Tanken (bike/tank.gd)
preismast('esso_preise','Esso',[(n,_sprit(k)) for n,k in(('Diesel','diesel'),('Super E10','e10'),('Super E5','e5'),('Super Plus','plus'),('Gemisch 1:50','gemisch'))],'#ffffff',EB)
preismast('tp_preise','tankpool24',[('Diesel','1,629'),('AdBlue','0,799')],'#ffffff','#1d7a3c')
@schild('esso_saeule',220,300)
def _(im,d):
    w,h=im.size;d.rectangle((0,0,w,h),fill='#e9ebee');d.rectangle((0,0,w,h*.13),fill=EB);txt(d,(w*.5,h*.066),'Esso','k',int(h*.09));d.rounded_rectangle((w*.08,h*.17,w*.92,h*.60),8,fill='#12161a')
    for i,(a,b) in enumerate((('Betrag €',f'{23.58*SPRIT["e5"]:.2f}'.replace('.',',')),('Liter','23,58'),('€ / l',_sprit('e5')))):txt(d,(w*.14,h*(.235+.135*i)),a,'m',int(h*.042),'#9fb0bb','lm');seg(d,w*.52,h*(.20+.135*i),b,h*.080,'#e8f2f7','#1b2126')
    for i,(a,c) in enumerate((('Super E10','#2f8f46'),('Super E5','#0f6bb5'),('Diesel','#1c1c1c'))):d.rounded_rectangle((w*(.06+.31*i),h*.68,w*(.33+.31*i),h*.84),6,fill=c);txt(d,(w*(.195+.31*i),h*.76),a,'b',int(h*.045),maxw=w*.25)
    txt(d,(w*.5,h*.92),'Rauchen verboten – Motor aus','m',int(h*.038),'#333')
tafel('esso_shop',560,96,EB,'Shop  ·  Bistro  ·  Backwaren',px=.42);tafel('esso_luft',220,96,EB,['Luft &','Wasser'],px=.6);tafel('esso_blau',64,64,EB,'');tafel('esso_waesche',420,96,EB,'Auto-Wäsche',px=.55,pf='r');tafel('tp_logo',640,120,'#1d7a3c','tankpool24',px=.66,st='x');tafel('tp_lkw',360,96,'#1d7a3c','Diesel für LKW',px=.44)
for k in range(8):
    @schild(f'zahl{k+1}',96,96)
    def _(im,d,k=k):w=im.size[0];d.ellipse((w*.02,w*.02,w*.98,w*.98),fill=EB);txt(d,(w*.5,w*.51),str(k+1),'k',int(w*.62))
# --- Stadt
@schild('laden_streifen',220,400)
def _(im,d):
    w,h=im.size;d.rectangle((0,0,w,h),fill='#ece2b4')
    for i in range(-3,6):y=i*h*.31;d.polygon([(0,y+h*.40),(w,y+h*.02),(w,y+h*.175),(0,y+h*.555)],fill='#3f6fa6')
    d.rectangle((0,0,w-1,h-1),outline='#5d5a50',width=6)
    a=np.random.default_rng(1).normal(0,7,(h,w,1));im.paste(Image.fromarray(np.clip(np.array(im)+a,0,255).astype(np.uint8)))
def wappen(n,typ):
    @schild(n,256,330)
    def _(im,d):
        w,h=im.size;L=Image.new('L',(w,h),120);e=ImageDraw.Draw(L);e.rectangle((14,14,w-14,h-14),fill=84);S=[(w*.24,h*.44),(w*.76,h*.44),(w*.76,h*.70),(w*.5,h*.90),(w*.24,h*.70)];e.polygon(S,fill=165)
        if typ==0:
            for i in range(3):e.polygon([(w*(.24+.18*i),h*.44),(w*(.33+.18*i),h*.44),(w*(.33+.18*i),h*.80),(w*(.24+.18*i),h*.74)],fill=110)
        else:e.polygon([(w*.5,h*.50),(w*.66,h*.63),(w*.5,h*.80),(w*.34,h*.63)],fill=100);e.ellipse((w*.44,h*.58,w*.56,h*.68),fill=190)
        e.ellipse((w*.36,h*.24,w*.64,h*.44),fill=170);e.rectangle((w*.42,h*.31,w*.58,h*.34),fill=70);e.polygon([(w*.5,h*.06),(w*.30,h*.22),(w*.42,h*.25),(w*.5,h*.20),(w*.58,h*.25),(w*.70,h*.22)],fill=175)
        for q in(.16,.84):e.arc((w*q-26,h*.22,w*q+26,h*.60),0,360,fill=160,width=11);e.arc((w*q-15,h*.50,w*q+15,h*.74),0,360,fill=155,width=9)
        a=np.array(L.filter(ImageFilter.GaussianBlur(2.2)),float);gy,gx=np.gradient(a);l=np.clip(1+(gx*-.02+gy*-.028),.45,1.6)*(.72+a/255*.55);r=np.random.default_rng(typ).normal(1,.05,a.shape);im.paste(Image.fromarray(np.clip(np.array([168,112,97])*(l*r)[...,None],0,255).astype(np.uint8)))
wappen('wappen0',0);wappen('wappen1',1)
def zifferblatt():
    @schild('uhr',420,420)
    def _(im,d):
        w=im.size[0];c=w/2;d.rectangle((0,0,w,w),fill='#b3232b');d.rectangle((w*.015,w*.015,w*.985,w*.985),outline='#e8c15a',width=int(w*.012));d.ellipse((w*.06,w*.06,w*.94,w*.94),fill='#e9e4d6');d.ellipse((w*.225,w*.225,w*.775,w*.775),fill='#1f7a74')
        for i in range(60):
            a=i*math.pi/30;r0,r1=w*.425,w*(.40 if i%5 else .385);d.line((c+math.sin(a)*r0,c-math.cos(a)*r0,c+math.sin(a)*r1,c-math.cos(a)*r1),fill='#b3232b',width=int(w*(.007 if i%5 else .016)))
        for i,z in enumerate(('12','1','2','3','4','5','6','7','8','9','10','11')):a=i*math.pi/6;txt(d,(c+math.sin(a)*w*.325,c-math.cos(a)*w*.325),z,'Liberation Serif:style=Bold',int(w*.098),'#b3232b')
        for i in range(12):
            a=(i+.5)*math.pi/6;d.line((c,c,c+math.sin(a)*w*.20,c-math.cos(a)*w*.20),fill='#d9b24c',width=int(w*.01))
        d.ellipse((c-w*.10,c-w*.10,c+w*.10,c+w*.10),fill='#d9b24c')
zifferblatt()
@schild('tafel_schloss',420,240)
def _(im,d):
    w,h=im.size;im.paste(verl(w,h,'#c9ccce','#a9adb0'));d=ImageDraw.Draw(im);txt(d,(w*.06,h*.16),'3 | Schleglerschloss','b',int(h*.105),'#2a2d30','lm')
    for i,(a,b) in enumerate((('Um 1415','als Wohnturm der Herren von Gemmingen gebaut'),('Ab 1578','großer Speicher für Korn („Fruchtkasten“)'),('1956','Vereine machen ein Bürgerhaus daraus'),('1985 – 95','gründlich saniert'))):txt(d,(w*.06,h*(.36+.14*i)),a,'b',int(h*.058),'#33373a','lm');txt(d,(w*.27,h*(.36+.14*i)),b,'r',int(h*.055),'#33373a','lm',maxw=w*.69)
@schild('stadtplan',560,420)
def _(im,d):
    w,h=im.size;d.rectangle((0,0,w,h),fill='#e8efe0');k=h*.84/1500;ox,oy=w*.52,h*.55;N=MAP['nodes'];tr=lambda p:(ox+(p[0]+20)*k,oy+(p[1]-750)*k)
    for a in MAP['areas']:
        if a[0] in'FMC':d.polygon([tr(p) for p in a[1]],fill={'F':'#bfd6ac','M':'#d6e6c3','C':'#cfe0c6'}[a[0]])
    from wz_lib import META
    for q in META.values():
        if abs(q['c'][0])<560 and abs(q['c'][1]-750)<800 and len(q['p'])>2:d.polygon([tr(p) for p in q['p']],fill='#c9b7a4')
    for r in sorted(MAP['roads'],key=lambda r:r['w']):
        if r['k'] in('footway','path','track','steps','cycleway'):continue
        P=[tr(N[i]) for i in r['p']];d.line(P,fill='#ffffff' if r['w']<6 else '#f7d775',width=2 if r['w']<6 else 4)
    d.rectangle((0,0,w,h*.13),fill='#7a1f2b');txt(d,(w*.04,h*.067),'Stadtplan Heimsheim','x',int(h*.072),'#fff','lm');x,y=tr((-60,850));d.ellipse((x-7,y-7,x+7,y+7),fill='#d81e2c',outline='#fff',width=2);txt(d,(x+12,y),'Du bist hier','b',int(h*.034),'#d81e2c','lm');d.rectangle((0,0,w-1,h-1),outline='#3a3a3a',width=5)
@schild('aushang',480,300)
def _(im,d):
    w,h=im.size;d.rectangle((0,0,w,h),fill='#d9dcd8');r=random.Random(3);d.rectangle((0,0,w,h*.13),fill='#2f3a40');txt(d,(w*.5,h*.067),'Rathaus Stadt Heimsheim','b',int(h*.075))
    for i,(t,c) in enumerate((('Amtsblatt','#ffffff'),('Markttag','#fff3c4'),('Feuerwehrfest','#ffd9d2'),('Sperrmüll','#ffffff'),('Sitzung','#eaf3ff'),('Fundbüro','#ffffff'))):
        x=w*(.035+.32*(i%3));y=h*(.18+.40*(i//3));d.rectangle((x,y,x+w*.28,y+h*.36),fill=c,outline='#b9bcb8');txt(d,(x+w*.14,y+h*.05),t,'b',int(h*.045),'#222',maxw=w*.26)
        for j in range(8):d.line((x+w*.02,y+h*(.11+.028*j),x+w*r.uniform(.17,.26),y+h*(.11+.028*j)),fill='#8b8f8c',width=2)
def laden(n,t,bg,c,w=640,h=104,klein=None,rand=None,px=.54):
    @schild(n,w,h)
    def _(im,d):
        w,h=im.size;im.paste(verl(w,h,bg,bg));d=ImageDraw.Draw(im)
        if rand:d.rectangle((h*.05,h*.05,w-h*.05,h*.95),outline=rand,width=max(2,int(h*.035)))
        if klein:txt(d,(w*.5,h*.38),t,'b',int(h*px*.86),c,maxw=w*.92);txt(d,(w*.5,h*.79),klein,'m',int(h*.21),c,maxw=w*.9)
        else:txt(d,(w*.5,h*.51),t,'b',int(h*px),c,maxw=w*.92)
LADEN={ # Name in map.json -> (Schluessel, Text, Grund, Schriftfarbe, Rahmenlinie 0/1, Zusatz)
 'Edeka':('edeka','Edeka','#ffe500','#1b3f94',0,None),'Lidl':('lidl','Lidl','#0050aa','#ffffff',0,None),'dm':('dm','dm','#ffffff','#002878',0,'drogerie markt'),
 'Drei König':('dreikoenig','Drei König','#f3ead6','#5a2a18',1,'Gasthof · Motel'),'Völter':('voelter','Autohaus Völter','#f4f5f6','#16324f',0,'Werkstatt · Service'),'Apotheke Butz':('butz','Apotheke Butz','#ffffff','#c8102e',0,None),
 'Naturheilpraxis':('naturheil','Naturheilpraxis','#eef3e6','#4c6b2f',1,None),'Haarmanufaktur':('haarm','Haarmanufaktur','#1d1d1f','#e7d8bd',1,None),'Metzgerei Rühle':('ruehle','Metzgerei Rühle','#7c1219','#ffffff',1,'Fleisch & Wurst aus eigener Herstellung'),
 'Trattoria Pizzeria da Michele':('michele','Trattoria da Michele','#1f5b34','#ffffff',1,'Pizza · Pasta · Vino'),'Augenpraxis Heimsheim':('augen','Augenpraxis Heimsheim','#f2f7fa','#1c5a85',1,None),'Waldhorn':('waldhorn','Waldhorn','#e9dcc0','#3c2a17',1,'Gasthaus'),
 'Ristorante La Via':('lavia','Ristorante La Via','#f5efe2','#9b1c1f',1,None),'Polizei':('polizei','POLIZEI','#12408c','#ffffff',0,None),'Stadtbücherei Heimsheim':('buecherei','Stadtbücherei','#f3efe6','#7a1f2b',1,None),'Gasthaus Lamm':('lamm','Gasthaus Lamm','#efe3c9','#4a2614',1,None),
 'Blumenlädle':('blumen','Blumenlädle','#dff0da','#a3286a',1,None),'Restaurant Hirsch':('hirsch','Hirsch','#2c3b2a','#e9d79c',1,'Hotel · Gasthof · Restaurant'),'Gommels Biohofladen':('gommel','Gommels Biohofladen','#e6efcf','#3f6b22',1,None),'Fidan':('fidan','Fidan Autoteile','#1c1f24','#ffb400',0,None),
 'Wunderlich':('wunderlich','Wunderlich','#ffcc00','#d40511',0,'Post · Schreibwaren · Spielwaren'),'Volksbank':('volksbank','Volksbank','#0066b3','#ffffff',0,None),'Kindergarten':('kiga','Kindergarten','#fff6df','#cc5a1a',0,None),'Kindergarten Lailberg':('kiga2','Kindergarten Lailberg','#fff6df','#2b7a4b',0,None),
 'Sparkasse Pforzheim Calw':('sparkasse','Sparkasse Pforzheim Calw','#e30613','#ffffff',0,None),'Salon Elementhaar':('element','Salon Elementhaar','#23252a','#e8e8ea',1,None),'Hair-Shop':('hair','Hair-Shop','#f1f1f1','#b0125b',0,None),'Adler':('adler','Adler','#33231a','#e0b969',1,'Kneipe'),'Velly':('velly','Velly','#ffffff','#222222',1,'Friseur'),
 'Arztpraxis':('arzt','Arztpraxis','#f3f6f7','#2a4e63',1,None),'Reisestüble':('reise','Reisestüble','#fdf3d3','#0f6d9c',1,'Reisebüro'),'Sanitätshaus':('sanitaet','Sanitätshaus','#f4f8f8','#0c7a78',1,None),'Chicken Biss':('chicken','Chicken Biss','#b5121b','#ffe08a',0,None),'Haus des Bäckers':('baecker','Haus des Bäckers','#5a3216','#f6dfae',1,'Brot · Brezeln · Kuchen'),
 'Haus Heckengäu':('heckengaeu','Haus Heckengäu','#f0ede4','#4d5b34',1,None),'Kösk Kebap & Pizza':('koesk','Kösk Kebap & Pizza','#c11a1d','#ffffff',0,None),'Hotel-Gasthof Hirsch':('hirsch2','Hotel Hirsch','#2c3b2a','#e9d79c',1,None),'Haus Sonnenbühl':('sonnen','Haus Sonnenbühl','#fbf0cf','#a5661b',1,None),'Christuskirche':('christus','Christuskirche','#f2f2ee','#33424a',1,None),
 'myclubmaker GmbH':('myclub','myclubmaker','#101418','#7ed957',0,None),'Münzhandel Kleiner':('muenz','Münzhandel Kleiner','#1b2230','#d9b45a',1,None),'Business-Motel Heimsheim':('motel','Business-Motel Heimsheim','#0f2a47','#ffffff',0,None),'Krämer MEGA STORE':('kraemer','Krämer Mega Store','#c5161d','#ffffff',0,'Pferdesport'),
 'Spielstation':('spiel','Spielstation','#2b0e4f','#ffd23c',0,None),'Tuna Automobile':('tuna','Tuna Automobile','#14181d','#ffffff',0,'An- & Verkauf · Werkstatt'),'Sul Monte Pizzeria Ristorante':('sulmonte','Sul Monte','#1f4a2e','#f7ecd0',1,'Pizzeria · Ristorante'),'Blumen Kauffmann':('kauffmann','Blumen Kauffmann','#e9f3dc','#2f6b2c',1,'Gärtnerei'),
 'Tierarztpraxis':('tierarzt','Tierarztpraxis','#eef4f1','#25614d',1,None),'Kindergarten Heerstraße':('kiga3','Kindergarten Heerstraße','#fff6df','#1e6aa8',0,None),'Zahnarztpraxis':('zahn','Zahnarztpraxis','#f1f7fb','#1c6ea4',1,None),
 '(frei)':('frei','Heimsheim','#f1f7fb','#1c6ea4',1,None),   # Platzhalter: haelt die Lage aller Schilder im Atlas stabil
 'Bloßenbergstraße Heimsheim':('kiga4','Kindergarten','#fff6df','#7a3fa0',0,'Bloßenbergstraße'),'Westernreitschule Neuffer':('neuffer','Westernreitschule Neuffer','#4a2c17','#f0d9a8',1,None),'Vereinsgaststätte „Nachspielzeit“':('nachspiel','Nachspielzeit','#15572e','#ffffff',0,'Vereinsgaststätte'),'Saint-Gobain Weber':('weber','Saint-Gobain Weber','#ffffff','#e2001a',0,None),'Physiotherapie':('physio','Physiotherapie','#f1f6f3','#1f6b57',1,None)}
for n,(k,t,bg,c,ra,z) in LADEN.items():laden('l_'+k,t,bg,c,klein=z,rand=c if ra else None)
# Felder fuer den Pylon der Maerkte: ruhige Flaeche in Hausfarbe, Name als Wort (Schluessel aus alter Zeit)
def feld(n,w,h,bg,t,c,px,klein=None):
    @schild(n,w,h)
    def _(im,d):
        w,h=im.size;d.rectangle((0,0,w,h),fill=bg);txt(d,(w*.5,h*(.46 if klein else .51)),t,'b',int(h*px),c)
        if klein:txt(d,(w*.5,h*.76),klein,'m',int(h*.095),c,maxw=w*.8)
feld('edeka_e',128,128,'#1b4a96','Edeka','#ffdd1a',.27);feld('lidl_o',160,160,'#0050aa','Lidl','#ffffff',.40);feld('dm_o',200,150,'#ffffff','dm','#002878',.44,'drogerie markt')
tafel('fw_tafel',640,96,'#ffffff',['FREIWILLIGE FEUERWEHR HEIMSHEIM'],'#b0151c','x',.42);tafel('fw_frei',360,120,'#ffffff',['Feuerwehrzufahrt','freihalten!'],'#c8102e','x',.50,rand='#c8102e');tafel('fw_112',256,96,'#b0151c','112','#ffffff','k',.75);tafel('fw_seite',640,96,'#b0151c','FEUERWEHR','#ffffff','k',.70);tafel('fw_kz',256,56,'#ffffff','PF · HE 112','#111111','b',.62,rand='#222222',rad=6)
tafel('jva_tafel',720,150,'#f4f4f2',['Justizvollzugsanstalt','Heimsheim'],'#1c1c1c','b',.52,rand='#c9a227');tafel('jva_verbot',300,220,'#ffd21c',['Halt!','Betreten','verboten'],'#111111','x',.52,rand='#111111',rad=8);tafel('schule_tafel',640,104,'#f6f3ea','Ludwig-Uhland-Schule','#22466b','b',.50);tafel('halle_tafel',420,104,'#2b2f33','Stadthalle','#ffffff','b',.52)
# --- Zweirad-Haendler und Schmiede
@schild('hd_oel',240,240)
def _(im,d):
    q=im.size[0]/240;e=lambda a,b:(a*q,a*q,b*q,b*q);d.rectangle(e(0,240),fill='#e8dfc6');d.ellipse(e(8,232),fill='#1b5b3c',outline='#e8dfc6',width=int(8*q));d.ellipse(e(26,214),outline='#e8c14a',width=int(5*q));txt(d,(120*q,92*q),'ZWEITAKT','k',int(29*q),'#f4ead0');txt(d,(120*q,136*q),'ÖL','k',int(62*q),'#e8c14a');txt(d,(120*q,178*q),'1 : 50','x',int(26*q),'#f4ead0')
tafel('hd_ankauf',420,200,'#f3e6b8',['Wir kaufen','dein Moped!'],'#8c1a16','k',.58,rand='#8c1a16',rad=10);tafel('hd_verkauf',360,120,'#8c1a16',['An- und Verkauf'],'#f7eed2','x',.36);tafel('hd_offen',200,120,'#13201a','OFFEN','#49ff8a','k',.52);tafel('hd_preis1',200,140,'#ffffff',['Schwalbe','2.400 €'],'#c0151c','k',.60);tafel('hd_preis2',200,140,'#ffffff',['S51','ab 1.800 €'],'#c0151c','k',.60);tafel('hd_kz',220,52,'#ffffff','SIM · 510','#0a55a8','b',.66,rand='#0a55a8',rad=6);tafel('hd_kz2',220,52,'#ffffff','KR 512','#118244','b',.66,rand='#118244',rad=6)
@schild('ws_wand',900,420)
def _(im,d):
    w,h=900,420;d.rectangle((0,0,w,h),fill='#6b5a43');r=random.Random(9)
    for y in range(14,h,22):
        for x in range(14,w,22):d.ellipse((x-2,y-2,x+2,y+2),fill='#3c3225')
    def schl(x,y,l,b,c):d.rounded_rectangle((x-b/2+3,y+3,x+b/2+3,y+l+3),b/2,fill='#3b3021');d.rounded_rectangle((x-b/2,y,x+b/2,y+l),b/2,fill=c);d.ellipse((x-b*1.1,y-b*.8,x+b*1.1,y+b*1.4),fill=c);d.ellipse((x-b*.5,y-b*.3,x+b*.5,y+b*.8),fill='#5b4c39');d.ellipse((x-b*1.0,y+l-b*1.0,x+b*1.0,y+l+b),fill=c);d.polygon([(x-b*.45,y+l+b*1.2),(x+b*.45,y+l+b*1.2),(x,y+l-b*.2)],fill='#5b4c39')
    for i in range(12):schl(50+i*34,40,170-i*9,13-i*.5,'#b9bec2')
    for i in range(9):
        x=500+i*36;d.rounded_rectangle((x-7,40,x+7,110),6,fill=['#c22a1e','#e0a21b','#2a62a8'][i%3]);d.rectangle((x-2.5,110,x+2.5,210-i*6),fill='#c3c8cc')
    d.polygon([(860,40),(872,40),(872,190),(860,190)],fill='#8a5a2e');d.rectangle((832,34,890,66),fill='#85898d')
    for i in range(6):x=60+i*70;d.ellipse((x-26,262,x+26,314),outline='#a9adb0',width=8);d.ellipse((x-14,274,x+14,302),outline='#7e8386',width=4)
    d.line([(520,270),(640,255),(700,330),(560,350),(520,270)],fill='#2b2b2b',width=9,joint='curve');d.rectangle((740,250,870,390),fill='#e9e2c9');d.rectangle((740,250,870,276),fill='#8c1a16');txt(d,(805,263),'Vergaser 16N1','b',15);d.ellipse((772,292,838,358),outline='#444',width=4);d.line((805,280,805,372),fill='#444',width=3);d.line((760,325,852,325),fill='#444',width=3)
    a=np.random.default_rng(2).normal(0,6,(h,w,1));im.paste(Image.fromarray(np.clip(np.array(im)+a,0,255).astype(np.uint8)))
tafel('kz_moped',130,105,'#f6f6f4',['318','KLX'],'#17181a','x',.74,rand='#17181a',rad=6);tafel('hd_hinweis',360,220,'#f3e6b8',['Reparatur','Ersatzteile','Mopeds ab 1964'],'#2b2116','x',.58,rand='#8c1a16',rad=8);tafel('ws_dyno',420,120,'#16181b',['Leistungsprüfstand'],'#ff7a1a','k',.32);tafel('ws_regeln',300,200,'#1c1e22',['Erst denken,','dann schrauben.'],'#f5c542','x',.34,rand='#f5c542')
@schild('ws_emblem',420,420)
def _(im,d):
    w=im.size[0];c=w/2;d.rectangle((0,0,w,w),fill='#17191c');P=[]
    for i in range(48):
        a=i*math.pi/24;r=w*(.455 if (i//2)%2 else .405);P.append((c+math.cos(a)*r,c+math.sin(a)*r))
    d.polygon(P,fill='#ff6a13');d.ellipse((w*.14,w*.14,w*.86,w*.86),fill='#17191c');K=[(.36,.30),(.64,.30),(.64,.52),(.60,.52),(.60,.56),(.40,.56),(.40,.52),(.36,.52)];d.polygon([(w*x,w*y) for x,y in K],fill='#e8eaec')
    for i in range(3):d.rectangle((w*.36,w*(.335+.032*i),w*.64,w*(.345+.032*i)),fill='#17191c')
    d.ellipse((w*.46,w*.43,w*.54,w*.51),fill='#17191c');d.polygon([(w*.475,w*.5),(w*.525,w*.5),(w*.545,w*.70),(w*.455,w*.70)],fill='#b9bdc1');d.ellipse((w*.43,w*.67,w*.57,w*.81),fill='#b9bdc1');d.ellipse((w*.465,w*.705,w*.535,w*.775),fill='#17191c')
@schild('weiss',32,32)
def _(im,d):w=im.size[0];d.rectangle((0,0,w,w),fill='#ffffff')
def bauen(N=4096):
    kf=lambda n:.80 if n.startswith('l_') else 1.4 if n.startswith(('mcd_menu','mcd_drive','uhr','mcd_wand','stadtplan','esso_pr','wappen')) else 1.0
    P=sorted(SCH.items(),key=lambda q:(-q[1][1]*kf(q[0]),-q[1][0]));im=Image.new('RGB',(N,N),'#808080');reg={};x=y=z=0;g=6;K=1.
    for n,(w,h,fn) in P:
        K=kf(n)
        W_,H_=int(w*K)//4*4,int(h*K)//4*4
        if x+W_+2*g>N:x=0;y+=z;z=0
        assert y+H_+2*g<=N,'Atlas voll bei '+n
        t=Image.new('RGB',(w*2,h*2)) if w<1200 else Image.new('RGB',(w,h));s=t.size
        # Zeichnen in Grundaufloesung x2 (Funktionen lesen im.size oder rechnen in Basis-Pixeln)
        b=Image.new('RGB',(w,h));d=ImageDraw.Draw(b);fn(b,d) if not _gross(fn) else None
        if _gross(fn):
            b=Image.new('RGB',(w*3,h*3));fn(b,ImageDraw.Draw(b))
        t=b.resize((W_,H_),Image.LANCZOS);r=Image.new('RGB',(W_+2*g,H_+2*g));r.paste(t.resize((W_+2*g,H_+2*g)),(0,0));r.paste(t,(g,g));im.paste(r,(x,y));reg[n]=[round((x+g)/N,6),round((y+g)/N,6),round((x+g+W_)/N,6),round((y+g+H_)/N,6),round(w/h,4)];x+=W_+2*g;z=max(z,H_+2*g)
    im.save(D+'/schilder.png',optimize=True);json.dump(reg,open(D+'/schilder.json','w'));print('Atlas',len(reg),'Schilder, Fuellung bis',(y+z)/N,'%.1f MB'%(os.path.getsize(D+'/schilder.png')/1e6))
def _gross(fn):
    """True, wenn die Funktion nur mit im.size arbeitet (dann in 3x zeichnen)"""
    import inspect
    s=inspect.getsource(fn);return 'im.size' in s
if __name__=='__main__':bauen()
