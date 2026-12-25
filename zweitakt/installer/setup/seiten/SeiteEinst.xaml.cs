using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace ZweitaktSetup.Seiten
{
    /// <summary>Gleiche Datei wie im Spiel, geändert wird nur bei geschlossenem Spiel.</summary>
    public partial class SeiteEinst : Seite
    {
        static readonly Dictionary<string, string> texte = new Dictionary<string, string> { { "auto", "Das Spiel misst mit und stellt alles so ein, dass es flüssig läuft. Das passt fast immer." }, { "niedrig", "Für Laptops und ältere Rechner." }, { "mittel", "Für ältere und kleinere Grafikkarten." }, { "hoch", "Für gute Grafikkarten wie die RTX 3060 Ti." }, { "ultra", "Nur für sehr starke Grafikkarten. Braucht mehr als doppelt so viel wie Hoch." } };
        readonly DispatcherTimer takt = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(300) }; bool fuellt = true, laeuft; SpielEinstellungen werte; Action schreiben;
        public SeiteEinst() { InitializeComponent(); takt.Tick += (s, e) => Schreiben(); }
        public override IEnumerable<UIElement> Teile { get { return new UIElement[] { Links, Rechts }; } }
        static string Prozent(double x) { return (int)Math.Round(x * 100) + " %"; }
        public override void Betreten() { Zurueck.Tag = "Wenn das Spiel nicht startet oder nur schwarz ist."; Bericht.Tag = "Zum Einfügen im Chat, wenn etwas nicht geht."; Fuellen(); }
        public override void Verlassen() { Schreiben(); }
        public override void Zeigen(Zustand z) { laeuft = z.SpielLaeuft; Kasten.IsEnabled = Zurueck.IsEnabled = !laeuft; Laeuft.Sicht(laeuft); Weg.IsEnabled = z.IstInstalliert && !laeuft && z.Arbeit == Taetigkeit.Keine; fuellt = true; Auto.IsChecked = z.Automatik; fuellt = false; Fuss.Text = "Launcher " + App.Version + (App.S.Test ? ", Testmodus" : ""); }
        public void TonStand() { Ton.IsChecked = !Klang.Stumm; }

        void Fuellen()
        {
            fuellt = true; var w = werte = new SpielEinstellungen(Fenster.WerteDatei); foreach (var r in Grafik.Children.OfType<RadioButton>()) r.IsChecked = (string)r.Tag == w.Grafik; GrafikText.Text = texte.ContainsKey(w.Grafik) ? texte[w.Grafik] : ""; Vollbild.IsChecked = w.Vollbild; Gesamt.Value = w.Gesamt; Musik.Value = w.Musik; Schaerfe.Value = w.Schaerfe;
            GesamtWert.Text = Prozent(w.Gesamt); MusikWert.Text = Prozent(w.Musik); SchaerfeWert.Text = w.Grafik == "auto" ? "automatisch" : Prozent(w.Schaerfe); TonStand(); Weniger.IsChecked = App.L.WenigerBewegung; fuellt = false;
        }
        void Setzen(Action<SpielEinstellungen> tun) { if (fuellt || laeuft || App.S.Bilder.Length > 0) return; try { tun(werte ?? (werte = new SpielEinstellungen(Fenster.WerteDatei))); } catch (Exception x) { App.Sys.Protokoll("Einstellung: " + x.Message); } }
        void Grafik_Click(object s, RoutedEventArgs e) { var g = (string)((RadioButton)s).Tag; GrafikText.Text = texte[g]; Setzen(w => w.GrafikSetzen(g)); Fuellen(); }
        void Vollbild_Click(object s, RoutedEventArgs e) { bool an = Vollbild.IsChecked == true; Setzen(w => w.VollbildSetzen(an)); }
        void Regler_Changed(object s, RoutedPropertyChangedEventArgs<double> e)
        {
            if (fuellt) return; double x = e.NewValue; Action davor = schreiben; if (s == Gesamt) { GesamtWert.Text = Prozent(x); schreiben = () => Setzen(w => w.GesamtSetzen(x)); } else if (s == Musik) { MusikWert.Text = Prozent(x); schreiben = () => Setzen(w => w.MusikSetzen(x)); } else { SchaerfeWert.Text = Prozent(x); schreiben = () => { Setzen(w => w.SchaerfeSetzen(x)); Fuellen(); }; }
            if (letzter != s && davor != null) davor(); letzter = s; takt.Stop(); takt.Start();
        }
        object letzter;
        public void Schreiben() { takt.Stop(); var t = schreiben; schreiben = null; if (t != null) t(); }
        void Auto_Click(object s, RoutedEventArgs e) { if (!fuellt) App.Z.AutomatikSetzen(Auto.IsChecked == true); }
        void Ton_Click(object s, RoutedEventArgs e) { F.TonSetzen(Ton.IsChecked == true); }
        void Weniger_Click(object s, RoutedEventArgs e) { App.L.WenigerBewegung = Weniger.IsChecked == true; App.L.Speichern(); F.RuhigSetzen(); }
        void Zurueck_Click(object s, RoutedEventArgs e) { Setzen(w => w.Zuruecksetzen()); Fuellen(); Zurueck.Tag = "Erledigt. Das Spiel misst beim nächsten Start neu."; }
        void Bericht_Click(object s, RoutedEventArgs e) { Bericht.Tag = Fenster.BerichtKopieren() ? "Kopiert. Füge ihn mit Strg + V im Chat ein." : "Das Kopieren klappt gerade nicht. Versuch es noch einmal."; }
        void Protokoll_Click(object s, RoutedEventArgs e) { Fenster.Oeffnen(App.Sys.ProtokollDatei); }
        void Weg_Click(object s, RoutedEventArgs e) { F.EntfernenFragen(); }
    }
}
