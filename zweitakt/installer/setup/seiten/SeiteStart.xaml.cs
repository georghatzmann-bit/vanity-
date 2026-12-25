using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace ZweitaktSetup.Seiten
{
    public partial class SeiteStart : Seite
    {
        static readonly string[][] Tipps = {
            new[] { "Kupplungs-Wheelie", "Halte Shift, gib mit W Gas und lass Shift schlagartig los. Dann kommt das Vorderrad hoch." },
            new[] { "Stoppie", "Rollst du flott, dann drück Shift und S. Das Hinterrad hebt ab. Loslassen, bevor es zu viel wird." },
            new[] { "Selber schalten", "Stell in den Einstellungen im Spiel auf „Von Hand“. Dann geht es mit E hoch und mit Q runter." },
            new[] { "E Ride", "Da gibt es keine Kupplung. Tipp Shift kurz an, dann halt das Vorderrad mit Gas und Bremse oben." },
            new[] { "Gerücht", "Hinter dem McDonald's brennt nachts manchmal noch Licht. Schau da ruhig mal vorbei." },
            new[] { "Tuning", "Mehr Leistung ist nur die halbe Miete. Bremsen und Fahrwerk sollten mitwachsen." },
            new[] { "Verschleiß", "Teile gehen kaputt, wenn du sie quälst. Hör auf den Motor, bevor er aufhört." },
            new[] { "Heimsheim", "Die Hügel stammen aus echten Höhendaten. Der Berg im Spiel ist so steil wie der echte." } };
        readonly DispatcherTimer tippTakt = new DispatcherTimer { Interval = TimeSpan.FromSeconds(11) }, suchZeit = new DispatcherTimer { Interval = TimeSpan.FromSeconds(9) };
        int tipp; string letzterSatz = "", fertigTitel = ""; bool dreht, vonHand; Zustand z = new Zustand();

        public SeiteStart()
        {
            InitializeComponent(); tippTakt.Tick += (s, e) => NaechsterTipp(); suchZeit.Tick += (s, e) => { suchZeit.Stop(); vonHand = false; Beweg.Los(SuchText, OpacityProperty, null, 0, 400); }; tipp = new Random().Next(Tipps.Length); NaechsterTipp();
        }
        public override IEnumerable<UIElement> Teile { get { return Links.Children.Cast<UIElement>().Concat(Karten.Children.Cast<UIElement>()).Where(x => x.Visibility == Visibility.Visible); } }
        public override void Betreten() { tippTakt.Start(); Zuletzt(); }
        public override void Verlassen() { tippTakt.Stop(); fertigTitel = ""; }
        /// <summary>Nach einem Auftrag: einmal ein anderer Titel, bis man die Seite verlässt oder losfährt.</summary>
        public void Fertig(string titel) { fertigTitel = titel; Zeigen(z); }
        public UIElement Knopf { get { return Haupt; } }

        string Titel()
        {
            if (z.SpielLaeuft) return "GUTE\nFAHRT."; if (z.Arbeit != Taetigkeit.Keine) return z.Pause ? "KURZE\nPAUSE." : SeiteLaden.OhneNetz(z) ? "KEIN\nNETZ." : "VOLLGAS\nIM NETZ."; if (fertigTitel.Length > 0 && z.Knopf == ZweitaktSetup.Knopf.Spielen) return fertigTitel;
            switch (z.Knopf) { case ZweitaktSetup.Knopf.Installieren: return "BOCK AUF\nHEIMSHEIM?"; case ZweitaktSetup.Knopf.Weiterladen: return "WEITER\nGEHT'S."; case ZweitaktSetup.Knopf.Aktualisieren: return "NEUER\nSTOFF."; case ZweitaktSetup.Knopf.Spielen: return "HELM AUF,\nGAS REIN."; default: return "MOMENT,\nICH SCHAU."; }
        }

        public override void Zeigen(Zustand neu)
        {
            z = neu; bool arbeitet = z.Arbeit != Taetigkeit.Keine; var t = Titel(); if (Kopf.Text != t) Kopf.Text = t;
            Satz.Text = SeiteLaden.Lage(z); if (letzterSatz != Satz.Text) { letzterSatz = Satz.Text; var p = UIElementAutomationPeer.FromElement(Satz); if (p != null) p.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged); }
            Hilfe.Text = z.Hilfe; Hilfe.Sicht(z.Hilfe.Length > 0);
            if (arbeitet && Knoepfe.IsKeyboardFocusWithin) F.Focus(); Knoepfe.Sicht(!arbeitet); Fortschritt.Sicht(arbeitet); Haupt.Content = z.KnopfText; AutomationProperties.SetName(Haupt, z.KnopfText); Haupt.IsEnabled = z.KnopfAn; ErstMal.Sicht(z.ErstMalSpielen);
            if (arbeitet) { Balken.Width = 476 * Math.Max(.004, Math.Min(1, z.Stand.Anteil)); Prozent.Text = (int)(z.Stand.Anteil * 100) + " %"; Laeuft.Text = SeiteLaden.Kurzstand(z); }
            bool auto = z.AutomatikIn >= 0; if (auto && Automatik.Visibility != Visibility.Visible) { Automatik.Sicht(true); if (!Beweg.Ruhig) AutoMass.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(z.AutomatikIn / (double)Math.Max(1, z.AutomatikVon), 0, TimeSpan.FromSeconds(Math.Max(.1, z.AutomatikIn)))); } else if (!auto) Automatik.Sicht(false);
            if (auto && Beweg.Ruhig) { AutoMass.BeginAnimation(ScaleTransform.ScaleXProperty, null); AutoMass.ScaleX = z.AutomatikIn / (double)Math.Max(1, z.AutomatikVon); }          // ohne Bewegung: jede Sekunde ein Stück
            if (auto) AutoText.Text = z.AutomatikIn > 0 ? "Aktualisiert von selbst in " + z.AutomatikIn + " s" : "Es geht los";

            VHat.Sicht(z.IstInstalliert); VHatText.Text = z.Installiert.Length > 0 ? z.Installiert : "unvollständig"; VNeuText.Text = z.Neueste.Length > 0 ? z.Neueste : "?"; VNeuText.Foreground = (Brush)FindResource(z.Knopf == ZweitaktSetup.Knopf.Aktualisieren ? "Akzent" : "Text"); Suchen.IsEnabled = !z.Sucht && !arbeitet;
            if (z.Sucht != dreht) { dreht = z.Sucht; if (dreht && !Beweg.Ruhig) SuchDreh.BeginAnimation(RotateTransform.AngleProperty, new DoubleAnimation(0, 360, TimeSpan.FromMilliseconds(900)) { RepeatBehavior = RepeatBehavior.Forever }); else SuchDreh.BeginAnimation(RotateTransform.AngleProperty, null); if (!dreht && vonHand) { suchZeit.Stop(); suchZeit.Start(); } }
            SuchText.Text = z.SuchText.Length > 0 && (vonHand || z.Sucht || z.Suche == SuchStand.KeineVerbindung && z.Satz.IndexOf(z.SuchText, StringComparison.Ordinal) < 0) ? z.SuchText : z.ZuletztGesucht.HasValue && !arbeitet ? "Zuletzt gesucht um " + z.ZuletztGesucht.Value.ToLocalTime().ToString("HH:mm") + " Uhr" : "";
            SchonDa.Content = z.Funde.Count > 1 ? z.Funde.Count + " Spiele gefunden. Welches soll es sein?" : z.Hilfe.Contains("schon da") ? "Ordner wählen" : "Spiel ist schon da? Ordner wählen"; AutomationProperties.SetName(SchonDa, z.Funde.Count > 1 ? "Spiel aussuchen" : "Ordner wählen"); SchonDa.Sicht(!arbeitet && (!z.IstInstalliert && z.Knopf != ZweitaktSetup.Knopf.Moment || z.Funde.Count > 1));
            LauncherZeile.Sicht(z.LauncherBereit || z.LauncherMeldung.Length > 0); LauncherText.Text = z.LauncherMeldung.Length > 0 ? z.LauncherMeldung : "Der Launcher hat eine neue Version."; LauncherKnopf.Content = z.LauncherBereit ? "Neu starten" : "Herunterladen"; LauncherKnopf.Sicht(z.LauncherBereit || z.LauncherMeldung.Contains("Lade ihn")); LauncherKnopf.IsEnabled = !arbeitet;

            var n = z.Neuigkeiten.FirstOrDefault(); KNeuKopf.Text = n == null ? "Neuigkeiten" : "Neu in " + SeiteNeu.Kurz(n.Version); KNeuText.Text = n == null ? "Kommt, sobald der Launcher Verbindung hat." : Kurzfassung(n.Punkte, 112); Zuletzt();
        }

        /// <summary>So viele ganze Sätze, wie auf die Karte passen. Nichts wird mitten im Satz abgeschnitten.</summary>
        static string Kurzfassung(IEnumerable<string> punkte, int platz) { var t = ""; foreach (var p in punkte.SelectMany(x => x.Split(new[] { ". " }, StringSplitOptions.RemoveEmptyEntries)).Select(x => x.TrimEnd('.') + ".")) { if (t.Length > 0 && t.Length + p.Length > platz) break; t += (t.Length > 0 ? " " : "") + p; } return t; }

        void Zuletzt()
        {
            var f = Fahrer.Lesen(); var m = Garage.Finde(f.Moped); KZuletztKopf.Text = z.ZuletztGespielt.HasValue ? "Zuletzt gespielt" : f.Da ? "Dein Moped" : "Noch keine Fahrt"; string wann = z.ZuletztGespielt.HasValue ? Wann(z.ZuletztGespielt.Value.ToLocalTime()) : "";
            KZuletztText.Text = f.Da && m != null ? (wann.Length > 0 ? wann + "\n" : "") + m.Name : wann.Length > 0 ? wann : "Welches Moped dir gehört, suchst du dir beim ersten Start aus."; var id = f.Da && m != null ? m.Id : "s51"; if ((string)KZuletztBild.Tag != id) { KZuletztBild.Tag = id; Garage.BildHolen(id, 260, b => { if ((string)KZuletztBild.Tag == id) KZuletztBild.Source = b; }); }
        }
        internal static string Wann(DateTime d) { int t = (DateTime.Now.Date - d.Date).Days; return (t == 0 ? "Heute" : t == 1 ? "Gestern" : d.ToString("d. MMMM", Deutsch)) + ", " + d.ToString("HH:mm") + " Uhr"; }
        internal static readonly System.Globalization.CultureInfo Deutsch = System.Globalization.CultureInfo.GetCultureInfo("de-DE");

        void NaechsterTipp()
        {
            Action setzen = () => { KTippKopf.Text = Tipps[tipp % Tipps.Length][0]; KTippText.Text = Tipps[tipp % Tipps.Length][1]; tipp++; }; if (Beweg.Ruhig || KTippText.Text.Length == 0) { setzen(); return; }
            Beweg.Los(KTippInhalt, OpacityProperty, null, 0, 140, 0, Beweg.Aus, () => { setzen(); Beweg.Rein_(KTippInhalt, 14, 0, 240, 0); });
        }
        /// <summary>Für die Bildprobe: ein fester Tipp.</summary>
        internal void TippFest(int i) { tipp = i; var r = Beweg.Ruhig; Beweg.Ruhig = true; NaechsterTipp(); Beweg.Ruhig = r; }

        void Haupt_Click(object s, RoutedEventArgs e) { F.Haupt(); }
        void ErstMal_Click(object s, RoutedEventArgs e) { F.Spielen(); }
        void Download_Click(object s, RoutedEventArgs e) { F.Gehe(F.SLaden); }
        void Spaeter_Click(object s, RoutedEventArgs e) { App.Z.Spaeter(); }
        void Suchen_Click(object s, RoutedEventArgs e) { vonHand = true; suchZeit.Stop(); SuchText.BeginAnimation(OpacityProperty, null); SuchText.Opacity = 1; var egal = App.Z.Suchen(); }
        void SchonDa_Click(object s, RoutedEventArgs e) { F.SpielAussuchen(); }
        void Launcher_Click(object s, RoutedEventArgs e) { if (z.LauncherBereit) App.Z.LauncherNeustart(); else Fenster.Oeffnen(App.H.Seite); }
        void KNeu_Click(object s, RoutedEventArgs e) { F.Gehe(F.SNeu); }
        void KTipp_Click(object s, RoutedEventArgs e) { tippTakt.Stop(); tippTakt.Start(); NaechsterTipp(); }
        void KZuletzt_Click(object s, RoutedEventArgs e) { F.SGarage.Aufschlagen(Fahrer.Lesen().Moped); F.Gehe(F.SGarage); }
    }
}
