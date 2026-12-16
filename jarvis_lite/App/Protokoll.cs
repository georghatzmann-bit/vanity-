using System.IO;

namespace JarvisLite.App;

/// <summary>Schreibt Fehler und Befehle in %LOCALAPPDATA%\Jarvis Lite\protokoll.txt (höchstens etwa 1 MB).</summary>
public static class Protokoll
{
    static readonly object Sperre = new();
    public static readonly string Ordner = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Jarvis Lite");
    public static string Datei => Path.Combine(Ordner, "protokoll.txt");

    public static void Info(string text) => Schreiben("INFO", text);

    public static void Fehler(string was, Exception? ex) => Schreiben("FEHLER", $"{was}: {ex}");

    static void Schreiben(string art, string text)
    {
        try
        {
            lock (Sperre)
            {
                Directory.CreateDirectory(Ordner);
                var datei = new FileInfo(Datei);
                if (datei.Exists && datei.Length > 1_000_000) File.Delete(Datei);
                File.AppendAllText(Datei, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {art} {text}{Environment.NewLine}");
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
