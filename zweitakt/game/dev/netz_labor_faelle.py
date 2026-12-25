# Einzelfaelle fuer netz_labor.py --fall=... (laeuft in dessen Namen)
def drin(e): return '%s %s %.2f s %s' % ('drin' if e.get('ok') else 'NEIN', e.get('art', ''), e.get('ms', 0) / 1000, '' if e.get('ok') else (e.get('meld') or [['?']])[-1][0])
def spur(e): return ' > '.join('%d %s' % tuple(x) for x in e.get('proto', []))
def runde(liste, zahl, sek):                      # wartet, bis alle auf der Liste wieder zusammen fahren (jeder sieht so viele, keiner gilt als fehlend)
    t0 = time.time(); s = {}
    while time.time() - t0 < sek:
        s = {n: l[n].tu(b='stand') for n in liste}
        if all(x.get('online') and x.get('da') == zahl for x in s.values()): return time.time() - t0, s
        time.sleep(.2)
    return -1, s
def zeige(was, r): print('%s: %s | %s' % (was, 'nach %.1f s wieder alle zusammen' % r[0] if r[0] >= 0 else 'NEIN, nicht zusammengekommen', ' · '.join('%s sieht %s, Gastgeber %s, %s' % (n, x.get('leute'), x.get('wirt'), x.get('ping')) for n, x in r[1].items())), flush=True)
F = ARG['fall'].split(','); l = alle(namen)
if 'bruecke' in F:                               # streng macht auf, ein Helfer ist dabei, streng2 kommt: geht nur ueber den Helfer (--helfer=fritz: der hat selbst einen gewoehnlichen Router)
    h = ARG.get('helfer', 'offen'); a = l['streng'].tu(b='auf'); time.sleep(1); print(h, ':', drin(l[h].tu(b='mit', code=a['code'])))
    for k in range(int(ARG.get('mal', 1))):
        if k: l['streng2'].tu(b='weg'); time.sleep(2)
        e = l['streng2'].tu(b='mit', code=a['code']); print('streng2:', drin(e), 'Ping', e.get('ping'), 'Leute', e.get('leute'), '|', spur(e), flush=True)
    time.sleep(8); print('nach 8 s:', *['%s sieht %s Ping %s' % (n, s['leute'], s['ping']) for n, s in ((n, l[n].tu(b='stand')) for n in l)], sep='\n   ')
    if 'raus' in ARG: l[h].tu(b='weg'); time.sleep(20); print('Helfer weg, nach 20 s:', l['streng2'].tu(b='stand')['leute'])
if 'vier' in F:                                  # alle gleichzeitig
    w = namen[0]; a = l[w].tu(b='auf'); time.sleep(1); gs = [n for n in namen if n != w]
    for g in gs: l[g].gib(b='mit', code=a['code'])
    for g in gs: print('%-8s' % g, drin(l[g].hol(40)), flush=True)
    time.sleep(3); print('beim Gastgeber:', l[w].tu(b='stand'))
if 'falsch' in F:
    a = l[namen[0]].tu(b='auf'); g = namen[1]; e = l[g].tu(b='mit', code='ABCDEF'); print('Code gibt es nicht:', drin(e), '|', spur(e)); e = l[g].tu(b='da', code=a['code']); print('laeuft die Runde?', e['da'], e['zeit'], 'ms'); l[namen[0]].tu(b='weg'); time.sleep(1); e = l[g].tu(b='mit', code=a['code']); print('Runde zu Ende:', drin(e)); print('rat', e['rat'])
    a = l[namen[0]].tu(b='auf'); time.sleep(.5); os.killpg(l[namen[0]].p.pid, 9); time.sleep(1); e = l[g].tu(b='mit', code=a['code']); print('Gastgeber abgestuerzt:', drin(e), '|', spur(e))
if 'wechsel' in F:                               # der Gastgeber bekommt eine neue Internet-Adresse (Zwangstrennung), danach kommt ein neuer Gast, dann der alte wieder
    w, g = namen[0], namen[1]; a = l[w].tu(b='auf'); time.sleep(1); print('vorher:', drin(l[g].tu(b='mit', code=a['code']))); i = NETZE.index(w) + 1
    ns('R' + w, 'ip addr del 198.51.100.%d/30 dev w0; ip addr add 198.51.100.%d/32 dev w0; ip route replace default via 198.51.100.%d dev w0 onlink' % (4 * i + 2, 200 + i, 4 * i + 1)); ns('netz', 'ip route add 198.51.100.%d/32 dev w%d' % (200 + i, i)); print('Adresse gewechselt', flush=True); time.sleep(5); zeige('neue Adresse beim Gastgeber (5 s danach gefragt)', runde([w, g], 2, 60))
    for k in range(1):
        time.sleep(4); st = l[w].tu(b='stand'); print('  %2d s: Gastgeber sieht %s, Internet %s %s %s' % (4 * k + 4, st['leute'], st['internet'], st['mess'], st['host']), flush=True)
        if len(st['leute']) == 1 and k > 3: break
    for k in range(4):
        e = l[g].tu(b='mit', code=a['code']); print('wieder da:', drin(e), '|', spur(e), flush=True)
        if e.get('ok'): break
        time.sleep(3)
if 'halten' in F:                                # nach langer Pause kommt noch jemand: haelt der Router die Tuer offen?
    w, g = namen[0], namen[1]; ns('R' + w, 'sysctl -qw net.netfilter.nf_conntrack_udp_timeout=20 net.netfilter.nf_conntrack_udp_timeout_stream=20'); a = l[w].tu(b='auf'); time.sleep(int(ARG.get('pause', '70'))); e = l[g].tu(b='mit', code=a['code']); print('nach %s s Pause:' % ARG.get('pause', '70'), drin(e), '|', spur(e))
if 'quote' in F:                                 # --mal=10: jeder bei jedem so oft, Erfolgsquote und Zeit
    for w in (ARG['wirte'].split(',') if 'wirte' in ARG else namen):
        a = l[w].tu(b='auf'); time.sleep(1)
        for g in namen:
            if g == w: continue
            z = []; nein = []
            for k in range(int(ARG.get('mal', 5))): e = l[g].tu(40, b='mit', code=a['code']); (z if e.get('ok') else nein).append(e.get('ms', 0) / 1000); 'laut' in ARG and print('      ', drin(e), spur(e)); l[g].tu(b='weg'); time.sleep(.5)
            print('%-8s bei %-8s %d von %d drin, Mitte %.1f s, laengstens %.1f s%s' % (g, w, len(z), len(z) + len(nein), sorted(z)[len(z) // 2] if z else 0, max(z) if z else 0, ', Absage nach %.1f s' % max(nein) if nein else ''), flush=True)
        l[w].tu(b='weg'); time.sleep(.3)
if 'umzug' in F:                                 # der Gastgeber geht / stuerzt ab: einer der anderen fuehrt die Runde unter demselben Code weiter, der alte kommt mit dem Code wieder dazu
    w = namen[0]; gs = namen[1:]; a = l[w].tu(b='auf'); time.sleep(1)
    for g in gs: print('%-8s' % g, drin(l[g].tu(40, b='mit', code=a['code'])), flush=True)
    zeige('alle da', runde(namen, len(namen), 10)); time.sleep(4); l[w].tu(b='weg'); zeige('Gastgeber geht', runde(gs, len(gs), 40)); time.sleep(2)
    e = l[w].tu(40, b='mit', code=a['code']); print('alter Gastgeber kommt als Gast wieder:', drin(e), spur(e), flush=True); zeige('alle da', runde(namen, len(namen), 15)); time.sleep(6)
    s = {n: l[n].tu(b='stand') for n in namen}; w2 = next((n for n in namen if s[n].get('gastgeber')), namen[1]); os.killpg(l[w2].p.pid, 9); rest = [n for n in namen if n != w2]; zeige('neuer Gastgeber %s stuerzt ab' % w2, runde(rest, len(rest), 60)); del l[w2]
if 'zurueck' in F:                               # beim Gast faellt das Internet kurz aus, dann bekommt sein Router eine neue Adresse
    w, g = namen[0], namen[1]; i = NETZE.index(g) + 1; r = ('C' if g.startswith('cgn') else 'R') + g; a = l[w].tu(b='auf'); time.sleep(1); print('vorher:', drin(l[g].tu(b='mit', code=a['code']))); time.sleep(3)
    for sek in (3, 15): ns(r, 'ip link set w0 down'); time.sleep(sek); ns(r, 'ip link set w0 up; ip route replace default via 198.51.100.%d' % (4 * i + 1)); zeige('Internet beim Gast %d s weg' % sek, runde([w, g], 2, 45)); time.sleep(3)
    ns(r, 'ip addr del 198.51.100.%d/30 dev w0; ip addr add 198.51.100.%d/32 dev w0; ip route replace default via 198.51.100.%d dev w0 onlink; conntrack -F 2>/dev/null || true' % (4 * i + 2, 200 + i, 4 * i + 1)); ns('netz', 'ip route add 198.51.100.%d/32 dev w%d' % (200 + i, i)); time.sleep(5); zeige('neue Adresse beim Gast (5 s danach gefragt)', runde([w, g], 2, 60))
for r in l.values(): r.gib(b='aus')
time.sleep(1.5)
