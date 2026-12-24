#!/usr/bin/env python3
"""Symbol fuer Launcher und Spiel: Kolben mit Zuendfunke, eigener Entwurf.
Schreibt symbol.svg + symbol_klein.svg (Vorlage), assets/symbol.png/.ico und game/assets/ui/icon.png/.ico.
Aufruf: python3 installer/kunst/symbol.py   (braucht Chrome oder Chromium zum Rastern und Pillow)"""
import io, os, shutil, struct, subprocess, sys, tempfile
from PIL import Image
HIER = os.path.dirname(os.path.abspath(__file__)); WURZEL = os.path.dirname(os.path.dirname(HIER))

BLITZ = "M596 128 L424 330 L532 330 L470 470 L668 254 L552 254 Z"

DEFS = '''<defs>
 <linearGradient id="grund" x1="0" y1="0" x2="0.35" y2="1"><stop offset="0" stop-color="#2a303a"/><stop offset=".45" stop-color="#14181e"/><stop offset="1" stop-color="#07090c"/></linearGradient>
 <linearGradient id="kante" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".34"/><stop offset=".4" stop-color="#fff" stop-opacity=".05"/><stop offset="1" stop-color="#fff" stop-opacity=".02"/></linearGradient>
 <linearGradient id="kolben" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#b86a06"/><stop offset=".16" stop-color="#ffb020"/><stop offset=".34" stop-color="#ffe0a0"/><stop offset=".5" stop-color="#ffb020"/><stop offset=".84" stop-color="#e08a0c"/><stop offset="1" stop-color="#7d4503"/></linearGradient>
 <linearGradient id="krone" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff3d6"/><stop offset="1" stop-color="#ffb020"/></linearGradient>
 <radialGradient id="glut" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#ffb020" stop-opacity=".85"/><stop offset=".35" stop-color="#ff8a10" stop-opacity=".34"/><stop offset="1" stop-color="#ff7a00" stop-opacity="0"/></radialGradient>
 <linearGradient id="funke" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset=".55" stop-color="#fff3d6"/><stop offset="1" stop-color="#ffc65a"/></linearGradient>
 <clipPath id="form"><rect x="32" y="32" width="960" height="960" rx="212"/></clipPath>
</defs>'''

def gross():
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{DEFS}
<rect x="32" y="32" width="960" height="960" rx="212" fill="url(#grund)"/><rect x="38" y="38" width="948" height="948" rx="206" fill="none" stroke="url(#kante)" stroke-width="12"/>
<g clip-path="url(#form)"><circle cx="556" cy="300" r="330" fill="url(#glut)"/></g>
<g transform="translate(512 528) skewX(-10) translate(-512 -512)">
 <path d="M272 492 Q272 462 302 456 Q512 414 722 456 Q752 462 752 492 L752 826 Q752 856 722 856 L640 856 Q612 856 604 830 Q584 776 512 776 Q440 776 420 830 Q412 856 384 856 L302 856 Q272 856 272 826 Z" fill="url(#kolben)"/>
 <path d="M272 492 Q272 462 302 456 Q512 414 722 456 Q752 462 752 492 Q512 446 272 492 Z" fill="url(#krone)"/>
 <g fill="#1b1206"><path d="M272 528 Q512 484 752 528 L752 552 Q512 508 272 552 Z"/><path d="M272 588 Q512 544 752 588 L752 612 Q512 568 272 612 Z"/></g>
 <g fill="#fff" opacity=".45"><path d="M272 554 Q512 510 752 554 L752 560 Q512 516 272 560 Z"/><path d="M272 614 Q512 570 752 614 L752 620 Q512 576 272 620 Z"/></g>
 <circle cx="512" cy="690" r="54" fill="#1b1206"/><circle cx="512" cy="690" r="54" fill="none" stroke="#ffe0a0" stroke-opacity=".6" stroke-width="7"/><circle cx="512" cy="690" r="24" fill="#6c7484"/>
</g>
<g transform="translate(0 6)"><path d="{BLITZ}" fill="#ff9d1c" stroke="#ff9d1c" stroke-width="34" stroke-linejoin="round" opacity=".55"/><path d="{BLITZ}" fill="url(#funke)" stroke="#fff6e2" stroke-width="10" stroke-linejoin="round"/></g>
</svg>'''

def klein():
    # unter 40 px zaehlt nur die Silhouette: groesserer Kolben, eine Nut, dicker Funke, kein Glanz
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{DEFS}
<rect x="0" y="0" width="1024" height="1024" rx="216" fill="#12161c"/><rect x="24" y="24" width="976" height="976" rx="194" fill="none" stroke="#fff" stroke-opacity=".16" stroke-width="48"/>
<g transform="translate(512 512) skewX(-8) translate(-512 -512)"><path d="M216 560 Q512 500 808 560 L808 900 L640 900 Q620 800 512 800 Q404 800 384 900 L216 900 Z" fill="#ffb020"/><path d="M216 640 Q512 580 808 640 L808 704 Q512 644 216 704 Z" fill="#12161c"/></g>
<path d="M640 70 L372 322 L528 322 L452 500 L728 230 L574 230 Z" fill="#fff" stroke="#fff" stroke-width="26" stroke-linejoin="round"/></svg>'''

def rastern(svg, ziel, n=1024):
    chrome = next((p for p in (shutil.which("google-chrome"), shutil.which("chromium"), shutil.which("chrome")) if p), None) or sys.exit("Chrome oder Chromium fehlt")
    with tempfile.TemporaryDirectory() as t:
        h = os.path.join(t, "s.html"); open(h, "w").write('<style>*{margin:0;background:transparent}svg{display:block}</style>' + svg)
        subprocess.run([chrome, "--headless=new", "--no-sandbox", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000", f"--window-size={n},{n}", "--screenshot=" + ziel, "file://" + h], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
    return Image.open(ziel).convert("RGBA")

def ico(ziel, bilder):
    # 256 als PNG, alle kleineren als klassische Bitmap: das verstehen auch aeltere Stellen in Windows
    teile = []
    for n, b in sorted(bilder.items()):
        puffer = io.BytesIO(); b.save(puffer, "ICO", sizes=[(n, n)], bitmap_format="png" if n == 256 else "bmp"); r = puffer.getvalue(); teile.append((r[6:18], r[struct.unpack("<I", r[18:22])[0]:]))
    kopf = struct.pack("<HHH", 0, 1, len(teile)); ab = 6 + 16 * len(teile)
    for e, d in teile: kopf += e[:8] + struct.pack("<II", len(d), ab); ab += len(d)
    open(ziel, "wb").write(kopf + b"".join(d for _, d in teile))

if __name__ == "__main__":
    for n, s in (("symbol.svg", gross()), ("symbol_klein.svg", klein())): open(os.path.join(HIER, n), "w").write(s + "\n")
    with tempfile.TemporaryDirectory() as t: g, k = rastern(gross(), t + "/g.png").copy(), rastern(klein(), t + "/k.png").copy()
    stufen = {n: (k if n < 40 else g).resize((n, n), Image.LANCZOS) for n in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)}
    for ordner, name in ((os.path.join(os.path.dirname(HIER), "assets"), "symbol"), (os.path.join(WURZEL, "game", "assets", "ui"), "icon")):
        g.resize((512, 512), Image.LANCZOS).save(os.path.join(ordner, name + ".png"), optimize=True)
        ico(os.path.join(ordner, name + ".ico"), stufen if name == "icon" else {n: b for n, b in stufen.items() if n in (16, 20, 24, 32, 48, 256)})          # im Launcher zaehlt jedes Kilobyte
    print("fertig:", {n: b.size for n, b in stufen.items()})
