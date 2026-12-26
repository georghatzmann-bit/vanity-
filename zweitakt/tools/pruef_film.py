#!/usr/bin/env python3
"""Prueft die Einzelbilder eines Fahrfilms (Kamera hinter dem Moped, Bilder 00000.jpg ...) auf die zwei Kartenfehler aus 0.2.2:
  1. Fahrer/Moped kaputt: ungueltige Bildpunkte, vom Flicken in post.gd verschmiert. Kennzeichen: ein Muster, das sich genau alle 3 Zeilen wiederholt (Bildgroesse 0.67).
     Geeicht: heile Bilder bis 6,8, kaputte ab 17. Grenze 12.
  2. Aussetzer: ein Baum oder Busch fehlt genau ein Bild lang. Geeicht am Film von 0.2.1: Bild 137 (34 Kacheln) und 449 (41). Grenze 20.
Aufruf: python3 -I tools/pruef_film.py ORDNER [ORDNER ...]     Rueckgabe 0 = gut, 1 = Fehler gefunden. Die Bilder sollen 1280x720 sein."""
import glob, os, sys
import numpy as np
from PIL import Image

def muster(p):
    im = np.asarray(Image.open(p).convert('L')).astype(np.float32); h, w = im.shape
    c = im[int(h * .42):int(h * .88), int(w * .42):int(w * .58)]
    q = c[:c.shape[0] // 24 * 24].reshape(-1, 24, c.shape[1]); q = q - q.mean(1, keepdims=True)
    f = np.abs(np.fft.rfft(q * np.hanning(24)[None, :, None], axis=1)); neben = (f[:, 5] + f[:, 6] + f[:, 10] + f[:, 11]) / 4
    return float(1000 * np.mean((f[:, 8] > 25) & (f[:, 8] > 5 * neben)))

def klein(p): return np.asarray(Image.open(p).convert('RGB').resize((320, 180), Image.BOX)).astype(np.float32)

def pruefe(ordner):
    ps = sorted(glob.glob(os.path.join(ordner, '*.jpg'))); nr = [os.path.basename(p)[:-4] for p in ps]
    if len(ps) < 5: print('FEHLER ', ordner, ': zu wenige Bilder'); return 1
    m = [muster(p) for p in ps]; v = [klein(p) for p in ps]; k = [0]
    for i in range(1, len(v) - 1):                       # Kacheln, in denen dieses Bild anders ist als davor UND danach, die beiden aber gleich sind
        x = np.minimum(np.abs(v[i] - v[i - 1]).mean(2), np.abs(v[i] - v[i + 1]).mean(2)) - np.abs(v[i - 1] - v[i + 1]).mean(2)
        k.append(int((x[:172].reshape(43, 4, 80, 4).mean((1, 3)) > 14).sum()))
    k.append(0); s = [k[i] - max(k[max(i - 2, 0):i] + k[i + 1:i + 3] + [0]) for i in range(len(k))]      # nur einzelne Spitzen
    kaputt = [nr[i] for i, x in enumerate(m) if x > 12]; weg = [nr[i] for i, x in enumerate(s) if x > 20]
    print('%s %s: %d Bilder, Muster hoechstens %.1f, groesster Aussetzer %d Kacheln' % ('FEHLER ' if kaputt or weg else 'ok     ', ordner, len(ps), max(m), max(s)))
    if kaputt: print('   Fahrer/Moped kaputt in %d Bildern: %s ...' % (len(kaputt), ', '.join(kaputt[:6])))
    if weg: print('   Aussetzer (ein Bild lang) bei:', ', '.join(weg[:12]))
    return 1 if kaputt or weg else 0

if __name__ == '__main__':
    if len(sys.argv) < 2: sys.exit(__doc__)
    sys.exit(max([pruefe(o) for o in sys.argv[1:]]))
