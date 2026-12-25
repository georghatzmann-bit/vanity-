using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace ZweitaktSetup.Seiten
{
    public partial class SeiteGarage : Seite
    {
        readonly List<Moped> alle = Garage.Alle; int nr = -1; bool gebaut;
        public SeiteGarage()
        {
            InitializeComponent(); Spiegel.RenderTransform = new ScaleTransform(1, -1); SizeChanged += (s, e) => Halle_();
            foreach (var w in new[] { "PS", "Nm", "km/h", "Gänge", "kg", "gebaut" }) { var p = new StackPanel { Margin = new Thickness(0, 0, 0, 14) }; p.Children.Add(new TextBlock { Style = (Style)FindResource("Zahl"), FontSize = 28 }); p.Children.Add(new TextBlock { Text = w, Style = (Style)FindResource("Hinweis"), LineHeight = 16 }); Werte.Children.Add(p); }
        }
        void Halle_()
        {
            double b = ActualWidth, h = ActualHeight, boden = h - 206; Canvas.SetTop(Boden, boden); Boden.Width = b; Boden.Height = Math.Max(0, h - boden); foreach (var l in new[] { Leuchte1, Leuchte2 }) l.Height = Math.Max(0, boden + 80); Canvas.SetLeft(Leuchte1, b * .56); Canvas.SetLeft(Leuchte2, b * .56 + 46); Hof.Width = b * .8; Hof.Height = h * 1.1; Canvas.SetLeft(Hof, b * .22); Canvas.SetTop(Hof, -h * .22);
            // der Spiegel hängt an der Reifenkante: 6 % über dem unteren Bildrand
            double fb = Math.Max(0, Math.Min(Math.Max(200, b - 390), (h - 215) / .6 * 1.02)); Foto.Width = Spiegel.Width = fb; Spiegel.Margin = new Thickness(0, 0, 0, -fb * .6 * .885); Buehnchen.Margin = new Thickness(-36, 0, -16, 4);
        }
        void Bauen()
        {
            if (gebaut) return; gebaut = true; for (int i = 0; i < alle.Count; i++)
            {
                int n = i; var bild = new Image { Height = 62, Margin = new Thickness(0, 0, 0, 4) }; var knopf = new RadioButton { Style = (Style)FindResource("Eintrag"), HorizontalContentAlignment = HorizontalAlignment.Center, GroupName = "moped", Height = 80, Margin = new Thickness(3, 0, 3, 0), Content = bild }; AutomationProperties.SetName(knopf, alle[i].Name); knopf.Checked += (s, e) => Zeige(n); knopf.Click += (s, e) => Klang.Spiele("klick", .5f); knopf.MouseEnter += (s, e) => Klang.Spiele("hover", .4f); Streifen.Children.Add(knopf); Garage.BildHolen(alle[i].Id, 260, b => bild.Source = b);
            }
        }
        public void Aufschlagen(string id) { Bauen(); int i = Math.Max(0, alle.FindIndex(m => m.Id == id)); if (alle.Count > 0) ((RadioButton)Streifen.Children[i]).IsChecked = true; }
        public override void Betreten() { Bauen(); var f = Fahrer.Lesen(); if (nr < 0) Aufschlagen(Garage.Finde(f.Moped) != null ? f.Moped : "s51"); else Marke(); }
        public override IEnumerable<UIElement> Teile { get { return new UIElement[] { Text, Streifen }; } }
        public override bool Taste(Key k) { if (k == Key.Left) { Weiter(-1); return true; } if (k == Key.Right) { Weiter(1); return true; } return false; }
        void Weiter(int d) { Klang.Spiele("schritt", .5f); int i = (nr + d + alle.Count) % alle.Count; var r = (RadioButton)Streifen.Children[i]; r.IsChecked = true; if (Streifen.IsKeyboardFocusWithin) r.Focus(); }
        void Zurueck_Click(object s, RoutedEventArgs e) { Weiter(-1); }
        void Vor_Click(object s, RoutedEventArgs e) { Weiter(1); }
        void Marke() { var f = Fahrer.Lesen(); var m = alle[nr]; bool start = f.Da && f.Start == m.Id, jetzt = f.Da && f.Moped == m.Id; Meins.Visibility = start || jetzt ? Visibility.Visible : Visibility.Hidden; MeinsText.Text = start ? "Dein Startmoped" : "Fährst du gerade"; }

        void Zeige(int i)
        {
            int alt = nr; nr = i; var m = alle[i]; double seite = alt < 0 || i > alt ? 1 : -1; Marke(); Gross.Text = m.Kurz; Gross.FontSize = m.Kurz.Length > 6 ? 232 : m.Kurz.Length > 4 ? 280 : 330; NameText.Text = m.Name.ToUpper(SeiteStart.Deutsch); Motor.Text = m.Motor; Satz.Text = m.Text;
            var w = new[] { m.Ps.ToString("0.#", SeiteStart.Deutsch), m.Nm.ToString("0.#", SeiteStart.Deutsch), m.Vmax.ToString("0"), m.Gaenge == 0 ? "keine" : m.Gaenge.ToString(), m.Gewicht.ToString("0.#", SeiteStart.Deutsch), m.Bauzeit }; for (int k = 0; k < 6; k++) { var t = (TextBlock)((StackPanel)Werte.Children[k]).Children[0]; t.Text = w[k]; t.FontSize = w[k].Length > 6 ? 21 : 28; }
            Action<System.Windows.Media.Imaging.BitmapSource> rein = b => { if (nr != i) return; Foto.Source = Spiegel.Source = b; Beweg.Rein_(Buehnchen, 90 * seite, 0, 300, 0); };
            if (alt < 0 || Beweg.Ruhig) { Garage.BildHolen(m.Id, 0, rein); return; }
            Beweg.Rein_(Text, 16 * seite, 0, 220, 60); Beweg.Los(Gross, OpacityProperty, 0, 1, 420, 60); Beweg.Los(Buehnchen.RenderTransform, TranslateTransform.XProperty, null, -110 * seite, 130, 0, Beweg.Rein); Beweg.Los(Buehnchen, OpacityProperty, null, 0, 130, 0, Beweg.Rein, () => Garage.BildHolen(m.Id, 0, rein));
        }
    }
}
