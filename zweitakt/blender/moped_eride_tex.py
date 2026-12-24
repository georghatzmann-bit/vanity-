#!/usr/bin/env python3
"""Anzeige des E Ride Pro SR als Textur (eigene Zeichnung, kein Firmenzeichen) -> game/assets/models/mopeds/tex/tacho_eride.png"""
import math,os
from PIL import Image,ImageDraw,ImageFont,ImageFilter
ZIEL=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','game','assets','models','mopeds','tex')
FI='/usr/share/fonts/opentype/inter/'
def _f(n,g):return ImageFont.truetype(FI+n+'.otf',g)
def anzeige_bild(w=1024,h=584,tempo='0',modus='RACE'):
    S=2;W,H=w*S,h*S;im=Image.new('RGB',(W,H),(4,5,9));d=ImageDraw.Draw(im)
    for y in range(H):                                                                 # leichter blauer Verlauf unter dem Bogen
        t=y/H;d.line([(0,y),(W,y)],fill=(int(4+6*t),int(5+8*t),int(9+20*t)))
    # Bogen: heller Streifen, zur Mitte dicker
    b=Image.new('L',(W,H),0);e=ImageDraw.Draw(b);cx=W/2;R=W*1.12;cy=H*.70-R
    for i in range(400):
        x=W*(.02+.96*i/399);u=(x-cx)/(W*.48);y=cy+math.sqrt(R*R-(x-cx)**2);k=(1-u*u)*H*.050+2;e.rectangle([x-3*S,y-k,x+3*S,y],fill=int(255*(.35+.65*(1-abs(u)))))
    im.paste(Image.new('RGB',(W,H),(226,238,232)),(0,0),b.filter(ImageFilter.GaussianBlur(3*S)));d=ImageDraw.Draw(im)
    g=(74,226,96);ws=(240,243,246);gr=(150,158,168);z=lambda p,t,f,c,a='lm':d.text((p[0]*W,p[1]*H),t,font=f,fill=c,anchor=a)
    kl,mi=_f('Inter-SemiBold',30*S),_f('Inter-BoldItalic',34*S) if os.path.exists(FI+'Inter-BoldItalic.otf') else _f('Inter-Bold',34*S)
    z((.045,.075),'TRIP A',kl,g);z((.045,.145),'TRIP B',kl,ws);z((.43,.075),'12.4 km',mi,ws,'rm');z((.43,.145),'86.0 km',mi,ws,'rm');z((.60,.075),'ODO',kl,ws);z((.955,.075),'1742 km',mi,ws,'rm')
    for a,c in((.045,.43),(.60,.955)):d.line([(a*W,.20*H),(c*W,.20*H)],fill=(90,98,110),width=2*S)
    z((.50,.42),tempo,_f('Inter-Bold',190*S),ws,'mm');z((.72,.53),'km/h',_f('Inter-SemiBold',36*S),gr)
    # Zurueckladen: drei gruene Pfeile im Dreieck, Blitz
    c=(.215*W,.46*H);r=.085*H
    for k in range(3):
        a=[(c[0]+r*math.cos(math.radians(-90+120*j)),c[1]+r*math.sin(math.radians(-90+120*j))) for j in range(3)];p,q=a[k],a[(k+1)%3];u=lambda t:(p[0]+(q[0]-p[0])*t,p[1]+(q[1]-p[1])*t);d.line([u(.12),u(.72)],fill=g,width=7*S);m=u(.9);dx,dy=q[0]-p[0],q[1]-p[1];n=math.hypot(dx,dy);dx/=n;dy/=n;o=u(.68);d.polygon([m,(o[0]-dy*.17*r*1.3,o[1]+dx*.17*r*1.3),(o[0]+dy*.17*r*1.3,o[1]-dx*.17*r*1.3)],fill=g)
    d.polygon([(c[0]+4*S,c[1]-18*S),(c[0]-10*S,c[1]+4*S),(c[0]-1*S,c[1]+4*S),(c[0]-4*S,c[1]+20*S),(c[0]+10*S,c[1]-3*S),(c[0]+1*S,c[1]-3*S)],fill=g)
    z((.045,.90),'16:34',_f('Inter-Bold',62*S),ws);z((.50,.90),modus,_f('Inter-Bold',56*S),{'ECO':(74,226,96),'SPORT':(255,150,30),'RACE':(240,52,40)}[modus],'mm')
    x0,x1,y0,y1=.765*W,.935*W,.86*H,.945*H;z((.85,.80),'78 %',_f('Inter-SemiBold',32*S),ws,'mm');d.rounded_rectangle([x0,y0,x1,y1],6*S,outline=ws,width=4*S);d.rectangle([x1+2*S,y0+.022*H,x1+10*S,y1-.022*H],fill=ws)
    for i in range(5):
        a=x0+8*S+i*(x1-x0-12*S)/5;d.rectangle([a,y0+8*S,a+(x1-x0-12*S)/5-5*S,y1-8*S],fill=g if i<4 else (38,48,42))
    return im.resize((w,h),Image.LANCZOS)
def alle():
    os.makedirs(ZIEL,exist_ok=True);anzeige_bild().save(os.path.join(ZIEL,'tacho_eride.png'));print('tacho_eride.png')
if __name__=='__main__':alle()
