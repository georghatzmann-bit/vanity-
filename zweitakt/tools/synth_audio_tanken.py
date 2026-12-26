#!/usr/bin/env python3
"""Klaenge beim Tanken aus EINER echten Aufnahme: jemand tankt ein Motorrad und haengt den Schlauch wieder ein ("Gas_Station.wav" von mireia_af, freesound.org/s/152809, CC0).
Aufruf: python3 synth_audio_tanken.py aufnahme.wav [zielordner]    Stellen in Sekunden: 1-13 Pumpe laeuft, 13-16 Benzin rauscht laut in den Tank, 18.2 Pistole raus, 24.7 Griff, 30.2 eingehaengt"""
import sys,os
import numpy as np
from scipy import signal as S, ndimage
from synth_audio_dsp import SR, write_wav, lufs
from synth_audio_aufnahmen import spitzlaut, eben
Q=sys.argv[1];Z=sys.argv[2] if len(sys.argv)>2 else os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/audio/fx')
import subprocess
X=np.frombuffer(subprocess.run(['ffmpeg','-v','error','-i',Q,'-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True).stdout,np.float32).astype(float)
def band(x,u=None,o=None):
    if u:x=S.sosfiltfilt(S.butter(3,u,'hp',fs=SR,output='sos'),x)
    if o:x=S.sosfiltfilt(S.butter(3,o,'lp',fs=SR,output='sos'),x)
    return x
def st(a,b,u=None,o=None):return band(X[int(max(a-.3,0)*SR):int((b+.3)*SR)],u,o)[int(min(a,.3)*SR):][:int((b-a)*SR)]
def schleife(x,u=.6):
    n=int(u*SR);w=np.linspace(0,1,n);k=x[:-n].copy();k[:n]=k[:n]*np.sin(w*np.pi/2)+x[-n:]*np.cos(w*np.pi/2);return k
def raus(n,x,ziel,loop=False):
    l=float(lufs(np.stack([x,x],1)*.5**.5)) if loop else spitzlaut(x);x=x*10**((ziel-l)/20);s=np.abs(x).max()
    if s>.93:x=np.tanh(x/.93*1.0)*.93 if s<2 else x/s*.93
    p=f'{Z}/{n}.wav';write_wav(p+'.neu',x,SR,loop);os.replace(p+'.neu',p);os.path.exists(p+'.neu.import') and (os.remove(p+'.neu.import') if os.path.exists(p+'.import') else os.replace(p+'.neu.import',p+'.import'));print(n,round(len(x)/SR,2),'s Spitze',round(float(np.abs(x).max()),2))
def schlag(a,b,u,p=1.,halt=.0):
    """Schlag vom Hintergrund befreien: leise Teile ziehen sich weg"""
    x=st(a,b,u,9000);e=ndimage.gaussian_filter1d(ndimage.maximum_filter1d(np.abs(x),int(.012*SR)),.006*SR);g=np.clip((e/e.max()-.10)/.35,0,1)**.8;x=x*g;n=int(.004*SR);x[:n]*=np.linspace(0,1,n);m=int(.05*SR);x[-m:]*=np.linspace(1,0,m)
    return S.resample_poly(x,1000,int(1000*p)) if p!=1. else x
if __name__=='__main__':
    raus('tank_pumpe',schleife(eben(st(1.5,12.6,60,900))),-24,True)
    raus('tank_rauscht',schleife(eben(st(1.7,15.7,500,9000)),.5),-24,True)
    raus('tank_haengt',schlag(30.18,30.98,180),-17);raus('tank_klack',schlag(30.18,30.42,500,1.18),-15);raus('tank_steckt',schlag(18.2,18.72,350),-20);raus('tank_greif',schlag(24.7,25.45,160),-20);raus('tank_deckel',schlag(26.15,26.52,300,1.1),-21)
