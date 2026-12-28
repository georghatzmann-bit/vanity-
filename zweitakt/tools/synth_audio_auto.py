#!/usr/bin/env python3
"""Kleine Klaenge fuer den Opel Rocks, selbst gerechnet (keine fremden Aufnahmen): Blinkerrelais und Scheibenwischer.
  python3 tools/synth_audio_auto.py     -> game/assets/audio/fx/blinker_an.wav, blinker_aus.wav, wischer.wav"""
import numpy as np,os,wave
from scipy.signal import butter,sosfilt
SR=44100;Z=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','game','assets','audio','fx');r=np.random.default_rng(5)
def schreib(n,x,db):
    x=x/np.abs(x).max()*10**(db/20);f=int(.004*SR);x[-f:]*=np.linspace(1,0,f);p=os.path.join(Z,n+'.wav')
    with wave.open(p+'.neu','wb') as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes((x*32767).astype('<i2').tobytes())
    os.replace(p+'.neu',p)
def band(x,a,b):return sosfilt(butter(2,[a,b],'band',fs=SR,output='sos'),x)
def relais(hoch,prell):
    """Zunge schlaegt an: kurzer heller Schlag, Gehaeuse aus duennem Kunststoff klingt nach, prellt einmal"""
    t=np.arange(int(.075*SR))/SR;x=np.zeros_like(t)
    for ab,g in((.0015,1.),(.0015+prell,.35)):
        u=t-ab;m=u>=0;u=np.where(m,u,0)
        for f,q,a in((620,.011,.55),(1480,.008,.8),(2750,.0052,1.),(4300,.0032,.7),(6900,.0018,.45)):x+=m*g*a*np.exp(-u/q)*np.sin(2*np.pi*f*hoch*u+f)
        x+=m*g*.6*np.exp(-u/.0012)*r.normal(size=len(t))
    return sosfilt(butter(1,220,'high',fs=SR,output='sos'),x)
def wischer():
    """ein ganzer Lauf, hin und zurueck, 1,3 s: Gummi streicht ueber nasses Glas, kleiner Getriebemotor brummt, an den Enden klappt der Gummi um"""
    n=int(1.3*SR);t=np.arange(n)/SR;v=np.abs(np.sin(np.pi*t/.65))**.8;w=r.normal(size=n);x=band(w,900,3800)*.5+band(w,250,800)*.55;x*=v*(1+.35*np.sin(2*np.pi*(38+9*v)*t))
    hin=t<.65;x*=np.where(hin,1.,.8);mot=sum(a*np.sin(2*np.pi*f*t+.9*np.sin(2*np.pi*1.54*t)+f) for f,a in((92,1.),(184,.6),(368,.35),(740,.12)));x+=.05*mot*(.6+.4*v)
    for ab in(.64,1.285):u=t-ab;m=u>=0;u=np.where(m,u,0);x+=m*.35*np.exp(-u/.012)*(np.sin(2*np.pi*170*u)+.5*np.sin(2*np.pi*410*u))
    f=int(.02*SR);x[:f]*=np.linspace(0,1,f);x[-f:]*=np.linspace(1,0,f);return x
schreib('blinker_an',relais(1.,.0062),-6);schreib('blinker_aus',relais(.84,.0085),-8);schreib('wischer',wischer(),-9)
