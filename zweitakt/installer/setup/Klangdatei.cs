// Packt die mitgelieferten Dateien aus: Ablage.Aus = LZMA mit kleinem Kopf (kunst/klein.py), Klangdatei = alle Klänge (kunst/klang.py packen).
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace ZweitaktSetup
{
    public static class Ablage
    {
        public static byte[] Bytes(string name) { using (var s = typeof(Ablage).Assembly.GetManifestResourceStream(name)) { if (s == null) return null; var b = new byte[s.Length]; int n = 0, k; while (n < b.Length && (k = s.Read(b, n, b.Length - n)) > 0) n += k; return b; } }
        public static byte[] Aus(byte[] b) { int n = BitConverter.ToInt32(b, 0), art = BitConverter.ToInt32(b, 4); var g = new byte[b.Length - 8]; Buffer.BlockCopy(b, 8, g, 0, g.Length); var aus = new byte[n]; new Lzma().Auspacken(art, g, g.Length, aus, n); return aus; }
    }

    public sealed class Stimme { public short[] D; public int Kanaele, Pos; public float Laut; }

    /// <summary>MDCT rückwärts: Schrittweiten und Werte lesen, je Block zurückrechnen, überlappend addieren.</summary>
    public static class Klangdatei
    {
        /// <summary>Bänder wie baender() in kunst/klang.py.</summary>
        static int[] Baender(int n, int rate) { var g = new List<int> { 0 }; double f = 0; while (g[g.Count - 1] < n) { f = Math.Max(f * 1.17, f + 90); g.Add(Math.Min(n, Math.Max(g[g.Count - 1] + 4, (int)(f / (rate / 2.0) * n)))); } return g.ToArray(); }

        public static Dictionary<string, Stimme> Lesen(byte[] roh)
        {
            var aus = new Dictionary<string, Stimme>(); int anzahl = BitConverter.ToInt32(roh, 0), p = 4 + anzahl * 32;
            for (int i = 0; i < anzahl; i++)
            {
                int k = 4 + i * 32; var name = Encoding.ASCII.GetString(roh, k, 12).TrimEnd('\0'); int kan = BitConverter.ToInt32(roh, k + 12), lang = BitConverter.ToInt32(roh, k + 16), n = BitConverter.ToInt32(roh, k + 20), fr = BitConverter.ToInt32(roh, k + 24), rate = BitConverter.ToInt32(roh, k + 28);
                var b = Baender(n, rate); int nb = b.Length - 1; var y = new float[kan][];
                for (int c = 0; c < kan; c++) { y[c] = Kanal(roh, p, n, fr, b); p += fr * (nb + n); }
                var d = new short[lang * kan];
                for (int t = 0; t < lang; t++) if (kan == 1) d[t] = Kurz(y[0][n + t]); else { float m = y[0][n + t], s = y[1][n + t]; d[2 * t] = Kurz(m + s); d[2 * t + 1] = Kurz(m - s); }
                aus[name] = new Stimme { D = d, Kanaele = kan };
            }
            return aus;
        }
        static short Kurz(float x) { x *= 32768; return x > 32767 ? (short)32767 : x < -32768 ? (short)-32768 : (short)Math.Round(x); }
        static int Zurueck(byte b) { return (b >> 1) ^ -(b & 1); }

        static float[] Kanal(byte[] r, int p, int n, int fr, int[] b)
        {
            int nb = b.Length - 1, q = p + fr * nb, h = n / 2; var y = new float[(fr + 1) * n]; var stufe = new byte[nb]; var x = new double[n]; var dct = new Dct4(n); var fenster = new double[2 * n]; for (int i = 0; i < 2 * n; i++) fenster[i] = Math.Sin(Math.PI * (i + .5) / (2 * n)) * Math.Sqrt(2.0 / n);
            for (int f = 0; f < fr; f++)
            {
                for (int j = 0; j < nb; j++)
                {
                    stufe[j] = (byte)(stufe[j] + Zurueck(r[p + j * fr + f])); double w = stufe[j] == 0 ? 0 : Math.Pow(2, (stufe[j] - 100) / 4.0); for (int i = b[j]; i < b[j + 1]; i++) x[i] = Zurueck(r[q + i * fr + f]) * w;
                }
                dct.Rechnen(x); int z = f * n;
                for (int i = 0; i < h; i++) y[z + i] += (float)(x[i + h] * fenster[i]);
                for (int i = h; i < n + h; i++) y[z + i] -= (float)(x[n + h - 1 - i] * fenster[i]);
                for (int i = n + h; i < 2 * n; i++) y[z + i] -= (float)(x[i - n - h] * fenster[i]);
            }
            return y;
        }

        /// <summary>DCT-IV über eine komplexe FFT halber Länge.</summary>
        sealed class Dct4
        {
            readonly int n, m; readonly double[] dc, ds, fc, fs, re, im; readonly int[] tausch;
            public Dct4(int laenge)
            {
                n = laenge; m = n / 2; dc = new double[m]; ds = new double[m]; fc = new double[m]; fs = new double[m]; re = new double[m]; im = new double[m]; tausch = new int[m]; int bits = 0; while (1 << bits < m) bits++;
                for (int i = 0; i < m; i++) { dc[i] = Math.Cos(Math.PI * (4 * i + 1) / (4 * n)); ds[i] = -Math.Sin(Math.PI * (4 * i + 1) / (4 * n)); fc[i] = Math.Cos(2 * Math.PI * i / m); fs[i] = -Math.Sin(2 * Math.PI * i / m); int t = 0; for (int k = 0; k < bits; k++) if ((i >> k & 1) != 0) t |= 1 << (bits - 1 - k); tausch[i] = t; }
            }
            public void Rechnen(double[] x)
            {
                for (int i = 0; i < m; i++) { double a = x[2 * i], b = x[n - 1 - 2 * i]; int t = tausch[i]; re[t] = a * dc[i] - b * ds[i]; im[t] = a * ds[i] + b * dc[i]; }
                for (int l = 2; l <= m; l <<= 1) { int h = l / 2, s = m / l; for (int i = 0; i < m; i += l) for (int k = 0; k < h; k++) { int o = i + k, u = o + h; double c = fc[k * s], d = fs[k * s], tr = re[u] * c - im[u] * d, ti = re[u] * d + im[u] * c; re[u] = re[o] - tr; im[u] = im[o] - ti; re[o] += tr; im[o] += ti; } }
                for (int k = 0; k < m; k++) { x[2 * k] = re[k] * dc[k] - im[k] * ds[k]; x[n - 1 - 2 * k] = -(re[k] * ds[k] + im[k] * dc[k]); }
            }
        }
    }
}
