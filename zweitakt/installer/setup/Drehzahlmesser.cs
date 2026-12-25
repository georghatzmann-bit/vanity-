// Fortschritt als Drehzahlmesser. Die Nadel hat Masse und Dämpfung, zittert leicht wie an einem laufenden Einzylinder,
// der rote Bereich beginnt kurz vor fertig. Am Ende fährt sie dieselbe Drehzahlkurve ab, die man beim Anspringen hört.
using System;
using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace ZweitaktSetup
{
    static class Farbe
    {
        public static Color C(string h) { return (Color)ColorConverter.ConvertFromString(h); }
        public static readonly Color Nacht = C("#0A0C10"), Flaeche = C("#171B21"), Flaeche3 = C("#2A303A"), Text = C("#E8EAF0"), Text2 = C("#A3AAB8"), Text3 = C("#6C7484"), Akzent = C("#FFB020"), Hell = C("#FFC65A"), Rot = C("#FF5A55");
        public static Color Mit(this Color c, double a) { return Color.FromArgb((byte)(255 * Math.Max(0, Math.Min(1, a))), c.R, c.G, c.B); }
        public static SolidColorBrush B(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }
        public static Pen P(Color c, double d, bool rund = false) { var p = new Pen(B(c), d); if (rund) p.StartLineCap = p.EndLineCap = PenLineCap.Round; p.Freeze(); return p; }
        public static readonly FontFamily Barlow = new FontFamily(new Uri("pack://application:,,,/"), "./schrift/#Barlow Condensed");
    }

    /// <summary>Unbewegtes Zifferblatt; liegt als fertiges Bild im Zwischenspeicher.</summary>
    sealed class Zifferblatt : FrameworkElement
    {
        protected override void OnRender(DrawingContext d)
        {
            double r = ActualWidth / 2; if (r <= 0) return; var m = new Point(r, r); double e = r / 200;
            var schale = new RadialGradientBrush { GradientOrigin = new Point(.5, .30), Center = new Point(.5, .5), RadiusX = .5, RadiusY = .5 };
            schale.GradientStops.Add(new GradientStop(Farbe.C("#F21A1E26"), 0)); schale.GradientStops.Add(new GradientStop(Farbe.C("#F20E1116"), .72)); schale.GradientStops.Add(new GradientStop(Farbe.C("#F8090B0F"), 1)); schale.Freeze();
            var ring = new LinearGradientBrush { StartPoint = new Point(.2, 0), EndPoint = new Point(.8, 1) };
            foreach (var s in new[] { new[] { "0", "#FFDDE2EC" }, new[] { ".22", "#FF6A7180" }, new[] { ".48", "#FF23272F" }, new[] { ".74", "#FF4A505C" }, new[] { "1", "#FFA9B0BE" } }) ring.GradientStops.Add(new GradientStop(Farbe.C(s[1]), double.Parse(s[0], CultureInfo.InvariantCulture))); ring.Freeze();
            d.DrawEllipse(schale, null, m, 197 * e, 197 * e); var rp = new Pen(ring, 5 * e); rp.Freeze(); d.DrawEllipse(null, rp, m, 194 * e, 194 * e); d.DrawEllipse(null, Farbe.P(Color.FromArgb(150, 0, 0, 0), 5 * e), m, 189 * e, 189 * e); d.DrawEllipse(null, Farbe.P(Color.FromArgb(26, 255, 255, 255), 1), m, 186 * e, 186 * e);
            d.DrawGeometry(null, Farbe.P(Color.FromArgb(20, 255, 255, 255), 11 * e), Drehzahlmesser.Bogen(m, 168 * e, 0, Drehzahlmesser.Rotanfang)); d.DrawGeometry(null, Farbe.P(Farbe.Rot.Mit(.34), 11 * e), Drehzahlmesser.Bogen(m, 168 * e, Drehzahlmesser.Rotanfang, 1));
            for (int i = 0; i <= 60; i++)
            {
                double x = i / 60.0; bool gross = i % 5 == 0, rot = x >= Drehzahlmesser.Rotanfang - 1e-6; var v = Drehzahlmesser.Richtung(x);
                d.DrawLine(Farbe.P(rot ? Farbe.Rot : gross ? Farbe.Text : Farbe.Text3, (gross ? 3.2 : 1.4) * e), m + v * 154 * e, m + v * (gross ? 134 : 146) * e);
                if (!gross) continue;
                var t = new FormattedText((i / 5).ToString(), CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Farbe.Barlow, FontStyles.Italic, FontWeights.SemiBold, FontStretches.Normal), 27 * e, Farbe.B(rot ? Farbe.Rot : Farbe.Text2), 2.0);
                var o = m + v * 111 * e; d.DrawText(t, new Point(o.X - t.WidthIncludingTrailingWhitespace / 2, o.Y - t.Height / 2));
            }
            var u = new FormattedText("U/MIN × 1000", CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Farbe.Barlow, FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal), 13 * e, Farbe.B(Farbe.Text3), 2.0); d.DrawText(u, new Point(m.X - u.Width / 2, m.Y + 44 * e));
        }
    }

    sealed class Nadel : FrameworkElement
    {
        public double Wert, Leuchten; public string Mitte = "0", Einheit = "%";
        protected override void OnRender(DrawingContext d)
        {
            double r = ActualWidth / 2; if (r <= 0) return; var m = new Point(r, r); double e = r / 200, w = Math.Max(0, Math.Min(1.02, Wert));
            // Leuchtspur: breiter, schwacher Schein unter einem schmalen, hellen Bogen; im roten Bereich rot
            if (w > .004)
            {
                double g = Math.Min(w, Drehzahlmesser.Rotanfang); var b = Drehzahlmesser.Bogen(m, 168 * e, 0, g);
                for (int i = 0; i < 9; i++) d.DrawGeometry(null, Farbe.P(Farbe.Akzent.Mit(.034 + .016 * Leuchten), (14 + i * 4.2) * e), b); d.DrawGeometry(null, Farbe.P(Farbe.Akzent, 11 * e), b); d.DrawGeometry(null, Farbe.P(Farbe.Hell.Mit(.9), 3 * e), Drehzahlmesser.Bogen(m, 171 * e, 0, g));
                if (w > Drehzahlmesser.Rotanfang) { b = Drehzahlmesser.Bogen(m, 168 * e, Drehzahlmesser.Rotanfang, Math.Min(1, w)); for (int i = 0; i < 8; i++) d.DrawGeometry(null, Farbe.P(Farbe.Rot.Mit(.05), (14 + i * 4) * e), b); d.DrawGeometry(null, Farbe.P(Farbe.Rot, 11 * e), b); }
            }
            // die Striche, an denen die Nadel vorbei ist, leuchten
            for (int i = 0; i <= 60 && i / 60.0 <= w && w > .004; i++) { double x0 = i / 60.0; bool gross = i % 5 == 0; var r0 = Drehzahlmesser.Richtung(x0); d.DrawLine(Farbe.P((x0 >= Drehzahlmesser.Rotanfang - 1e-6 ? Farbe.Rot : gross ? Farbe.C("#FFFFE7BE") : Farbe.Akzent).Mit(gross ? 1 : .8), (gross ? 3.6 : 1.6) * e), m + r0 * 154 * e, m + r0 * (gross ? 133 : 146) * e); }
            var v = Drehzahlmesser.Richtung(w); var q = new Vector(-v.Y, v.X); bool imRoten = w >= Drehzahlmesser.Rotanfang; var farbe = imRoten ? Farbe.Rot : Farbe.Akzent;
            Geometry Form(double l, double b0, double b1, double z) { var s = new StreamGeometry(); using (var c = s.Open()) { c.BeginFigure(m - v * z + q * b0 * .62, true, true); c.LineTo(m + q * b0, true, true); c.LineTo(m + v * l + q * b1, true, true); c.LineTo(m + v * l - q * b1, true, true); c.LineTo(m - q * b0, true, true); c.LineTo(m - v * z - q * b0 * .62, true, true); } s.Freeze(); return s; }
            d.PushTransform(new TranslateTransform(3 * e, 5 * e)); d.DrawGeometry(Farbe.B(Color.FromArgb(110, 0, 0, 0)), null, Form(158 * e, 6.5 * e, 2.2 * e, 30 * e)); d.Pop();
            for (int i = 1; i <= 4; i++) d.DrawGeometry(Farbe.B(farbe.Mit(.05)), null, Form((158 + i) * e, (6 + i * 2.2) * e, (2 + i * 1.7) * e, 28 * e));
            var verlauf = new LinearGradientBrush(farbe, Farbe.C("#FFFFF1D6"), m, m + v * 158 * e) { MappingMode = BrushMappingMode.Absolute }; d.DrawGeometry(verlauf, null, Form(158 * e, 6 * e, 1.8 * e, 30 * e));
            d.DrawEllipse(Farbe.B(Farbe.C("#FF14171D")), Farbe.P(Farbe.C("#FF3A414D"), 1.5 * e), m, 21 * e, 21 * e); d.DrawEllipse(Farbe.B(Farbe.C("#FF20252D")), null, m, 12 * e, 12 * e); d.DrawEllipse(Farbe.B(farbe), null, m, 4 * e, 4 * e);
            var z1 = new FormattedText(Mitte, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Farbe.Barlow, FontStyles.Normal, FontWeights.Bold, FontStretches.Normal), 74 * e, Farbe.B(Farbe.Text), 2.0); z1.SetFontWeight(FontWeights.Bold);
            var z2 = new FormattedText(Einheit, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Farbe.Barlow, FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal), 30 * e, Farbe.B(Farbe.Text2), 2.0);
            if (Einheit.Length == 0) z1.SetFontSize(58 * e); double br = z1.Width + (Einheit.Length > 0 ? 5 * e + z2.Width : 0), x = m.X - br / 2, y = m.Y + (Einheit.Length == 0 ? 80 : 70) * e; d.DrawText(z1, new Point(x, y)); d.DrawText(z2, new Point(x + z1.Width + 5 * e, y + z1.Baseline - z2.Baseline));
        }
    }

    /// <summary>Glas darüber: eine große weiche Spiegelung oben links und eine schmale Lichtkante.</summary>
    sealed class Glas : FrameworkElement
    {
        protected override void OnRender(DrawingContext d)
        {
            double r = ActualWidth / 2; if (r <= 0) return; var m = new Point(r, r); double e = r / 200; var licht = new LinearGradientBrush { StartPoint = new Point(.1, 0), EndPoint = new Point(.62, .72) }; licht.GradientStops.Add(new GradientStop(Farbe.C("#2EFFFFFF"), 0)); licht.GradientStops.Add(new GradientStop(Farbe.C("#0AFFFFFF"), .55)); licht.GradientStops.Add(new GradientStop(Farbe.C("#00FFFFFF"), .8)); licht.Freeze();
            var form = new CombinedGeometry(GeometryCombineMode.Exclude, new EllipseGeometry(m, 183 * e, 183 * e), new EllipseGeometry(new Point(m.X + 96 * e, m.Y + 150 * e), 262 * e, 236 * e)); form.Freeze(); d.DrawGeometry(licht, null, form); d.DrawGeometry(null, Farbe.P(Color.FromArgb(34, 255, 255, 255), 1.4 * e), Drehzahlmesser.Bogen(m, 182 * e, .12, .52));
        }
    }

    public sealed class Drehzahlmesser : Grid
    {
        public const double Rotanfang = 10.0 / 12;
        readonly Zifferblatt blatt = new Zifferblatt(); readonly Nadel nadel = new Nadel(); readonly Random zufall = new Random(7);
        double ziel, wert, tempo, zittern, letzter = -1, kurveSeit = -1, leben = 1; double[][] kurve; bool laeuft; Action kurveFertig;

        // Drehzahl beim Anspringen, an der Aufnahme gemessen, gleiche Zeiten wie in kunst/klang.py (Sekunden, U/min)
        static readonly double[][] Anspringen = { new[] { 0.0, 0.0 }, new[] { .06, 0.0 }, new[] { .20, 1500.0 }, new[] { .50, 900.0 }, new[] { .80, 100.0 }, new[] { .90, 0.0 }, new[] { 1.02, 1600.0 }, new[] { 1.40, 1900.0 }, new[] { 1.60, 2000.0 }, new[] { 1.78, 2900.0 }, new[] { 1.92, 4300.0 }, new[] { 2.12, 4300.0 }, new[] { 2.65, 3950.0 }, new[] { 3.10, 3680.0 }, new[] { 3.30, 4050.0 }, new[] { 3.60, 4450.0 }, new[] { 3.85, 4240.0 }, new[] { 4.15, 3800.0 }, new[] { 4.45, 3420.0 }, new[] { 4.90, 3060.0 }, new[] { 5.6, 2800.0 }, new[] { 7.2, 2550.0 } };

        static readonly CultureInfo deutsch = CultureInfo.GetCultureInfo("de-DE");
        public Drehzahlmesser() { Children.Add(blatt); Children.Add(nadel); Children.Add(new Glas { CacheMode = new BitmapCache(2) }); blatt.CacheMode = new BitmapCache(2); IsHitTestVisible = false; }
        public static double Winkel(double x) { return (135 + 270 * x) * Math.PI / 180; }
        public static Vector Richtung(double x) { double a = Winkel(x); return new Vector(Math.Cos(a), Math.Sin(a)); }
        public static Geometry Bogen(Point m, double r, double a, double b)
        {
            var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(m + Richtung(a) * r, false, false); c.ArcTo(m + Richtung(b) * r, new Size(r, r), 0, (b - a) * 270 > 180, SweepDirection.Clockwise, true, false); } g.Freeze(); return g;
        }

        /// <summary>Angezeigter Stand der Nadel, 0..1</summary>
        public double Wert { get { return wert; } }
        public double Ziel { get { return ziel; } set { ziel = Math.Max(0, Math.Min(1, value)); if (ziel < .5) { kurve = null; nadel.Einheit = fest == null ? "%" : ""; } if (kurve == null) nadel.Mitte = fest ?? ((int)Math.Floor(ziel * 100 + 1e-6)).ToString(); } }
        string fest; /// <summary>Steht der Motor, zeigt die Mitte statt Prozent diesen Text (die Version).</summary>
        public string Fest { set { fest = value; Ziel = ziel; nadel.InvalidateVisual(); } }
        /// <summary>0 = Motor steht (Nadel ruhig), 1 = läuft</summary>
        public double Leben { get { return leben; } set { leben = value; } }

        public void Starten() { if (laeuft) return; laeuft = true; letzter = -1; CompositionTarget.Rendering += Bild; }
        public void Anhalten() { if (!laeuft) return; laeuft = false; CompositionTarget.Rendering -= Bild; }
        public void Stellen(double x) { Ziel = x; wert = ziel; nadel.Wert = wert; nadel.Leuchten = 1; nadel.InvalidateVisual(); }
        public void MotorStarten(Action danach) { kurve = Anspringen; kurveSeit = 0; kurveFertig = danach; }

        void Bild(object s, EventArgs e)
        {
            double t = ((RenderingEventArgs)e).RenderingTime.TotalSeconds; if (letzter < 0) letzter = t; double dt = Math.Min(.05, t - letzter); if (dt <= 0) return; letzter = t;
            double soll = ziel, steif = 38, daempf = 9.5;
            if (kurve != null)
            {
                kurveSeit += dt; int i = 1; while (i < kurve.Length - 1 && kurve[i][0] < kurveSeit) i++; double f = Math.Max(0, Math.Min(1, (kurveSeit - kurve[i - 1][0]) / (kurve[i][0] - kurve[i - 1][0])));
                soll = (kurve[i - 1][1] + (kurve[i][1] - kurve[i - 1][1]) * f) / 12000; steif = 520; daempf = 30;
                nadel.Einheit = "U/min"; nadel.Mitte = (Math.Round(Math.Max(0, wert) * 240) * 50).ToString("#,0", deutsch);
                if (kurveSeit > kurve[kurve.Length - 1][0]) { var a = kurveFertig; kurveFertig = null; if (a != null) a(); }
            }
            for (int k = 0; k < 4; k++) { tempo += ((soll - wert) * steif - tempo * daempf) * dt / 4; wert += tempo * dt / 4; }
            zittern += ((zufall.NextDouble() - .5) * .010 * leben - zittern) * Math.Min(1, dt * 26);
            nadel.Wert = Math.Max(0, wert + zittern * Math.Min(1, wert * 6)); nadel.Leuchten = .5 + .5 * Math.Sin(t * 5.2); nadel.InvalidateVisual();
        }
    }
}
