"""Altstadt-Baukasten: Fassaden mit echten Fensteroeffnungen, Fensterarten, Eckquader, Daecher, First, Rinnen."""
from wz_teile import *
SAND=srgb('#a86d5c');SAND_H=srgb('#c29a86');WEISS=srgb('#efece4');DZ=srgb('#8f4a35');EI=srgb('#25272a')
def ring(f):
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];a,e=u-w/2,u+w/2;t=f.get('form','r')
    if t=='r':return [(a,z),(e,z),(e,z+h),(a,z+h)]
    if t=='b':k=z+h-w/2;return [(a,z),(e,z)]+[(u+w/2*math.cos(q),k+w/2*math.sin(q)) for q in np.linspace(0,math.pi,13)]
    if t=='k':                                                       # Korbbogen
        s=f.get('st',.22)*w;k=z+h-s;return [(a,z),(e,z)]+[(u+w/2*math.cos(q),k+s*math.sin(q)) for q in np.linspace(0,math.pi,11)]
    if t=='s':                                                       # Spitzbogen
        H=w*.87;k=z+h-H;l=[(a+w*math.cos(q),k+w*math.sin(q)) for q in np.linspace(0,math.pi/3,8)];return [(a,z),(e,z)]+l+[(2*u-x,y) for x,y in l[::-1][1:]]
def off(R_,d):
    q=Polygon(R_).buffer(d,join_style=2,mitre_limit=3);return np.array(q.exterior.coords)[:-1]
def rahmen(b,R_,br,y,t,mat,c,unten=True,innen=0.):
    """Gewaende: Band der Breite br um die Oeffnung"""
    P=Polygon(off(R_,br)).difference(Polygon(off(R_,-innen) if innen else R_))
    if not unten:z=min(p[1] for p in R_);P=P.difference(sbox(-1e3,-1e3,1e3,z))
    with b.at(T(0,y,0)):b.platte(P,t,mat,c,rueck=False)
def scheibe(b,R_,y,r,mat='fenster'):
    A=np.array(R_);u0,z0=A.min(0);u1,z1=A.max(0);w,h=max(u1-u0,.05),max(z1-z0,.05)
    if mat=='fenster':b.poly([(p[0],y,p[1]) for p in R_],'fenster',(r.random(),min(w/4,1),min(h/4,1)),uv=[(p[0]-u0,p[1]-z0) for p in R_])
    else:k=.7+.6*r.random();b.poly([(p[0],y,p[1]) for p in R_],mat,(k,k,k))
def barock(b,f,r,t,c=WEISS,cs=SAND,nz=4,band=.15,licht_=True):
    """Weisses Sprossenfenster, zwei Fluegel, Sandsteingewaende mit Bank"""
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];R_=ring(f);kf=f.get('kf',.62)
    if band:rahmen(b,R_,band,-.035,.09,'sandstein',cs);b.box(u-w/2-band-.05,u+w/2+band+.05,-.11,.05,z-band-.02,z-.03,'sandstein',cs,bev=.012)
    y=t-.05;rahmen(b,off(R_,-.055),.06,y-.03,.08,'lack',c)
    b.box(u-.045,u+.045,y-.035,y+.03,z,z+h,'lack',c,ohne='Y');q=z+h*kf
    if h>1.5:b.box(u-w/2+.02,u+w/2-.02,y-.038,y+.03,q-.04,q+.04,'lack',c,ohne='Y')
    scheibe(b,R_,y+.02,r)
    with b.at(None,'nah'):
        for s in(-1,1):
            a,e=(u-w/2+.055,u-.045) if s<0 else (u+.045,u+w/2-.055);b.box((a+e)/2-.011,(a+e)/2+.011,y-.012,y+.02,z+.05,z+h-.05,'lack',c,ohne='YzZ')
            for zz in np.linspace(z,z+h,nz+1)[1:-1]:
                if h>1.5 and abs(zz-q)<.12:continue
                b.box(a,e,y-.011,y+.02,zz-.011,zz+.011,'lack',c,ohne='YxX')
def gotik(b,f,r,t,cs=SAND,n=2,band=.16):
    """Rechteckfenster mit Steinpfosten und Bleiglas"""
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];R_=ring(f);rahmen(b,R_,band,-.03,.10,'sandstein',cs);y=t*.62
    b.box(u-w/2-band-.03,u+w/2+band+.03,-.09,.04,z-band-.03,z-.03,'sandstein',cs,bev=.015)
    for i in range(1,n):x=u-w/2+w*i/n;b.box(x-.06,x+.06,.03,y+.04,z,z+h,'sandstein',cs,bev=.02)
    rahmen(b,off(R_,-.05),.055,y-.02,.06,'sandstein',cs);scheibe(b,R_,y+.02,r,'bleiglas')
    for i in range(n):
        a,e=u-w/2+w*i/n+.06,u-w/2+w*(i+1)/n-.06
        for zz in np.linspace(z,z+h,4)[1:-1]:b.box(a,e,y-.005,y+.02,zz-.01,zz+.01,'lack_matt',EI,ohne='YxX')
def laden(b,f,r,t,n='laden_streifen'):
    """Geschlossener, gestreifter Klappladen mit Baendern"""
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];R_=ring(f);rahmen(b,R_,.11,-.02,.06,'putz_alt',srgb('#d9cba8'));b.box(u-w/2+.01,u+w/2-.01,.01,.05,z+.01,z+h-.01,'lack_matt',srgb('#55524a'),bev=.008);tafel(b,n,u-w/2+.02,u+w/2-.02,z+.02,z+h-.02,.006,sp=r.random()<.0)
    for zz in(z+h*.2,z+h*.8):b.box(u-w/2+.02,u+w/2-.10,-.004,.01,zz-.025,zz+.025,'lack_matt',EI,bev=.004)
def tuer(b,f,r,t,c=srgb('#4a2f1c'),bretter=6,cs=SAND,band=.24,mat='holz_alt'):
    """Zweifluegelige Holztuer mit Beschlaegen"""
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];R_=ring(f)
    if band:rahmen(b,R_,band,-.05,.13,'sandstein',cs,False)
    P=Polygon(R_);y=t-.06;n=bretter
    for i in range(n):
        a,e=u-w/2+w*i/n,u-w/2+w*(i+1)/n;q=P.intersection(sbox(a+.004,z,e-.004,z+h));k=r.uniform(.8,1.15)
        for g_ in geoms(q):
            with b.at(T(0,y,0)):b.platte(g_,.05,mat,[v*k for v in c],rueck=False)
    for s in(-1,1):
        for zz in(z+h*.2,z+h*.62):b.box(u+s*(w/2-.02),u+s*w*.12,y-.015,y,zz-.03,zz+.03,'lack_matt',EI,bev=.005)
    b.box(u-.012,u+.012,y-.02,y,z,z+h*.93,'lack_matt',EI);b.dreh([(.05,0),(.055,.02),(.03,.035)],'metall',srgb('#6d5b3a'),12) if 0 else None;b.zug([V(u+.1+.05*math.cos(q),y-.03,z+1.05+.05*math.sin(q)) for q in np.linspace(0,6.28,11)],.01,'metall',srgb('#8f7a50'),5)
def schall(b,f,r,t):
    u,z,w,h=f['u'],f['z'],f['w'],f['h'];R_=ring(f);rahmen(b,R_,.16,-.05,.13,'sandstein',SAND);P=Polygon(R_);b.poly([(p[0],t,p[1]) for p in R_],'lack_matt',srgb('#17130f'))
    for zz in np.arange(z+.1,z+h,.17):
        q=P.intersection(sbox(u-w,zz,u+w,zz+.02))
        if q.is_empty:continue
        a,_,e,_=q.bounds;b.poly([(a,.02,zz-.06),(e,.02,zz-.06),(e,t-.03,zz+.09),(a,t-.03,zz+.09)],'holz_alt',srgb('#5d3a26'));b.poly([(e,.02,zz-.075),(a,.02,zz-.075),(a,t-.03,zz+.075),(e,t-.03,zz+.075)],'holz_alt',srgb('#3d2618'));b.box(a,e,.015,.022,zz-.075,zz-.06,'holz_alt',srgb('#5d3a26'))
ART=dict(barock=barock,gotik=gotik,laden=laden,tuer=tuer,schall=schall)
def fassade(b,A,B,z0,z1,mat,F,r,c=None,tief=.24,laib=None,cl=None,giebel=None):
    """Wand von A nach B (Umlauf gegen den Uhrzeigersinn, aussen rechts). F = Liste von Fenster-dicts"""
    A=np.asarray(A,float);B=np.asarray(B,float);L=float(np.hypot(*(B-A)))
    with b.at(frame((*A,0),(*(B-A),0))):
        um=[(0,z0),(L,z0),(L,z1)]+([(p[0],p[1]) for p in giebel] if giebel else [])+[(0,z1)]
        b.wand(um,[ring(f) for f in F],mat,tief,laib or mat,c,cl)
        for f in F:
            k={q:v for q,v in f.items() if q not in('u','z','w','h','form','art','kf','st')};a=f.get('art')
            if a:ART[a](b,f,r,tief,**k)
    return L
def eckquader(b,P,d1,d2,z0,z1,r,c=SAND,h=.36,l=.62,k=.36,vor=.025,mat='sandstein'):
    """Eckquader an Hausecke P; d1/d2 = Richtungen der beiden Waende von der Ecke weg"""
    P=np.asarray(P,float);d1=unit(d1);d2=unit(d2);n1=-d2;n2=-d1;z=z0;i=0
    while z<z1-.1:
        hh=min(h*r.uniform(.88,1.12),z1-z);a,e=(l,k) if i%2 else (k,l);a*=r.uniform(.9,1.1);e*=r.uniform(.9,1.1);q=r.uniform(.82,1.12);cc=[v*q for v in c];zo=z+hh-.012
        E_=P+(n1+n2)*vor;p1=P+d1*a+n1*vor;p2=P+d2*e+n2*vor;p1i=P+d1*a;p2i=P+d2*e;S=[p1i,p1,E_,p2,p2i]
        ar=sum(S[j][0]*S[(j+1)%5][1]-S[(j+1)%5][0]*S[j][1] for j in range(5));S=S if ar>0 else S[::-1]
        for j in range(5):
            s,t=S[j],S[(j+1)%5]
            if np.linalg.norm(s-p1i)+np.linalg.norm(t-p2i)<1e-6 or np.linalg.norm(t-p1i)+np.linalg.norm(s-p2i)<1e-6:continue
            b.poly([(*s,z),(*t,z),(*t,zo),(*s,zo)],mat,cc)
        b.poly([(*s,zo) for s in S],mat,cc);b.poly([(*s,z) for s in S[::-1]],mat,cc);z+=hh;i+=1
def dach(b,F,dicke=.14,mat='biber',c=None,rand=srgb('#4a3323'),unter='holz_alt'):
    """F = Liste ebener Dachflaechen (3D, von oben gegen den Uhrzeigersinn)"""
    for P in F:
        P=[np.asarray(p,float) for p in P];n=np.zeros(3)
        for i in range(1,len(P)-1):n+=np.cross(P[i]-P[0],P[i+1]-P[0])
        n=unit(n)
        if n[2]<0:P=P[::-1];n=-n
        if len(P)>3:
            # leicht windschiefe Vierecke in Dreiecke teilen
            b.poly(P,mat,c)
        else:b.poly(P,mat,c)
        b.poly([p-V(0,0,dicke) for p in P[::-1]],unter,rand)
def saum(b,pf,dicke=.14,c=srgb('#4a3323'),mat='holz_alt'):
    """Stirnbrett entlang Dachkante"""
    for a,e in zip(pf[:-1],pf[1:]):a=np.asarray(a,float);e=np.asarray(e,float);b.poly([a-V(0,0,dicke),e-V(0,0,dicke),e+V(0,0,.02),a+V(0,0,.02)],mat,c)
def first(b,p0,p1,r_=.12,c=srgb('#9a4c36')):
    """Firstziegel-Reihe"""
    p0=np.asarray(p0,float);p1=np.asarray(p1,float);L=np.linalg.norm(p1-p0);n=max(1,int(L/.38));rr=random.Random(int(L*77))
    for i in range(n):
        a=p0+(p1-p0)*i/n;e=p0+(p1-p0)*(i+1.12)/n;k=rr.uniform(.75,1.15);b.rohr(a-V(0,0,.035),e-V(0,0,.035),r_*1.10,'sandstein',[v*k for v in c],8,r_*.94,deckel=i in(0,n-1))
def rinne(b,p0,p1,c=srgb('#6d5a4c'),fall=(),r_=.075):
    p0=np.asarray(p0,float);p1=np.asarray(p1,float);d=unit(p1-p0);n=V(d[1],-d[0],0);T_=np.linspace(math.pi,2*math.pi,7);A=[p0+n*r_*math.cos(t)+V(0,0,r_*math.sin(t)) for t in T_];E_=[p1+n*r_*math.cos(t)+V(0,0,r_*math.sin(t)) for t in T_]
    for i in range(6):b.poly([A[i],A[i+1],E_[i+1],E_[i]],'metall_matt',c);b.poly([E_[i],E_[i+1],A[i+1],A[i]],'metall_matt',c)
    for u,z1,ein in fall:
        p=p0+(p1-p0)*u;b.zug(rund([p-V(0,0,r_),p-V(0,0,.25),p-V(n[0]*ein,n[1]*ein,.25+ein*.8),V(p[0]-n[0]*ein,p[1]-n[1]*ein,z1)],.12,3),.05,'metall_matt',c,8)
def gaube(b,o,ex,w,h,t,r,cw=srgb('#3d5a45'),cr=None,f=None,gieb=.62,mat='biber'):
    """Giebelgaube: o = Fusspunkt Mitte vorn, ex = Traufrichtung, t = Tiefe nach hinten"""
    with b.at(frame(o,(*ex[:2],0))):
        ww=w/2;f=f or dict(u=0,z=.14,w=w-.42,h=h-.26);b.wand([(-ww,0),(ww,0),(ww,h),(0,h+gieb),(-ww,h)],[ring(f)],'holz',.12,'lack',cw);barock(b,f,r,.12,band=0,nz=4)
        b.poly([(ww,0,0),(ww,t,0),(ww,t,h),(ww,0,h)],'holz',cw);b.poly([(-ww,t,0),(-ww,0,0),(-ww,0,h),(-ww,t,h)],'holz',cw);u=.17;s=gieb/ww
        for sg in(-1,1):
            P=[(0,-.18,h+gieb+.05),(sg*(ww+u),-.18,h-u*s+.05),(sg*(ww+u),t,h-u*s+.05),(0,t,h+gieb+.05)];P=P if sg<0 else P[::-1];b.poly(P,mat,cr);b.poly([(p[0],p[1],p[2]-.07) for p in P[::-1]],'holz_alt',cw);q=[(0,-.18,h+gieb+.05),(sg*(ww+u),-.18,h-u*s+.05)];q=q if sg>0 else q[::-1];b.poly([(*q[0][:2],q[0][2]-.09),(*q[1][:2],q[1][2]-.09),q[1],q[0]][::1],'lack',cw)
def kamin(b,x,y,z0,z1,l=.8,w=.6,c=srgb('#c9b9a0')):
    b.cbox(x,y,z0,l,w,z1-z0,'putz',c);b.cbox(x,y,z1,l+.14,w+.14,.1,'beton');b.cbox(x,y,z1+.1,l*.7,w*.6,.18,'lack_matt',srgb('#241a16'))
def strasse(x,z,arten=None,seite=1,ab=.9):
    """Naechste Strasse: Randpunkt (Welt), Richtung"""
    best=None;N=MAP['nodes']
    for q in MAP['roads']:
        if q['k'] in('footway','path','steps','track','cycleway','motorway') or (arten and q['k'] not in arten):continue
        for i,j in zip(q['p'][:-1],q['p'][1:]):
            a=np.array(N[i],float);e=np.array(N[j],float);d=e-a;L=d@d
            if L<.01:continue
            t=np.clip(((x-a[0])*d[0]+(z-a[1])*d[1])/L,.0,1.);p=a+d*t;s=math.hypot(p[0]-x,p[1]-z)
            if best is None or s<best[0]:best=(s,p,d/math.sqrt(L),q['w'])
    s,p,d,w=best;n=np.array([-d[1],d[0]]);n=n if n@(np.array([x,z])-p)>0 else -n;return p+n*max(w/2-ab,.3)*seite,d
def weltspot(b,name,x,z,d):b.spots[name]=dict(x=round(float(x),2),z=round(float(z),2),dx=round(float(d[0]),4),dz=round(float(d[1]),4))
