using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace JarvisLite.App;

/// <summary>Ein Eintrag im Verlauf.</summary>
public sealed record Eintrag(string Zeit, string Gesagt, string Antwort);

public partial class Hauptfenster : Window
{
    readonly bool _hintergrund;
    readonly Einstellungen _einst = Einstellungen.Laden();
    readonly Stimme _stimme = new();
    readonly Ohr _ohr = new();
    readonly Ausfuehren _ausfuehren;
    readonly ObservableCollection<Eintrag> _verlauf = new();
    readonly DispatcherTimer _sekunde = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly DispatcherTimer _meldungWeg = new() { Interval = TimeSpan.FromSeconds(3) };
    DateTime _wartetBis = DateTime.MinValue; // so lange gilt der nächste Satz als Befehl, ohne "Jarvis"
    bool _ohrBereit;
    bool _laedt = true;
    DateTime _sprichtBis = DateTime.MinValue;

    public Hauptfenster(bool hintergrund = false)
    {
        _hintergrund = hintergrund;
        InitializeComponent();
        _ausfuehren = new Ausfuehren(Melden);
        _ausfuehren.TimerGeaendert += TimerAnzeigen;
        VerlaufListe.ItemsSource = _verlauf;
        VersionText.Text = $"Jarvis Lite {typeof(Hauptfenster).Assembly.GetName().Version?.ToString(2)} · offline";
        SchalterZuhoeren.IsChecked = _einst.ImmerZuhoeren;
        SchalterSprechen.IsChecked = _einst.Sprechen;
        SchalterAutostart.IsChecked = _einst.Autostart;
        StimmeKnopfZeigen();
        BeispieleBauen();
        _sekunde.Tick += (_, _) => { TimerAnzeigen(); WartenPruefen(); };
        _sekunde.Start();
        _meldungWeg.Tick += (_, _) => { _meldungWeg.Stop(); Meldung.Visibility = Visibility.Collapsed; };
        _stimme.Tempo = _einst.Tempo;
        _stimme.Waehlen(_einst.Stimme);
        _stimme.Spricht += an => Dispatcher.BeginInvoke(() =>
        {
            // Nicht sich selbst zuhören: während Jarvis spricht und kurz danach Pause
            if (an) _ohr.Pause = true;
            else
            {
                _sprichtBis = DateTime.Now.AddMilliseconds(350);
                Task.Delay(400).ContinueWith(_ => Dispatcher.BeginInvoke(() => { if (DateTime.Now >= _sprichtBis) _ohr.Pause = false; }));
            }
        });
        _ohr.Satz += text => Dispatcher.BeginInvoke(() => Gehoert(text));
        _ohr.Teil += text => Dispatcher.BeginInvoke(() => TeilText.Text = text);
        _ohr.Pegel += wert => Dispatcher.BeginInvoke(() => PegelZeigen(wert));
        SourceInitialized += (_, _) => TastenkuerzelAnmelden();
        Closed += (_, _) => Aufraeumen();
        StateChanged += (_, _) => Rahmen.BorderThickness = WindowState == WindowState.Maximized ? new Thickness(7) : new Thickness(1);
    }

    /// <summary>Fenster zeigen (oder im Hintergrund minimiert starten), dann Programme und Spracherkennung laden.</summary>
    public void Starten()
    {
        if (_hintergrund)
        {
            WindowState = WindowState.Minimized;
            ShowActivated = false;
        }
        Show();
        Einmal.Lauschen(this, NachVorne);
        Task.Run(() =>
        {
            Programme.Einlesen();
            Dispatcher.BeginInvoke(ProgrammeZeigen);
        });
        Task.Run(OhrLaden);
    }

    void OhrLaden()
    {
        var ordner = Ohr.ModellOrdner();
        string fehler = "";
        if (ordner is null) fehler = "Das Sprachmodell fehlt. Bitte Jarvis Lite neu installieren.";
        else
        {
            try
            {
                _ohr.ModellLaden(ordner);
            }
            catch (Exception ex)
            {
                Protokoll.Fehler("Sprachmodell laden", ex);
                fehler = "Die Spracherkennung startet nicht. Tippen geht trotzdem.";
            }
        }
        Dispatcher.BeginInvoke(() =>
        {
            _laedt = false;
            if (fehler.Length > 0)
            {
                Zustand(false, "Spracherkennung aus", fehler);
                return;
            }
            _ohrBereit = true;
            MikrofoneZeigen();
            MikrofonStarten();
        });
    }

    void MikrofonStarten()
    {
        if (!_ohrBereit) return;
        if (_ohr.Starten(_einst.Mikrofon))
        {
            Zustand(true, $"Offline bereit · Deutsch · {_ohr.Geraet}", "");
            ZustandZeigen();
        }
        else
        {
            Zustand(false, "Kein Mikrofon gefunden", "Steck ein Mikrofon ein oder tippe den Befehl unten ein.");
        }
    }

    void Zustand(bool gut, string status, string fehler)
    {
        var farbe = (Brush)FindResource(gut ? "Erfolg" : "Warnung");
        StatusPunkt.Fill = farbe;
        KopfPunkt.Fill = farbe;
        StatusText.Text = status;
        StatusText.Foreground = gut ? new SolidColorBrush(Color.FromRgb(0x9C, 0xEB, 0xC8)) : (Brush)FindResource("Warnung");
        StatusPille.Background = gut ? (Brush)FindResource("ErfolgFlaeche") : new SolidColorBrush(Color.FromRgb(0x2A, 0x1E, 0x0E));
        StatusPille.BorderBrush = gut ? (Brush)FindResource("ErfolgRand") : new SolidColorBrush(Color.FromRgb(0x5C, 0x40, 0x1C));
        KopfText.Text = gut ? "Offline bereit" : status;
        if (!gut)
        {
            ZustandTitel.Text = status;
            ZustandText.Text = fehler;
        }
    }

    /// <summary>Was die große Karte sagt: wartet auf "Jarvis", hört gerade zu oder nur per Knopf.</summary>
    void ZustandZeigen()
    {
        if (!_ohrBereit || _laedt) return;
        if (DateTime.Now < _wartetBis)
        {
            ZustandTitel.Text = "Ich höre …";
            ZustandText.Text = "Sag jetzt deinen Befehl.";
        }
        else if (_einst.ImmerZuhoeren)
        {
            ZustandTitel.Text = "Sag „Jarvis“ und deinen Befehl";
            ZustandText.Text = "Zum Beispiel: „Jarvis, öffne Spotify“. Oder klick auf das Mikrofon.";
        }
        else
        {
            ZustandTitel.Text = "Klick auf das Mikrofon";
            ZustandText.Text = "Oder drück Strg + Alt + J und sag deinen Befehl.";
        }
    }

    void WartenPruefen()
    {
        if (_wartetBis != DateTime.MinValue && DateTime.Now >= _wartetBis)
        {
            _wartetBis = DateTime.MinValue;
            TeilText.Text = "";
            ZustandZeigen();
        }
    }

    /// <summary>Ein fertig erkannter Satz vom Mikrofon.</summary>
    void Gehoert(string text)
    {
        TeilText.Text = "";
        string? befehl;
        if (DateTime.Now < _wartetBis)
        {
            befehl = Verstehen.NachWachwort(text) ?? text; // "Jarvis" darf trotzdem davor stehen
            _wartetBis = DateTime.MinValue;
        }
        else
        {
            if (!_einst.ImmerZuhoeren) return;
            befehl = Verstehen.NachWachwort(text);
            if (befehl is null) return; // nicht für Jarvis gemeint
        }
        if (befehl.Length == 0)
        {
            Zuhoeren();
            Sagen("Ja?");
            return;
        }
        Befehl(befehl, gesprochen: true);
        ZustandZeigen();
    }

    /// <summary>Den nächsten Satz als Befehl nehmen (Klick, Tastenkürzel, nur "Jarvis" gesagt).</summary>
    void Zuhoeren()
    {
        if (!_ohrBereit)
        {
            Melden("Die Spracherkennung ist noch nicht bereit. Tippen geht schon.", sprechen: false);
            Eingabe.Focus();
            return;
        }
        _wartetBis = DateTime.Now.AddSeconds(7);
        System.Media.SystemSounds.Asterisk.Play();
        ZustandZeigen();
    }

    /// <summary>Führt einen Befehl aus, zeigt und sagt die Antwort und schreibt ihn in den Verlauf.</summary>
    public string Befehl(string text, bool gesprochen = false)
    {
        var b = Verstehen.Lies(text);
        var antwort = _ausfuehren.Los(b);
        DuText.Text = Gross(text);
        AntwortText.Text = antwort;
        _verlauf.Insert(0, new Eintrag(DateTime.Now.ToString("HH:mm"), Gross(text), antwort));
        VerlaufLeer.Visibility = Visibility.Collapsed;
        Protokoll.Info($"{(gesprochen ? "gesagt" : "getippt")}: {text} -> {b.Art} {b.Ziel} -> {antwort}");
        Sagen(antwort);
        return antwort;
    }

    void Sagen(string text)
    {
        if (_einst.Sprechen) _stimme.Sagen(text);
    }

    /// <summary>Von selbst: Timer abgelaufen.</summary>
    void Melden(string text) => Melden(text, sprechen: true);

    void Melden(string text, bool sprechen)
    {
        AntwortText.Text = text;
        MeldungText.Text = text;
        Meldung.Visibility = Visibility.Visible;
        _meldungWeg.Stop();
        _meldungWeg.Start();
        if (sprechen) Sagen(text);
    }

    void TimerAnzeigen()
    {
        var timer = _ausfuehren.Timer;
        if (timer.Count == 0)
        {
            TimerText.Visibility = Visibility.Collapsed;
            return;
        }
        TimerText.Visibility = Visibility.Visible;
        TimerText.Text = "Timer: " + string.Join("   ·   ", timer.Select(t =>
        {
            var rest = t.Ende - DateTime.Now;
            if (rest < TimeSpan.Zero) rest = TimeSpan.Zero;
            var uhr = rest.TotalHours >= 1 ? rest.ToString(@"h\:mm\:ss") : rest.ToString(@"m\:ss");
            return t.Text.Length > 0 ? $"{t.Text} {uhr}" : uhr;
        }));
    }

    void PegelZeigen(double wert)
    {
        if (MikroKnopf.Template?.FindName("PegelRing", MikroKnopf) is not Ellipse ring) return;
        var skala = 1.0 + Math.Min(0.18, wert * 0.5);
        if (ring.RenderTransform is ScaleTransform s)
        {
            s.ScaleX = skala;
            s.ScaleY = skala;
        }
        ring.Opacity = DateTime.Now < _wartetBis ? 0.9 : 0.25 + Math.Min(0.6, wert);
    }

    static string Gross(string s) => s.Length == 0 ? s : char.ToUpper(s[0]) + s[1..];

    // ---------------------------------------------------------------- Bedienung

    void MikroKnopf_Click(object sender, RoutedEventArgs e) => Zuhoeren();

    void Ausfuehren_Click(object sender, RoutedEventArgs e) => EingabeAusfuehren();

    void Eingabe_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter) EingabeAusfuehren();
    }

    void EingabeAusfuehren()
    {
        var text = Eingabe.Text.Trim();
        if (text.Length == 0) return;
        Eingabe.Clear();
        Befehl(text);
    }

    void Schnell_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string text }) Befehl(text);
    }

    void Schalter_Click(object sender, RoutedEventArgs e)
    {
        _einst.ImmerZuhoeren = SchalterZuhoeren.IsChecked == true;
        _einst.Sprechen = SchalterSprechen.IsChecked == true;
        if (_einst.Autostart != (SchalterAutostart.IsChecked == true))
        {
            _einst.Autostart = SchalterAutostart.IsChecked == true;
            Einstellungen.AutostartSetzen(_einst.Autostart);
        }
        _einst.Speichern();
        StimmeKnopfZeigen();
        ZustandZeigen();
    }

    void StimmeKnopf_Click(object sender, RoutedEventArgs e)
    {
        _einst.Sprechen = !_einst.Sprechen;
        SchalterSprechen.IsChecked = _einst.Sprechen;
        if (!_einst.Sprechen) _stimme.Stopp();
        _einst.Speichern();
        StimmeKnopfZeigen();
        Melden(_einst.Sprechen ? "Jarvis spricht wieder." : "Jarvis antwortet nur noch hier im Fenster.", sprechen: false);
    }

    void StimmeKnopfZeigen()
    {
        StimmeKnopf.Content = _einst.Sprechen ? "" : "";
        StimmeKnopf.ToolTip = _einst.Sprechen ? "Antworten sprechen: an" : "Antworten sprechen: aus";
    }

    void Minimieren_Click(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;

    void Schliessen_Click(object sender, RoutedEventArgs e) => Close();

    void NachVorne()
    {
        Show();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
    }

    void Navi_Checked(object sender, RoutedEventArgs e)
    {
        if (SeiteStart is null) return; // noch beim Aufbau
        SeiteStart.Visibility = NaviStart.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        SeiteBefehle.Visibility = NaviBefehle.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        SeiteProgramme.Visibility = NaviProgramme.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        SeiteVerlauf.Visibility = NaviVerlauf.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        SeiteEinstellungen.Visibility = NaviEinstellungen.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        if (NaviEinstellungen.IsChecked == true) StimmenZeigen();
    }

    /// <summary>Für den Selbsttest: eine Seite zeigen.</summary>
    public void Seite(string name)
    {
        var knopf = name switch
        {
            "befehle" => NaviBefehle, "programme" => NaviProgramme, "verlauf" => NaviVerlauf, "einstellungen" => NaviEinstellungen, _ => NaviStart,
        };
        knopf.IsChecked = true;
    }

    // ---------------------------------------------------------------- Befehle-Seite

    static readonly (string Titel, string Zeichen, string[] Saetze)[] Beispiele =
    {
        ("Programme", "", new[] { "Öffne Spotify", "Starte Discord", "Schließe Chrome", "Mach Steam auf" }),
        ("Ordner und Webseiten", "", new[] { "Öffne Downloads", "Öffne YouTube", "Spiel Lofi auf YouTube", "Such nach Pizza Rezept" }),
        ("Lautstärke und Musik", "", new[] { "Mach lauter", "Lautstärke auf 30", "Ton aus", "Nächstes Lied" }),
        ("Zeit und Timer", "", new[] { "Wie spät ist es?", "Welcher Tag ist heute?", "Timer 5 Minuten", "Erinnere mich in 20 Minuten an die Wäsche" }),
        ("Rechnen", "", new[] { "Was ist 12 mal 8?", "20 Prozent von 80", "Wurzel aus 144", "100 geteilt durch 8" }),
        ("PC", "", new[] { "Mach einen Screenshot", "Sperr den PC", "Zeig den Desktop", "Fahr den PC herunter", "Abbrechen" }),
    };

    void BeispieleBauen()
    {
        foreach (var (titel, zeichen, saetze) in Beispiele)
        {
            var stapel = new StackPanel();
            var kopf = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 10) };
            kopf.Children.Add(new TextBlock { Text = zeichen, FontFamily = (FontFamily)FindResource("Symbole"), FontSize = 16, Foreground = (Brush)FindResource("AkzentHell"), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 10, 0) });
            kopf.Children.Add(new TextBlock { Text = titel, Style = (Style)FindResource("Titel") });
            stapel.Children.Add(kopf);
            foreach (var satz in saetze)
            {
                var knopf = new Button { Content = "„" + satz + "“", Tag = satz, Style = (Style)FindResource("KnopfRahmen"), HorizontalContentAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 6), MinHeight = 38, FontWeight = FontWeights.Normal };
                knopf.Click += (_, _) =>
                {
                    Eingabe.Text = satz;
                    NaviStart.IsChecked = true;
                    Eingabe.Focus();
                    Eingabe.CaretIndex = Eingabe.Text.Length;
                };
                stapel.Children.Add(knopf);
            }
            BeispielKarten.Children.Add(new Border { Style = (Style)FindResource("KarteStil"), Margin = new Thickness(0, 0, 14, 14), Child = stapel });
        }
    }

    // ---------------------------------------------------------------- Programme-Seite

    void ProgrammeZeigen()
    {
        var suche = ProgrammSuche.Text.Trim();
        var liste = Programme.Liste.Where(p => suche.Length == 0 || p.Name.Contains(suche, StringComparison.CurrentCultureIgnoreCase)).ToList();
        ProgrammListe.ItemsSource = liste;
        ProgrammeZahl.Text = Programme.Liste.Count == 0 ? "Keine gefunden." : $"{Programme.Liste.Count} Programme auf diesem PC. Sag „Jarvis, öffne …“ und den Namen.";
    }

    void ProgrammSuche_TextChanged(object sender, TextChangedEventArgs e) => ProgrammeZeigen();

    void Einlesen_Click(object sender, RoutedEventArgs e)
    {
        ProgrammeZahl.Text = "Werden gesucht …";
        Task.Run(() =>
        {
            Programme.Einlesen();
            Dispatcher.BeginInvoke(ProgrammeZeigen);
        });
    }

    void ProgrammOeffnen_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { DataContext: Programm p }) return;
        try
        {
            Programme.Starten(p);
            Melden($"{p.Name} wird geöffnet.", sprechen: false);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Programm öffnen", ex);
            Melden($"{p.Name} ließ sich nicht öffnen.", sprechen: false);
        }
    }

    // ---------------------------------------------------------------- Einstellungen-Seite

    bool _fuellt;

    void MikrofoneZeigen()
    {
        _fuellt = true;
        MikrofonWahl.Items.Clear();
        MikrofonWahl.Items.Add(new ComboBoxItem { Content = "Windows-Standard", Tag = -1 });
        foreach (var (nummer, name) in Ohr.Mikrofone()) MikrofonWahl.Items.Add(new ComboBoxItem { Content = name, Tag = nummer });
        MikrofonWahl.SelectedItem = MikrofonWahl.Items.Cast<ComboBoxItem>().FirstOrDefault(i => (int)i.Tag == _einst.Mikrofon) ?? MikrofonWahl.Items[0];
        _fuellt = false;
    }

    void StimmenZeigen()
    {
        _fuellt = true;
        StimmeWahl.Items.Clear();
        foreach (var name in _stimme.Namen()) StimmeWahl.Items.Add(new ComboBoxItem { Content = name, Tag = name });
        StimmeWahl.SelectedItem = StimmeWahl.Items.Cast<ComboBoxItem>().FirstOrDefault(i => (string)i.Tag == _stimme.Aktuell);
        TempoRegler.Value = _einst.Tempo;
        _fuellt = false;
    }

    void MikrofonWahl_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_fuellt || MikrofonWahl.SelectedItem is not ComboBoxItem { Tag: int nummer }) return;
        _einst.Mikrofon = nummer;
        _einst.Speichern();
        MikrofonStarten();
    }

    void StimmeWahl_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_fuellt || StimmeWahl.SelectedItem is not ComboBoxItem { Tag: string name }) return;
        _einst.Stimme = name;
        _einst.Speichern();
        _stimme.Waehlen(name);
        Sagen("So klinge ich jetzt.");
    }

    void TempoRegler_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_fuellt || !IsLoaded) return;
        _einst.Tempo = (int)TempoRegler.Value;
        _stimme.Tempo = _einst.Tempo;
        _einst.Speichern();
    }

    void ProtokollOeffnen_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            System.IO.Directory.CreateDirectory(Protokoll.Ordner);
            Process.Start(new ProcessStartInfo("explorer.exe", $"\"{Protokoll.Ordner}\"") { UseShellExecute = false });
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Protokoll öffnen", ex);
        }
    }

    // ---------------------------------------------------------------- Tastenkürzel Strg + Alt + J

    const int KuerzelId = 0x4A4C;
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd, int id);

    void TastenkuerzelAnmelden()
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        HwndSource.FromHwnd(hwnd)?.AddHook(Nachricht);
        if (!RegisterHotKey(hwnd, KuerzelId, 0x0001 | 0x0002 | 0x4000, 0x4A)) // Alt | Strg | ohne Wiederholung, J
            Protokoll.Info("Strg + Alt + J ist schon von einem anderen Programm belegt");
        RundeEcken(hwnd);
    }

    IntPtr Nachricht(IntPtr hwnd, int msg, IntPtr w, IntPtr l, ref bool erledigt)
    {
        if (msg == 0x0312 && w.ToInt32() == KuerzelId) // WM_HOTKEY
        {
            Zuhoeren();
            erledigt = true;
        }
        return IntPtr.Zero;
    }

    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int wert, int groesse);

    /// <summary>Unter Windows 11 runde Fensterecken und dunkler Rahmen.</summary>
    static void RundeEcken(IntPtr hwnd)
    {
        try
        {
            var rund = 2; // DWMWCP_ROUND
            DwmSetWindowAttribute(hwnd, 33, ref rund, sizeof(int));
            var dunkel = 1;
            DwmSetWindowAttribute(hwnd, 20, ref dunkel, sizeof(int));
        }
        catch (Exception) { }
    }

    void Aufraeumen()
    {
        try { UnregisterHotKey(new WindowInteropHelper(this).Handle, KuerzelId); } catch (Exception) { }
        _sekunde.Stop();
        _ohr.Dispose();
        _stimme.Dispose();
    }
}
