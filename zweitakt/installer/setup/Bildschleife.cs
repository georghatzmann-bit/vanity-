// Hintergrund: Bildfolge aus dem Spielmodell. Wenige Bilder je Sekunde, dazwischen wird weich überblendet; die vier Fahrten gehen
// ineinander über, darum gibt es keine sichtbare Naht. Geladen wird immer nur, was gleich gebraucht wird.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ZweitaktSetup
{
    public sealed class Bildschleife : FrameworkElement
    {
        const double BilderJeSekunde = 7, Blende = 1.0, Takt = 1.0 / 31;
        readonly Dictionary<int, Matrix> bewegung = new Dictionary<int, Matrix>();
        struct Fahrt { public int Ab, Anzahl; public double Start; public double Dauer { get { return (Anzahl - 1) / BilderJeSekunde; } } }

        readonly List<Fahrt> fahrten = new List<Fahrt>(); readonly double umlauf;
        readonly Dictionary<int, BitmapSource> bilder = new Dictionary<int, BitmapSource>(); readonly HashSet<int> unterwegs = new HashSet<int>();
        BitmapSource standbild; double zeit = .4, letzter = -1; bool laeuft;

        public static readonly DependencyProperty StandbildDeckkraftProperty = DependencyProperty.Register("StandbildDeckkraft", typeof(double), typeof(Bildschleife), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        public static readonly DependencyProperty VersatzProperty = DependencyProperty.Register("Versatz", typeof(double), typeof(Bildschleife), new FrameworkPropertyMetadata(0.0));
        public static readonly DependencyProperty NaeheProperty = DependencyProperty.Register("Naehe", typeof(double), typeof(Bildschleife), new FrameworkPropertyMetadata(1.0));
        public double StandbildDeckkraft { get { return (double)GetValue(StandbildDeckkraftProperty); } set { SetValue(StandbildDeckkraftProperty, value); } }
        /// <summary>Verschiebung in Pixeln, für Schrittwechsel und das Rütteln beim Gasstoß.</summary>
        public double Versatz { get { return (double)GetValue(VersatzProperty); } set { SetValue(VersatzProperty, value); } }
        public double Naehe { get { return (double)GetValue(NaeheProperty); } set { SetValue(NaeheProperty, value); } }

        public Bildschleife()
        {
            RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality); IsHitTestVisible = false;
            try
            {
                using (var s = typeof(Bildschleife).Assembly.GetManifestResourceStream("loop/loop.txt")) using (var r = new StreamReader(s))
                {
                    int ab = 0, paar = 0; double t = 0; string z;
                    while ((z = r.ReadLine()) != null)
                    {
                        var p = z.Split(' '); int n;
                        if (p.Length == 6) { var w = p.Select(x => double.Parse(x, CultureInfo.InvariantCulture)).ToArray(); bewegung[paar++] = new Matrix(w[0], w[1], w[2], w[3], w[4], w[5]); }
                        else if (p.Length == 2 && int.TryParse(p[1], out n) && n > 1) { var f = new Fahrt { Ab = ab, Anzahl = n, Start = t }; fahrten.Add(f); paar = ab; ab += n; t += f.Dauer - Blende; }
                    }
                    umlauf = t;
                }
            }
            catch (Exception) { fahrten.Clear(); }
        }

        static BitmapSource Laden(string name)
        {
            using (var s = typeof(Bildschleife).Assembly.GetManifestResourceStream(name))
            {
                if (s == null) return null;
                var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.CreateOptions = BitmapCreateOptions.IgnoreColorProfile; b.StreamSource = s; b.EndInit(); b.Freeze(); return b;
            }
        }

        public void Starten() { if (laeuft) return; laeuft = true; Vorladen(true); CompositionTarget.Rendering += Bild; }
        public void Anhalten() { if (!laeuft) return; laeuft = false; CompositionTarget.Rendering -= Bild; }
        /// <summary>Für die Bildprobe: feste Stelle, alles sofort geladen.</summary>
        public void Stellen(double t) { zeit = t; Vorladen(true); Standbild(); InvalidateVisual(); }
        public void Standbild() { if (standbild == null) standbild = Laden("fertig.jpg"); }

        void Bild(object s, EventArgs e)
        {
            double t = ((RenderingEventArgs)e).RenderingTime.TotalSeconds; if (letzter < 0) letzter = t;
            if (t - letzter < Takt) return;
            zeit += Math.Min(.1, t - letzter); letzter = t;
            if (StandbildDeckkraft < 1) Vorladen(false);
            InvalidateVisual();
        }

        /// <summary>Welche Fahrten sind gerade zu sehen, an welcher Stelle, wie deckend?</summary>
        IEnumerable<KeyValuePair<double, double>> Sichtbar(double t)
        {
            if (fahrten.Count == 0) yield break;
            t %= umlauf; if (t < 0) t += umlauf; int k = fahrten.Count - 1; while (k > 0 && fahrten[k].Start > t) k--;
            var f = fahrten[k]; double l = t - f.Start;
            if (l < Blende) { var v = fahrten[(k + fahrten.Count - 1) % fahrten.Count]; yield return new KeyValuePair<double, double>(v.Ab + Math.Min(v.Anzahl - 1.001, (v.Dauer - Blende + l) * BilderJeSekunde), 1); }
            double a = Math.Min(1, l / Blende); a = a * a * (3 - 2 * a);
            yield return new KeyValuePair<double, double>(f.Ab + Math.Min(f.Anzahl - 1.001, l * BilderJeSekunde), a);
        }

        void Vorladen(bool sofort)
        {
            var noetig = new HashSet<int>();
            for (int i = 0; i <= 7; i++) foreach (var p in Sichtbar(zeit + i / BilderJeSekunde)) { noetig.Add((int)p.Key); noetig.Add((int)p.Key + 1); }
            lock (bilder)
            {
                foreach (var alt in bilder.Keys.Where(k => !noetig.Contains(k)).ToList()) bilder.Remove(alt);
                foreach (var i in noetig)
                {
                    if (bilder.ContainsKey(i) || unterwegs.Contains(i)) continue;
                    int n = i; if (sofort) { var b = Laden("loop/" + n.ToString("000") + ".jpg"); if (b != null) bilder[n] = b; continue; }
                    unterwegs.Add(n); Task.Run(() => { BitmapSource b = null; try { b = Laden("loop/" + n.ToString("000") + ".jpg"); } catch (Exception) { } lock (bilder) { unterwegs.Remove(n); if (b != null) bilder[n] = b; } });
                }
            }
        }

        /// <summary>Beide Nachbarbilder werden entlang der Kamerabewegung aufeinander geschoben; ohne das gäbe es beim Überblenden Doppelkanten.</summary>
        void Geschoben(DrawingContext d, BitmapSource b, Rect r, int i, double f, bool zweites)
        {
            Matrix m; if (!bewegung.TryGetValue(i, out m)) { d.DrawImage(b, r); return; }
            var t = new Matrix(1 + (m.M11 - 1) * f, m.M12 * f, m.M21 * f, 1 + (m.M22 - 1) * f, m.OffsetX * f, m.OffsetY * f);
            if (zweites) { m.Invert(); t = Matrix.Multiply(m, t); }
            t.Scale(r.Width / 1280, r.Height / 720); t.Translate(r.X, r.Y); d.PushTransform(new MatrixTransform(t)); d.DrawImage(b, new Rect(0, 0, 1280, 720)); d.Pop();
        }

        protected override void OnRender(DrawingContext d)
        {
            double w = ActualWidth, h = ActualHeight; if (w <= 0) return;
            double m = Math.Max(w / 1280, h / 720) * 1.02 * Naehe, bw = 1280 * m, bh = 720 * m; var r = new Rect((w - bw) / 2 + Versatz, (h - bh) / 2, bw, bh);
            if (StandbildDeckkraft < 1)
                lock (bilder)
                    foreach (var p in Sichtbar(zeit))
                    {
                        int i = (int)p.Key; double f = p.Key - i; BitmapSource a, b; bilder.TryGetValue(i, out a); bilder.TryGetValue(i + 1, out b); if (a == null) { a = b; b = null; } if (a == null) continue;
                        bool g = p.Value < 1; if (g) d.PushOpacity(p.Value);
                        Geschoben(d, a, r, i, f, false); if (b != null && f > .01) { d.PushOpacity(f); Geschoben(d, b, r, i, f, true); d.Pop(); }
                        if (g) d.Pop();
                    }
            if (StandbildDeckkraft > 0) { Standbild(); if (standbild != null) { d.PushOpacity(StandbildDeckkraft); d.DrawImage(standbild, r); d.Pop(); } }
        }
    }
}
