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
        Directory.CreateDirectory(ordner);
        var bericht = new Dictionary<string, object?>();
        var kritisch = new List<string>();
        void Pruefen(string name, bool ok, object? info = null, bool wichtig = true)
        {
            bericht[name] = new { ok, info };
            if (!ok && wichtig) kritisch.Add(name);
        }

        // 1. Verstehen
        Pruefen("verstehen", Verstehen.Lies("Jarvis, öffne den Editor").Art == Art.Oeffnen && Verstehen.Lies("mach lauter").Art == Art.Lauter);

        // 2. Programme aus dem Startmenü
        Programme.Einlesen();
        Pruefen("programme", Programme.Liste.Count >= 3, Programme.Liste.Count);

        // 3. Spracherkennung: Modell laden und erkennen lassen
        var modell = Ohr.ModellOrdner();
        string erkannt = "";
        try
        {
            using var ohr = new Ohr();
            if (modell is null) throw new FileNotFoundException("Modell fehlt neben der App");
            ohr.ModellLaden(modell);
            erkannt = ohr.Erkennen(new byte[32000]); // eine Sekunde Stille
            var wav = Path.Combine(ordner, "stimme.wav");
            var laenge = Stimme.InDatei("Jarvis, öffne den Editor.", wav);
            Pruefen("stimme", laenge > 10_000, laenge);
            var pcm = File.ReadAllBytes(wav)[44..];
            var gehoert = ohr.Erkennen(pcm);
            Pruefen("erkennung_von_windows_stimme", true, gehoert, wichtig: false); // nur zur Info: die Runner-Stimme ist oft englisch
            Pruefen("modell", true, new { modell, stille = erkannt });
        }
        catch (Exception ex)
        {
            Pruefen("modell", false, ex.ToString());
        }

        // 4. Mikrofone (auf dem Runner meist keins: nur zur Info)
        Pruefen("mikrofone", true, Ohr.Mikrofone().Select(m => m.Name).ToList(), wichtig: false);

        // 5. Öffnen und Schließen wie per Sprache
        var aus = new Ausfuehren(_ => { });
        var auf = aus.Los(Verstehen.Lies("öffne den editor"));
        Thread.Sleep(2500);
        var laeuft = Process.GetProcessesByName("notepad").Length > 0;
        var zu = aus.Los(Verstehen.Lies("schließe den editor"));
        Thread.Sleep(5500);
        var nochDa = Process.GetProcessesByName("notepad").Length;
        Pruefen("oeffnen_schliessen", laeuft && nochDa == 0, new { auf, zu, laeuft, nochDa });
        Pruefen("rechnen", aus.Los(Verstehen.Lies("was ist zwölf mal acht")) == "Das ergibt 96.");
        Pruefen("lautstaerke", true, aus.Los(Verstehen.Lies("lautstärke auf 30")), wichtig: false);
        Pruefen("timer", aus.Los(Verstehen.Lies("timer 5 minuten")).StartsWith("Timer gestellt"));

        // 6. Fenster: jede Seite als Bild
        var fenster = new Hauptfenster();
        app.MainWindow = fenster;
        fenster.Starten(); // wie beim echten Start: Programme und Spracherkennung laden
        Warten(fenster.Dispatcher, 5000);
        var bilder = new List<string>();
        foreach (var seite in new[] { "start", "befehle", "programme", "verlauf", "einstellungen" })
        {
            fenster.Seite(seite);
            if (seite == "verlauf") fenster.Befehl("wie spät ist es");
            Warten(fenster.Dispatcher, 700);
            var datei = Path.Combine(ordner, $"fenster-{seite}.png");
            if (Bild(fenster, datei)) bilder.Add(datei);
        }
        Pruefen("fenster", bilder.Count == 5, bilder);

        bericht["kritisch"] = kritisch;
        File.WriteAllText(Path.Combine(ordner, "bericht.json"), JsonSerializer.Serialize(bericht, new JsonSerializerOptions { WriteIndented = true }));
        app.Shutdown(kritisch.Count == 0 ? 0 : 1); // vor dem Schließen: sonst gewinnt der Exit-Code 0 vom Hauptfenster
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

    static bool Bild(Window fenster, string datei)
    {
        try
        {
            var inhalt = (FrameworkElement)fenster.Content;
            var dpi = VisualTreeHelper.GetDpi(fenster);
            var bild = new RenderTargetBitmap((int)(inhalt.ActualWidth * dpi.DpiScaleX), (int)(inhalt.ActualHeight * dpi.DpiScaleY),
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
