// Der Startfilm: drei Einstellungen in sechs Sekunden. Erst der Motor im Dunkeln und zwei Tritte, dann geht der Scheinwerfer an, dann steht das Moped da.
// Danach wandert der Schriftzug weg und dieselbe Einstellung ist die Startseite. Zeiten passen zu anspringen (eine echte Schwalbe: Tritte bei 0,10 und 0,92, läuft ab 1,88, Gasstoß um 3,60) und auftakt (Schlag bei 0,62).
using System;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace ZweitaktSetup
{
    public sealed class Auftakt : Grid
    {
        const double Kick = .45, S2 = 2.30, S3 = 3.75, Ende = 5.75;          // S2: geschnitten wird, wenn sie anspringt. Der Scheinwerfer geht mit dem Motor an, wie beim Vorbild
        const double Tritt1 = Kick + .10, Tritt2 = Kick + .92, Lauf = Kick + 1.88, Gas = Kick + 3.60;
        readonly TextBlock w1 = Wort("ZWEITAKT", 118, Farbe.Text), w2 = Wort("HEIMSHEIM", 118, Farbe.Akzent); readonly StackPanel block = new StackPanel { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left }; readonly Border strich = new Border { Height = 7, CornerRadius = new CornerRadius(2), Background = Farbe.B(Farbe.Akzent), HorizontalAlignment = HorizontalAlignment.Left, Width = 0, Margin = new Thickness(-4, 20, 0, 0), RenderTransform = new SkewTransform(-24, 0) };
        readonly TextBlock weiter = new TextBlock { Text = "Klick oder Taste: weiter", FontSize = 13, Foreground = Farbe.B(Farbe.Text3), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 28, 22), Opacity = 0 };
        double masstab = 1; public double Masstab { set { masstab = value; block.LayoutTransform = new ScaleTransform(value, value); block.Margin = new Thickness(128 * value, 0, 0, 40 * value); } }

        static TextBlock Wort(string t, double g, Color f) { return new TextBlock { Text = t, FontFamily = Farbe.Barlow, FontWeight = FontWeights.Black, FontStyle = FontStyles.Italic, FontSize = g, LineHeight = g * .80, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, Foreground = Farbe.B(f), RenderTransformOrigin = new Point(0, 1), Opacity = 0 }; }
        public Auftakt()
        {
            Background = Brushes.Transparent; weiter.FontFamily = (FontFamily)Application.Current.TryFindResource("Inter"); foreach (var w in new[] { w1, w2 }) { var g = new TransformGroup(); g.Children.Add(new SkewTransform()); g.Children.Add(new TranslateTransform()); w.RenderTransform = g; block.Children.Add(w); } block.Children.Add(strich); Children.Add(block); Children.Add(weiter); Masstab = 1;
        }

        static double Flacker(double t) { return t < 0 ? 0 : t < .05 ? 1.6 : t < .12 ? .1 : t < .19 ? 1.2 : t < .30 ? .3 : t < .36 ? 1.35 : 1; }
        static double Stoss(double t, double k) { return t < 0 ? 0 : k * Math.Exp(-t * 7) * Math.Sin(t * 58); }

        /// <summary>Was zur Zeit t zu sehen ist. Eigene Funktion, damit die Bildprobe jeden Augenblick malen kann.</summary>
        public static Stimmung Film(double t)
        {
            var k = new Stimmung { Hell = 1, Band = -1, Naehe = 1.06 }; double beben = Stoss(t - Tritt1, 1.6) + Stoss(t - Tritt2, 1.9) + Stoss(t - Tritt2 - .33, 1.1) + Stoss(t - Lauf, 2.6) + Stoss(t - Gas + .15, 1.8), laeuft = Beweg.Stufe(t, Lauf, Lauf + .18); Func<double, double, double> glocke = (m, b) => Math.Exp(-Math.Pow((t - m) / b, 2));
            if (t < S2)
            {
                k.Naehe = 1.24 - .075 * t; k.X = -.8 + .5 * t; k.Grund = .10 + .16 * Beweg.Stufe(t, .1, 1.8); k.Streif = .05 * Beweg.Stufe(t, 0, 1); double f = (t - .15) / 1.75; if (f > 0 && f < 1) { k.Band = -.2 + 1.7 * f; k.BandStaerke = 1.5 * Math.Sin(Math.PI * f); }
                k.Strich = .50 * Math.Max(Math.Exp(-Math.Max(0, t - Tritt1) * 6) * (t > Tritt1 ? 1 : 0), Math.Exp(-Math.Max(0, t - Tritt2) * 4) * (t > Tritt2 ? 1.2 : 0)) + .30 * Beweg.Stufe(t, Lauf - .35, Lauf) * (.75 + .25 * Math.Sin(t * 55)); k.Hell = Beweg.Stufe(t, .05, .5);
            }
            else if (t < S3)
            {
                double l = t - S2, an = Flacker(l - .04); k.Naehe = 1.20 - .055 * l; k.X = .6 - .45 * l; k.Y = .1; k.Grund = .30; k.Streif = .16; k.Strich = .42; double gas = glocke(Lauf + .22, .30) + .55 * glocke(Gas, .35); k.Lampe = .75 * an * (1 + .5 * gas); k.Schein = an * (.72 + .5 * gas); double f = (l - .1) / 1.2; if (f > 0 && f < 1) { k.Band = 1.35 - 1.6 * f; k.BandStaerke = .8 * Math.Sin(Math.PI * f); }
            }
            else
            {
                double l = t - S3, ruhe = Beweg.Stufe(l, .2, 2.0); var r = Stimmung.Ruhe; k.Naehe = 1.062 + .20 * Math.Pow(1 - Math.Min(1, l / 1.9), 3) + .006; k.Strich = r.Strich * Flacker(l) * (1 + .5 * Math.Exp(-l * 3)); k.Grund = r.Grund * (.3 + .7 * ruhe); k.Streif = r.Streif * Beweg.Stufe(l, .15, 1.2); double gas = glocke(Gas, .38); k.Lampe = r.Lampe * (1 + .35 * gas); k.Schein = r.Schein * (1 + .4 * Math.Exp(-l * 2.4) + .3 * gas); k.Rauch = r.Rauch * Beweg.Stufe(l, .4, 2.2);
                double f = (l - .35) / 1.5; if (f > 0 && f < 1) { k.Band = -.2 + 1.75 * f; k.BandStaerke = 1.9 * Math.Sin(Math.PI * f); }
            }
            k.Y += beben * .55; k.X += beben * .3 + laeuft * .05 * Math.Sin(t * 71); k.Y += laeuft * .05 * Math.Sin(t * 83); return k;
        }
        public static string Szenenname(double t, string erste) { return t < S2 ? "motor" : t < S3 ? "kopf" : erste; }

        /// <summary>Spielt den Film. Endet nach gut sechs Sekunden oder beim ersten Klick. Danach steht die Szene erste auf der Bühne.</summary>
        public async Task Spielen(Buehne b, Task<Szene> motor, Task<Szene> kopf, Task<Szene> erste, Action einblenden)
        {
            var halt = new TaskCompletionSource<bool>(); var f = Window.GetWindow(this); MouseButtonEventHandler klick = (s, e) => { halt.TrySetResult(true); e.Handled = true; }; KeyEventHandler taste = (s, e) => { halt.TrySetResult(true); e.Handled = true; }; f.PreviewMouseDown += klick; f.PreviewKeyDown += taste; Visibility = Visibility.Visible; Cursor = Cursors.None;
            try
            {
                await Task.WhenAny(Task.WhenAll(motor, kopf), halt.Task); double ab = 0; int teil = 0;
                if (!halt.Task.IsCompleted)
                {
                    b.MausTiefe = 0; b.Regie = t => Film(0); b.Setzen(await motor); ab = b.Zeit; b.Regie = t =>
                    {
                        double l = t - ab;
                        if (teil == 0 && l >= Kick - .02) { teil = 1; Klang.Spiele("anspringen", .85f); }
                        if (teil == 1 && l >= S2) { teil = 2; b.Setzen(kopf.Result); }
                        if (teil == 2 && l >= S3 - .62) { teil = 3; Klang.Spiele("auftakt", .75f); }
                        if (teil == 3 && l >= S3 && !erste.IsCompleted) { ab = t - S3 + .01; l = S3 - .01; }          // Platte zu langsam: die Einstellung davor steht kurz länger
                        if (teil == 3 && l >= S3) { teil = 4; b.Setzen(erste.Result); Schriftzug(); }
                        return Film(l);
                    };
                    Beweg.Los(weiter, OpacityProperty, 0, .8, 500, 900); b.Starten(); while (!halt.Task.IsCompleted && b.Zeit - ab < Ende) await Task.WhenAny(halt.Task, Task.Delay(30));
                }
                if (halt.Task.IsCompleted && teil < 4) { b.Setzen(await erste); ab = b.Zeit - S3 - 1.2; teil = 4; b.Regie = t => Film(t - ab); }
            }
            finally { f.PreviewMouseDown -= klick; f.PreviewKeyDown -= taste; Cursor = null; b.MausTiefe = 1; }
            // Der Schriftzug geht zur Seite, die Startseite kommt an seine Stelle
            foreach (var w in new[] { w1, w2 }) Beweg.Los(((TransformGroup)w.RenderTransform).Children[1], TranslateTransform.XProperty, null, -150 * masstab, 260, w == w2 ? 40 : 0, Beweg.Rein); Beweg.Los(strich, WidthProperty, null, 0, 200, 0, Beweg.Rein); Beweg.Los(this, OpacityProperty, null, 0, 260, 30, Beweg.Rein, () => Visibility = Visibility.Collapsed); await Task.Delay(170); einblenden();
        }

        /// <summary>Für die Bildprobe: der Schriftzug, wie er zur Zeit t steht.</summary>
        internal void Stellen(double t)
        {
            double l = t - S3; int i = 0; foreach (var w in new[] { w1, w2 }) { var g = (TransformGroup)w.RenderTransform; double f = Math.Max(0, Math.Min(1, (l - .04 - .09 * i++) / .42)), e = 1 - Math.Pow(1 - f, 5); w.Opacity = f > 0 ? 1 : 0; ((TranslateTransform)g.Children[1]).X = -760 * (1 - e); ((SkewTransform)g.Children[0]).AngleX = f > 0 && f < 1 ? -26 * (1 - f) : 0; } strich.Width = 470 * Beweg.Stufe(l, .33, .85);
        }

        public void Schriftzug()
        {
            int i = 0; foreach (var w in new[] { w1, w2 })
            {
                var g = (TransformGroup)w.RenderTransform; double ab = 40 + 90 * i++; Beweg.Los(w, OpacityProperty, 0, 1, 90, ab); Beweg.Los(g.Children[1], TranslateTransform.XProperty, -760, 0, 420, ab, Beweg.Hart);
                if (Beweg.Ruhig) continue; var k = new System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames { BeginTime = TimeSpan.FromMilliseconds(ab) }; foreach (var x in new[] { new[] { 0, -30.0 }, new[] { 210, -12.0 }, new[] { 330, 8.0 }, new[] { 480, -3.0 }, new[] { 650, 0.0 } }) k.KeyFrames.Add(new System.Windows.Media.Animation.EasingDoubleKeyFrame(x[1], System.Windows.Media.Animation.KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(x[0])), Beweg.Aus)); ((SkewTransform)g.Children[0]).BeginAnimation(SkewTransform.AngleXProperty, k);
            }
            Beweg.Los(strich, WidthProperty, 0, 470, 520, 330, Beweg.Hart);
        }
    }
}
