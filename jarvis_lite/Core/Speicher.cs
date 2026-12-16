using System.Text.Json;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Ein Eintrag auf einer Liste ("Notizen" oder "Einkaufsliste").</summary>
public sealed record Notiz(string Liste, string Text, DateTime Wann);

/// <summary>Eigener Befehl: ein Wort oder Satz löst mehrere Befehle aus ("Zockmodus" → Discord, Steam, Lautstärke 60).</summary>
public sealed record Makro(string Name, List<string> Ausloeser, List<string> Schritte);

/// <summary>Eine Erinnerung zu einer festen Uhrzeit (bleibt auch nach einem Neustart von Jarvis).</summary>
public sealed record Erinnerung(DateTime Wann, string Text, bool Wecker = false);

/// <summary>Speichert Listen, eigene Befehle und Erinnerungen als JSON. Kaputte Dateien werden nicht überschrieben,
/// sondern beiseitegelegt (.kaputt), damit nichts verloren geht.</summary>
public sealed class Speicher
{
    readonly string _ordner;
    static readonly JsonSerializerOptions Format = new() { WriteIndented = true };

    public List<Notiz> Notizen { get; private set; } = new();
    public List<Makro> Makros { get; private set; } = new();
    public List<Erinnerung> Erinnerungen { get; private set; } = new();

    public Speicher(string ordner)
    {
        _ordner = ordner;
        Notizen = Laden<List<Notiz>>("notizen.json") ?? new();
        Makros = Laden<List<Makro>>("befehle.json") ?? Beispiele();
        Erinnerungen = Laden<List<Erinnerung>>("erinnerungen.json") ?? new();
    }

    /// <summary>Beim ersten Start: zwei Beispiele, die Georg anpassen oder löschen kann.</summary>
    static List<Makro> Beispiele() => new()
    {
        new Makro("Zockmodus", new() { "zockmodus", "gaming modus", "zeit zum zocken" }, new() { "öffne discord", "öffne steam", "lautstärke auf 60" }),
        new Makro("Feierabend", new() { "feierabend", "ich mach schluss" }, new() { "schließe teams", "schließe outlook", "zeig den desktop" }),
    };

    T? Laden<T>(string datei) where T : class
    {
        var pfad = Path.Combine(_ordner, datei);
        try
        {
            if (!File.Exists(pfad)) return null;
            return JsonSerializer.Deserialize<T>(File.ReadAllText(pfad));
        }
        catch (Exception ex) when (ex is JsonException or IOException or NotSupportedException)
        {
            try { File.Copy(pfad, pfad + ".kaputt", overwrite: true); } catch (IOException) { }
            return null;
        }
    }

    void Speichern<T>(string datei, T wert)
    {
        Directory.CreateDirectory(_ordner);
        var pfad = Path.Combine(_ordner, datei);
        var neu = pfad + ".neu";
        File.WriteAllText(neu, JsonSerializer.Serialize(wert, Format));
        File.Move(neu, pfad, overwrite: true); // erst ganz schreiben, dann ersetzen: kein halber Stand bei Stromausfall
    }

    public void NotizenSpeichern() => Speichern("notizen.json", Notizen);
    public void MakrosSpeichern() => Speichern("befehle.json", Makros);
    public void ErinnerungenSpeichern() => Speichern("erinnerungen.json", Erinnerungen);

    public static string ListenName(string ziel) => ziel == "einkauf" ? "Einkaufsliste" : "Notizen";

    /// <summary>Der eigene Befehl zu einem Satz, oder null. Der Satz muss einem Auslöser entsprechen
    /// (ohne Anrede, Groß/klein und Satzzeichen egal).</summary>
    public Makro? MakroFuer(string satz)
    {
        var s = Normal(Verstehen.Sauber(satz));
        if (s.Length == 0) return null;
        foreach (var m in Makros)
        {
            foreach (var a in m.Ausloeser.Append(m.Name))
            {
                var n = Normal(a);
                if (n.Length > 0 && (s == n || s == "starte " + n || s == n + " an" || s == "aktiviere " + n || s == n + " starten"))
                    return m;
            }
        }
        return null;
    }

    static string Normal(string s) => Regex.Replace(AppSuche.Norm(s), @"\s+", " ").Trim();
}
