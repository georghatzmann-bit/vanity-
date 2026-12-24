// Die Oberfläche: Seitenwechsel, Fortschritt, Auftakt und Anspringen. Die Arbeit selbst macht Engine.cs.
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
            new[] { "KUPPLUNGS-WHEELIE", "Halte C, gib Gas und lass C schlagartig los. Dann kommt das Vorderrad hoch, auch mit wenig PS." },
            new[] { "PERSPEKTIVE", "Mit V wechselst du die Ansicht. Von der Seite siehst du beim Wheelie genau, wie steil du stehst." },
            new[] { "SCHALTEN", "Mit G wechselst du zwischen Automatik und Handschaltung, auch mitten in der Fahrt." },
            new[] { "GERÜCHT", "Hinter dem McDonald's brennt nachts manchmal noch Licht. Wer da schraubt, sagt dir keiner." },
            new[] { "TUNING", "Mehr Leistung ist nur die halbe Miete. Bremsen und Fahrwerk sollten mitwachsen." },
            new[] { "VERSCHLEISS", "Teile gehen kaputt, wenn du sie quälst. Hör auf den Motor, bevor er aufhört." },
            new[] { "HEIMSHEIM", "Die Hügel stammen aus echten Höhendaten. Der Berg im Spiel ist so steil wie der echte." },
            new[] { "HELM", "In der Helm-Ansicht kippt beim Wheelie der Horizont weg. Nichts für schwache Nerven." } };

        readonly DispatcherTimer tippTakt = new DispatcherTimer { Interval = TimeSpan.FromSeconds(7.5) };
        readonly CubicEase aus = new CubicEase { EasingMode = EasingMode.EaseOut };
        bool ruhig = !SystemParameters.ClientAreaAnimation, arbeitet, nichtMehr, vorbei, entfernenFertig, schliesst; int tipp, code;
        Grid aktuell; Installation da; CancellationTokenSource halt; bool verwerfen; Einrichter einrichter; Action nochmal; string spiel; Phase letztePhase = Phase.Fertig;

        public Fenster()
        {
            InitializeComponent();
            // kleine Bildschirme: alles zusammen verkleinern statt abschneiden
            var f = SystemParameters.WorkArea; double m = Math.Min(1, Math.Min(f.Width / 1180, f.Height / 740)); if (m < 1) { Wurzel.LayoutTransform = new ScaleTransform(m, m); Width = 1180 * m; Height = 740 * m; }
            Kopf.MouseLeftButtonDown += (s, e) => { if (e.ButtonState == MouseButtonState.Pressed) try { DragMove(); } catch (InvalidOperationException) { } };
            PreviewKeyDown += Taste; Loaded += (s, e) => Los(); Closing += (s, e) => { if (!schliesst) { e.Cancel = true; Zu_Click(null, null); } };
            tippTakt.Tick += (s, e) => NaechsterTipp();
            foreach (var b in Alle<Button>(this)) { var k = b; k.MouseEnter += (s, e) => Klang.Spiele("hover", .5f); k.Click += (s, e) => Klang.Spiele(ReferenceEquals(k.Style, FindResource("Leise")) ? "zurueck" : "klick", .7f); }
            foreach (var c in new[] { ODesktop, OStart, ODanach, EStaende, QBehalten }) c.Click += (s, e) => Klang.Spiele("klick", .5f);
            WLaden.Text = App.M.Leer ? "–" : Einrichter.Groesse(App.M.Download); WPlatz.Text = App.M.Leer ? "–" : Einrichter.Groesse(App.M.Entpackt); WVersion.Text = App.M.Version; Fuss.Text = "Version " + App.M.Version + (App.S.Test ? "  ·  TESTMODUS" : "");
            ODesktop.IsChecked = App.S.Desktop; OStart.IsChecked = App.S.Startmenue; ODanach.IsChecked = App.S.Starten;
        }

        static IEnumerable<T> Alle<T>(DependencyObject o) where T : DependencyObject { foreach (var k in LogicalTreeHelper.GetChildren(o).OfType<DependencyObject>()) { var t = k as T; if (t != null) yield return t; foreach (var x in Alle<T>(k)) yield return x; } }

        async void Los()
        {
            da = App.Vorhanden(); OOrdner.Text = da != null ? da.Ordner : App.S.Ordner.Length > 0 ? App.S.Ordner : WindowsSystem.StandardOrdner;
            if (App.S.Bilder.Length > 0) { await Bilderprobe(App.S.Bilder); return; }
            Keyboard.Focus(this); await Task.Run(() => Klang.Start()); Tacho.Starten();
            if (!App.S.Uninstall && !ruhig) await AuftaktSpielen(); else { Schleife.Starten(); Schleife.Opacity = 1; }
            Ein(Kopf, 1, 350); Ein(Fuss, 1, 600); StartSeite();
        }

        void StartSeite()
        {
            if (App.S.Uninstall) { if (da == null) { GText.Text = "Auf diesem PC ist kein ZWEITAKT installiert. Es gibt nichts zu entfernen."; Zeige(SWeg); } else Zeige(SEntfernen); }
            else if (da != null) { VorhandenFuellen(); Zeige(SVorhanden); }
            else Zeige(SWillkommen);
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
            var alt = aktuell; if (alt == neu) return; aktuell = neu; double r = zurueck ? -1 : 1;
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
            int schritt = neu == SWillkommen || neu == SOrt ? 0 : neu == SLaden ? 1 : neu == SFertig ? 2 : -1; Schrittanzeige(schritt); if (alt != null) Ein(Fuss, neu == SFertig ? 0 : 1, 300);
            if (!ruhig) Bewege(Schleife, Bildschleife.VersatzProperty, null, -12 * Math.Max(0, schritt) - (neu == SOrt ? 12 : 0), 700, 0, aus);
            Tachoanzeige(neu == SLaden || (neu == SFertig && !ruhig && Tacho.Opacity > .5));
            Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(() => { var b = Alle<Button>(neu).FirstOrDefault(x => x.Style == FindResource("Haupt") && x.IsEnabled) ?? (neu == SEntfernen ? EBleib : null); if (neu == SLaden) Keyboard.Focus(this); else if (b != null) b.Focus(); }));
        }

        void Tachoanzeige(bool an)
        {
            if (an) { Tacho.Visibility = Visibility.Visible; if (Tacho.Opacity < .5) { Bewege((ScaleTransform)Tacho.RenderTransform, ScaleTransform.ScaleXProperty, .90, 1, 520, 0, aus); Bewege((ScaleTransform)Tacho.RenderTransform, ScaleTransform.ScaleYProperty, .90, 1, 520, 0, aus); } Ein(Tacho, 1, 380, 120); Ein(Dunkel, 1, 420); }
            else { Ein(Tacho, 0, 260, 0, () => { if (aktuell != SLaden) Tacho.Visibility = Visibility.Collapsed; }); Ein(Dunkel, 0, 420); }
        }

        void Schrittanzeige(int n)
        {
            Ein(Schritte, n < 0 ? 0 : 1, 300); if (n < 0) return; Schritte.Children.Clear(); var namen = new[] { "ORT", "LADEN", "FAHREN" };
            for (int i = 0; i < 3; i++)
            {
                if (i > 0) Schritte.Children.Add(new Border { Width = 40, Height = 2, Margin = new Thickness(14, 1, 14, 0), VerticalAlignment = VerticalAlignment.Center, Background = Farbe.B(i <= n ? Farbe.Akzent : Color.FromArgb(40, 255, 255, 255)) });
                Schritte.Children.Add(new TextBlock { Style = (Style)FindResource("Klein"), Text = (i + 1) + "  " + namen[i], Foreground = Farbe.B(i == n ? Farbe.Akzent : i < n ? Farbe.Text : Farbe.C("#7C8494")) });
            }
        }

        /// <summary>Auftakt, auf den Klang gelegt: der Schlag sitzt bei 0,62 s, da schlägt auch der Schriftzug ein.</summary>
        async Task AuftaktSpielen()
        {
            var weiter = new TaskCompletionSource<bool>(); MouseButtonEventHandler klick = (s, e) => weiter.TrySetResult(true); PreviewMouseDown += klick; KeyEventHandler taste = (s, e) => weiter.TrySetResult(true); PreviewKeyDown += taste;
            var g = (TransformGroup)AWort.RenderTransform; var neig = (SkewTransform)g.Children[0]; var schub = (TranslateTransform)g.Children[1];
            AWort.Opacity = 0; Auftakt.Visibility = Visibility.Visible; Schleife.Starten(); Klang.Spiele("auftakt", .8f); var ende = new PowerEase { Power = 4, EasingMode = EasingMode.EaseOut };
            Bewege(AStreif1, OpacityProperty, 0, 1, 90, 250); Bewege(AStreif1.RenderTransform, TranslateTransform.XProperty, 0, 2100, 620, 230, new CubicEase { EasingMode = EasingMode.EaseIn }); Bewege(AStreif2, OpacityProperty, 0, 1, 90, 330); Bewege(AStreif2.RenderTransform, TranslateTransform.XProperty, 0, 2000, 560, 320, new CubicEase { EasingMode = EasingMode.EaseIn });
            Bewege(AWort, OpacityProperty, 0, 1, 130, 400); Bewege(schub, TranslateTransform.XProperty, -760, 0, 330, 380, ende);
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

        // ------------------------------------------------------------ Seiten

        void VorhandenFuellen()
        {
            int v = Einrichter.Vergleich(da.Version, App.M.Version); VOrdner.Text = da.Ordner; VReparieren.Visibility = v == 0 ? Visibility.Visible : Visibility.Collapsed;
            VHaupt.Content = v < 0 ? "Aktualisieren" : "Spielen"; VHaupt.Tag = v < 0 ? "update" : "spielen";
            VText.Text = v < 0 ? "Bei dir läuft Version " + da.Version + ". Dieses Setup bringt Version " + App.M.Version + " mit. Deine Spielstände bleiben, wie sie sind."
                       : v == 0 ? "Version " + da.Version + " ist installiert. Startet das Spiel nicht richtig, hilft \u201eReparieren\u201c: Es holt nur, was kaputt ist oder fehlt."
                       : "Du hast schon Version " + da.Version + ". Das ist neuer als dieses Setup (" + App.M.Version + "). Du brauchst nichts zu tun.";
        }

        void ZuOrt_Click(object s, RoutedEventArgs e) { PlatzZeigen(); Zeige(SOrt); }
        void Zurueck_Click(object s, RoutedEventArgs e) { Zeige(SWillkommen, true); }
        void ZuEntfernen_Click(object s, RoutedEventArgs e) { EStaende.IsChecked = false; Zeige(SEntfernen); }
        void Behalten_Click(object s, RoutedEventArgs e) { if (App.S.Uninstall) Schliessen(); else { VorhandenFuellen(); Zeige(SVorhanden, true); } }
        void Aendern_Click(object s, RoutedEventArgs e) { try { var o = WindowsSystem.OrdnerWaehlen(new WindowInteropHelper(this).Handle, OOrdner.Text); if (o != null) OOrdner.Text = Einrichter.ZielBestimmen(o); } catch (Exception x) { App.Sys.Protokoll("Ordnerauswahl: " + x.Message); OOrdner.Focus(); OOrdner.SelectAll(); } }
        void Ordner_Changed(object s, TextChangedEventArgs e) { if (OPlatz != null) PlatzZeigen(); }

        void PlatzZeigen()
        {
            long gesamt, frei = -1, braucht = App.M.Entpackt + App.M.Download; string lw = "";
            try { var z = Einrichter.Voll(OOrdner.Text); lw = Path.GetPathRoot(z).TrimEnd('\\'); frei = lw.Length > 0 ? WindowsSystem.Platz(z, out gesamt) : -1; WindowsSystem.Platz(z, out gesamt); } catch (Exception) { gesamt = 0; }
            bool gut = frei >= 0 && frei > braucht; double w = 500; OWeiter.IsEnabled = gut;
            if (frei < 0) { OBelegt.Width = OBraucht.Width = 0; OPlatz.Text = "Diesen Ordner gibt es nicht. Prüfe den Laufwerksbuchstaben."; OPlatz.Foreground = (Brush)FindResource("Schlecht"); return; }
            double b = gesamt > 0 ? (double)(gesamt - frei) / gesamt : 0, n = gesamt > 0 ? Math.Min(1 - b, Math.Max(.008, (double)braucht / gesamt)) : 0; OBelegt.Width = w * b; OBraucht.Width = Math.Min(w, w * (b + n)); Panel.SetZIndex(OBelegt, 2); OBraucht.Background = (Brush)FindResource(gut ? "Akzent" : "Schlecht");
            OPlatz.Text = gut ? "Braucht beim Installieren " + Einrichter.Groesse(braucht) + ", danach " + Einrichter.Groesse(App.M.Entpackt) + ". Auf " + lw + " sind " + Einrichter.Groesse(frei) + " frei." : "Auf " + lw + " sind nur " + Einrichter.Groesse(frei) + " frei. Du brauchst " + Einrichter.Groesse(braucht) + ". Wähle ein anderes Laufwerk.";
            OPlatz.Foreground = (Brush)FindResource(gut ? "Text2" : "Schlecht");
        }

        void Installieren_Click(object s, RoutedEventArgs e) { Installieren(OOrdner.Text, ODesktop.IsChecked == true, OStart.IsChecked == true, false); }
        void VHaupt_Click(object s, RoutedEventArgs e) { if ((string)VHaupt.Tag == "update") Installieren(da.Ordner, da.Desktop, da.Startmenue, false); else { spiel = Path.Combine(da.Ordner, da.Exe); Starten_Click(s, e); } }
        void VReparieren_Click(object s, RoutedEventArgs e) { Installieren(da.Ordner, da.Desktop, da.Startmenue, true); }

        async void Installieren(string ziel, bool desktop, bool startmenue, bool reparieren)
        {
            nochmal = () => Installieren(ziel, desktop, startmenue, reparieren);
            arbeitet = true; vorbei = nichtMehr = false; verwerfen = false; halt = new CancellationTokenSource(); letztePhase = Phase.Fertig; Tacho.Ziel = 0; Tacho.Leben = 1; LTippText.Text = ""; NaechsterTipp(); tippTakt.Start(); LAbbrechen.Visibility = Visibility.Visible;
            Stand(new Fortschritt { Phase = Phase.Pruefen, Text = "Alles wird geprüft" }); Zeige(SLaden); Klang.Motor(1500, .055); Leiste.ProgressState = TaskbarItemProgressState.Normal;
            var a = App.NeuerAuftrag(ziel); a.Desktop = desktop; a.Startmenue = startmenue; a.Reparieren = reparieren; einrichter = new Einrichter(App.M, App.Sys, f => Dispatcher.BeginInvoke(DispatcherPriority.Normal, new Action(() => { if (!vorbei) Stand(f); })));
            try
            {
                da = await Task.Run(() => einrichter.Installieren(a, halt.Token)); vorbei = nichtMehr = true; FrageZu(); spiel = Path.Combine(da.Ordner, da.Exe);
                await Anspringen(reparieren);
            }
            catch (OperationCanceledException) { if (verwerfen) await Task.Run(() => einrichter.Verwerfen(ziel)); Beruhigen(); da = App.Vorhanden(); if (schliesst) return; if (da != null) { VorhandenFuellen(); Zeige(SVorhanden, true); } else Zeige(SWillkommen, true); }
            catch (Exception x) { Beruhigen(); FrageZu(); Fehler(x); }
        }
        void Beruhigen() { vorbei = true; arbeitet = false; nichtMehr = false; tippTakt.Stop(); Klang.Motor(1200, 0); Leiste.ProgressState = TaskbarItemProgressState.None; }

        void Stand(Fortschritt f)
        {
            if (f.Phase == Phase.Einrichten || f.Phase == Phase.Fertig) nichtMehr = true;
            Tacho.Ziel = Math.Max(f.Phase == Phase.Pruefen ? 0 : Tacho.Ziel, f.Anteil); Leiste.ProgressValue = Tacho.Ziel; LText.Text = f.Text + (f.Teile > 1 && f.Phase == Phase.Laden && f.Text.StartsWith("Das") ? ", Teil " + f.Teil + " von " + f.Teile + "." : ".");
            if (arbeitet) Klang.Motor(1500 + 3900 * Tacho.Ziel, .055);
            if (f.Phase != letztePhase) { letztePhase = f.Phase; LTitel.Text = f.Phase == Phase.Laden ? "VOLLGAS." : f.Phase == Phase.Entpacken ? "ZUSAMMENBAU." : f.Phase == Phase.Pruefen ? "KURZER CHECK." : "FEINSCHLIFF."; LAbbrechen.IsEnabled = !nichtMehr; bool laedt = f.Phase == Phase.Laden; LFeld1.Visibility = LFeld2.Visibility = laedt ? Visibility.Visible : Visibility.Collapsed; if (laedt || f.Phase == Phase.Entpacken) { LWerte.Opacity = 0; Ein(LWerte, 1, 320); } else Ein(LWerte, 0, 160); }
            LKopf3.Text = f.AusOrdner ? "GEPRÜFT" : "GELADEN"; if (f.Gesamt > 0) LMenge.Text = Menge(f.Geladen, f.Gesamt); LTempo.Text = f.Phase == Phase.Laden && f.Tempo > 1000 ? Einrichter.Groesse((long)f.Tempo) + "/s" : "–"; LRest.Text = f.Rest.HasValue ? Zeit(f.Rest.Value) : "–";
        }
        static string Menge(long a, long b) { var g = Einrichter.Groesse(b); bool gb = g.EndsWith("GB"); return (gb ? (a / 1e9).ToString("0.0", System.Globalization.CultureInfo.GetCultureInfo("de-DE")) : (a / 1000000).ToString()) + " / " + g; }
        static string Zeit(TimeSpan t) { return t.TotalSeconds < 50 ? Math.Max(5, (int)Math.Ceiling(t.TotalSeconds / 5) * 5) + " s" : t.TotalMinutes < 60 ? (int)Math.Ceiling(t.TotalMinutes) + " min" : (int)t.TotalHours + " h " + t.Minutes + " min"; }

        /// <summary>Fertig: Nadel im roten Bereich, dann zweimal treten, er springt an, beim Gasstoß geht das Licht an.</summary>
        async Task Anspringen(bool reparieren)
        {
            tippTakt.Stop(); LAbbrechen.Visibility = Visibility.Hidden; Stand(new Fortschritt { Phase = Phase.Einrichten, Anteil = 1, Text = "Noch einmal kräftig antreten", Gesamt = 0 }); Leiste.ProgressState = TaskbarItemProgressState.None; LTitel.Text = "FEINSCHLIFF.";
            for (int i = 0; i < 40 && Tacho.Wert < .96 && !ruhig; i++) await Task.Delay(60);
            FTitel.Text = "LÄUFT."; FText.Text = reparieren ? "Alles ist wieder heil. Deine Spielstände sind noch da, wo du sie gelassen hast." : "ZWEITAKT: HEIMSHEIM ist startklar" + (da.Desktop || da.Startmenue ? ". Du findest es " + (da.Desktop && da.Startmenue ? "auf dem Desktop und im Startmenü." : da.Desktop ? "auf dem Desktop." : "im Startmenü.") : ".") + " Helm auf und los.";
            arbeitet = false; Klang.Motor(1200, 0); Schleife.Standbild();
            if (!ruhig)
            {
                await Task.Delay(260); Klang.Spiele("anspringen", .95f); Tacho.MotorStarten(null); await Task.Delay(2280);
                var r = new DoubleAnimationUsingKeyFrames(); var z = new Random(3); for (int i = 0; i < 16; i++) r.KeyFrames.Add(new LinearDoubleKeyFrame((z.NextDouble() - .5) * 9 * (1 - i / 16.0), KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(34 * i)))); r.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(600)))); Schleife.BeginAnimation(Bildschleife.VersatzProperty, r);
                Bewege(Schleife, Bildschleife.NaeheProperty, 1.05, 1, 1600, 0, aus);
            }
            else Klang.Spiele("anspringen", .95f);
            Bewege(Schleife, Bildschleife.StandbildDeckkraftProperty, null, 1, 260); if (!ruhig) Bewege(Tacho, OpacityProperty, null, .49, 160); Zeige(SFertig); Tachoanzeige(false);
            if (ODanach.IsChecked == true && !reparieren) { await Task.Delay(2600); Starten_Click(null, null); }
        }

        public void Fehler(Exception x)
        {
            var f = x as SetupFehler; App.Sys.Protokoll("Anzeige Fehler: " + (f != null ? f.Grund + ": " + f.Message + " | " + f.InnerException : x.ToString())); code = 1;
            XMeldung.Text = f != null ? f.Message : "Da ist etwas schiefgegangen."; XRat.Text = f != null ? f.Rat : "Klicke auf \u201eNochmal\u201c. Hilft das nicht, starte den PC neu und versuche es wieder. Meldung: " + x.Message;
            XSeite.Visibility = f != null && App.M.Seite.StartsWith("http") && (f.Grund == Grund.KeinNetz || f.Grund == Grund.NichtGefunden || f.Grund == Grund.Beschaedigt || f.Grund == Grund.KeinPaket) ? Visibility.Visible : Visibility.Collapsed; XNochmal.IsEnabled = nochmal != null;
            Klang.Spiele("fehler", .8f); Leiste.ProgressState = TaskbarItemProgressState.Error; Leiste.ProgressValue = 1; Zeige(SFehler);
        }

        async void Entfernen_Click(object s, RoutedEventArgs e)
        {
            bool staende = EStaende.IsChecked == true; nochmal = () => Entfernen_Click(null, null); EWeg.IsEnabled = EBleib.IsEnabled = false; EWeg.Content = "Moment …"; arbeitet = nichtMehr = true;
            try
            {
                var ziel = da; await Task.Run(() => new Einrichter(App.M, App.Sys).Deinstallieren(ziel.Ordner, staende)); da = null; entfernenFertig = true;
                GText.Text = staende ? "Das Spiel und alle Spielstände sind gelöscht. Danke fürs Mitfahren." : "Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."; Zeige(SWeg);
            }
            catch (Exception x) { Fehler(x); }
            finally { arbeitet = nichtMehr = false; EWeg.IsEnabled = EBleib.IsEnabled = true; EWeg.Content = "Entfernen"; }
        }

        void Starten_Click(object s, RoutedEventArgs e)
        {
            try { Process.Start(new ProcessStartInfo(spiel) { WorkingDirectory = Path.GetDirectoryName(spiel), UseShellExecute = false }); Schliessen(); }
            catch (Exception x) { nochmal = () => Starten_Click(null, null); Fehler(new SetupFehler(Grund.Allgemein, "Das Spiel ließ sich nicht starten.", "Starte es über das Symbol auf dem Desktop. Klappt das auch nicht, öffne dieses Setup noch einmal und wähle \u201eReparieren\u201c. Meldung: " + x.Message, x)); }
        }

        void Nochmal_Click(object s, RoutedEventArgs e) { code = 0; if (nochmal != null) nochmal(); }
        void Seite_Click(object s, RoutedEventArgs e) { try { Process.Start(new ProcessStartInfo(App.M.Seite) { UseShellExecute = true }); } catch (Exception x) { App.Sys.Protokoll(x.Message); } }
        void Protokoll_Click(object s, RoutedEventArgs e) { try { Process.Start(new ProcessStartInfo(App.Sys.ProtokollDatei) { UseShellExecute = true }); } catch (Exception x) { App.Sys.Protokoll(x.Message); } }

        // ------------------------------------------------------------ Fenster, Tasten, Rückfrage

        void Ton_Click(object s, RoutedEventArgs e) { Klang.Stumm = !Klang.Stumm; TonAn.Visibility = Klang.Stumm ? Visibility.Collapsed : Visibility.Visible; TonAus.Visibility = Klang.Stumm ? Visibility.Visible : Visibility.Collapsed; }
        void Klein_Click(object s, RoutedEventArgs e) { WindowState = WindowState.Minimized; }
        void Ende_Click(object s, RoutedEventArgs e) { Schliessen(); }
        void Zu_Click(object s, RoutedEventArgs e)
        {
            if (!arbeitet) { if (!nichtMehr || aktuell == SFertig) Schliessen(); return; }
            if (nichtMehr || Frage.Visibility == Visibility.Visible) return;
            Frage.Visibility = Visibility.Visible; Ein(Frage, 1, 200); Bewege(((TranslateTransform)FrageKarte.RenderTransform), TranslateTransform.YProperty, 26, 0, 320, 0, aus); Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(() => QWeiter.Focus()));
        }
        void FrageZu() { if (Frage.Visibility == Visibility.Visible) { Keyboard.Focus(this); Ein(Frage, 0, 160, 0, () => Frage.Visibility = Visibility.Collapsed); } }
        void QWeiter_Click(object s, RoutedEventArgs e) { FrageZu(); }
        void QStopp_Click(object s, RoutedEventArgs e) { FrageZu(); if (nichtMehr) return; verwerfen = QBehalten.IsChecked != true; code = 2; LText.Text = "Wird angehalten."; halt.Cancel(); }

        void Taste(object s, KeyEventArgs e)
        {
            if (e.OriginalSource is TextBox && e.Key != Key.Escape) return;
            if (e.Key == Key.M) { Ton_Click(null, null); e.Handled = true; }
            else if (e.Key == Key.Escape) { if (Frage.Visibility == Visibility.Visible) FrageZu(); else if (aktuell == SOrt) Zurueck_Click(null, null); else Zu_Click(null, null); e.Handled = true; }
        }

        void Schliessen()
        {
            if (schliesst) return; schliesst = true; Klang.Motor(1200, 0); var t = new ScaleTransform(1, 1); Wurzel.RenderTransform = t; if (!ruhig) { Bewege(t, ScaleTransform.ScaleXProperty, 1, .965, 200, 0, aus); Bewege(t, ScaleTransform.ScaleYProperty, 1, .965, 200, 0, aus); }
            Ein(Wurzel, 0, 200, 0, () => { Tacho.Anhalten(); Schleife.Anhalten(); Klang.Schluss(); Close(); App.Ende(entfernenFertig || aktuell == SFertig ? 0 : code); });
        }

        // ------------------------------------------------------------ Bildprobe (/bilder=ORDNER): alle Schritte der Reihe nach, ohne etwas zu installieren

        async Task Bilderprobe(string ordner)
        {
            Directory.CreateDirectory(ordner); bool vorher = ruhig; ruhig = true; Schleife.Opacity = 1; Kopf.Opacity = 1; Fuss.Opacity = 1; Schleife.Stellen(1.6); long gb = 1000000000; int fehler = 0;
            Func<string, Task> knips = async name => { await Task.Delay(700); try { Knipse(Path.Combine(ordner, name + ".png"), 1.25); } catch (Exception x) { fehler++; App.Sys.Protokoll("Bild " + name + ": " + x); } };
            try
            {
                Auftakt.Visibility = Visibility.Visible; Schleife.Opacity = .35; await knips("01_auftakt"); Auftakt.Visibility = Visibility.Collapsed; Schleife.Opacity = 1;
                Zeige(SWillkommen); await knips("02_willkommen");
                Schleife.Stellen(4.2); PlatzZeigen(); Zeige(SOrt); await knips("03_ort");
                Schleife.Stellen(6.6); tipp = 0; LTippText.Text = ""; NaechsterTipp(); Zeige(SLaden); Stand(new Fortschritt { Phase = Phase.Laden, Text = "Das Spiel wird geladen", Anteil = .42, Geladen = (long)(.76 * gb), Gesamt = (long)(1.8 * gb), Tempo = 23.4e6, Rest = TimeSpan.FromSeconds(46), Teil = 1, Teile = 2 }); Tacho.Stellen(.42); await knips("04_laden");
                tipp = 3; LTippText.Text = ""; NaechsterTipp(); Stand(new Fortschritt { Phase = Phase.Entpacken, Text = "Das Spiel wird entpackt", Anteil = .93, Geladen = (long)(1.8 * gb), Gesamt = (long)(1.8 * gb), Teil = 2, Teile = 2 }); Tacho.Stellen(.93); await knips("05_roter_bereich");
                arbeitet = true; nichtMehr = false; Zu_Click(null, null); await knips("06_anhalten"); Frage.BeginAnimation(OpacityProperty, null); Frage.Visibility = Visibility.Collapsed; arbeitet = false;
                Schleife.Standbild(); Schleife.StandbildDeckkraft = 1; FText.Text = "ZWEITAKT: HEIMSHEIM ist startklar. Du findest es auf dem Desktop und im Startmenü. Helm auf und los."; Zeige(SFertig); await knips("07_fertig"); Schleife.BeginAnimation(Bildschleife.StandbildDeckkraftProperty, null); Schleife.StandbildDeckkraft = 0;
                var echt = da; da = new Installation { Ordner = WindowsSystem.StandardOrdner.Replace(Environment.UserName, "Du"), Version = "0.9.0", Exe = App.M.Exe }; Schleife.Stellen(9.4); VorhandenFuellen(); Zeige(SVorhanden); await knips("08_aktualisieren"); da.Version = App.M.Version; VorhandenFuellen(); await knips("09_reparieren");
                Schleife.Stellen(4.8); Zeige(SEntfernen); await knips("10_entfernen"); GText.Text = "Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."; Zeige(SWeg); await knips("11_entfernt"); da = echt;
                Schleife.Stellen(6.2); nochmal = () => { }; Fehler(new SetupFehler(Grund.KeinNetz, "Die Verbindung zum Server klappt gerade nicht.", "Prüfe dein Internet und klicke auf \u201eNochmal\u201c. Es geht dann dort weiter, wo es aufgehört hat. Klappt es gar nicht: Lade alle Teile von Hand und lege sie neben dieses Setup, dann installiert es ohne Internet. Adresse: " + App.M.Seite)); await knips("12_fehler"); code = 0;
                // Bewegung prüfen: ein Seitenwechsel in fünf Augenblicken
                ruhig = false; Zeige(SWillkommen); await Task.Delay(900); Schleife.Starten(); Zeige(SOrt); var uhr = Stopwatch.StartNew(); foreach (var ms in new[] { 60, 160, 260, 380, 700 }) { await Task.Delay(Math.Max(20, ms - (int)uhr.ElapsedMilliseconds)); await Dispatcher.InvokeAsync(() => { }, DispatcherPriority.ApplicationIdle); Knipse(Path.Combine(ordner, "20_wechsel_" + ms.ToString("000") + "ms.png"), .6); }
            }
            catch (Exception x) { fehler++; App.Sys.Protokoll("Bildprobe: " + x); }
            ruhig = vorher; File.WriteAllText(Path.Combine(ordner, "fertig.txt"), fehler == 0 ? "gut" : fehler + " Fehler, siehe Protokoll"); schliesst = true; Close(); App.Ende(fehler == 0 ? 0 : 1);
        }

        void Knipse(string datei, double m)
        {
            UpdateLayout(); var r = new RenderTargetBitmap((int)(1180 * m), (int)(740 * m), 96 * m, 96 * m, PixelFormats.Pbgra32); var g = new DrawingVisual(); using (var d = g.RenderOpen()) { d.DrawRectangle(Farbe.B(Farbe.C("#FF5C6470")), null, new Rect(0, 0, 1180, 740)); d.DrawRectangle(new VisualBrush(Wurzel) { Stretch = Stretch.None, AlignmentX = AlignmentX.Left, AlignmentY = AlignmentY.Top }, null, new Rect(0, 0, 1180, 740)); }
            r.Render(g); var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(r)); using (var f = File.Create(datei)) p.Save(f);
        }
    }
}
