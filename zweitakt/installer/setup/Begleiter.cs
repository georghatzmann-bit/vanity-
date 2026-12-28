// Kleiner Hinweis über dem Spiel, solange dessen Fenster beim Laden steht: "Es geht weiter". Nimmt dem Spiel nie die Tasten weg.
// Nötig, weil Godot unter Windows die Meldung "Keine Rückmeldung" abschaltet: Übersetzt die Grafikkarte lange, sieht das Fenster sonst einfach tot aus.
using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace ZweitaktSetup
{
    public sealed class Begleiter : Window
    {
        readonly TextBlock titel = new TextBlock { Text = "ES GEHT WEITER." }, text = new TextBlock(), zeit = new TextBlock(); readonly Button knopf; readonly TranslateTransform lauf = new TranslateTransform(); public Action Abbrechen = () => { };
        public Begleiter()
        {
            WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false; ShowActivated = false; Topmost = true; Focusable = false; SizeToContent = SizeToContent.Height; Width = 520; Title = "ZWEITAKT lädt";
            titel.Style = (Style)Application.Current.FindResource("Titel"); titel.FontSize = titel.LineHeight = 30; text.Style = (Style)Application.Current.FindResource("Fliess"); text.TextWrapping = TextWrapping.Wrap; text.Margin = new Thickness(0, 8, 0, 0); zeit.Style = (Style)Application.Current.FindResource("Hinweis"); zeit.Margin = new Thickness(0, 10, 0, 0);
            knopf = new Button { Content = "Beenden und anders starten", Style = (Style)Application.Current.FindResource("Neben"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 14, 0, 0), Visibility = Visibility.Collapsed }; knopf.Click += (s, e) => Abbrechen();
            // Ein Strich, der wandert: Man sieht, dass noch etwas läuft
            var strich = new Border { Width = 90, Height = 5, CornerRadius = new CornerRadius(1), HorizontalAlignment = HorizontalAlignment.Left, Background = (Brush)Application.Current.FindResource("Akzent"), RenderTransform = lauf }; var bahn = new Grid { Height = 5, ClipToBounds = true, Margin = new Thickness(0, 14, 0, 0), Background = new SolidColorBrush(Color.FromArgb(0x24, 255, 255, 255)) }; bahn.Children.Add(strich);
            var innen = new StackPanel { Margin = new Thickness(26, 20, 26, 20) }; foreach (var k in new UIElement[] { titel, text, bahn, zeit, knopf }) innen.Children.Add(k);
            Content = new Border { CornerRadius = new CornerRadius(12), Background = new SolidColorBrush(Color.FromRgb(0x14, 0x19, 0x22)), BorderBrush = new SolidColorBrush(Color.FromArgb(0x40, 255, 255, 255)), BorderThickness = new Thickness(1), Child = innen };
            Loaded += (s, e) => Platz(); SizeChanged += (s, e) => Platz(); SourceInitialized += (s, e) => { try { var h = new WindowInteropHelper(this).Handle; SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x08000000 | 0x80); } catch (Exception) { } };          // nie der aktive, nicht in Alt+Tab
        }
        [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int was);
        [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int was, int wert);
        void Platz() { var f = SystemParameters.WorkArea; Left = f.Left + (f.Width - ActualWidth) / 2; Top = f.Top + f.Height * .10; }

        public void Zeigen(Aufpasser a) { Setzen(a.StehtSeit, a.Start.Sekunden, a.Aufgeben); if (!IsVisible) { Show(); lauf.BeginAnimation(TranslateTransform.XProperty, new DoubleAnimation(-90, 470, TimeSpan.FromSeconds(1.6)) { RepeatBehavior = RepeatBehavior.Forever }); } }
        public void Setzen(double steht, double laeuft, bool aufgeben)
        {
            titel.Text = aufgeben ? "DAS DAUERT." : "ES GEHT WEITER."; text.Text = aufgeben ? "Das dauert ungewöhnlich lange. Du kannst noch warten oder es anders probieren." : "Deine Grafikkarte richtet gerade alles ein. Das dauert nur beim ersten Mal, auf manchen PCs ein paar Minuten. Bitte nicht zumachen."; zeit.Text = "Läuft seit " + Spielstart.Dauer(laeuft) + ". Das Bild steht seit " + Spielstart.Dauer(steht) + "."; knopf.Visibility = aufgeben ? Visibility.Visible : Visibility.Collapsed;
        }
        internal void Bildchen(string datei) { UpdateLayout(); var r = new System.Windows.Media.Imaging.RenderTargetBitmap((int)ActualWidth, (int)ActualHeight, 96, 96, PixelFormats.Pbgra32); r.Render((Visual)Content); var e = new System.Windows.Media.Imaging.PngBitmapEncoder(); e.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(r)); using (var f = System.IO.File.Create(datei)) e.Save(f); }          // nur für /bilder=
        public void Weg_() { if (IsVisible) { lauf.BeginAnimation(TranslateTransform.XProperty, null); Hide(); } }
    }
}
