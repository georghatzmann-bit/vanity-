using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;

namespace JarvisLite.App;

/// <summary>Ein Programm aus dem Startmenü: Name und wie Windows es startet (AppID oder Verknüpfung).</summary>
public sealed record Programm(string Name, string Start);

/// <summary>Kennt alle Programme aus dem Startmenü (auch Store-Apps), öffnet und schließt sie.</summary>
public static class Programme
{
    static List<Programm> _liste = new();
    public static IReadOnlyList<Programm> Liste => _liste;

    /// <summary>Liest die Programme ein: zuerst wie das Startmenü (Get-StartApps, mit Store-Apps), sonst die
    /// Verknüpfungen in den Startmenü-Ordnern. Dauert ein, zwei Sekunden, deshalb im Hintergrund.</summary>
    public static void Einlesen()
    {
        var gefunden = AusStartmenue();
        if (gefunden.Count == 0) gefunden = AusVerknuepfungen();
        _liste = gefunden
            .Where(p => p.Name.Length > 0)
            .GroupBy(p => p.Name, StringComparer.OrdinalIgnoreCase)
            .Select(g => g.First())
            .OrderBy(p => p.Name, StringComparer.CurrentCultureIgnoreCase)
            .ToList();
        Protokoll.Info($"{_liste.Count} Programme gefunden");
    }

    static List<Programm> AusStartmenue()
    {
        try
        {
            var info = new ProcessStartInfo("powershell.exe",
                "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"[Console]::OutputEncoding=[Text.Encoding]::UTF8; " +
                "Get-StartApps | Select-Object Name,AppID | ConvertTo-Json -Compress\"")
            {
                UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true, CreateNoWindow = true,
                StandardOutputEncoding = Encoding.UTF8,
            };
            using var p = Process.Start(info)!;
            var text = p.StandardOutput.ReadToEnd();
            p.WaitForExit(15000);
            if (string.IsNullOrWhiteSpace(text)) return new();
            using var doc = JsonDocument.Parse(text);
            var liste = new List<Programm>();
            var eintraege = doc.RootElement.ValueKind == JsonValueKind.Array ? doc.RootElement.EnumerateArray().ToList() : new() { doc.RootElement };
            foreach (var e in eintraege)
            {
                var name = e.TryGetProperty("Name", out var n) ? n.GetString() ?? "" : "";
                var id = e.TryGetProperty("AppID", out var a) ? a.GetString() ?? "" : "";
                if (name.Length > 0 && id.Length > 0) liste.Add(new Programm(name, id));
            }
            return liste;
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Startmenü lesen", ex);
            return new();
        }
    }

    static List<Programm> AusVerknuepfungen()
    {
        var liste = new List<Programm>();
        foreach (var ordner in new[]
                 {
                     Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
                     Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),
                 })
        {
            try
            {
                if (!Directory.Exists(ordner)) continue;
                foreach (var lnk in Directory.EnumerateFiles(ordner, "*.lnk", SearchOption.AllDirectories))
                    liste.Add(new Programm(Path.GetFileNameWithoutExtension(lnk), lnk));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                Protokoll.Fehler("Startmenü-Ordner", ex);
            }
        }
        return liste;
    }

    /// <summary>Öffnet ein Programm. Gibt den Namen zurück, unter dem es gestartet wurde, oder null, wenn es keins gibt.</summary>
    public static string? Oeffnen(string gesagt)
    {
        var name = AppSuche.Gesucht(gesagt);
        if (AppSuche.Eingebaut.TryGetValue(name, out var exe))
        {
            Starten(exe);
            return Schoen(gesagt);
        }
        var p = AppSuche.Bester(name, _liste, x => x.Name);
        if (p is null) return null;
        Starten(p);
        return p.Name;
    }

    public static void Starten(Programm p)
    {
        if (p.Start.Contains(":\\") || p.Start.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase) || p.Start.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
        {
            if (File.Exists(p.Start))
            {
                Starten(p.Start);
                return;
            }
        }
        // Store-Apps und alles aus Get-StartApps: über den Apps-Ordner von Windows, wie ein Klick im Startmenü
        Process.Start(new ProcessStartInfo("explorer.exe", "shell:AppsFolder\\" + p.Start) { UseShellExecute = false });
    }

    public static void Starten(string datei) =>
        Process.Start(new ProcessStartInfo(datei) { UseShellExecute = true });

    static string Schoen(string s) => s.Length == 0 ? s : char.ToUpper(s[0]) + s[1..];

    static readonly HashSet<string> Geschuetzt = new(StringComparer.OrdinalIgnoreCase)
    {
        "explorer", "svchost", "csrss", "wininit", "winlogon", "services", "lsass", "dwm", "System", "Idle", "smss",
        "fontdrvhost", "sihost", "ctfmon", "RuntimeBroker", "StartMenuExperienceHost", "ShellExperienceHost",
        "SearchHost", "TextInputHost", "JarvisLite", "conhost", "audiodg",
    };

    /// <summary>Schließt ein Programm: erst höflich (Fenster schließen), nach 4 Sekunden hart.
    /// Gibt die Zahl der geschlossenen Prozesse zurück, -1 beim Explorer (dort nur die Fenster).</summary>
    public static int Schliessen(string gesagt, out string anzeigeName)
    {
        var name = AppSuche.Gesucht(gesagt);
        anzeigeName = Schoen(gesagt);
        if (name is "explorer" or "datei explorer" or "dateiexplorer" or "dateien")
        {
            ExplorerFensterSchliessen();
            return -1;
        }
        var namen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (AppSuche.Prozesse.TryGetValue(name, out var bekannte)) foreach (var b in bekannte) namen.Add(b);
        var bekannt = namen.Count > 0;
        var treffer = bekannt ? null : AppSuche.Bester(name, _liste, x => x.Name);
        if (treffer is not null) anzeigeName = treffer.Name;

        // Fenster, deren Prozess, Beschreibung oder Titel passt
        foreach (var proc in Process.GetProcesses())
        {
            try
            {
                if (Geschuetzt.Contains(proc.ProcessName) || proc.Id == Environment.ProcessId) continue;
                if (namen.Contains(proc.ProcessName)) continue;
                if (proc.MainWindowHandle == IntPtr.Zero) continue;
                var punkte = AppSuche.Punkte(name, proc.ProcessName);
                var beschreibung = "";
                try { beschreibung = proc.MainModule?.FileVersionInfo.FileDescription ?? ""; } catch (Exception) { }
                punkte = Math.Max(punkte, AppSuche.Punkte(name, beschreibung));
                if (treffer is not null) punkte = Math.Max(punkte, Math.Max(AppSuche.Punkte(treffer.Name, beschreibung), AppSuche.Punkte(treffer.Name, proc.ProcessName)));
                if (punkte >= 74) namen.Add(proc.ProcessName);
            }
            catch (Exception) { }
            finally { proc.Dispose(); }
        }
        namen.RemoveWhere(Geschuetzt.Contains);
        if (namen.Count == 0) return 0;

        var zuSchliessen = namen.SelectMany(n => Process.GetProcessesByName(n)).Where(p => p.Id != Environment.ProcessId).ToList();
        if (zuSchliessen.Count == 0) return 0;
        foreach (var p in zuSchliessen)
        {
            try { if (p.MainWindowHandle != IntPtr.Zero) p.CloseMainWindow(); } catch (Exception) { }
        }
        var anzahl = zuSchliessen.Count;
        Task.Run(async () =>
        {
            await Task.Delay(4000);
            foreach (var p in zuSchliessen)
            {
                try
                {
                    p.Refresh();
                    if (!p.HasExited) p.Kill(entireProcessTree: true);
                }
                catch (Exception) { }
                finally { p.Dispose(); }
            }
        });
        return anzahl;
    }

    // ---------------------------------------------------------------- Explorer-Fenster

    delegate bool FensterRueckruf(IntPtr hwnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(FensterRueckruf rueckruf, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder name, int laenge);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    const uint WM_CLOSE = 0x0010;

    static void ExplorerFensterSchliessen()
    {
        EnumWindows((hwnd, _) =>
        {
            var name = new StringBuilder(64);
            GetClassName(hwnd, name, name.Capacity);
            if (name.ToString() == "CabinetWClass") PostMessage(hwnd, WM_CLOSE, IntPtr.Zero, IntPtr.Zero);
            return true;
        }, IntPtr.Zero);
    }
}
