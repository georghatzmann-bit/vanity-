using System.Diagnostics;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace JarvisLite.App;

/// <summary>JarvisLite.exe --selbsttest ORDNER: prüft auf einem echten Windows (GitHub), ob alles geht, macht Bilder vom
/// Fenster und schreibt bericht.json. Exit-Code 0 = alles Wichtige in Ordnung.</summary>
public static class Selbsttest
{
    public static void Starten(Application app, string ordner)
    {
        app.ShutdownMode = ShutdownMode.OnExplicitShutdown;
        Directory.CreateDirectory(ordner);
        var bericht = new Dictionary<string, object?>();
        var kritisch = new List<string>();
        void Pruefen(string name, bool ok, object? info = null, bool wichtig = true)
        {
            bericht[name] = new { ok, info };
            if (!ok && wichtig) kritisch.Add(name);
        }

        // 1. Verstehen
        Pruefen("verstehen", Verstehen.Lies("Jarvis, öffne den Editor").Art == Art.Oeffnen && Verstehen.Lies("mach lauter").Art == Art.Lauter
                             && Verstehen.Lies("erinnere mich um 15 uhr an den test").Art == Art.Erinnerung);

        // 2. Programme aus dem Startmenü
        Programme.Einlesen();
        Pruefen("programme", Programme.Liste.Count >= 3, Programme.Liste.Count);

        // 3. Spracherkennung: Modell laden und erkennen lassen
        var modell = Ohr.ModellOrdner();
        try
        {
            using var ohr = new Ohr();
            if (modell is null) throw new FileNotFoundException("Modell fehlt neben der App");
            ohr.ModellLaden(modell);
            var stille = ohr.Erkennen(new byte[32000]); // eine Sekunde Stille
            var wav = Path.Combine(ordner, "stimme.wav");
            var laenge = Stimme.InDatei("Jarvis, öffne den Editor.", wav);
            Pruefen("stimme", laenge > 10_000, laenge);
            var gehoert = ohr.Erkennen(File.ReadAllBytes(wav)[44..]);
            Pruefen("erkennung_von_windows_stimme", true, gehoert, wichtig: false); // nur zur Info: die Runner-Stimme ist oft englisch
            Pruefen("modell", true, new { modell, stille });
        }
        catch (Exception ex)
        {
            Pruefen("modell", false, ex.ToString());
        }
        Pruefen("mikrofone", true, Ohr.Mikrofone().Select(m => m.Name).ToList(), wichtig: false);
        Pruefen("sprachchat", true, MikrofonBelegt.Andere(), wichtig: false);

        // 4. Befehle wie per Sprache, mit einem eigenen Speicher (Georgs Notizen bleiben unberührt)
        var speicherOrdner = Path.Combine(ordner, "speicher");
        var speicher = new Speicher(speicherOrdner);
        var gemeldet = new List<string>();
        var aus = new Ausfuehren(gemeldet.Add, speicher);
        string Los(string satz) => aus.Los(Verstehen.Lies(satz));

        var auf = Los("öffne den editor");
        Thread.Sleep(2500);
        var laeuft = Process.GetProcessesByName("notepad").Length > 0;
        Fenster.Merken();
        var gewechselt = Los("wechsle zum editor");
        Thread.Sleep(600);
        var getippt = Los("tippe Hallo Jarvis");
        Thread.Sleep(800);
        var zu = Los("schließe den editor");
        Thread.Sleep(5500);
        var nochDa = Process.GetProcessesByName("notepad").Length;
        Pruefen("oeffnen_schliessen", laeuft && nochDa == 0, new { auf, zu, laeuft, nochDa });
        Pruefen("wechseln_tippen", true, new { gewechselt, getippt }, wichtig: false);

        Pruefen("rechnen", Los("was ist zwölf mal acht") == "Das ergibt 96.");
        Pruefen("umrechnen", Los("5 meilen in kilometer") == "5 Meilen sind 8,05 Kilometer.");
        Pruefen("tage_bis", Los("wie viele tage bis weihnachten").Contains("Weihnachten") || Los("wie viele tage bis weihnachten").Contains("heute"));
        Pruefen("timer", Los("timer 5 minuten").StartsWith("Timer gestellt"));
        Pruefen("erinnerung", Los("erinnere mich morgen um 9 an den test").StartsWith("Ich erinnere dich morgen") && speicher.Erinnerungen.Count == 1);
        Pruefen("notiz", Los("setz milch auf die einkaufsliste").Contains("Einkaufsliste") && Los("lies die einkaufsliste vor").Contains("Milch"));
        Pruefen("stoppuhr", Los("starte die stoppuhr") == "Stoppuhr läuft." && Los("stoppe die stoppuhr").StartsWith("Gestoppt"));
        var system = new[] { Los("wie hoch ist die cpu auslastung"), Los("wie viel speicher ist noch frei"), Los("wie viel akku habe ich"), Los("wie lange läuft der pc schon"), Los("was ist meine ip") };
        Pruefen("systeminfos", system[0].StartsWith("Der Prozessor") && system[1].Contains("frei") && system[3].StartsWith("Der PC läuft"), system);
        Pruefen("offene_programme", true, Los("welche programme sind offen"), wichtig: false);
        Pruefen("lautstaerke", true, Los("lautstärke auf 30"), wichtig: false);
        Pruefen("zufall", Los("wirf eine münze") is "Kopf." or "Zahl.");
        Pruefen("letzter_download", true, Los("öffne den letzten download"), wichtig: false);
        var makro = speicher.MakroFuer("zockmodus");
        Pruefen("eigene_befehle", makro is not null && makro.Schritte.Count == 3, makro?.Name);
        var neu = new Speicher(speicherOrdner);
        Pruefen("speichern", neu.Erinnerungen.Count == 1 && neu.Notizen.Count == 1, new { neu.Erinnerungen.Count, notizen = neu.Notizen.Count });

        // 5. Fenster: jede Seite als Bild, dazu die Einblendung
        var fenster = new Hauptfenster();
        app.MainWindow = fenster;
        fenster.Starten(); // wie beim echten Start: Programme und Spracherkennung laden
        Warten(fenster.Dispatcher, 5000);
        var bilder = new List<string>();
        foreach (var seite in new[] { "start", "befehle", "makros", "notizen", "system", "programme", "verlauf", "einstellungen" })
        {
            fenster.Seite(seite);
            if (seite == "verlauf") fenster.Befehl("wie spät ist es");
            Warten(fenster.Dispatcher, 900);
            var datei = Path.Combine(ordner, $"fenster-{seite}.png");
            if (Bild((FrameworkElement)fenster.Content, datei)) bilder.Add(datei);
        }
        Pruefen("fenster", bilder.Count == 8, bilder);
        var blase = fenster.Einblendung("Ich höre …", "öffne spotify");
        Warten(fenster.Dispatcher, 600);
        Pruefen("einblendung", Bild((FrameworkElement)blase.Content, Path.Combine(ordner, "einblendung.png")), wichtig: false);

        bericht["kritisch"] = kritisch;
        File.WriteAllText(Path.Combine(ordner, "bericht.json"), JsonSerializer.Serialize(bericht, new JsonSerializerOptions { WriteIndented = true }));
        fenster.SchliessenErlauben();
        app.Shutdown(kritisch.Count == 0 ? 0 : 1); // vor dem Schließen der Fenster: der Exit-Code bleibt
    }

    static void Warten(Dispatcher d, int ms)
    {
        var ende = DateTime.Now.AddMilliseconds(ms);
        while (DateTime.Now < ende)
        {
            d.Invoke(() => { }, DispatcherPriority.Background);
            Thread.Sleep(30);
        }
    }

    static bool Bild(FrameworkElement inhalt, string datei)
    {
        try
        {
            var dpi = VisualTreeHelper.GetDpi(inhalt);
            var bild = new RenderTargetBitmap((int)Math.Max(1, inhalt.ActualWidth * dpi.DpiScaleX), (int)Math.Max(1, inhalt.ActualHeight * dpi.DpiScaleY),
                96 * dpi.DpiScaleX, 96 * dpi.DpiScaleY, PixelFormats.Pbgra32);
            bild.Render(inhalt);
            var png = new PngBitmapEncoder();
            png.Frames.Add(BitmapFrame.Create(bild));
            using var strom = File.Create(datei);
            png.Save(strom);
            return true;
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Bild", ex);
            return false;
        }
    }
}
