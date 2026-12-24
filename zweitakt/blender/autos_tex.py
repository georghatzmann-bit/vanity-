"""Bilder fuer Fahrzeuge: Kennzeichen-Atlas (6 x 15), Folien-Atlas (Streife, Bus, Planen, Anzeigen). Alle Texte frei erfunden."""
import numpy as np, random, math, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
ZIEL = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../game/assets/models/autos/')
HIER = os.path.dirname(os.path.abspath(__file__)); DIN = next((p for p in (os.path.join(HIER, '../game/assets/ui/fonts/BarlowSemiCondensed-Medium.ttf'), os.path.join(HIER, '../game/assets/fonts/BarlowSemiCondensed-Medium.ttf'), os.path.join(HIER, 'autos_schrift.ttf')) if os.path.exists(p)), '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'); FETT = '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'; INT = '/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf'; INK = '/usr/share/fonts/opentype/inter/Inter-ExtraBoldItalic.otf'
def F(p, n): return ImageFont.truetype(p, n)
def text_in(im, s, font, box, col, strich=0, stauch=1.0):
    """Text auf Kasten (x0, y0, x1, y1) gezogen"""
    f = F(font, 200); b = f.getbbox(s, stroke_width=strich); t = Image.new('L', (b[2] - b[0], b[3] - b[1]), 0); ImageDraw.Draw(t).text((-b[0], -b[1]), s, font=f, fill=255, stroke_width=strich); w, h = int(box[2] - box[0]), int(box[3] - box[1]); t = t.resize((w, h), Image.LANCZOS); im.paste(Image.new('RGB', (w, h), col), (int(box[0]), int(box[1])), t)
def text_mitte(im, s, font, cx, cy, h, col, breit=1.0):
    f = F(font, 200); b = f.getbbox(s); w = (b[2] - b[0]) / (b[3] - b[1]) * h * breit; text_in(im, s, font, (cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), col); return w
def kennzeichen():
    rnd = random.Random(71296); K = 3; cw, ch = 2048 / 6, 1024 / 15; A = Image.new('RGB', (2048, 1024)); orte = ['PF'] * 34 + ['BB'] * 17 + ['LEO'] * 12 + ['VAI'] * 6 + ['CW'] * 7 + ['KA'] * 3 + ['S'] * 5 + ['LB'] * 3 + ['TÜ', 'M', 'FR']; bst = 'ABCDEFGHJKLMNPRSTUVWXYZ'; schon = set()
    for i in range(90):
        ort = orte[i % len(orte)]
        while True:
            z = ''.join(rnd.choice(bst) for _ in range(rnd.choice([1, 2, 2, 2]))); n = str(rnd.randint(1, 9)) + ''.join(str(rnd.randint(0, 9)) for _ in range(rnd.choice([1, 2, 2, 3]) if len(ort) < 3 else rnd.choice([1, 2, 2])))
            if z not in ('SS', 'SA', 'HJ', 'KZ', 'NS', 'HH', 'AH', 'SD', 'HI') and n not in ('88', '18', '28', '888', '188', '1888', '8888', '14', '1488') and (ort, z, n) not in schon: break
        if i == 84: ort, z, n = 'BWL', '4', str(rnd.randint(1000, 1999))          # Landespolizei-Muster
        if 85 <= i: ort, z, n = 'BWL', '4', str(rnd.randint(1000, 9999))
        schon.add((ort, z, n)); W, H = int(520 * K), int(110 * K); P = Image.new('RGB', (W, H), (238, 239, 236)); d = ImageDraw.Draw(P); d.rounded_rectangle((3, 3, W - 4, H - 4), 30, outline=(16, 16, 18), width=10); d.rounded_rectangle((13, 13, 45 * K, H - 14), 18, fill=(12, 52, 150)); d.rectangle((30 * K, 13, 45 * K, H - 14), fill=(12, 52, 150))
        for q in range(12): a = q * math.pi / 6; d.regular_polygon((24 * K + 13 * K * math.cos(a), 36 * K + 13 * K * math.sin(a), 6), 5, fill=(250, 214, 40))
        text_mitte(P, 'D', DIN, 24 * K, 84 * K, 24 * K, (240, 240, 240)); hb, hz = 47.5 * K, 44.5 * K; pol = ort == 'BWL'; ges = len(ort) * hb + 8 * K * (len(ort) - 1) + 45 * K + len(z) * hb + 8 * K * (len(z) - 1) + 24 * K + len(n) * hz + 8 * K * (len(n) - 1); frei = W - 45 * K - 12 * K; f = min(1., (frei - 12 * K) / ges); x = 45 * K + 4 * K + (frei - ges * f) / 2
        def zei(s, br):
            nonlocal x
            for c in s:
                b = br * (.30 if c in '1I' and 0 else 1); ww = b * f; g = {'I': .28, '1': .55, 'J': .8}.get(c, 1); text_in(P, c, DIN, (x + ww * (1 - g) / 2, 17.5 * K + (0 if c not in 'ÄÖÜ' else -6 * K), x + ww * (1 + g) / 2, 92.5 * K), (18, 18, 20), 3); x += ww + 8 * K * f
        zei(ort, hb); m = x + 14 * K * f; r = 15 * K
        d.ellipse((m - r, 74 * K - r, m + r, 74 * K + r), fill=(228, 226, 214), outline=(150, 150, 146), width=3); d.polygon([(m - 6 * K, 66 * K), (m + 6 * K, 66 * K), (m + 6 * K, 76 * K), (m, 83 * K), (m - 6 * K, 76 * K)], fill=(228, 190, 40), outline=(40, 38, 30)); 
        for q in range(3): d.line((m - 4 * K, (69 + q * 4) * K, m + 4 * K, (69 + q * 4) * K), fill=(30, 28, 26), width=4)
        if not pol: c = [(226, 120, 30), (40, 110, 180), (232, 196, 40), (130, 76, 40), (214, 120, 150), (60, 140, 70)][rnd.randrange(6)]; d.ellipse((m - 13 * K, 32 * K - 13 * K, m + 13 * K, 32 * K + 13 * K), fill=c, outline=(60, 60, 60), width=3); d.ellipse((m - 5 * K, 27 * K, m + 5 * K, 37 * K), fill=(240, 240, 236))
        x += 28 * K * f + 6 * K * f; zei(z, hb); x += 14 * K * f; zei(n, hz)
        s = int(rnd.uniform(0, 1) * 14); a = np.asarray(P.filter(ImageFilter.GaussianBlur(.8))).astype(float); a *= 1 - s / 100 * np.linspace(.3, 1, H)[:, None, None]; P = Image.fromarray(a.clip(0, 255).astype(np.uint8)); c, r_ = i % 6, i // 6; x0, y0 = round(c * cw), round(r_ * ch); A.paste(P.resize((round((c + 1) * cw) - x0, round((r_ + 1) * ch) - y0), Image.LANCZOS), (x0, y0))
    A.save(ZIEL + 'kennzeichen.png')
BLAU, NEON, SILB, WEISS = (16, 62, 142), (206, 238, 30), (176, 181, 187), (238, 240, 242)
# Felder im Folien-Atlas (Pixel x0, y0, x1, y1) – gleiche Zahlen in autos.py
FELD = dict(seite_r=(0, 0, 2048, 300), seite_l=(0, 300, 2048, 600), haube=(0, 604, 448, 932), heck=(460, 604, 940, 732), dach=(960, 604, 1380, 1024), stop1=(1400, 604, 2040, 700), stop2=(1400, 704, 2040, 800), bus=(1400, 804, 2040, 900), bus2=(1400, 904, 2040, 1000),
            plane1=(0, 1028, 2048, 1432), plane2=(0, 1436, 2048, 1840), tuer1=(0, 1844, 204, 2048), tuer2=(208, 1844, 412, 2048), busseite=(420, 1844, 1444, 2048), blitz=(1450, 1844, 1650, 2048), kasten=(1654, 1844, 2048, 2048), stoff=(460, 740, 940, 1020))
def folie():
    A = Image.new('RGB', (2048, 2048), SILB); d = ImageDraw.Draw(A); px = 2048 / 4.8; Y = lambda y, r: 300 * r + (.94 - y) / .70 * 300
    for r in (0, 1):                                                         # r 0: rechte Seite, Bug zeigt nach rechts; 1: linke Seite, Bug links
        X = lambda z: 2048 - z * px if r == 0 else z * px
        q = lambda p, c: d.polygon([(X(z), Y(y, r)) for z, y in p], fill=c); d.rectangle((0, 300 * r, 2048, 300 * r + 299), fill=SILB)
        q([(.60, .50), (1.02, .775), (3.62, .775), (4.05, .90), (4.8, .90), (4.8, .50)], BLAU); q([(.52, .445), (.585, .488), (4.8, .488), (4.8, .425), (.4, .425)], NEON); q([(3.60, .793), (4.02, .918), (4.8, .918), (4.8, .945), (3.98, .945), (3.55, .813), (1.0, .813), (.97, .793)], NEON)
        text_mitte(A, 'POLIZEI', FETT, X(2.36), Y(.636, r), .175 / .70 * 300, WEISS, 1.12); text_mitte(A, '110', INK, X(4.18), Y(.70, r), .20 / .70 * 300, WEISS, 1.05); text_mitte(A, 'Notruf', FETT, X(4.18), Y(.555, r), .042 / .70 * 300, WEISS)
        for z in (.86, .955): q([(z, .60), (z + .05, .60), (z + .13, .75), (z + .08, .75)], SILB) if 0 else None
    x0, y0, x1, y1 = FELD['haube']; d.rectangle((x0, y0, x1, y1), fill=SILB); w, h = x1 - x0, y1 - y0; d.polygon([(x0 + w * .16, y0 + h), (x0 + w * .84, y0 + h), (x0 + w * .97, y0), (x0 + w * .03, y0)], fill=BLAU); text_mitte(A, 'POLIZEI', FETT, x0 + w / 2, y0 + h * .50, h * .17, WEISS, .98); d.line([(x0 + w * .02, y0), (x0 + w * .15, y0 + h)], fill=NEON, width=9); d.line([(x0 + w * .98, y0), (x0 + w * .85, y0 + h)], fill=NEON, width=9)
    x0, y0, x1, y1 = FELD['heck']; d.rectangle((x0, y0, x1, y1), fill=BLAU); d.rectangle((x0, y1 - 14, x1, y1), fill=NEON); text_mitte(A, 'POLIZEI', FETT, (x0 + x1) / 2, y0 + 25, 30, WEISS, 1.15)
    x0, y0, x1, y1 = FELD['dach']; d.rectangle((x0, y0, x1, y1), fill=SILB); text_mitte(A, 'PF 21', FETT, (x0 + x1) / 2, y0 + 150, 110, (20, 22, 26)); text_mitte(A, '3/402', FETT, (x0 + x1) / 2, y0 + 300, 90, (20, 22, 26))
    def led(k, s, col, h=.62, font=FETT):
        x0, y0, x1, y1 = FELD[k]; w, hh = x1 - x0, y1 - y0; t = Image.new('L', (w // 4, hh // 4), 0); f = F(font, 60); b = f.getbbox(s); u = Image.new('L', (b[2] - b[0], b[3] - b[1]), 0); ImageDraw.Draw(u).text((-b[0], -b[1]), s, font=f, fill=255); wh = int(hh / 4 * h); ww = min(int(u.width / u.height * wh), w // 4 - 6); u = u.resize((ww, wh), Image.LANCZOS); t.paste(u, ((w // 4 - ww) // 2, (hh // 4 - wh) // 2)); a = (np.asarray(t) > 110).astype(float); yy, xx = np.mgrid[0:hh, 0:w]; p = np.clip(1.75 - np.hypot(xx % 4 - 1.5, yy % 4 - 1.5) / 1.6, .12, 1); m = np.kron(a, np.ones((4, 4)))[:hh, :w] * p; bg = np.array([5, 5, 6.]) + p[..., None] * 6; A.paste(Image.fromarray((bg * (1 - m[..., None]) + np.array(col) * m[..., None]).clip(0, 255).astype(np.uint8)), (x0, y0))
    led('stop1', 'STOP POLIZEI', (255, 30, 14)); led('stop2', 'BITTE FOLGEN', (255, 30, 14)); led('bus', '666 Heimsheim', (255, 170, 30), .66); led('bus2', '666 Pforzheim ZOB', (255, 170, 30), .62)
    # Planen (13,6 x 2,7 m)
    x0, y0, x1, y1 = FELD['plane1']; w, h = x1 - x0, y1 - y0; d.rectangle((x0, y0, x1, y1), fill=(226, 228, 230)); d.polygon([(x0, y1), (x0, y0 + h * .55), (x0 + w * .5, y0 + h * .80), (x1, y0 + h * .35), (x1, y1)], fill=(18, 84, 62)); d.polygon([(x0, y0 + h * .55), (x0, y0 + h * .49), (x0 + w * .5, y0 + h * .74), (x1, y0 + h * .29), (x1, y0 + h * .35), (x0 + w * .5, y0 + h * .80)], fill=(226, 160, 34)); text_mitte(A, 'HECKENGÄU', INT, x0 + w * .40, y0 + h * .27, h * .24, (18, 84, 62)); text_mitte(A, 'LOGISTIK', INK, x0 + w * .80, y0 + h * .76, h * .20, (238, 240, 240)); text_mitte(A, 'Wir fahren. Meistens pünktlich.', INT, x0 + w * .24, y0 + h * .88, h * .085, (238, 240, 240))
    P2 = A.crop((0, 0, 2048, 404)); GA, GD = A, d; A = P2; d = ImageDraw.Draw(A); x0, y0, x1, y1 = 0, 0, 2048, 404; w, h = x1 - x0, y1 - y0; d.rectangle((x0, y0, x1, y1), fill=(24, 44, 92)); d.ellipse((x0 + w * .60, y0 - h * .55, x0 + w * 1.02, y0 + h * 1.55), fill=(214, 62, 30)); d.ellipse((x0 + w * .645, y0 - h * .30, x0 + w * .975, y0 + h * 1.30), fill=(240, 236, 224)); text_mitte(A, 'FRISCHE', INT, x0 + w * .81, y0 + h * .38, h * .22, (214, 62, 30)); text_mitte(A, 'BREZEL', INK, x0 + w * .81, y0 + h * .66, h * .22, (24, 44, 92)); text_mitte(A, 'LAUGEN EXPRESS', INK, x0 + w * .30, y0 + h * .42, h * .24, (240, 236, 224)); text_mitte(A, 'jeden Morgen. ganz früh. echt jetzt.', INT, x0 + w * .30, y0 + h * .70, h * .085, (240, 236, 224)); GA.paste(A, FELD['plane2'][:2]); A, d = GA, GD
    for k, c, t in (('tuer1', (226, 228, 230), 'HGL'), ('tuer2', (24, 44, 92), 'LEX')): x0, y0, x1, y1 = FELD[k]; d.rectangle((x0, y0, x1, y1), fill=c); text_mitte(A, t, INK, (x0 + x1) / 2, (y0 + y1) / 2, 56, (18, 84, 62) if k == 'tuer1' else (240, 236, 224))
    x0, y0, x1, y1 = FELD['busseite']; d.rectangle((x0, y0, x1, y1), fill=(236, 236, 234)); text_mitte(A, 'Enzkreis fährt.', INT, (x0 + x1) / 2, (y0 + y1) / 2 - 20, 74, (20, 90, 150)); text_mitte(A, 'Mit dir. Und dem Bus.', INT, (x0 + x1) / 2, (y0 + y1) / 2 + 56, 34, (90, 94, 100))
    x0, y0, x1, y1 = FELD['blitz']; d.rectangle((x0, y0, x1, y1), fill=(206, 208, 206)); text_mitte(A, 'GEMEINDE', INT, (x0 + x1) / 2, y0 + 70, 22, (40, 44, 48)); text_mitte(A, 'HEIMSHEIM', INT, (x0 + x1) / 2, y0 + 104, 22, (40, 44, 48)); text_mitte(A, 'Bitte lächeln', INK, (x0 + x1) / 2, y0 + 150, 16, (40, 44, 48))
    x0, y0, x1, y1 = FELD['kasten']; d.rectangle((x0, y0, x1, y1), fill=(240, 240, 238)); text_mitte(A, 'FLASCHNEREI', INT, (x0 + x1) / 2, y0 + 70, 36, (30, 92, 150)); text_mitte(A, 'SPÄTZLE', INK, (x0 + x1) / 2, y0 + 122, 44, (206, 70, 30)); text_mitte(A, 'tropft nix. 07033 – 0815', INT, (x0 + x1) / 2, y0 + 172, 18, (60, 64, 70))
    x0, y0, x1, y1 = FELD['stoff']; rs = np.random.default_rng(5); n = rs.normal(0, 1, (y1 - y0, x1 - x0)); a = np.array([46, 62, 98.]) + n[..., None] * 7; A.paste(Image.fromarray(a.clip(0, 255).astype(np.uint8)), (x0, y0))
    A.save(ZIEL + 'folie.png')
def uv_feld(k, u, v): x0, y0, x1, y1 = FELD[k]; return np.stack([(x0 + 1 + np.clip(u, 0, 1) * (x1 - x0 - 2)) / 2048, (y0 + 1 + np.clip(v, 0, 1) * (y1 - y0 - 2)) / 2048], 1)
def folie_uv(P):
    """Folien nach Lage am Auto abbilden: 119 Seite, 219 Haube, 319 Heck, 419 Dach -> Material 19"""
    x, y, z = P.T; q = {119: lambda i: np.where((x[i] > 0)[:, None], uv_feld('seite_r', 1 - z[i] / 4.8, (.94 - y[i]) / .70), uv_feld('seite_l', z[i] / 4.8, (.94 - y[i]) / .70)), 219: lambda i: uv_feld('haube', (.60 - x[i]) / 1.2, (1.10 - z[i]) / .88), 319: lambda i: uv_feld('heck', (x[i] + .63) / 1.26, (.80 - y[i]) / .33), 419: lambda i: uv_feld('dach', (x[i] + .58) / 1.16, (z[i] - 2.75) / 1.2)}
    return q
if __name__ == '__main__': os.makedirs(ZIEL, exist_ok=True); kennzeichen(); folie()
