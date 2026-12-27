#!/usr/bin/env python3
"""Schlechte Leitung zum Testen: nimmt UDP auf --von an und gibt es an --nach weiter, mit Verzug, Schwanken und Verlust in beide Richtungen.
   python3 -I game/dev/mcd_drossel.py --von=24961 --nach=24951 --ms=150 --schwank=30 --verlust=3 --sek=110
   dazu: ... --script res://dev/test_mcd_netz.gd -- --tor=24961"""
import heapq, random, select, socket, sys, time
A = dict(x.lstrip('-').split('=', 1) for x in sys.argv[1:]); VON, NACH = int(A.get('von', 24961)), int(A.get('nach', 24951))
MS, SW, VL, SEK = float(A.get('ms', 150)) / 1e3, float(A.get('schwank', 30)) / 1e3, float(A.get('verlust', 3)) / 100, float(A.get('sek', 110))
random.seed(7); ein = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); ein.bind(('127.0.0.1', VON)); wer, zurueck, heap = {}, {}, []; n = ges = weg = 0; ende = time.monotonic() + SEK
while time.monotonic() < ende:
    t = time.monotonic(); r, _, _ = select.select([ein] + list(zurueck), [], [], max(0, min(.02, heap[0][0] - t)) if heap else .02); t = time.monotonic()
    for s in r:
        try: d, a = s.recvfrom(65535)
        except OSError: continue
        if s is ein:
            if a not in wer: q = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); q.bind(('127.0.0.1', 0)); wer[a] = q; zurueck[q] = a
            aus, ziel = wer[a], ('127.0.0.1', NACH)
        else: aus, ziel = ein, zurueck[s]
        ges += 1
        if random.random() < VL: weg += 1; continue
        n += 1; heapq.heappush(heap, (t + MS + random.uniform(-SW, SW), n, aus, d, ziel))
    while heap and heap[0][0] <= time.monotonic():
        _, _, aus, d, ziel = heapq.heappop(heap)
        try: aus.sendto(d, ziel)
        except OSError: pass
print('Drossel: %d Pakete, %d verloren (%.1f %%), Verzug %d +- %d ms je Richtung' % (ges, weg, 100 * weg / max(1, ges), MS * 1e3, SW * 1e3))
