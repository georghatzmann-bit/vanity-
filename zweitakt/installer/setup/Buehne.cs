// Die Bühne: das große Bild hinter der Startseite. Jede Szene besteht aus vier Lichtbildern und einem Tiefenbild (kunst/buehne.py).
// Ein Shader mischt sie live: Lampen gehen an, ein Lichtstreif zieht über den Chrom, bei Bewegung verschiebt sich Nahes mehr als Fernes.
// Aus wenigen Standbildern wird so Bewegung mit voller Bildrate, ohne Video.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Media.Media3D;

namespace ZweitaktSetup
{
    /// <summary>Mitgelieferte Dateien der EXE.</summary>
    static class Beilage
    {
        static readonly System.Reflection.Assembly hier = typeof(Beilage).Assembly;
        public static bool Da(string name) { return hier.GetManifestResourceInfo(name) != null; }
        public static Stream Strom(string name) { var s = hier.GetManifestResourceStream(name); if (s == null) throw new FileNotFoundException(name); return s; }
        public static string Text(string name) { using (var r = new StreamReader(Strom(name))) return r.ReadToEnd(); }
        public static BitmapSource Bild(string name, int breite = 0) { using (var s = Strom(name)) return Bild(s, breite); }
        public static BitmapSource Bild(Stream s, int breite = 0) { var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.CreateOptions = BitmapCreateOptions.IgnoreColorProfile; if (breite > 0) b.DecodePixelWidth = breite; b.StreamSource = s; b.EndInit(); b.Freeze(); return b; }
        public static BitmapSource Als(BitmapSource b, PixelFormat f) { if (b.Format == f) return b; var k = new FormatConvertedBitmap(b, f, null, 0); k.Freeze(); return k; }
    }

    /// <summary>Eine geladene Szene: die vier Lichtbilder in einer Textur, dazu die Tiefe.</summary>
    public sealed class Szene
    {
        public string Name; public Point Lampe = new Point(-9, -9), Auspuff = new Point(-9, -9); public BitmapSource Bilder, Tiefe; public double Seiten = 16.0 / 9;
        static readonly string[] gruppen = { "grund", "streif", "strich", "lampe" }; static Dictionary<string, object> liste;

        public static Szene Laden(string name)
        {
            lock (gruppen) if (liste == null) liste = Json.Lesen(Beilage.Text("buehne/szenen.json")) as Dictionary<string, object>;
            var s = new Szene { Name = name }; var o = liste[name] as Dictionary<string, object>; s.Lampe = Ort(o, "lampe", s.Lampe); s.Auspuff = Ort(o, "auspuff", s.Auspuff); WriteableBitmap w = null;
            for (int i = 0; i < 4; i++)
            {
                var b = Beilage.Als(Beilage.Bild("buehne/" + name + "_" + gruppen[i] + ".jpg"), PixelFormats.Bgr32); int bw = b.PixelWidth, bh = b.PixelHeight; if (w == null) { w = new WriteableBitmap(bw * 2, bh * 2, 96, 96, PixelFormats.Bgr32, null); s.Seiten = bw / (double)bh; }
                w.Lock(); b.CopyPixels(new Int32Rect(0, 0, bw, bh), w.BackBuffer + (i & 1) * bw * 4 + (i >> 1) * bh * w.BackBufferStride, w.BackBufferStride * (bh - 1) + bw * 4, w.BackBufferStride); w.AddDirtyRect(new Int32Rect((i & 1) * bw, (i >> 1) * bh, bw, bh)); w.Unlock();
            }
            w.Freeze(); s.Bilder = w; s.Tiefe = Beilage.Als(Beilage.Bild("buehne/" + name + "_tiefe.jpg"), PixelFormats.Bgr32); return s;
        }
        static Point Ort(Dictionary<string, object> o, string k, Point sonst) { object w; if (!o.TryGetValue(k, out w)) return sonst; var l = (List<object>)w; return new Point((double)l[0], (double)l[1]); }
    }

    sealed class BuehnenEffekt : ShaderEffect
    {
        static PixelShader Schatten() { var p = new PixelShader(); using (var s = Beilage.Strom("buehne.ps")) { var m = new MemoryStream(); s.CopyTo(m); m.Position = 0; p.SetStreamSource(m); } return p; }
        public BuehnenEffekt() { PixelShader = Schatten(); foreach (var p in new[] { BilderP, TiefeP, KornP, LichtP, AusschnittP, FahrtP, StreifP, RauchP }) UpdateShaderValue(p); }
        static readonly DependencyProperty BilderP = RegisterPixelShaderSamplerProperty("Bilder", typeof(BuehnenEffekt), 1, SamplingMode.Bilinear), TiefeP = RegisterPixelShaderSamplerProperty("Tiefe", typeof(BuehnenEffekt), 2, SamplingMode.Bilinear), KornP = RegisterPixelShaderSamplerProperty("Korn", typeof(BuehnenEffekt), 3, SamplingMode.Bilinear);
        static DependencyProperty Wert(string n, int c) { return DependencyProperty.Register(n, typeof(Point4D), typeof(BuehnenEffekt), new UIPropertyMetadata(new Point4D(), PixelShaderConstantCallback(c))); }
        static readonly DependencyProperty LichtP = Wert("Licht", 0), AusschnittP = Wert("Ausschnitt", 1), FahrtP = Wert("Fahrt", 2), StreifP = Wert("Streif", 3), RauchP = Wert("Rauch", 4);
        public void Setzen(Szene s, Brush korn) { SetValue(BilderP, Pinsel(s.Bilder)); SetValue(TiefeP, Pinsel(s.Tiefe)); SetValue(KornP, korn); }
        public static Brush Pinsel(BitmapSource b) { var i = new ImageBrush(b); i.Freeze(); return i; }
        public Point4D Licht { set { SetValue(LichtP, value); } } public Point4D Ausschnitt { set { SetValue(AusschnittP, value); } } public Point4D Fahrt { set { SetValue(FahrtP, value); } } public Point4D Streif { set { SetValue(StreifP, value); } } public Point4D Rauch { set { SetValue(RauchP, value); } }
    }

    /// <summary>Ein Standbild aus den Lichtbildern einer Szene, gemischt wie im Shader. Für die Neuigkeiten, spart eigene Bilder.</summary>
    public static class Standbild
    {
        public static BitmapSource Von(string name, int breite)
        {
            var m = Stimmung.Ruhe; var staerke = new[] { m.Grund * 1.1, m.Streif * 1.3, m.Strich, m.Lampe }; int b = 0, h = 0; float[] summe = null; int k = 0;
            foreach (var q in new[] { "grund", "streif", "strich", "lampe" })
            {
                var x = new BitmapImage(); using (var s = Beilage.Strom("buehne/" + name + "_" + q + ".jpg")) { x.BeginInit(); x.CacheOption = BitmapCacheOption.OnLoad; x.DecodePixelWidth = breite; x.StreamSource = s; x.EndInit(); } x.Freeze(); var f = new FormatConvertedBitmap(x, PixelFormats.Bgr32, null, 0); if (summe == null) { b = f.PixelWidth; h = f.PixelHeight; summe = new float[b * h * 3]; }
                var p = new byte[b * h * 4]; f.CopyPixels(p, b * 4, 0); float w = (float)staerke[k++] / 65025f; for (int i = 0, j = 0; i < p.Length; i += 4, j += 3) for (int c = 0; c < 3; c++) summe[j + c] += w * p[i + c] * p[i + c];
            }
            var aus = new byte[b * h * 4]; for (int i = 0, j = 0; i < aus.Length; i += 4, j += 3) { for (int c = 0; c < 3; c++) { double l = summe[j + c]; l /= l * .186 + .847; aus[i + c] = (byte)Math.Min(255, 255 * Math.Sqrt(l)); } aus[i + 3] = 255; }
            var r = BitmapSource.Create(b, h, 96, 96, PixelFormats.Bgr32, null, aus, b * 4); r.Freeze(); return r;
        }
    }

    /// <summary>Was gerade leuchtet und wohin die Kamera schaut. Der Startfilm und die Ruhefahrt füllen das je Bild neu.</summary>
    public struct Stimmung
    {
        public double Grund, Streif, Strich, Lampe, Band, BandStaerke, Naehe, X, Y, Rauch, Hell, Schein;
        public static Stimmung Ruhe { get { return new Stimmung { Grund = .50, Streif = .64, Strich = 1.25, Lampe = .85, Band = -1, BandStaerke = 0, Naehe = 1.05, Hell = 1, Rauch = .34, Schein = .8 }; } }
    }

    public sealed class Buehne : Grid
    {
        readonly Border flaeche = new Border { Background = Brushes.Black }; readonly Schein schein = new Schein(); BuehnenEffekt effekt; static Brush korn; Szene szene; double letzter = -1, zeit; Point maus, blick; bool laeuft;
        /// <summary>Wird je Bild gefragt, was zu sehen ist (Sekunden seit dem Start der Bühne).</summary>
        public Func<double, Stimmung> Regie = t => Stimmung.Ruhe;
        /// <summary>0 = nichts verschiebt sich mit der Maus, 1 = normal.</summary>
        public double MausTiefe = 1; public double Takt = 0; public Szene Szene { get { return szene; } }
        public double Zeit { get { return zeit; } set { zeit = value; } }
        public Stimmung Jetzt { get; private set; }

        public Buehne()
        {
            Background = Brushes.Black; IsHitTestVisible = false; ClipToBounds = true; Children.Add(flaeche); Children.Add(schein); SizeChanged += (s, e) => Malen(0);
            PixelShader.InvalidPixelShaderEncountered += (s, e) => App.Sys.Protokoll("Shader geht nicht");
        }

        /// <summary>Weiches, nahtlos kachelndes Rauschen für den Rauch, einmal gerechnet.</summary>
        static Brush Korn()
        {
            if (korn != null) return korn; const int n = 256; var f = new double[n * n]; var z = new Random(5);
            for (int o = 0; o < 4; o++)
            {
                int g = 4 << o; double a = Math.Pow(.47, o); var r = new double[g * g]; for (int i = 0; i < r.Length; i++) r[i] = z.NextDouble();
                for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) { double u = x * g / (double)n, v = y * g / (double)n; int i = (int)u, j = (int)v; u -= i; v -= j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); int i1 = (i + 1) % g, j1 = (j + 1) % g; f[y * n + x] += a * ((r[j * g + i] * (1 - u) + r[j * g + i1] * u) * (1 - v) + (r[j1 * g + i] * (1 - u) + r[j1 * g + i1] * u) * v); }
            }
            double min = f.Min(), max = f.Max(); var p = new byte[n * n * 4]; for (int i = 0; i < f.Length; i++) { double x = Math.Max(0, (f[i] - min) / (max - min) - .22) / .78; byte b = (byte)(255 * x); p[4 * i] = p[4 * i + 1] = p[4 * i + 2] = b; p[4 * i + 3] = 255; }
            var q = BitmapSource.Create(n, n, 96, 96, PixelFormats.Bgr32, null, p, n * 4); q.Freeze(); return korn = BuehnenEffekt.Pinsel(q);
        }

        public void Setzen(Szene s)
        {
            szene = s; if (effekt == null) { effekt = new BuehnenEffekt(); flaeche.Effect = effekt; } effekt.Setzen(s, Korn()); Malen(0);
        }
        public void Starten() { if (laeuft) return; laeuft = true; letzter = -1; CompositionTarget.Rendering += Bild; }
        public void Anhalten() { if (!laeuft) return; laeuft = false; CompositionTarget.Rendering -= Bild; }
        /// <summary>Mausort im Fenster, -1 .. 1.</summary>
        public void Maus(double x, double y) { maus = new Point(Math.Max(-1, Math.Min(1, x)), Math.Max(-1, Math.Min(1, y))); }

        public int Gemalt { get; private set; } public double Mindestens;
        void Bild(object o, EventArgs e)
        {
            double t = ((RenderingEventArgs)e).RenderingTime.TotalSeconds; if (letzter < 0) letzter = t; double dt = t - letzter; if (dt <= 0 || dt < Takt) return; letzter = t; Gemalt++; Malen(Math.Min(.1, dt));
        }

        /// <summary>Ein Bild malen. dt = 0 malt den jetzigen Augenblick noch einmal.</summary>
        public void Malen(double dt)
        {
            zeit += dt; double w = ActualWidth, h = ActualHeight; if (szene == null || w < 2 || h < 2) return; double z = 1 - Math.Exp(-dt * 3.2); blick = new Point(blick.X + (maus.X * MausTiefe - blick.X) * z, blick.Y + (maus.Y * MausTiefe - blick.Y) * z);
            var k = Jetzt = Regie(zeit); double seiten = w / h, sx = 1, sy = 1; if (seiten < szene.Seiten) sx = seiten / szene.Seiten; else sy = szene.Seiten / seiten; sx /= k.Naehe; sy /= k.Naehe;
            // was nicht ins Fenster passt, fällt eher links und oben weg: rechts steht das Moped
            double fx = k.X * .012 + blick.X * -.0075, fy = k.Y * .012 + blick.Y * -.005, ox = (1 - sx) * .60 + k.X * .02 - blick.X * .0035, oy = (1 - sy) * .62 + k.Y * .02 - blick.Y * .003; ox = Math.Max(0, Math.Min(1 - sx, ox)); oy = Math.Max(0, Math.Min(1 - sy, oy));
            // im Shader liegen die vier Bilder in einer Textur, darum alles halbiert; .45 ist die Tiefe, die stehen bleibt
            const double rand = .9985; effekt.Ausschnitt = new Point4D(sx * .5 * rand, sy * .5 * rand, (ox - fx * .45) * .5 * rand + .0004, (oy - fy * .45) * .5 * rand + .0004); effekt.Fahrt = new Point4D(fx * .5, fy * .5, k.Rauch * .55, k.Hell);
            effekt.Licht = new Point4D(k.Grund, k.Streif, k.Strich, k.Lampe); effekt.Streif = new Point4D(k.Band, 6.5, k.BandStaerke, .30);
            var p = Ort(szene.Auspuff, sx, sy, ox, oy, fx, fy); effekt.Rauch = new Point4D(p.X - .05, p.Y - .06, zeit * .021 % 2, zeit * .034 % 2);
            var l = Ort(szene.Lampe, sx, sy, ox, oy, fx, fy); schein.Zeigen(l.X * w, l.Y * h, Math.Max(w / 1280, h / 760) * k.Naehe, k.Schein * k.Hell);
        }
        static Point Ort(Point p, double sx, double sy, double ox, double oy, double fx, double fy) { return new Point((p.X - ox - fx * .2) / sx, (p.Y - oy - fy * .2) / sy); }
    }

    /// <summary>Schein um den Scheinwerfer: weicher Hof, heller Kern, ein flacher Streifen wie in einem alten Objektiv.</summary>
    sealed class Schein : FrameworkElement
    {
        readonly TranslateTransform ort = new TranslateTransform(-5000, 0); readonly ScaleTransform groesse = new ScaleTransform(1, 1);
        public Schein() { var g = new TransformGroup(); g.Children.Add(groesse); g.Children.Add(ort); RenderTransform = g; IsHitTestVisible = false; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Top; }
        public void Zeigen(double x, double y, double m, double staerke) { Opacity = Math.Max(0, Math.Min(1, staerke)); Visibility = staerke > .004 ? Visibility.Visible : Visibility.Collapsed; ort.X = x; ort.Y = y; groesse.ScaleX = groesse.ScaleY = m * (.86 + .14 * Math.Min(1.4, staerke)); }
        static Brush Hof(params object[] s) { var b = new RadialGradientBrush(); for (int i = 0; i < s.Length; i += 2) b.GradientStops.Add(new GradientStop(Farbe.C((string)s[i]), (double)s[i + 1])); b.Freeze(); return b; }
        static readonly Brush weit = Hof("#38FFD9A0", 0.0, "#22FFC887", .18, "#0EFFB868", .45, "#00FFB060", 1.0), kern = Hof("#F2FFFDF6", 0.0, "#B8FFF2DA", .16, "#48FFDCA6", .42, "#00FFC070", 1.0), flach = Hof("#B0FFF4E0", 0.0, "#40FFE2B8", .22, "#12FFD79C", .55, "#00FFC070", 1.0);
        protected override void OnRender(DrawingContext d) { var o = new Point(); d.DrawEllipse(weit, null, o, 330, 300); d.DrawEllipse(flach, null, new Point(20, 0), 470, 3.4); d.DrawEllipse(flach, null, new Point(0, 0), 210, 9); d.DrawEllipse(kern, null, o, 62, 62); }
    }
}
