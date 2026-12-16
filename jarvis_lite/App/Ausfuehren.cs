using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using NAudio.CoreAudioApi;

namespace JarvisLite.App;

/// <summary>Ein Timer oder eine Erinnerung, für die Anzeige. Id zum Löschen.</summary>
public sealed record LaufenderTimer(int Id, DateTime Ende, string Text, string Art)
{
    public string Rest
    {
        get
        {
            var rest = Ende - DateTime.Now;
            if (rest < TimeSpan.Zero) rest = TimeSpan.Zero;
            if (Art != "Timer") return Zeitpunkt.Beschreiben(Ende, DateTime.Now);
            return rest.TotalHours >= 1 ? rest.ToString(@"h\:mm\:ss") : rest.ToString(@"m\:ss");
        }
    }

    public string Zeile => Text.Length > 0 ? $"{Art}: {Text}" : Art;
}

/// <summary>Führt einen Befehl am PC aus und sagt, was passiert ist. Was länger dauert (Dateisuche, Helligkeit),
/// läuft im Hintergrund und meldet sich über "melden".</summary>
public sealed class Ausfuehren
{
    readonly Action<string> _melden;
    readonly Speicher _speicher;
    readonly List<(LaufenderTimer Info, DispatcherTimer Uhr)> _timer = new();
    readonly DispatcherTimer _erinnerungsUhr = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly Stopwatch _stoppuhr = new();
    bool _herunterfahren;
    int _witz;
    int _naechsteId = 1;

    /// <param name="melden">Sagt und zeigt etwas von selbst an (Timer abgelaufen, Datei gefunden).</param>
    public Ausfuehren(Action<string> melden, Speicher speicher)
    {
        _melden = melden;
        _speicher = speicher;
        _erinnerungsUhr.Tick += (_, _) => ErinnerungenPruefen();
        _erinnerungsUhr.Start();
        VerpassteMelden();
    }

    public event Action? TimerGeaendert;
    public event Action? NotizenGeaendert;

    public bool StoppuhrLaeuft => _stoppuhr.IsRunning;
    public TimeSpan StoppuhrZeit => _stoppuhr.Elapsed;

    /// <summary>Timer und Erinnerungen, die als Nächstes kommen.</summary>
    public IReadOnlyList<LaufenderTimer> Timer =>
        _timer.Select(t => t.Info)
            .Concat(_speicher.Erinnerungen.Select((e, i) => new LaufenderTimer(-1 - i, e.Wann, e.Text, e.Wecker ? "Wecker" : "Erinnerung")))
            .OrderBy(t => t.Ende).ToList();

    public string Los(Befehl b)
    {
        try
        {
            return Tun(b);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler($"Befehl {b}", ex);
            return "Das hat leider nicht geklappt.";
        }
    }

    string Tun(Befehl b)
    {
        switch (b.Art)
        {
            // ------------------------------------------------ Programme, Ordner, Web
            case Art.Oeffnen:
            {
                var name = Programme.Oeffnen(b.Ziel);
                return name is null ? $"Ein Programm namens {Gross(b.Ziel)} finde ich nicht. Unter Programme siehst du alle." : $"{name} wird geöffnet.";
            }
            case Art.Schliessen:
            {
                var anzahl = Programme.Schliessen(b.Ziel, out var name);
                if (anzahl == -1) return "Die Explorer-Fenster sind zu.";
                return anzahl == 0 ? $"{name} läuft gerade nicht." : $"{name} wird geschlossen.";
            }
            case Art.Wechseln:
            {
                var name = Fenster.Wechseln(b.Ziel);
                if (name is not null) return $"{name}.";
                var geoeffnet = Programme.Oeffnen(b.Ziel);
                return geoeffnet is null ? $"{Gross(b.Ziel)} läuft nicht, und ich finde es auch nicht." : $"{geoeffnet} lief nicht, ich öffne es.";
            }
            case Art.OffeneProgramme:
            {
                var offen = Fenster.OffeneProgramme();
                return offen.Count == 0 ? "Gerade ist kein Programm offen." : $"Offen sind: {Aufzaehlen(offen.Take(10).ToList())}.";
            }
            case Art.Webseite:
                Programme.Starten(b.Ziel);
                return $"{new Uri(b.Ziel).Host.Replace("www.", "")} wird geöffnet.";
            case Art.Ordner:
                Process.Start(new ProcessStartInfo("explorer.exe", OrdnerPfad(b.Ziel)) { UseShellExecute = false });
                return $"{OrdnerName(b.Ziel)} ist offen.";
            case Art.Einstellungen:
                Programme.Starten(b.Ziel);
                return "Die Einstellungen sind offen.";
            case Art.Suche:
                Programme.Starten(SuchAdresse(b.Text, b.Ziel));
                return b.Text.Length > 0 ? $"Ich suche auf {Gross(b.Text)} nach {b.Ziel}." : $"Ich suche nach {b.Ziel}.";
            case Art.YouTube:
                Programme.Starten("https://www.youtube.com/results?search_query=" + Uri.EscapeDataString(b.Ziel));
                return $"YouTube sucht {b.Ziel}.";
            case Art.Wetter:
                Programme.Starten("https://www.google.com/search?q=" + Uri.EscapeDataString(("wetter " + b.Text + " " + b.Ziel).Trim()));
                return b.Ziel.Length > 0 ? $"Das Wetter für {Gross(b.Ziel)} steht im Browser." : "Das Wetter steht im Browser.";
            case Art.Uebersetzen:
                Programme.Starten($"https://translate.google.com/?sl=auto&tl={b.Ziel}&text={Uri.EscapeDataString(b.Text)}&op=translate");
                return "Die Übersetzung ist im Browser offen.";
            case Art.DateiSuchen:
                Task.Run(() => DateiSuchen(b.Ziel));
                return $"Ich suche die Datei {b.Ziel} …";
            case Art.LetzterDownload:
            {
                var datei = Dateien.LetzterDownload();
                if (datei is null) return "In Downloads liegt nichts.";
                Programme.Starten(datei);
                return $"Ich öffne {Path.GetFileName(datei)}.";
            }

            // ------------------------------------------------ Ton
            case Art.Lauter:
            case Art.Leiser:
            case Art.Lautstaerke:
            case Art.Stumm:
            case Art.TonAn:
                return Ton(b);
            case Art.Medien:
                Taste(b.Ziel switch { "naechstes" => 0xB0, "vorheriges" => 0xB1, _ => 0xB3 });
                return b.Ziel switch { "naechstes" => "Nächster Titel.", "vorheriges" => "Voriger Titel.", "pause" => "Pause.", _ => "Weiter geht's." };

            // ------------------------------------------------ Zeit
            case Art.Zeit:
                return Antworten.Zeit(DateTime.Now);
            case Art.Datum:
                return Antworten.Datum(DateTime.Now);
            case Art.Timer:
                return TimerStellen(b.Zahl, b.Text, "Timer");
            case Art.Pomodoro:
                TimerStellen(25 * 60, "Fokuszeit", "Timer", danach: () => TimerStellen(5 * 60, "Pause", "Timer"));
                return "Pomodoro läuft: 25 Minuten Fokus, danach 5 Minuten Pause. Ich sage Bescheid.";
            case Art.Erinnerung:
            case Art.Wecker:
            {
                var wann = DateTime.ParseExact(b.Ziel, "yyyy-MM-ddTHH:mm", CultureInfo.InvariantCulture);
                _speicher.Erinnerungen.Add(new Erinnerung(wann, b.Text, b.Art == Art.Wecker));
                _speicher.ErinnerungenSpeichern();
                TimerGeaendert?.Invoke();
                var wannText = Zeitpunkt.Beschreiben(wann, DateTime.Now);
                if (b.Art == Art.Wecker) return $"Wecker gestellt für {wannText}. Lass den PC dafür an.";
                return b.Text.Length > 0 ? $"Ich erinnere dich {wannText} an {b.Text}." : $"Ich erinnere dich {wannText}.";
            }
            case Art.StoppuhrStart:
                _stoppuhr.Restart();
                return "Stoppuhr läuft.";
            case Art.StoppuhrStopp:
            {
                if (!_stoppuhr.IsRunning && _stoppuhr.Elapsed == TimeSpan.Zero) return "Die Stoppuhr läuft gerade nicht.";
                var laeuft = _stoppuhr.IsRunning;
                _stoppuhr.Stop();
                var zeit = _stoppuhr.Elapsed;
                var text = zeit.TotalMinutes >= 1 ? Antworten.Dauer((int)zeit.TotalSeconds) : $"{zeit.TotalSeconds.ToString("0.0", CultureInfo.GetCultureInfo("de-DE"))} Sekunden";
                return laeuft ? $"Gestoppt: {text}." : $"Die Stoppuhr steht bei {text}.";
            }
            case Art.TageBis:
                return Antworten.TageBis(DateTime.ParseExact(b.Ziel, "yyyy-MM-dd", CultureInfo.InvariantCulture), DateTime.Now, b.Text);
            case Art.Wochentag:
                return Antworten.Wochentag(DateTime.ParseExact(b.Ziel, "yyyy-MM-dd", CultureInfo.InvariantCulture));

            // ------------------------------------------------ Rechnen, Zufall
            case Art.Rechnen:
            {
                var wert = Rechnen.Werte(b.Ziel);
                return wert is null ? "Das kann ich nicht ausrechnen." : $"Das ergibt {Rechnen.Sprechbar(wert.Value)}.";
            }
            case Art.Umrechnen:
                return b.Ziel;
            case Art.Muenze:
                return Random.Shared.Next(2) == 0 ? "Kopf." : "Zahl.";
            case Art.Wuerfel:
            {
                var wuerfe = Enumerable.Range(0, Math.Max(1, b.Zahl)).Select(_ => Random.Shared.Next(1, 7)).ToList();
                return wuerfe.Count == 1 ? $"Eine {wuerfe[0]}." : $"{string.Join(", ", wuerfe)}. Zusammen {wuerfe.Sum()}.";
            }
            case Art.Zufallszahl:
            {
                var teile = b.Ziel.Split('-');
                var von = int.Parse(teile[0]);
                var bis = int.Parse(teile[1]);
                if (von > bis) (von, bis) = (bis, von);
                return $"{Random.Shared.Next(von, bis + 1)}.";
            }

            // ------------------------------------------------ Fenster
            case Art.FensterLinks:
                return Fenster.Andocken(links: true) ? "Links angedockt." : "Ich finde kein Fenster dafür.";
            case Art.FensterRechts:
                return Fenster.Andocken(links: false) ? "Rechts angedockt." : "Ich finde kein Fenster dafür.";
            case Art.Maximieren:
                return Fenster.Maximieren() ? "Maximiert." : "Ich finde kein Fenster dafür.";
            case Art.Minimieren:
                return Fenster.Minimieren() ? "Minimiert." : "Ich finde kein Fenster dafür.";
            case Art.FensterSchliessen:
                return Fenster.Schliessen() ? "Fenster geschlossen." : "Ich finde kein Fenster dafür.";
            case Art.Desktop:
                Fenster.Tasten(0x5B, 0x44); // Windows + D
                return "Da ist der Desktop.";

            // ------------------------------------------------ PC
            case Art.Screenshot:
                return Bildschirmfoto();
            case Art.Ausschnitt:
                Programme.Starten("ms-screenclip:");
                return "Zieh einen Rahmen um den Ausschnitt.";
            case Art.Sperren:
                LockWorkStation();
                return "Gesperrt.";
            case Art.BildschirmAus:
                Task.Run(async () =>
                {
                    await Task.Delay(1500);
                    PostMessage(new IntPtr(0xFFFF), 0x0112, new IntPtr(0xF170), new IntPtr(2)); // SC_MONITORPOWER: aus
                });
                return "Bildschirm geht aus. Maus bewegen weckt ihn.";
            case Art.Herunterfahren:
                Process.Start(new ProcessStartInfo("shutdown.exe", "/s /t 20 /c \"Jarvis Lite fährt den PC herunter. Abbrechen: Jarvis, abbrechen.\"") { CreateNoWindow = true, UseShellExecute = false });
                _herunterfahren = true;
                return "Ich fahre den PC in 20 Sekunden herunter. Sag „Abbrechen“, wenn nicht.";
            case Art.Neustart:
                Process.Start(new ProcessStartInfo("shutdown.exe", "/r /t 20 /c \"Jarvis Lite startet den PC neu. Abbrechen: Jarvis, abbrechen.\"") { CreateNoWindow = true, UseShellExecute = false });
                _herunterfahren = true;
                return "Ich starte den PC in 20 Sekunden neu. Sag „Abbrechen“, wenn nicht.";
            case Art.Energiesparen:
                Task.Run(async () =>
                {
                    await Task.Delay(2500); // erst die Antwort sagen
                    SetSuspendState(false, false, false);
                });
                return "Gute Nacht.";
            case Art.Abmelden:
                Task.Run(async () =>
                {
                    await Task.Delay(2000);
                    ExitWindowsEx(0, 0);
                });
                return "Ich melde dich ab. Bis gleich.";
            case Art.Papierkorb:
                return PapierkorbLeeren();
            case Art.Helligkeit:
                Task.Run(() => Helligkeit(b.Ziel, b.Zahl));
                return b.Ziel switch { "heller" => "Heller.", "dunkler" => "Dunkler.", _ => $"Helligkeit {b.Zahl} Prozent." };
            case Art.Dunkelmodus:
                return Farbmodus(dunkel: true);
            case Art.Hellmodus:
                return Farbmodus(dunkel: false);
            case Art.Akku:
            {
                var a = SystemInfo.Akku();
                if (!a.Da) return "Dieser PC hat keinen Akku. Er hängt am Strom.";
                var rest = a.Minuten > 0 ? $", das reicht noch etwa {Antworten.Dauer(a.Minuten * 60)}" : "";
                return a.Laedt ? $"Der Akku hat {a.Prozent} Prozent und lädt." : $"Der Akku hat {a.Prozent} Prozent{rest}.";
            }
            case Art.Speicherplatz:
            {
                var laufwerke = SystemInfo.Laufwerke();
                if (laufwerke.Count == 0) return "Ich finde keine Festplatte.";
                return string.Join(" ", laufwerke.Take(4).Select(d =>
                    $"{d.Name.TrimEnd('\\')} hat noch {Antworten.Groesse(d.AvailableFreeSpace)} frei von {Antworten.Groesse(d.TotalSize)}."));
            }
            case Art.Auslastung:
            {
                var cpu = SystemInfo.Prozessor();
                var ram = SystemInfo.Arbeitsspeicher();
                return $"Der Prozessor ist zu {cpu} Prozent ausgelastet, der Arbeitsspeicher zu {ram.Prozent} Prozent. Frei sind {Antworten.Groesse((long)ram.Frei)}.";
            }
            case Art.Laufzeit:
                return $"Der PC läuft seit {Antworten.Laufzeit(SystemInfo.Laufzeit)}.";
            case Art.IpAdresse:
            {
                var ip = SystemInfo.Ip();
                return ip.Length == 0 ? "Ich finde gerade keine Verbindung ins Netz." : $"Deine IP-Adresse im Heimnetz ist {ip}.";
            }

            // ------------------------------------------------ Text
            case Art.Notiz:
            {
                var liste = Speicher.ListenName(b.Ziel);
                _speicher.Notizen.Add(new Notiz(liste, Gross(b.Text), DateTime.Now));
                _speicher.NotizenSpeichern();
                NotizenGeaendert?.Invoke();
                return liste == "Einkaufsliste" ? $"{Gross(b.Text)} steht auf der Einkaufsliste." : $"Notiert: {Gross(b.Text)}.";
            }
            case Art.NotizenLesen:
            {
                var liste = Speicher.ListenName(b.Ziel);
                var eintraege = _speicher.Notizen.Where(n => n.Liste == liste).Select(n => n.Text).ToList();
                if (eintraege.Count == 0) return liste == "Einkaufsliste" ? "Die Einkaufsliste ist leer." : "Du hast keine Notizen.";
                return liste == "Einkaufsliste" ? $"Auf der Einkaufsliste: {Aufzaehlen(eintraege)}." : $"Deine Notizen: {string.Join(". ", eintraege)}.";
            }
            case Art.NotizenLoeschen:
            {
                var liste = Speicher.ListenName(b.Ziel);
                var anzahl = _speicher.Notizen.RemoveAll(n => n.Liste == liste);
                _speicher.NotizenSpeichern();
                NotizenGeaendert?.Invoke();
                return anzahl == 0 ? "Da war nichts zu löschen." : liste == "Einkaufsliste" ? "Die Einkaufsliste ist leer." : $"{anzahl} Notizen gelöscht.";
            }
            case Art.Zwischenablage:
            {
                if (Clipboard.ContainsText())
                {
                    var text = Clipboard.GetText().Trim();
                    if (text.Length == 0) return "Die Zwischenablage ist leer.";
                    return text.Length > 300 ? $"In der Zwischenablage steht: {text[..300]} … und noch mehr." : $"In der Zwischenablage steht: {text}";
                }
                if (Clipboard.ContainsImage()) return "In der Zwischenablage ist ein Bild.";
                if (Clipboard.ContainsFileDropList()) return $"In der Zwischenablage sind {Clipboard.GetFileDropList().Count} Dateien.";
                return "Die Zwischenablage ist leer.";
            }
            case Art.Tippen:
                return Fenster.TippenInZiel(b.Text) ? "Getippt." : "Ich weiß nicht, wohin ich tippen soll. Klick zuerst in ein Textfeld.";

            // ------------------------------------------------ Gespräch
            case Art.Abbrechen:
                return Abbrechen();
            case Art.Hilfe:
                return Antworten.Hilfe;
            case Art.Hallo:
                return DateTime.Now.Hour switch { < 11 => "Guten Morgen! Was kann ich tun?", < 18 => "Hallo! Was kann ich tun?", _ => "Guten Abend! Was kann ich tun?" };
            case Art.Danke:
                return "Gern geschehen.";
            case Art.WerBistDu:
                return "Ich bin Jarvis Lite, dein Assistent. Ich laufe komplett auf diesem PC, ohne Internet.";
            case Art.Witz:
                return Antworten.Witze[_witz++ % Antworten.Witze.Length];
            default:
                // Nur ein Name ("Jarvis, Spotify"): ist es ein Programm, wird es geöffnet
                if (b.Ziel.Length > 0 && b.Ziel.Split(' ').Length <= 3)
                {
                    var p = AppSuche.Bester(b.Ziel, Programme.Liste, x => x.Name, mindestens: 86);
                    if (p is not null)
                    {
                        Programme.Starten(p);
                        return $"{p.Name} wird geöffnet.";
                    }
                }
                return Unverstanden;
        }
    }

    public const string Unverstanden = "Das habe ich nicht verstanden. Sag zum Beispiel: Öffne Spotify.";

    static string Gross(string s) => s.Length == 0 ? s : char.ToUpper(s[0]) + s[1..];

    static string Aufzaehlen(IList<string> teile) =>
        teile.Count <= 1 ? string.Join("", teile) : string.Join(", ", teile.Take(teile.Count - 1)) + " und " + teile[^1];

    static string SuchAdresse(string seite, string was)
    {
        var q = Uri.EscapeDataString(was);
        return seite switch
        {
            "amazon" => "https://www.amazon.de/s?k=" + q,
            "wikipedia" => "https://de.wikipedia.org/w/index.php?search=" + q,
            "ebay" => "https://www.ebay.de/sch/i.html?_nkw=" + q,
            "maps" => "https://www.google.com/maps/search/" + q,
            "kleinanzeigen" => "https://www.kleinanzeigen.de/s-" + q + "/k0",
            _ => "https://www.google.com/search?q=" + q,
        };
    }

    // ---------------------------------------------------------------- Dateien

    void DateiSuchen(string name)
    {
        string antwort;
        try
        {
            var treffer = Dateien.Suchen(name);
            if (treffer.Count == 0) antwort = $"Eine Datei namens {name} finde ich nicht in deinen Ordnern.";
            else
            {
                var (pfad, _) = treffer[0];
                Programme.Starten(pfad);
                antwort = $"Ich öffne {Path.GetFileName(pfad)} aus {Dateien.Ort(pfad)}.";
                if (treffer.Count > 1) Protokoll.Info("Weitere Treffer: " + string.Join(", ", treffer.Skip(1).Select(t => t.Pfad)));
            }
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Datei suchen", ex);
            antwort = "Die Suche ging nicht.";
        }
        Application.Current?.Dispatcher.BeginInvoke(() => _melden(antwort));
    }

    // ---------------------------------------------------------------- Ton

    static string Ton(Befehl b)
    {
        MMDeviceEnumerator? alle = null;
        MMDevice? geraet = null;
        try
        {
            alle = new MMDeviceEnumerator();
            geraet = alle.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            var v = geraet.AudioEndpointVolume;
            switch (b.Art)
            {
                case Art.Stumm:
                    v.Mute = true;
                    return "Ton aus.";
                case Art.TonAn:
                    v.Mute = false;
                    return "Ton ist wieder an.";
                case Art.Lautstaerke:
                    v.Mute = false;
                    v.MasterVolumeLevelScalar = Math.Clamp(b.Zahl / 100f, 0f, 1f);
                    return $"Lautstärke {b.Zahl} Prozent.";
                default:
                    var schritt = 0.05f * Math.Max(1, b.Zahl);
                    var neu = Math.Clamp(v.MasterVolumeLevelScalar + (b.Art == Art.Lauter ? schritt : -schritt), 0f, 1f);
                    v.Mute = false;
                    v.MasterVolumeLevelScalar = neu;
                    return $"{(b.Art == Art.Lauter ? "Lauter" : "Leiser")}, jetzt {Math.Round(neu * 100)} Prozent.";
            }
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Lautstärke", ex);
            // Ohne Lautsprecher-Schnittstelle: die Lautstärketasten drücken
            if (b.Art is Art.Lauter or Art.Leiser)
            {
                for (var i = 0; i < Math.Max(1, b.Zahl) * 2; i++) Taste(b.Art == Art.Lauter ? (byte)0xAF : (byte)0xAE);
                return b.Art == Art.Lauter ? "Lauter." : "Leiser.";
            }
            if (b.Art is Art.Stumm or Art.TonAn)
            {
                Taste(0xAD);
                return b.Art == Art.Stumm ? "Ton aus." : "Ton ist wieder an.";
            }
            return "Ich finde keinen Lautsprecher.";
        }
        finally
        {
            geraet?.Dispose();
            alle?.Dispose();
        }
    }

    // ---------------------------------------------------------------- Bildschirm

    void Helligkeit(string richtung, int prozent)
    {
        try
        {
            var befehl = richtung.Length > 0
                ? $"$m=Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness -ErrorAction Stop | Select-Object -First 1; $n=[Math]::Max(0,[Math]::Min(100,$m.CurrentBrightness {(richtung == "heller" ? "+" : "-")} 20)); "
                  + "Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{Timeout=1;Brightness=[byte]$n} | Out-Null; $n"
                : $"Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{{Timeout=1;Brightness=[byte]{prozent}}} | Out-Null; {prozent}";
            var info = new ProcessStartInfo("powershell.exe", "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"" + befehl.Replace("\"", "\\\"") + "\"")
            {
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
            };
            using var p = Process.Start(info)!;
            var aus = p.StandardOutput.ReadToEnd().Trim();
            var fehler = p.StandardError.ReadToEnd();
            p.WaitForExit(8000);
            if (p.ExitCode != 0 || fehler.Length > 0 && aus.Length == 0)
                Application.Current?.Dispatcher.BeginInvoke(() => _melden("Die Helligkeit lässt sich bei diesem Bildschirm nicht per Software ändern, nur am Monitor selbst."));
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Helligkeit", ex);
        }
    }

    static string Farbmodus(bool dunkel)
    {
        using var key = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        key.SetValue("AppsUseLightTheme", dunkel ? 0 : 1, RegistryValueKind.DWord);
        key.SetValue("SystemUsesLightTheme", dunkel ? 0 : 1, RegistryValueKind.DWord);
        SendMessageTimeout(new IntPtr(0xFFFF), 0x001A, IntPtr.Zero, "ImmersiveColorSet", 2, 1000, out _);
        return dunkel ? "Dunkelmodus an." : "Heller Modus an.";
    }

    string PapierkorbLeeren()
    {
        var info = new SHQUERYRBINFO { cbSize = Marshal.SizeOf<SHQUERYRBINFO>() };
        SHQueryRecycleBin(null, ref info);
        if (info.i64NumItems == 0) return "Der Papierkorb ist schon leer.";
        var ergebnis = SHEmptyRecycleBin(IntPtr.Zero, null, 0x1 | 0x2 | 0x4); // ohne Rückfrage, Fortschritt und Ton
        return ergebnis == 0 ? $"Papierkorb geleert, {Antworten.Groesse(info.i64Size)} sind frei geworden." : "Der Papierkorb ließ sich nicht leeren.";
    }

    // ---------------------------------------------------------------- Timer und Erinnerungen

    string TimerStellen(int sekunden, string text, string art, Action? danach = null)
    {
        if (sekunden <= 0) return "Wie lange soll der Timer laufen?";
        if (sekunden > 24 * 3600) return "Länger als einen Tag geht nicht. Für später nimm eine Erinnerung: Erinnere mich morgen um 9.";
        var info = new LaufenderTimer(_naechsteId++, DateTime.Now.AddSeconds(sekunden), text, art);
        var uhr = new DispatcherTimer { Interval = TimeSpan.FromSeconds(sekunden) };
        uhr.Tick += (_, _) =>
        {
            uhr.Stop();
            _timer.RemoveAll(t => t.Uhr == uhr);
            TimerGeaendert?.Invoke();
            Klingeln(3);
            _melden(text switch
            {
                "Fokuszeit" => "Fokuszeit vorbei. Zeit für 5 Minuten Pause.",
                "Pause" => "Die Pause ist vorbei. Weiter geht's.",
                "" => $"Der Timer über {Antworten.Dauer(sekunden)} ist abgelaufen.",
                _ => $"Der Timer ist abgelaufen: {text}.",
            });
            danach?.Invoke();
        };
        uhr.Start();
        _timer.Add((info, uhr));
        TimerGeaendert?.Invoke();
        return text.Length > 0 ? $"Timer gestellt: {Antworten.Dauer(sekunden)}, für {text}." : $"Timer gestellt: {Antworten.Dauer(sekunden)}.";
    }

    void ErinnerungenPruefen()
    {
        var jetzt = DateTime.Now;
        var faellig = _speicher.Erinnerungen.Where(e => e.Wann <= jetzt).ToList();
        if (faellig.Count == 0) return;
        _speicher.Erinnerungen.RemoveAll(e => e.Wann <= jetzt);
        _speicher.ErinnerungenSpeichern();
        TimerGeaendert?.Invoke();
        foreach (var e in faellig)
        {
            Klingeln(e.Wecker ? 6 : 2);
            _melden(e.Wecker ? $"Guten Morgen! Es ist {e.Wann:H:mm} Uhr." + (e.Text.Length > 0 ? $" {Gross(e.Text)}." : "")
                             : $"Erinnerung: {(e.Text.Length > 0 ? Gross(e.Text) : "Du wolltest erinnert werden")}.");
        }
    }

    /// <summary>Was fällig wurde, während Jarvis aus war (höchstens 12 Stunden her), einmal melden.</summary>
    void VerpassteMelden()
    {
        var jetzt = DateTime.Now;
        var verpasst = _speicher.Erinnerungen.Where(e => e.Wann <= jetzt).ToList();
        if (verpasst.Count == 0) return;
        _speicher.Erinnerungen.RemoveAll(e => e.Wann <= jetzt);
        _speicher.ErinnerungenSpeichern();
        var wichtig = verpasst.Where(e => jetzt - e.Wann < TimeSpan.FromHours(12) && !e.Wecker).ToList();
        if (wichtig.Count > 0)
            Application.Current?.Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, () =>
                _melden($"Verpasste Erinnerung: {string.Join(", ", wichtig.Select(e => e.Text.Length > 0 ? e.Text : e.Wann.ToString("H:mm")))}."));
    }

    public void Entfernen(LaufenderTimer t)
    {
        if (t.Id > 0)
        {
            foreach (var x in _timer.Where(x => x.Info.Id == t.Id)) x.Uhr.Stop();
            _timer.RemoveAll(x => x.Info.Id == t.Id);
        }
        else
        {
            _speicher.Erinnerungen.RemoveAll(e => e.Wann == t.Ende && e.Text == t.Text);
            _speicher.ErinnerungenSpeichern();
        }
        TimerGeaendert?.Invoke();
    }

    static void Klingeln(int mal)
    {
        Task.Run(async () =>
        {
            for (var i = 0; i < mal; i++)
            {
                System.Media.SystemSounds.Exclamation.Play();
                await Task.Delay(700);
            }
        });
    }

    string Abbrechen()
    {
        var teile = new List<string>();
        if (_herunterfahren)
        {
            Process.Start(new ProcessStartInfo("shutdown.exe", "/a") { CreateNoWindow = true, UseShellExecute = false });
            _herunterfahren = false;
            teile.Add("Herunterfahren abgebrochen");
        }
        if (_timer.Count > 0)
        {
            foreach (var t in _timer) t.Uhr.Stop();
            teile.Add(_timer.Count == 1 ? "Timer gelöscht" : $"{_timer.Count} Timer gelöscht");
            _timer.Clear();
            TimerGeaendert?.Invoke();
        }
        if (_stoppuhr.IsRunning)
        {
            _stoppuhr.Stop();
            teile.Add("Stoppuhr angehalten");
        }
        return teile.Count == 0 ? "Es läuft nichts, das ich abbrechen könnte." : string.Join(", ", teile) + ".";
    }

    // ---------------------------------------------------------------- Ordner

    static string OrdnerPfad(string ziel) => ziel switch
    {
        "Downloads" => "shell:Downloads",
        "Documents" => "shell:Personal",
        "Pictures" => "shell:My Pictures",
        "Music" => "shell:My Music",
        "Videos" => "shell:My Video",
        "Desktop" => "shell:Desktop",
        "RecycleBin" => "shell:RecycleBinFolder",
        "ThisPC" => "shell:MyComputerFolder",
        "Startup" => "shell:startup",
        "Screenshots" => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures), "Screenshots"),
        _ => "shell:Personal",
    };

    static string OrdnerName(string ziel) => ziel switch
    {
        "Downloads" => "Der Ordner Downloads", "Documents" => "Der Ordner Dokumente", "Pictures" => "Der Ordner Bilder",
        "Music" => "Der Ordner Musik", "Videos" => "Der Ordner Videos", "Desktop" => "Der Desktop-Ordner",
        "RecycleBin" => "Der Papierkorb", "ThisPC" => "Dieser PC", "Startup" => "Der Autostart-Ordner", "Screenshots" => "Der Ordner Screenshots",
        _ => ziel,
    };

    // ---------------------------------------------------------------- Bildschirmfoto

    public static string Bildschirmfoto()
    {
        var links = GetSystemMetrics(76);
        var oben = GetSystemMetrics(77);
        var breite = GetSystemMetrics(78);
        var hoehe = GetSystemMetrics(79);
        var bildschirm = GetDC(IntPtr.Zero);
        var speicher = CreateCompatibleDC(bildschirm);
        var bild = CreateCompatibleBitmap(bildschirm, breite, hoehe);
        var alt = SelectObject(speicher, bild);
        try
        {
            BitBlt(speicher, 0, 0, breite, hoehe, bildschirm, links, oben, 0x00CC0020 | 0x40000000); // SRCCOPY | CAPTUREBLT
            SelectObject(speicher, alt);
            var quelle = Imaging.CreateBitmapSourceFromHBitmap(bild, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            var ordner = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures), "Screenshots");
            Directory.CreateDirectory(ordner);
            var datei = Path.Combine(ordner, $"Jarvis {DateTime.Now:yyyy-MM-dd HH-mm-ss}.png");
            using (var strom = File.Create(datei))
            {
                var png = new PngBitmapEncoder();
                png.Frames.Add(BitmapFrame.Create(quelle));
                png.Save(strom);
            }
            try { Clipboard.SetImage(quelle); } catch (Exception) { }
            return "Screenshot gespeichert, unter Bilder, Screenshots. Er ist auch in der Zwischenablage.";
        }
        finally
        {
            DeleteObject(bild);
            DeleteDC(speicher);
            ReleaseDC(IntPtr.Zero, bildschirm);
        }
    }

    // ---------------------------------------------------------------- Windows

    [StructLayout(LayoutKind.Sequential)] // 64 Bit: 8-Byte-Ausrichtung, cbSize = 24
    struct SHQUERYRBINFO { public int cbSize; public long i64Size; public long i64NumItems; }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHQueryRecycleBin(string? root, ref SHQUERYRBINFO info);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHEmptyRecycleBin(IntPtr hwnd, string? root, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr w, string l, uint flags, uint timeout, out IntPtr ergebnis);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool ExitWindowsEx(uint flags, uint grund);
    [DllImport("user32.dll")] static extern bool LockWorkStation();
    [DllImport("powrprof.dll")] static extern bool SetSuspendState(bool hibernate, bool forceCritical, bool disableWakeEvent);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleBitmap(IntPtr dc, int w, int h);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool BitBlt(IntPtr ziel, int x, int y, int w, int h, IntPtr quelle, int qx, int qy, int rop);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);

    static void Taste(int vk) => Taste((byte)vk);

    static void Taste(byte vk)
    {
        keybd_event(vk, 0, 1, UIntPtr.Zero);
        keybd_event(vk, 0, 1 | 2, UIntPtr.Zero);
    }
}
