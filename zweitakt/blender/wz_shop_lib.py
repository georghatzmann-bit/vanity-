"""Bausteine fuer Moped-Shop und EDEKA (Bilder-Atlas shop_bilder, Leuchten, Regale, Stahlbau)."""
from wz_haendler import *
BD=json.load(open(OUT+'/shop_bilder.json'))
OG=srgb('#ff6a1a');PETR=srgb('#1d3a45');EICHE=srgb('#c49a63');HELLG=srgb('#d9dbd8');STAHL=srgb('#3a3e42');WEI=srgb('#f1efe9');SCHW=srgb('#17191b');KLINK=srgb('#8f4a35')
MATT,KASTEN,SCHIRM=1.,.5,.25                                            # Alpha = Art im Schild-Shader
def bild(b,n,x0,x1,z0,z1,y=0.,art=MATT,c=(1,1,1),aus=None,mat='shop_bild'):
    """Bild aus shop_bilder, Vorderseite -Y; aus=(u0,v0,u1,v1) Ausschnitt 0..1"""
    u0,v0,u1,v1,_=BD[n]
    if aus:du,dv=u1-u0,v1-v0;u0,v0,u1,v1=u0+du*aus[0],v0+dv*aus[1],u0+du*aus[2],v0+dv*aus[3]
    b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],mat,(*c,art),uv=[(u0,-v1),(u1,-v1),(u1,-v0),(u0,-v0)])
def tafl(b,n,w,x,z,y=0.,art=MATT,rahmen=.02,cr=ANT,tief=.05,h=None):
    """Tafel mit Rahmenkasten, Breite w, mittig um x, Unterkante z"""
    h=h or w/BD[n][4];b.box(x-w/2-rahmen,x+w/2+rahmen,y,y+tief,z-rahmen,z+h+rahmen,'lack',cr,bev=min(.008,tief*.2));bild(b,n,x-w/2,x+w/2,z,z+h,y-.004,art);return h
def liegend(b,n,cx,cy,w,z,rz=0.,art=MATT,c=(1,1,1)):
    """Bild flach auf dem Boden"""
    u0,v0,u1,v1,a=BD[n];h=w/a
    with b.at(T(cx,cy,z,rz)):b.poly([(-w/2,-h/2,0),(w/2,-h/2,0),(w/2,h/2,0),(-w/2,h/2,0)],'shop_bild',(*c,art),uv=[(u0,-v1),(u1,-v1),(u1,-v0),(u0,-v0)])
def scheibe(b,n,cx,cy,r,z,k=1.,art=MATT,c=(1,1,1)):
    """rundes Bild flach auf dem Boden; k = Anteil des Bildes, der genutzt wird (Rand abschneiden)"""
    u0,v0,u1,v1,_=BD[n];A=[q*math.pi/32 for q in range(64)];um,vm,du,dv=(u0+u1)/2,(v0+v1)/2,(u1-u0)/2*k,(v1-v0)/2*k
    with b.at(T(cx,cy,z)):b.poly([(r*math.cos(q),r*math.sin(q),0) for q in A],'shop_bild',(*c,art),uv=[(um+du*math.cos(q),-(vm-dv*math.sin(q))) for q in A])
def flagge(b,n,x,y,z,h,w=1.15,rz=0.,c=srgb('#d6d8da')):
    """Fahnenmast mit Hochformat-Fahne aus shop_bilder"""
    with b.at(T(x,y,z,rz)):
        b.dreh([(.11,0),(.11,.03),(.05,.04),(.045,1.),(.028,h),(.04,h+.02),(.04,h+.07),(0,h+.09)],'metall',c,12);b.rohr((0,0,h-.12),(w+.05,0,h-.12),.012,'metall',c,6);u0,v0,u1,v1,a=BD[n];hf=w/a;nx,nz=14,12;P=[];U=[];C=[];Fl=[]
        for i in range(nz+1):
            for j in range(nx+1):u,v=j/nx,i/nz;P.append((.05+w*u,0,h-.14-hf*v));U.append((u0+(u1-u0)*u,-(v0+(v1-v0)*v)));C.append((1,1,1,max(0,u*.25+v*.75*u)))
        for i in range(nz):
            for j in range(nx):a=i*(nx+1)+j;Fl+=[(a,a+nx+1,a+nx+2),(a,a+nx+2,a+1)]
        b.tris(P,np.tile((0,-1.,0),(len(P),1)),U,np.array(C),Fl,'shop_fahne')
def loch(b,W_,z0,z1,F_,mat,c,tiefe=.2,laib=None,cl=None):
    """Aussenwand im lokalen Rahmen (u=+X, aussen=-Y) mit Rechteckloechern [(u0,u1,z0,z1)]"""
    b.wand([(0,z0),(W_,z0),(W_,z1),(0,z1)],[[(a,u),(e,u),(e,o),(a,o)] for a,e,u,o in F_],mat,tiefe,laib or mat,c,cl)
def fachwerk(b,x,y0,y1,z,h=.42,c=STAHL,n=8):
    """Stahltraeger entlang Y: Ober-/Untergurt mit Diagonalen; z = Unterkante"""
    for q in(z,z+h):b.box(x-.045,x+.045,y0,y1,q-.03,q+.03,'lack',c)
    for i in range(n):
        a=y0+(y1-y0)*i/n;e=y0+(y1-y0)*(i+1)/n;m=(a+e)/2;b.rohr((x,a,z+h),(x,m,z),.018,'lack',c,6,deckel=False);b.rohr((x,m,z),(x,e,z+h),.018,'lack',c,6,deckel=False)
def leiste(b,p0,p1,w=.05,h=.035,c=(1,.97,.92),mat='leucht',gehaeuse=True):
    """Lichtleiste: helle Unterseite, schmales dunkles Gehaeuse"""
    p0,p1=np.asarray(p0,float),np.asarray(p1,float);d=p1-p0;L_=np.linalg.norm(d);M=frame(p0,d)
    with b.at(M):
        b.box(0,L_,-w/2,w/2,-h,0,mat,c,ohne='Z')
        if gehaeuse:b.box(-.01,L_+.01,-w/2-.008,w/2+.008,0,.03,'lack_matt',ANT2)
def waben(b,x0,y0,s,nx,ny,z,w=.045,h=.035,c=(1,.975,.94),haenger=.0):
    """Wabenlicht unter der Decke: Sechsecke mit Seite s"""
    K=set();P={}
    q=lambda a:(round(a[0],3),round(a[1],3))
    for i in range(nx):
        for j in range(ny):
            cx=x0+i*1.5*s;cy=y0+(j+(.5 if i%2 else 0))*math.sqrt(3)*s;E=[(cx+s*math.cos(k*math.pi/3),cy+s*math.sin(k*math.pi/3)) for k in range(6)]
            for k in range(6):
                a,e=q(E[k]),q(E[(k+1)%6]);P[a]=E[k];P[e]=E[(k+1)%6];K.add((min(a,e),max(a,e)))
    for a,e in sorted(K):
        A,B_=V(*P[a],z),V(*P[e],z);d=unit(B_-A)*.03;leiste(b,A+d,B_-d,w,h,c)
    for a in sorted(P):
        b.rohr((*P[a],z-h),(*P[a],z+.03),.035,'lack_matt',ANT2,8)
        if haenger:b.rohr((*P[a],z+.03),(*P[a],z+haenger),.004,'metall_matt',None,4,deckel=False)
    return [P[a] for a in sorted(P)]
def strahler(b,x,y,z,rz=0.,kipp=35,c=ANT2,farbe='#ffe6c4'):
    """Schienenstrahler (Zylinder mit heller Linse)"""
    b.rohr((x,y,z-.10),(x,y,z),.012,'lack_matt',c,6)
    with b.at(T(x,y,z-.12,rz,kipp)):b.rohr((0,0,-.13),(0,0,.05),.042,'lack_matt',c,12);b.poly([(.034*math.cos(t),.034*math.sin(t),-.131) for t in np.linspace(0,-2*math.pi,13)[:-1]],'leucht',srgb(farbe))
def helm(b,x,y,z,rz=0.,c=RT,visier=True,streif=None):
    """Jethelm mit Visier und Rand"""
    with b.at(T(x,y,z,rz)):
        P=[(.095,-.11),(.118,-.10),(.130,-.05),(.136,.0),(.132,.05),(.112,.10),(.075,.135),(.03,.150),(0,.152)];b.dreh(P,'lack',c,26);b.dreh([(.090,-.108),(.118,-.112),(.120,-.098)],'gummi',srgb('#1a1a1a'),26)
        if streif is not None:
            for s in(-.028,.028):
                Q=[V(s,-.138*math.cos(a),.152*math.sin(a)) for a in np.linspace(.35,2.75,14)];b.zug(Q,.007,'lack',streif,5)
        if visier:
            n=12;A=np.linspace(-2.62,-.52,n)
            for i in range(n-1):
                p=lambda a,zz,r:(r*math.cos(a),r*math.sin(a),zz);b.poly([p(A[i],-.055,.147),p(A[i+1],-.055,.147),p(A[i+1],.055,.140),p(A[i],.055,.140)],'lack',srgb('#0d1012') if i%1==0 else c)
            b.zug([V(.148*math.cos(a),.148*math.sin(a),.058) for a in np.linspace(-2.7,-.45,14)],.006,'gummi',GU,5)
def karton(b,x,y,z,k,s=.30,rz=0.):
    """Teilekarton mit Etikett k=0..11"""
    with b.at(T(x,y,z,rz)):
        c=srgb('#b98a56');b.cbox(0,0,0,s,s*.8,s*.72,'stoff',c,ohne='y');i,j=k%4,k//4;bild(b,'s_kasten',-s/2,s/2,0,s*.72,-s*.4,aus=(i/4+.004,j/3+.004,(i+1)/4-.004,(j+1)/3-.004))
def poster(b,n,w,x,z,y=0.,rahm=srgb('#1b1c1e'),licht_=False):
    h=w/BD[n][4];b.box(x-w/2-.03,x+w/2+.03,y-.03,y,z-.03,z+h+.03,'holz_glatt' if rahm is None else 'lack_matt',EICHE if rahm is None else rahm,ohne='Y');bild(b,n,x-w/2,x+w/2,z,z+h,y-.034,KASTEN if licht_ else MATT);return h
def pflanze(b,x,y,z,h=1.5,seed=1,topf=srgb('#d8d4ca'),s=.42):
    """Zimmerpflanze im runden Topf"""
    r=random.Random(seed);b.dreh([(s*.34,0),(s*.5,.02),(s*.52,.42),(s*.47,.44),(s*.45,.40),(0,.40)],'kunststoff',topf,20,(x,y,z))
    for i in range(9):
        a=r.uniform(0,6.28);k=r.uniform(.12,.36);t=V(x+k*math.cos(a),y+k*math.sin(a),z+h*r.uniform(.62,1.));m=V(x+k*.35*math.cos(a),y+k*.35*math.sin(a),z+h*.45);b.zug([V(x,y,z+.38),m,t],.008,'pflanze',(.5,.6,.4),5)
        for q in range(9):u=.45+.55*q/8;p=V(x,y,z+.38)*(1-u)**2+2*m*u*(1-u)+t*u*u;karte(b,p+V(r.gauss(0,.05),r.gauss(0,.05),r.gauss(0,.03)),V(r.gauss(0,.5),r.gauss(0,.5),1),r.uniform(.17,.27),'laub',r,(.62,.80,.52),unit(V(math.cos(a)*.4,math.sin(a)*.4,1)))
def dose(b,x,y,z,c,h=.22,r_=.045):b.dreh([(r_,0),(r_,h*.78),(r_*.45,h*.88),(r_*.42,h),(0,h)],'kunststoff',c,12,(x,y,z));b.dreh([(r_+.001,h*.2),(r_+.001,h*.6)],'lack',CR,12,(x,y,z))
