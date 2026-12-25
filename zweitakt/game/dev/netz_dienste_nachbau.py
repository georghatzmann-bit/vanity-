#!/usr/bin/env python3
"""Nachbau der Dienste fuer das Netzlabor: STUN (mehrere Adressen), PeerJS-Vermittler (ws :8001/peerjs), ntfy (http+ws :8002).
   netz_dienste_nachbau.py ADRESSE1,ADRESSE2,... [--ohne=peerjs|ntfy|beide] [--spaet=SEKUNDEN: PeerJS stellt so viel spaeter zu als ntfy] [--traege=SEKUNDEN: STUN antwortet jedem erst so spaet, wie bei langsamem Namensdienst]"""
import asyncio, sys, json, struct, base64, hashlib, time, urllib.parse, random
ADR = sys.argv[1].split(','); OHNE = next((a.split('=')[1] for a in sys.argv if a.startswith('--ohne=')), '')
TRAEGE = float(next((a.split('=')[1] for a in sys.argv if a.startswith('--traege=')), 0)); seit = {}
SPAET = float(next((a.split('=')[1] for a in sys.argv if a.startswith('--spaet=')), 0))
class Stun(asyncio.DatagramProtocol):
    def connection_made(s, t): s.t = t
    def datagram_received(s, d, von):
        if len(d) < 20 or d[0] != 0 or d[1] != 1: return
        if TRAEGE and time.time() - seit.setdefault(von[0], time.time()) < TRAEGE: return
        maske = d[4:20]; port = struct.pack('!H', von[1] ^ 0x2112)
        if ':' in von[0]:
            import socket; r = socket.inet_pton(socket.AF_INET6, von[0].split('%')[0]); a = b'\0\2' + port + bytes(x ^ y for x, y in zip(r, maske))
        else: a = b'\0\1' + port + bytes(int(x) ^ y for x, y in zip(von[0].split('.'), maske))
        s.t.sendto(b'\1\1' + struct.pack('!H', len(a) + 4) + maske + struct.pack('!HH', 0x20, len(a)) + a, von)
async def kopf(r):
    z = (await r.readuntil(b'\r\n\r\n')).decode().split('\r\n'); m, u, _ = z[0].split(' ', 2); return m, u, {k.lower(): v for k, v in (x.split(': ', 1) for x in z[1:] if ': ' in x)}
def rahmen(t, op=1):
    b = t.encode() if isinstance(t, str) else t; n = len(b)
    return bytes([0x80 | op]) + (bytes([n]) if n < 126 else bytes([126]) + struct.pack('!H', n)) + b
async def lies(r):
    a, b = await r.readexactly(2); n = b & 127
    if n == 126: n = struct.unpack('!H', await r.readexactly(2))[0]
    k = await r.readexactly(4) if b & 128 else b'\0' * 4; d = await r.readexactly(n); return a & 15, bytes(x ^ k[i & 3] for i, x in enumerate(d))
def auf(w, h): w.write(('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: %s\r\n\r\n' % base64.b64encode(hashlib.sha1((h['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()).encode())
leute = {}
async def peerjs(r, w):
    ich = None
    try:
        _, u, h = await kopf(r); q = dict(urllib.parse.parse_qsl(u.split('?', 1)[1])); auf(w, h)
        if q['id'] in leute and leute[q['id']][1] == q['token']:
            alt = leute[q['id']][0]; alt.write(rahmen('{"type":"ID-TAKEOVER"}') + rahmen(b'\x03\xe8', 8)); alt.close()
        elif q['id'] in leute: w.write(rahmen('{"type":"ID-TAKEN","payload":{"msg":"ID is taken"}}')); w.close(); return
        ich = q['id']; leute[ich] = (w, q['token']); w.write(rahmen('{"type":"OPEN"}'))
        while True:
            op, d = await lies(r)
            if op == 8: break
            if op == 9: w.write(rahmen(d, 10)); continue
            if op != 1: continue
            m = json.loads(d)
            if m['type'] == 'HEARTBEAT': continue
            try: gut = m['type'] == 'CANDIDATE' and isinstance(m['payload']['candidate']['candidate'], str)          # der echte Dienst legt bei jeder anderen Form auf
            except (KeyError, TypeError): gut = False
            if not gut: w.write(rahmen(b'\x03\xe8', 8)); w.close(); break
            m['src'] = ich; asyncio.get_running_loop().call_later(SPAET, zustellen, m, w)
    except (asyncio.IncompleteReadError, ConnectionError, KeyError): pass
    finally:
        if ich and leute.get(ich, (None,))[0] is w: del leute[ich]
        w.close()
def zustellen(m, zurueck):
    if m.get('dst') in leute: leute[m['dst']][0].write(rahmen(json.dumps(m)))
    else: zurueck.write(rahmen(json.dumps({'type': 'EXPIRE', 'src': m.get('dst'), 'dst': m['src']})))
abo = {}; lager = {}; zahl = {'ntfy': 0}
async def ntfy(r, w):
    try:
        while True:
            m, u, h = await kopf(r); p, _, q = u.partition('?'); q = dict(urllib.parse.parse_qsl(q)); t = p.strip('/').split('/')
            if m == 'POST':
                b = (await r.readexactly(int(h.get('content-length', 0)))).decode(); d = {'id': '%08x' % random.getrandbits(32), 'time': int(time.time()), 'event': 'message', 'topic': t[0], 'message': b}; zahl['ntfy'] += 1
                if h.get('cache') != 'no': lager.setdefault(t[0], []).append(d)
                for x in abo.get(t[0], []): x.write(rahmen(json.dumps(d)))
                a = json.dumps(d).encode(); w.write(b'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n' % len(a) + a); await w.drain(); continue
            auf(w, h); w.write(rahmen(json.dumps({'id': 'x', 'time': int(time.time()), 'event': 'open', 'topic': t[0]}))); abo.setdefault(t[0], []).append(w); l = lager.get(t[0], []); s = q.get('since', '')
            for d in (l[-1:] if s == 'latest' else [x for x in l if x['time'] > time.time() - 30]): w.write(rahmen(json.dumps(d)))
            while True:
                op, d = await lies(r)
                if op == 8: return
                if op == 9: w.write(rahmen(d, 10))
    except (asyncio.IncompleteReadError, ConnectionError): pass
    finally:
        for l in abo.values():
            if w in l: l.remove(w)
        w.close()
async def main():
    lp = asyncio.get_running_loop()
    for a in ADR: await lp.create_datagram_endpoint(Stun, local_addr=(a, 3478))
    if OHNE not in ('peerjs', 'beide'): await asyncio.start_server(peerjs, ADR[0], 8001)
    if OHNE not in ('ntfy', 'beide'): await asyncio.start_server(ntfy, ADR[0], 8002)
    print('bereit', flush=True); await asyncio.Event().wait()
asyncio.run(main())
