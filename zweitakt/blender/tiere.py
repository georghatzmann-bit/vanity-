#!/usr/bin/env python3
"""Tiere fuer die Stadt: Katze, Taube, Kraehe, Bussard. Koerper aus weich verschmolzenen Kapseln (Marching Cubes), Fell und Federn als gemaltes Seitenbild.
Aufruf: python3 blender/tiere.py     (ca. 40 s) -> game/assets/models/leute/tiere.json + tiere.bin + <name>.png  (gleiches Format wie leute.*, siehe passanten.py)"""
import os,sys,json
import numpy as np
from PIL import Image,ImageFilter
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import passanten as P
from passanten import Rx,Ry,Rz,verkleinern,normalen
from skimage.measure import marching_cubes
C,S=np.cos,np.sin;rng=np.random.default_rng(4)
def kapsel(p,a,b,ra,rb):
    a,b=np.array(a,float),np.array(b,float);d=b-a;t=np.clip(((p-a)@d)/max(d@d,1e-9),0,1);return np.linalg.norm(p-a-t[:,None]*d,axis=1)-(ra+(rb-ra)*t)
def formen(teile,k,h,res):
    """teile: (Knochen, a, b, ra, rb, (sx,sy,sz) Stauchung) in Godot-Achsen (x rechts, y hoch, -z vorn) -> Netz + Gewichte"""
    lo=np.min([np.minimum(t[1],t[2])-max(t[3],t[4])*1.6 for t in teile],0)-h*2;hi=np.max([np.maximum(t[1],t[2])+max(t[3],t[4])*1.6 for t in teile],0)+h*2
    ax=[np.arange(l,u,h) for l,u in zip(lo,hi)];g=np.stack(np.meshgrid(*ax,indexing='ij'),-1);f=g.reshape(-1,3)
    def feld(p,je=False):
        D=[]
        for t in teile:
            s=np.array(t[5] if len(t)>5 else (1,1,1),float);m=(np.array(t[1])+np.array(t[2]))/2;D.append(kapsel((p-m)/s+m,(np.array(t[1])-m)/s+m,(np.array(t[2])-m)/s+m,t[3],t[4])*s.min())
        D=np.array(D)
        if je:return D
        r=D[0]
        for d in D[1:]:q=np.clip(.5+.5*(r-d)/k,0,1);r=r+(d-r)*q-k*q*(1-q)
        return r
    W=np.concatenate([feld(f[i:i+200000]) for i in range(0,len(f),200000)]).reshape(g.shape[:3]);v,t,_,_=marching_cubes(W,0.);v=v*h+lo
    D=feld(v,True);w=np.exp(-np.maximum(D-D.min(0),0)/(k*.55));bones=sorted({t_[0] for t_ in teile});G=np.zeros((len(v),max(bones)+1))
    for i,t_ in enumerate(teile):G[:,t_[0]]=np.maximum(G[:,t_[0]],w[i])
    return v,t,G/G.sum(1,keepdims=True)
def nach_blender(v):return np.stack([v[:,0],-v[:,2],v[:,1]],-1)
def packen(v,t,w,nk,uvf,ziele,platten=()):
    """Seitenbild: u = Laenge, v = Hoehe; platten = zusaetzliche flache Teile (V,T,UV,W)"""
    W=np.zeros((len(v),nk));W[:,:w.shape[1]]=w;st=[]
    for z in ziele:
        P_,T_,U_,W_=[],[],[],[];n=0
        a,b,u,g=verkleinern(nach_blender(v),t,uvf(v)[t],W,z);a=np.stack([a[:,0],a[:,2],-a[:,1]],-1);teile=[(a,b,u,g)]+list(platten);PP,NN,UU,WI,WG,IX=[],[],[],[],[],[]
        for a,b,u,g in teile:
            no=normalen(np.asarray(a,float),b);
            k=np.c_[b.ravel(),np.round(np.asarray(u).reshape(-1,2)*8192)];_,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();vi=b.ravel()[erst];PP.append(a[vi]);NN.append(no[vi]);UU.append(np.asarray(u).reshape(-1,2)[erst])
            gg=np.zeros((len(vi),max(nk,4)));gg[:,:g.shape[1]]=g[vi];o=np.argsort(-gg,1)[:,:4];q=np.take_along_axis(gg,o,1);q/=q.sum(1,keepdims=True);WI.append(o);WG.append(q);IX.append(inv.reshape(-1,3)[:,::-1]+n);n+=len(vi)
        q=np.round(np.concatenate(WG)*255).astype(int);q[:,0]+=255-q.sum(1);st.append((np.concatenate(PP).astype('<f4'),np.concatenate(NN).astype('<f4'),np.concatenate(UU).astype('<f4'),np.concatenate(WI).astype('u1'),q.clip(0,255).astype('u1'),[np.concatenate(IX).astype('<i4'),np.zeros((0,3),'<i4')]))
    return st
def laufen(J,elt,clips,pose,boden=None):
    out=[];info={};z=0
    for clip,n,rund,weg in clips:
        for i in range(n+1):
            R,ver,sk=pose(clip,i/n);p=np.zeros((len(J),3));Q=[None]*len(J)
            for b in range(len(J)):
                e=elt[b];Q[b]=(np.eye(3) if e<0 else Q[e])@R.get(b,np.eye(3));p[b]=J[b]+ver if e<0 else p[e]+(Q[e]*1.)@(J[b]-J[e])
            if boden:
                u=min(float((p[b]+Q[b]@(np.array(q)-J[b]))[1]) for b,q in boden);p[:,1]-=u if clip not in('rennen',) else u*.5
            out.append([np.c_[Q[b]@np.diag(sk.get(b,(1,1,1))),p[b]-Q[b]@np.diag(sk.get(b,(1,1,1)))@J[b]] for b in range(len(J))])
        info[clip]=dict(z=z,n=n,rund=rund,weg=weg);z+=n+1
    return np.array(out),info

# ================================================================ Katze: Laenge 0,5 m ohne Schwanz, Schulter 0,25 m
def katze():
    # Knochen: 0 Becken 1 Brust 2 Hals 3 Kopf 4..6 Schwanz, dann je Bein oben/unten/Pfote: 7-9 vl, 10-12 vr, 13-15 hl, 16-18 hr
    J=[(0,.225,.13),(0,.23,-.02),(0,.25,-.15),(0,.295,-.205),(0,.245,.19),(0,.25,.30),(0,.245,.40)];elt=[-1,0,1,2,0,4,5]
    T=[(0,(0,.215,.14),(0,.215,.05),.062,.060,(.86,1,1)),(1,(0,.212,.02),(0,.215,-.10),.064,.062,(.82,1.05,1)),(1,(0,.225,-.11),(0,.235,-.14),.052,.046,(.9,1,1)),(2,(0,.245,-.15),(0,.285,-.20),.040,.036),(3,(0,.302,-.215),(0,.300,-.232),.043,.040,(1,.92,1)),(3,(0,.286,-.262),(0,.283,-.272),.021,.017,(1.15,.85,1)),
       (3,(.026,.332,-.212),(.034,.362,-.210),.016,.004,(1,1,.55)),(3,(-.026,.332,-.212),(-.034,.362,-.210),.016,.004,(1,1,.55)),
       (4,(0,.243,.19),(0,.25,.30),.020,.016),(5,(0,.25,.30),(0,.245,.40),.016,.015),(6,(0,.245,.40),(0,.25,.47),.015,.009)]
    fuss=[]
    for i,(x,z,vorn) in enumerate(((-.036,-.115,1),(.036,-.115,1),(-.038,.135,0),(.038,.135,0))):
        b=7+i*3
        if vorn:g=[(x,.185,z),(x,.105,z+.018),(x*1.02,.026,z)];r=[.030,.017,.0125]
        else:g=[(x,.200,z),(x*1.05,.115,z-.028),(x*1.05,.075,z+.045)];r=[.042,.021,.0125]
        J+=g;elt+=[1 if vorn else 0,b,b+1];T.append((b,g[0],g[1],r[0],r[1],(.8,1,1)));T.append((b+1,g[1],g[2],r[1],r[2]))
        pf=(g[2][0],.014,g[2][2]-(.012 if vorn else .035));T.append((b+2,g[2],pf,r[2],.0135));T.append((b+2,pf,(pf[0],.012,pf[2]-.020),.0135,.0125,(1.15,.9,1)));fuss.append((b+2,(pf[0],0,pf[2]-.01)))
    J=np.array(J,float);v,t,w=formen(T,.022,.0062,0)
    def pose(c,x):
        R={};ver=np.zeros(3);a=2*np.pi*x
        def bein(b,o,u,p):R[b]=Rx(o);R[b+1]=Rx(u);R[b+2]=Rx(p)
        if c=='gehen':
            ver[1]=.004*C(2*a);R[1]=Rz(2*S(a))@Ry(3*C(a));R[0]=Ry(-3*C(a));R[2]=Rx(-4+2*C(2*a));R[3]=Rx(5-2*C(2*a))
            for b,ph,vo in((7,0,1),(10,.5,1),(13,.75,0),(16,.25,0)):
                q=(x+ph)%1;h=(16-32*q/.62) if q<.62 else -16+32*(.5-.5*C(np.pi*(q-.62)/.38));l=0 if q<.62 else S(np.pi*(q-.62)/.38);bein(b,h+(8*l if vo else 12*l),(-34*l) if vo else -30*l,-h*.7-14*l if vo else 28*l-h*.6)
            R[4]=Rx(38+3*S(a))@Ry(6*S(a));R[5]=Rx(20)@Ry(10*S(a-.8));R[6]=Rx(-28)@Ry(12*S(a-1.6))
        elif c=='rennen':
            f=C(a);ver[1]=.05*max(0,S(a+.6));R[0]=Rx(16*f);R[1]=Rx(-22*f);R[2]=Rx(-14-6*f);R[3]=Rx(22+8*f)
            for b,o in((7,0),(10,.35)):bein(b,46*C(a+o)-4,-26*max(0,-C(a+o+1)),-20)
            for b,o in((13,0),(16,.3)):bein(b,-48*C(a+o)+6,30*C(a+o),-14*C(a+o))
            R[4]=Rx(8+10*f);R[5]=Rx(-4+10*f);R[6]=Rx(-6)
        else:                                                           # sitzen: Hinterteil unten, Schwanz um die Pfoten, Blick wandert
            R[0]=Rx(46);R[1]=Rx(12);R[2]=Rx(-26);R[3]=Ry(26*S(a)*abs(S(a)))@Rx(-30+3*S(2*a));ver[1]=0
            for b in(7,10):bein(b,-58,0,0)
            for b in(13,16):bein(b,30,-112,36)
            R[4]=Rx(-62)@Ry(20);R[5]=Ry(46+4*S(3*a));R[6]=Ry(52+12*S(3*a+1))
        return R,ver,{}
    clips=[('gehen',28,1,.42),('rennen',18,1,1.25),('sitzen',90,1,0.)];B,info=laufen(J,elt,clips,pose,fuss)
    uvf=lambda p:np.stack([np.clip((p[:,2]+.30)/.80,.002,.998),np.clip(1-p[:,1]/.40,.002,.998)],-1)
    st=packen(v,t,w,len(J),uvf,(1900,340));H=W_=256
    def fell(art):
        y,x=np.mgrid[0:H,0:2*W_];z=x/(2*W_)*.80-.30;h=(1-(y/H))*.40;h=.40-y/H*.40;n=np.array(Image.fromarray((rng.random((H,2*W_))*255).astype('u1')).filter(ImageFilter.GaussianBlur(1.1))).astype('f4')/255-.5;n2=np.array(Image.fromarray((rng.random((H//8,W_//4))*255).astype('u1')).resize((2*W_,H),Image.BICUBIC)).astype('f4')/255-.5
        if art=='grau':gr,du,ba=np.array((.42,.37,.31)),np.array((.13,.11,.10)),np.array((.72,.67,.60))
        elif art=='rot':gr,du,ba=np.array((.72,.42,.19)),np.array((.50,.24,.08)),np.array((.90,.80,.68))
        else:gr,du,ba=np.array((.045,.043,.045)),np.array((.03,.03,.032)),np.array((.88,.86,.83))
        s=.5+.5*S(z*150+n2*5+h*16);s=np.where(z>.19,.5+.5*S(z*170),s)**2;f=gr+(du-gr)*(s*.85)[...,None];m=np.clip((.182-h)/.02,0,1)*(np.abs(z)<.17)
        if art=='schwarz':m=np.maximum(m,np.clip((.27-h+(-z-.12)*.4)/.02,0,1)*(z<-.11));m=np.maximum(m,(h<.07)*1.)
        else:m=np.maximum(m*.8,(h<.035)*.7);m=np.maximum(m,((h<.292)&(z<-.245))*.9)
        f=f+(ba-f)*m[...,None];f*=(1+n*.55)[...,None];e=((z+.252)/.0085)**2+((h-.309)/.0075)**2;f=np.where((e<1)[...,None],np.array((.62,.66,.16)),f);f=np.where((((z+.253)/.0035)**2+((h-.309)/.0068)**2<1)[...,None],.02,f);f=np.where(((z<-.283)&(h<.293)&(h>.281))[...,None],np.array((.62,.36,.34)),f)
        f=np.where(((h>.336)&(z<-.203)&(z>-.219))[...,None],f*.9+np.array((.10,.05,.05)),f);return Image.fromarray((np.clip(f,0,1)**(1/1.0)*255).astype('u1'))
    return dict(st=st,B=B,info=info,nk=len(J),bilder={'katze_'+a:fell(a) for a in('grau','rot','schwarz')},hoehe=.3)

# ================================================================ Vogel (Masse der Taube: Laenge 0,33 m, Spannweite 0,66 m)
def vogel(name,k,farben,breit,schwanz,schnabel):
    J=np.array([(0,.13,0),(0,.165,-.075),(0,.20,-.10),(-.030,.158,-.045),(-.15,.160,-.055),(.030,.158,-.045),(.15,.160,-.055),(0,.135,.085),(-.022,.075,.0),(.022,.075,.0)],float);elt=[-1,0,1,0,3,0,5,0,0,0]
    T=[(0,(0,.128,.06),(0,.135,-.045),.036,.047,(.95,1,1)),(0,(0,.128,.08),(0,.130,.11),.026,.012,(1.2,.7,1)),(1,(0,.155,-.065),(0,.192,-.095),.030,.020),(2,(0,.205,-.108),(0,.205,-.113),.0195,.018),(2,(0,.202,-.125),(0,.196,-.125-schnabel),.0075,.003)]
    for b,x in((8,-.022),(9,.022)):T+=[(b,(x,.095,.005),(x,.03,.012),.012,.0045),(b,(x,.03,.012),(x,.006,.0),.0045,.004),(b,(x,.005,.012),(x,.005,-.028),.004,.003,(1.6,.8,1))]
    v,t,w=formen(T,.012,.0042,0);pl=[];nk=len(J)
    def platte(R1,R2,bone_fn,uv0,uv1,quer=True):
        """Flaeche zwischen Vorder- und Hinterkante, beidseitig, leicht gewoelbt"""
        n=len(R1);V=np.r_[R1,R2,R1-[0,.0022,0],R2-[0,.0022,0]];F=[];U=[]
        q=lambda i:(uv0[0]+(uv1[0]-uv0[0])*i/(n-1));top,bot=uv0[1],uv1[1]
        for i in range(n-1):
            a,b,c,d=i,i+1,n+i+1,n+i;u=[(q(i),top),(q(i+1),top),(q(i+1),bot),(q(i),bot)]
            for x in((0,1,2),(0,2,3)):
                e=[(a,b,c,d)[y] for y in x];uu=[u[y] for y in x];A=V[e];no=np.cross(A[1]-A[0],A[2]-A[0])
                if no[1]<0:e=e[::-1];uu=uu[::-1]
                F.append(e);U.append(uu);F.append([y+2*n for y in e][::-1]);U.append(uu[::-1])
        W=np.zeros((4*n,nk));
        for i in range(4*n):
            for b,g in bone_fn(V[i]):W[i,b]=g
        pl.append((V,np.array(F),np.array(U,float),W))
    for f,b in((-1,3),(1,5)):
        x=np.array([.025,.06,.10,.15,.20,.25,.29,.33]);vk=np.array([-.055,-.070,-.080,-.082,-.072,-.050,-.022,.020]);tief=np.array([.105,.118,.122,.118,.105,.085,.062,.022])*breit;y=.160+.012*S(np.pi*x/.36)
        platte(np.c_[x*f,y,vk],np.c_[x*f,y-.004,vk+tief],lambda p,b=b:[(b,np.clip((.17-abs(p[0]))/.04,0,1)),(b+1,1-np.clip((.17-abs(p[0]))/.04,0,1))],(.02,.52),(.98,.98))
    x=np.linspace(-1,1,7);platte(np.c_[x*.020,.130+0*x,.085+0*x],np.c_[x*.052*(1.5 if breit>1.2 else 1),.128+0*x,.085+schwanz*(1-.12*x*x)],lambda p:[(7,1.)],(.02,.42),(.40,.50))
    F0={}
    def fluegel(R,sk,auf1,auf2,falt):
        for f,b in((-1,3),(1,5)):
            q=falt;R[b]=Rz(f*(auf1*(1-q)-38*q))@Ry(-f*78*q)@Rx(-10*q);R[b+1]=Rz(f*auf2*(1-q))@Ry(-f*(10*(1-q)+4*q));s=1-.42*q;sk[b]=(s,1,1-.25*q);sk[b+1]=(1-.42*q,1,1-.35*q)
    def pose(c,x):
        R={};sk={};ver=np.zeros(3);a=2*np.pi*x
        if c=='fliegen':
            s=S(a);fluegel(R,sk,6+42*s,18*S(a-.9)-4,0.);ver[1]=-.018*s;R[0]=Rx(6);R[7]=Rx(-4);
            for b in(8,9):R[b]=Rx(-78);sk[b]=(1,.6,1)
            R[1]=Rx(-26);R[2]=Rx(22)
        elif c=='gleiten':
            fluegel(R,sk,9+1.5*S(a),-3+2*S(a+1),0.);R[7]=Ry(5*S(a));R[1]=Rx(-26);R[2]=Rx(20)
            for b in(8,9):R[b]=Rx(-80);sk[b]=(1,.5,1)
        else:
            fluegel(R,sk,0,0,1.);R[0]=Rx(16);R[7]=Rx(-14)
            for b in(8,9):R[b]=Rx(-16)
            if c=='gehen':
                h=((x*2)%1);R[1]=Rx(-14+22*(h if h<.7 else (1-h)*2.3));R[2]=Rx(-4-16*(h if h<.7 else (1-h)*2.3));R[8]=Rx(-16+26*S(a));R[9]=Rx(-16-26*S(a))
            else:
                p=max(0.,S(a*3))**.6 if x<.66 else 0.;R[0]=Rx(16-34*p);R[7]=Rx(-14+6*p);R[1]=Rx(-10-66*p);R[2]=Rx(-4-26*p)@Ry(0 if p>0 else 38*S((x-.66)*18.5));R[8]=Rx(-16+34*p);R[9]=Rx(-16+34*p)
        return R,ver,sk
    clips=[('fliegen',14,1,0.),('gleiten',40,1,0.),('gehen',18,1,.13*k),('picken',80,1,0.)];B,info=laufen(J,elt,clips,pose)
    uvf=lambda p:np.stack([np.clip((p[:,2]+.16)/.30,.002,.998),np.clip((.24-p[:,1])/.24,.002,.998)*.40],-1);st=packen(v,t,w,nk,uvf,(760,150),pl)
    st=[(s[0]*k,)+s[1:] for s in st];B=B.copy();B[...,3]*=k
    y,x=np.mgrid[0:256,0:256];u,vv=x/255,y/255;n=np.array(Image.fromarray((rng.random((256,256))*255).astype('u1')).filter(ImageFilter.GaussianBlur(1))).astype('f4')/255-.5;f=np.zeros((256,256,3));z=u*.30-.16;h=.24-vv/.40*.24;ruecken,bauch,hals,kopf_,schn,fl,fl2,band=[np.array(q) for q in farben]
    mi=lambda A,B_,m:A+(B_-A)*np.clip(m,0,1)[...,None];f=mi(np.broadcast_to(bauch,f.shape),ruecken,(h-.125)/.02);f=mi(f,hals,(-z-.055)/.012*(h>.14));f=mi(f,kopf_,(h-.186)/.008*(z<-.08));f=mi(f,schn,((z<-.126)&(h>.18))*1.);f=mi(f,schn*np.array((1.4,.7,.6)),((h<.05))*1.);f=mi(f,np.array((.75,.30,.08)),(((z+.115)/.0042)**2+((h-.208)/.0042)**2<1)*1.);f=mi(f,np.zeros(3),(((z+.115)/.0022)**2+((h-.208)/.0022)**2<1)*1.)
    m=vv>=.51;q=(vv-.52)/.46;feder=.5+.5*np.abs(S(u*np.pi*22+q*2.2));F2=mi(np.broadcast_to(fl,f.shape),fl2,(q-.42)/.1);F2=mi(F2,band,(np.abs(q-.60)<.045)*(u<.55)+(np.abs(q-.80)<.05)*(u<.45));F2=mi(F2,fl2*.6,(u-.62)/.2*(q>.2));F2=F2*(.72+.28*feder)[...,None];f=np.where(m[...,None],F2,f)
    m=(vv>.41)&(vv<.51);q=(vv-.42)/.08;F3=mi(np.broadcast_to(ruecken,f.shape),band,(q-.72)/.05);F3=F3*(.75+.25*np.abs(S(u*np.pi*14)))[...,None];f=np.where(m[...,None],F3,f);f=np.clip(f*(1+n*.35)[...,None],0,1)
    return dict(st=st,B=B,info=info,nk=nk,bilder={name:Image.fromarray((f*255).astype('u1'))},hoehe=.2*k)
if __name__=='__main__':
    js=dict(leute={});bi=bytearray()
    def ab(a):o=len(bi);bi.extend(a.tobytes());bi.extend(b'\0'*(-len(bi)%4));return [o,int(a.size)]
    D=[katze(),vogel('taube',1.,((.42,.45,.50),(.50,.52,.57),(.20,.34,.30),(.30,.33,.38),(.30,.27,.27),(.60,.62,.66),(.52,.55,.60),(.10,.10,.12)),1.,.095,.018),
       vogel('kraehe',1.42,((.035,.035,.045),(.03,.03,.036),(.04,.04,.055),(.03,.03,.04),(.05,.05,.055),(.035,.036,.05),(.03,.03,.04),(.025,.025,.03)),1.12,.105,.036),vogel('bussard',1.85,((.26,.18,.11),(.62,.50,.36),(.32,.23,.15),(.30,.22,.14),(.16,.14,.12),(.30,.21,.13),(.52,.42,.31),(.18,.13,.09)),1.5,.115,.016)]
    for d in D:
        s_=[dict(p=ab(s[0]),n=ab(s[1]),uv=ab(s[2]),kn=ab(s[3]),gw=ab(s[4]),i0=ab(s[5][0]),i1=ab(s[5][1])) for s in d['st']];B=d['B'];M=np.concatenate([B[...,0,:],B[...,1,:],B[...,2,:]],-1).reshape(len(B),d['nk']*3,4).astype('<f2');b=ab(M)+[d['nk']*3,len(B)]
        for n,im in d['bilder'].items():im.save(P.AUS+n+'.png',optimize=True);js['leute'][n]=dict(frau=False,hoehe=d['hoehe'],stufen=s_,bild=b,clips=d['info']);print(n,[len(s[5][0]) for s in d['st']])
    open(P.AUS+'tiere.bin','wb').write(bi);json.dump(js,open(P.AUS+'tiere.json','w'),separators=(',',':'));print('tiere.bin',len(bi)//1024,'KB')
