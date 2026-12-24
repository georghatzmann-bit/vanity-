// Auspacker für die Stücke aus tools/ablage.py: LZMA ohne Kopf (Kennwerte stehen im Verzeichnis), dazu die Spaltensortierung für Bilder und Töne.
// Ein Stück ist höchstens 2 MB groß und kommt immer ganz an, darum dient das Ergebnis selbst als Wörterbuch.
using System;
using System.IO;

namespace ZweitaktSetup
{
    public sealed unsafe class Lzma
    {
        const int Laengen = 2 + 16 * 8 * 2 + 256;
        readonly ushort[] istTreffer = new ushort[12 << 4], istWieder = new ushort[12], wieder0 = new ushort[12], wieder1 = new ushort[12], wieder2 = new ushort[12], kurz = new ushort[12 << 4], platz = new ushort[4 << 6], fein = new ushort[128], rest4 = new ushort[16], laenge = new ushort[Laengen], laengeWieder = new ushort[Laengen];
        ushort[] zeichen = new ushort[0];
        byte* ein, ende; uint bereich, code; byte[] spalten = new byte[0];

        /// <summary>art 0 = roh, sonst 1 + LZMA-Kennbyte + 1000 * Spaltenbreite. Ergebnis steht in aus[0..n].</summary>
        public void Auspacken(int art, byte[] gepackt, int laengeGepackt, byte[] aus, int n)
        {
            if (art == 0) { if (laengeGepackt != n) throw new InvalidDataException("Stück hat die falsche Größe"); Buffer.BlockCopy(gepackt, 0, aus, 0, n); return; }
            int breite = art / 1000, kenn = art % 1000 - 1; if (kenn < 0 || kenn >= 225 || breite > 64) throw new InvalidDataException("Stück hat eine unbekannte Art");
            if (breite < 2) { Lz(gepackt, laengeGepackt, aus, n, kenn % 9, kenn / 9 % 5, kenn / 45); return; }
            if (spalten.Length < n) spalten = new byte[Math.Max(n, 2 << 20)];
            Lz(gepackt, laengeGepackt, spalten, n, kenn % 9, kenn / 9 % 5, kenn / 45);
            int zeilen = n / breite; fixed (byte* q = spalten, z = aus) { for (int s = 0; s < breite; s++) { byte* a = q + s * zeilen; byte* b = z + s; for (int i = 0; i < zeilen; i++, b += breite) *b = a[i]; } for (int i = zeilen * breite; i < n; i++) z[i] = q[i]; }
        }

        static void Neu(ushort[] p) { for (int i = 0; i < p.Length; i++) p[i] = 1024; }

        int Bit(ushort* p)
        {
            uint w = *p, g = (bereich >> 11) * w; int b;
            if (code < g) { bereich = g; *p = (ushort)(w + ((2048 - w) >> 5)); b = 0; } else { bereich -= g; code -= g; *p = (ushort)(w - (w >> 5)); b = 1; }
            if (bereich < 1u << 24) { bereich <<= 8; code = code << 8 | (ein < ende ? *ein : (uint)0); ein++; }
            return b;
        }
        int Baum(ushort* p, int stellen) { int m = 1; for (int i = 0; i < stellen; i++) m = m << 1 | Bit(p + m); return m - (1 << stellen); }
        int Rueckwaerts(ushort* p, int stellen) { int m = 1, s = 0; for (int i = 0; i < stellen; i++) { int b = Bit(p + m); m = m << 1 | b; s |= b << i; } return s; }
        int Laenge(ushort* p, int posLage) { if (Bit(p) == 0) return Baum(p + 2 + posLage * 8, 3); if (Bit(p + 1) == 0) return 8 + Baum(p + 2 + 128 + posLage * 8, 3); return 16 + Baum(p + 2 + 256, 8); }

        void Lz(byte[] gepackt, int laengeGepackt, byte[] aus, int n, int lc, int lp, int pb)
        {
            if (laengeGepackt < 5 || laengeGepackt > gepackt.Length || n > aus.Length) throw new InvalidDataException("Stück ist zu kurz");
            int groesse = 0x300 << (lc + lp); if (zeichen.Length != groesse) zeichen = new ushort[groesse];
            foreach (var p in new[] { istTreffer, istWieder, wieder0, wieder1, wieder2, kurz, platz, fein, rest4, laenge, laengeWieder, zeichen }) Neu(p);
            fixed (byte* e0 = gepackt, a = aus)
            fixed (ushort* tr = istTreffer, iw = istWieder, w0 = wieder0, w1 = wieder1, w2 = wieder2, ku = kurz, pl = platz, fe = fein, r4 = rest4, la = laenge, lw = laengeWieder, ze = zeichen)
            {
                ein = e0 + 1; ende = e0 + laengeGepackt; bereich = uint.MaxValue; code = 0; for (int i = 0; i < 4; i++) code = code << 8 | *ein++;
                int o = 0, st = 0, pm = (1 << pb) - 1, lm = (1 << lp) - 1; uint d0 = 0, d1 = 0, d2 = 0, d3 = 0;
                while (o < n)
                {
                    int ps = o & pm;
                    if (Bit(tr + (st << 4) + ps) == 0)
                    {
                        ushort* p = ze + 0x300 * (((o & lm) << lc) + ((o > 0 ? a[o - 1] : 0) >> (8 - lc))); int s = 1;
                        if (st >= 7)
                        {
                            int v = a[o - d0 - 1];
                            do { int vb = v >> 7 & 1; v <<= 1; int b = Bit(p + ((1 + vb) << 8) + s); s = s << 1 | b; if (vb != b) break; } while (s < 0x100);
                        }
                        while (s < 0x100) s = s << 1 | Bit(p + s);
                        a[o++] = (byte)s; st = st < 4 ? 0 : st < 10 ? st - 3 : st - 6; continue;
                    }
                    int l;
                    if (Bit(iw + st) != 0)
                    {
                        if (o == 0) throw new InvalidDataException("Stück ist beschädigt");
                        if (Bit(w0 + st) == 0)
                        {
                            if (Bit(ku + (st << 4) + ps) == 0) { st = st < 7 ? 9 : 11; if (d0 >= o) throw new InvalidDataException("Stück ist beschädigt"); a[o] = a[o - d0 - 1]; o++; continue; }
                        }
                        else
                        {
                            uint d; if (Bit(w1 + st) == 0) d = d1; else { if (Bit(w2 + st) == 0) d = d2; else { d = d3; d3 = d2; } d2 = d1; }
                            d1 = d0; d0 = d;
                        }
                        l = Laenge(lw, ps); st = st < 7 ? 8 : 11;
                    }
                    else
                    {
                        d3 = d2; d2 = d1; d1 = d0; l = Laenge(la, ps); st = st < 7 ? 7 : 10;
                        int f = Baum(pl + ((l < 4 ? l : 3) << 6), 6);
                        if (f < 4) d0 = (uint)f;
                        else
                        {
                            int nb = (f >> 1) - 1; uint d = (uint)(2 | f & 1) << nb;
                            if (f < 14) d += (uint)Rueckwaerts(fe + d - f, nb);
                            else
                            {
                                uint x = 0; for (int i = nb - 4; i > 0; i--) { bereich >>= 1; code -= bereich; uint t = 0 - (code >> 31); code += bereich & t; if (bereich < 1u << 24) { bereich <<= 8; code = code << 8 | (ein < ende ? *ein : (uint)0); ein++; } x = (x << 1) + t + 1; }
                                d += (x << 4) + (uint)Rueckwaerts(r4, 4);
                            }
                            d0 = d;
                        }
                    }
                    l += 2; if (d0 >= o || o + l > n || ein > ende + 8) throw new InvalidDataException("Stück ist beschädigt");
                    byte* z = a + o, q = z - d0 - 1; o += l; if (d0 >= 7) while (l >= 8) { *(long*)z = *(long*)q; z += 8; q += 8; l -= 8; } while (l-- > 0) *z++ = *q++;
                }
            }
        }
    }
}
