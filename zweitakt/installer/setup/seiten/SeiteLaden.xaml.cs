using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;

namespace ZweitaktSetup.Seiten
{
    public partial class SeiteLaden : Seite
    {
        Zustand z = new Zustand(); bool sichtbar, arbeitete; public bool Springt;
        public SeiteLaden() { InitializeComponent(); }
        public override IEnumerable<UIElement> Teile { get { return new UIElement[] { Tacho, Rechts }; } }
        public override void Betreten() { sichtbar = true; if (!Beweg.Ruhig) Tacho.Starten(); VerlaufZeigen(); }
        public override void Verlassen() { sichtbar = false; Tacho.Anhalten(); }

        internal static string Tempotext(double b) { return b <= 0 ? "0 MB/s" : b >= 1e6 ? (b / 1e6).ToString(b >= 1e7 ? "0" : "0.0", SeiteStart.Deutsch) + " MB/s" : (b / 1e3).ToString("0") + " KB/s"; }
        internal static string Dauer(TimeSpan? r) { if (!r.HasValue) return ""; var t = r.Value; return t.TotalSeconds < 5 ? "gleich" : t.TotalSeconds < 60 ? (int)t.TotalSeconds + " s" : t.TotalMinutes < 60 ? (int)Math.Round(t.TotalMinutes) + " min" : (int)t.TotalHours + " h " + t.Minutes + " min"; }
        internal static string Kurzstand(Zustand z) { if (z.Pause) return "Pause"; if (OhneNetz(z)) return "wartet auf das Internet"; if (z.Stand.Phase != Phase.Laden || z.Stand.Tempo <= 0) return ""; var r = Dauer(z.Stand.Rest); return Tempotext(z.Stand.Tempo) + (r == "gleich" ? ", gleich fertig" : r.Length > 0 ? ", noch " + r : ""); }
        /// <summary>Der Satz unter dem Titel, auf Downloads und auf Start derselbe.</summary>
        internal static string Lage(Zustand z) { return z.Arbeit == Taetigkeit.Keine ? z.Satz : z.Pause ? "Was schon da ist, bleibt da." : OhneNetz(z) ? "Es geht von allein weiter, sobald das Internet wieder da ist." : z.Stand.Wartet ? "Das Internet ist wieder da." : z.Satz; }
        /// <summary>Kommt gerade nichts an? Der Kern meldet Wartet, bis das erste ganze Stück da ist. Bei langsamem Netz dauert das, und solange liefen die Prozente unter "KEIN NETZ" weiter. Darum zählt hier, ob seit dem tiefsten Stand wieder etwas dazukam.</summary>
        internal static bool OhneNetz(Zustand z) { var f = z.Stand; if (z.Arbeit == Taetigkeit.Keine || !f.Wartet) { tief = -1; return false; } if (tief < 0 || f.Geladen < tief) tief = f.Geladen; return f.Geladen - tief < 200000; }
        static long tief = -1;
        static string Menge_(long b) { return b >= 1000000000 ? (b / 1e9).ToString("0.00", SeiteStart.Deutsch) + " GB" : (b / 1e6).ToString("0", SeiteStart.Deutsch) + " MB"; }

        public override void Zeigen(Zustand neu)
        {
            z = neu; bool an = z.Arbeit != Taetigkeit.Keine, ohneNetz = OhneNetz(z); var f = z.Stand; if ((an ? (UIElement)Ruhe : Arbeit).IsKeyboardFocusWithin) F.Focus(); Arbeit.Sicht(an); Ruhe.Sicht(!an);
            Kopf.Text = !an ? "DOWNLOADS" : z.Pause ? "PAUSE" : ohneNetz ? "KEIN NETZ" : z.Arbeit == Taetigkeit.Reparieren ? "KURZER CHECK" : z.Arbeit == Taetigkeit.Umziehen ? "UMZUG" : z.Arbeit == Taetigkeit.Entfernen ? "ALLES RAUS" : f.Phase == Phase.Laden ? "VOLLGAS" : f.Phase == Phase.Pruefen ? "KURZER CHECK" : "FEINSCHLIFF"; Satz.Text = Lage(z); Unten.Text = z.Pause ? "Mit \u201eWeiter\u201c geht es genau hier weiter." : ohneNetz ? "Du musst nichts tun. Was schon da ist, bleibt da." : f.Phase == Phase.Laden ? "Du kannst dich solange umsehen. Der Download läuft weiter." : "Du kannst dich solange umsehen. Das geht nebenbei weiter.";
            if (an)
            {
                Tacho.Fest = null; Tacho.Ziel = f.Anteil; Tacho.Leben = z.Pause || ohneNetz ? 0 : 1; if (Beweg.Ruhig || !sichtbar) Tacho.Stellen(f.Anteil); bool laedt = f.Phase == Phase.Laden; Tempo.Text = laedt && !z.Pause && !ohneNetz ? Tempotext(f.Tempo) : "\u2013"; Menge.Text = f.Gesamt > 0 ? Menge_(f.Geladen) : "\u2013"; MengeVon.Text = f.Gesamt > 0 ? "von " + Menge_(f.Gesamt) : "geladen"; var r = laedt && !z.Pause && !ohneNetz ? Dauer(f.Rest) : ""; Rest.Text = r.Length > 0 ? r : "\u2013"; RestText.Text = r == "gleich" ? "fertig" : "noch";
                TempoKurve.Setzen(z.TempoKurve); Pause.Content = z.Pause ? "Weiter" : "Pause"; Pause.IsEnabled = z.KannPause; Halt.IsEnabled = z.KannAnhalten; Klang.Motor(z.Pause || ohneNetz ? 1000 : 1500 + 4200 * f.Anteil, z.Pause || ohneNetz ? .05 : sichtbar ? .16 : .07);
            }
            else if (arbeitete) { Klang.Motor(1200, 0); VerlaufZeigen(); }
            if (!an && !Springt) { Tacho.Leben = 0; Tacho.Fest = z.Installiert.Length > 0 ? z.Installiert : "aus"; Tacho.Ziel = 0; if (Beweg.Ruhig || !sichtbar) Tacho.Stellen(0); }
            arbeitete = an; Ort.Text = z.IstInstalliert ? "Version " + (z.Installiert.Length > 0 ? z.Installiert : "unbekannt") + " in " + z.Ordner : "Noch nichts installiert."; Heil.IsEnabled = Umzug.IsEnabled = Auf.IsEnabled = z.IstInstalliert && !z.SpielLaeuft; Auf.IsEnabled = z.IstInstalliert; bool los = z.Knopf == Knopf.Installieren || z.Knopf == Knopf.Weiterladen || z.Knopf == Knopf.Aktualisieren; Los.Sicht(los); Los.IsEnabled = z.KnopfAn; Los.Content = z.KnopfText + (z.Knopf == Knopf.Aktualisieren && z.UpdateGroesse > 0 ? " (" + Einrichter.Groesse(z.UpdateGroesse) + ")" : ""); AutomationProperties.SetName(Los, z.KnopfText);
        }
        /// <summary>Der Motor springt an, die Nadel fährt die Drehzahlkurve ab, die man hört.</summary>
        public async Task Anspringen()
        {
            Springt = true; Tacho.Fest = null; Tacho.Ziel = 1; Satz.Text = "Noch einmal kräftig antreten."; Kopf.Text = "FERTIG"; if (!Beweg.Ruhig && sichtbar) { for (int i = 0; i < 30 && Tacho.Wert < .95; i++) await Task.Delay(50); Klang.Spiele("anspringen", .95f); Tacho.Leben = 1; Tacho.MotorStarten(null); await Task.Delay(2650); } else Klang.Spiele("anspringen", .8f); Springt = false;
        }

        public void VerlaufZeigen()
        {
            Verlauf.Children.Clear(); IReadOnlyList<VerlaufEintrag> l; try { l = probe ?? App.Z.Verlauf; } catch (Exception) { return; } if (l.Count == 0) { Verlauf.Children.Add(new TextBlock { Style = (Style)FindResource("Hinweis"), Text = "Noch nichts passiert." }); return; }
            foreach (var v in l.Take(20))
            {
                var g = new Grid { Margin = new Thickness(0, 0, 0, 0), MinHeight = 44 }; foreach (var b in new[] { 24.0, 1, 0 }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = b == 1 ? new GridLength(1, GridUnitType.Star) : b == 0 ? GridLength.Auto : new GridLength(b) });
                g.Children.Add(new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, Fill = (Brush)FindResource(v.Gut ? "Akzent" : "Schlecht"), HorizontalAlignment = HorizontalAlignment.Left });
                var t = new TextBlock { Style = (Style)FindResource("Fliess"), FontSize = 14, LineHeight = 20, VerticalAlignment = VerticalAlignment.Center }; t.Inlines.Add(new System.Windows.Documents.Run((v.Was == "Startklar" ? "Installiert" : v.Was) + (v.Was == "Startklar" && v.Nach.Length > 0 ? ", " + v.Nach : v.Nach.Length > 0 && v.Nach != v.Von ? " auf " + v.Nach : v.Nach.Length > 0 ? ", " + v.Nach : "")) { FontWeight = FontWeights.SemiBold }); if (v.Text.Length > 0) t.Inlines.Add(new System.Windows.Documents.Run("  " + v.Text) { Foreground = (Brush)FindResource("Text2") }); Grid.SetColumn(t, 1); g.Children.Add(t);
                var r = new TextBlock { Style = (Style)FindResource("Hinweis"), VerticalAlignment = VerticalAlignment.Center, TextAlignment = TextAlignment.Right, Text = (v.Bytes > 0 ? Einrichter.Groesse(v.Bytes) + ", " : "") + SeiteStart.Wann(v.Zeit.ToLocalTime()) }; Grid.SetColumn(r, 2); g.Children.Add(r);
                Verlauf.Children.Add(new Border { BorderBrush = (Brush)FindResource("Linie"), BorderThickness = new Thickness(0, 0, 0, 1), Child = g });
            }
        }
        IReadOnlyList<VerlaufEintrag> probe; internal void Probe(IReadOnlyList<VerlaufEintrag> l) { probe = l; VerlaufZeigen(); }

        void Pause_Click(object s, RoutedEventArgs e) { if (z.Pause) App.Z.Weiter(); else App.Z.Pausieren(); }
        void Halt_Click(object s, RoutedEventArgs e) { F.AnhaltenFragen(false); }
        void Los_Click(object s, RoutedEventArgs e) { F.Haupt(); }
        void Heil_Click(object s, RoutedEventArgs e) { var egal = App.Z.Reparieren(); }
        void Umzug_Click(object s, RoutedEventArgs e) { F.UmzugFragen(); }
        void Auf_Click(object s, RoutedEventArgs e) { Fenster.Oeffnen(z.Ordner); }
        void Anderer_Click(object s, RoutedEventArgs e) { F.SpielAussuchen(); }
    }
}
