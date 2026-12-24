// Rechnet die Bilder zwischen zwei mitgelieferten Bildern der Hintergrundfahrt aus. Jeder Bildpunkt wandert dabei entlang eines groben Bewegungsfeldes (kunst/bildschleife.py packen).
// Einmal gerechnet, liegen sie als JPG im Zwischenspeicher des Launchers. Das spart im Download gut 9 MB.
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ZweitaktSetup
{
    public sealed class Bewegung
    {
        public readonly int Fahrten, Schluessel, Teile, B, H, R; readonly byte[] d; readonly int gb, gh, felder, matrizen;
        public Bewegung(byte[] roh)
        {
            d = roh; Fahrten = I(0); Schluessel = I(1); Teile = I(2); B = I(3); H = I(4); R = I(5); gb = B / R + 1; gh = H / R + 1; felder = 24; matrizen = felder + 2 * Fahrten * (Schluessel - 1) * gb * gh;
            if (roh.Length != matrizen + Fahrten * (Schluessel - 1) * Teile * 24) throw new InvalidDataException("bewegung.bin");
        }
        int I(int i) { return BitConverter.ToInt32(d, 4 * i); }
        /// <summary>Bilder je Fahrt, mit den gerechneten.</summary>
        public int JeFahrt { get { return (Schluessel - 1) * Teile + 1; } }
        /// <summary>Schiebt Bild i einer Fahrt auf Bild i + 1.</summary>
        public Matrix Schub(int fahrt, int i) { int p = matrizen + 24 * (fahrt * (Schluessel - 1) * Teile + i); return new Matrix(F(p), F(p + 4), F(p + 8), F(p + 12), F(p + 16), F(p + 20)); }
        double F(int p) { return BitConverter.ToSingle(d, p); }

        /// <summary>Bild an der Stelle t (0..1) zwischen a und b.</summary>
        public unsafe BitmapSource Zwischen(BitmapSource a, BitmapSource b, int fahrt, int paar, double t)
        {
            int zeile = B * 4; var pa = Punkte(a); var pb = Punkte(b); var aus = new byte[zeile * H]; int nr = fahrt * (Schluessel - 1) + paar, n = Fahrten * (Schluessel - 1) * gb * gh, f0 = felder + nr * gb * gh; int wb = (int)(t * 256 + .5), wa = 256 - wb;
            fixed (byte* A = pa, Q = pb, Z = aus, F = d)
            {
                sbyte* vx = (sbyte*)F + f0, vy = vx + n; int mx = (B - 1) << 8, my = (H - 1) << 8;
                // Festkomma: 8 Stellen hinter dem Komma, Feld in Viertelpixeln
                double sa = -t * 64, sb = (1 - t) * 64;
                for (int y = 0; y < H; y++)
                {
                    int gy = y / R, ry = y % R; byte* z = Z + y * zeile; sbyte* x0 = vx + gy * gb, x1 = x0 + gb, y0 = vy + gy * gb, y1 = y0 + gb; if (gy >= gh - 1) { x1 = x0; y1 = y0; }
                    for (int gx = 0; gx * R < B; gx++)
                    {
                        double ul = x0[gx] + (x1[gx] - x0[gx]) * (double)ry / R, ur = x0[gx + 1] + (x1[gx + 1] - x0[gx + 1]) * (double)ry / R, vl = y0[gx] + (y1[gx] - y0[gx]) * (double)ry / R, vr = y0[gx + 1] + (y1[gx + 1] - y0[gx + 1]) * (double)ry / R;
                        int x = gx * R, bis = Math.Min(B, x + R); double du = (ur - ul) / R, dv = (vr - vl) / R;
                        // je Kachel 16 Stellen mehr, damit das Aufaddieren nicht stuft
                        long ax = (long)(((x << 8) + ul * sa) * 65536), ay = (long)(((y << 8) + vl * sa) * 65536), bx = (long)(((x << 8) + ul * sb) * 65536), by = (long)(((y << 8) + vl * sb) * 65536), dax = (long)((256 + du * sa) * 65536), day = (long)(dv * sa * 65536), dbx = (long)((256 + du * sb) * 65536), dby = (long)(dv * sb * 65536);
                        for (; x < bis; x++, z += 4, ax += dax, ay += day, bx += dbx, by += dby)
                        {
                            int px = (int)(ax >> 16), py = (int)(ay >> 16), qx = (int)(bx >> 16), qy = (int)(by >> 16); px = px < 0 ? 0 : px >= mx ? mx - 1 : px; py = py < 0 ? 0 : py >= my ? my - 1 : py; qx = qx < 0 ? 0 : qx >= mx ? mx - 1 : qx; qy = qy < 0 ? 0 : qy >= my ? my - 1 : qy;
                            byte* p = A + (py >> 8) * zeile + (px >> 8) * 4, q = Q + (qy >> 8) * zeile + (qx >> 8) * 4; int fx = px & 255, fy = py & 255, hx = qx & 255, hy = qy & 255, p11 = fx * fy, p10 = (fx << 8) - p11, p01 = (fy << 8) - p11, p00 = 65536 - (fx << 8) - p01, q11 = hx * hy, q10 = (hx << 8) - q11, q01 = (hy << 8) - q11, q00 = 65536 - (hx << 8) - q01;
                            for (int c = 0; c < 3; c++) { int u = (p[c] * p00 + p[c + 4] * p10 + p[c + zeile] * p01 + p[c + zeile + 4] * p11) >> 12, v = (q[c] * q00 + q[c + 4] * q10 + q[c + zeile] * q01 + q[c + zeile + 4] * q11) >> 12; z[c] = (byte)((u * wa + v * wb + 2048) >> 12); }
                            z[3] = 255;
                        }
                    }
                }
            }
            var r = BitmapSource.Create(B, H, 96, 96, PixelFormats.Bgr32, null, aus, zeile); r.Freeze(); return r;
        }
        byte[] Punkte(BitmapSource b) { if (b.Format != PixelFormats.Bgr32) { var f = new FormatConvertedBitmap(b, PixelFormats.Bgr32, null, 0); f.Freeze(); b = f; } if (b.PixelWidth != B || b.PixelHeight != H) throw new InvalidDataException("Bildgröße"); var p = new byte[B * H * 4]; b.CopyPixels(p, B * 4, 0); return p; }
    }
}
