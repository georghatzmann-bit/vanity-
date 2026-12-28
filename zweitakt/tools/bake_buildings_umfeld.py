#!/usr/bin/env python3
"""ZWEITAKT - Umfeldkarte fuer Spiegelungen: was steht den Fenstern gegenueber? (shaders/spiegel.gdshaderinc)
Zwei Karten der ganzen Stadt, 2 m je Punkt (1536 x 2048, Westen links, Norden oben):
  umfeld_h.f16  Hoehe der Oberflaeche in m (Spielhoehe, mit Haeusern und Baeumen), half float
  umfeld_f.png  Farbe (Dach, Strasse, Wiese aus dem Luftbild; am Rand der Haeuser die Wandfarbe) + Alpha: 1 Haus, .5 Baum oder Busch, 0 Boden
Eingang: $ZT_ROH (out/dom.npy, dop/), game/data, bld_raw/putz.json (schreibt tools/bake_buildings.py, das dieses Skript am Ende selbst aufruft).
Aufruf einzeln: python3 tools/bake_buildings_umfeld.py -> danach game/dev/bake_buildings.gd -- nur=umfeld"""
import json,os,sys,numpy as np,cv2
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
def bauen(W,B,putz):
    """W = Weltdaten aus bake_buildings.laden(), B = das Modul, putz = {Hausnummer: (r,g,b)}"""
    w,h=1536,2048
    dom=np.asarray(W.dom,np.float32)-380.;bod=cv2.resize(W.hgt[:2048,:1536].astype(np.float32),(3072,4096),interpolation=cv2.INTER_LINEAR)
    # Hausmaske aus den Grundrissen: 2-fach fein, damit schmale Haeuser und Luecken bleiben
    m=np.zeros((4096,3072),np.uint8);wand=np.full((4096,3072,3),(200,196,186),np.uint8);idx=np.zeros((4096,3072),np.int32)
    for i,q in enumerate(W.M):
        if len(q['p'])<3:continue
        P=np.round((np.array(q['p'],float)+[1536,2048])*16).astype(np.int32)
        cv2.fillPoly(m,[P],1,shift=4);cv2.fillPoly(idx,[P],i+1,shift=4)
        if i in putz:cv2.fillPoly(wand,[P],tuple(int(x) for x in putz[i]),shift=4)
    hoch=np.maximum(dom,bod);veg=((hoch-bod)>1.4)&(cv2.dilate(m,np.ones((3,3),np.uint8))==0)
    # neue Haeuser fehlen im Hoehenmodell: mindestens die Hoehe aus den Grundrissdaten
    e=np.array([0.]+[b['o'][1]+b['e'] for b in W.B],np.float32);fuss=np.where(idx>0,e[idx],-99.);hoch=np.maximum(hoch,fuss)
    a=hoch.reshape(h,2,w,2);H=a.max((1,3))*.6+a.mean((1,3))*.4
    f=np.zeros((h,w,3),np.float32)
    for j in range(8):
        for i in range(6):
            if (T:=B.kachel(i,7-j)) is not None:f[j*256:j*256+256,i*256:i*256+256]=cv2.resize(T,(256,256),interpolation=cv2.INTER_AREA)
        B._t.clear()
    sued=np.arange(h)*2-2048>-252;f[sued]=f[sued]*B.NAHT_G+B.NAHT_O
    c=np.clip(B.srgb(B.albedo(f,np.array([0.,1.,0.])))*255,0,255)
    H1=m.reshape(h,2,w,2).max((1,3))>0;innen=cv2.erode(H1.astype(np.uint8),np.ones((3,3),np.uint8))>0;rand=H1&~innen
    wf=wand.reshape(h,2,w,2,3).mean((1,3));c[rand]=wf[rand];V=veg.reshape(h,2,w,2).mean((1,3))>.4
    A=np.where(H1,255,np.where(V,128,0)).astype(np.uint8)
    H.astype('<f2').tofile(B.RAW+'/umfeld_h.neu');os.replace(B.RAW+'/umfeld_h.neu',B.RAW+'/umfeld_h.f16')
    cv2.imwrite(B.RAW+'/umfeld_neu.png',np.dstack([c[...,::-1].astype(np.uint8),A]));os.replace(B.RAW+'/umfeld_neu.png',B.RAW+'/umfeld_f.png')
    print('Umfeldkarte',H.shape,'Hoehe %.1f bis %.1f m, Haeuser %.1f %%, Baeume %.1f %%'%(H.min(),H.max(),H1.mean()*100,V.mean()*100))
if __name__=='__main__':
    import bake_buildings as B
    B.laden();p=B.RAW+'/putz.json';bauen(B.W,B,{int(k):v for k,v in json.load(open(p)).items()} if os.path.exists(p) else {})
