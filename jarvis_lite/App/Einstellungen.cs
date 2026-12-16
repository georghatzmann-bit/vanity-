using System.IO;
using System.Text.Json;
using Microsoft.Win32;

namespace JarvisLite.App;

/// <summary>Was Georg einstellt, gespeichert in %APPDATA%\Jarvis Lite\einstellungen.json.</summary>
public sealed class Einstellungen
{
    public bool ImmerZuhoeren { get; set; } = true;
    public bool Sprechen { get; set; } = true;
    public bool Autostart { get; set; }
    public int Mikrofon { get; set; } = -1; // -1 = Windows-Standard
    public string Stimme { get; set; } = "";
    public int Tempo { get; set; } = 1; // -10 bis 10
    public bool Hintergrund { get; set; } = true;   // Schließen-Knopf: weiter im Infobereich
    public bool Einblendung { get; set; } = true;   // kleine Anzeige oben beim Zuhören und Antworten
    public bool Gespraech { get; set; } = true;     // nach einer Antwort kurz ohne "Jarvis" weiterhören
    public bool Sprachchat { get; set; } = true;    // nicht weiterhören, wenn Discord und Co. das Mikrofon haben
    public bool HintergrundGezeigt { get; set; }    // der Hinweis "läuft im Infobereich weiter" kam schon

    static string Ordner => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Jarvis Lite");
    static string Datei => Path.Combine(Ordner, "einstellungen.json");
    static readonly JsonSerializerOptions Format = new() { WriteIndented = true };

    public static Einstellungen Laden()
    {
        try
        {
            var e = File.Exists(Datei) ? JsonSerializer.Deserialize<Einstellungen>(File.ReadAllText(Datei)) ?? new Einstellungen() : new Einstellungen();
            e.Autostart = AutostartAn();
            return e;
        }
        catch (Exception ex) when (ex is IOException or JsonException or UnauthorizedAccessException)
        {
            Protokoll.Fehler("Einstellungen laden", ex);
        }
        return new Einstellungen { Autostart = AutostartAn() };
    }

    public void Speichern()
    {
        try
        {
            Directory.CreateDirectory(Ordner);
            File.WriteAllText(Datei, JsonSerializer.Serialize(this, Format));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Protokoll.Fehler("Einstellungen speichern", ex);
        }
    }

    const string RunSchluessel = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string RunName = "Jarvis Lite";

    static bool AutostartAn()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunSchluessel);
            return key?.GetValue(RunName) is not null;
        }
        catch (Exception)
        {
            return false;
        }
    }

    /// <summary>Mit Windows starten (im Hintergrund, Fenster minimiert).</summary>
    public static void AutostartSetzen(bool an)
    {
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunSchluessel);
            if (an) key.SetValue(RunName, $"\"{Environment.ProcessPath}\" --hintergrund");
            else key.DeleteValue(RunName, false);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Autostart", ex);
        }
    }
}
