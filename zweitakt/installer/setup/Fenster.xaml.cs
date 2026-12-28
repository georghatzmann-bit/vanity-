// Der Rahmen: Bühne, Leiste, Seiten, Dialoge. Was los ist, steht in Zustand (App.Z). Hier wird nur gemalt, geblättert und gefragt.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shell;
using ZweitaktSetup.Seiten;

namespace ZweitaktSetup
{
    public partial class Fenster : Window
    {
        public static Fenster Hier; readonly Kulisse kulisse; Seite aktuell; bool schliesst, startet, filmLaeuft, probe, entfernt, voll; int code; WindowState vorVoll; readonly Dictionary<RadioButton, Seite> wege = new Dictionary<RadioButton, Seite>();

        public Fenster()
        {
            Hier = this; Beweg.Ruhig = WenigBewegung; InitializeComponent(); kulisse = new Kulisse(Bild); wege[NStart] = SStart; wege[NGarage] = SGarage; wege[NNeu] = SNeu; wege[NLaden] = SLaden; wege[NEinst] = SEinst; Zeichen.Source = Beilage.Bild("zeichen.png");
            var f = SystemParameters.WorkArea; double b = App.L.Wert("breite", 0.0), h = App.L.Wert("hoehe", 0.0); if (b < 900 || h < 560) { double x = Math.Min(1.35, Math.Max(1, Math.Min(f.Width / 1700, f.Height / 960))); b = 1280 * x; h = 760 * x; } Width = Math.Min(b, f.Width - 16); Height = Math.Min(h, f.Height - 16); MinWidth = Math.Min(MinWidth, Width); MinHeight = Math.Min(MinHeight, Height); if (App.L.Wert("gross", false) && App.S.Bilder.Length == 0) WindowState = WindowState.Maximized;
            SizeChanged += (s, e) => Masstab(); StateChanged += (s, e) => Rahmen(); PreviewKeyDown += Taste; Loaded += (s, e) => Los(); Closing += (s, e) => { if (!schliesst) { e.Cancel = true; Zu_Click(null, null); } }; Activated += (s, e) => { if (!probe) App.Z.FensterVorn(); Bildlauf(); }; Deactivated += (s, e) => Bildlauf();
            ContentRendered += (s, e) => App.Sys.Protokoll("Fenster da nach " + (int)(DateTime.Now - Process.GetCurrentProcess().StartTime).TotalMilliseconds + " ms"); MouseMove += (s, e) => { var p = e.GetPosition(this); Bild.Maus(p.X / Math.Max(1, ActualWidth) * 2 - 1, p.Y / Math.Max(1, ActualHeight) * 2 - 1); }; MouseLeave += (s, e) => Bild.Maus(0, 0);
            AddHandler(System.Windows.Controls.Primitives.ButtonBase.ClickEvent, new RoutedEventHandler((s, e) => { var k = e.OriginalSource as FrameworkElement; if (k == null || k is RadioButton || Dialog.IsAncestorOf(k)) return; Klang.Spiele("klick", .65f); }), true); foreach (var k in Alle<Button>(this)) k.MouseEnter += (s, e) => Klang.Spiele("hover", .45f); foreach (var k in wege.Keys) k.MouseEnter += (s, e) => Klang.Spiele("hover", .45f);
            if (!App.L.Ton) TonZeigen(true); foreach (var k in wege.Keys) k.Opacity = 0; Leiste.Opacity = Kopf.Opacity = Verlaeufe.Opacity = 0; Masstab();
        }
        static IEnumerable<T> Alle<T>(DependencyObject o) where T : DependencyObject { foreach (var k in LogicalTreeHelper.GetChildren(o).OfType<DependencyObject>()) { var t = k as T; if (t != null) yield return t; foreach (var x in Alle<T>(k)) yield return x; } }
        static bool WenigBewegung { get { return App.L.WenigerBewegung || !SystemParameters.ClientAreaAnimation || RenderCapability.Tier >> 16 == 0 && Environment.GetEnvironmentVariable("ZWEITAKT_BEWEGT") != "1"; } }

        // ------------------------------------------------------------ Größe und Rand

        double masstab = 1;
        /// <summary>Größeres Fenster: alles wächst ein Stück mit, aber langsamer als das Fenster. Kleines Fenster: alles schrumpft, statt abgeschnitten zu werden.</summary>
        void Masstab()
        {
            double b = Wurzel.ActualWidth > 0 ? Wurzel.ActualWidth : Width, h = Wurzel.ActualHeight > 0 ? Wurzel.ActualHeight : Height, x = Math.Min(b / 1280, h / 760); x = x < 1 ? Math.Max(.62, x) : Math.Pow(x, .74); if (Math.Abs(x - masstab) < .004 && Inhalt.LayoutTransform is ScaleTransform) return; masstab = x; Inhalt.LayoutTransform = new ScaleTransform(x, x); Dialog.LayoutTransform = new ScaleTransform(x, x); Film.Masstab = x;
        }
        void Rahmen()
        {
            bool gross = WindowState == WindowState.Maximized; GrossAn.Sicht(!gross); GrossAus.Sicht(gross); AutomationProperties.SetName(KGross, gross ? "Fenster verkleinern" : "Vergrößern"); Rand.Sicht(!gross);
            // Windows schiebt ein großes Fenster um seinen unsichtbaren Rand über den Bildschirm hinaus
            var r = SystemParameters.WindowResizeBorderThickness; Wurzel.Margin = gross && !voll ? new Thickness(r.Left + 4, r.Top + 4, r.Right + 4, r.Bottom + 4) : new Thickness(0); Bildlauf();
        }
        void Vollbild() { if (!voll) { vorVoll = WindowState; voll = true; WindowState = WindowState.Normal; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; WindowState = WindowState.Maximized; } else { voll = false; WindowStyle = WindowStyle.SingleBorderWindow; ResizeMode = ResizeMode.CanResize; WindowState = vorVoll; } Rahmen(); }
        protected override void OnSourceInitialized(EventArgs e) { base.OnSourceInitialized(e); try { int rund = 2, dunkel = 1; var h = new WindowInteropHelper(this).Handle; DwmSetWindowAttribute(h, 33, ref rund, 4); DwmSetWindowAttribute(h, 20, ref dunkel, 4); } catch (Exception) { } }
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int was, ref int wert, int laenge);

        // ------------------------------------------------------------ Start

        async void Los()
        {
            if (App.S.Bilder.Length > 0) { await Bilderprobe(App.S.Bilder); return; }
            App.Z.Geaendert += Melden; App.Z.Erledigt += Erledigt; App.Z.Schliessen += () => { schliesst = true; Klang.Schluss(); Close(); App.Ende(0); }; Malen(App.Z.Jetzt); Keyboard.Focus(this); var ton = Task.Run(() => Klang.Start()); if (!App.S.Uninstall) App.Z.Starten();
            try { kulisse.Zuerst(Fahrer.Lesen().Moped); } catch (Exception) { }
            bool film = !App.S.Uninstall && !App.S.NachUpdate && App.S.AltWeg.Length == 0 && !Beweg.Ruhig; var erste = Task.Run(() => Szene.Laden(kulisse.Erste));
            try
            {
                if (film) { filmLaeuft = true; Decke.Opacity = 0; var motor = Task.Run(() => Szene.Laden("motor")); var kopf = Task.Run(() => Szene.Laden("kopf")); await ton; await Film.Spielen(Bild, motor, kopf, erste, () => { }); kulisse.Uebernehmen(true); }
                else { if (!Beweg.Ruhig) Bild.Regie = t => new Stimmung { Naehe = 1.05 }; Bild.Setzen(await erste); await ton; kulisse.Uebernehmen(Beweg.Ruhig); if (!Beweg.Ruhig) { Bild.Starten(); Beweg.Los(Bild, OpacityProperty, 0, 1, 400); } else Bild.Malen(0); }
            }
            catch (Exception x) { App.Sys.Protokoll("Bühne: " + x); }
            filmLaeuft = false; Einblenden(); Messen(); if (App.S.Uninstall) { App.Z.Starten(); await Task.Delay(400); EntfernenFragen(); }
        }
        void Einblenden()
        {
            Beweg.Los(Verlaeufe, OpacityProperty, null, 1, 420); Beweg.Los(Leiste, OpacityProperty, 0, 1, 260); if (!(Leiste.RenderTransform is TranslateTransform)) Leiste.RenderTransform = new TranslateTransform(); Beweg.Los(Leiste.RenderTransform, TranslateTransform.XProperty, -72, 0, 360, 0, Beweg.Hart); Beweg.Los(Kopf, OpacityProperty, 0, 1, 300, 200); int i = 0; foreach (var k in wege.Keys) Beweg.Rein_(k, -18, 0, 260, 120 + 45 * i++);
            aktuell = null; Zeige(SStart); Dispatcher.BeginInvoke(new Action(() => { if (!Dialog.Offen) SStart.Knopf.Focus(); }), System.Windows.Threading.DispatcherPriority.Input);
        }

        // ------------------------------------------------------------ Blättern

        public void Gehe(Seite s) { var n = wege.First(k => k.Value == s).Key; if (n.IsChecked == true) Zeige(s); else n.IsChecked = true; }
        void Nav_Checked(object s, RoutedEventArgs e) { Seite z; if (!IsLoaded || aktuell == null || !wege.TryGetValue((RadioButton)s, out z)) return; Zeige(z); }
        void Nav_Click(object s, RoutedEventArgs e) { Klang.Spiele("schritt", .5f); }
        void Zeige(Seite neu)
        {
            if (aktuell == neu) return; var alt = aktuell; aktuell = neu; int nr = wege.Values.ToList().IndexOf(neu); if (nr >= 0) Beweg.Los(MarkeOrt, TranslateTransform.YProperty, null, 52 * nr, 220, 0, Beweg.Hart); Marke.Sicht(nr >= 0); if (neu == SWeg) Leiste.Visibility = Visibility.Collapsed;
            if (alt != null) { if (alt.IsKeyboardFocusWithin) Focus(); alt.Verlassen(); alt.IsHitTestVisible = false; Beweg.Los(alt, OpacityProperty, null, 0, 80, 0, Beweg.Aus, () => { if (aktuell != alt) alt.Visibility = Visibility.Collapsed; }); }
            neu.IsHitTestVisible = true; neu.Visibility = Visibility.Visible; neu.BeginAnimation(OpacityProperty, null); neu.Opacity = 1; if (alt != null) Beweg.Los(neu, OpacityProperty, 0, 1, 100, 70, Beweg.Aus); neu.Zeigen(App.Z.Jetzt); neu.Betreten(); int i = 0; foreach (var t in neu.Teile.ToList()) Beweg.Rein_(t, 0, alt == null ? 22 : 12, alt == null ? 380 : 180, (alt == null ? 40 : 30) + (alt == null ? 55 : 14) * Math.Min(8, i++));
            bool offen = neu == SStart || neu == SWeg; Beweg.Los(Decke, OpacityProperty, null, offen ? 0 : 1, 180); kulisse.Wechselt = offen; Bildlauf();
        }
        /// <summary>Die Bühne läuft nur, wenn man sie sieht. Im Hintergrund langsamer, auf anderen Seiten gar nicht.</summary>
        void Bildlauf()
        {
            if (Beweg.Ruhig || Bild.Szene == null) { Bild.Anhalten(); return; } if (filmLaeuft) return; bool zu = WindowState == WindowState.Minimized || !IsVisible, verdeckt = aktuell != null && aktuell != SStart && aktuell != SWeg; Bild.Takt = IsActive ? Bild.Mindestens : .06; if (zu) { Bild.Anhalten(); return; } if (!verdeckt) { Bild.Starten(); return; }
            var s = aktuell; Task.Delay(260).ContinueWith(t => Dispatcher.BeginInvoke(new Action(() => { if (aktuell == s) Bild.Anhalten(); })));
        }
        /// <summary>Schafft der Rechner die Bewegung nicht, erst nur jedes zweite Bild, dann ein ruhiges Bild. Gilt für diesen Start, die Einstellung bleibt.</summary>
        async void Messen()
        {
            if (Environment.GetEnvironmentVariable("ZWEITAKT_BEWEGT") == "1") return;
            for (int stufe = 0; stufe < 2; stufe++)
            {
                await Task.Delay(2500); if (Beweg.Ruhig || !IsActive || aktuell != SStart || schliesst) return; int n = Bild.Gemalt; var uhr = Stopwatch.StartNew(); await Task.Delay(3000); if (!IsActive || aktuell != SStart || Beweg.Ruhig) return; double je = (Bild.Gemalt - n) / uhr.Elapsed.TotalSeconds; App.Sys.Protokoll("Bilder je Sekunde: " + je.ToString("0"));
                if (je > (stufe == 0 ? 38 : 18)) return; if (stufe == 0) { Bild.Mindestens = .03; continue; } Beweg.Ruhig = true; kulisse.Uebernehmen(true); Bildlauf(); Bild.Malen(0);
            }
        }
        public void RuhigSetzen() { Beweg.Ruhig = WenigBewegung; kulisse.Uebernehmen(true); Bildlauf(); Bild.Malen(0); }

        System.Windows.Threading.DispatcherTimer auf;
        void Leiste_Enter(object s, MouseEventArgs e) { if (auf == null) { auf = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(130) }; auf.Tick += (a, b) => { auf.Stop(); Breit(true); }; } auf.Start(); }
        void Leiste_Leave(object s, MouseEventArgs e) { if (auf != null) auf.Stop(); Breit(false); }
        void Leiste_Fokus(object s, DependencyPropertyChangedEventArgs e) { if (InputManager.Current.MostRecentInputDevice is KeyboardDevice) Breit(Leiste.IsKeyboardFocusWithin); }
        void Breit(bool an) { Beweg.Los(Leiste, WidthProperty, null, an ? 220 : 72, 190, 0, Beweg.Hart); Beweg.Los(LeisteDicht, OpacityProperty, null, an ? 1 : 0, 160); Beweg.Los(LeisteSchatten, OpacityProperty, null, an ? 1 : 0, 190); }

        // ------------------------------------------------------------ Zustand malen

        /// <summary>Kommen Meldungen schneller, als gezeichnet wird, zählt nur die letzte. Sonst liefe die Anzeige dem Download hinterher.</summary>
        void Melden(Zustand z) { wartet = z; if (gemeldet) return; gemeldet = true; Dispatcher.BeginInvoke(new Action(() => { gemeldet = false; Malen(wartet); }), System.Windows.Threading.DispatcherPriority.Loaded); }
        Zustand wartet; bool gemeldet;
        // Seiten, die man nicht sieht, holen sich den Stand beim Öffnen (Zeige). Nur Downloads läuft mit, von dort kommt der Ton
        void Malen(Zustand z)
        {
            if (aktuell != null) aktuell.Zeigen(z); if (aktuell != SLaden && (arbeitete || z.Arbeit != Taetigkeit.Keine)) SLaden.Zeigen(z); string netz; var ampel = Netz(z, out netz); var f = ampel == Ampel.Gruen ? "#4CD07D" : ampel == Ampel.Gelb ? "#FFB020" : ampel == Ampel.Rot ? "#FF5A55" : "#7C8494"; NetzPunkt.Fill = NetzHof.Fill = Farbe.B(Farbe.C(f)); NetzText.Text = netz; VersionText.Text = z.Installiert.Length > 0 ? "Version " + z.Installiert : "Launcher " + z.LauncherVersion; Netzzeile.ToolTip = netz + (ampel != z.Verbindung ? ampel == Ampel.Rot ? ". Der Download wartet." : "" : z.SuchText.Length > 0 ? ". " + z.SuchText : "");
            bool an = z.Arbeit != Taetigkeit.Keine; LadeRing.Sicht(an); LadeRing.Wert = z.Stand.Anteil; Balken.ProgressState = !an ? z.Fehler != null ? TaskbarItemProgressState.Error : TaskbarItemProgressState.None : z.Pause || SeiteLaden.OhneNetz(z) ? TaskbarItemProgressState.Paused : TaskbarItemProgressState.Normal; Balken.ProgressValue = an ? z.Stand.Anteil : z.Fehler != null ? 1 : 0;
            if (an && !arbeitete && !filmLaeuft && aktuell == SStart) Gehe(SLaden); arbeitete = an;
        }
        bool arbeitete;
        /// <summary>Der Punkt unten in der Leiste. Verbindung im Zustand kommt nur von der letzten Suche nach Updates, und während eines Auftrags wird nicht gesucht. Solange geladen wird, weiß es der Download besser.</summary>
        static Ampel Netz(Zustand z, out string text)
        {
            var f = z.Stand; bool laedt = z.Arbeit != Taetigkeit.Keine && f.Phase == Phase.Laden && !f.AusOrdner; bool weg = SeiteLaden.OhneNetz(z); if (laedt && weg && z.Verbindung != Ampel.Rot) { text = "Keine Verbindung"; return Ampel.Rot; }
            if (laedt && !weg && !z.Pause && f.Tempo > 0 && z.Verbindung != Ampel.Gruen) { text = "Verbunden"; return Ampel.Gruen; } text = z.VerbindungText; return z.Verbindung;
        }

        async void Erledigt(Ergebnis e)
        {
            if (e.Arbeit == Taetigkeit.Entfernen && e.Gut) { entfernt = true; SWeg.Setzen(e.Text); Zeige(SWeg); return; }
            if (e.Abgebrochen) { if (zumSchliessen) { Schliessen(); return; } if (App.Z.Jetzt.Stand.Wartet) { var egal = App.Z.Suchen(); } return; }          // ohne Netz angehalten: gleich nachsehen, sonst zeigt der Punkt noch eine halbe Minute grün
            if (!e.Gut) { Fehler(e.Fehler); return; }
            Nachvorn(); if (e.Arbeit == Taetigkeit.Reparieren || e.Arbeit == Taetigkeit.Umziehen) { Klang.Spiele("schritt", .7f); await Dialog.Fragen(e.Titel.ToUpper(SeiteStart.Deutsch) + ".", e.Text, "", new[] { "!Alles klar" }); return; }
            await SLaden.Anspringen(); if (App.Z.Jetzt.Arbeit != Taetigkeit.Keine) return; SStart.Fertig(e.Arbeit == Taetigkeit.Installieren ? "LÄUFT.\nLOS GEHT'S." : "FRISCH\nGETANKT."); bool da = aktuell == SLaden; if (da) Gehe(SStart); kulisse.Ruck(2.2); if (App.S.Starten) { App.S.Starten = false; await Task.Delay(2200); Spielen(); }
        }
        void Nachvorn() { if (!IsActive) try { FlashWindow(new WindowInteropHelper(this).Handle, true); } catch (Exception) { } }
        [DllImport("user32.dll")] static extern bool FlashWindow(IntPtr h, bool an);

        // ------------------------------------------------------------ Knöpfe

        public async void Haupt()
        {
            var z = App.Z.Jetzt; if (!z.KnopfAn) return; if (z.Knopf == Knopf.Spielen) { Spielen(); return; } if (z.IstInstalliert) { App.Z.Haupt(); return; }
            if (await Dialog.OrtFragen("WOHIN DAMIT?", "Das Spiel bekommt dort einen eigenen Ordner.", z.VorschlagOrdner, z.Knopf == Knopf.Weiterladen ? "Weiterladen" : "Installieren", true) == 0) App.Z.Haupt(Dialog.GewaehlterOrdner, Dialog.MitDesktop, Dialog.MitStartmenue);
        }
        public async void SpielAussuchen()
        {
            var z = App.Z.Jetzt; if (z.Funde.Count > 1) { int n = await Dialog.AuswahlFragen("WELCHES?", "Auf deinem PC liegt das Spiel mehrmals. Der Launcher hält das gewählte aktuell.", z.Funde, z.Ordner); if (n >= 100) { App.Z.FundNehmen(z.Funde[n - 100]); return; } if (n != 0) return; }
            string o = null; try { o = WindowsSystem.OrdnerWaehlen(new WindowInteropHelper(this).Handle, z.Ordner.Length > 0 ? z.Ordner : z.VorschlagOrdner); } catch (Exception x) { App.Sys.Protokoll("Ordnerwahl: " + x.Message); } if (o == null) return;
            var a = App.Z.OrdnerNehmen(o); if (await Dialog.Fragen(a.Gut ? "GEFUNDEN." : "NICHTS DA.", a.Text, "", a.Gut ? new[] { "!Alles klar" } : new[] { "!Anderer Ordner", "-Abbrechen" }, null, null, !a.Gut) == 0 && !a.Gut) SpielAussuchen();
        }
        public async void UmzugFragen() { var z = App.Z.Jetzt; if (await Dialog.OrtFragen("WOHIN DAMIT?", "Das ganze Spiel zieht in den neuen Ordner um. Deine Spielstände bleiben, wo sie sind.", z.Ordner, "Verschieben", false) == 0 && !string.Equals(Dialog.GewaehlterOrdner, z.Ordner, StringComparison.OrdinalIgnoreCase)) { var egal = App.Z.Umziehen(Dialog.GewaehlterOrdner); } }
        bool zumSchliessen;
        public async void AnhaltenFragen(bool schliessen)
        {
            var z = App.Z.Jetzt; if (!z.KannAnhalten) { if (schliessen) await Dialog.Fragen("GLEICH FERTIG.", "Die letzten Handgriffe laufen gerade. Das dauert nur noch einen Moment.", "", new[] { "!Alles klar" }); return; } bool laden = z.Arbeit == Taetigkeit.Installieren || z.Arbeit == Taetigkeit.Aktualisieren;
            int n = await Dialog.Fragen("ANHALTEN?", laden ? "Was schon da ist, bleibt liegen. Beim nächsten Mal geht es dort weiter." : "Es ist noch nicht fertig.", "", new[] { "!Weitermachen", schliessen ? "Anhalten und schließen" : "Anhalten" }, laden && !z.IstInstalliert ? "Angefangenen Download löschen" : null, "Macht den Platz wieder frei."); if (n != 1) return; zumSchliessen = schliessen; bool behalten = !Dialog.Angekreuzt; App.Z.Anhalten(behalten); if (schliessen) { await Task.Delay(4000); if (!schliesst) Schliessen(); }
        }
        public async void EntfernenFragen()
        {
            int n = await Dialog.Fragen("MOTOR AUS?", "Das Spiel wird von deinem PC gelöscht.", "", new[] { "xEntfernen", App.S.Uninstall ? "-Doch behalten" : "-Abbrechen" }, "Spielstände auch löschen", "Mopeds, Geld und Einstellungen sind dann weg."); if (n == 0) { var egal = App.Z.Entfernen(Dialog.Angekreuzt); } else if (App.S.Uninstall) Schliessen();
        }

        public async void Spielen()
        {
            if (startet || App.Z.Jetzt.Arbeit != Taetigkeit.Keine) return; SEinst.Schreiben(); Process p; try { p = App.Z.Spielen(); } catch (Exception x) { Fehler(x); return; }
            // Antreten, bis das Spielfenster da ist. Der Launcher blendet aus und passt auf, bis das Spiel im Menü ist, und danach noch eine Minute
            startet = true; if (aktuell != SStart) Gehe(SStart); Klang.Spiele("anspringen", .85f); kulisse.Losfahren(true); foreach (var k in new[] { 100, 920, 1880, 3450 }) { double s = k > 1000 ? 2.4 : 1.5; Task.Delay(k).ContinueWith(t => Dispatcher.BeginInvoke(new Action(() => kulisse.Ruck(s)))).GetAwaiter(); }
            var stand = App.Z.Spielstand; var auf = new Aufpasser(App.Z.LetzterStart, Aufpasser.Auf(p, WindowsSystem.Antwortet), () => SpielMeldung.Lesen(stand, App.Z.LetzterStart.Merker), () => DateTime.UtcNow); Begleiter hinweis = null; Action beenden = () => { auf.Start.Haengt = true; App.Sys.Protokoll("Der Spieler bricht ab, das Fenster steht seit " + (int)auf.StehtSeit + " s"); try { p.Kill(); } catch (Exception x) { App.Sys.Protokoll("Beenden: " + x.Message); } };
            var weg = auf.Laufen(w => { if (w.Hinweis) { if (hinweis == null) hinweis = new Begleiter { Abbrechen = beenden }; hinweis.Zeigen(w); } else if (hinweis != null) hinweis.Weg_(); }); await Task.WhenAny(weg, Task.Delay(Beweg.Ruhig ? 1200 : 4300)); if (!weg.IsCompleted) { Beweg.Los(Wurzel, OpacityProperty, null, 0, 420); await Task.Delay(460); Hide(); Bild.Anhalten(); App.Freigeben(); }
            await weg; if (hinweis != null) hinweis.Close(); if (!auf.Start.Zu) App.Z.SpielImMenue(auf.Start); var aus = auf.Start.Zu ? App.Z.SpielEnde(auf.Start) : null; if (aus == null) { schliesst = true; Klang.Schluss(); Merken(); Close(); App.Ende(0); return; }
            startet = false; kulisse.Losfahren(false); Show(); Beweg.Los(Wurzel, OpacityProperty, null, 1, 250); Bildlauf(); Activate(); Klang.Spiele("fehler", .8f); if (auf.Start.Haengt) { Spielen(); return; }
            for (var fertig = false; !fertig;)
            {
                int n = await Dialog.Fragen(aus.Titel, aus.Text, aus.Rat, new[] { "!" + aus.Knopf, "Bericht kopieren", "-Schließen" }, null, null, true); fertig = n != 1; if (n == 0) { Spielen(); return; }
                if (n == 1) { bool gut = BerichtKopieren(); aus.Rat = gut ? "Der Bericht ist kopiert. Füge ihn mit Strg und V in eine Nachricht ein." : "Das Kopieren ging nicht. Klicke noch einmal."; }
            }
        }

        public async void Fehler(Exception x)
        {
            var f = x as SetupFehler; App.Sys.Protokoll("Anzeige Fehler: " + (f != null ? f.Grund + ": " + f.Message + " | " + f.InnerException : "" + x)); code = 1; Klang.Spiele("fehler", .8f); bool seite = f != null && App.H.Seite.StartsWith("http") && (f.Grund == Grund.KeinNetz || f.Grund == Grund.NichtGefunden || f.Grund == Grund.Beschaedigt || f.Grund == Grund.LauncherZuAlt);
            var k = new List<string> { "!Nochmal", "Bericht kopieren" }; if (seite) k.Add("Im Browser laden"); k.Add("-Schließen"); int n = await Dialog.Fragen("ABGEWÜRGT.", f != null ? f.Message : "Da ist etwas schiefgegangen.", f != null ? f.Rat : "Klicke auf \u201eNochmal\u201c. Hilft das nicht, starte den PC neu und versuche es wieder. Meldung: " + x.Message, k.ToArray(), null, null, true);
            if (n == 0) { code = 0; if (f != null && f.Grund == Grund.Allgemein && App.Z.Jetzt.Knopf == Knopf.Spielen && App.Z.Jetzt.Fehler == null) Spielen(); else { var egal = App.Z.Nochmal(); } } else if (n == 1) BerichtKopieren(); else if (seite && n == 2) Oeffnen(App.H.Seite);
        }

        public static bool BerichtKopieren() { try { var t = App.Z.Bericht(); for (int i = 0; i < 5; i++) try { Clipboard.SetDataObject(t, true); return true; } catch (COMException) { System.Threading.Thread.Sleep(60); } } catch (Exception x) { App.Sys.Protokoll("Bericht: " + x.Message); } return false; }
        public static void Oeffnen(string p) { try { Process.Start(new ProcessStartInfo(p) { UseShellExecute = true }); } catch (Exception x) { App.Sys.Protokoll(p + ": " + x.Message); } }
        /// <summary>einstellungen.json des Spiels.</summary>
        public static string WerteDatei { get { return Path.Combine(App.Z.Spielstand, "einstellungen.json"); } }

        // ------------------------------------------------------------ Fenster, Tasten

        void Ton_Click(object s, RoutedEventArgs e) { TonSetzen(Klang.Stumm); }
        public void TonSetzen(bool an) { TonZeigen(!an); App.L.Ton = an; App.L.Speichern(); SEinst.TonStand(); }
        void TonZeigen(bool stumm) { Klang.Stumm = stumm; TonAn.Sicht(!stumm); TonAus.Sicht(stumm); }
        void Klein_Click(object s, RoutedEventArgs e) { WindowState = WindowState.Minimized; }
        void Gross_Click(object s, RoutedEventArgs e) { if (voll) Vollbild(); else WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized; }
        void Zu_Click(object s, RoutedEventArgs e) { if (App.Z.Jetzt.Arbeit != Taetigkeit.Keine && !entfernt) AnhaltenFragen(true); else Schliessen(); }
        public void Schliessen_() { Schliessen(); }

        void Taste(object s, KeyEventArgs e)
        {
            if (filmLaeuft || e.OriginalSource is TextBox && e.Key != Key.Escape) return; bool strg = (Keyboard.Modifiers & ModifierKeys.Control) != 0; e.Handled = true;
            if (e.Key == Key.F11) Vollbild(); else if (e.Key == Key.Escape && Dialog.Offen) Dialog.Wegklicken(); else if (Dialog.Offen) e.Handled = false; else if (e.Key == Key.Escape) { if (voll) Vollbild(); else if (aktuell != SStart && aktuell != SWeg) { Klang.Spiele("zurueck", .6f); Gehe(SStart); } else if (aktuell == SWeg) Zu_Click(null, null); }
            else if (e.Key == Key.F5) { var egal = App.Z.Suchen(); } else if (strg && e.Key >= Key.D1 && e.Key <= Key.D5) wege.Keys.ElementAt(e.Key - Key.D1).IsChecked = true; else if (e.Key == Key.M && Keyboard.Modifiers == ModifierKeys.None) Ton_Click(null, null); else if (aktuell != null && !(e.OriginalSource is Slider) && !Leiste.IsKeyboardFocusWithin && aktuell.Taste(e.Key)) { } else e.Handled = false;
        }
        void Merken() { if (probe || App.S.Bilder.Length > 0 || entfernt) return; App.L.WertSetzen("gross", WindowState == WindowState.Maximized && !voll); var r = RestoreBounds; if (!r.IsEmpty && r.Width > 400) { App.L.WertSetzen("breite", Math.Round(r.Width)); App.L.WertSetzen("hoehe", Math.Round(r.Height)); } }
        void Schliessen()
        {
            if (schliesst) return; SEinst.Schreiben(); Merken(); schliesst = true; Klang.Motor(2300, 0); Beweg.Los(Wurzel, OpacityProperty, null, 0, 170, 0, Beweg.Aus, () => { Bild.Anhalten(); Klang.Schluss(); Close(); if (entfernt) App.LauncherResteWeg(); App.Ende(code); });
        }
    }
}
