#!/usr/bin/env python3
"""NETZLABOR: stellt Heimnetze nach (Linux-Namensraeume zt_*, iptables, eigener STUN- und Treffpunkt-Nachbau) und laesst jeden bei jedem mitfahren. Nur als root unter Linux.
   python3 dev/netz_labor.py [--nur=fritz,cgn] [--wirte=fritz] [--laufzeit=15] [--verlust=0] [--ohne=peerjs|ntfy|beide] [--traege=1.5] [--fall=bruecke,vier,wechsel,...] [--aus=ergebnis.json] [--warm]
   Laufzeit = Millisekunden je Richtung. Raeumt am Ende auf; bricht es ab: python3 dev/netz_labor.py --raeumen
   Netze: offen (alles kommt herein) · fritz (gleiche Nummer fuer alle Ziele, nur bekannte Absender) · fritz6 (dazu IPv6 mit Firewall) · streng (neue Nummer je Ziel) · streng6 · cgn (zwei Router hintereinander, wie DS-Lite) · cgn6 · sperre (UDP ganz zu) · haus (hinter demselben Router wie fritz)
   zaehl, zaehl2, bereich, bereich2: strenge Router, deren Nummern man vorhersagen kann (dev/netz_router.py), --rausch=20 = so viel verbraucht der Rest des Haushalts nebenher
   --freigabe=streng2,...: diese Router machen Freigaben auf Zuruf (UPnP, dev/netz_igd.py), das Spiel darf sie benutzen
   --waechter: auf jedem Rechner laesst eine Firewall nur Antworten herein, wie Windows, wenn im Fenster niemand "Zugriff zulassen" gedrueckt hat"""
import subprocess as sp, os, sys, json, time, tempfile, struct, fcntl, heapq, random, select, signal
ARG = {k: v for k, _, v in (a.lstrip('-').partition('=') for a in sys.argv[1:])}
GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); LAB = ARG.get('ordner') or tempfile.mkdtemp(prefix='zt_labor_')
V6 = os.path.exists('/proc/net/if_inet6')          # manche Rechner starten ohne IPv6, dann fallen fritz6, streng6 und cgn6 weg
NETZE = ['offen', 'fritz', 'fritz6', 'streng', 'streng6', 'cgn', 'cgn6', 'sperre', 'haus', 'streng2', 'zaehl', 'zaehl2', 'bereich', 'bereich2']
def sh(c, ruhig=False):
    r = sp.run(c, shell=True, capture_output=True, text=True)
    if r.returncode and not ruhig: print('FEHLER', c, r.stderr.strip()); raise SystemExit(1)
    return r.stdout
def ns(n, c):
    if not V6: c = ';'.join(x for x in c.split(';') if 'ip6tables' not in x and 'ip -6' not in x and not ('addr add' in x and ' f' in x and '::' in x))
    return sh('ip netns exec zt_%s sh -c %s' % (n, "'" + c.replace("'", "'\\''") + "'"))
def raeumen():
    for z in sh('ip netns list', True).split('\n'):
        n = z.split(' ')[0]
        if n.startswith('zt_'): sh('ip netns pids %s | xargs -r kill -9' % n, True); sh('ip netns del ' + n, True)
def neu(n): sh('ip netns add zt_' + n); ns(n, 'ip link set lo up; sysctl -qw net.ipv4.ip_forward=1 net.ipv4.conf.all.rp_filter=0 net.ipv4.conf.default.rp_filter=0' + (' net.ipv6.conf.all.forwarding=1 net.ipv6.conf.all.accept_dad=0 net.ipv6.conf.default.accept_dad=0' if V6 else ''))
def kabel(a, ia, adra, b, ib, adrb):
    sh('ip link add %s netns zt_%s type veth peer name %s netns zt_%s' % (ia, a, ib, b))
    for n, i, adr in ((a, ia, adra), (b, ib, adrb)): ns(n, '; '.join('ip addr add %s dev %s%s' % (x, i, ' nodad' if ':' in x else '') for x in adr if V6 or ':' not in x) + ('; ' if adr else '') + 'ip link set %s up' % i)
def router(n, wan, lan, art):
    ns(n, 'iptables -P FORWARD DROP; iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT; iptables -A INPUT -i %s -p udp -m conntrack --ctstate NEW -j DROP; ip6tables -P FORWARD DROP; ip6tables -A FORWARD -p icmpv6 -j ACCEPT; ip6tables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT' % wan)
    if art == 'sperre': ns(n, 'iptables -I FORWARD 1 -p udp -j DROP')
    ns(n, 'iptables -A FORWARD -i %s -j ACCEPT; ip6tables -A FORWARD -i %s -j ACCEPT; iptables -t nat -A POSTROUTING -o %s -j MASQUERADE%s' % (lan, lan, wan, ' --random-fully' if art.startswith('streng') else ''))
haus = {}
def eigen(i, art, wan):                             # Router als eigenes Programm statt iptables
    r = 'R' + art; w = 'w%d' % i; oeff = '198.51.100.%d' % (4 * i + 2); gw = '198.51.100.%d' % (4 * i + 1); lan = 170 + i; ext = '203.0.114.%d' % i; neu(r); neu(art); wan.append(w)
    kabel('netz', w, [gw + '/30'], r, 'w0', [oeff + '/30']); ns('netz', 'ip route add %s/32 via %s' % (ext, oeff)); kabel(r, 'l0', ['192.168.%d.1/24' % lan], art, 'e0', ['192.168.%d.2/24' % lan]); ns(art, 'ip route add default via 192.168.%d.1' % lan)
    ns(r, 'ip route add default via %s; ip tuntap add dev n0 mode tun; ip link set n0 up; ip route add default dev n0 table 100; ip rule add iif l0 lookup 100; ip route add %s/32 dev n0' % (gw, ext)); haus[art] = '192.168.%d.2' % lan
    p = sp.Popen(['ip', 'netns', 'exec', 'zt_' + r, sys.executable, GAME + '/dev/netz_router.py', 'n0', ext, {'bereich2': 'bereich'}.get(art, art), ARG.get('rausch', '0')], stdout=sp.PIPE, text=True); p.stdout.readline(); proz.append(p)
proz = []
def bau(namen):
    neu('netz'); neu('dienst'); kabel('netz', 'd0', ['203.0.113.254/24', '2001:db8:ffff::fe/64'], 'dienst', 'e0', ['203.0.113.1/24', '203.0.113.2/24', '203.0.113.3/24', '2001:db8:ffff::1/64']); ns('dienst', 'ip route add default via 203.0.113.254; ip -6 route add default via 2001:db8:ffff::fe')
    wan = ['d0']
    for i, art in enumerate(NETZE, 1):
        if art not in namen: continue
        if art == 'haus': neu('haus'); kabel('Rfritz', 'l1', [], 'haus', 'e0', ['192.168.172.3/24']); ns('Rfritz', 'ip link add br0 type bridge; ip addr flush dev l0; ip link set l0 master br0; ip link set l1 master br0; ip addr add 192.168.172.1/24 dev br0; ip link set br0 up; iptables -A FORWARD -i br0 -j ACCEPT'); ns('haus', 'ip route add default via 192.168.172.1'); haus[art] = '192.168.172.3'; continue
        if art[:5] in ('zaehl', 'berei'): eigen(i, art, wan); continue
        r = 'R' + art; w = 'w%d' % i; oeff = '198.51.100.%d' % (4 * i + 2); gw = '198.51.100.%d' % (4 * i + 1); lan = 170 + i; neu(r); neu(art); v6 = art.endswith('6'); wan.append(w)
        if art.startswith('cgn'):
            c = 'C' + art; neu(c); kabel('netz', w, [gw + '/30'], c, 'w0', [oeff + '/30']); kabel(c, 'l0', ['100.64.%d.1/30' % i], r, 'w0', ['100.64.%d.2/30' % i]); ns(c, 'ip route add default via ' + gw); ns(r, 'ip route add default via 100.64.%d.1' % i); router(c, 'w0', 'l0', 'fritz')
            if v6: ns('netz', 'ip addr add fd00:%d::1/64 dev %s nodad; ip -6 route add 2001:db8:%d::/64 via fd00:%d::2' % (i, w, i, i)); ns(c, 'ip addr add fd00:%d::2/64 dev w0 nodad; ip addr add fd01:%d::1/64 dev l0 nodad; ip -6 route add default via fd00:%d::1; ip -6 route add 2001:db8:%d::/64 via fd01:%d::2; ip6tables -P FORWARD ACCEPT' % (i, i, i, i, i)); ns(r, 'ip addr add fd01:%d::2/64 dev w0 nodad; ip -6 route add default via fd01:%d::1' % (i, i))
        else:
            kabel('netz', w, [gw + '/30'], r, 'w0', [oeff + '/30']); ns(r, 'ip route add default via ' + gw)
            if v6: ns('netz', 'ip addr add fd00:%d::1/64 dev %s nodad; ip -6 route add 2001:db8:%d::/64 via fd00:%d::2' % (i, w, i, i)); ns(r, 'ip addr add fd00:%d::2/64 dev w0 nodad; ip -6 route add default via fd00:%d::1' % (i, i))
        kabel(r, 'l0', ['192.168.%d.1/24' % lan] + (['2001:db8:%d::1/64' % i] if v6 else []), art, 'e0', ['192.168.%d.2/24' % lan] + (['2001:db8:%d::2/64' % i] if v6 else [])); ns(art, 'ip route add default via 192.168.%d.1' % lan + ('; ip -6 route add default via 2001:db8:%d::1' % i if v6 else '')); router(r, 'w0', 'l0', art); haus[art] = '192.168.%d.2' % lan
        if art == 'offen': ns(r, 'iptables -t nat -A PREROUTING -i w0 -p udp --dport 1024:65535 -j DNAT --to-destination 192.168.%d.2; iptables -A FORWARD -i w0 -p udp -j ACCEPT' % lan)
    ns('netz', 'ip tuntap add dev t0 mode tun; ip link set t0 up; ip route add default dev t0 table 100; ip -6 route add default dev t0 table 100; ' + '; '.join('ip rule add iif %s lookup 100; ip -6 rule add iif %s lookup 100' % (w, w) for w in wan))
LEITUNG = r'''
import os,fcntl,struct,heapq,time,random,select,sys
f=os.open('/dev/net/tun',os.O_RDWR|os.O_NONBLOCK); fcntl.ioctl(f,0x400454ca,struct.pack('16sH',b't0',0x1001)); lz=float(sys.argv[1])/1000; v=float(sys.argv[2])/100; sch=float(sys.argv[3])/1000; h=[]; n=0
print('bereit',flush=True)
while True:
    t=time.monotonic(); r,_,_=select.select([f],[],[],max(0,h[0][0]-t) if h else 1)
    if r:
        for _ in range(200):
            try: p=os.read(f,4096)
            except BlockingIOError: break
            if v and random.random()<v: continue
            n+=1; heapq.heappush(h,(time.monotonic()+lz+random.random()*sch,n,p))
    t=time.monotonic()
    while h and h[0][0]<=t:
        try: os.write(f,heapq.heappop(h)[2])
        except OSError: pass
'''
def dienste():
    p = sp.Popen(['ip', 'netns', 'exec', 'zt_netz', sys.executable, '-c', LEITUNG, ARG.get('laufzeit', '15'), ARG.get('verlust', '0'), ARG.get('schwank', '2')], stdout=sp.PIPE, text=True); p.stdout.readline(); proz.append(p)
    p = sp.Popen(['ip', 'netns', 'exec', 'zt_dienst', sys.executable, GAME + '/dev/netz_dienste_nachbau.py', '203.0.113.1,203.0.113.2,203.0.113.3' + (',2001:db8:ffff::1' if V6 else '')] + ['--%s=%s' % (x, ARG[x]) for x in ('ohne', 'traege', 'spaet') if x in ARG], stdout=sp.PIPE, text=True); p.stdout.readline(); proz.append(p)
class Rechner:
    def __init__(s, n, netz=None, fps=60):
        s.n = n; s.netz = netz or n; d = LAB + '/daten_' + n; u = d + '/godot/app_userdata/ZWEITAKT- HEIMSHEIM'; os.makedirs(u, exist_ok=True)
        json.dump({'treff': [{'art': 'peerjs', 'url': 'ws://203.0.113.1:8001/peerjs', 'schluessel': 'peerjs'}, {'art': 'ntfy', 'url': 'http://203.0.113.1:8002'}], 'stun': ['203.0.113.1:3478', '203.0.113.2:3478', '203.0.113.3:3478', '[2001:db8:ffff::1]:3478']}, open(u + '/netz_dienste.json', 'w'))
        s.log = open(LAB + '/%s.log' % n, 'w'); s.p = sp.Popen(['ip', 'netns', 'exec', 'zt_' + s.netz, 'nice', '-n', '9', 'godot', '--headless', '--path', GAME, '--script', 'res://dev/test_weg.gd', '--', '--name=' + n, '--ordner=' + LAB] + (['--freigabe'] if n in ARG.get('freigabe', '').split(',') else []) + ['--fps=%d' % fps], stdout=s.log, stderr=s.log, env=dict(os.environ, XDG_DATA_HOME=d), start_new_session=True); proz.append(s.p)
    def hol(s, sek=30):
        a = LAB + '/%s.antwort' % s.n; bis = time.time() + sek
        while time.time() < bis:
            if os.path.exists(a): d = json.load(open(a)); os.remove(a); return d
            time.sleep(.02)
        return {'fehler': 'keine Antwort'}
    def gib(s, **d): open(LAB + '/%s.tmp' % s.n, 'w').write(json.dumps(d)); os.rename(LAB + '/%s.tmp' % s.n, LAB + '/%s.befehl' % s.n)
    def tu(s, sek=30, **d): s.gib(**d); return s.hol(sek)
def alle(namen):
    if 'waechter' in ARG:
        for n in namen: ns(n, 'iptables -A INPUT -i lo -j ACCEPT; iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT; iptables -P INPUT DROP')
    l = {n: Rechner(n) for n in namen}
    for r in l.values(): r.hol(60)
    return l
def tafel(l, wirte):
    erg = []
    for w in wirte:
        a = l[w].tu(b='auf'); time.sleep(1.2); st = l[w].tu(b='stand'); print('\n== Gastgeber %-8s Code %s, aufgemacht in %.2f s, Router "%s", Internet "%s" %s' % (w, a.get('code'), a.get('zeit', 0) / 1000, st.get('router'), st.get('internet'), st.get('grund')), flush=True)
        for g in l:
            if g == w: continue
            if 'warm' in ARG: l[g].tu(b='warm', code=a['code'])
            e = l[g].tu(40, b='mit', code=a['code']); weg = (e.get('proto') or [[0, '']])[-1]; s = e.get('ms', 0) / 1000; erg.append({'wirt': w, 'gast': g, 'ok': e.get('ok'), 'art': e.get('art'), 'sek': round(s, 2), 'satz': '' if e.get('ok') else (e.get('meld') or [['?']])[-1][0], 'ping': e.get('ping')})
            if 'laut' in ARG: print(e, flush=True)
            print('   %-8s %-5s %-8s %5.2f s  %s' % (g, 'drin' if e.get('ok') else 'NEIN', e.get('art') or '', s, ('Ping %s' % e.get('ping')) if e.get('ok') else erg[-1]['satz'] + ' | ' + ' > '.join('%d %s' % tuple(x) for x in e.get('proto', []))), flush=True); l[g].tu(b='weg')
        l[w].tu(b='weg'); time.sleep(.3)
    return erg
def zeig(erg):
    ws = list(dict.fromkeys(e['wirt'] for e in erg)); gs = list(dict.fromkeys(e['gast'] for e in erg)); gs = [n for n in NETZE if n in gs]; print('\nGastgeber \\ Gast'.ljust(18) + ''.join(g.ljust(14) for g in gs))
    for w in ws: print(w.ljust(17) + ''.join((lambda e: ('-' if not e else ('%s %.1f s' % (e['art'], e['sek']) if e['ok'] else 'nein %.1f s' % e['sek'])))(next((e for e in erg if e['wirt'] == w and e['gast'] == g), None)).ljust(14) for g in gs))
def ende(*_):
    for p in proz:
        try: os.killpg(p.pid, signal.SIGKILL) if p.args[-1].startswith('--fps') else p.kill()
        except Exception: pass
    raeumen()
if __name__ == '__main__':
    raeumen()
    if 'raeumen' in ARG: raise SystemExit
    try:
        namen = ARG['nur'].split(',') if 'nur' in ARG else [n for n in NETZE[:9] if V6 or not n.endswith('6')]
        bau(namen + (['fritz'] if 'haus' in namen and 'fritz' not in namen else [])); dienste()
        # eigene Internet-Adresse fuer die Freigaben: 198.51.100.x haelt die UPnP-Bibliothek fuer eine Uebungsadresse und lehnt sie ab
        for n in filter(None, ARG.get('freigabe', '').split(',')):
            i = NETZE.index(n) + 1; ext = '203.0.114.%d' % (100 + i); ns(n, 'ip route add 239.0.0.0/8 dev e0'); ns('R' + n, 'ip addr add %s/32 dev w0' % ext); ns('netz', 'ip route add %s/32 via 198.51.100.%d' % (ext, 4 * i + 2)); p = sp.Popen(['ip', 'netns', 'exec', 'zt_R' + n, sys.executable, GAME + '/dev/netz_igd.py', '192.168.%d.1' % (170 + i), ext], stdout=open(LAB + '/igd_%s.txt' % n, 'w')); proz.append(p); time.sleep(.5)
        if 'fall' in ARG: exec(open(GAME + '/dev/netz_labor_faelle.py').read())
        else:
            l = alle(namen); erg = tafel(l, ARG['wirte'].split(',') if 'wirte' in ARG else namen); zeig(erg)
            if 'aus' in ARG: json.dump(erg, open(ARG['aus'], 'w'), ensure_ascii=False)
            for r in l.values(): r.gib(b='aus')
            time.sleep(1.5)
    finally: ende()
