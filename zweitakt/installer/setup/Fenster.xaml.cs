// Die Oberfläche: Seitenwechsel, Startseite, Fortschritt, Einstellungen, Auftakt und Anspringen. Die Arbeit selbst macht Engine.cs.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Shell;
using System.Windows.Threading;

namespace ZweitaktSetup
{
    public partial class Fenster : Window
    {
        static readonly string[][] Tipps = {
            new[] { "KUPPLUNGS-WHEELIE", "Halte Umschalt, gib mit W Gas und lass Umschalt schlagartig los. Dann kommt das Vorderrad hoch." },
            new[] { "STOPPIE", "Rollst du flott, dann drück Umschalt und S. Das Hinterrad hebt ab. Loslassen, bevor es zu viel wird." },
            new[] { "LEERLAUF", "Tippst du Umschalt nur kurz an, bist du im Leerlauf. Praktisch an der Ampel." },
            new[] { "GERÜCHT", "Hinter dem McDonald's brennt nachts manchmal noch Licht. Wer da schraubt, sagt dir keiner." },
            new[] { "TUNING", "Mehr Leistung ist nur die halbe Miete. Bremsen und Fahrwerk sollten mitwachsen." },
            new[] { "VERSCHLEISS", "Teile gehen kaputt, wenn du sie quälst. Hör auf den Motor, bevor er aufhört." },
            new[] { "HEIMSHEIM", "Die Hügel stammen aus echten Höhendaten. Der Berg im Spiel ist so steil wie der echte." } };
        static readonly Dictionary<string, string> GrafikTexte = new Dictionary<string, string> { { "auto", "Das Spiel misst mit und stellt alles so ein, dass es flüssig läuft. Das passt fast immer." }, { "niedrig", "Für Laptops und ältere Rechner." }, { "mittel", "Für ältere und kleinere Grafikkarten." }, { "hoch", "Für gute Grafikkarten wie die RTX 3060 Ti." }, { "ultra", "Nur für sehr starke Grafikkarten. Braucht mehr als doppelt so viel wie Hoch." } };

        readonly DispatcherTimer tippTakt = new DispatcherTimer { Interval = TimeSpan.FromSeconds(7.5) }, schreibTakt = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(300) };
        readonly CubicEase aus = new CubicEase { EasingMode = EasingMode.EaseOut };
        bool ruhig = !SystemParameters.ClientAreaAnimation, arbeitet, nichtMehr, vorbei, schliesst, startet, probe, fuellt = true; int tipp, code;
        Grid aktuell; Installation da; CancellationTokenSource halt; bool verwerfen; Einrichter einrichter; Action nochmal; string titel = "", arbeitsort = "", umzugVon = "";
        Manifest m; bool online; SetupFehler netzfehler; long updateGroesse = -1; DateTime nachgesehen; SpielEinstellungen spielWerte; Action schreiben;

        public Fenster()
        {
            InitializeComponent();
            // kleine Bildschirme: alles zusammen verkleinern statt abschneiden
            var f = SystemParameters.WorkArea; double x = Math.Min(1, Math.Min(f.Width / 1368, f.Height / 808)); if (x < 1) { Wurzel.LayoutTransform = new ScaleTransform(x, x); Width = 1368 * x; Height = 808 * x; }
            Kopf.MouseLeftButtonDown += (s, e) => { if (e.ButtonState == MouseButtonState.Pressed) try { DragMove(); } catch (InvalidOperationException) { } };
            ContentRendered += (s, e) => App.Sys.Protokoll("Fenster da nach " + (int)(DateTime.Now - Process.GetCurrentProcess().StartTime).TotalMilliseconds + " ms, Rechenzeit " + (int)Process.GetCurrentProcess().TotalProcessorTime.TotalMilliseconds + " ms");
            PreviewKeyDown += Taste; Loaded += (s, e) => Los(); Closing += (s, e) => { if (!schliesst) { e.Cancel = true; Zu_Click(null, null); } };
            tippTakt.Tick += (s, e) => NaechsterTipp(); schreibTakt.Tick += (s, e) => Schreiben();
            foreach (var b in Alle<Button>(this)) { var k = b; k.MouseEnter += (s, e) => Klang.Spiele("hover", .5f); k.Click += (s, e) => Klang.Spiele(ReferenceEquals(k.Style, FindResource("Leise")) ? "zurueck" : "klick", .7f); }
            foreach (var c in Alle<CheckBox>(this)) c.Click += (s, e) => Klang.Spiele("klick", .5f); foreach (var c in Alle<RadioButton>(this)) c.Click += (s, e) => Klang.Spiele("klick", .5f);
            ODesktop.IsChecked = App.S.Desktop; OStart.IsChecked = App.S.Startmenue; if (!App.L.Ton) TonZeigen(true);
        }

        static IEnumerable<T> Alle<T>(DependencyObject o) where T : DependencyObject { foreach (var k in LogicalTreeHelper.GetChildren(o).OfType<DependencyObject>()) { var t = k as T; if (t != null) yield return t; foreach (var x in Alle<T>(k)) yield return x; } }

        async void Los()
        {
            if (App.S.Bilder.Length > 0) { await Bilderprobe(App.S.Bilder); return; }
            da = App.Vorhanden(); m = App.L.Gemerkt(); OOrdner.Text = da != null ? da.Ordner : App.Wunschordner; Keyboard.Focus(this); if (!App.S.Uninstall) Nachsehen();
            await Task.Run(() => Klang.Start()); Tacho.Starten();
            if (!App.S.Uninstall && !App.S.NachUpdate && App.S.AltWeg.Length == 0 && !ruhig) await AuftaktSpielen(); else { Schleife.Starten(); Schleife.Opacity = 1; }
            Ein(Kopf, 1, 350); Ein(Fuss, 1, 600);
            if (!App.S.Uninstall) { Heim(false); AutomatischLos(); return; }
            if (da == null) { GText.Text = "Auf diesem PC ist kein ZWEITAKT installiert. Es gibt nichts zu entfernen."; Zeige(SWeg); } else Zeige(SEntfernen);
        }

        // ------------------------------------------------------------ Bewegung

        void Bewege(IAnimatable o, DependencyProperty p, double? von, double nach, double ms, double ab = 0, IEasingFunction e = null, Action danach = null)
        {
            if (ruhig) { o.BeginAnimation(p, null); ((DependencyObject)o).SetValue(p, nach); if (danach != null) danach(); return; }       // Windows-Einstellung "keine Animationen"
            var a = new DoubleAnimation { To = nach, Duration = TimeSpan.FromMilliseconds(Math.Max(1, ms)), BeginTime = TimeSpan.FromMilliseconds(ab), EasingFunction = e }; if (von.HasValue) a.From = von;
            if (danach != null) a.Completed += (s, x) => danach(); o.BeginAnimation(p, a, HandoffBehavior.SnapshotAndReplace);
        }
        void Ein(UIElement o, double deckkraft, double ms, double ab = 0, Action danach = null) { Bewege(o, OpacityProperty, null, deckkraft, ms, ab, aus, danach); }
        /// <summary>Seitenwechsel: das Alte gleitet kurz weg, das Neue kommt Zeile für Zeile nach.</summary>
        void Zeige(Grid neu, bool zurueck = false)
        {
            var alt = aktuell; if (alt == neu) return; Schreiben(); if (App.S.Test) App.Sys.Protokoll("Seite " + neu.Name.Substring(1)); aktuell = neu; double r = zurueck ? -1 : 1;
            if (alt != null)
            {
                alt.IsHitTestVisible = false; var t = new TranslateTransform(); alt.RenderTransform = t; Bewege(t, TranslateTransform.XProperty, 0, -34 * r, 180, 0, new CubicEase { EasingMode = EasingMode.EaseIn });
                Ein(alt, 0, 170, 0, () => { if (aktuell != alt) alt.Visibility = Visibility.Collapsed; }); Klang.Spiele("schritt", .45f);
            }
            neu.BeginAnimation(OpacityProperty, null); neu.Opacity = 1; neu.RenderTransform = null; neu.Visibility = Visibility.Visible; neu.IsHitTestVisible = true; double ab = alt == null ? 0 : 170; int i = 0;
            foreach (var teil in neu.Children.OfType<Panel>().SelectMany(p => p.Children.OfType<UIElement>()))
            {
                var t = new TranslateTransform(ruhig ? 0 : 46 * r, 0); teil.RenderTransform = t; if (ruhig) { teil.BeginAnimation(OpacityProperty, null); teil.Opacity = 1; continue; }
                Bewege(teil, OpacityProperty, 0, 1, 320, ab + i * 48, aus); Bewege(t, TranslateTransform.XProperty, 46 * r, 0, 440, ab + i * 48, aus); teil.Opacity = 0; i++;
            }
            Ein(Lage, neu == SStart ? 1 : 0, 300); if (!probe) FussSetzen(); if (alt != null) Ein(Fuss, neu == SFertig ? 0 : 1, 300); Ein(Ruhe, neu == SMehr || neu == SNeu ? 1 : 0, 320); RadKnopf.Visibility = neu == SStart || neu == SOrt || neu == SFertig || neu == SNeu ? Visibility.Visible : Visibility.Hidden;
            if (neu != SFertig && Schleife.StandbildDeckkraft > 0) Bewege(Schleife, Bildschleife.StandbildDeckkraftProperty, null, 0, 420); if (!ruhig) Bewege(Schleife, Bildschleife.VersatzProperty, null, neu == SStart ? 0 : neu == SLaden ? -14 : -24, 700, 0, aus);
            Tachoanzeige(neu == SLaden || (neu == SFertig && !ruhig && Tacho.Opacity > .5));
            Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(() => { var b = Alle<Button>(neu).FirstOrDefault(x => x.Style == FindResource("Haupt") && x.IsEnabled && x.IsVisible) ?? (neu == SEntfernen ? EBleib : Alle<Button>(neu).FirstOrDefault(x => x.Style == FindResource("Neben") && x.IsEnabled && x.IsVisible)); if (neu == SLaden) Keyboard.Focus(this); else if (b != null) b.Focus(); }));
        }
        void Tachoanzeige(bool an)
        {
            if (an) { Tacho.Visibility = Visibility.Visible; if (Tacho.Opacity < .5) { Bewege((ScaleTransform)Tacho.RenderTransform, ScaleTransform.ScaleXProperty, .90, 1, 520, 0, aus); Bewege((ScaleTransform)Tacho.RenderTransform, ScaleTransform.ScaleYProperty, .90, 1, 520, 0, aus); } Ein(Tacho, 1, 380, 120); Ein(Dunkel, 1, 420); }
            else { Ein(Tacho, 0, 260, 0, () => { if (aktuell != SLaden) Tacho.Visibility = Visibility.Collapsed; }); Ein(Dunkel, 0, 420); }
        }
        /// <summary>Auftakt, auf den Klang gelegt: der Schlag sitzt bei 0,62 s, da schlägt auch der Schriftzug ein.</summary>
        async Task AuftaktSpielen()
        {
            var weiter = new TaskCompletionSource<bool>(); MouseButtonEventHandler klick = (s, e) => weiter.TrySetResult(true); PreviewMouseDown += klick; KeyEventHandler taste = (s, e) => weiter.TrySetResult(true); PreviewKeyDown += taste;
            var g = (TransformGroup)AWort.RenderTransform; var neig = (SkewTransform)g.Children[0]; var schub = (TranslateTransform)g.Children[1];
            AWort.Opacity = 0; Auftakt.Visibility = Visibility.Visible; Schleife.Starten(); Klang.Spiele("auftakt", .8f); var ende = new PowerEase { Power = 4, EasingMode = EasingMode.EaseOut };
            Bewege(AStreif1, OpacityProperty, 0, 1, 90, 250); Bewege(AStreif1.RenderTransform, TranslateTransform.XProperty, 0, 2300, 620, 230, new CubicEase { EasingMode = EasingMode.EaseIn }); Bewege(AStreif2, OpacityProperty, 0, 1, 90, 330); Bewege(AStreif2.RenderTransform, TranslateTransform.XProperty, 0, 2200, 560, 320, new CubicEase { EasingMode = EasingMode.EaseIn });
            Bewege(AWort, OpacityProperty, 0, 1, 130, 400); Bewege(schub, TranslateTransform.XProperty, -840, 0, 330, 380, ende);
            var k = new DoubleAnimationUsingKeyFrames { BeginTime = TimeSpan.FromMilliseconds(380) }; foreach (var x in new[] { new[] { 0, -26.0 }, new[] { 230, -14.0 }, new[] { 330, 7.0 }, new[] { 470, -2.5 }, new[] { 620, 0.0 } }) k.KeyFrames.Add(new EasingDoubleKeyFrame(x[1], KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(x[0])), aus)); neig.BeginAnimation(SkewTransform.AngleXProperty, k);
            Bewege(Schleife, OpacityProperty, 0, 1, 900, 620, aus); Bewege(Schleife, Bildschleife.NaeheProperty, 1.12, 1, 2600, 560, aus);
            await Task.WhenAny(weiter.Task, Task.Delay(1750)); PreviewMouseDown -= klick; PreviewKeyDown -= taste;
            Bewege(schub, TranslateTransform.XProperty, null, -90, 240, 0, new CubicEase { EasingMode = EasingMode.EaseIn }); Ein(Auftakt, 0, 230, 0, () => Auftakt.Visibility = Visibility.Collapsed); await Task.Delay(170);
        }

        void NaechsterTipp()
        {
            var t = (TranslateTransform)LTipp.RenderTransform; Action setzen = () => { LTippKopf.Text = Tipps[tipp % Tipps.Length][0]; LTippText.Text = Tipps[tipp % Tipps.Length][1]; tipp++; };
            if (ruhig || LTippText.Text.Length == 0) { setzen(); return; }
            Bewege(t, TranslateTransform.XProperty, 0, -18, 180); Ein(LTipp, 0, 180, 0, () => { setzen(); Bewege(t, TranslateTransform.XProperty, 26, 0, 380, 0, aus); Ein(LTipp, 1, 320); });
        }

        // ------------------------------------------------------------ Startseite

        bool GibtNeues { get { return da != null && online && m != null && Einrichter.Vergleich(da.Version, m.Version) < 0; } }
        void Heim_Click(object s, RoutedEventArgs e) { Heim(true); }
        void Heim(bool zurueck) { StartFuellen(); Zeige(SStart, zurueck); if (!probe && !online && (DateTime.UtcNow - nachgesehen).TotalSeconds > 20 || !probe && (DateTime.UtcNow - nachgesehen).TotalMinutes > 10) Nachsehen(); }

        void FussSetzen() { Fuss.Text = (da != null ? "Version " + da.Version : "Launcher " + App.Version) + (App.S.Test ? "  ·  TESTMODUS" : ""); }

        void StartFuellen()
        {
            bool hat = da != null, neu = GibtNeues, weiter = !probe && Einrichter.Angefangen(hat ? da.Ordner : App.Wunschordner);
            STitel1.Text = !hat ? "BOCK AUF" : neu ? "NEUER" : "HELM AUF,"; STitel2.Text = !hat ? "HEIMSHEIM?" : neu ? "STOFF." : "GAS REIN.";
            SText.Text = !hat ? weiter ? "Ein Teil liegt schon da. Der Rest kommt jetzt, danach geht es los." : "50 Kubik, ein Dorf, deine Werkstatt. Einmal laden, dann geht es los."
                : neu ? "Version " + m.Version + " ist da." + (updateGroesse >= 0 ? " Dafür werden " + Einrichter.Groesse(Math.Max(1, updateGroesse)) + " geladen." : "") + (da.Uralt ? " Dieses eine Mal kommt alles neu, danach nur noch, was sich ändert." : " Deine Spielstände bleiben, wie sie sind.")
                : "Alles bereit. Dein Moped steht noch da, wo du es abgestellt hast.";
            SZahlen.Visibility = !hat && m != null ? Visibility.Visible : Visibility.Collapsed; SOrtReihe.Visibility = hat ? Visibility.Collapsed : Visibility.Visible; SOrtReihe.Tag = OOrdner.Text;
            if (m != null) { WLaden.Text = Einrichter.Groesse(m.Download); WPlatz.Text = Einrichter.Groesse(m.Entpackt); WVersion.Text = m.Version; }
            SHaupt.Content = !hat ? weiter ? "Weiterladen" : "Installieren" : neu ? weiter ? "Weiterladen" : "Aktualisieren" : "Spielen"; STrotzdem.Visibility = neu ? Visibility.Visible : Visibility.Collapsed;
            var n = hat && m != null ? m.Neu.FirstOrDefault() : null; SNeuKarte.Visibility = n != null && n.Punkte.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
            if (n != null) { SNeuKopf.Text = "NEU IN " + n.Version; SNeuPunkte.Children.Clear(); foreach (var p in n.Punkte.Take(3)) SNeuPunkte.Children.Add(Punkt(p, 13.5, 2)); SNeuMehr.Visibility = n.Punkte.Count > 3 || m.Neu.Count > 1 ? Visibility.Visible : Visibility.Collapsed; }
            bool lief = online || netzfehler != null; LagePunkt.Fill = (Brush)FindResource(neu ? "Akzent" : netzfehler != null ? "Schlecht" : online ? "Text2" : "Text3");
            LageText.Text = !lief ? "Schaue nach, ob es etwas Neues gibt …" : neu ? "Eine neue Version wartet" : netzfehler == null ? hat ? "Alles auf dem neuesten Stand" : "Bereit zum Laden" : hat ? netzfehler.Grund == Grund.KeinNetz ? "Kein Internet. Spielen geht trotzdem." : "Server gerade nicht erreichbar. Spielen geht trotzdem." : netzfehler.Grund == Grund.KeinNetz ? "Kein Internet. Zum Installieren brauchst du eine Verbindung." : "Server gerade nicht erreichbar.";
            FussSetzen();
        }

        /// <summary>Eine Zeile der Neuigkeiten, davor der schräge Strich aus dem Schriftzug.</summary>
        UIElement Punkt(string text, double groesse, int zeilen)
        {
            var d = new DockPanel { Margin = new Thickness(0, 3, 0, 3) }; var b = new Border { Width = 2, Height = 11, Background = (Brush)FindResource("Akzent"), Margin = new Thickness(3, 5, 13, 0), VerticalAlignment = VerticalAlignment.Top, RenderTransform = new SkewTransform(-14, 0) }; DockPanel.SetDock(b, Dock.Left); d.Children.Add(b);
            var t = new TextBlock { Text = text, FontSize = groesse, LineHeight = groesse + 6.5, Style = (Style)FindResource("Fliess") }; if (zeilen > 0) { t.MaxHeight = zeilen * t.LineHeight; t.TextTrimming = TextTrimming.CharacterEllipsis; } d.Children.Add(t); return d;
        }
        void ZuNeu_Click(object s, RoutedEventArgs e)
        {
            NListe.Children.Clear(); foreach (var n in m.Neu) { NListe.Children.Add(new TextBlock { Style = (Style)FindResource("Klein"), Foreground = (Brush)FindResource("Akzent"), FontSize = 18, Text = "VERSION " + n.Version, Margin = new Thickness(0, NListe.Children.Count > 0 ? 24 : 0, 0, 6) }); foreach (var p in n.Punkte) NListe.Children.Add(Punkt(p, 14.5, 0)); }
            Zeige(SNeu);
        }

        /// <summary>Fragt im Hintergrund nach der neuesten Version. Die Startseite ist da schon längst zu sehen und bedienbar.</summary>
        async void Nachsehen()
        {
            var e = App.Arbeiter(null); nachgesehen = DateTime.UtcNow;
            try
            {
                var neu = await Task.Run(() => e.Nachsehen(CancellationToken.None)); m = neu; online = true; netzfehler = null; if (!App.Q.AusOrdner) App.L.Merken(e.ManifestText); if (aktuell == SStart) StartFuellen();
                if (GibtNeues) { var d = da; long g = await Task.Run(() => e.UpdateGroesse(d, neu, CancellationToken.None)); updateGroesse = g; if (aktuell == SStart) StartFuellen(); }
                AutomatischLos(); await LauncherErneuern(e, neu, false);
            }
            catch (SetupFehler x)
            {
                netzfehler = x; online = false; App.Sys.Protokoll("Nachsehen: " + x.Message + " " + x.InnerException);
                if (x.Grund == Grund.LauncherZuAlt) { var l = Manifest.NurLauncher(e.ManifestText); if (l != null) try { if (aktuell == SStart) LageText.Text = "Der Launcher holt sich seine neue Version …"; await LauncherErneuern(e, l, true); return; } catch (Exception y) { App.Sys.Protokoll("Launcher: " + y.Message); } }
                if (aktuell == SStart) StartFuellen();
            }
            catch (Exception x) { App.Sys.Protokoll("Nachsehen: " + x); }
        }
        bool automatischVersucht;
        void AutomatischLos() { if (App.L.Automatisch && !automatischVersucht && GibtNeues && aktuell == SStart && !arbeitet && !startet) { automatischVersucht = true; Aktualisieren(); } }

        /// <summary>Der Launcher erneuert sich still: neue Datei laden, prüfen, an den eigenen Platz setzen. Sie gilt ab dem nächsten Öffnen, bei sofort = true startet er gleich neu.</summary>
        async Task LauncherErneuern(Einrichter e, Manifest neu, bool sofort)
        {
            if (App.S.NachUpdate || App.S.Aus.Length > 0 || Einrichter.Vergleich(App.Version, neu.LauncherVersion) >= 0) return;
            try { await Task.Run(async () => { var p = App.Selbst + ".neu"; await e.LauncherHolen(neu, p, CancellationToken.None); App.LauncherTauschen(p); }); App.Sys.Protokoll("Launcher erneuert: " + App.Version + " -> " + neu.LauncherVersion); }
            catch (Exception x) { App.Sys.Protokoll("Launcher bleibt " + App.Version + ": " + x.Message); if (sofort) throw; return; }
            if (sofort && !arbeitet && !startet) { App.Freigeben(); Process.Start(new ProcessStartInfo(App.Selbst, (App.S.Zeile("") + " /nachupdate").Trim()) { UseShellExecute = false }); Schliessen(); }
        }

        // ------------------------------------------------------------ Ordner

        void ZuOrt_Click(object s, RoutedEventArgs e) { PlatzZeigen(); Zeige(SOrt); }
        void Aendern_Click(object s, RoutedEventArgs e) { try { var o = WindowsSystem.OrdnerWaehlen(new WindowInteropHelper(this).Handle, OOrdner.Text); if (o != null) OOrdner.Text = Einrichter.ZielBestimmen(o); } catch (Exception x) { App.Sys.Protokoll("Ordnerauswahl: " + x.Message); OOrdner.Focus(); OOrdner.SelectAll(); } }
        void Ordner_Changed(object s, TextChangedEventArgs e) { if (OPlatz != null) PlatzZeigen(); }

        void PlatzZeigen()
        {
            long gesamt, frei = -1, braucht = (m == null ? 2500000000 : m.Entpackt) + 200000000; string lw = "";
            try { var z = Einrichter.Voll(OOrdner.Text); lw = Path.GetPathRoot(z).TrimEnd('\\'); frei = lw.Length > 0 ? WindowsSystem.Platz(z, out gesamt) : -1; WindowsSystem.Platz(z, out gesamt); } catch (Exception) { gesamt = 0; }
            bool gut = frei >= 0 && frei > braucht; double w = 540; OWeiter.IsEnabled = gut;
            if (frei < 0) { OBelegt.Width = OBraucht.Width = 0; OPlatz.Text = "Diesen Ordner gibt es nicht. Prüfe den Laufwerksbuchstaben."; OPlatz.Foreground = (Brush)FindResource("Schlecht"); return; }
            double b = gesamt > 0 ? (double)(gesamt - frei) / gesamt : 0, n = gesamt > 0 ? Math.Min(1 - b, Math.Max(.008, (double)braucht / gesamt)) : 0; OBelegt.Width = w * b; OBraucht.Width = Math.Min(w, w * (b + n)); Panel.SetZIndex(OBelegt, 2); OBraucht.Background = (Brush)FindResource(gut ? "Akzent" : "Schlecht");
            OPlatz.Text = gut ? "Braucht " + Einrichter.Groesse(braucht) + ". Auf " + lw + " sind " + Einrichter.Groesse(frei) + " frei." : "Auf " + lw + " sind nur " + Einrichter.Groesse(frei) + " frei. Du brauchst " + Einrichter.Groesse(braucht) + ". Wähle ein anderes Laufwerk.";
            OPlatz.Foreground = (Brush)FindResource(gut ? "Text2" : "Schlecht");
        }

        // ------------------------------------------------------------ Laden, Aktualisieren, Reparieren, Umziehen

        void Haupt_Click(object s, RoutedEventArgs e) { if (da == null) Installieren(); else if (GibtNeues) Aktualisieren(); else Spielen_Click(s, e); }
        void Installieren_Click(object s, RoutedEventArgs e) { Installieren(); }
        void Installieren() { Holen(OOrdner.Text, ODesktop.IsChecked == true, OStart.IsChecked == true, "ZWEITAKT: HEIMSHEIM ist startklar. Helm auf und los."); }
        void Aktualisieren() { Holen(da.Ordner, da.Desktop, da.Startmenue, "Die neue Version ist drauf. Deine Spielstände sind noch da, wo du sie gelassen hast."); }
        void Holen(string ziel, bool desktop, bool startmenue, string danach)
        {
            var a = App.NeuerAuftrag(ziel); a.Desktop = desktop; a.Startmenue = startmenue; App.L.Ziel = ziel; App.L.Speichern(); var bekannt = online ? m : null;
            Arbeiten("", ziel, async (e, ct) => { var neu = bekannt ?? await e.Nachsehen(ct); return await e.Installieren(a, neu, ct); }, () => Anspringen(danach));
        }
        void Reparieren_Click(object s, RoutedEventArgs e)
        {
            var alt = da; var a = App.NeuerAuftrag(da.Ordner); a.Desktop = da.Desktop; a.Startmenue = da.Startmenue; int n = 0; if (alt.Uralt) { Aktualisieren(); return; }
            Arbeiten("", da.Ordner, async (x, ct) => { n = await x.Reparieren(a, alt, online ? m : null, ct); return Einrichter.Finden(alt.Ordner); }, () => Anspringen(n == 0 ? "Alles heil, es war nichts kaputt." : "Alles ist wieder heil. Deine Spielstände sind noch da."));
        }
        void Umzug_Click(object s, RoutedEventArgs e)
        {
            string o; try { o = WindowsSystem.OrdnerWaehlen(new WindowInteropHelper(this).Handle, da.Ordner); } catch (Exception x) { App.Sys.Protokoll("Ordnerauswahl: " + x.Message); return; } if (o == null) return;
            var alt = da; var a = App.NeuerAuftrag(o); a.Desktop = da.Desktop; a.Startmenue = da.Startmenue; umzugVon = alt.Ordner;
            Arbeiten("UMZUG.", "", (x, ct) => x.Umziehen(a, alt, o, ct), async () =>
            {
                App.L.Ziel = da.Ordner; App.L.Speichern(); if (App.Selbst.StartsWith(umzugVon + "\\", StringComparison.OrdinalIgnoreCase)) { App.Freigeben(); Process.Start(new ProcessStartInfo(Path.Combine(da.Ordner, Einrichter.LauncherName), "\"/altweg=" + umzugVon + "\"" + (App.S.Test ? " /test" : "")) { UseShellExecute = false }); Schliessen(); return; }
                await Task.Run(() => einrichter.AufraeumenAlt(umzugVon)); Beruhigen(); Heim(true);
            });
        }

        async void Arbeiten(string festerTitel, string ort, Func<Einrichter, CancellationToken, Task<Installation>> tun, Func<Task> danach)
        {
            nochmal = () => Arbeiten(festerTitel, ort, tun, danach); titel = festerTitel; arbeitsort = ort;
            arbeitet = true; vorbei = nichtMehr = false; verwerfen = false; code = 0; halt = new CancellationTokenSource(); LTitel.Text = ""; Tacho.Ziel = 0; Tacho.Leben = 1; LTippText.Text = ""; NaechsterTipp(); tippTakt.Start(); LAbbrechen.Visibility = Visibility.Visible;
            einrichter = App.Arbeiter(f => Dispatcher.BeginInvoke(DispatcherPriority.Normal, new Action(() => { if (!vorbei) Stand(f); }))); einrichter.Ausdauer = !App.Q.AusOrdner;
            Stand(new Fortschritt { Phase = Phase.Pruefen, Text = "Alles wird geprüft" }); Zeige(SLaden); Klang.Motor(1500, .055); Leiste.ProgressState = TaskbarItemProgressState.Normal;
            try { var e = einrichter; var ct = halt.Token; da = await Task.Run(() => tun(e, ct)); vorbei = nichtMehr = true; updateGroesse = -1; FrageZu(); await danach(); }
            catch (OperationCanceledException) { if (verwerfen && ort.Length > 0) await Task.Run(() => einrichter.Verwerfen(ort)); Beruhigen(); if (schliesst) return; da = App.Vorhanden(); Heim(true); }
            catch (Exception x) { Beruhigen(); FrageZu(); Fehler(x); }
        }
        void Beruhigen() { vorbei = true; arbeitet = nichtMehr = false; tippTakt.Stop(); Klang.Motor(1200, 0); Leiste.ProgressState = TaskbarItemProgressState.None; }

        void Stand(Fortschritt f)
        {
            bool pause = einrichter != null && einrichter.Pause.An, laedt = f.Phase == Phase.Laden; if (f.Phase == Phase.Fertig || f.Phase == Phase.Einrichten && f.Anteil >= .985) nichtMehr = true;
            Tacho.Ziel = Math.Max(f.Phase == Phase.Pruefen && f.Anteil < .01 ? 0 : Tacho.Ziel, f.Anteil); Leiste.ProgressValue = Tacho.Ziel; if (pause) return; LText.Text = f.Text + ".";
            if (arbeitet) Klang.Motor(1500 + 3900 * Tacho.Ziel, f.Wartet ? .02 : .055); Leiste.ProgressState = f.Wartet ? TaskbarItemProgressState.Paused : TaskbarItemProgressState.Normal;
            var t = titel.Length > 0 ? titel : f.Wartet ? "KEIN NETZ." : laedt ? "VOLLGAS." : f.Phase == Phase.Pruefen ? "KURZER CHECK." : f.AusOrdner && !nichtMehr ? "ZUSAMMENBAU." : "FEINSCHLIFF.";
            if (t != LTitel.Text) { LTitel.Text = t; LPause.Visibility = laedt ? Visibility.Visible : Visibility.Collapsed; LPause.Content = "Pause"; LFeld1.Visibility = LFeld2.Visibility = laedt ? Visibility.Visible : Visibility.Collapsed; if (laedt || f.Gesamt > 0 && titel.Length == 0) { LWerte.Opacity = 0; Ein(LWerte, 1, 320); } else Ein(LWerte, 0, 160); }
            LAbbrechen.IsEnabled = !nichtMehr; LKopf3.Text = f.AusOrdner ? "KOPIERT" : "GELADEN"; if (f.Gesamt > 0) LMenge.Text = Menge(Math.Min(f.Geladen, f.Gesamt), f.Gesamt); LTempo.Text = laedt && f.Tempo > 1000 ? Einrichter.Groesse((long)f.Tempo) + "/s" : "–"; LRest.Text = f.Rest.HasValue ? Zeit(f.Rest.Value) : "–";
        }
        static string Menge(long a, long b) { var g = Einrichter.Groesse(b); bool gb = g.EndsWith("GB"); return (gb ? (a / 1e9).ToString("0.0", System.Globalization.CultureInfo.GetCultureInfo("de-DE")) : (a / 1000000).ToString()) + " / " + g; }
        static string Zeit(TimeSpan t) { return t.TotalSeconds < 50 ? Math.Max(5, (int)Math.Ceiling(t.TotalSeconds / 5) * 5) + " s" : t.TotalMinutes < 60 ? (int)Math.Ceiling(t.TotalMinutes) + " min" : (int)t.TotalHours + " h " + t.Minutes + " min"; }

        void Pause_Click(object s, RoutedEventArgs e)
        {
            if (einrichter == null || nichtMehr) return;
            if (einrichter.Pause.An) { LTitel.Text = ""; einrichter.Pause.Weiter(); LPause.Content = "Pause"; LText.Text = "Weiter geht es."; return; }
            einrichter.Pause.Anhalten(); LTitel.Text = "PAUSE."; LText.Text = "Was schon da ist, bleibt da."; LTempo.Text = LRest.Text = "–"; LPause.Content = "Weiter"; Klang.Motor(1200, 0); Leiste.ProgressState = TaskbarItemProgressState.Paused;
        }

        /// <summary>Fertig: Nadel im roten Bereich, dann zweimal treten, er springt an, beim Gasstoß geht das Licht an.</summary>
        async Task Anspringen(string text)
        {
            titel = ""; tippTakt.Stop(); LAbbrechen.Visibility = Visibility.Hidden; Stand(new Fortschritt { Phase = Phase.Einrichten, Anteil = 1, Text = "Noch einmal kräftig antreten" }); Leiste.ProgressState = TaskbarItemProgressState.None;
            for (int i = 0; i < 40 && Tacho.Wert < .96 && !ruhig; i++) await Task.Delay(60);
            FText.Text = text; arbeitet = false; Klang.Motor(1200, 0); Schleife.Standbild();
            if (!ruhig)
            {
                await Task.Delay(260); Klang.Spiele("anspringen", .95f); Tacho.MotorStarten(null); await Task.Delay(2280);
                var r = new DoubleAnimationUsingKeyFrames(); var z = new Random(3); for (int i = 0; i < 16; i++) r.KeyFrames.Add(new LinearDoubleKeyFrame((z.NextDouble() - .5) * 9 * (1 - i / 16.0), KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(34 * i)))); r.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(600)))); Schleife.BeginAnimation(Bildschleife.VersatzProperty, r);
                Bewege(Schleife, Bildschleife.NaeheProperty, 1.05, 1, 1600, 0, aus);
            }
            else Klang.Spiele("anspringen", .95f);
            Bewege(Schleife, Bildschleife.StandbildDeckkraftProperty, null, 1, 260); if (!ruhig) Bewege(Tacho, OpacityProperty, null, .49, 160); Zeige(SFertig); Tachoanzeige(false); nichtMehr = false;
            if (App.S.Starten) { App.S.Starten = false; await Task.Delay(2600); Spielen_Click(null, null); }
        }

        // ------------------------------------------------------------ Spielen

        async void Spielen_Click(object s, RoutedEventArgs e)
        {
            if (startet || arbeitet || da == null) return; Schreiben(); Process p; var knopf = aktuell == SFertig ? FStart : SHaupt; var vorher = knopf.Content;
            try { p = Process.Start(new ProcessStartInfo(da.ExePfad) { WorkingDirectory = da.Spiel, UseShellExecute = false }); }
            catch (Exception x) { nochmal = () => { Heim(false); Spielen_Click(null, null); }; Fehler(new SetupFehler(Grund.Allgemein, "Das Spiel ließ sich nicht starten.", "Öffne die Einstellungen, dann \u201eMehr\u201c und \u201eDateien prüfen und reparieren\u201c. Hilft das nicht, schau in deinem Virenschutz nach, ob er das Spiel gesperrt hat. Meldung: " + x.Message, x)); return; }
            // Antreten, bis das Spielfenster da ist: der Launcher blendet aus und passt noch eine Minute auf
            startet = true; knopf.Content = "Springt an …"; knopf.IsEnabled = STrotzdem.IsEnabled = false; Klang.Spiele("anspringen", .8f); if (!ruhig) Bewege(Schleife, Bildschleife.NaeheProperty, null, 1.10, 5200, 0, new SineEase { EasingMode = EasingMode.EaseInOut });
            var weg = Task.Run(() => { try { return p.WaitForExit(60000); } catch (Exception) { return false; } }); await Task.WhenAny(weg, Task.Delay(ruhig ? 1200 : 4300));
            if (!weg.IsCompleted) { Ein(Wurzel, 0, 420); await Task.Delay(460); Hide(); Schleife.Anhalten(); Tacho.Anhalten(); App.Freigeben(); }
            bool aus_ = await weg; int c = 0; if (aus_) try { c = p.ExitCode; } catch (Exception) { }
            if (!aus_ || c == 0) { schliesst = true; Klang.Schluss(); Close(); App.Ende(0); return; }
            App.Sys.Protokoll("Das Spiel ging gleich wieder aus: " + c.ToString("X")); startet = false; knopf.Content = vorher; knopf.IsEnabled = STrotzdem.IsEnabled = true; Show(); Ein(Wurzel, 1, 250); Bewege(Schleife, Bildschleife.NaeheProperty, null, 1, 300); Schleife.Starten(); Tacho.Starten(); Activate(); Klang.Spiele("fehler", .8f); Zeige(SHilfe);
        }
        void HilfeStart_Click(object s, RoutedEventArgs e) { try { Werte().Zuruecksetzen(); } catch (Exception x) { App.Sys.Protokoll("Zurücksetzen: " + x.Message); } Heim(false); Spielen_Click(s, e); }
        void SpielProtokoll_Click(object s, RoutedEventArgs e) { var p = Path.Combine(Path.GetDirectoryName(WerteDatei), "logs", "godot.log"); Oeffnen(File.Exists(p) ? p : App.Sys.ProtokollDatei); }

        // ------------------------------------------------------------ Einstellungen: gleiche Datei wie im Spiel, nur bei geschlossenem Spiel

        string WerteDatei { get { return Path.Combine(App.Arbeiter(null).SpielstandOrdner(m != null && m.Spielstand.Length > 0 ? m.Spielstand : App.H.Spielstand), "einstellungen.json"); } }
        SpielEinstellungen Werte() { return spielWerte = new SpielEinstellungen(WerteDatei); }
        bool SpielLaeuft { get { return da != null && App.Sys.LaufendesProgramm(da.Spiel) != null; } }
        static string Prozent(double x) { return (int)Math.Round(x * 100) + " %"; }

        void Einstellungen_Click(object s, RoutedEventArgs e) { WerteZeigen(); Zeige(SEinst, aktuell == SMehr); }
        void Mehr_Click(object s, RoutedEventArgs e) { WerteZeigen(); Zeige(SMehr); }
        void WerteZeigen()
        {
            fuellt = true; var w = Werte(); bool laeuft = !probe && SpielLaeuft, hat = da != null; EKasten.IsEnabled = MSchaerfeKasten.IsEnabled = MGrafik.IsEnabled = !laeuft; ELaeuft.Visibility = laeuft ? Visibility.Visible : Visibility.Collapsed;
            foreach (var r in EGrafik.Children.OfType<RadioButton>()) r.IsChecked = (string)r.Tag == w.Grafik; EGrafikText.Text = GrafikTexte.ContainsKey(w.Grafik) ? GrafikTexte[w.Grafik] : ""; EVollbild.IsChecked = w.Vollbild;
            EGesamt.Value = w.Gesamt; EMusik.Value = w.Musik; MSchaerfe.Value = w.Schaerfe; EGesamtWert.Text = Prozent(w.Gesamt); EMusikWert.Text = Prozent(w.Musik); MSchaerfeWert.Text = w.Grafik == "auto" ? "automatisch" : Prozent(w.Schaerfe);
            MAuto.IsChecked = App.L.Automatisch; MOrdner.Tag = hat ? da.Ordner : "Noch nichts installiert."; MOrdner.IsEnabled = MPruefen.IsEnabled = MWeg.IsEnabled = hat; MUmzug.IsEnabled = hat && !da.Uralt; fuellt = false;
        }
        void Setzen(Action<SpielEinstellungen> tun)
        {
            if (fuellt || probe) return; if (SpielLaeuft) { WerteZeigen(); return; } try { tun(spielWerte ?? Werte()); } catch (Exception x) { App.Sys.Protokoll("Einstellung: " + x.Message); }
        }
        void Grafik_Click(object s, RoutedEventArgs e) { var g = (string)((RadioButton)s).Tag; EGrafikText.Text = GrafikTexte[g]; Setzen(w => w.GrafikSetzen(g)); }
        void Vollbild_Click(object s, RoutedEventArgs e) { bool an = EVollbild.IsChecked == true; Setzen(w => w.VollbildSetzen(an)); }
        void Auto_Click(object s, RoutedEventArgs e) { App.L.Automatisch = MAuto.IsChecked == true; App.L.Speichern(); }
        void Regler_Changed(object s, RoutedPropertyChangedEventArgs<double> e)
        {
            if (EGesamtWert == null || EMusikWert == null || MSchaerfeWert == null || fuellt) return; double x = e.NewValue; if (s == EGesamt) { EGesamtWert.Text = Prozent(x); schreiben = () => Setzen(w => w.GesamtSetzen(x)); } else if (s == EMusik) { EMusikWert.Text = Prozent(x); schreiben = () => Setzen(w => w.MusikSetzen(x)); } else { MSchaerfeWert.Text = Prozent(x); schreiben = () => Setzen(w => w.SchaerfeSetzen(x)); }
            schreibTakt.Stop(); schreibTakt.Start();
        }
        void Schreiben() { schreibTakt.Stop(); var t = schreiben; schreiben = null; if (t != null) t(); }
        void OrdnerOeffnen_Click(object s, RoutedEventArgs e) { Oeffnen(da.Ordner); }
        void GrafikZurueck_Click(object s, RoutedEventArgs e) { Setzen(w => w.Zuruecksetzen()); WerteZeigen(); MGrafik.Tag = "Erledigt. Das Spiel misst beim nächsten Start neu."; }
        static void Oeffnen(string p) { try { Process.Start(new ProcessStartInfo(p) { UseShellExecute = true }); } catch (Exception x) { App.Sys.Protokoll(p + ": " + x.Message); } }

        public void Fehler(Exception x)
        {
            var f = x as SetupFehler; App.Sys.Protokoll("Anzeige Fehler: " + (f != null ? f.Grund + ": " + f.Message + " | " + f.InnerException : x.ToString())); code = 1;
            XMeldung.Text = f != null ? f.Message : "Da ist etwas schiefgegangen."; XRat.Text = f != null ? f.Rat : "Klicke auf \u201eNochmal\u201c. Hilft das nicht, starte den PC neu und versuche es wieder. Meldung: " + x.Message;
            XSeite.Visibility = f != null && App.H.Seite.StartsWith("http") && (f.Grund == Grund.KeinNetz || f.Grund == Grund.NichtGefunden || f.Grund == Grund.Beschaedigt || f.Grund == Grund.LauncherZuAlt) ? Visibility.Visible : Visibility.Collapsed; XNochmal.IsEnabled = nochmal != null; XHeim.Visibility = App.S.Uninstall ? Visibility.Collapsed : Visibility.Visible;
            Klang.Spiele("fehler", .8f); Leiste.ProgressState = TaskbarItemProgressState.Error; Leiste.ProgressValue = 1; Zeige(SFehler);
        }

        void ZuEntfernen_Click(object s, RoutedEventArgs e) { EStaende.IsChecked = false; Zeige(SEntfernen); }
        void Behalten_Click(object s, RoutedEventArgs e) { if (App.S.Uninstall) Schliessen(); else Mehr_Click(s, e); }
        async void Entfernen_Click(object s, RoutedEventArgs e)
        {
            bool staende = EStaende.IsChecked == true; nochmal = () => Entfernen_Click(null, null); EWeg.IsEnabled = EBleib.IsEnabled = false; EWeg.Content = "Moment …"; arbeitet = nichtMehr = true;
            try
            {
                var ziel = da; string name = staende ? m != null && m.Spielstand.Length > 0 ? m.Spielstand : App.H.Spielstand : null;
                // Liegt der Launcher auf einem anderen Laufwerk als der Temp-Ordner, erledigt eine Kopie von dort den Rest
                if (App.Sys.LaufendesProgramm(ziel.Spiel) == null && !App.Beiseite(ziel.Ordner) && App.AusTempStarten("/uninstall /still" + (staende ? " /spielstaende" : "") + (App.S.Test ? " /test" : ""))) { da = null; GText.Text = "Das Spiel wird gerade gelöscht. In ein paar Sekunden ist alles weg."; Zeige(SWeg); return; }
                await Task.Run(() => App.Arbeiter(null).Deinstallieren(ziel.Ordner, name)); da = null; App.LauncherResteWeg(); entfernt = true;
                GText.Text = staende ? "Das Spiel und alle Spielstände sind gelöscht. Danke fürs Fahren." : "Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."; Zeige(SWeg);
            }
            catch (Exception x) { Fehler(x); }
            finally { arbeitet = nichtMehr = false; EWeg.IsEnabled = EBleib.IsEnabled = true; EWeg.Content = "Entfernen"; }
        }
        bool entfernt;

        void Nochmal_Click(object s, RoutedEventArgs e) { code = 0; if (nochmal != null) nochmal(); }
        void Seite_Click(object s, RoutedEventArgs e) { Oeffnen(App.H.Seite); }
        void Protokoll_Click(object s, RoutedEventArgs e) { Oeffnen(App.Sys.ProtokollDatei); }

        // ------------------------------------------------------------ Fenster, Tasten, Rückfrage

        void Ton_Click(object s, RoutedEventArgs e) { TonZeigen(!Klang.Stumm); App.L.Ton = !Klang.Stumm; App.L.Speichern(); }
        void TonZeigen(bool stumm) { Klang.Stumm = stumm; TonAn.Visibility = stumm ? Visibility.Collapsed : Visibility.Visible; TonAus.Visibility = stumm ? Visibility.Visible : Visibility.Collapsed; }
        void Klein_Click(object s, RoutedEventArgs e) { WindowState = WindowState.Minimized; }
        void Ende_Click(object s, RoutedEventArgs e) { Schliessen(); }
        void Zu_Click(object s, RoutedEventArgs e)
        {
            if (startet) return; if (!arbeitet) { if (!nichtMehr) { zumSchliessen = false; Schliessen(); } return; }
            if (nichtMehr || Frage.Visibility == Visibility.Visible) return; zumSchliessen = s == ZuKnopf || s == null; QText.Text = arbeitsort.Length == 0 ? "Dein Spiel bleibt dann, wo es ist." : da != null ? "Dein altes Spiel läuft weiter, bis das neue ganz da ist." : "Das Spiel ist noch nicht ganz da."; QBehalten.IsChecked = true; QBehalten.Visibility = arbeitsort.Length > 0 && !App.Q.AusOrdner ? Visibility.Visible : Visibility.Collapsed;
            Frage.Visibility = Visibility.Visible; Ein(Frage, 1, 200); Bewege(((TranslateTransform)FrageKarte.RenderTransform), TranslateTransform.YProperty, 26, 0, 320, 0, aus); Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(() => QWeiter.Focus()));
        }
        void FrageZu() { if (Frage.Visibility == Visibility.Visible) { Keyboard.Focus(this); Ein(Frage, 0, 160, 0, () => Frage.Visibility = Visibility.Collapsed); } }
        void QWeiter_Click(object s, RoutedEventArgs e) { FrageZu(); }
        void QStopp_Click(object s, RoutedEventArgs e)
        {
            FrageZu(); if (nichtMehr) return; verwerfen = QBehalten.IsChecked != true; code = 2; LText.Text = "Wird angehalten."; halt.Cancel(); if (zumSchliessen) { arbeitet = false; tippTakt.Stop(); if (!verwerfen) Schliessen(); }
        }
        bool zumSchliessen;

        void Taste(object s, KeyEventArgs e)
        {
            if (e.OriginalSource is TextBox && e.Key != Key.Escape) return;
            if (e.Key == Key.M) { Ton_Click(null, null); e.Handled = true; }
            else if (e.Key == Key.Escape && Auftakt.Visibility != Visibility.Visible) { if (Frage.Visibility == Visibility.Visible) FrageZu(); else if (aktuell == SMehr) Einstellungen_Click(null, null); else if (aktuell == SLaden) Zu_Click(LAbbrechen, null); else if (aktuell == SStart || App.S.Uninstall || aktuell == SWeg) Zu_Click(null, null); else Heim(true); e.Handled = true; }
        }

        void Schliessen()
        {
            if (schliesst) return; Schreiben(); schliesst = true; Klang.Motor(1200, 0); var t = new ScaleTransform(1, 1); Wurzel.RenderTransform = t; if (!ruhig) { Bewege(t, ScaleTransform.ScaleXProperty, 1, .965, 200, 0, aus); Bewege(t, ScaleTransform.ScaleYProperty, 1, .965, 200, 0, aus); }
            Ein(Wurzel, 0, 200, 0, () => { Tacho.Anhalten(); Schleife.Anhalten(); Klang.Schluss(); Close(); if (entfernt) App.LauncherResteWeg(); App.Ende(code); });
        }

        // ------------------------------------------------------------ Bildprobe (/bilder=ORDNER): alle Seiten der Reihe nach, ohne etwas zu laden oder zu ändern

        async Task Bilderprobe(string ordner)
        {
            Directory.CreateDirectory(ordner); bool vorher = ruhig; ruhig = probe = true; Schleife.Opacity = 1; Kopf.Opacity = 1; Fuss.Opacity = 1; long gb = 1000000000; int fehler = 0; var uhr = new Stopwatch();
            Func<string, Task> knips = async name => { await Task.Delay(1100); try { Knipse(Path.Combine(ordner, name + ".png"), 1.25); } catch (Exception x) { fehler++; App.Sys.Protokoll("Bild " + name + ": " + x); } };
            try
            {
                m = Manifest.Lesen("{\"format\":2,\"version\":\"0.2.0\",\"exe\":\"a.exe\",\"ordner\":\"zweitakt-v0.2.0\",\"download\":1383100000,\"entpackt\":2163200000,\"verzeichnis\":{\"name\":\"a\",\"sha256\":\"" + new string('0', 64) + "\"},\"launcher\":{\"name\":\"a\",\"sha256\":\"" + new string('0', 64) + "\"},\"neu\":[{\"version\":\"0.2.0\",\"punkte\":[\"Die Lenkung reagiert schneller und das Moped legt sich ruhiger in die Kurve.\",\"Kuppeln geht jetzt mit Umschalt. Loslassen bei Vollgas hebt das Vorderrad.\",\"Das Spiel misst mit und stellt die Grafik passend für deinen Rechner ein.\",\"Neuer Launcher: Updates laden nur noch, was sich geändert hat.\"]},{\"version\":\"0.1.0\",\"punkte\":[\"Die erste Testversion.\"]}]}");
                online = true; App.S.Ordner = ""; OOrdner.Text = @"C:\Spiele\ZweitaktHeimsheim"; uhr.Start(); Schleife.Stellen(1.6); App.Sys.Protokoll("Zwischenbilder: " + uhr.ElapsedMilliseconds + " ms");
                Auftakt.Visibility = Visibility.Visible; Schleife.Opacity = .35; await knips("01_auftakt"); Auftakt.Visibility = Visibility.Collapsed; Schleife.Opacity = 1;
                Heim(false); await knips("02_installieren"); Schleife.Stellen(4.2); PlatzZeigen(); Zeige(SOrt); await knips("03_ort");
                Schleife.Stellen(6.6); tipp = 0; LTippText.Text = ""; NaechsterTipp(); einrichter = App.Arbeiter(null); Zeige(SLaden); Stand(new Fortschritt { Phase = Phase.Laden, Text = "Das Spiel wird geladen", Anteil = .42, Geladen = (long)(.58 * gb), Gesamt = (long)(1.383 * gb), Tempo = 23.4e6, Rest = TimeSpan.FromSeconds(34) }); Tacho.Stellen(.42); await knips("04_laden");
                Pause_Click(null, null); await knips("05_pause"); Pause_Click(null, null); arbeitet = true; arbeitsort = "x"; Zu_Click(null, null); await knips("06_anhalten"); Frage.BeginAnimation(OpacityProperty, null); Frage.Visibility = Visibility.Collapsed; arbeitet = nichtMehr = false;
                Stand(new Fortschritt { Phase = Phase.Laden, Wartet = true, Text = "Keine Verbindung. Es geht von allein weiter, sobald das Internet wieder da ist", Anteil = .42, Geladen = (long)(.58 * gb), Gesamt = (long)(1.383 * gb) }); await knips("07_kein_netz");
                Schleife.Standbild(); Schleife.StandbildDeckkraft = 1; FText.Text = "ZWEITAKT: HEIMSHEIM ist startklar. Helm auf und los."; Zeige(SFertig); Schleife.BeginAnimation(Bildschleife.StandbildDeckkraftProperty, null); Schleife.StandbildDeckkraft = 1; await knips("08_fertig");
                da = new Installation { Ordner = OOrdner.Text, Spiel = OOrdner.Text + @"\spiel", Version = "0.2.0", Exe = App.H.Exe }; Schleife.Stellen(9.4); Heim(false); await knips("09_spielen"); da.Version = "0.1.5"; updateGroesse = 46200000; Schleife.Stellen(11.8); StartFuellen(); await knips("10_aktualisieren"); ZuNeu_Click(null, null); await knips("11_neuigkeiten");
                da.Version = "0.2.0"; online = false; netzfehler = new SetupFehler(Grund.KeinNetz, "", ""); Schleife.Stellen(3.4); Heim(false); await knips("12_ohne_internet"); netzfehler = null; online = true;
                Schleife.Stellen(4.8); Einstellungen_Click(null, null); await knips("13_einstellungen"); Mehr_Click(null, null); await knips("14_mehr"); Schleife.Stellen(7.4); Zeige(SHilfe); await knips("15_startproblem"); Zeige(SEntfernen); await knips("16_entfernen"); GText.Text = "Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."; Zeige(SWeg); await knips("17_entfernt");
                Schleife.Stellen(6.2); nochmal = () => { }; Fehler(new SetupFehler(Grund.KeinNetz, "Die Verbindung zum Server klappt gerade nicht.", "Prüfe dein Internet und klicke auf \u201eNochmal\u201c. Es geht dann dort weiter, wo es aufgehört hat.")); await knips("18_fehler"); code = 0;
                // Bewegung prüfen: ein Seitenwechsel in fünf Augenblicken
                ruhig = false; Heim(false); await Task.Delay(900); Schleife.Starten(); Einstellungen_Click(null, null); uhr.Restart(); foreach (var ms in new[] { 60, 160, 260, 380, 700 }) { await Task.Delay(Math.Max(20, ms - (int)uhr.ElapsedMilliseconds)); await Dispatcher.InvokeAsync(() => { }, DispatcherPriority.ApplicationIdle); Knipse(Path.Combine(ordner, "20_wechsel_" + ms.ToString("000") + "ms.png"), .6); }
            }
            catch (Exception x) { fehler++; App.Sys.Protokoll("Bildprobe: " + x); }
            ruhig = vorher; File.WriteAllText(Path.Combine(ordner, "fertig.txt"), fehler == 0 ? "gut" : fehler + " Fehler, siehe Protokoll"); schliesst = true; Close(); App.Ende(fehler == 0 ? 0 : 1);
        }

        void Knipse(string datei, double m)
        {
            UpdateLayout(); var r = new RenderTargetBitmap((int)(1368 * m), (int)(808 * m), 96 * m, 96 * m, PixelFormats.Pbgra32); var g = new DrawingVisual(); using (var d = g.RenderOpen()) { d.DrawRectangle(Farbe.B(Farbe.C("#FF5C6470")), null, new Rect(0, 0, 1368, 808)); d.DrawRectangle(new VisualBrush(Wurzel) { Stretch = Stretch.None, AlignmentX = AlignmentX.Left, AlignmentY = AlignmentY.Top }, null, new Rect(0, 0, 1368, 808)); }
            r.Render(g); var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(r)); using (var f = File.Create(datei)) p.Save(f);
        }
    }
}