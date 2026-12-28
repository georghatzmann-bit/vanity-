#!/usr/bin/env python3
"""Yamaha R125: Werkzeug fuer die grossen gewoelbten Verkleidungsteile (nur fuer moped_r125_*). Masse mm.
Haut = grobes Netz aus benannten, gemessenen Punkten mit beliebigen Vielecken. Darueber laeuft eine Unterteilungsflaeche (Catmull-Clark), die genau durch die Punkte geht und
ueberall glatt gewoelbt ist; nur wo kante() eingetragen ist, knickt sie. Knicke werden mit festem Radius ausgerundet, danach fallen ueberfluessige Punkte weg.
schale() macht daraus ein Kunststoffteil mit Wandstaerke, gerundetem Rand und Innenhaut. (sparen, normalen, streif, schale, zellen: Kopie aus moped_ninja_blech)"""
import hashlib,pickle
from moped_lib import *
from moped_lib import CACHE
from scipy.sparse import csr_matrix,diags,identity,vstack as _vst
from scipy.sparse.linalg import splu
from scipy.spatial import cKDTree
_QUELLE=open(os.path.abspath(__file__)).read()
def _rand(T):
    e=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]);s=np.sort(e,1);_,i,c=np.unique(s,axis=0,return_inverse=True,return_counts=True);return e[c[np.asarray(i).ravel()]==1]
def schleifen(E):
    nx={int(a):int(b) for a,b in E};L=[]
    while nx:
        a=next(iter(nx));l=[a];b=nx.pop(a)
        while b!=l[0]:
            l.append(b)
            if b not in nx:break
            b=nx.pop(b)
        L.append(l)
    return L

# ================================================================ Unterteilung
def _teile(n,F,S,fest,uv=None):
    """eine Stufe fuer beliebige Vielecke: Matrix alt->neu, neue Vierecke, neue Knickkanten {(a,b):r}, Herkunft je neuem Viereck (Feld, Ecke)"""
    m=len(F);gr=np.array([len(f) for f in F]);fi=np.repeat(np.arange(m),gr);a=np.concatenate(F);st=np.r_[0,np.cumsum(gr)];po=np.arange(len(a))-st[fi];b=a[st[fi]+(po+1)%gr[fi]];E=np.sort(np.stack([a,b],1),1);U,inv,cnt=np.unique(E,axis=0,return_inverse=True,return_counts=True);inv=np.asarray(inv).ravel();k=len(U)
    if cnt.max()>2:raise ValueError('Kante mit %d Feldern: %s'%(cnt.max(),U[cnt>2]))
    s=np.array([cnt[i]==1 or (x,y) in S for i,(x,y) in enumerate(U.tolist())],float)
    FM=csr_matrix((1/gr[fi],(fi,a)),shape=(m,n));Mi=csr_matrix((np.full(2*k,.5),(np.repeat(np.arange(k),2),U.ravel())),shape=(k,n));EF=csr_matrix((np.full(len(a),.5),(inv,fi)),shape=(k,m))@FM;D=diags(s);En=D@Mi+(identity(k)-D)@((Mi+EF)*.5)
    VE=csr_matrix((np.ones(2*k),(U.ravel(),np.repeat(np.arange(k),2))),shape=(n,k));VF=csr_matrix((np.ones(len(a)),(a,fi)),shape=(n,m));val=np.maximum(np.asarray(VE.sum(1)).ravel(),1);fz=np.maximum(np.asarray(VF.sum(1)).ravel(),1)
    glatt=diags(1/val)@(diags(1/fz)@VF@FM+2*diags(1/val)@VE@Mi)+diags((val-3)/val);ns=np.asarray(VE@s).ravel();kn=.5*identity(n)+.25*(VE@D@Mi);fe=(ns>2)|np.isin(np.arange(n),list(fest));k_=(ns==2)&~fe
    Vn=diags((~fe&~k_).astype(float))@glatt+diags(k_.astype(float))@kn+diags(fe.astype(float));A=_vst([Vn,FM,En]).tocsr();vor=st[fi]+(po-1)%gr[fi];Q=np.stack([a,n+m+inv,n+fi,n+m+inv[vor]],1);S2={}
    for i in np.flatnonzero(s):
        x,y=int(U[i,0]),int(U[i,1])
        if (x,y) in S:c=int(n+m+i);S2[(x,c)]=S2[(y,c)]=S[(x,y)]
    return A,Q,S2,fi,po
class Haut:
    """pts={name:(x,y,z)}; f('a b c d',mat) Vieleck; kante('a b c',r) Knick mit Rundung r; ecke('a',r) Randknick mit eigenem Radius; rund('a') Randpunkt ohne Knick, spitz('a') mit Knick.
    luft = halber Spalt, sym spiegelt an x=0, weg = Punkt im Inneren, glatt = wie stark Messfehler ausgebuegelt werden"""
    def __init__(s,pts,r=3.,sym=False,luft=0.,weg=(0,0,600),h=15.,eck=2.6,spar=2.1,lang=46.,glatt=.05,knick=36.):
        s.p={k:np.array(v,float) for k,v in pts.items()};s.F=[];s.r=r;s.sym=sym;s.luft=luft;s.weg=np.array(weg,float);s.h=h;s.eck=eck;s.spar=spar;s.lang=lang;s.glatt=glatt;s.knick=knick;s.K={};s.E={};s.R=set();s.S=set();s.G={}
    def f(s,namen,mat=None):s.F.append((namen.split(),mat));return s
    def kante(s,namen,r=None):
        n=namen.split()
        for a,b in zip(n[:-1],n[1:]):s.K[frozenset((a,b))]=s.r if r is None else r
        return s
    def ecke(s,namen,r):
        for a in namen.split():s.E[a]=r
        return s
    def rund(s,namen):s.R|=set(namen.split());return s
    def spitz(s,namen):s.S|=set(namen.split());return s
    def gewicht(s,namen,w):
        """w < 1: Punkt nur ungefaehr treffen (geschaetzte Stuetzpunkte)"""
        for a in namen.split():s.G[a]=w
        return s
    def netz(s,fein=1.,grob=1.):
        d=repr((sorted((k,v.tolist()) for k,v in s.p.items()),s.F,sorted((sorted(k),v) for k,v in s.K.items()),sorted(s.E.items()),sorted(s.R),sorted(s.S),sorted(s.G.items()),[float(x) for x in(s.r,s.luft,s.h,s.eck,s.spar,s.lang,s.glatt,s.knick,fein,grob)],s.sym,s.weg.tolist()));h=hashlib.md5((_QUELLE+d).encode()).hexdigest();f=f'{CACHE}/r125_hhaut_{h[:16]}.pkl'
        if os.path.exists(f):
            try:return pickle.load(open(f,'rb'))
            except Exception:pass
        r=s._netz(fein,grob);os.makedirs(CACHE,exist_ok=True);pickle.dump(r,open(f+f'.{os.getpid()}','wb'));os.replace(f+f'.{os.getpid()}',f);return r
    def _grob(s):
        nam=[n for n in s.p if any(n in q for q,_ in s.F)];ix={n:i for i,n in enumerate(nam)};C=np.array([s.p[n] for n in nam])
        for q,_ in s.F:
            for n in q:
                if n not in ix:raise KeyError(n)
        F=[[ix[q] for q in n] for n,_ in s.F];m=[a for _,a in s.F];w=np.array([s.G.get(n,1.) for n in nam]);sa=lambda X:{ix[a] for a in X if a in ix};R,Sp=sa(s.R),sa(s.S);E={ix[a]:r for a,r in s.E.items() if a in ix};K={}
        for k,r in s.K.items():a,b=sorted(ix[q] for q in k);K[(a,b)]=r
        if s.sym:
            n=len(C);mi=lambda i:i if abs(C[i,0])<1e-6 else n+i;F+=[[mi(i) for i in q[::-1]] for q in F];m+=m;K.update({tuple(sorted((mi(a),mi(b)))):v for (a,b),v in K.items()});R|={mi(i) for i in R};Sp|={mi(i) for i in Sp};E.update({mi(i):r for i,r in E.items()});C=np.concatenate([C,C*[-1,1,1]]);w=np.concatenate([w,w])
            be=np.unique(np.concatenate(F));z=np.full(len(C),-1);z[be]=np.arange(len(be));C=C[be];w=w[be];F=[[int(z[i]) for i in q] for q in F];g=lambda X:{int(z[i]) for i in X if z[i]>=0};R,Sp=g(R),g(Sp);E={int(z[i]):r for i,r in E.items() if z[i]>=0};K={(min(z[a],z[b]),max(z[a],z[b])):v for (a,b),v in K.items()};K={(int(a),int(b)):v for (a,b),v in K.items()}
        ek={}
        for k,q in enumerate(F):
            for i in range(len(q)):ek.setdefault(frozenset((q[i],q[(i+1)%len(q)])),[]).append((k,q[i]))
        for (a,b) in K:
            if frozenset((a,b)) not in ek:raise ValueError('Knick ohne Feldkante: %s %s'%(C[a],C[b]))
        dr=[-1]*len(F);nf=lambda q:sum(np.cross(C[q[i]]-C[q[0]],C[q[i+1]]-C[q[0]]) for i in range(1,len(q)-1))
        for st in range(len(F)):
            if dr[st]>=0:continue
            dr[st]=0;L_=[st];Zu=[st]
            while L_:
                a=L_.pop();q=F[a]
                for i in range(len(q)):
                    e=ek[frozenset((q[i],q[(i+1)%len(q)]))]
                    if len(e)>2:raise ValueError('Kante mit %d Feldern: %s %s'%(len(e),C[q[i]],C[q[(i+1)%len(q)]]))
                    if len(e)!=2:continue
                    (k0,s0),(k1,s1)=e;b=k1 if k0==a else k0
                    if dr[b]<0:dr[b]=dr[a]^(s0==s1);L_.append(b);Zu.append(b)
            if sum((-1 if dr[a] else 1)*nf(F[a])@(C[F[a]].mean(0)-s.weg) for a in Zu)<0:
                for a in Zu:dr[a]^=1
        F=[q[::-1] if d else q for q,d in zip(F,dr)]
        if s.luft:
            t_={}
            for q in F:
                n=len(q)
                for i in range(n):
                    a,b=q[i],q[(i+1)%n]
                    if len(ek[frozenset((a,b))])==1:c=C[q[i-1]] if n>2 else C[q[(i+2)%n]];d=C[q[(i+2)%n]];e=unit(C[b]-C[a]);u=(c+d)/2-C[a];u=unit(u-e*(u@e));t_.setdefault(a,[]).append(u);t_.setdefault(b,[]).append(u)
            C=C.copy()
            for a,l in t_.items():
                if len(l)==2:C[a]=C[a]+s.luft*(l[0]+l[1])/max(1+l[0]@l[1],.45)
        sk={e:v for e,v in K.items()};nb={}
        for e,l in ek.items():
            a,b=tuple(e)
            if len(l)==1 or (min(a,b),max(a,b)) in K:nb.setdefault(a,[]).append(b);nb.setdefault(b,[]).append(a)
        rand={i for e,l in ek.items() if len(l)==1 for i in e};fest={a for a,q in nb.items() if len(q)==2 and unit(C[a]-C[q[0]])@unit(C[q[1]]-C[a])<math.cos(rad(s.knick))};fest=(fest|Sp)-R
        return C,F,m,w,sk,fest,E,rand
    def flaeche(s,stufe=4):
        """-> Punkte, Gitter je Teilfeld (Teilfeld,2^stufe+1,2^stufe+1), Feldnummer je Teilfeld, Knicklinien [(Punkt,Punkt,r)], erste Teilung"""
        C,F,ms,w,K,fest,E,rand=s._grob();n=len(C);A,Q,S,fi,po=_teile(n,[np.array(q) for q in F],K,fest);n1=A.shape[0];M=A;Q1=Q;pa=np.arange(len(Q));uv=np.tile(np.array([[0,0],[1,0],[1,1],[0,1]],float),(len(Q),1,1));M2=None
        for l in range(stufe):
            A,Qn,S,f_,p_=_teile(M.shape[0],list(Q),S,fest);M=(A@M).tocsr();u0=uv[f_,p_];u1=uv[f_,(p_+1)%4];u3=uv[f_,(p_-1)%4];uv=np.stack([u0,(u0+u1)/2,uv[f_].mean(1),(u0+u3)/2],1);pa=pa[f_];Q=Qn
            if l==0:Q2,S2,M2=Q,dict(S),M
        G=M[:n].toarray();E_=np.concatenate([Q2[:,[i,(i+1)%4]] for i in range(4)]);U,cnt=np.unique(np.sort(E_,1),axis=0,return_counts=True);N2=M2.shape[0];sh=(cnt==1)|np.array([(a,b) in S2 for a,b in U.tolist()]);an=np.bincount(U[sh].ravel(),minlength=N2);r=[];c=[]
        for (a,b),h in zip(U.tolist(),sh):
            for i,j in((a,b),(b,a)):
                if an[i]==0 or(an[i]==2 and h and i not in fest):r.append(i);c.append(j)
        L=csr_matrix((np.ones(len(r)),(r,c)),shape=(N2,N2));g=np.asarray(L.sum(1)).ravel();L=diags(1/np.maximum(g,1))@L-diags((g>0)*1.);B=(L@M2).toarray()*s.glatt*4;X=np.linalg.lstsq(np.concatenate([G*w[:,None],B]),np.concatenate([C*w[:,None],np.zeros((N2,3))]),rcond=None)[0];s.fehler=np.linalg.norm(G@X-C,axis=1);V=M@X
        g=2**stufe;Gi=np.zeros((len(Q1),g+1,g+1),int);k=np.rint(uv*g).astype(int);Gi[np.repeat(pa,4),k[...,0].ravel(),k[...,1].ravel()]=Q.ravel();return V,Gi,fi,[(a,b,r_) for (a,b),r_ in S.items()],Q1,ms,fest,E,C
    def _netz(s,fein=1.,grob=1.,stufe=4):
        P0,Gi,fi,kl,Q1,ms,fest,Eck,C=s.flaeche(stufe);g=Gi.shape[1]-1;n1=Q1.max()+1;V=P0[:n1].copy();T=np.concatenate([Q1[:,[0,1,2]],Q1[:,[0,2,3]]]);m=len(Q1);I=np.r_[np.arange(m),np.arange(m)];U=np.concatenate([np.tile(np.array([[0,0],[1,0],[1,1]],float),(m,1,1)),np.tile(np.array([[0,0],[1,1],[0,1]],float),(m,1,1))])
        def ort(I,U):
            q=np.clip(U,0,1)*g;i=np.minimum(q.astype(int),g-1);t=q-i;a,b=i[:,0],i[:,1];u,v=t[:,:1],t[:,1:];p=lambda x,y:P0[Gi[I,x,y]];return p(a,b)*(1-u)*(1-v)+p(a+1,b)*u*(1-v)+p(a+1,b+1)*u*v+p(a,b+1)*(1-u)*v
        kp=[];kr=[]                                                                       # Knicklinien und Randecken dicht mit Punkten belegen
        for a,b,r in kl:
            le=np.linalg.norm(P0[b]-P0[a]);k=max(1,int(le/.8));kp.append(P0[a]+(P0[b]-P0[a])*np.linspace(0,1,k+1)[:,None]);kr.append(np.full(k+1,float(r)))
        for a in fest:kp.append(P0[a][None]);kr.append([max(Eck.get(a,s.eck)*.7,1.)])
        kp=np.concatenate(kp) if kp else np.zeros((0,3));kr=np.concatenate(kr) if len(kr) else np.zeros(0);KB=cKDTree(kp) if len(kp) else None
        for _ in range(60):
            E=np.sort(np.stack([T,np.roll(T,-1,1)],2).reshape(-1,2),1);Q,inv=np.unique(E,axis=0,return_inverse=True);inv=np.asarray(inv).reshape(-1,3);le=np.linalg.norm(V[Q[:,0]]-V[Q[:,1]],axis=1);le=le*(1+1e-7*np.arange(len(le))/len(le));lg=inv[np.arange(len(T)),le[inv].argmax(1)];gl=le[lg]
            if KB:d,k=KB.query(V[T].mean(1));R=kr[k];ziel=np.clip(np.maximum(1.6,1.3*R)*fein+np.maximum(d-1.4*R-gl*.25,0)*.8,1.6,s.h*grob)
            else:ziel=np.full(len(T),s.h*grob)
            L=np.zeros(len(Q),bool);L[lg[gl>ziel]]=True
            if not L.any():break
            while 1:
                w=L[inv].any(1)&~L[lg]
                if not w.any():break
                L[lg[w]]=True
            nr=np.full(len(Q),-1);nr[L]=len(V)+np.arange(L.sum());V=np.concatenate([V,np.zeros((L.sum(),3))]);m=nr[inv];z=(m>=0).sum(1);oT=[T[z==0]];oI=[I[z==0]];oU=[U[z==0]]
            for k in range(3):
                a,b,c=(T[:,(k+i)%3] for i in range(3));m0,m1,m2=(m[:,(k+i)%3] for i in range(3));ua,ub,uc=(U[:,(k+i)%3] for i in range(3));h0,h1,h2=(ua+ub)/2,(ub+uc)/2,(uc+ua)/2
                def leg(w,*tr):
                    for t in tr:oT.append(np.stack([q[0] for q in t],1)[w]);oU.append(np.stack([q[1] for q in t],1)[w]);oI.append(I[w])
                A_,B_,C_=(a,ua),(b,ub),(c,uc);X,Y,W=(m0,h0),(m1,h1),(m2,h2);leg((z==1)&(m0>=0),(A_,X,C_),(X,B_,C_));leg((z==2)&(m2<0),(X,B_,Y),(A_,X,Y),(A_,Y,C_))
                if k==0:leg(z==3,(A_,X,W),(X,B_,Y),(W,Y,C_),(X,Y,W))
            T=np.concatenate(oT);I=np.concatenate(oI);U=np.concatenate(oU);V[T.ravel()]=ort(np.repeat(I,3),U.reshape(-1,2))
        nV=len(V);Q=V[T];ab=[]
        for i in range(3):u=Q[:,(i+1)%3]-Q[:,i];v=Q[:,(i+2)%3]-Q[:,i];ab.append(np.clip(np.sum(u*v,1)/(np.linalg.norm(np.cross(u,v),axis=1)+1e-9),.03,8)/2)
        r_=np.concatenate([T[:,(i+1)%3] for i in range(3)]);c_=np.concatenate([T[:,(i+2)%3] for i in range(3)]);w=np.concatenate(ab);L=csr_matrix((np.r_[w,w],(np.r_[r_,c_],np.r_[c_,r_])),shape=(nV,nV));L=diags(np.asarray(L.sum(1)).ravel())-L
        ar=np.linalg.norm(np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]),axis=1)/6;M=np.bincount(T.ravel(),np.repeat(ar,3),nV)
        if KB:q,k=KB.query(V,k=min(12,len(kp)));q=q.reshape(nV,-1);k=k.reshape(nV,-1);g_=1/(q+.5)**3;sg=np.sum(g_*kr[k],1)/g_.sum(1);sg=np.where(q[:,0]>4*sg+8,np.minimum(sg,2.5),sg)
        else:sg=np.full(nV,1.5)
        E=_rand(T);sl=schleifen(E);rd=np.unique(E);X=V.copy()
        for l in sl:
            l=np.array(l);n=len(l);x=V[l];d=np.linalg.norm(np.roll(x,-1,0)-x,axis=1);w=1/np.maximum(d,.05);A=csr_matrix((np.r_[w,w],(np.r_[np.arange(n),(np.arange(n)+1)%n],np.r_[(np.arange(n)+1)%n,np.arange(n)])),shape=(n,n));A=diags(np.asarray(A.sum(1)).ravel())-A;m=(d+np.roll(d,1))/2;rb=np.full(n,float(s.eck))
            for a,r in Eck.items():
                q=np.linalg.norm(V[l]-C[a],axis=1)
                if q.min()<3.:rb=np.where(q<r*1.6,np.interp(q,[r*.7,r*1.6],[r,s.eck]),rb)
            lu=splu((identity(n)+diags(rb**2/4/m)@A).tocsc())
            for _ in range(2):x=lu.solve(x)
            X[l]=x
        frei=np.ones(nV,bool);frei[rd]=False;i=np.flatnonzero(frei)
        if len(i):
            A=(identity(nV)+diags(sg**2/4/np.maximum(M,1e-6))@L).tocsr();lu=splu(A[i][:,i].tocsc());B=A[i][:,rd];Y=X.copy()
            for _ in range(2):Y[i]=lu.solve(Y[i]-B@Y[rd])
            X=Y
        fe=fi[I];lb=np.array([hash(m) for m in ms])[fe]
        N=normalen(X,T)
        if len(i):lu=splu((identity(nV)+diags((.55*np.maximum(sg,2.))**2/2/np.maximum(M,1e-6))@L).tocsc());N=lu.solve(N);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12
        if s.spar:X,N,T,fe=sparen(X,N,T,fe,np.unique(lb,return_inverse=True)[1],.05*s.spar*max(1.,fein**.7),1.7*s.spar*max(1.,fein),s.lang*max(1.,grob));sl=schleifen(_rand(T))
        return X,N,T,fe,sl,ms
def sparen(V,N,T,I,lb,dmax=.05,wmax=1.7,kmax=46.,runden=90,idx=False):
    """Punkte weglassen, wo die Flaeche und ihre Normalen auch ohne sie stimmen (halbe Kanten einziehen: jeder verbleibende Punkt liegt genau, laengs der Kanten entstehen lange Dreiecke).
    dmax mm, wmax Grad je Punkt, kmax laengste Kante; Raender und Farbgrenzen bleiben Linien"""
    V=np.asarray(V);n=len(V);T=np.asarray(T).copy();I=np.asarray(I).copy();lb=np.asarray(lb).ravel().copy();acc=np.zeros(n);wm=rad(wmax)
    for _ in range(runden):
        E=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]);l3=np.tile(lb,3);Q,inv,cn=np.unique(np.sort(E,1),axis=0,return_inverse=True,return_counts=True);inv=np.asarray(inv).ravel();hi=np.full(len(Q),-1);lo=np.full(len(Q),1<<30);np.maximum.at(hi,inv,l3);np.minimum.at(lo,inv,l3);fk=(cn==1)|(hi!=lo)      # Rand oder Farbgrenze
        gr=np.bincount(Q[fk].ravel(),minlength=n);D=np.concatenate([Q,Q[:,::-1]]);df=np.tile(fk,2);dl=np.linalg.norm(V[D[:,0]]-V[D[:,1]],axis=1);ok=((gr[D[:,0]]==0)|((gr[D[:,0]]==2)&df));D=D[ok];df=df[ok]
        # gemeinsame Nachbarn zaehlen (Verbindungsbedingung)
        nb=csr_matrix((np.ones(2*len(Q)),(np.r_[Q[:,0],Q[:,1]],np.r_[Q[:,1],Q[:,0]])),shape=(n,n));sh=np.asarray(nb[D[:,0]].multiply(nb[D[:,1]]).sum(1)).ravel();rd=np.zeros(len(Q),bool);rd[cn==1]=True;key=lambda a:np.minimum(a[:,0],a[:,1])*n+np.maximum(a[:,0],a[:,1]);kq=key(Q);ks=np.argsort(kq);isr=rd[ks[np.searchsorted(kq[ks],key(D))]];g=sh==np.where(isr,1,2);D=D[g];df=df[g]
        if not len(D):break
        # Zeilen: Dreiecke an v ohne u
        ti=np.repeat(np.arange(len(T)),3);tv=T.ravel();o=np.argsort(tv,kind='stable');ti=ti[o];st=np.searchsorted(tv[o],np.arange(n+1));k=st[D[:,0]+1]-st[D[:,0]];e=np.repeat(np.arange(len(D)),k);j=np.arange(len(e))-np.repeat(np.cumsum(k)-k,k)+np.repeat(st[D[:,0]],k);t=ti[j];w=~(T[t]==D[e,1:2]).any(1);e=e[w];t=t[w]
        A=T[t];alt=A.copy();A=np.where(A==D[e,0:1],D[e,1:2],A);P=V[A];a,b,c=P[:,0],P[:,1],P[:,2];g=np.cross(b-a,c-a);ar=np.linalg.norm(g,axis=1);g=g/(ar[:,None]+1e-12);L=np.maximum(np.maximum(np.linalg.norm(b-a,axis=1),np.linalg.norm(c-b,axis=1)),np.linalg.norm(a-c,axis=1))
        O=V[alt];go=np.cross(O[:,1]-O[:,0],O[:,2]-O[:,0]);go/=np.linalg.norm(go,axis=1,keepdims=True)+1e-12;Lo=np.maximum(np.maximum(np.linalg.norm(O[:,1]-O[:,0],axis=1),np.linalg.norm(O[:,2]-O[:,1],axis=1)),np.linalg.norm(O[:,0]-O[:,2],axis=1))
        bad=(np.sum(g*go,1)<.80)|(np.einsum('ij,ikj->ik',g,N[A]).min(1)<.35)|(ar/(L*L+1e-9)<.018)|((L>kmax)&(L>Lo));sch=np.zeros(len(D),bool);np.logical_or.at(sch,e,bad)
        v=V[D[e,0]];q=v-a;u1=b-a;u2=c-a;d11=np.sum(u1*u1,1);d12=np.sum(u1*u2,1);d22=np.sum(u2*u2,1);x1=np.sum(q*u1,1);x2=np.sum(q*u2,1);de=d11*d22-d12*d12+1e-9;s_=(d22*x1-d12*x2)/de;r_=(d11*x2-d12*x1)/de;B=np.clip(np.stack([1-s_-r_,s_,r_],1),0,1);B/=B.sum(1,keepdims=True);F=np.einsum('ij,ijk->ik',B,P);ab=np.linalg.norm(F-v,axis=1)
        o=np.lexsort((ab,e));e1,er=np.unique(e[o],return_index=True);o=o[er];ds=np.full(len(D),9e9);ds[e1]=ab[o];M=np.einsum('ij,ijk->ik',B[o],N[A[o]]);M/=np.linalg.norm(M,axis=1,keepdims=True)+1e-12;wi=np.full(len(D),9.);wi[e1]=np.arccos(np.clip(np.sum(M*N[D[e1,0]],1),-1,1))
        fq=Q[fk];n1=np.full(n,-1);n2=n1.copy();fa=np.r_[fq[:,0],fq[:,1]];fb=np.r_[fq[:,1],fq[:,0]];n1[fa]=fb;n2[fa[::-1]]=fb[::-1]
        if df.any():
            v0=D[df,0];u=D[df,1];x=np.where(n1[v0]==u,n2[v0],n1[v0]);a,b,q=V[u],V[x],V[v0];h=np.clip(np.sum((q-a)*(b-a),1)/(np.sum((b-a)**2,1)+1e-9),0,1);ds[df]=np.maximum(ds[df],np.linalg.norm(a+(b-a)*h[:,None]-q,axis=1)*1.4)
        ko=np.maximum(ds/dmax,wi/wm)+acc[D[:,0]];ko[sch]=9e9;w=ko<1
        if not w.any():break
        D=D[w];ko=ko[w];dl=np.linalg.norm(V[D[:,0]]-V[D[:,1]],axis=1);o=np.lexsort((dl,ko,D[:,0]));D=D[o];ko=ko[o];_e,er=np.unique(D[:,0],return_index=True);D=D[er];ko=ko[er]
        pr=np.full(n,np.inf);pr[D[:,0]]=ko+np.random.default_rng(3+_).random(len(D))*.35;m=pr.copy()                       # nur Punkte ziehen, die im Umkreis von zwei Ringen die billigsten sind
        for __ in range(2):z=m.copy();np.minimum.at(z,Q[:,0],m[Q[:,1]]);np.minimum.at(z,Q[:,1],m[Q[:,0]]);m=z
        w=pr[D[:,0]]<=m[D[:,0]];D=D[w];ko=ko[w];mp=np.arange(n);mp[D[:,0]]=D[:,1];ka=np.zeros(n);ka[D[:,0]]=ko;Z=ka.copy();np.maximum.at(Z,Q[:,0],ka[Q[:,1]]);np.maximum.at(Z,Q[:,1],ka[Q[:,0]]);acc=np.maximum(acc,Z)
        T=mp[T];g=(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,2]!=T[:,0]);T=T[g];I=I[g];lb=lb[g]
    be=np.unique(T);z=np.full(n,-1);z[be]=np.arange(len(be));return (V[be],N[be],z[T],I) if not idx else (be,z[T])
def duenn(V,T,N=None,dmax=.05,wmax=1.7,kmax=46.):
    """sparen() fuer ein freies Netz -> V,T,N"""
    N=normalen(V,T) if N is None else N;V,N,T,_=sparen(V,N,T,np.zeros(len(T),int),np.zeros(len(T),int),dmax,wmax,kmax);return V,T,N
def normalen(V,T):
    Q=V[T];f=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);f/=np.linalg.norm(f,axis=1,keepdims=True)+1e-12;N=np.zeros_like(V)
    for i in range(3):
        u=Q[:,(i+1)%3]-Q[:,i];v=Q[:,(i+2)%3]-Q[:,i];w=np.arccos(np.clip(np.sum(u*v,1)/(np.linalg.norm(u,axis=1)*np.linalg.norm(v,axis=1)+1e-12),-1,1));np.add.at(N,T[:,i],f*w[:,None])
    return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-12)
def streif(R,M_=None):
    """geschlossener Streifen aus Punktreihen, optional mit Normalen"""
    a,n=len(R),len(R[0]);I,J=np.meshgrid(np.arange(a-1),np.arange(n),indexing='ij');I=I.ravel();J=J.ravel();K=(J+1)%n;q=np.stack([I*n+J,I*n+K,(I+1)*n+K,(I+1)*n+J],1);T=np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]]);V=np.concatenate(R)
    return Geo(V,T,None,None if M_ is None else np.concatenate(M_)[T])
def schale(k,mat='lack',innen='plastik',t=2.4,rand=1.1,umbug=5.,uv2=None,inn=True,rmat=None,b=None,grob=1.,fein=1.):
    """Haut -> P: Aussenhaut je Werkstoff, gerundeter Rand mit Umbug nach innen, Innenhaut. Umlaufsinn der Felder: gegen den Uhrzeigersinn von aussen gesehen"""
    if mat in('plastik','gummi','kasten') and not getattr(k,'matt',0):k.spar*=2.;k.matt=1                       # matte Flaechen spiegeln nicht: doppelt so grob
    V,N,T,I,sl,ms=k.netz(fein,grob);d=dict(uv2=uv2) if uv2 else b;p=P();lab=np.array([m or mat for m in ms],dtype=object)[I];ti=t+(.09*k.innf if getattr(k,'innf',0) else 0)     # grobe Innenhaut liegt etwas tiefer, damit sie nie durchsticht
    for m in sorted(set(lab)):w=lab==m;p.add(Geo(V,T[w],None,N[T[w]]),m,d if m==mat else None)
    for l in sl:
        l=np.array(l);x=V[l];n=N[l];q=np.roll(x,-1,0)-np.roll(x,1,0);q/=np.linalg.norm(q,axis=1,keepdims=True)+1e-12;a=np.cross(q,n);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-12;c=np.sin(np.pi/4)
        R=[x,x+a*rand*c-n*rand*(1-c),x+a*rand-n*rand,x+a*rand-n*max(umbug,ti+.5)];M_=[n,(n+a)/np.linalg.norm(n+a,axis=1,keepdims=True),a,a]
        if getattr(k,'matt',0):R=[x,x+a*rand-n*rand*.9,x+a*rand-n*max(umbug,ti+.5)];M_=[n,a,a]                                  # matte Teile: Rand mit einer Stufe weniger
        g=streif([r for r in R[::-1]],M_[::-1]);p.add(g,rmat or mat,d if (rmat or mat)==mat else None)
        if inn:p.add(streif([x-n*ti,x+a*rand-n*max(umbug,ti+.5)]),innen)
    if inn:
        sp=k.spar;k.spar=getattr(k,"innf",0) or sp*2.2;W,Ni,Ti,*_=k.netz(2.6*fein,1.5*grob);k.spar=sp;                              # innen darf es grob sein
        p.add(Geo(W-(k.einrichtung(W,Ni) if hasattr(k,'einrichtung') else Ni)*ti,Ti[:,::-1]),innen)                      # einrichtung(Punkte,Normalen): eigene Versatzrichtung (Teile mit engen Mulden)
    return p
def zellen(fl,xs,ys):
    """Flaeche (shapely) auf Rasterlinien schneiden -> Dreiecke in 2D"""
    from shapely.geometry import box
    G=[]
    for i in range(len(xs)-1):
        st=fl.intersection(box(xs[i],ys[0]-1,xs[i+1],ys[-1]+1))
        for j in range(len(ys)-1):
            c=st.intersection(box(xs[i],ys[j],xs[i+1],ys[j+1]))
            for q in getattr(c,'geoms',[c]):
                if q.geom_type=='Polygon' and q.area>.004:G.append(cap(ccw(V3(q.exterior.coords)[:-1]),0.,True,[ccw(V3(h.coords)[:-1])[::-1] for h in q.interiors]))
    return clean(join(G),1e-3)
