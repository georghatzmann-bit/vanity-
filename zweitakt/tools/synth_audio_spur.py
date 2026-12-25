"""Drehzahlverlauf einer Motoraufnahme aus den Zuendungen: spur(id) -> Ton, Umdrehungen/s, Kurbelphase je Abtastwert.
Aufnahmen liegen NICHT im Projekt: Ordner in TONROH, je Aufnahme <Nummer>/a.wav (Quellen: docs/QUELLEN.md)."""
import os, sys
from synth_audio_dsp import *
from scipy.ndimage import gaussian_filter1d
ROH = os.environ.get("TONROH", "roh"); CACHE = os.environ.get("TONCACHE", "out")
def lade(i):
    x,fs=read_wav(os.path.join(ROH,str(i),"a.wav")); x=x.astype(float); return x if x.ndim==1 else x[:,0] if np.std(x[:,0])>=np.std(x[:,1]) else x[:,1]
def grob(x,fs,fmin,fmax,sprung=.10,ord_=(1,),harm=10):
    """Harmonische Summe + Viterbi auf 6-kHz-Fassung"""
    d=7; y=signal.decimate(x,d,ftype="fir"); r=fs/d; hop=int(r*.02); 
    F=np.geomspace(fmin,fmax,int(np.log2(fmax/fmin)*60)+1); n=len(y)//hop; S=np.zeros((n,len(F)))
    for nf,wlo,whi in ((2048,0,45),(1024,38,110),(512,95,400)):     # Fenster passend zur Umdrehung
        sel=(F>=wlo)&(F<whi)
        if not sel.any(): continue
        N=nf*4; w=np.hanning(nf); P=np.pad(y,(nf//2,nf)); 
        idx=np.arange(n)*hop
        X=np.abs(np.fft.rfft(np.stack([P[j:j+nf]*w for j in idx]),N)); X=np.log1p(X/(np.median(X)+1e-9)); X-=gaussian_filter1d(X,N*40/r,axis=1)   # Huelle abziehen
        fr=F[sel]; s=np.zeros((n,len(fr)))
        for h in range(1,harm+1):
            b=fr*h*N/r; b0=np.clip(b.astype(int),0,N//2-1); v=X[:,b0]*(1-(b-b0))+X[:,b0+1]*(b-b0); v[:,b>=N//2-1]=0; s+=v/h**.35
            b=fr*(h-.5)*N/r; b0=np.clip(b.astype(int),0,N//2-1); v=X[:,b0]; s-=.30*v/h**.35
        S[:,sel]=np.maximum(S[:,sel],s/np.sqrt(nf))
    S=S/(S.std()+1e-9); K=len(F); m=max(2,int(60*sprung)); C=S[0].copy(); B=np.zeros((n,K),int); pen=np.abs(np.arange(-m,m+1))*.28
    for t in range(1,n):
        P=np.stack([np.concatenate([np.full(max(0,-k),-1e9),C[max(0,k):K+min(0,k)],np.full(max(0,k),-1e9)]) for k in range(-m,m+1)])-pen[:,None]; j=P.argmax(0); B[t]=np.clip(np.arange(K)+j-m,0,K-1); C=P[j,np.arange(K)]+S[t]
    p=np.zeros(n,int); p[-1]=C.argmax()
    for t in range(n-1,0,-1): p[t-1]=B[t,p[t]]
    return (np.arange(n)*hop)/r, F[p]
def fein(x,fs,t,f,runden=3,harm=8):
    """Phase nachziehen: Heterodyn der Harmonischen, gewichtete Frequenzabweichung"""
    n=len(x); T=np.arange(n)/fs; g=np.interp(T,t,gaussian_filter1d(f,1.5)); d=30
    for r in range(runden):
        ph=np.cumsum(g)/fs; num=den=0
        bw=(6.,5.,4.)[r]
        for h in range(1,harm+1):
            c=x*np.exp(-2j*np.pi*h*ph); c=c[:n//d*d].reshape(-1,d).mean(1); s=signal.butter(2,bw*h**.4/(fs/d/2),output="sos"); c=signal.sosfiltfilt(s,c); dc=np.gradient(c)*fs/d
            num=num+h*np.imag(np.conj(c)*dc); den=den+h*h*np.abs(c)**2
        k=fs/d*.02; dw=gaussian_filter1d(num,k)/(gaussian_filter1d(den,k)+1e-12)/(2*np.pi); lim=.08*g[::d][:len(dw)]; g=g+np.interp(T,np.arange(len(dw))*d/fs,np.clip(dw,-lim,lim)); g=np.maximum(g,6)
    return g,np.cumsum(g)/fs
def spur(i,ber,cache=True):
    fn=os.path.join(CACHE,"spur_%s.npz"%i); key=repr(ber)
    if cache and os.path.exists(fn):
        z=np.load(fn)
        if str(z["key"])==key: return lade(i),z["g"].astype(float),z["ph"].astype(float)
    x=lade(i); fs=SR; g=np.zeros(len(x)); ph=np.zeros(len(x))
    for (a,b,lo,hi) in ber:
        s=slice(int(a*fs),min(len(x),int(b*fs))); t,f=grob(x[s],fs,lo,hi); q,p=fein(x[s],fs,t,f); g[s]=q; ph[s]=p
    np.savez(fn,g=g.astype(np.float32),ph=ph,key=key); return x,g,ph
