using System.Diagnostics;
using System.IO;

namespace JarvisLite.App;

/// <summary>Findet Dateien in Georgs Ordnern (Desktop, Dokumente, Downloads, Bilder, Videos, Musik, OneDrive) nach dem
/// Namen, auch ungefähr ("Rechnung" findet "Rechnung_Strom_2026.pdf").</summary>
public static class Dateien
{
    static readonly string[] Ueberspringen = { "node_modules", ".git", "AppData", "$Recycle.Bin", "__pycache__", "bin", "obj", ".vs", "Temp" };

    public static IEnumerable<string> Wurzeln()
    {
        var profil = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var liste = new List<string>
        {
            Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
            Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
            Path.Combine(profil, "Downloads"),
            Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),
            Environment.GetFolderPath(Environment.SpecialFolder.MyVideos),
            Environment.GetFolderPath(Environment.SpecialFolder.MyMusic),
        };
        var oneDrive = Environment.GetEnvironmentVariable("OneDrive");
        if (!string.IsNullOrEmpty(oneDrive)) liste.Add(oneDrive);
        return liste.Where(d => d.Length > 0 && Directory.Exists(d)).Distinct(StringComparer.OrdinalIgnoreCase);
    }

    /// <summary>Die passendsten Dateien (bester zuerst). Sucht höchstens etwa 4 Sekunden und 80.000 Einträge.</summary>
    public static List<(string Pfad, int Punkte)> Suchen(string gesagt, int anzahl = 5)
    {
        var treffer = new List<(string, int, DateTime)>();
        var uhr = Stopwatch.StartNew();
        var gesehen = 0;
        var stapel = new Stack<(string Ordner, int Tiefe)>(Wurzeln().Select(w => (w, 0)));
        while (stapel.Count > 0 && uhr.ElapsedMilliseconds < 4000 && gesehen < 80_000)
        {
            var (ordner, tiefe) = stapel.Pop();
            try
            {
                foreach (var datei in Directory.EnumerateFiles(ordner))
                {
                    gesehen++;
                    var name = Path.GetFileNameWithoutExtension(datei);
                    var punkte = AppSuche.Punkte(gesagt, name.Replace('_', ' ').Replace('-', ' '));
                    if (punkte >= 60) treffer.Add((datei, punkte, File.GetLastWriteTime(datei)));
                }
                if (tiefe >= 6) continue;
                foreach (var unter in Directory.EnumerateDirectories(ordner))
                {
                    var n = Path.GetFileName(unter);
                    if (n.StartsWith('.') || Ueberspringen.Contains(n, StringComparer.OrdinalIgnoreCase)) continue;
                    var info = new DirectoryInfo(unter);
                    if ((info.Attributes & (FileAttributes.Hidden | FileAttributes.System | FileAttributes.ReparsePoint)) != 0) continue;
                    stapel.Push((unter, tiefe + 1));
                }
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
        }
        return treffer.OrderByDescending(t => t.Item2).ThenByDescending(t => t.Item3).Take(anzahl).Select(t => (t.Item1, t.Item2)).ToList();
    }

    /// <summary>Die neueste fertige Datei in Downloads (keine halben Downloads).</summary>
    public static string? LetzterDownload()
    {
        var ordner = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
        try
        {
            return new DirectoryInfo(ordner).EnumerateFiles()
                .Where(f => !f.Name.EndsWith(".crdownload", StringComparison.OrdinalIgnoreCase) && !f.Name.EndsWith(".part", StringComparison.OrdinalIgnoreCase)
                            && !f.Name.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase) && !f.Name.Equals("desktop.ini", StringComparison.OrdinalIgnoreCase))
                .OrderByDescending(f => f.LastWriteTime).FirstOrDefault()?.FullName;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    /// <summary>"Downloads", "Dokumente\Steuer": wo die Datei liegt, kurz gesagt.</summary>
    public static string Ort(string pfad)
    {
        var ordner = Path.GetDirectoryName(pfad) ?? "";
        foreach (var w in Wurzeln())
        {
            if (!ordner.StartsWith(w, StringComparison.OrdinalIgnoreCase)) continue;
            var rest = ordner[w.Length..].Trim('\\');
            var name = Path.GetFileName(w) switch { "Documents" => "Dokumente", "Pictures" => "Bilder", "Videos" => "Videos", "Music" => "Musik", var x => x };
            return rest.Length == 0 ? name : $"{name}\\{rest}";
        }
        return ordner;
    }
}
