using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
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

/// <summary>Eine Zeile in der Timer-Liste: bleibt bestehen, nur die Restzeit ändert sich (Klicks gehen nicht verloren).</summary>
public sealed class TimerZeile : INotifyPropertyChanged
{
    public TimerZeile(LaufenderTimer info) => Info = info;
    public LaufenderTimer Info { get; }
    public string Zeile => Info.Zeile;
    public string Rest => Info.Rest;
    public event PropertyChangedEventHandler? PropertyChanged;
    public void Aktualisieren() => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Rest)));
}

/// <summary>Eine Festplatte für die System-Seite.</summary>
public sealed record Platte(string Name, string Info, double Prozent);

public partial class Hauptfenster : Window
{
    readonly bool _hintergrund;
    readonly Einstellungen _einst = Einstellungen.Laden();
    readonly Speicher _speicher = new(System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Jarvis Lite"));
    readonly Stimme _stimme = new();
    readonly Ohr _ohr = new();
    readonly Ausfuehren _ausfuehren;
    readonly Blase _blase = new();
    Tray? _tray;
    readonly ObservableCollection<Eintrag> _verlauf = new();
    readonly ObservableCollection<TimerZeile> _timerZeilen = new();
    readonly DispatcherTimer _sekunde = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly DispatcherTimer _systemUhr = new() { Interval = TimeSpan.FromSeconds(2) };
    readonly DispatcherTimer _meldungWeg = new() { Interval = TimeSpan.FromSeconds(3) };
    DateTime _wartetBis = DateTime.MinValue;    // so lange gilt der nächste Satz als Befehl (Klick, Strg+Alt+J, nur "Jarvis")
    DateTime _gespraechBis = DateTime.MinValue; // nach einer Antwort kurz weiterhören, ohne "Jarvis"
    bool _gespraechNachSprechen;
    bool _ohrBereit;
    bool _laedt = true;
    bool _beenden;
    DateTime _sprichtBis = DateTime.MinValue;
    Befehl? _offen;                              // wartet auf "Ja"
    DateTime _offenBis;
    string? _letzterBefehl;
    string _letzteAntwort = "";
    bool _diktat;
    bool _diktatSatzanfang = true;
    bool _diktatErster = true;
    int _tipp;

    public Hauptfenster(bool hintergrund = false)
    {
        _hintergrund = hintergrund;
        InitializeComponent();
        _ausfuehren = new Ausfuehren(Melden, _speicher);
        _ausfuehren.TimerGeaendert += TimerAnzeigen;
        _ausfuehren.NotizenGeaendert += NotizenZeigen;
        VerlaufListe.ItemsSource = _verlauf;
        TimerListe.ItemsSource = _timerZeilen;
        VersionText.Text = $"Jarvis Lite {typeof(Hauptfenster).Assembly.GetName().Version?.ToString(2)} · offline";
        SchalterZeigen();
        StimmeKnopfZeigen();
        BeispieleBauen();
        NotizenZeigen();
        MakrosZeigen(_speicher.Makros.FirstOrDefault());
        _sekunde.Tick += (_, _) => Sekuendlich();
        _sekunde.Start();
        _systemUhr.Tick += (_, _) => SystemZeigen();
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
                Task.Delay(400).ContinueWith(_ => Dispatcher.BeginInvoke(() =>
                {
                    if (DateTime.Now < _sprichtBis) return;
                    _ohr.Pause = false;
                    if (_gespraechNachSprechen) GespraechOeffnen();
                }));
            }
        });
        _ohr.Satz += text => Dispatcher.BeginInvoke(() => Gehoert(text));
        _ohr.Teil += text => Dispatcher.BeginInvoke(() => Teil(text));
        _ohr.Pegel += wert => Dispatcher.BeginInvoke(() => PegelZeigen(wert));
        SourceInitialized += (_, _) => TastenkuerzelAnmelden();
        Closing += Schliesst;
        Closed += (_, _) => Aufraeumen();
        StateChanged += (_, _) => Rahmen.BorderThickness = WindowState == WindowState.Maximized ? new Thickness(7) : new Thickness(1);
    }

    /// <summary>Fenster zeigen (oder still im Infobereich starten), dann Programme und Spracherkennung laden.</summary>
    public void Starten()
    {
        _tray = new Tray(NachVorne, Zuhoeren, an => { _einst.ImmerZuhoeren = an; _einst.Speichern(); SchalterZeigen(); ZustandZeigen(); },
            () => _einst.ImmerZuhoeren, Beenden);
        if (_hintergrund && _einst.Hintergrund)
        {
            // Mit Windows gestartet: nur im Infobereich, das Fenster kommt mit Klick aufs Symbol oder Strg+Alt+J
            WindowState = WindowState.Minimized;
            ShowActivated = false;
            Show();
            Hide();
        }
        else
        {
            if (_hintergrund) WindowState = WindowState.Minimized;
            Show();
        }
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

    /// <summary>Was die große Karte sagt: Diktat, hört zu, wartet auf "Jarvis" oder nur per Knopf.</summary>
    void ZustandZeigen()
    {
        if (!_ohrBereit || _laedt) return;
        if (_diktat)
        {
            ZustandTitel.Text = "Diktat läuft";
            ZustandText.Text = "Alles, was du sagst, wird ins aktive Fenster getippt. Satzzeichen: „Komma“, „Punkt“, „neue Zeile“. Ende: „Diktat beenden“.";
        }
        else if (DateTime.Now < _wartetBis || DateTime.Now < _gespraechBis)
        {
            ZustandTitel.Text = "Ich höre …";
            ZustandText.Text = DateTime.Now < _gespraechBis && DateTime.Now >= _wartetBis ? "Du kannst ohne „Jarvis“ weiterreden." : "Sag jetzt deinen Befehl.";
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

    void Sekuendlich()
    {
        Fenster.Merken();
        TimerAnzeigen();
        var jetzt = DateTime.Now;
        if (_wartetBis != DateTime.MinValue && jetzt >= _wartetBis)
        {
            _wartetBis = DateTime.MinValue;
            TeilText.Text = "";
            if (jetzt >= _gespraechBis) _blase.Ausblenden();
            ZustandZeigen();
        }
        if (_gespraechBis != DateTime.MinValue && jetzt >= _gespraechBis)
        {
            _gespraechBis = DateTime.MinValue;
            ZustandZeigen();
        }
        if (_offen is not null && jetzt >= _offenBis) _offen = null;
        ModusZeigen();
        if (jetzt.Second % 20 == 0) TippWechseln();
    }

    void ModusZeigen()
    {
        string text = "";
        if (_diktat) text = "Diktat läuft · Ende mit „Diktat beenden“";
        else if (_ausfuehren.StoppuhrLaeuft) text = $"Stoppuhr {_ausfuehren.StoppuhrZeit:mm\\:ss}";
        else if (_einst.Sprachchat && _einst.Gespraech && MikrofonBelegt.Andere() is { Count: > 0 } chat) text = $"{chat[0]} hat das Mikrofon · nur mit „Jarvis“";
        ModusPille.Visibility = text.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
        ModusText.Text = text;
    }

    static readonly string[] Tipps =
    {
        "Mit Strg + Alt + J hört Jarvis sofort zu, auch wenn das Fenster im Hintergrund ist.",
        "„Jarvis, diktiere“ tippt alles, was du sagst, in das Programm, das gerade offen ist.",
        "„Jarvis, Zockmodus“ startet mehrere Programme auf einmal. Eigene Befehle legst du links an.",
        "„Jarvis, erinnere mich morgen um 9 an die Besprechung“: Erinnerungen bleiben auch nach einem Neustart.",
        "„Jarvis, wechsle zu Chrome“ holt ein offenes Programm nach vorne.",
        "„Jarvis, wie viele Tage bis Weihnachten?“ und „5 Meilen in Kilometer“ gehen auch offline.",
        "„Jarvis, suche die Datei Rechnung“ findet Dateien in deinen Ordnern.",
        "Nach einer Antwort kannst du ein paar Sekunden ohne „Jarvis“ weiterreden.",
    };

    void TippWechseln() => TippText.Text = Tipps[++_tipp % Tipps.Length];

    /// <summary>Was gerade gesagt wird (noch nicht fertig).</summary>
    void Teil(string text)
    {
        TeilText.Text = text;
        var hoertZu = _diktat || DateTime.Now < _wartetBis || DateTime.Now < _gespraechBis;
        if (text.Length > 0 && _einst.Einblendung && FensterVerdeckt())
        {
            if (hoertZu) _blase.Zeigen(_diktat ? "Diktat" : "Ich höre …", text, "\uE720", 0);
            else if (_einst.ImmerZuhoeren && Verstehen.NachWachwort(text) is { } rest)
                _blase.Zeigen("Ich höre …", rest, "\uE720", 0); // "Jarvis" erkannt: sofort zeigen, dass er zuhört
        }
    }

    /// <summary>Ein fertig erkannter Satz vom Mikrofon.</summary>
    void Gehoert(string text)
    {
        TeilText.Text = "";
        if (_diktat)
        {
            Diktieren(text);
            return;
        }
        string befehl;
        var leise = false;
        if (DateTime.Now < _wartetBis)
        {
            befehl = Verstehen.NachWachwort(text) ?? text; // "Jarvis" darf trotzdem davor stehen
            _wartetBis = DateTime.MinValue;
        }
        else if (Verstehen.NachWachwort(text) is { } rest && (_einst.ImmerZuhoeren || DateTime.Now < _gespraechBis))
        {
            befehl = rest;
        }
        else if (DateTime.Now < _gespraechBis)
        {
            befehl = text;
            leise = true; // im Gespräch: was nichts bedeutet, war wohl nicht für Jarvis
        }
        else
        {
            _blase.Ausblenden();
            return; // nicht für Jarvis gemeint
        }
        _gespraechBis = DateTime.MinValue;
        if (befehl.Length == 0)
        {
            Zuhoeren();
            Sagen("Ja?");
            return;
        }
        Befehl(befehl, gesprochen: true, leise: leise);
        ZustandZeigen();
    }

    /// <summary>Den nächsten Satz als Befehl nehmen (Klick, Tastenkürzel, nur "Jarvis" gesagt).</summary>
    void Zuhoeren()
    {
        if (!_ohrBereit)
        {
            Melden("Die Spracherkennung ist noch nicht bereit. Tippen geht schon.", sprechen: false);
            NachVorne();
            Eingabe.Focus();
            return;
        }
        _wartetBis = DateTime.Now.AddSeconds(7);
        System.Media.SystemSounds.Asterisk.Play();
        if (_einst.Einblendung && FensterVerdeckt()) _blase.Zeigen("Ich höre …", "Sag deinen Befehl.", "\uE720", 0);
        ZustandZeigen();
    }

    void GespraechOeffnen()
    {
        _gespraechNachSprechen = false;
        if (!_einst.Gespraech || !_ohrBereit) return;
        if (_einst.Sprachchat && MikrofonBelegt.Andere().Count > 0) return; // Georg redet im Discord: nicht mithören
        _gespraechBis = DateTime.Now.AddSeconds(6);
        ZustandZeigen();
    }

    /// <summary>Führt einen Befehl aus, zeigt und sagt die Antwort und schreibt ihn in den Verlauf.</summary>
    public string Befehl(string text, bool gesprochen = false, bool leise = false)
    {
        var b = Verstehen.Lies(text);

        // Antwort auf eine Rückfrage ("Soll ich wirklich …?")
        if (_offen is not null && DateTime.Now < _offenBis)
        {
            var offen = _offen;
            _offen = null;
            if (b.Art == Art.Ja) return Ergebnis(text, _ausfuehren.Los(offen), gesprochen, b);
            if (b.Art == Art.Nein) return Ergebnis(text, "Okay, lasse ich.", gesprochen, b);
        }

        // Eigene Befehle ("Zockmodus")
        var makro = _speicher.MakroFuer(text);
        if (makro is not null) return MakroAusfuehren(makro, text, gesprochen);

        string antwort;
        switch (b.Art)
        {
            case Art.Ja:
                antwort = "Gerne. Was soll ich tun?";
                break;
            case Art.Nein:
                antwort = "Okay.";
                break;
            case Art.Wiederholen:
                if (_letzterBefehl is null) antwort = "Es gibt noch nichts zu wiederholen.";
                else return Befehl(_letzterBefehl, gesprochen);
                break;
            case Art.WasGesagt:
                antwort = _letzteAntwort.Length > 0 ? _letzteAntwort : "Ich habe noch nichts gesagt.";
                break;
            case Art.Diktat:
                DiktatStarten();
                antwort = "Diktat läuft. Sag „Diktat beenden“, wenn du fertig bist.";
                break;
            default:
                if (b.BrauchtJa)
                {
                    _offen = b;
                    _offenBis = DateTime.Now.AddSeconds(15);
                    antwort = b.Art switch
                    {
                        Art.Papierkorb => "Soll ich den Papierkorb wirklich endgültig leeren? Sag ja oder nein.",
                        Art.Abmelden => "Soll ich dich wirklich abmelden? Offene Programme gehen dabei zu. Sag ja oder nein.",
                        Art.NotizenLoeschen => b.Ziel == "einkauf" ? "Soll ich die ganze Einkaufsliste leeren? Sag ja oder nein." : "Soll ich alle Notizen löschen? Sag ja oder nein.",
                        _ => "Sicher? Sag ja oder nein.",
                    };
                    if (gesprochen) _wartetBis = DateTime.Now.AddSeconds(15);
                    break;
                }
                antwort = _ausfuehren.Los(b);
                if (leise && antwort == JarvisLite.App.Ausfuehren.Unverstanden)
                {
                    _blase.Ausblenden();
                    return ""; // im Gespräch etwas zu jemand anderem gesagt: still bleiben
                }
                break;
        }
        if (b.Art is not (Art.Wiederholen or Art.WasGesagt or Art.Ja or Art.Nein or Art.Unbekannt)) _letzterBefehl = text;
        return Ergebnis(text, antwort, gesprochen, b);
    }

    string Ergebnis(string text, string antwort, bool gesprochen, Befehl b)
    {
        DuText.Text = Gross(text);
        AntwortText.Text = antwort;
        _letzteAntwort = antwort;
        _verlauf.Insert(0, new Eintrag(DateTime.Now.ToString("HH:mm"), Gross(text), antwort));
        while (_verlauf.Count > 300) _verlauf.RemoveAt(_verlauf.Count - 1);
        VerlaufLeer.Visibility = Visibility.Collapsed;
        Protokoll.Info($"{(gesprochen ? "gesagt" : "getippt")}: {text} -> {b.Art} {b.Ziel} -> {antwort}");
        if (_einst.Einblendung && FensterVerdeckt()) _blase.Zeigen(Gross(text), antwort, "\uE73E", 5);
        Sagen(antwort);
        // Gespräch: nach der Antwort kurz weiterhören, außer am Ende eines Gesprächs
        if (gesprochen && b.Art is not (Art.Danke or Art.Nein or Art.Abbrechen or Art.Herunterfahren or Art.Neustart or Art.Energiesparen
                or Art.Abmelden or Art.Sperren or Art.BildschirmAus or Art.Diktat) && _offen is null)
        {
            if (_einst.Sprechen && _stimme.Da) _gespraechNachSprechen = true;
            else GespraechOeffnen();
        }
        return antwort;
    }

    string MakroAusfuehren(Makro m, string text, bool gesprochen)
    {
        var antworten = new List<string>();
        foreach (var schritt in m.Schritte.Where(s => s.Trim().Length > 0))
        {
            var b = Verstehen.Lies(schritt);
            if (b.BrauchtJa || b.Art is Art.Diktat) { antworten.Add($"„{schritt}“ übersprungen (braucht ein Ja)"); continue; }
            antworten.Add(_ausfuehren.Los(b));
        }
        Protokoll.Info($"Eigener Befehl {m.Name}: {string.Join(" | ", antworten)}");
        var antwort = $"{m.Name} läuft: {m.Schritte.Count(s => s.Trim().Length > 0)} Aktionen.";
        return Ergebnis(text, antwort, gesprochen, new Befehl(Art.Unbekannt, m.Name));
    }

    // ---------------------------------------------------------------- Diktat

    void DiktatStarten()
    {
        _diktat = true;
        _diktatSatzanfang = true;
        _diktatErster = true;
        ZustandZeigen();
        ModusZeigen();
        if (_einst.Einblendung) _blase.Zeigen("Diktat läuft", "Klick in das Textfeld, in das ich schreiben soll. Ende: „Diktat beenden“.", "\uE8D2", 6);
    }

    void Diktieren(string text)
    {
        if (Diktat.IstEnde(text))
        {
            _diktat = false;
            ZustandZeigen();
            ModusZeigen();
            Melden("Diktat beendet.");
            return;
        }
        var (stueck, satzanfang) = Diktat.Formatieren(text, _diktatSatzanfang, _diktatErster);
        if (stueck.Length == 0) return;
        if (Fenster.TippenInZiel(stueck))
        {
            _diktatSatzanfang = satzanfang;
            _diktatErster = false;
            if (_einst.Einblendung) _blase.Zeigen("Diktat", stueck.Trim(), "\uE8D2", 3);
        }
        else Melden("Ich weiß nicht, wohin ich schreiben soll. Klick in ein Textfeld.", sprechen: false);
    }

    // ---------------------------------------------------------------- Ausgabe

    void Sagen(string text)
    {
        if (_einst.Sprechen) _stimme.Sagen(text);
    }

    /// <summary>Von selbst: Timer abgelaufen, Datei gefunden, Erinnerung.</summary>
    void Melden(string text) => Melden(text, sprechen: true);

    void Melden(string text, bool sprechen)
    {
        AntwortText.Text = text;
        MeldungText.Text = text;
        Meldung.Visibility = Visibility.Visible;
        _meldungWeg.Stop();
        _meldungWeg.Start();
        if (_einst.Einblendung && FensterVerdeckt()) _blase.Zeigen("Jarvis", text, "\uEA8F", 6);
        if (sprechen) Sagen(text);
    }

    /// <summary>Sieht Georg das Hauptfenster gerade nicht (zu, minimiert oder ein anderes vorne)?</summary>
    bool FensterVerdeckt() => !IsVisible || WindowState == WindowState.Minimized || !IsActive;

    void TimerAnzeigen()
    {
        var timer = _ausfuehren.Timer;
        // nur ändern, was sich geändert hat: neue dazu, alte weg, sonst nur die Restzeit
        for (var i = _timerZeilen.Count - 1; i >= 0; i--)
            if (!timer.Contains(_timerZeilen[i].Info)) _timerZeilen.RemoveAt(i);
        for (var i = 0; i < timer.Count; i++)
        {
            if (i < _timerZeilen.Count && _timerZeilen[i].Info == timer[i]) continue;
            var vorhanden = _timerZeilen.FirstOrDefault(z => z.Info == timer[i]);
            if (vorhanden is not null) _timerZeilen.Move(_timerZeilen.IndexOf(vorhanden), i);
            else _timerZeilen.Insert(i, new TimerZeile(timer[i]));
        }
        foreach (var z in _timerZeilen) z.Aktualisieren();
        TimerBereich.Visibility = timer.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
    }

    void TimerLoeschen_Click(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement { DataContext: TimerZeile z }) _ausfuehren.Entfernen(z.Info);
    }

    void PegelZeigen(double wert)
    {
        if (_blase.IsVisible) _blase.Pegel(wert);
        if (MikroKnopf.Template?.FindName("PegelRing", MikroKnopf) is not Ellipse ring) return;
        var skala = 1.0 + Math.Min(0.18, wert * 0.5);
        if (ring.RenderTransform is ScaleTransform s)
        {
            s.ScaleX = skala;
            s.ScaleY = skala;
        }
        var hoertZu = _diktat || DateTime.Now < _wartetBis || DateTime.Now < _gespraechBis;
        ring.Opacity = hoertZu ? 0.9 : 0.25 + Math.Min(0.6, wert);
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
        if (_diktat && Diktat.IstEnde(text)) { Diktieren(text); return; }
        Befehl(text);
    }

    void Schnell_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string text }) Befehl(text);
    }

    void SchalterZeigen()
    {
        SchalterZuhoeren.IsChecked = _einst.ImmerZuhoeren;
        SchalterGespraech.IsChecked = _einst.Gespraech;
        SchalterSprechen.IsChecked = _einst.Sprechen;
        SchalterAutostart.IsChecked = _einst.Autostart;
        SchalterHintergrund.IsChecked = _einst.Hintergrund;
        SchalterEinblendung.IsChecked = _einst.Einblendung;
        SchalterSprachchat.IsChecked = _einst.Sprachchat;
    }

    void Schalter_Click(object sender, RoutedEventArgs e)
    {
        _einst.ImmerZuhoeren = SchalterZuhoeren.IsChecked == true;
        _einst.Gespraech = SchalterGespraech.IsChecked == true;
        _einst.Sprechen = SchalterSprechen.IsChecked == true;
        _einst.Hintergrund = SchalterHintergrund.IsChecked == true;
        _einst.Einblendung = SchalterEinblendung.IsChecked == true;
        _einst.Sprachchat = SchalterSprachchat.IsChecked == true;
        if (_einst.Autostart != (SchalterAutostart.IsChecked == true))
        {
            _einst.Autostart = SchalterAutostart.IsChecked == true;
            Einstellungen.AutostartSetzen(_einst.Autostart);
        }
        if (!_einst.Einblendung) _blase.Ausblenden();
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
        StimmeKnopf.Content = _einst.Sprechen ? "\uE767" : "\uE74F";
        StimmeKnopf.ToolTip = _einst.Sprechen ? "Antworten sprechen: an" : "Antworten sprechen: aus";
    }

    void Minimieren_Click(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;

    void Schliessen_Click(object sender, RoutedEventArgs e) => Close();

    /// <summary>Das X: im Hintergrund weiterlaufen (Infobereich), sonst wirklich beenden.</summary>
    void Schliesst(object? sender, CancelEventArgs e)
    {
        if (_beenden || !_einst.Hintergrund) return;
        e.Cancel = true;
        Hide();
        if (!_einst.HintergrundGezeigt)
        {
            _einst.HintergrundGezeigt = true;
            _einst.Speichern();
            _tray?.Hinweis("Jarvis Lite läuft weiter", "Ich höre weiter zu. Klick auf das Symbol hier unten, um mich zu öffnen. Beenden über Rechtsklick.");
        }
    }

    /// <summary>Beim Abmelden von Windows und am Ende des Selbsttests: das Fenster darf wirklich zugehen.</summary>
    public void SchliessenErlauben() => _beenden = true;

    void Beenden()
    {
        _beenden = true;
        Close();
        Application.Current.Shutdown();
    }

    void NachVorne()
    {
        Show();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
        _blase.Ausblenden();
    }

    void Navi_Checked(object sender, RoutedEventArgs e)
    {
        if (SeiteStart is null) return; // noch beim Aufbau
        var seiten = new (RadioButton Knopf, FrameworkElement Seite)[]
        {
            (NaviStart, SeiteStart), (NaviBefehle, SeiteBefehle), (NaviMakros, SeiteMakros), (NaviNotizen, SeiteNotizen),
            (NaviSystem, SeiteSystem), (NaviProgramme, SeiteProgramme), (NaviVerlauf, SeiteVerlauf), (NaviEinstellungen, SeiteEinstellungen),
        };
        foreach (var (knopf, seite) in seiten) seite.Visibility = knopf.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        if (NaviEinstellungen.IsChecked == true) StimmenZeigen();
        if (NaviSystem.IsChecked == true)
        {
            SystemZeigen();
            _systemUhr.Start();
        }
        else _systemUhr.Stop();
    }

    /// <summary>Für den Selbsttest: eine Seite zeigen.</summary>
    public void Seite(string name)
    {
        var knopf = name switch
        {
            "befehle" => NaviBefehle, "makros" => NaviMakros, "notizen" => NaviNotizen, "system" => NaviSystem,
            "programme" => NaviProgramme, "verlauf" => NaviVerlauf, "einstellungen" => NaviEinstellungen, _ => NaviStart,
        };
        knopf.IsChecked = true;
    }

    /// <summary>Für den Selbsttest: die Einblendung zeigen.</summary>
    public Window Einblendung(string oben, string unten)
    {
        _blase.Zeigen(oben, unten, "\uE720", 0);
        return _blase;
    }

    // ---------------------------------------------------------------- Befehle-Seite

    static readonly (string Titel, string Zeichen, string[] Saetze)[] Beispiele =
    {
        ("Programme und Fenster", "\uE71D", new[] { "Öffne Spotify", "Schließe Chrome", "Wechsle zu Discord", "Fenster nach links", "Welche Programme sind offen?" }),
        ("Ordner, Dateien, Web", "\uE8B7", new[] { "Öffne Downloads", "Suche die Datei Rechnung", "Öffne den letzten Download", "Spiel Lofi auf YouTube", "Suche auf Amazon nach Kopfhörer" }),
        ("Zeit und Erinnerungen", "\uE916", new[] { "Timer 5 Minuten", "Erinnere mich um 15 Uhr an den Zahnarzt", "Weck mich morgen um 7", "Starte die Stoppuhr", "Pomodoro" }),
        ("Notizen und Text", "\uE70B", new[] { "Notiere: Reifen wechseln", "Setz Milch auf die Einkaufsliste", "Lies die Einkaufsliste vor", "Diktiere", "Was ist in der Zwischenablage?" }),
        ("Rechnen und Wissen", "\uE8EF", new[] { "Was ist 12 mal 8?", "5 Meilen in Kilometer", "Wie viele Tage bis Weihnachten?", "Welcher Wochentag ist der 24.12.?", "Wirf eine Münze" }),
        ("Ton und Bildschirm", "\uE767", new[] { "Lautstärke auf 30", "Nächstes Lied", "Helligkeit auf 70", "Dunkelmodus an", "Bildschirm aus" }),
        ("PC und System", "\uE7F8", new[] { "Wie viel Akku habe ich?", "Wie viel Speicher ist frei?", "Wie hoch ist die CPU-Auslastung?", "Leere den Papierkorb", "Sperr den PC" }),
        ("Gespräch", "\uE8F2", new[] { "Was kannst du?", "Nochmal", "Was hast du gesagt?", "Erzähl mir einen Witz", "Abbrechen" }),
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
                var knopf = new Button
                {
                    Content = new TextBlock { Text = "„" + satz + "“", TextTrimming = TextTrimming.CharacterEllipsis },
                    Tag = satz, Style = (Style)FindResource("KnopfRahmen"), HorizontalContentAlignment = HorizontalAlignment.Left,
                    Margin = new Thickness(0, 0, 0, 6), MinHeight = 38, FontWeight = FontWeights.Normal, ToolTip = satz,
                };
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

    // ---------------------------------------------------------------- Eigene Befehle

    Makro? _makro;

    void MakrosZeigen(Makro? waehlen)
    {
        MakroListe.ItemsSource = null;
        MakroListe.ItemsSource = _speicher.Makros;
        MakroListe.SelectedItem = waehlen;
        MakroEditor(waehlen);
    }

    void MakroEditor(Makro? m)
    {
        _makro = m;
        MakroName.Text = m?.Name ?? "";
        MakroAusloeser.Text = m is null ? "" : string.Join(", ", m.Ausloeser);
        MakroSchritte.Text = m is null ? "öffne discord\nöffne steam\nlautstärke auf 60" : string.Join("\n", m.Schritte);
    }

    void MakroListe_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (MakroListe.SelectedItem is Makro m) MakroEditor(m);
    }

    void MakroNeu_Click(object sender, RoutedEventArgs e)
    {
        MakroListe.SelectedItem = null;
        MakroEditor(null);
        MakroName.Focus();
    }

    void MakroSpeichern_Click(object sender, RoutedEventArgs e)
    {
        var name = MakroName.Text.Trim();
        var schritte = MakroSchritte.Text.Split('\n').Select(s => s.Trim()).Where(s => s.Length > 0).ToList();
        if (name.Length == 0 || schritte.Count == 0)
        {
            Melden("Gib dem Befehl einen Namen und mindestens eine Aktion.", sprechen: false);
            return;
        }
        var ausloeser = MakroAusloeser.Text.Split(',').Select(s => s.Trim().ToLowerInvariant()).Where(s => s.Length > 0).ToList();
        var neu = new Makro(name, ausloeser, schritte);
        var alt = _makro is null ? -1 : _speicher.Makros.IndexOf(_makro);
        if (alt >= 0) _speicher.Makros[alt] = neu;
        else _speicher.Makros.Add(neu);
        _speicher.MakrosSpeichern();
        MakrosZeigen(neu);
        MakroEditor(neu);
        Melden($"Gespeichert. Sag „Jarvis, {name}“.", sprechen: false);
    }

    void MakroTesten_Click(object sender, RoutedEventArgs e)
    {
        var schritte = MakroSchritte.Text.Split('\n').Select(s => s.Trim()).Where(s => s.Length > 0).ToList();
        if (schritte.Count == 0) return;
        MakroAusfuehren(new Makro(MakroName.Text.Trim().Length > 0 ? MakroName.Text.Trim() : "Test", new(), schritte), MakroName.Text, gesprochen: false);
    }

    void MakroLoeschen_Click(object sender, RoutedEventArgs e)
    {
        if (_makro is null) return;
        _speicher.Makros.Remove(_makro);
        _speicher.MakrosSpeichern();
        MakrosZeigen(_speicher.Makros.FirstOrDefault());
        Melden("Gelöscht.", sprechen: false);
    }

    // ---------------------------------------------------------------- Notizen

    void NotizenZeigen()
    {
        var notizen = _speicher.Notizen.Where(n => n.Liste == "Notizen").OrderByDescending(n => n.Wann).ToList();
        var einkauf = _speicher.Notizen.Where(n => n.Liste == "Einkaufsliste").OrderBy(n => n.Wann).ToList();
        NotizenListe.ItemsSource = notizen;
        EinkaufListe.ItemsSource = einkauf;
        NotizenLeer.Visibility = notizen.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        EinkaufLeer.Visibility = einkauf.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    void NotizEingabe_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Enter || NotizEingabe.Text.Trim().Length == 0) return;
        _ausfuehren.Los(new Befehl(Art.Notiz, "notizen", Text: NotizEingabe.Text.Trim()));
        NotizEingabe.Clear();
    }

    void EinkaufEingabe_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Enter || EinkaufEingabe.Text.Trim().Length == 0) return;
        _ausfuehren.Los(new Befehl(Art.Notiz, "einkauf", Text: EinkaufEingabe.Text.Trim()));
        EinkaufEingabe.Clear();
    }

    void NotizLoeschen_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { DataContext: Notiz n }) return;
        _speicher.Notizen.Remove(n);
        _speicher.NotizenSpeichern();
        NotizenZeigen();
    }

    void ListeLeeren_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: string liste }) return;
        if (MessageBox.Show(this, liste == "Notizen" ? "Alle Notizen löschen?" : "Die Einkaufsliste leeren?", "Jarvis Lite",
                MessageBoxButton.YesNo, MessageBoxImage.Question) != MessageBoxResult.Yes) return;
        _speicher.Notizen.RemoveAll(n => n.Liste == liste);
        _speicher.NotizenSpeichern();
        NotizenZeigen();
    }

    // ---------------------------------------------------------------- System

    void SystemZeigen()
    {
        try
        {
            var cpu = SystemInfo.Prozessor();
            CpuText.Text = $"{cpu} %";
            CpuBalken.Value = cpu;
            var ram = SystemInfo.Arbeitsspeicher();
            RamText.Text = $"{ram.Prozent} %";
            RamBalken.Value = ram.Prozent;
            RamInfo.Text = $"{JarvisLite.Antworten.Groesse((long)(ram.Gesamt - ram.Frei))} von {JarvisLite.Antworten.Groesse((long)ram.Gesamt)} belegt";
            var akku = SystemInfo.Akku();
            AkkuText.Text = akku.Da ? $"{akku.Prozent} %" : "Netzteil";
            AkkuBalken.Value = akku.Da ? akku.Prozent : 100;
            AkkuInfo.Text = !akku.Da ? "Kein Akku, der PC hängt am Strom." : akku.Laedt ? "Lädt" : akku.Minuten > 0 ? $"Noch etwa {JarvisLite.Antworten.Dauer(akku.Minuten * 60)}" : "Im Akkubetrieb";
            Laufwerke.ItemsSource = SystemInfo.Laufwerke().Select(d =>
            {
                var belegt = d.TotalSize - d.AvailableFreeSpace;
                var name = d.VolumeLabel.Length > 0 ? $"{d.Name.TrimEnd('\\')} {d.VolumeLabel}" : d.Name.TrimEnd('\\');
                return new Platte(name, $"{JarvisLite.Antworten.Groesse(d.AvailableFreeSpace)} frei von {JarvisLite.Antworten.Groesse(d.TotalSize)}", 100.0 * belegt / d.TotalSize);
            }).ToList();
            LaufzeitText.Text = JarvisLite.Antworten.Laufzeit(SystemInfo.Laufzeit);
            var ip = SystemInfo.Ip();
            IpText.Text = ip.Length > 0 ? ip : "nicht verbunden";
            RechnerText.Text = $"{Environment.MachineName} · Windows {Environment.OSVersion.Version.Build}";
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("System-Seite", ex);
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
            Directory.CreateDirectory(Protokoll.Ordner);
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
            if (_diktat) Diktieren("diktat beenden");
            else Zuhoeren();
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
        _systemUhr.Stop();
        _tray?.Dispose();
        _blase.Close();
        _ohr.Dispose();
        _stimme.Dispose();
    }
}
