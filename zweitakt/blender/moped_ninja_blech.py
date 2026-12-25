#!/usr/bin/env python3
"""Ninja 125: Werkzeug fuer gekantete Verkleidungsteile ("Pressteile"). Ein Teil besteht aus ebenen Feldern zwischen gemessenen Punkten; die Kanten dazwischen
werden mit festem Radius ausgerundet (Waermeleitung auf dem Netz: ebene Felder bleiben exakt eben, nur die Kante wird rund -> keine Beulen in der Spiegelung).
Dazu gerundeter Rand mit Umbug und Innenhaut. Nur von moped_ninja_kleid benutzt. Masse mm."""
import hashlib,pickle
from moped_lib import *
from moped_lib import CACHE
from scipy.sparse import csr_matrix,diags,identity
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
def _strecke(p,A,B):
    """kleinster Abstand der Punkte p zu den Strecken A-B, dazu Nummer"""
    d=np.full(len(p),1e9);k=np.zeros(len(p),int)
    for i,(a,b) in enumerate(zip(A,B)):
        u=b-a;t=np.clip((p-a)@u/max(u@u,1e-9),0,1);q=np.linalg.norm(p-a-t[:,None]*u,axis=1);m=q<d;d[m]=q[m];k[m]=i
    return d,k
class Falz:
    """pts = {name:(x,y,z)}; f('a b c d',mat) = Feld (3 Ecken eben, 4 Ecken windschief glatt, mehr: Faecher von der ersten Ecke).
    r = Kantenrundung, weich = Anteil der breiten Schulter (0..1), breit = deren Breite, sym spiegelt an x=0. kante('a b c',r) andere Rundung je Kantenzug"""
    def __init__(s,pts,r=4.,weich=.25,breit=22.,sym=False,h=26.,rund=3.,luft=0.,weg=(0,0,600),spar=2.1,lang=46.):s.luft=luft;s.spar=spar;s.lang=lang;s.weg=np.array(weg,float);s.p={k:np.array(v,float) for k,v in pts.items()};s.F=[];s.r=r;s.weich=weich;s.breit=breit;s.sym=sym;s.h=h;s.rund=rund;s.K={};s.fest=set();s.E={}
    def f(s,namen,mat=None):
        n=namen.split()
        if len(n)<=4:s.F.append((n,mat))
        else:s.F+=[([n[0],n[i],n[i+1]],mat) for i in range(1,len(n)-1)]
        return s
    def kante(s,namen,r):
        n=namen.split()
        for a,b in zip(n[:-1],n[1:]):s.K[frozenset((a,b))]=r
        return s
    def spitz(s,namen):s.fest|=set(namen.split());return s
    def ecke(s,namen,r):
        """Randknick mit eigenem grossen Radius (Rand laeuft dort als weicher Bogen)"""
        for a in namen.split():s.E[a]=r
        return s
    def netz(s,fein=1.,grob=1.):
        """gerechnete Netze zwischenspeichern: Schluessel = dieses Modul + alle Vorgaben"""
        d=repr((sorted((k,v.tolist()) for k,v in s.p.items()),s.F,sorted((sorted(k),v) for k,v in s.K.items()),sorted(s.E.items()),sorted(s.fest),[float(x) for x in(s.r,s.weich,s.breit,s.h,s.rund,s.luft,s.spar,s.lang,fein,grob)],s.sym,s.weg.tolist()));h=hashlib.md5((_QUELLE+d).encode()).hexdigest();f=f'{CACHE}/ninja_netz_{h[:16]}.pkl'
        if os.path.exists(f):
            try:return pickle.load(open(f,'rb'))
            except Exception:pass
        r=s._netz(fein,grob);os.makedirs(CACHE,exist_ok=True);pickle.dump(r,open(f+f'.{os.getpid()}','wb'));os.replace(f+f'.{os.getpid()}',f);return r
    def _netz(s,fein=1.,grob=1.):
        """-> V,N,T,Feldnummer je Dreieck,Rand-Schleifen"""
        nam=list(s.p);ix={n:i for i,n in enumerate(nam)};C=np.array([s.p[n] for n in nam]);F=[([ix[q] for q in n],m) for n,m in s.F];K={tuple(sorted(ix[q] for q in k)):v for k,v in s.K.items()};fest={ix[q] for q in s.fest};ek_={ix[q]:v for q,v in s.E.items()}
        if s.sym:
            n=len(C);mi=lambda i:i if abs(C[i,0])<1e-6 else n+i;F+=[([mi(i) for i in q[::-1]],m) for q,m in F];K.update({tuple(sorted((mi(a),mi(b)))):v for (a,b),v in K.items()});fest|={mi(i) for i in fest};C=np.concatenate([C,C*[-1,1,1]])
        # Umlaufsinn angleichen: Nachbarfelder laufen die gemeinsame Kante gegenlaeufig ab; das ganze Teil zeigt vom Punkt weg nach aussen
        ek={}
        for k,(q,_) in enumerate(F):
            for i in range(len(q)):ek.setdefault(frozenset((q[i],q[(i+1)%len(q)])),[]).append((k,q[i]))
        dr=[-1]*len(F)
        for st in range(len(F)):
            if dr[st]>=0:continue
            dr[st]=0;L_=[st];Zu=[st]
            while L_:
                a=L_.pop();q=F[a][0]
                for i in range(len(q)):
                    e=ek[frozenset((q[i],q[(i+1)%len(q)]))]
                    if len(e)!=2:continue
                    (k0,s0),(k1,s1)=e;b=k1 if k0==a else k0
                    if dr[b]<0:dr[b]=dr[a]^(s0==s1);L_.append(b);Zu.append(b)
            su=0
            for a in Zu:q=F[a][0];x=C[q];su+=(-1 if dr[a] else 1)*(np.cross(x[1]-x[0],x[2]-x[0])+(np.cross(x[2]-x[0],x[3]-x[0]) if len(q)==4 else 0))@(x.mean(0)-s.weg)
            if su<0:
                for a in Zu:dr[a]^=1
        F=[(q[::-1] if d else q,m) for (q,m),d in zip(F,dr)]
        if s.luft:                                                                       # Rand um das halbe Spaltmass zuruecknehmen
            t_={}
            for k,(q,_) in enumerate(F):
                n=len(q);fn=unit(np.cross(C[q[1]]-C[q[0]],C[q[2]]-C[q[0]])+(np.cross(C[q[2]]-C[q[0]],C[q[3]]-C[q[0]]) if n==4 else 0))
                for i in range(n):
                    a,b=q[i],q[(i+1)%n]
                    if len(ek[frozenset((a,b))])==1:e=unit(C[b]-C[a]);t_.setdefault(a,[]).append(unit(np.cross(fn,e)));t_.setdefault(b,[]).append(unit(np.cross(fn,e)))
            C=C.copy()
            for a,l in t_.items():
                if len(l)==2:C[a]=C[a]+s.luft*(l[0]+l[1])/max(1+l[0]@l[1],.45)
        # grobe Dreiecke mit Feldkoordinaten
        T=[];I=[];U=[]
        for k,(q,_) in enumerate(F):
            if len(q)==3:T.append(q);I.append(k);U.append([[0,0],[1,0],[0,1]])
            else:T+=[[q[0],q[1],q[2]],[q[0],q[2],q[3]]];I+=[k,k];U+=[[[0,0],[1,0],[1,1]],[[0,0],[1,1],[0,1]]]
        T=np.array(T);I=np.array(I);U=np.array(U,float);Ec=np.array([q if len(q)==4 else q+[q[0]] for q,_ in F]);vier=np.array([len(q)==4 for q,_ in F])
        def ort(I,U):
            a,b,c,d=(C[Ec[I,i]] for i in range(4));u,v=U[...,0:1],U[...,1:2];return np.where(vier[I][:,None],a*(1-u)*(1-v)+b*u*(1-v)+c*u*v+d*(1-u)*v,a+(b-a)*u+(c-a)*v)
        # Kanten: Knickwinkel zwischen Feldern (Normalen an der Kantenmitte)
        ks={}
        for k,(q,_) in enumerate(F):
            m=len(q)
            for i in range(m):ks.setdefault(tuple(sorted((q[i],q[(i+1)%m]))),[]).append(np.cross(C[q[(i+1)%m]]-C[q[i]],C[q[(i+2)%m]]-C[q[i]])+(np.cross(C[q[i]]-C[q[i-1]],C[q[(i+1)%m]]-C[q[i-1]]) if m==4 else 0))
        kA=[];kB=[];kr=[]
        for (a,b),n in ks.items():
            if len(n)>2:raise ValueError('Kante mit %d Feldern: %s %s'%(len(n),C[a],C[b]))
            if len(n)==2 and unit(n[0])@unit(n[1])<(.99995 if (a,b) in K else .9965):kA.append(C[a]);kB.append(C[b]);kr.append(K.get((a,b),s.r))
        rz=[]                                                                           # Randknicke als Punktkanten
        rb=[k for k,n in ks.items() if len(n)==1];nb={}
        for a,b in rb:nb.setdefault(a,[]).append(b);nb.setdefault(b,[]).append(a)
        for a,q in nb.items():
            if len(q)==2 and unit(C[a]-C[q[0]])@unit(C[q[1]]-C[a])<.985:kA.append(C[a]);kB.append(C[a]);kr.append(ek_.get(a%len(nam),s.rund));rz.append(a)
        kA=np.array(kA).reshape(-1,3);kB=np.array(kB).reshape(-1,3);kr=np.array(kr,float);V=C[:len(C)].copy();n0=len(C)
        # Teilen: ein Dreieck, das zu gross ist, halbiert seine laengste Kante; Nachbarn ziehen mit ihrer laengsten nach (gute Winkel)
        for _ in range(60):
            E=np.sort(np.stack([T,np.roll(T,-1,1)],2).reshape(-1,2),1);Q,inv=np.unique(E,axis=0,return_inverse=True);inv=np.asarray(inv).reshape(-1,3);le=np.linalg.norm(V[Q[:,0]]-V[Q[:,1]],axis=1);le=le*(1+1e-7*np.arange(len(le))/len(le))
            lg=inv[np.arange(len(T)),le[inv].argmax(1)];g=le[lg]
            if len(kA):d,k=_strecke(V[T].mean(1),kA,kB);R=kr[k];ziel=np.clip(np.maximum(1.8,1.45*R)*fein+np.maximum(d-1.5*R-g*.25,0)*.9,1.8,s.h*grob)
            else:ziel=np.full(len(T),s.h*grob)
            L=np.zeros(len(Q),bool);L[lg[g>ziel]]=True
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
            T=np.concatenate(oT);I=np.concatenate(oI);U=np.concatenate(oU);P_=ort(np.repeat(I,3),U.reshape(-1,2));V[T.ravel()]=P_;V[:n0]=C
        be=np.unique(T);z=np.full(len(V),-1);z[be]=np.arange(len(be));V=V[be];T=z[T];fest={int(z[i]) for i in fest if z[i]>=0}
        # Rundung: Waermeleitung mit ortsabhaengiger Breite; Rand laeuft fuer sich
        nV=len(V);Q=V[T];ab=[]
        for i in range(3):u=Q[:,(i+1)%3]-Q[:,i];v=Q[:,(i+2)%3]-Q[:,i];ab.append(np.clip(np.sum(u*v,1)/(np.linalg.norm(np.cross(u,v),axis=1)+1e-9),.03,8)/2)
        r_=np.concatenate([T[:,(i+1)%3] for i in range(3)]);c_=np.concatenate([T[:,(i+2)%3] for i in range(3)]);w=np.concatenate(ab);L=csr_matrix((np.r_[w,w],(np.r_[r_,c_],np.r_[c_,r_])),shape=(nV,nV));L=diags(np.asarray(L.sum(1)).ravel())-L
        ar=np.linalg.norm(np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]),axis=1)/6;M=np.bincount(T.ravel(),np.repeat(ar,3),nV)
        if len(kA):
            W=np.zeros(nV);S_=np.zeros(nV)
            for a,b,r in zip(kA,kB,kr):q=_strecke(V,a[None],b[None])[0];g=1/(q+.5)**3/max(r,.5);W+=g;S_+=g*r
            sg=S_/W
        else:sg=np.full(nV,s.r)
        E=_rand(T);sl=schleifen(E);rd=np.unique(E);X=V.copy()
        for l in sl:
            l=np.array(l);n=len(l);x=V[l];d=np.linalg.norm(np.roll(x,-1,0)-x,axis=1);w=1/np.maximum(d,.05);A=csr_matrix((np.r_[w,w],(np.r_[np.arange(n),(np.arange(n)+1)%n],np.r_[(np.arange(n)+1)%n,np.arange(n)])),shape=(n,n));A=diags(np.asarray(A.sum(1)).ravel())-A;m=(d+np.roll(d,1))/2
            rb_=np.full(n,float(s.rund))
            for a,r in ek_.items():
                for a_ in((a,len(nam)+a) if s.sym else (a,)):
                    if np.linalg.norm(V[l]-C[a_],axis=1).min()<1e-6:rb_=np.maximum(rb_,np.clip(np.interp(np.linalg.norm(V[l]-C[a_],axis=1),[r*.6,r*1.5],[r,s.rund]),s.rund,None))
            lam=np.minimum(np.maximum(sg[l],np.where(rb_>s.rund,rb_,0)),rb_)**2/4;lam[[i for i,q in enumerate(l) if int(q) in fest]]=0;lu=splu((identity(n)+diags(lam/m)@A).tocsc())
            for _ in range(2):x=lu.solve(x)
            X[l]=x
        frei=np.ones(nV,bool);frei[rd]=False;i=np.flatnonzero(frei)
        def fluss(sig):
            A=(identity(nV)+diags(sig**2/4/np.maximum(M,1e-6))@L).tocsr();lu=splu(A[i][:,i].tocsc());B=A[i][:,rd];Y=X.copy()
            for _ in range(2):Y[i]=lu.solve(Y[i]-B@Y[rd])
            return Y
        if len(i):
            Y=fluss(sg)
            if s.weich:Z=fluss(np.full(nV,s.breit)+0*sg);Y[i]=Y[i]*(1-s.weich)+Z[i]*s.weich
            X=Y
        lb=np.array([hash(m) for _,m in F])[I]                                           # Farbgrenze (Streifen) als glatte Linie nachziehen
        if len(set(lb.tolist()))>1:
            e=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]);q,inv=np.unique(np.sort(e,1),axis=0,return_inverse=True);inv=np.asarray(inv).ravel();l3=np.tile(lb,3);hi=np.full(len(q),-2**63,np.int64);lo=np.full(len(q),2**63-1,np.int64);np.maximum.at(hi,inv,l3);np.minimum.at(lo,inv,l3)
            g=q[hi!=lo];gr=np.bincount(g.ravel(),minlength=nV);be=np.flatnonzero(gr);z=np.full(nV,-1);z[be]=np.arange(len(be));n=len(be);d=np.linalg.norm(X[g[:,0]]-X[g[:,1]],axis=1);w=1/np.maximum(d,.3);a,b=z[g[:,0]],z[g[:,1]]
            A=csr_matrix((np.r_[w,w],(np.r_[a,b],np.r_[b,a])),shape=(n,n));A=diags(np.asarray(A.sum(1)).ravel())-A;m=np.bincount(np.r_[a,b],np.r_[d,d],n)/2;lam=np.where((gr[be]==2)&frei[be],30.,0.);lu=splu((identity(n)+diags(lam/m)@A).tocsc());x=X[be]
            for _ in range(2):x=lu.solve(x)
            X=X.copy();X[be]=x
        N=normalen(X,T)
        if len(i):                                                                       # Normalen leicht beruhigen (unregelmaessiges Netz)
            lu=splu((identity(nV)+diags((.55*sg)**2/2/np.maximum(M,1e-6))@L).tocsc());N=lu.solve(N);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12
        if s.spar:
            X,N,T,I=sparen(X,N,T,I,np.unique(lb,return_inverse=True)[1],.05*s.spar*max(1.,fein**.7),1.7*s.spar*max(1.,fein),s.lang*max(1.,grob));sl=schleifen(_rand(T))
        return X,N,T,I,sl,[m for _,m in F]
def sparen(V,N,T,I,lb,dmax=.05,wmax=1.7,kmax=46.,runden=90):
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
    be=np.unique(T);z=np.full(n,-1);z[be]=np.arange(len(be));return V[be],N[be],z[T],I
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
    """Falz -> P: Aussenhaut je Werkstoff, gerundeter Rand mit Umbug nach innen, Innenhaut. Umlaufsinn der Felder: gegen den Uhrzeigersinn von aussen gesehen"""
    if mat in('plastik','gummi','kasten') and not getattr(k,'matt',0):k.spar*=2.;k.matt=1                       # matte Flaechen spiegeln nicht: doppelt so grob
    V,N,T,I,sl,ms=k.netz(fein,grob);d=dict(uv2=uv2) if uv2 else b;p=P();lab=np.array([m or mat for m in ms],dtype=object)[I]
    for m in sorted(set(lab)):w=lab==m;p.add(Geo(V,T[w],None,N[T[w]]),m,d if m==mat else None)
    for l in sl:
        l=np.array(l);x=V[l];n=N[l];q=np.roll(x,-1,0)-np.roll(x,1,0);q/=np.linalg.norm(q,axis=1,keepdims=True)+1e-12;a=np.cross(q,n);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-12;c=np.sin(np.pi/4)
        R=[x,x+a*rand*c-n*rand*(1-c),x+a*rand-n*rand,x+a*rand-n*umbug];M_=[n,(n+a)/np.linalg.norm(n+a,axis=1,keepdims=True),a,a];g=streif([r for r in R[::-1]],M_[::-1]);p.add(g,rmat or mat,d if (rmat or mat)==mat else None)
        if inn:p.add(streif([x-a*(t-rand)*0-n*t,x-a*(t-rand)-n*umbug,x+a*rand-n*umbug]),innen)
    if inn:
        sp=k.spar;k.spar=getattr(k,"innf",0) or sp*2.2;W,Ni,Ti,*_=k.netz(2.6*fein,1.5*grob);k.spar=sp;                              # innen darf es grob sein
        p.add(Geo(W-Ni*t,Ti[:,::-1]),innen)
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
