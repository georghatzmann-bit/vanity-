using System.Diagnostics;
using System.IO;
using Microsoft.Win32;

namespace JarvisLite.App;

/// <summary>Hat gerade ein anderes Programm das Mikrofon offen (Discord, TeamSpeak, ein Spiel mit Sprachchat)? Dann redet
/// Georg mit anderen: Jarvis hört nach einer Antwort nicht ohne "Jarvis" weiter. Windows führt das selbst unter
/// Datenschutz > Mikrofon: LastUsedTimeStop = 0 heißt "gerade offen". Jarvis und Rauschfilter zählen nicht.</summary>
public static class MikrofonBelegt
{
    const string Schluessel = @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone";
    static readonly string[] Eigene = { "jarvislite.exe", "python.exe", "pythonw.exe" };
    static readonly string[] ImmerAn = { "nvidia broadcast", "voicemeeter", "steelseriessonar", "steelseriesgg", "krisp", "wavelink", "lghub", "audiodg" };
    static DateTime _bis;
    static List<string> _letzte = new();

    /// <summary>Namen der Programme, die das Mikrofon gerade offen haben (höchstens alle 3 Sekunden neu nachgesehen).</summary>
    public static List<string> Andere()
    {
        if (DateTime.Now < _bis) return _letzte;
        var namen = new List<string>();
        try
        {
            using var wurzel = Registry.CurrentUser.OpenSubKey(Schluessel);
            if (wurzel is not null)
            {
                var laufend = Process.GetProcesses().Select(p => { try { return p.ProcessName.ToLowerInvariant() + ".exe"; } finally { p.Dispose(); } }).ToHashSet();
                using var fremd = wurzel.OpenSubKey("NonPackaged");
                foreach (var name in fremd?.GetSubKeyNames() ?? Array.Empty<string>())
                {
                    using var k = fremd!.OpenSubKey(name);
                    if (k?.GetValue("LastUsedTimeStop") is not long stop || stop != 0) continue;
                    var pfad = name.Replace('#', '\\');
                    var datei = Path.GetFileName(pfad).ToLowerInvariant();
                    var stamm = Path.GetFileNameWithoutExtension(datei);
                    if (Eigene.Contains(datei) || ImmerAn.Contains(stamm) || !laufend.Contains(datei)) continue;
                    var anzeige = stamm switch { "discord" or "discordptb" or "discordcanary" => "Discord", "ts3client_win64" => "TeamSpeak", _ => Path.GetFileNameWithoutExtension(pfad) };
                    if (!namen.Contains(anzeige)) namen.Add(anzeige);
                }
            }
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Mikrofon belegt?", ex);
        }
        _letzte = namen;
        _bis = DateTime.Now.AddSeconds(3);
        return namen;
    }
}
