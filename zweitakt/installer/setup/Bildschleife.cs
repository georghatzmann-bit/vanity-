// Hintergrund: vier Kamerafahrten ums Moped. Sieben Bilder je Sekunde, dazwischen wird weich überblendet; die Fahrten gehen ineinander über, darum gibt es keine sichtbare Naht.
// Mitgeliefert ist nur jedes sechste Bild, die anderen rechnet Zwischenbild.cs beim ersten Durchlauf und legt sie in den Zwischenspeicher.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ZweitaktSetup
{
    public sealed class Bildschleife : FrameworkElement
    {
        const double BilderJeSekunde = 7, Blende = 1.0, Takt = 1.0 / 31;
        readonly Bewegung bewegung; readonly string speicher; static readonly object rechnet = new object();
        struct Fahrt { public int Ab, Anzahl; public double Start; public double Dauer { get { return (Anzahl - 1) / BilderJeSekunde; } } }

        readonly List<Fahrt> fahrten = new List<Fahrt>(); readonly double umlauf;
        readonly Dictionary<int, BitmapSource> bilder = new Dictionary<int, BitmapSource>(); readonly HashSet<int> unterwegs = new HashSet<int>();
        BitmapSource standbild; double zeit = 12 / BilderJeSekunde, letzter = -1; bool laeuft;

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
                bewegung = new Bewegung(Ablage.Aus(Ablage.Bytes("loop/bewegung.bin"))); double t = 0;
                for (int i = 0; i < bewegung.Fahrten; i++) { var f = new Fahrt { Ab = i * bewegung.JeFahrt, Anzahl = bewegung.JeFahrt, Start = t }; fahrten.Add(f); t += f.Dauer - Blende; }
                umlauf = t; speicher = Path.Combine(App.LauncherOrdner, "bilder-" + typeof(Bildschleife).Assembly.GetName().Version.ToString(3)); Directory.CreateDirectory(speicher);
            }
            catch (Exception x) { App.Sys.Protokoll("Hintergrund: " + x.Message); }
        }

        /// <summary>Ein Bild der Folge: mitgeliefert, aus dem Zwischenspeicher oder jetzt gerechnet.</summary>
        BitmapSource Holen(int i)
        {
            int fahrt = i / bewegung.JeFahrt, l = i % bewegung.JeFahrt, paar = l / bewegung.Teile, rest = l % bewegung.Teile, k = fahrt * bewegung.Schluessel + paar; if (rest == 0) return Laden("loop/" + k.ToString("00") + ".jpg");
            var p = speicher == null ? null : Path.Combine(speicher, i.ToString("000") + ".jpg");
            try { if (p != null && File.Exists(p)) return Lesen(new MemoryStream(File.ReadAllBytes(p))); } catch (Exception) { }
            lock (rechnet)
            {
                var b = bewegung.Zwischen(Laden("loop/" + k.ToString("00") + ".jpg"), Laden("loop/" + (k + 1).ToString("00") + ".jpg"), fahrt, paar, rest / (double)bewegung.Teile);
                try { if (p != null) { var j = new JpegBitmapEncoder { QualityLevel = 88 }; j.Frames.Add(BitmapFrame.Create(b)); var m = new MemoryStream(); j.Save(m); File.WriteAllBytes(p + ".neu", m.ToArray()); if (!File.Exists(p)) File.Move(p + ".neu", p); } } catch (Exception) { }
                return b;
            }
        }

        static BitmapSource Laden(string name)
        {
            using (var s = typeof(Bildschleife).Assembly.GetManifestResourceStream(name))
                return s == null ? null : Lesen(s);
        }
        static BitmapSource Lesen(Stream s) { var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.CreateOptions = BitmapCreateOptions.IgnoreColorProfile; b.StreamSource = s; b.EndInit(); b.Freeze(); return b; }

        public void Starten() { if (laeuft) return; laeuft = true; Vorladen(true); CompositionTarget.Rendering += Bild; }
        public void Anhalten() { if (!laeuft) return; laeuft = false; CompositionTarget.Rendering -= Bild; }
        /// <summary>Für die Bildprobe: feste Stelle, alles sofort geladen.</summary>
        public void Stellen(double t) { zeit = t; Vorladen(true); Standbild(); InvalidateVisual(); }
        public void Standbild() { if (standbild == null) standbild = Laden("fertig.jpg"); }

        void Bild(object s, EventArgs e)
        {
            double t = ((RenderingEventArgs)e).RenderingTime.TotalSeconds; if (letzter < 0) letzter = t;
            if (t - letzter < Takt) return;
            double neu = zeit + Math.Min(.1, t - letzter); letzter = t;
            if (StandbildDeckkraft < 1 && Zeigbar(neu)) zeit = neu;          // steht das Schlussbild davor oder fehlt noch etwas, wartet die Fahrt, statt schwarz zu werden
            Vorladen(false);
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

        /// <summary>Ist für jede sichtbare Fahrt das Bild selbst oder eines der mitgelieferten Nachbarbilder da?</summary>
        bool Zeigbar(double t)
        {
            lock (bilder)
                foreach (var p in Sichtbar(t))
                {
                    int n = (int)p.Key, k = n - n % bewegung.JeFahrt % bewegung.Teile; bool letztes = k % bewegung.JeFahrt + bewegung.Teile >= bewegung.JeFahrt;
                    if (!bilder.ContainsKey(k) && (letztes || !bilder.ContainsKey(k + bewegung.Teile)) && !(bilder.ContainsKey(n) && (p.Key - n <= .01 || bilder.ContainsKey(n + 1)))) return false;
                }
            return true;
        }

        /// <summary>Holt, was in der nächsten Sekunde dran ist, das Nächste zuerst. sofort = was jetzt zu sehen ist, wird gleich geladen.</summary>
        void Vorladen(bool sofort)
        {
            var noetig = new List<int>(); int je = bewegung == null ? 1 : bewegung.JeFahrt, teile = bewegung == null ? 1 : bewegung.Teile;
            for (int i = 0; i <= 7; i++) foreach (var p in Sichtbar(zeit + i / BilderJeSekunde)) { int n = (int)p.Key, k = n - n % je % teile; if (i == 0 && p.Key - n < .01) noetig.Add(n); else { noetig.Add(n); noetig.Add(n + 1); } if (i % 3 == 0) { noetig.Add(k); if (k % je + teile < je) noetig.Add(k + teile); } }
            lock (bilder)
            {
                foreach (var alt in bilder.Keys.Where(k => !noetig.Contains(k)).ToList()) bilder.Remove(alt); int jetzt = sofort ? Sichtbar(zeit).Count() * 2 : 0;
                foreach (var i in noetig.Distinct())
                {
                    int n = i; bool gleich = jetzt-- > 0; if (bilder.ContainsKey(n) || unterwegs.Contains(n) || !gleich && n % je % teile != 0 && unterwegs.Count >= 3) continue;          // mitgelieferte Bilder warten nie auf gerechnete
                    if (gleich) { var b = Holen(n); if (b != null) bilder[n] = b; continue; }
                    unterwegs.Add(n); Task.Run(() => { BitmapSource b = null; var f = Thread.CurrentThread; f.Priority = ThreadPriority.BelowNormal; try { b = Holen(n); } catch (Exception) { } finally { f.Priority = ThreadPriority.Normal; } lock (bilder) { unterwegs.Remove(n); if (b != null) bilder[n] = b; } });
                }
            }
        }

        /// <summary>Solange ein Bild noch gerechnet wird, springt das nächste mitgelieferte ein, an die richtige Stelle geschoben.</summary>
        void Ersatz(DrawingContext d, Rect r, double stelle)
        {
            int n = (int)stelle, je = bewegung.JeFahrt, l = n % je, fahrt = n / je, k = (int)Math.Round((stelle - fahrt * je) / bewegung.Teile) * bewegung.Teile; BitmapSource b; if (!bilder.TryGetValue(fahrt * je + k, out b)) { k = k > l ? k - bewegung.Teile : k + bewegung.Teile; if (!bilder.TryGetValue(fahrt * je + k, out b)) return; }
            var m = Matrix.Identity; for (int i = k; i < l; i++) m = Matrix.Multiply(m, bewegung.Schub(fahrt, i)); for (int i = k - 1; i >= l; i--) { var u = bewegung.Schub(fahrt, i); u.Invert(); m = Matrix.Multiply(m, u); }
            if (l < je - 1) m = Matrix.Multiply(m, Teil(bewegung.Schub(fahrt, l), stelle - n)); Malen(d, b, r, m);
        }
        static Matrix Teil(Matrix m, double f) { return new Matrix(1 + (m.M11 - 1) * f, m.M12 * f, m.M21 * f, 1 + (m.M22 - 1) * f, m.OffsetX * f, m.OffsetY * f); }
        static void Malen(DrawingContext d, BitmapSource b, Rect r, Matrix t) { t.Scale(r.Width / 1280, r.Height / 720); t.Translate(r.X, r.Y); d.PushTransform(new MatrixTransform(t)); d.DrawImage(b, new Rect(0, 0, 1280, 720)); d.Pop(); }

        /// <summary>Beide Nachbarbilder werden entlang der Kamerabewegung aufeinander geschoben; ohne das gäbe es beim Überblenden Doppelkanten.</summary>
        void Geschoben(DrawingContext d, BitmapSource b, Rect r, int i, double f, bool zweites)
        {
            int l = i % bewegung.JeFahrt; if (l >= bewegung.JeFahrt - 1) { d.DrawImage(b, r); return; } var m = bewegung.Schub(i / bewegung.JeFahrt, l); var t = Teil(m, f); if (zweites) { m.Invert(); t = Matrix.Multiply(m, t); } Malen(d, b, r, t);
        }

        protected override void OnRender(DrawingContext d)
        {
            double w = ActualWidth, h = ActualHeight; if (w <= 0) return;
            double m = Math.Max(w / 1280, h / 720) * 1.02 * Naehe, bw = 1280 * m, bh = 720 * m; var r = new Rect((w - bw) / 2 + Versatz, (h - bh) / 2, bw, bh);
            if (StandbildDeckkraft < 1)
                lock (bilder)
                    foreach (var p in Sichtbar(zeit))
                    {
                        int i = (int)p.Key; double f = p.Key - i; BitmapSource a, b; bilder.TryGetValue(i, out a); bilder.TryGetValue(i + 1, out b);
                        bool g = p.Value < 1; if (g) d.PushOpacity(p.Value);
                        if (a == null || b == null && f > .01) { Ersatz(d, r, p.Key); if (g) d.Pop(); continue; }
                        Geschoben(d, a, r, i, f, false); if (b != null && f > .01) { d.PushOpacity(f); Geschoben(d, b, r, i, f, true); d.Pop(); }
                        if (g) d.Pop();
                    }
            if (StandbildDeckkraft > 0) { Standbild(); if (standbild != null) { d.PushOpacity(StandbildDeckkraft); d.DrawImage(standbild, r); d.Pop(); } }
        }
    }
}
