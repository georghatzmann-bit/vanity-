using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using NAudio.CoreAudioApi;

namespace JarvisLite.App;

/// <summary>Ein laufender Timer, für die Anzeige.</summary>
public sealed record LaufenderTimer(DateTime Ende, string Text, int Sekunden);

/// <summary>Führt einen Befehl am PC aus und sagt, was passiert ist.</summary>
public sealed class Ausfuehren
{
    readonly Action<string> _melden;
    readonly List<(LaufenderTimer Info, DispatcherTimer Uhr)> _timer = new();
    bool _herunterfahren;
    int _witz;

    /// <param name="melden">Sagt und zeigt etwas von selbst an (Timer abgelaufen).</param>
    public Ausfuehren(Action<string> melden) => _melden = melden;

    public event Action? TimerGeaendert;
    public IReadOnlyList<LaufenderTimer> Timer => _timer.Select(t => t.Info).ToList();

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
            case Art.Oeffnen:
            {
                var name = Programme.Oeffnen(b.Ziel);
                return name is null ? $"Ein Programm namens {Gross(b.Ziel)} finde ich nicht." : $"{name} wird geöffnet.";
            }
            case Art.Schliessen:
            {
                var anzahl = Programme.Schliessen(b.Ziel, out var name);
                if (anzahl == -1) return "Die Explorer-Fenster sind zu.";
                return anzahl == 0 ? $"{name} läuft gerade nicht." : $"{name} wird geschlossen.";
            }
            case Art.Webseite:
                Programme.Starten(b.Ziel);
                return $"{new Uri(b.Ziel).Host.Replace("www.", "")} wird geöffnet.";
            case Art.Ordner:
                Process.Start(new ProcessStartInfo("explorer.exe", OrdnerPfad(b.Ziel)) { UseShellExecute = false });
                return $"Der Ordner {OrdnerName(b.Ziel)} ist offen.";
            case Art.Einstellungen:
                Programme.Starten(b.Ziel);
                return "Die Einstellungen sind offen.";
            case Art.Suche:
                Programme.Starten("https://www.google.com/search?q=" + Uri.EscapeDataString(b.Ziel));
                return $"Ich suche nach {b.Ziel}.";
            case Art.YouTube:
                Programme.Starten("https://www.youtube.com/results?search_query=" + Uri.EscapeDataString(b.Ziel));
                return $"YouTube sucht {b.Ziel}.";
            case Art.Lauter:
            case Art.Leiser:
            case Art.Lautstaerke:
            case Art.Stumm:
            case Art.TonAn:
                return Ton(b);
            case Art.Medien:
                Taste(b.Ziel switch { "naechstes" => 0xB0, "vorheriges" => 0xB1, _ => 0xB3 });
                return b.Ziel switch { "naechstes" => "Nächster Titel.", "vorheriges" => "Voriger Titel.", "pause" => "Pause.", _ => "Weiter geht's." };
            case Art.Zeit:
                return Antworten.Zeit(DateTime.Now);
            case Art.Datum:
                return Antworten.Datum(DateTime.Now);
            case Art.Timer:
                return TimerStellen(b.Zahl, b.Text);
            case Art.Rechnen:
            {
                var wert = Rechnen.Werte(b.Ziel);
                return wert is null ? "Das kann ich nicht ausrechnen." : $"Das ergibt {Rechnen.Sprechbar(wert.Value)}.";
            }
            case Art.Screenshot:
                return Bildschirmfoto();
            case Art.Sperren:
                LockWorkStation();
                return "Gesperrt.";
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
            case Art.Abbrechen:
                return Abbrechen();
            case Art.Desktop:
                Tasten(0x5B, 0x44); // Windows + D
                return "Da ist der Desktop.";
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
                return "Das habe ich nicht verstanden. Sag zum Beispiel: Öffne Spotify.";
        }
    }

    static string Gross(string s) => s.Length == 0 ? s : char.ToUpper(s[0]) + s[1..];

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

    // ---------------------------------------------------------------- Timer

    string TimerStellen(int sekunden, string text)
    {
        if (sekunden <= 0) return "Wie lange soll der Timer laufen?";
        if (sekunden > 24 * 3600) return "Länger als einen Tag geht nicht.";
        var info = new LaufenderTimer(DateTime.Now.AddSeconds(sekunden), text, sekunden);
        var uhr = new DispatcherTimer { Interval = TimeSpan.FromSeconds(sekunden) };
        uhr.Tick += (_, _) =>
        {
            uhr.Stop();
            _timer.RemoveAll(t => t.Uhr == uhr);
            TimerGeaendert?.Invoke();
            System.Media.SystemSounds.Exclamation.Play();
            _melden(text.Length > 0 ? $"Der Timer ist abgelaufen: {text}." : $"Der Timer über {Antworten.Dauer(sekunden)} ist abgelaufen.");
        };
        uhr.Start();
        _timer.Add((info, uhr));
        TimerGeaendert?.Invoke();
        return text.Length > 0 ? $"Timer gestellt: {Antworten.Dauer(sekunden)}, für {text}." : $"Timer gestellt: {Antworten.Dauer(sekunden)}.";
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
        _ => "shell:Personal",
    };

    static string OrdnerName(string ziel) => ziel switch
    {
        "Downloads" => "Downloads", "Documents" => "Dokumente", "Pictures" => "Bilder", "Music" => "Musik",
        "Videos" => "Videos", "Desktop" => "Desktop", _ => ziel,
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

    const uint KEYUP = 0x0002;
    const uint EXTENDED = 0x0001;

    static void Taste(int vk) => Taste((byte)vk);

    static void Taste(byte vk)
    {
        keybd_event(vk, 0, EXTENDED, UIntPtr.Zero);
        keybd_event(vk, 0, EXTENDED | KEYUP, UIntPtr.Zero);
    }

    static void Tasten(byte halten, byte taste)
    {
        keybd_event(halten, 0, 0, UIntPtr.Zero);
        keybd_event(taste, 0, 0, UIntPtr.Zero);
        keybd_event(taste, 0, KEYUP, UIntPtr.Zero);
        keybd_event(halten, 0, KEYUP, UIntPtr.Zero);
    }
}
