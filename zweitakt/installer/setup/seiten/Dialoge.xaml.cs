// Eine Tafel für alles, was eine Antwort braucht: Rückfragen, Fehler, Ordner aussuchen, gefundene Spiele.
using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;

namespace ZweitaktSetup.Seiten
{
    public partial class Dialoge : UserControl
    {
        TaskCompletionSource<int> antwort; Button erster; IInputElement vorher; bool abbruch;
        public bool Offen { get { return antwort != null; } }
        public bool Angekreuzt { get { return Frage.IsChecked == true; } }
        public string GewaehlterOrdner { get { return Ordner.Text.Trim(); } }
        public bool MitDesktop { get { return Desktop.IsChecked == true; } } public bool MitStartmenue { get { return Startmenue.IsChecked == true; } }
        public Dialoge() { InitializeComponent(); }

        /// <summary>Knöpfe: "!" davor = wichtig, "x" davor = rot, "-" davor = leise. Ergebnis ist die Nummer des Knopfs, -1 = weggeklickt.</summary>
        public Task<int> Fragen(string titel, string text, string rat, string[] knoepfe, string kreuz = null, string kreuzText = null, bool schlecht = false)
        {
            OrtTeil.Sicht(false); Liste.Children.Clear(); Liste.Sicht(false); return Zeigen(titel, text, rat, knoepfe, kreuz, kreuzText, schlecht);
        }
        public Task<int> OrtFragen(string titel, string text, string ordner, string knopf, bool haken) { Liste.Children.Clear(); Liste.Sicht(false); OrtTeil.Sicht(true); Haken.Sicht(haken); Desktop.IsChecked = App.S.Desktop; Startmenue.IsChecked = App.S.Startmenue; var t = Zeigen(titel, text, "", new[] { "!" + knopf, "-Abbrechen" }, null, null, false); Ordner.Text = ordner; Platz(); return t; }
        public Task<int> AuswahlFragen(string titel, string text, IReadOnlyList<Installation> funde, string jetzt)
        {
            OrtTeil.Sicht(false); Liste.Children.Clear(); Liste.Sicht(true); for (int i = 0; i < funde.Count && i < 5; i++) { int n = i; var f = funde[i]; var b = new Button { Style = (Style)FindResource("Reihe"), Content = "Version " + f.Version + (f.Ordner == jetzt ? " (gerade gewählt)" : ""), Tag = f.Ordner + (f.Woher.Length > 0 ? ", " + f.Woher : "") }; b.Click += (s, e) => { Klang.Spiele("klick", .6f); Fertig(100 + n); }; Liste.Children.Add(b); }
            return Zeigen(titel, text, "", new[] { "Ordner wählen", "-Abbrechen" }, null, null, false);
        }

        Task<int> Zeigen(string titel, string text, string rat, string[] knoepfe, string kreuz, string kreuzText, bool schlecht)
        {
            if (antwort != null) Fertig(-1); Titel.Text = titel; Text.Text = text; Text.Sicht(text.Length > 0); Rat.Text = rat ?? ""; Rat.Sicht(Rat.Text.Length > 0); Strich.Background = (Brush)FindResource(schlecht ? "Schlecht" : "Akzent"); Frage.Sicht(kreuz != null); Frage.Content = kreuz; Frage.Tag = kreuzText; Frage.IsChecked = false; Knoepfe.Children.Clear(); erster = null; abbruch = false;
            for (int i = 0; i < knoepfe.Length; i++)
            {
                int n = i; var k = knoepfe[i]; char a = k[0]; var name = a == '!' || a == 'x' || a == '-' ? k.Substring(1) : k; var b = new Button { Content = name, Style = (Style)FindResource(a == '!' ? "Haupt" : a == 'x' ? "Gefahr" : a == '-' ? "Leise" : "Neben"), Margin = new Thickness(a == '!' ? 5 : 0, 0, a == '!' ? 22 : 10, 8), VerticalAlignment = VerticalAlignment.Center }; if (a == '!') { b.Height = 50; b.MinWidth = 160; b.FontSize = 21; b.Tag = "ohne"; } if (a == '-') abbruch = true; AutomationProperties.SetName(b, name);
                b.Click += (s, e) => { Klang.Spiele(a == '-' ? "zurueck" : "klick", .7f); Fertig(n); }; b.MouseEnter += (s, e) => Klang.Spiele("hover", .5f); Knoepfe.Children.Add(b); if (erster == null && a != 'x') erster = b;
            }
            vorher = Keyboard.FocusedElement; antwort = new TaskCompletionSource<int>(); Visibility = Visibility.Visible; Beweg.Los(this, OpacityProperty, 0, 1, 140); Beweg.Los(Tafel.RenderTransform, TranslateTransform.YProperty, 18, 0, 200); Dispatcher.BeginInvoke(new Action(() => { if (erster != null) erster.Focus(); }), System.Windows.Threading.DispatcherPriority.Input); return antwort.Task;
        }
        public void Fertig(int n) { var a = antwort; if (a == null) return; antwort = null; Beweg.Los(this, OpacityProperty, null, 0, 130, 0, Beweg.Aus, () => { if (antwort == null) Visibility = Visibility.Collapsed; }); var v = vorher as UIElement; if (v != null && v.IsVisible) v.Focus(); a.TrySetResult(n); }
        /// <summary>Esc oder Klick daneben: nur, wenn es ein Abbrechen gibt.</summary>
        public void Wegklicken() { if (abbruch) { Klang.Spiele("zurueck", .6f); Fertig(-1); } }
        void Grund_Down(object s, MouseButtonEventArgs e) { Wegklicken(); }
        void Tafel_Down(object s, MouseButtonEventArgs e) { e.Handled = true; }

        void OrtWahl_Click(object s, RoutedEventArgs e) { Klang.Spiele("klick", .7f); try { var o = WindowsSystem.OrdnerWaehlen(new WindowInteropHelper(Window.GetWindow(this)).Handle, Ordner.Text); if (o != null) Ordner.Text = o; } catch (Exception x) { App.Sys.Protokoll("Ordnerwahl: " + x.Message); } }
        void Ordner_Changed(object s, TextChangedEventArgs e) { if (OrtTeil.Visibility == Visibility.Visible) Platz(); }
        internal PlatzAuskunft ProbePlatz;
        void Platz()
        {
            var p = ProbePlatz ?? App.Z.PlatzFuer(GewaehlterOrdner); PlatzText.Text = p.Text; PlatzText.Foreground = (Brush)FindResource(p.Gut ? "Text2" : "Schlecht"); PlatzFarbe.Background = (Brush)FindResource(p.Gut ? "Akzent" : "Schlecht"); if (Knoepfe.Children.Count > 0) ((Button)Knoepfe.Children[0]).IsEnabled = p.Gut; bool da = p.Frei >= 0 && p.Gesamt > 0; PlatzReihe.Sicht(da); if (!da) return;
            double g = p.Gesamt; PBelegt.Width = new GridLength(Math.Max(0, g - p.Frei), GridUnitType.Star); PSpiel.Width = new GridLength(Math.Max(g * .012, Math.Min(p.Frei, p.Braucht)), GridUnitType.Star); PFrei.Width = new GridLength(Math.Max(0, p.Frei - p.Braucht), GridUnitType.Star);
        }
    }
}
