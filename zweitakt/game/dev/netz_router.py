#!/usr/bin/env python3
"""Nachbau eines strengen Routers fuers Netzlabor: Jedes Ziel bekommt eine neue Nummer, nur dieses Ziel darf antworten. Laeuft im Namensraum des Routers an einem tun-Geraet.
   netz_router.py GERAET AUSSENADRESSE ART [RAUSCH]   ART: zaehl = zaehlt hoch · zaehl2 = in Zweierschritten hinunter · bereich = kreuz und quer in 1024 Nummern. RAUSCH = so viele Nummern je Sekunde verbraucht der Rest des Haushalts"""
import os, sys, fcntl, struct, socket, time, random, select
ger, aussen, art = sys.argv[1:4]; rausch = float(sys.argv[4]) if len(sys.argv) > 4 else 0
f = os.open('/dev/net/tun', os.O_RDWR | os.O_NONBLOCK); fcntl.ioctl(f, 0x400454ca, struct.pack('16sH', ger.encode(), 0x1001)); EXT = socket.inet_aton(aussen)
hin, her = {}, {}; zahl = random.randint(20000, 50000); rest = 0.0; alt = time.monotonic(); unten = random.randint(20, 50) * 1024
print('bereit', flush=True)
def summe(b, o, alt_, neu):                       # Pruefsumme anpassen, ohne alles neu zu rechnen
    s = (~struct.unpack_from('!H', b, o)[0]) & 0xffff
    for i in range(0, len(alt_), 2): s += ((~struct.unpack_from('!H', alt_, i)[0]) & 0xffff) + struct.unpack_from('!H', neu, i)[0]
    while s >> 16: s = (s & 0xffff) + (s >> 16)
    struct.pack_into('!H', b, o, (~s) & 0xffff)
def neu(proto, fern, fport):
    global zahl
    if art == 'bereich':
        for _ in range(4000):
            p = unten + random.randrange(1024)
            if (proto, p) not in belegt: break
        else:                                     # alles belegt: die aelteste fliegt
            k = min((k for k in hin if k[0] == proto), key=lambda k: hin[k][1]); weg(k); p = [x for x in range(unten, unten + 1024) if (proto, x) not in belegt][0]
        return p
    zahl += {'zaehl': 1, 'zaehl2': -2}[art]
    if not 2000 < zahl < 65000: zahl = 40000
    return zahl
belegt = {}
def weg(k): p = hin.pop(k)[0]; her.pop((k[0], p, k[3], k[4]), None); belegt.pop((k[0], p), None)
while True:
    select.select([f], [], [], .2); t = time.monotonic(); rest += (t - alt) * rausch; alt = t
    while rest >= 1: rest -= 1; art != 'bereich' and neu(17, None, 0)
    for _ in range(300):
        try: b = bytearray(os.read(f, 4096))
        except BlockingIOError: break
        if b[0] >> 4 != 4 or b[9] not in (6, 17): continue
        h = (b[0] & 15) * 4; proto = b[9]; src, dst = bytes(b[12:16]), bytes(b[16:20]); sp, dp = struct.unpack_from('!HH', b, h); cs = h + (6 if proto == 17 else 16)
        if dst == EXT:
            k = her.get((proto, dp, src, sp))
            if not k: continue
            hin[k][1] = t; na, np_, ao, po = k[1], k[2], 16, h + 2
        else:
            k = (proto, src, sp, dst, dp)
            if k in hin and proto == 17 and t - hin[k][1] > 60: weg(k)
            if k not in hin: p = neu(proto, dst, dp); hin[k] = [p, t]; her[(proto, p, dst, dp)] = k; belegt[(proto, p)] = 1
            hin[k][1] = t; na, np_, ao, po = EXT, hin[k][0], 12, h
        aa, ap = bytes(b[ao:ao + 4]), bytes(b[po:po + 2]); npb = struct.pack('!H', np_); b[ao:ao + 4] = na; b[po:po + 2] = npb; summe(b, 10, aa, na)
        if proto == 6 or struct.unpack_from('!H', b, cs)[0]: summe(b, cs, aa + ap, na + npb)
        try: os.write(f, b)
        except OSError: pass
