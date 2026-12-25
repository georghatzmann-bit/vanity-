# Einzelfaelle fuer netz_labor.py --fall=... (laeuft in dessen Namen)
def drin(e): return '%s %s %.2f s %s' % ('drin' if e.get('ok') else 'NEIN', e.get('art', ''), e.get('ms', 0) / 1000, '' if e.get('ok') else (e.get('meld') or [['?']])[-1][0])
def spur(e): return ' > '.join('%d %s' % tuple(x) for x in e.get('proto', []))
def runde(liste, zahl, sek):                      # STRENG: wartet, bis alle auf der Liste wirklich in EINER Runde sind (jeder sieht so viele ohne "gleich wieder da", alle nennen denselben Gastgeber, genau einer ist es), zweimal hintereinander
    t0 = time.time(); s = {}; gut = 0
    while time.time() - t0 < sek:
        s = {n: l[n].tu(b='stand') for n in liste}
        if all(x.get('online') and x.get('da') == zahl for x in s.values()) and len({x.get('wirt') for x in s.values()}) == 1 and sum(bool(x.get('gastgeber')) for x in s.values()) == 1:
            gut += 1
            if gut > 1: return time.time() - t0, s
        else: gut = 0
        time.sleep(.2)
    return -1, s
def verlauf(liste):                               # was ist beim Wechsel passiert? (Zeit = vor wie vielen Sekunden)
    for n in liste: x = l[n].tu(b='stand'); print('      %-7s Dienste %s, ntfy heute %s: %s | %s' % (n, x.get('dienste'), x.get('ntfy'), ' > '.join('-%.1f %s' % (q[0] / 1000, q[1]) for q in (x.get('umzug') or [])[-14:]), spur({'proto': (x.get('host') or [])[-6:]})), flush=True)
def netz(n, an): i = NETZE.index(n) + 1; r = ('C' if n.startswith('cgn') else 'R') + n; ns(r, 'ip link set w0 up; ip route replace default via 198.51.100.%d' % (4 * i + 1) if an else 'ip link set w0 down')
def zeige(was, r): print('%s: %s | %s' % (was, 'nach %.1f s wieder alle zusammen' % r[0] if r[0] >= 0 else 'NEIN, nicht zusammengekommen', ' · '.join('%s sieht %s, Gastgeber %s, %s' % (n, x.get('leute'), x.get('wirt'), x.get('ping')) for n, x in r[1].items())), flush=True)
F = ARG['fall'].split(','); l = alle(namen)
if 'bruecke' in F:                               # streng macht auf, ein Helfer ist dabei, streng2 kommt: geht nur ueber den Helfer (--helfer=fritz: der hat selbst einen gewoehnlichen Router)
    h = ARG.get('helfer', 'offen'); a = l['streng'].tu(b='auf'); time.sleep(1); print(h, ':', drin(l[h].tu(b='mit', code=a['code'])))
    for k in range(int(ARG.get('mal', 1))):
        if k: l['streng2'].tu(b='weg'); time.sleep(2)
        e = l['streng2'].tu(b='mit', code=a['code']); print('streng2:', drin(e), 'Ping', e.get('ping'), 'Leute', e.get('leute'), '|', spur(e), flush=True)
    time.sleep(8); print('nach 8 s:', *['%s sieht %s Ping %s' % (n, s['leute'], s['ping']) for n, s in ((n, l[n].tu(b='stand')) for n in l)], sep='\n   ')
    if 'raus' in ARG: l[h].tu(b='weg'); time.sleep(20); print('Helfer weg, nach 20 s:', l['streng2'].tu(b='stand')['leute'])
if 'verbraucht' in ARG:                          # --verbraucht[=fritz,cgn]: diese Rechner haben ihre Nachrichten fuer heute schon aufgebraucht (ntfy), zu jedem Fall dazu
    for n in (ARG['verbraucht'].split(',') if ARG['verbraucht'] not in ('', '1', True) else namen): l[n].tu(b='verbraucht')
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
def auswerten(was, z): g = sorted(x for x in z if x >= 0); print('ERGEBNIS %s: %d von %d wieder in einer Runde, Mitte %.1f s, laengstens %.1f s' % (was, len(g), len(z), g[len(g) // 2] if g else 0, g[-1] if g else 0), flush=True)
if 'geht' in F:                                  # --mal=10 [--sturz]: der Gastgeber geht (oder sein Spiel haengt), jedes Mal eine frische Runde
    w = namen[0]; rest = namen[1:]; z = []
    for k in range(int(ARG.get('mal', '10'))):
        a = l[w].tu(b='auf'); time.sleep(1)
        for n in rest: e = l[n].tu(40, b='mit', code=a['code']); e.get('ok') or print('  ', n, drin(e))
        runde(namen, len(namen), 10); time.sleep(4); t = time.time(); os.kill(l[w].p.pid, 19) if 'sturz' in ARG else l[w].tu(b='weg'); r = runde(rest, len(rest), int(ARG.get('warte', '45'))); z.append(time.time() - t if r[0] >= 0 else -1); print('%d. %s' % (k + 1, 'nach %.1f s alle zusammen' % z[-1] if r[0] >= 0 else 'GETEILT ' + ', '.join('%s bei Nr %s%s' % (n, x.get('wirt'), ' (ist es)' if x.get('gastgeber') else '') for n, x in r[1].items())), flush=True)
        if r[0] < 0 or 'laut' in ARG: verlauf(rest)
        if 'sturz' in ARG:                         # der alte wacht wieder auf: es darf trotzdem nur eine Runde geben
            os.kill(l[w].p.pid, 18); r = runde(namen, len(namen), int(ARG.get('warte', '45'))); print('   der alte wacht auf: %s' % ('nach %.1f s alle zusammen' % r[0] if r[0] >= 0 else 'GETEILT'), flush=True); r[0] < 0 and (z.__setitem__(-1, -1), verlauf(namen))
        for n in namen[::-1]: l[n].tu(b='weg')
        time.sleep(1.5)
    auswerten('Gastgeber %s' % ('haengt' if 'sturz' in ARG else 'geht'), z)
if 'wirtweg' in F or 'gastweg' in F:             # --pausen=20,20,8: das Internet des Gastgebers (oder des ersten Gastes) faellt aus und kommt wieder
    w = namen[0] if 'wirtweg' in F else namen[1]; z = []
    for sek in [int(x) for x in ARG.get('pausen', '20,20,20,8').split(',')]:
        a = l[namen[0]].tu(b='auf'); time.sleep(1)
        for n in namen[1:]: e = l[n].tu(40, b='mit', code=a['code']); e.get('ok') or print('  ', n, drin(e))
        time.sleep(4); netz(w, False); time.sleep(sek); m = {n: (lambda x: '%s%s' % (x.get('wirt'), '*' if x.get('gastgeber') else ''))(l[n].tu(b='stand')) for n in namen}; netz(w, True); r = runde(namen, len(namen), int(ARG.get('warte', '45'))); z.append(r[0]); print('%s %d s ohne Internet (Gastgeber waehrenddessen %s): %s' % (w, sek, m, 'nach %.1f s alle zusammen' % r[0] if r[0] >= 0 else 'GETEILT ' + ', '.join('%s bei Nr %s%s' % (n, x.get('wirt'), ' (ist es)' if x.get('gastgeber') else '') for n, x in r[1].items())), flush=True)
        if r[0] < 0 or 'laut' in ARG: verlauf(namen)
        for n in namen[::-1]: l[n].tu(b='weg')
        time.sleep(1.5)
    auswerten('Internet weg bei ' + w, z)
if 'iso' in F or 'gleich' in F:                  # zwei, die von aussen dieselbe Adresse haben und sich doch nicht direkt erreichen: iso = Gastnetz (--nur=fritz,haus,offen), gleich = zwei Haushalte hinter demselben Anbieter-Router (--nur=cgn,fritz)
    if 'iso' in F: ns('Rfritz', 'bridge link set dev l0 isolated on; bridge link set dev l1 isolated on'); w, g, h = 'fritz', 'haus', 'offen'
    else:
        neu('Rzwei'); neu('zwei'); kabel('Ccgn', 'l9', ['100.64.60.1/30'], 'Rzwei', 'w0', ['100.64.60.2/30']); ns('Rzwei', 'ip route add default via 100.64.60.1'); ns('Ccgn', 'iptables -A FORWARD -i l9 -j ACCEPT'); kabel('Rzwei', 'l0', ['192.168.240.1/24'], 'zwei', 'e0', ['192.168.240.2/24']); ns('zwei', 'ip route add default via 192.168.240.1'); router('Rzwei', 'w0', 'l0', 'fritz'); l['zwei'] = Rechner('zwei'); l['zwei'].hol(60); w, g, h = 'cgn', 'zwei', 'fritz'
    for x, y in ((w, g), (g, w)): a = l[x].tu(b='auf'); time.sleep(1); e = l[y].tu(40, b='mit', code=a['code']); time.sleep(.5); print('%s bei %s: %s | %s | Rat %s | beim Gastgeber: %s' % (y, x, drin(e), spur(e), e.get('rat'), l[x].tu(b='stand').get('status'))); l[y].tu(b='weg'); l[x].tu(b='weg'); time.sleep(.5)
    a = l[w].tu(b='auf'); time.sleep(1); print(h, drin(l[h].tu(40, b='mit', code=a['code']))); time.sleep(1); print('mit Drittem dabei:', drin(l[g].tu(40, b='mit', code=a['code']))); l[g].tu(b='weg'); l[h].tu(b='weg'); l[w].tu(b='weg'); time.sleep(.5)
    a = l[h].tu(b='auf'); time.sleep(1); print('der Dritte macht auf:', drin(l[g].tu(40, b='mit', code=a['code'])), '·', drin(l[w].tu(40, b='mit', code=a['code'])))
for r in l.values(): r.gib(b='aus')
time.sleep(1.5)
