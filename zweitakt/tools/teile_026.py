#!/usr/bin/env python3
"""Traegt Fantic und Rieju samt Teilen in game/data/parts.json ein (nochmal aufrufen ersetzt sie). Werte: uebergabe/fantic_soll.md, Rieju MRT 125 SM LC nach Datenblatt (112 kg trocken, 58 x 47, 6 Gaenge, Radstand 1405)."""
import json,os,re,copy
F=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/game/data/parts.json';roh=open(F).read();Z=[z for z in roh.split('\n') if not re.match(r'\s*("(fantic|rieju)": |\{"id": "(fa|rj)_(?!lic_gitter))',z)];roh='\n'.join(Z);roh=re.sub(r',(\n\s*[}\]])',r'\1',roh);D=json.loads(roh);A={p['id']:p for p in D['parts']}
fremd=[];neu=[]
def nimm(q,i,bike,**k):
    p=copy.deepcopy(A[q]);p.update(id=i,fits=[bike]);p.update(k);alt=q[:3];p['needs']=[i[:3]+n[3:] if n.startswith(alt) else n for n in p.get('needs',[])]
    if p.get('visual') and 'visual' not in k:p['visual']='stock' if p['slot'] not in('reifen','design') else p['visual']
    for t in('name','desc'):p[t]=p[t].replace('Yamaha','Rieju').replace('R125','MRT')
    neu.append(p);return p
def teil(i,slot,name,desc,preis,mods,ein,level,bike,needs=(),warum=None,**k):
    neu.append(dict(id=i,slot=slot,name=name,desc=desc,price=preis,fits=[bike],visual='stock' if slot in('zylinder','vergaser','auspuff','luftfilter') else '',level=level,needs=list(needs),mods=mods,eintragung=ein,warum=warum or {'nie':'Mehr Leistung ohne Papiere, das trägt keiner ein.','pflicht':'Ändert die Übersetzung und muss eingetragen werden.','frei':'Ändert nichts an den Papieren.'}[ein],**k))
# ---------------------------------------------------------------- Fantic
B='fantic';f=lambda n,**k:nimm('bt_'+n,'fa_'+n,B,**k)
teil('fa_dro_stock','drossel','Serien-Drossel 11 kW','So ist sie für den kleinen Führerschein zugelassen.',0,{'bmep_x':.60,'n_port_x':.80,'port_hi_x':.80,'n_zuend_x':.82},'frei',0,B,warum='Serie, so ist es zugelassen.')
teil('fa_dro_offen','drossel','Entdrosselt','Volle 125er: Ab 8000 kommt der Schub auf einen Schlag.',90,{},'nie',1,B,warum='Offen hat sie mehr als 15 PS, dafür reicht der kleine Führerschein nicht.')
teil('fa_zyl_stock','zylinder','Serien-Zylinder 125 cm³','Wassergekühlt, sechs Kanäle, dreht gern.',0,{'bar_max':12.7},'frei',0,B,warum='Serie, so ist es zugelassen.')
teil('fa_zyl_144','zylinder','144er Zylindersatz','Größere Bohrung mit passendem Kolben. Mehr Druck in jedem Gang.',890,{'ccm':144,'bmep_x':1.02,'bar_max':12.7,'hitze_p':.03,'nm_welle_p':4},'nie',4,B,['fa_kup_verst'],satz=['kolben'])
for n in('kol_stock','kw_stock','krz_stock','luf_stock','krm_stock','get_6','ket_stock','ket_renn','get_quick','rei_stock','rei_sport','rei_slick','rei_regen','fel_stock','gab_stock','gab_sport','dae_stock','dae_sport','dae_renn','bre_stock','bre_vier','bre_schwimm','len_stock','sit_stock','tac_stock','spi_stock','lic_stock','ken_stock','kot_stock','kue_stock','kue_gross','schw_stock','arm_stock','bue_stock','mdk_stock','mem_stock','mem_carbon','kup_stock','zue_stock','ver_stock','aus_stock'):f(n)
f('des_eigen',name='Rot, Blau und Weiß',desc='Das Dekor, mit dem sie enthüllt wurde.')
f('kol_renn');f('kw_renn')
teil('fa_ver_38','vergaser','38er Rennvergaser','Mehr Gemisch für oben.',320,{'carb':38,'luft_x':1.03},'nie',3,B)
teil('fa_aus_renn','auspuff','Rennauspuff aus Rohstahl','Handgeschweißt. Schiebt ab 9000 richtig an.',520,{'res_n':10800,'res_gain':.34,'res_w':1700,'res_loch':.12,'masse_p':-1.2,'stil_p':8,'polizei_p':.08,'flammen':.08},'nie',3,B,klang=dict(laut=3.0,hell=.2,knall=.7,basis='resonanz'))
teil('fa_zue_renn','zuendung','Renn-Zündung','Leichter Rotor, dreht 800 höher.',260,{'n_zuend':12800,'n_welle_p':500,'zuend_x':1.02},'nie',3,B)
teil('fa_kup_verst','kupplung','Renn-Kupplung','Rutscht auch mit voller Leistung nicht.',240,{'kupplung_nm':60,'nm_welle':60},'frei',2,B)
teil('fa_luf_renn','luftfilter','Doppelschaum-Filter','Lässt mehr Luft durch und fängt Staub trotzdem.',45,{'luft_x':1.03,'bmep_x':1.008},'pflicht',1,B)
for i,r,k,n,p in(('fa_rit_42',14,42,'Übersetzung 14/42, Serie',0),('fa_rit_38',14,38,'Übersetzung 14/38, lang',85),('fa_rit_46',13,46,'Übersetzung 13/46, kurz',85)):teil(i,'ritzel',n,{0:'Passt zu allem.'}.get(p,'Weniger Drehzahl, mehr Spitze.' if k<42 else 'Reißt vorn sofort hoch, dafür ist früher Schluss.'),p,{'ritzel':r,'kranz':k},'pflicht' if p else 'frei',1 if p else 0,B)
# ---------------------------------------------------------------- Rieju
B='rieju';y=lambda n,**k:nimm('yr_'+n,'rj_'+n,B,**k);b=lambda n,**k:nimm('bt_'+n,'rj_'+n,B,**k)
for n in('zyl_stock','kol_stock','kw_stock','kpf_stock','ecu_stock','krz_stock','luf_stock','ver_stock','krm_stock','kup_stock','get_6','rit_14','ket_stock','kra_stock','rei_stock','kw_verst','kpf_feder','kpf_nocke','kpf_port','kpf_super','ecu_lambda','ecu_kit','ecu_race','ecu_frei','luf_dauer','luf_renn','ver_duese','zyl_183','krm_renn','kup_feder','kup_verst','kup_satz','kup_kera','get_stange','get_quick','get_quick2','rit_13','ket_verst','ket_gold','kra_48','rei_sport','rei_weich','gab_feder','dae_feder','dae_sport','dae_gas','dae_renn','bre_belag','bre_stahl','bre_rcs','kue_zusatz','kue_schlauch'):
    p=y(n)
    if p['slot']=='reifen':p['visual']='strasse'
for n in('fel_stock','gab_stock','dae_stock','bre_stock','len_stock','sit_stock','tac_stock','spi_stock','lic_stock','ken_stock','kot_stock','kue_stock','schw_stock','arm_stock','bue_stock','mdk_stock','rei_slick'):b(n)
b('des_eigen',name='Schwarz mit Gold',desc='Schwarze Verkleidung, goldene Gabel, rote Nähte.')
y('aus_stock',desc='Dicker silberner Topf, hoch am Heck. Brummt satt und bleibt legal.');y('aus_sport',visual='rj_aus_schwarz',name='Schwarzer Sport-Endtopf',desc='Matt schwarz und spürbar leichter. Klingt kernig.');y('aus_race',visual='rj_aus_kurz',name='Kurzer Renntopf',desc='Kaum Dämpfung, dafür laut und mit Knallen beim Gaswegnehmen.')
for p in neu:
    m='Fantic' if p['id'][:3]=='fa_' else 'Rieju'
    if any(p['desc']==a['desc'] for a in A.values()):p['desc']=(p['desc'].rstrip()+(' Serienteil der %s.' if p['price']==0 else ' Passend für die %s.')%m).strip()
ids={p['id'] for p in neu}
for p in neu:p['needs']=[n for n in p['needs'] if n in ids or n in A]
# ---------------------------------------------------------------- was an alle passt
for i in('krz_iridium','krz_kalt','gri_stock','gri_sport','gri_chrom','fus_stock','fus_alu','fus_renn','spi_ohne','rue_stock','rue_ohne','rue_led','bli_stock','bli_ohne','bli_mini','bli_lauf','hup_stock','hup_ente','hup_mehr','hup_lkw','hup_sirene','ken_ohne','dek_ohne','dek_antenne','hlt_handy_cnc','er_gep_stock','er_vkl_ohne','er_des_ohne','gri_gel','gri_waffel'):
    for q in('fantic','rieju'):
        if A[i]['fits'] and q not in A[i]['fits']:fremd.append((i,q))
S0=lambda v,**k:dict(kerze=v+'krz_stock',luftfilter=v+'luf_stock',kruemmer=v+'krm_stock',auspuff=v+'aus_stock',kupplung=v+'kup_stock',getriebe=v+'get_6',kette=v+'ket_stock',reifen=v+'rei_stock',felgen=v+'fel_stock',gabel=v+'gab_stock',daempfer=v+'dae_stock',bremsen=v+'bre_stock',lenker=v+'len_stock',sitzbank=v+'sit_stock',griffe='gri_stock',fussrasten='fus_stock',tacho=v+'tac_stock',spiegel=v+'spi_stock',verkleidung='er_vkl_ohne',scheinwerfer=v+'lic_stock',ruecklicht='rue_stock',blinker='bli_stock',hupe='hup_stock',kennzeichen=v+'ken_stock',kotfluegel=v+'kot_stock',gepaeck='er_gep_stock',deko='dek_ohne',design=v+'des_eigen',kolben=v+'kol_stock',kurbelwelle=v+'kw_stock',kuehlung=v+'kue_stock',schwinge=v+'schw_stock',armaturen=v+'arm_stock',buegel=v+'bue_stock',motordeckel=v+'mdk_stock',zylinder=v+'zyl_stock',vergaser=v+'ver_stock',**k)
fahr=dict(radstand=1.395,rad_v=.291,rad_h=.304,rad_traeg=.36,sp_hoehe=.57,sp_hinten=.68,fahrer_hoehe=1.15,fahrer_hinten=.55,lenkkopf=24.1,fw_v=.17,fw_h=.15,k_v=7400,k_h=10800,grip=1.24,grip_off=.78,cda=.6,bremse_v=520,bremse_h=250,i_nick=37,i_gier=20,i_roll=16,wendig=1.08,bequem=.95)
bikes={'fantic':{"name":"Fantic Caballero 125","year":2014,"price":6500,"desc":"Zweitakt-Supermoto in Rot, Blau und Weiß. Gedrosselt brav, offen steigt das Vorderrad allein vom Gas.","plus":["Leicht und bremst hart","Offen über 30 PS"],"minus":["Unter 6000 passiert wenig","Offen nicht zugelassen"],
 "daten":{"motor":"Zweitakt-Einzylinder, 125 cm³, wassergekühlt","ps":14.1,"nm":12.1,"vmax":99,"gaenge":6,"gewicht":104,"radstand":1395,"reifen":"100/80-17 und 130/70-17","bauzeit":"2013 bis 2016"},"gross_kmh":99,"geheim":True,
 "base":dict(ccm=124.8,verd=13.0,prim=3.174,gaenge=[2.75,2.067,1.647,1.368,1.19,1.091],ritzel=14,kranz=42,bmep=11.4,n_port=9900,port_lo=.8,port_hi=.36,n_zuend=12000,n_welle=12500,res_n=9600,res_gain=.16,res_w=1800,res_loch=.05,carb=36,kupplung_nm=42,nm_welle=45,kette_nm=1500,kuehl=1.35,leerlauf=1500,schwung=.0055,kr_d=40,kr_l=350,aus_d=40,aus_kl=380,masse=104,**fahr),
 "stock":S0('fa_',drossel='fa_dro_stock',zuendung='fa_zue_stock',membran='fa_mem_stock',ritzel='fa_rit_42'),"start":{"klein":{"parts":{}}},"colors":{"lack":"#F1F1EC","lack2":"#86151F","felge":"#101012","sitz":"#1F6197"}},
'rieju':{"name":"Rieju MRT 125","year":2022,"price":4900,"desc":"Schwarze Supermoto mit goldener Gabel und dickem Topf am Heck. Zieht schon unten sauber und lässt sich spielend leicht werfen.","plus":["Kraft in jeder Drehzahl","Sehr wendig"],"minus":["Obenraus fehlt die Verkleidung","Kleiner Tank"],
 "daten":{"motor":"Viertakt-Einzylinder, 125 cm³, wassergekühlt","ps":15.0,"nm":11.5,"vmax":107,"gaenge":6,"gewicht":120,"radstand":1405,"reifen":"100/80-17 und 130/70-17","bauzeit":"seit 2021"},"antrieb":"viertakt","gross_kmh":108,"geheim":True,
 "base":{**D['bikes']['r125']['base'],**fahr,"masse":120,"radstand":1.405,"kranz":54,"k_v":8000,"k_h":11600,"bremse_v":480,"bremse_h":235,"i_nick":40,"i_gier":21,"i_roll":17,"wendig":1.07,"kuehl":1.35,"cda":.54},
 "stock":S0('rj_',kopf='rj_kpf_stock',zuendung='rj_ecu_stock',ritzel='rj_rit_14',kettenrad='rj_kra_stock'),"start":{"klein":{"parts":{}}},"colors":{"lack":"#0D0D0F","lack2":"#BF8722","felge":"#0B0B0D","sitz":"#131314"}}}
J=lambda x:json.dumps(x,ensure_ascii=False)
Z=roh.split('\n');o=[]
for n,z in enumerate(Z):
    m=re.match(r'\s*\{"id": "([a-z0-9_]+)"',z)
    if m and any(i==m[1] for i,_ in fremd):
        k=z.rstrip().endswith(',');p=json.loads(z.strip().rstrip(','));p['fits']+=[q for i,q in fremd if i==m[1]];z=re.match(r'\s*',z)[0]+J(p)+(','if k else '')
    o.append(z)
i=next(n for n,z in enumerate(o) if re.match(r'\s*"rocks": \{"name"',z));o[i]=o[i].rstrip(',')+',';o[i+1:i+1]=[' "%s": %s%s'%(k,J(v),',' if (k!='rieju' or not o[i+1].strip().startswith('}')) else '') for k,v in bikes.items()]
i=max(n for n,z in enumerate(o) if re.match(r'\s*\{"id": "[a-z]+_',z));o[i]=o[i].rstrip(',')+',';o[i+1:i+1]=[J(p)+(',' if p is not neu[-1] else '') for p in neu]
t='\n'.join(o);json.loads(t);open(F+'.neu','w').write(t);os.replace(F+'.neu',F);print('Teile',len(neu),'gemeinsame',len(fremd),'Summe',len(json.loads(t)['parts']))
