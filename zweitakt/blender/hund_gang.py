#!/usr/bin/env python3
"""Gangarten des Hundes aus echten Messungen: Schritt, Trab und Galopp von sechs Hunden, Winkel aller Beinglieder, Heben und Neigen des Rumpfes.
Quelle: Catavitello, Ivanenko, Lacquaniti (2015), "Planar Covariation of Hindlimb and Forelimb Elevation Angles during Terrestrial and Aquatic Locomotion of Dogs", PLOS ONE,
doi 10.1371/journal.pone.0133936, S1 Dataset, CC BY 4.0. (journals.plos.org, "Supporting Information"; auspacken, nicht im Projekt)
Aufruf: python3 blender/hund_gang.py "<Ordner>/S1_DataSet/Dogs Data"   -> game/assets/models/hund/gang.json
Winkel in Grad gegen die Senkrechte, + = das untere Ende zeigt nach vorn. 64 Werte je Schritt: 0..31 Pfote am Boden (vom Aufsetzen bis zum Abstossen), 32..63 Pfote in der Luft."""
import scipy.io as sio,numpy as np,glob,os,sys,json
A=lambda x:np.atleast_1d(x)
AUS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../game/assets/models/hund/gang.json')
def lade(ordner):
    for f in sorted(glob.glob(os.path.join(ordner,'Dog*.mat'))):
        d=sio.loadmat(f,squeeze_me=True,struct_as_record=False)['dogdata']
        for g in d._fieldnames:
            for t in A(getattr(d,g)):
                if not hasattr(t,'forelimb'):continue
                for fl,hl in zip(A(t.forelimb),A(t.hindlimb)):
                    if not hasattr(fl,'fname'):continue
                    z=''.join(c for c in str(fl.fname).split('_')[-1].split('fps')[0] if c.isdigit());yield dict(gang=g,fps=float(z or 60),fl=fl,hl=hl)
def P(l):return {str(p.label):np.c_[A(p.X).astype(float),A(p.Y).astype(float)] for p in A(l.P) if hasattr(p,'label')}
def glatt(x,h):
    f=np.fft.rfft(x);f[h+1:]=0;return np.fft.irfft(f,len(x))
def res(x,a,b,n):return np.interp(np.linspace(a,b,n,endpoint=False),np.arange(len(x)),x)
def zeh(l,h):
    """Winkel der Zehen aus den Markern (das Feld toes ist eine Kopie von foot)"""
    p=P(l);a,b=p['VMT'],p['DPH'];s,g=p['SCA'],p['GTR'];vor=np.sign(np.nanmedian((s-g)[:,0]));hoch=np.sign(np.nanmedian((g-b)[:,1]));d=b-a;return np.degrees(np.arctan2(d[:,0]*vor,-d[:,1]*hoch))
def beine(D,g,lead=None):
    F,H,df,dh=[],[],[],[]
    for t in D:
        if t['gang']!=g:continue
        for l,seg,out,du in((t['fl'],('scapula','upperarm','lowerarm','hand'),F,df),(t['hl'],('thigh','shank','foot','_zeh'),H,dh)):
            le=A(l.lead);w=[(zeh(l,1) if s=='_zeh' else A(getattr(l,s)).astype(float)) for s in seg];w[-1]=np.degrees(np.unwrap(np.radians(np.nan_to_num(w[-1],nan=50.))))
            for i,(a,b,c) in enumerate(np.array(l.cp,float).reshape(-1,3)-1):
                if lead is not None and (i>=len(le) or int(le[i])!=lead) or c>=len(w[0]) or not a<b<c:continue
                X=np.array([np.r_[res(x,a,b,32),res(x,b,c,32)] for x in w])
                if np.isnan(X).any():continue
                X[3]-=360*np.round(X[3].mean()/360);out.append(X);du.append((b-a)/(c-a))
    m=lambda L:[np.round(glatt(np.median(np.array(L)[:,i],0),9),2).tolist() for i in range(4)]
    return m(F),m(H),float(np.median(df)),float(np.median(dh))
def rumpf(D,g):
    """Hoehe von Widerrist und Huefte (Anteil der Rumpflaenge) und Rumpflaenge ueber die Phase einer Hinterpfote; gerade = beide Seiten gleich, schief = Wippen zur Seite"""
    R=[]
    for t in D:
        if t['gang']!=g:continue
        p=P(t['hl']);s,h=p['SCA'],p['GTR'];x=np.arange(len(s));vy=np.sign(np.nanmean(h[:,1]-p['DPH'][:,1]));L=np.hypot(*(s-h).T)
        for a,b,c in np.array(t['hl'].cp,float).reshape(-1,3)-1:
            if c>=len(s) or c<=a:continue
            u=np.linspace(a,c,33);e=np.array([np.interp(u,x,y) for y in(s[:,1]*vy,h[:,1]*vy,L)])
            if np.isnan(e).any():continue
            e=e[:,:32]-(e[:,32:]-e[:,:1])*np.linspace(0,1,32,endpoint=False);R.append(e-e.mean(1,keepdims=True))
    M=np.median(np.array(R),0);M=np.array([glatt(m,4) for m in M]);G=(M+np.roll(M,16,1))/2 if g!='galopping' else M;return [np.round(m,4).tolist() for m in G],[np.round(m,4).tolist() for m in (M-G)]
if __name__=='__main__':
    D=list(lade(sys.argv[1]));js=dict(quelle='Catavitello u. a. 2015, PLOS ONE, doi 10.1371/journal.pone.0133936, CC BY 4.0')
    for n,g in(('schritt','walking'),('trab','trotting')):
        f,h,df,dh=beine(D,g);G,S=rumpf(D,g);js[n]=dict(vorn=[f,f],hinten=[h,h],stand_v=round(df,3),stand_h=round(dh,3),rumpf=G,schief=S);print(n,df,dh)
    f0,h0,a,b=beine(D,'galopping',1);f1,h1,c,d=beine(D,'galopping',0);G,S=rumpf(D,'galopping');js['galopp']=dict(vorn=[f0,f1],hinten=[h0,h1],stand_v=round((a+c)/2,3),stand_h=round((b+d)/2,3),rumpf=G,schief=S);print('galopp',a,c,b,d)
    # Phase des Aufsetzens [hinten links, hinten rechts, vorn links, vorn rechts] in Schritten: Schritt seitlich nacheinander, Trab ueber Kreuz, Galopp reihum (Median der Messungen)
    js['schritt']['phase']=[0,.5,.10,.60];js['trab']['phase']=[0,.5,.47,.97];js['galopp']['phase']=[.11,0,.44,.59]
    os.makedirs(os.path.dirname(AUS),exist_ok=True);json.dump(js,open(AUS+'.neu','w'),separators=(',',':'));os.replace(AUS+'.neu',AUS);print(os.path.getsize(AUS)//1024,'KB')
    np.set_printoptions(precision=0,suppress=True,linewidth=200);print(np.array(js['schritt']['hinten'][0][3])[::4],np.array(js['trab']['hinten'][0][3])[::4],np.array(js['galopp']['hinten'][0][3])[::4])
