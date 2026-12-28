#!/usr/bin/env python3
"""Opel Rocks: Anzeige (tex/rocks_tacho.png, Felder dazu tex/rocks_anzeige.json), Tastenschrift und Palette (tex/rocks_palette.json).
Aufruf: python3 blender/auto_rocks_tex.py. Alles selbst gezeichnet, kein Firmenzeichen."""
import json,math,os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/autos/tex/'
# ---------------------------------------------------------------- Palette: gleiche Reihenfolge der Werte wie PALETTE in game/scripts/bike/bike_visual.gd; nur Einträge, die beim Rocks anders sind
# [Farbe sRGB, Metall, Rauheit, Lage (0 Guss 1 Leder 2 Gummi 3 Kratzer 4 Riefen), Stärke, Maßstab, Streuung, Kratzer, Schmutz, Glanz, Rost, blanke Kanten, trübe Flecken, Korn]
PALETTE={
 'schwarz':['#080809',.0,.10,2,.02,1.,.02,.03,.04,.40,.0,.0,.0,.5],       # Klavierlack: Speichen der Radblende, Rahmen der Anzeige
 'plastik':['#303033',.0,.66,1,.34,1.,.10,.08,.45,.42,.0,.0,.0,.5],       # Armaturenbrett, Türen innen: genarbt
 'kasten':['#1b1b1e',.0,.80,2,.45,1.,.14,.06,.70,.38,.0,.0,.0,.5],         # Boden, Radhaus, Himmel, Matten: tiefes Schwarz
 'reifen':['#1b1b1d',.0,.86,2,.80,1.,.05,.04,.45,.38,.0,.0,.0,.5],
 'sitz':['#28282a',.0,.86,1,.55,1.6,.08,.04,.40,.38,.0,.0,.0,.9],          # Bezug (Farbe kommt aus colors.sitz)
 'felge':['#b4b9c4',.0,.40,3,.05,1.,.06,.14,.55,.50,.0,.0,.0,.4],          # helle Felder der Radblende (Farbe aus colors.felge, Metall 0)
 'dekorw':['#e8e8ea',.0,.36,2,.05,1.,.04,.05,.35,.45,.0,.0,.0,.5],         # Haken, Einsätze im Ablagefach
 'dekor':['#565b66',.0,.70,2,.30,1.,.06,.06,.40,.42,.0,.0,.0,.5],          # Feld in der Tür
 'keramik':['#3c3d41',.0,.80,2,.40,1.,.05,.03,.35,.35,.0,.0,.0,.5],       # Nähte, Paspel, Saum am Netz
 'schlauch':['#e06a10',.0,.45,2,.10,1.,.05,.05,.50,.45,.0,.0,.0,.5],       # Hochvoltkabel
 'kabel':['#1a1a1d',.0,.66,2,.42,1.,.10,.06,.60,.40,.0,.0,.0,.5],          # außen: Stoßfänger, Schweller, Radläufe, Spiegel (genarbt, gleichmäßig matt)
 'feder':['#0d0c0d',.0,.36,2,.10,1.,.03,.04,.18,.45,.0,.0,.0,.5],          # Blende vorn und hinten: seidenmatt
 'rot':['#b3141a',.0,.34,2,.05,1.,.05,.08,.35,.48,.0,.0,.0,.4],            # Gurtschlösser
}
# Eigene Flächen im GLB (nicht in der Palette): [Farbe, Metall, Rauheit, Deckkraft]
FLAECHEN={'lack':['#a6a8b0',.0,.50,1.,'matt, feine Narbung, kein Klarlack'],'lack2':['#17181b',.0,.60,1.,'Dach und Heckrahmen, matt'],'glas':['#dfe6e4',.0,.02,.25,'Scheiben'],'glas_dunkel':['#101214',.0,.03,.55,'Glasdach, Tönung'],
 'licht_vorn':['#eceef2',.35,.16,1.,'Spiegel im Scheinwerfer; an #F4F7FF'],'licht_hinten':['#c81418',.55,.14,1.,'Spiegel in der Rückleuchte; an #FF2418'],'blinker':['#d0d0d2',.0,.30,1.,'Streuscheibe in Ruhe hell; an orange #FF8A10'],'licht_zusatz':['#eceef2',.6,.12,1.,'LED-Balken']}
# ---------------------------------------------------------------- Anzeige: Glas 152 x 76 mm, 8 Punkte je mm. Felder als Anteil 0..1 (links, oben, rechts, unten)
B,H=1216,608
SCHIRM=(.235,.105,.800,.885)
FELD={'schirm':SCHIRM,'tempo':(.385,.245,.660,.640),'einheit':(.385,.640,.660,.705),'fahrstufe':(.685,.245,.785,.470),'akku':(.255,.245,.325,.700),'reichweite':(.665,.520,.790,.700),'ready':(.440,.130,.600,.205),'blinker_l':(.345,.125,.400,.215),'blinker_r':(.640,.125,.695,.215),'leistung':(.255,.735,.785,.775),'kilometer':(.255,.800,.530,.865),'uhr':(.640,.800,.785,.865)}
def anzeige(werte=None):
    """werte None: nur der leere Schirm. Sonst dict(tempo,stufe,akku 0..8,rest,km,ready,links,rechts,leistung -1..1)"""
    from PIL import Image,ImageDraw,ImageFont
    s=2;im=Image.new('RGB',(B*s,H*s),(5,5,6));d=ImageDraw.Draw(im);R=lambda f:[f[0]*B*s,f[1]*H*s,f[2]*B*s,f[3]*H*s];d.rounded_rectangle(R(SCHIRM),8*s,fill=(9,12,16));hier=os.path.dirname(os.path.abspath(__file__))
    def text(f,t,h,farbe=(238,242,246),anker='mm'):
        q=R(f);u=ImageFont.truetype(hier+'/autos_schrift.ttf',int(h*s));x={'l':q[0],'m':(q[0]+q[2])/2,'r':q[2]}[anker[0]];d.text((x,(q[1]+q[3])/2),t,font=u,fill=farbe,anchor=anker)
    if werte:
        w=werte;grau=(120,128,138);text(FELD['tempo'],str(w['tempo']),250);text(FELD['einheit'],'km/h',40,grau);text(FELD['fahrstufe'],w['stufe'],118,(120,214,255));q=R(FELD['akku']);n=8;h=(q[3]-q[1])/n;d.rectangle([(q[0]*.7+q[2]*.3),q[1]-9*s,(q[0]*.3+q[2]*.7),q[1]-3*s],fill=grau)
        for i in range(n):d.rounded_rectangle([q[0],q[3]-(i+1)*h+3*s,q[2],q[3]-i*h-3*s],4*s,fill=(74,214,126) if i<w['akku'] else (34,40,46))
        text(FELD['reichweite'],str(w['rest']),64);q=FELD['reichweite'];text((q[0],q[3]-.035,q[2],q[3]+.03),'km Rest',26,grau)
        if w['ready']:text(FELD['ready'],'READY',44,(74,214,126))
        for k,r in(('blinker_l',-1),('blinker_r',1)):
            if w['links' if r<0 else 'rechts']:x0,y0,x1,y1=R(FELD[k]);x0,x1=(x1,x0) if r<0 else (x0,x1);m=(x0+x1)/2;y=(y0+y1)/2;e=(y1-y0)*.2;d.polygon([(x0,y-e),(m,y-e),(m,y0),(x1,y),(m,y1),(m,y+e),(x0,y+e)],fill=(74,214,126))
        q=R(FELD['leistung']);d.rounded_rectangle(q,6*s,fill=(30,35,41));m=q[0]+(q[2]-q[0])*.25;e=m+(q[2]-m)*max(w['leistung'],0) if w['leistung']>=0 else m+(m-q[0])*w['leistung'];d.rectangle([min(m,e),q[1],max(m,e),q[3]],fill=(120,214,255) if e>m else (74,214,126));d.rectangle([m-2*s,q[1]-4*s,m+2*s,q[3]+4*s],fill=grau)
        text(FELD['kilometer'],'%d km'%w['km'],36,grau,'lm');text(FELD['uhr'],w['uhr'],36,grau,'rm')
    return im.resize((B,H),3)
def palette():
    """vollständige Palette in der Reihenfolge von bike_visual.gd: Rocks-Werte, sonst die üblichen"""
    import re
    t=open(ROOT+'/game/scripts/bike/bike_visual.gd',encoding='utf8').read();t=t[t.index('const PALETTE'):];t=t[:t.index('const ANBAU')];r=[]
    for m in re.finditer(r'\[Color\(([^)]*)\),([^\]]*)\]?\]?,?\s*#\s*(\w+)',t):
        c='#'+''.join('%02x'%round(float(x)*255) for x in m[1].split(','));z=[float(x) for x in m[2].replace(']','').split(',') if x.strip()];r.append([m[3]]+(PALETTE[m[3]] if m[3] in PALETTE else [c]+z))
    fehlt=set(PALETTE)-{x[0] for x in r};assert not fehlt,fehlt;return r
def ziffern():
    """Zeichensatz für die lebende Anzeige (shaders/rocks_tacho.gdshader): 16 Felder je 64 x 96: 0-9 R N D : - leer, weiß auf schwarz, Versalhöhe 80"""
    from PIL import Image,ImageDraw,ImageFont
    s=4;im=Image.new('L',(1024*s,96*s),0);d=ImageDraw.Draw(im);f=os.path.dirname(os.path.abspath(__file__))+'/autos_schrift.ttf';g=100;u=ImageFont.truetype(f,g*s);b=u.getbbox('0');u=ImageFont.truetype(f,int(g*s*80*s/(b[3]-b[1])));b=u.getbbox('0')
    for i,z in enumerate('0123456789RND:-'):x=(i*64+32)*s;d.text((x,48*s-(b[1]+b[3])/2),z,font=u,fill=255,anchor='ma')
    return im.resize((1024,96),1)
if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True)
    def schreib(n,f):g=OUT+'_'+n;f(g);os.replace(g,OUT+n)
    schreib('rocks_tacho.png',lambda g:anzeige(dict(tempo=0,stufe='N',akku=8,rest=75,km=12,ready=True,links=False,rechts=False,leistung=0,uhr='14:20')).save(g));schreib('rocks_tacho_leer.png',lambda g:anzeige().save(g))
    schreib('rocks_ziffern.png',lambda g:ziffern().save(g))
    schreib('rocks_anzeige.json',lambda g:json.dump(dict(bild=[B,H],felder={k:list(v) for k,v in FELD.items()},balken=8),open(g,'w'),indent=1));schreib('rocks_palette.json',lambda g:open(g,'w').write(json.dumps(dict(palette=palette(),flaechen=FLAECHEN),ensure_ascii=False).replace('], [','],\n [').replace('], "','],\n "')))
    print('Bilder und Palette in',OUT)
