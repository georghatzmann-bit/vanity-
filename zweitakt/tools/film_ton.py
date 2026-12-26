#!/usr/bin/env python3
"""Holt den Ton aus der AVI-Datei von Godots Filmschreiber (--write-movie) und schneidet ihn auf die Szene zu.
Aufruf: python3 -I tools/film_ton.py ton_0.avi spur_0.json ton_0.wav
Die AVI enthaelt je Durchlauf des Spiels einen Tonblock. In der Spur steht, welcher Durchlauf die Sekunde 0 des Films ist: Damit passt der Ton auf den Takt genau zum Bild."""
import json, struct, sys, wave


def bloecke(pfad):
    """Tonbloecke der AVI der Reihe nach (nur lesen, was gebraucht wird: die Bilder darin werden uebersprungen)"""
    rate = kan = bits = 0; aus = []
    with open(pfad, 'rb') as f:
        gross = f.seek(0, 2); f.seek(12); ende = gross
        while f.tell() + 8 <= ende:
            k, n = struct.unpack('<4sI', f.read(8))
            if k == b'LIST':
                f.read(4); continue                             # hineingehen
            if k == b'strf' and n >= 16:
                d = f.read(n + (n & 1)); form, c, r, _, _, b = struct.unpack('<HHIIHH', d[:16])
                if n < 40 and form in (1, 3, 0xFFFE) and c in (1, 2, 4, 6, 8): rate, kan, bits = r, c, b
                continue
            if k[2:] == b'wb': aus.append((f.tell(), n))
            if k == b'idx1': break
            f.seek(n + (n & 1), 1)
        for o, n in aus:
            f.seek(o); yield rate, kan, bits, f.read(n)


def main():
    avi, spur, ziel = sys.argv[1:4]; s = json.load(open(spur)); erst = int(s['erster_takt']); n = round(s['dauer'] * s['takte']); daten = []; rate = kan = bits = 0
    for i, (rate, kan, bits, d) in enumerate(bloecke(avi)):
        if erst <= i < erst + n: daten.append(d)
    if len(daten) < n: sys.exit('FEHLER: nur %d von %d Tonbloecken' % (len(daten), n))
    roh = b''.join(daten)
    if bits == 32:                                            # Godot schreibt 32 Bit ganzzahlig: auf 16 Bit runden
        import array
        a = array.array('i'); a.frombytes(roh); roh = array.array('h', [max(-32768, min(32767, (x + 32768) >> 16)) for x in a]).tobytes(); bits = 16
    with wave.open(ziel, 'wb') as w: w.setnchannels(kan); w.setsampwidth(bits // 8); w.setframerate(rate); w.writeframes(roh)
    import array
    a = array.array('h'); a.frombytes(roh); print('%s: %.2f s, %d Hz, %d Kanaele, lauteste Stelle %.2f' % (ziel, len(roh) / (rate * kan * bits // 8), rate, kan, max(map(abs, a)) / 32768))


main()
