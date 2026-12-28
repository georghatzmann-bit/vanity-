#!/usr/bin/env python3
"""Baukasten + Ablauf fuer ALLE Mopeds: Knotenbaum, Marker, Verschattung, GLB, Schnellbilder. Anleitung: blender/MOPED_BAUEN.md
  def build(only=None,tausch=None):
      B=Bau(only,tausch); B.bloecke('frame',{...}); B.motor(EN); B.abgas(plan); ...; return B.fertig()
  if __name__=='__main__':hauptprogramm('s50',build)"""
import os,sys,time
from moped_lib import *
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def dirR(d,u=(0,0,1)):
    """Marker-Drehung: Godot -Z zeigt nach d, +Y nach u"""
    d=unit(d);u=np.asarray(u,float);u=unit(u-d*np.dot(u,d));return np.stack([np.cross(d,u),d,u],1)
# ================================================================ Materialgrundwerte (Godot ersetzt sie durch Shader)
MATS={'lack':((.32,.022,.014,1),.0,.35),'lack2':((.62,.63,.64,1),.75,.32),'chrom':((.80,.80,.82,1),1,.06),'motor':((.52,.52,.51,1),1,.45),'alu':((.74,.74,.75,1),1,.24),'stahl':((.62,.61,.58,1),1,.3),'schwarz':((.014,.014,.015,1),0,.25),'plastik':((.02,.02,.021,1),0,.55),'gummi':((.018,.018,.018,1),0,.75),'gummi_flex':((.018,.018,.018,1),0,.75),'reifen':((.022,.022,.022,1),0,.85),'sitz':((.02,.02,.021,1),0,.5),'felge':((.75,.75,.76,1),1,.2),'feder':((.015,.015,.016,1),0,.3),
'glas':((1,1,1,.12),0,.03),'glas2':((.2,.5,.7,.6),0,.05),'licht_vorn':((.8,.82,.83,1),1,.1),'licht_hinten':((.45,.01,.008,1),0,.12),'blinker':((.8,.2,.01,1),0,.12),'tacho':((.02,.02,.02,1),0,.4),'zeiger':((.9,.1,.02,1),0,.4),'schild':((.8,.8,.78,1),0,.35),'heiss':((.52,.48,.44,1),1,.32),'edelstahl':((.60,.58,.55,1),1,.22),'titan':((.46,.42,.38,1),1,.26),'hitzeband':((.10,.075,.05,1),0,.95),'carbon':((.02,.02,.022,1),0,.3),
'rot':((.5,.012,.01,1),.7,.28),'keramik':((.8,.8,.76,1),0,.25),'messing':((.78,.56,.24,1),1,.28),'schlauch':((.35,.16,.03,.75),0,.2),'spiegel':((.9,.9,.92,1),1,.02),'teil':((.5,.5,.5,1),.5,.4),'nitro':((.02,.10,.45,1),.6,.25),'dekor':((.9,.9,.9,1),0,.35),'dekorw':((.85,.85,.85,1),0,.45),'dekor2':((.85,.85,.85,1),0,.3),'unterlicht':((.2,.4,1,1),0,.3)}
# ================================================================ Pflichtnamen nach Vertrag (docs/ARCHITEKTUR.md)
PFLICHT=('frame','steer','fork_lower','wheel_f','swingarm','wheel_r','kickstand','kickstarter','gear_lever','brake_pedal','flansch','auslass','ik_seat','ik_hand_l','ik_hand_r','ik_foot_l','ik_foot_r','ik_pass_seat','ik_pass_foot_l','ik_pass_foot_r','ik_pass_hand_l','ik_pass_hand_r','fx_exhaust','light_head','light_tail','cam_fp','speedo',
'anb_kennzeichen','anb_kennzeichen_seite','anb_ruecklicht','anb_blinker_vl','anb_blinker_vr','anb_blinker_hl','anb_blinker_hr','anb_gepaeck','anb_verkleidung','anb_verkleidung_rahmen','anb_bug','anb_spoiler','anb_griff_l','anb_griff_r','anb_raste_l','anb_raste_r','anb_buegel','anb_tacho','anb_deko','anb_extra','anb_spiegel_l','anb_spiegel_r')
SERIE=('griffe','fussrasten','tacho','ruecklicht','blinker','gepaeck')               # je ein <slot>__stock… im Moped-GLB
class Bau:
    """sammelt Knoten. only = Liste von Namensanfaengen (Schnellbau), tausch = {Knoten- oder Blockname: P | Funktion | None(weglassen)}"""
    def __init__(s,only=None,tausch=None):s.N=[];s.only=only;s.tausch=dict(tausch or {});s.t0=time.time();s.benutzt=set()
    def an(s,name):return s.only is None or any(name.startswith(k) for k in s.only)
    def _p(s,name,p):
        if name in s.tausch:s.benutzt.add(name);p=s.tausch[name]
        return p() if callable(p) else p
    def node(s,name,eltern=None,p=None,o=(0,0,0),R=None,ang=38):
        """Knoten mit Ursprung o (Fahrzeugkoordinaten) und Drehung R; p = P oder Funktion -> P (Geometrie IMMER in Fahrzeugkoordinaten)"""
        if name in s.tausch and s.tausch[name] is None:s.benutzt.add(name);return None
        n=Node(name,eltern,o,R,ang);s.N.append(n)
        if (p is not None or name in s.tausch) and s.an(name):
            q=s._p(name,p)
            if q is not None:n.add(q)
        return n
    def bloecke(s,name,teile,eltern=None,o=(0,0,0),R=None):
        """ein Knoten aus mehreren tauschbaren Bloecken; Tauschname = '<knoten>.<block>'"""
        def alle():
            p=P()
            for k,f in teile.items():
                q=s._p(f'{name}.{k}',f)
                if q is not None:p+=q
            return p
        return s.node(name,eltern,alle,o,R)
    def mk(s,name,eltern,pos,d=(0,1,0),u=(0,0,1)):
        """leerer Marker: Godot -Z nach d, +Y nach u"""
        n=Node(name,eltern,s.tausch[name] if name in s.tausch else pos,dirR(d,u));s.benutzt.add(name) if name in s.tausch else None;s.N.append(n);return n
    # ------------------------------------------------------------ Baugruppen
    def motor(s,EN,ca=(0,-68,144),zylinder_=('stock','60','70','90','125','130'),vergaser=('stock','19','21','28'),eltern='frame'):
        en=lambda p:p.xf(t=EN)
        for v in zylinder_:s.node('zylinder__'+v,eltern,lambda v=v:en(cylinder(v)))
        for v in vergaser:s.node('vergaser__'+v,eltern,lambda v=v:en(manifold()+carb(v).xf(t=ca)))
        s.node('luftfilter__sport',eltern,lambda:en(cone_filter().xf(rotm((1,0,0),4)@rotm((0,0,1),-18),(ca[0],ca[1]-34,ca[2]))).re())
    def abgas(s,plan,eltern='frame'):
        """plan = moped_auspuff.Abgas: alle Kruemmer und Auspuffe, Marker auslass, flansch, fx_exhaust[__variante]"""
        from moped_auspuff import KRUEMMER
        for v in KRUEMMER:s.node('kruemmer__'+v,eltern,lambda v=v:plan.kruemmer(v))
        for v in plan.w:
            if not v.startswith('_'):s.node('auspuff__'+v,eltern,lambda v=v:plan.auspuff(v))
        s.mk('auslass',eltern,plan.port,plan.k.d(4));s.mk('flansch',eltern,plan.flansch,plan.fd)
        for v,(q,d) in plan.ende.items():
            if v.startswith('_'):s.mk('fx_exhaust_l',eltern,q,d) if v=='_links' else None
            else:s.mk('fx_exhaust'+('' if v=='stock' else '__'+v),eltern,q,d)
    def federbeine(s,oben,unten,arten=('stock','sport','offroad'),eltern='frame',slot='daempfer',bauart=None):
        """freiliegende Federbeine hinten (Paar, ein Knoten): Ursprung obere Lagerachse, Kinder __u (unteres Auge) und __f (Feder).
        bauart der Serie: 'feder' (offen, schwarz) oder 'huelse' (verchromte Huelse, S51 B); auch ueber tausch={'daempfer.bauart':'huelse'}"""
        if slot+'.bauart' in s.tausch:s.benutzt.add(slot+'.bauart')
        bauart=bauart or s.tausch.get(slot+'.bauart') or 'feder'
        A=oben*[0,1,1];z=aim(oben-unten,(0,1,0))[:,2];L=float(np.linalg.norm(oben-unten));RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1)
        for v in arten:
            q=shock(v,L,oben[0],bauart) if s.an(slot) else dict(o=P(),u=P(),f=P(),zf=(-22,-L*.6));pl=lambda p:(lambda:p.xf(RM,A));n=f'{slot}__{v}'
            s.node(n,eltern,pl(q['o']),A,RM);s.node(n+'__u',n,pl(q['u']),A+RM@V3([0,0,-L]),RM);s.node(n+'__f',n,pl(q['f']),A+RM@V3([0,0,q['zf'][0]]),RM)
    def rad(s,seite,eltern,A,reifen=('strasse','gelaende','slick'),scheibe=False):
        """Speichen- und Gussrad mit allen Reifen; seite 'v'|'h', eltern = wheel_f|wheel_r (dreht um A)"""
        s.node(f'felgen__stock__{seite}',eltern,lambda:onx(wheel_spoke(),A),A);s.node(f'felgen__alu__{seite}',eltern,lambda:onx(wheel_alu(),A),A)
        for v in reifen:s.node(f'reifen__{v}__{seite}',eltern,lambda v=v:onx(tyre(v),A),A)
        if scheibe:s.node('bremsen__scheibe__rv',eltern,lambda:onx(disc(),A+[36,0,0]),A)
    def haende(s,lenker,eltern='steer',R=None,spiegel=V3([14,20,-30.]),griff='stock'):
        """lenker = {variante:(gi,o,M,t)}: Griffanfang innen links, Richtung nach aussen, Griffrahmen. Setzt ik_hand_*, anb_griff_*, anb_spiegel_* und die Seriengriffe (griff = 'stock' S-Reihe | 'schwalbe' Vogelserie)"""
        M1=V3([-1,1,1.])
        for v,(gi,o,M,t) in lenker.items():
            g=gi+o*62;sf='' if v=='stock' else '__'+v
            for q,k in(('l',-1),('r',1)):                                       # lokale X-Achse = Griffachse nach rechts, -Z = vorwaerts
                pos=g if k<0 else g*M1;ax=-o if k<0 else o*M1;d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1)
                for m in('ik_hand_','anb_griff_'):s.N.append(Node(m+q+sf,eltern,pos,H))
                if v=='stock':s.node('griffe__stock__'+q,eltern,lambda k=k,M=M,t=t:grip(kind=griff).xf(M,t) if k<0 else grip(kind=griff).xf(M,t).mir(),pos,H)
                a=gi+M@spiegel;s.N.append(Node('anb_spiegel_'+q+sf,eltern,a if k<0 else a*M1,R))
    def marken(s,m):
        """{name:(eltern,ort[,vorn[,oben]])}"""
        for k,v in m.items():s.mk(k,*v)
    # ------------------------------------------------------------ Abschluss
    def fertig(s,ohne=()):
        for n in s.N:n.build()
        na={n.name for n in s.N};f=[x for x in PFLICHT if x not in na and x not in ohne]+[x+'__stock' for x in SERIE if x not in ohne and not any(n.startswith(x+'__stock') for n in na)]
        if f:print('!! FEHLT NACH VERTRAG:',', '.join(f))
        u=[k for k in s.tausch if k not in s.benutzt and s.an(k)];print('!! tausch ohne Wirkung:',u) if u else None
        w=[n.name for n in s.N if n.parent and n.parent not in na];print('!! Eltern fehlen:',w) if w else None
        print('Bau %.1fs  Dreiecke gesamt %d'%(time.time()-s.t0,sum(n.tris for n in s.N)));return s.N
GRUND=dict(reifen='strasse',extra='ohne',unterlicht='ohne')
def stockset(N,v={}):
    """sichtbare Knoten fuer einen Variantensatz v={slot:variante} (Rest Serie)"""
    r=[]
    for n in N:
        q=n.name.split('__')
        if len(q)>1 and q[1]!=v.get(q[0],GRUND.get(q[0],'stock')):continue
        if n.name.endswith('__arm') and v.get('kotfluegel','stock')=='stock':continue
        if n.surf:r.append(n)
    return r
VIEWS={'r':dict(ref=(1,.65,-1000,1150),w=1268,h=760),'l':dict(ref=(-1,.65,-1000,1150),w=1268,h=760),'v34':dict(cam=(2.0,2.55,1.25),look=(0,.02,.52),lens=52),'h34':dict(cam=(1.9,-2.7,1.35),look=(0,-.05,.52),lens=52),'v34l':dict(cam=(-2.0,2.4,1.1),look=(0,.02,.52),lens=52),'motor':dict(cam=(1.15,.55,.62),look=(0.03,-.02,.36),lens=52),'motorl':dict(cam=(-1.15,.6,.62),look=(-.03,-.05,.34),lens=52),
'cockpit':dict(cam=(-.05,-.62,1.42),look=(0,.30,.92),lens=38),'tank':dict(cam=(.95,.75,1.25),look=(0,.02,.74),lens=50),'heck':dict(cam=(.7,-1.75,.95),look=(0,-.75,.55),lens=52),'heckl':dict(cam=(-.75,-1.7,.75),look=(0,-.78,.5),lens=52),'vorn':dict(cam=(.25,2.6,.85),look=(0,.3,.55),lens=60),'abgas':dict(cam=(1.75,.35,.55),look=(.1,-.28,.33),lens=46),'abgasl':dict(cam=(-1.7,.3,.5),look=(-.1,-.28,.33),lens=46)}
def schatten(N,rays=72):
    """Verschattung: Grundteile mit Serienausstattung, jede Variante fuer sich, Raeder einzeln (sie drehen sich)"""
    base=stockset(N);wheels=[n for n in N if n.surf and any(k in n.name for k in('wheel_','felgen','reifen','__rv','__rh','kettenrad__'))];B=[n for n in base if n not in wheels];bake_ao(B,B,rays=rays)
    for sl in sorted({n.name.split('__')[0] for n in N if '__' in n.name}):
        for va in sorted({n.name.split('__')[1] for n in N if n.name.startswith(sl+'__')}):
            T=[n for n in N if n.surf and n.name.split('__')[:2]==[sl,va] and n not in wheels and 'AO' not in n.surf[0]]
            if T:bake_ao(T,[n for n in stockset(N,{sl:va}) if n not in wheels and n not in T]+T,rays=rays)
    for f in('strasse','gelaende','slick'):
        for ri in('stock','alu'):
            S=[n for n in stockset(N,dict(reifen=f,felgen=ri)) if n in wheels];T=[n for n in S if 'AO' not in n.surf[0]];bake_ao(T,S,rays=rays) if T else None
    T=[n for n in wheels if 'AO' not in n.surf[0]];bake_ao(T,T+[n for n in wheels if n.name in('wheel_f','felgen__stock__v')],rays=rays) if T else None
    return base
def hauptprogramm(name,build,views={}):
    """Kommandozeile: ohne Angabe -> <name>.glb | --bild=v34,heck [--v=auspuff:hoch,kotfluegel:kurz] [--teile=frame,auspuff] [--rays=28] [--ss=2] [--out=pfad_] | --loecher | --aus=pfad.glb"""
    opt={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in sys.argv[1:]};only=opt.get('teile');only=only.split(',') if only else None;N=build(only)
    if 'bild' in opt:
        import moped_preview as pv
        pv.farben_aus(MATS);v=dict(kv.split(':') for kv in opt.get('v','').split(',') if ':' in kv);S=stockset(N,v);bake_ao(S,S,rays=int(opt.get('rays',28)),ground=0);out=opt.get('out',f'/tmp/{name}_');print('sichtbar',sum(n.tris for n in S))
        for k in opt['bild'].split(','):
            q=dict({**VIEWS,**views}[k]);ref=q.pop('ref',None);pv.quick(S,f'{out}{k}.png',q.get('cam'),q.get('look'),q.get('lens',50),q.get('w',1280),q.get('h',860),int(opt.get('ss',2)),ref)
        return
    if 'loecher' in opt:                                                        # Rueckseiten suchen: Serie, dann jede Variante fuer sich
        import moped_preview as pv
        alt=set()
        for sl,va in [('','Serie')]+sorted({tuple(n.name.split('__')[:2]) for n in N if '__' in n.name}):
            for r in pv.rueckseiten(stockset(N,{sl:va}),int(opt.get('blicke',24))):
                if r[0]>.06 and r[1:3] not in alt:alt.add(r[1:3]);print('%6.2f cm2  %-28s %-12s %s'%r)
        return
    t=time.time();base=schatten(N,int(opt.get('rays',72)));out=opt.get('aus',ROOT+f'/game/assets/models/mopeds/{name}.glb');os.makedirs(os.path.dirname(out),exist_ok=True);b=write_glb(out,N,{k:v+(None,) for k,v in MATS.items()});print('AO %.1fs'%(time.time()-t),out,b//1024,'KB','Serie sichtbar',sum(n.tris for n in base),'Dreiecke')
