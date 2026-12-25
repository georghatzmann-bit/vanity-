// Kleine Helfer der Oberfläche: Bewegungen, Seiten, der Ring um das Download-Zeichen und die Tempokurve.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace ZweitaktSetup
{
    static class Beweg
    {
        /// <summary>Weniger Bewegung: Einstellung im Launcher, in Windows abgeschaltete Animationen, Bildprobe oder ein PC ohne Grafikbeschleunigung.</summary>
        public static bool Ruhig;
        public static readonly IEasingFunction Aus = Fest(new CubicEase { EasingMode = EasingMode.EaseOut }), Hart = Fest(new PowerEase { Power = 5, EasingMode = EasingMode.EaseOut }), Rein = Fest(new CubicEase { EasingMode = EasingMode.EaseIn }), Beide = Fest(new SineEase { EasingMode = EasingMode.EaseInOut });
        static T Fest<T>(T f) where T : Freezable { f.Freeze(); return f; }

        public static void Los(IAnimatable o, DependencyProperty p, double? von, double nach, double ms, double ab = 0, IEasingFunction e = null, Action danach = null)
        {
            if (Ruhig) { o.BeginAnimation(p, null); ((DependencyObject)o).SetValue(p, nach); if (danach != null) danach(); return; }
            var a = new DoubleAnimation(nach, TimeSpan.FromMilliseconds(ms)) { From = von, BeginTime = TimeSpan.FromMilliseconds(ab), EasingFunction = e ?? Aus }; if (von.HasValue && ab > 0) ((DependencyObject)o).SetValue(p, von.Value);
            if (danach != null) a.Completed += (s, x) => danach(); o.BeginAnimation(p, a);
        }
        public static void Blende(UIElement o, double nach, double ms, double ab = 0, Action danach = null) { if (nach > 0) o.Visibility = Visibility.Visible; Los(o, UIElement.OpacityProperty, null, nach, ms, ab, Aus, danach); }
        /// <summary>Herein: von unten oder der Seite, leicht versetzt.</summary>
        public static void Rein_(UIElement o, double x, double y, double ms, double ab)
        {
            var t = o.RenderTransform as TranslateTransform; if (t == null || t.IsFrozen) o.RenderTransform = t = new TranslateTransform(); Los(o, UIElement.OpacityProperty, 0, 1, ms, ab, Aus); Los(t, TranslateTransform.XProperty, x, 0, ms, ab, Aus); Los(t, TranslateTransform.YProperty, y, 0, ms, ab, Aus);
        }
        public static void Sicht(this UIElement o, bool da) { var v = da ? Visibility.Visible : Visibility.Collapsed; if (o.Visibility != v) o.Visibility = v; }
        public static double Weich(double x) { x = Math.Max(0, Math.Min(1, x)); return x * x * (3 - 2 * x); }
        /// <summary>0 vor a, 1 nach b, dazwischen weich.</summary>
        public static double Stufe(double t, double a, double b) { return Weich((t - a) / (b - a)); }
    }

    /// <summary>Eine Seite im Fenster. Zeigen kommt bei jeder Änderung des Zustands, auch wenn die Seite gerade nicht zu sehen ist.</summary>
    public class Seite : UserControl
    {
        protected static Fenster F { get { return Fenster.Hier; } }
        public virtual void Zeigen(Zustand z) { }
        public virtual void Betreten() { }
        public virtual void Verlassen() { }
        /// <summary>Teile, die beim Betreten nacheinander hereinkommen.</summary>
        public virtual IEnumerable<UIElement> Teile { get { yield break; } }
        public virtual bool Taste(System.Windows.Input.Key k) { return false; }
    }

    /// <summary>Fortschritt als dünner Ring um das Download-Zeichen in der Leiste.</summary>
    public sealed class Ring : FrameworkElement
    {
        double wert; public double Wert { get { return wert; } set { if (Math.Abs(wert - value) < .002) return; wert = value; InvalidateVisual(); } }
        protected override void OnRender(DrawingContext d)
        {
            double r = ActualWidth / 2; if (r <= 0) return; var m = new Point(r, r); d.DrawEllipse(null, Farbe.P(Color.FromArgb(36, 255, 255, 255), 2.4), m, r - 1.5, r - 1.5); double w = Math.Max(.004, Math.Min(.9999, wert)) * 2 * Math.PI - Math.PI / 2;
            var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(r, 1.5), false, false); c.ArcTo(new Point(r + Math.Cos(w) * (r - 1.5), r + Math.Sin(w) * (r - 1.5)), new Size(r - 1.5, r - 1.5), 0, wert > .5, SweepDirection.Clockwise, true, false); } d.DrawGeometry(null, Farbe.P(Farbe.Akzent, 2.4, true), g);
        }
    }

    /// <summary>Tempo der letzten Minute. Der höchste Wert steht dran, sonst sagt eine Kurve nichts.</summary>
    public sealed class Kurve : FrameworkElement
    {
        double[] werte = new double[0]; double skala = 1; public Func<double, string> Beschriftung = x => "";
        public void Setzen(double[] w) { werte = w; double max = w.Length == 0 ? 1 : Math.Max(1, w.Max()); skala += (max * 1.15 - skala) * (skala <= 1 ? 1 : .25); InvalidateVisual(); }
        protected override void OnRender(DrawingContext d)
        {
            double b = ActualWidth, h = ActualHeight - 1; if (b <= 0 || h <= 0) return; for (int i = 0; i <= 3; i++) { double y = Math.Round(h * i / 3) + .5; d.DrawLine(Farbe.P(Color.FromArgb((byte)(i == 3 ? 46 : 18), 255, 255, 255), 1), new Point(0, y), new Point(b, y)); }
            if (werte.Length < 2) return; const int n = 120; Func<int, Point> p = i => new Point(b - (werte.Length - 1 - i) * b / (n - 1), h - h * Math.Min(1, werte[i] / skala));
            var linie = new StreamGeometry(); var voll = new StreamGeometry(); using (var c = linie.Open()) using (var f = voll.Open())
            {
                c.BeginFigure(p(0), false, false); f.BeginFigure(new Point(p(0).X, h), true, true); f.LineTo(p(0), false, false); for (int i = 1; i < werte.Length; i++) { c.LineTo(p(i), true, true); f.LineTo(p(i), false, true); }
                f.LineTo(new Point(b, h), false, false);
            }
            var v = new LinearGradientBrush(Farbe.Akzent.Mit(.34), Farbe.Akzent.Mit(0), 90); v.Freeze(); d.DrawGeometry(v, null, voll); d.DrawGeometry(null, Farbe.P(Farbe.Akzent, 2, true), linie); var e = p(werte.Length - 1); d.DrawEllipse(Farbe.B(Farbe.Akzent.Mit(.25)), null, e, 7, 7); d.DrawEllipse(Farbe.B(Farbe.Hell), null, e, 3, 3);
        }
    }
}
