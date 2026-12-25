using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;

namespace ZweitaktSetup.Seiten
{
    public partial class SeiteNeu : Seite
    {
        // Hat die Version ein eigenes Bild, kommt es aus der Ablage. Bis dahin und ohne Netz steht dort eins der Mopeds
        static string Passend(string v, int i) { v = Kurz(v); return v == "0.2" ? "beta" : v == "0.1.1" ? "schwalbe" : v == "0.1" ? "s51" : new[] { "eride", "s51", "beta", "schwalbe" }[i % 4]; }
        IReadOnlyList<Neues> neu = new Neues[0]; string gezeigt = "?", hat = ""; int nr = -1;
        public SeiteNeu() { InitializeComponent(); }
        internal static string Kurz(string v) { return v.EndsWith(".0") && v.Count(c => c == '.') == 2 ? v.Substring(0, v.Length - 2) : v; }
        public override IEnumerable<UIElement> Teile { get { return new UIElement[] { Liste, Rahmen, Rolle }; } }

        public override void Zeigen(Zustand z)
        {
            var k = string.Join("|", z.Neuigkeiten.Select(n => n.Version + n.Bild + n.Punkte.Count)) + "/" + z.Installiert; if (k == gezeigt) return; gezeigt = k; neu = z.Neuigkeiten; hat = z.Installiert; Liste.Children.Clear(); nr = -1; Leer.Sicht(neu.Count == 0); Rechts.Sicht(neu.Count > 0);
            for (int i = 0; i < neu.Count; i++)
            {
                int n = i; var p = new StackPanel { Margin = new Thickness(18, 8, 12, 9) }; var kopf = new DockPanel(); if (Kurz(neu[i].Version) == Kurz(hat)) { var h = new TextBlock { Text = "installiert", FontFamily = (FontFamily)FindResource("Inter"), FontSize = 12, Foreground = (Brush)FindResource("Akzent"), VerticalAlignment = VerticalAlignment.Center }; DockPanel.SetDock(h, Dock.Right); kopf.Children.Add(h); } kopf.Children.Add(new TextBlock { Text = Kurz(neu[i].Version), FontFamily = Farbe.Barlow, FontWeight = FontWeights.Bold, FontSize = 24 }); p.Children.Add(kopf); var unter = Tag_(neu[i].Datum); if (unter.Length > 0) p.Children.Add(new TextBlock { Text = unter, FontFamily = (FontFamily)FindResource("Inter"), FontWeight = FontWeights.Normal, FontSize = 12.5, Opacity = .8 });
                var r = new RadioButton { Style = (Style)FindResource("Eintrag"), GroupName = "version", Margin = new Thickness(-2, 0, 0, 5), Content = p }; AutomationProperties.SetName(r, "Version " + neu[i].Version); r.Checked += (s, e) => Zeige(n); r.Click += (s, e) => Klang.Spiele("klick", .5f); Liste.Children.Add(r);
            }
            if (neu.Count > 0) ((RadioButton)Liste.Children[0]).IsChecked = true;
        }
        static string Tag_(string d) { DateTime t; return DateTime.TryParseExact(d, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out t) ? t.ToString("d. MMMM yyyy", SeiteStart.Deutsch) : ""; }

        async void Zeige(int i)
        {
            bool erst = nr < 0; nr = i; var n = neu[i]; Nummer.Text = Kurz(n.Version); var t = Tag_(n.Datum); Datum.Text = t; Datum.Sicht(t.Length > 0); Punkte.Children.Clear(); Rolle.ScrollToTop(); int k = 0;
            foreach (var x in n.Punkte)
            {
                var g = new DockPanel { Margin = new Thickness(0, 0, 0, 11) }; var s = new Rectangle { Width = 4, Height = 14, RadiusX = 1, RadiusY = 1, Fill = (Brush)FindResource("Akzent"), Margin = new Thickness(4, 4.5, 16, 0), VerticalAlignment = VerticalAlignment.Top, RenderTransform = new SkewTransform(-14, 0) }; DockPanel.SetDock(s, Dock.Left); g.Children.Add(s); g.Children.Add(new TextBlock { Text = x, Style = (Style)FindResource("Fliess"), MaxWidth = 760, HorizontalAlignment = HorizontalAlignment.Left }); Punkte.Children.Add(g); if (!erst && !Beweg.Ruhig && k < 12) Beweg.Rein_(g, 0, 10, 200, 30 + 25 * k++);
            }
            var szene = Passend(n.Version, i); try { var b = App.S.Bilder.Length > 0 ? Standbild.Von(szene, 1000) : await System.Threading.Tasks.Task.Run(() => Standbild.Von(szene, 1000)); if (nr != i) return; Foto.ImageSource = b; Beweg.Los(Foto, Brush.OpacityProperty, 0, 1, erst ? 160 : 260); } catch (Exception x) { App.Sys.Protokoll("Standbild " + szene + ": " + x.Message); }
            if (n.Bild.Length > 0 && App.S.Bilder.Length == 0) try { var p = await App.Z.Zusatz(n.Bild); if (p != null && nr == i) { using (var d = File.OpenRead(p)) Foto.ImageSource = Beilage.Bild(d); } } catch (Exception x) { App.Sys.Protokoll("Bild " + n.Bild + ": " + x.Message); }
        }
    }
}
