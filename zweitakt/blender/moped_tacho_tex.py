#!/usr/bin/env python3
"""Ziffern und Zeichen aller Tachos am Moped als Abstandsbild (bleibt bei jeder Groesse scharf).
Schreibt game/assets/models/mopeds/tex/tacho_zeichen.png und dazu game/shaders/tacho_zeichen.gdshaderinc (Lage der Zeichen, wird nur hier erzeugt).
Aufruf: python3 blender/moped_tacho_tex.py      Schrift: Inter (OFL)   Benutzt von moped_zeigertacho, moped_tft, moped_lcd, teile_display"""
import math,os,numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy import ndimage as ni
W=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));TEX=W+'/game/assets/models/mopeds/tex/tacho_zeichen.png';INC=W+'/game/shaders/tacho_zeichen.gdshaderinc'
FI='/usr/share/fonts/opentype/inter/';S=8;R=8;B,H=1024,512                     # S = Feinheit beim Malen, R = Reichweite des Abstands in Bildpunkten
KURSIV,FETT,SCHWARZ,NAME=FI+'InterDisplay-ExtraBoldItalic.otf',FI+'Inter-ExtraBold.otf',FI+'InterDisplay-Black.otf',FI+'InterDisplay-BlackItalic.otf'
def kap(pfad,h):
    """Schrift so gross, dass Versalien h Bildpunkte (mal S) hoch sind"""
    f=ImageFont.truetype(pfad,1000);b=f.getbbox('H',anchor='ls');return ImageFont.truetype(pfad,1000*h*S/(b[3]-b[1]))
def feld(m):
    """Maske (S-fach fein) -> Abstand, .5 = Rand"""
    d=ni.distance_transform_edt(m)-ni.distance_transform_edt(~m);d=d.reshape(m.shape[0]//S,S,m.shape[1]//S,S).mean((1,3))/S;return np.clip(d/(2*R)+.5,0,1)
def text(t,pfad,h):
    """Wort: Hoehenmitte der Versalien liegt in der Bildmitte, links und rechts R Bildpunkte Luft"""
    f=kap(pfad,h);x0,y0,x1,y1=f.getbbox(t,anchor='ls');u=max(y1,-y0-h*S,0);w=math.ceil((x1-x0)/S)+2*R;q=math.ceil(h+2*u/S)+2*R;im=Image.new('L',(w*S,q*S),0)
    ImageDraw.Draw(im).text((R*S-x0+((w-2*R)*S-(x1-x0))/2,q*S/2+h*S/2),t,font=f,fill=255,anchor='ls');return feld(np.asarray(im)>127)
def ziffern(pfad,h):
    """0-9 nebeneinander, jede mittig in einer gleich breiten Zelle"""
    f=kap(pfad,h);b=[f.getbbox(str(i),anchor='ls') for i in range(10)];z=math.ceil(max(q[2]-q[0] for q in b)/S)+2*R;q=h+2*R+4;im=Image.new('L',(z*10*S,q*S),0);d=ImageDraw.Draw(im)
    for i in range(10):d.text(((i+.5)*z*S-(b[i][0]+b[i][2])/2,q*S/2+h*S/2),str(i),font=f,fill=255,anchor='ls')
    return feld(np.asarray(im)>127)
def bild(n,h=56):
    """Kontrollzeichen nach ISO 2575, frei gezeichnet. Einheitsfeld -1..1, y nach oben"""
    q=h+2*R;im=Image.new('L',(q*S,q*S),0);d=ImageDraw.Draw(im);k=h*S/2;c=q*S/2;P=lambda l:[(c+x*k,c-y*k) for x,y in l];st=lambda l,b:(d.line(P(l),fill=255,width=int(b*k),joint='curve'),[d.ellipse([c+x*k-b*k/2,c-y*k-b*k/2,c+x*k+b*k/2,c-y*k+b*k/2],fill=255) for x,y in l])
    bo=lambda x,y,r,a,b,n=24:[(x+r*math.cos(math.radians(a+(b-a)*i/n)),y+r*math.sin(math.radians(a+(b-a)*i/n))) for i in range(n+1)]
    if n=='licht':                                                                         # Fernlicht: Scheinwerfer rechts, fuenf waagerechte Strahlen
        st([(-.02,.72)]+bo(.18,0,.72,90,-90)+[(-.02,-.72)]+[(-.02,.72)],.15)
        for i in range(5):y=.64-.32*i;st([(-.95,y),(-.30,y)],.13)
    elif n=='oel':                                                                         # Oelkanne mit Tropfen
        d.polygon(P([(-.52,-.45),(.42,-.45),(.42,-.10),(.80,.28),(.92,.20),(.98,.31),(.78,.46),(.34,.14),(.02,.14),(.02,.30),(.18,.30),(.18,.42),(-.32,.42),(-.32,.30),(-.16,.30),(-.16,.14),(-.52,.14)]),fill=255);st([(-.56,.02),(-.90,.26),(-.84,.38),(-.56,.24)],.10)
        d.polygon(P([(.90,.06)]+bo(.90,-.22,.10,20,-200)),fill=255)
    elif n=='pfeil':d.polygon(P([(-.95,0),(-.12,.80),(-.12,.38),(.90,.38),(.90,-.38),(-.12,-.38),(-.12,-.80)]),fill=255)
    elif n=='blitz':d.polygon(P([(.18,.95),(-.52,-.12),(-.06,-.12),(-.18,-.95),(.52,.12),(.06,.12)]),fill=255)
    elif n=='kreis':                                                                       # Zurueckladen: drei umlaufende Pfeile mit Blitz
        for j in range(3):
            w=lambda x,y,a=math.radians(120*j):(x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a)-.10);l=[w(-.80,-.52),w(.34,-.52)];d.line(P(l),fill=255,width=int(.17*k));d.polygon(P([w(.28,-.82),w(.28,-.22),w(.80,-.52)]),fill=255)
        d.polygon(P([(.10,.34),(-.24,-.14),(-.03,-.14),(-.10,-.52),(.24,-.04),(.03,-.04)]),fill=255)
    return feld(np.asarray(im)>127)
SATZ=[('Z_KURSIV',ziffern(KURSIV,86),86),('Z_BLATT',ziffern(SCHWARZ,60),60)]
WORT=[('KM_H','km/h',KURSIV),('MPH','mph',KURSIV),('KM','km',KURSIV),('MI','mi',KURSIV),('TRIP_A','TRIP A',KURSIV),('TRIP_B','TRIP B',KURSIV),('ODO','ODO',KURSIV),('PROZENT','%',KURSIV),('ECO','ECO',FETT),('SPORT','SPORT',FETT),('RACE','RACE',FETT),('LAEDT','LÄDT',FETT),('KMH_G','km/h',FETT),('MPH_G','mph',FETT),('KM_G','km',FETT),('MI_G','mi',FETT),('ODO_G','ODO',FETT),('TRIP_G','TRIP',FETT),('UMIN','x1000/min',FETT),('N','N',FETT),('NAME','ZWEITAKT',NAME)]
def alle():
    a=np.zeros((H,B));x=y=z=0;aus=[]
    def setze(n,m,h,z10=False):
        nonlocal x,y,z
        if x+m.shape[1]>B:x=0;y+=z;z=0
        assert y+m.shape[0]<=H,'Bild zu klein';a[y:y+m.shape[0],x:x+m.shape[1]]=m;aus.append(f'const vec4 {n} = vec4({x}.0, {y}.0, {m.shape[1]/(10 if z10 else 1):.1f}, {m.shape[0]}.0);'+(f' const float {n}_H = {h}.0;' if z10 else ''));x+=m.shape[1];z=max(z,m.shape[0])
    for n,m,h in SATZ:setze(n,m,h,True)
    x=0;y+=z;z=0
    for n,t,p in WORT:setze('W_'+n,text(t,p,36),36)
    for n in('licht','oel','pfeil','blitz','kreis'):setze('B_'+n.upper(),bild(n),56)
    Image.fromarray((a*255+.5).astype(np.uint8)).save(TEX,optimize=True);p=TEX+'.import'
    if not os.path.exists(p):open(p,'w').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/models/mopeds/tex/tacho_zeichen.png"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=2\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nroughness/mode=0\nprocess/fix_alpha_border=false\ndetect_3d/compress_to=0\n')
    open(INC,'w').write(KOPF%'\n'.join(aus));print('tacho_zeichen.png',B,'x',H,'belegt bis Zeile',y+z)
KOPF='''// ZIFFERN UND ZEICHEN DER TACHOS. Erzeugt von blender/moped_tacho_tex.py, nicht von Hand aendern (Lage = x, y, Breite, Hoehe im Bild; bei Z_ gilt die Breite je Ziffer).
// So geht es: Jede Funktion schaut nur nach, ob p in ihrem Feld liegt, und merkt sich dann Bildstelle (z = x, y, Groesse) und Farbe f. Am Ende liest zeichen_lesen(z, g) EIN Mal das Bild.
// p = Ort auf dem Geraet (y nach oben, mm oder Halbmesser), g = vec4(dFdx(p), dFdy(p)). Vorher: vec3 z = vec3(0.0), f = vec3(0.0)
uniform sampler2D zeichen : filter_linear_mipmap, repeat_disable;
const vec2 Z_BILD = vec2(1024.0, 512.0); const float Z_WEIT = 16.0; const float W_H = 36.0; const float B_H = 56.0; const float KURSIV = 0.166;
%s
float punkt_(vec4 g) { return max(sqrt(length(g.xy) * length(g.zw)), 1e-5); }            // mittlere Groesse eines Bildpunkts auf dem Geraet
float deck(float d, vec4 g) { return clamp(0.5 - d / punkt_(g), 0.0, 1.0); }             // Deckung aus dem Abstand zum Rand (innen negativ)
// (feste Stufe statt Ableitungen: an der Grenze zweier Ziffern springt die Bildstelle, dort raten manche Karten sonst eine viel zu grobe Stufe)
float zeichen_lesen(vec3 z, vec4 g) { if (z.z <= 0.0) { return 0.0; } float px = punkt_(g) / z.z; float r = textureLod(zeichen, z.xy / Z_BILD, clamp(log2(px) - 0.3, 0.0, 4.0)).r; return mix(clamp(0.5 - (0.5 - r) * Z_WEIT / px, 0.0, 1.0), r * 1.1, clamp(px / 9.0 - 0.6, 0.0, 1.0)); }
// Eine Ziffer, Mitte bei 0, Versalhoehe h
void ziffer(vec2 p, int n, vec4 satz, float sh, float h, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / sh; vec2 q = vec2(p.x, -p.y) / k; if (abs(q.x) < satz.z * 0.5 - 0.5 && abs(q.y) < satz.w * 0.5 - 0.5) { z = vec3(satz.xy + vec2((float(n) + 0.5) * satz.z, satz.w * 0.5) + q, k); f = farbe; } }
int stellen(int n) { return n > 99 ? 3 : (n > 9 ? 2 : 1); }
// Zahl rechtsbuendig an x = 0, Ziffernabstand ab, schraeg = KURSIV bei schraeger Schrift. Fuehrende Nullen bis mind Stellen. komma: letzte Stelle abgesetzt (Punkt zeichnet komma_punkt)
void zahl_(vec2 p, int n, int mind, bool komma, float ab, vec4 satz, float sh, float h, float schraeg, vec3 farbe, inout vec3 z, inout vec3 f) {
	float s = p.x - p.y * schraeg; float lu = komma && s < -ab ? h * 0.36 : 0.0; if (lu > 0.0 && s > -ab - lu) { return; } s += lu; if (s > 0.0 || s < -7.0 * ab || abs(p.y) > h * 0.62) { return; }
	int i = int(floor(-s / ab)); int t = n; for (int j = 0; j < i; j++) { t /= 10; } if (t == 0 && i >= mind) { return; }
	ziffer(vec2(p.x + lu + (float(i) + 0.5) * ab, p.y), t %% 10, satz, sh, h, farbe, z, f);
}
float komma_punkt(vec2 p, float ab, float h) { return length(p - vec2(-ab - h * 0.25, -h * 0.40)) - h * 0.10; }
// Wort oder Zeichen: aus = 0 links, 0.5 Mitte, 1 rechts am Punkt 0
void wort(vec2 p, vec4 w, float h, float aus, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / W_H; vec2 q = vec2(p.x / k + aus * (w.z - Z_WEIT) + Z_WEIT * 0.5, -p.y / k + w.w * 0.5); if (all(greaterThan(q, vec2(0.5))) && all(lessThan(q, w.zw - 0.5))) { z = vec3(w.xy + q, k); f = farbe; } }
void symbol(vec2 p, vec4 w, float h, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / B_H; vec2 q = vec2(p.x, -p.y) / k + w.zw * 0.5; if (all(greaterThan(q, vec2(0.5))) && all(lessThan(q, w.zw - 0.5))) { z = vec3(w.xy + q, k); f = farbe; } }
float kasten(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
'''
if __name__=='__main__':alle()
