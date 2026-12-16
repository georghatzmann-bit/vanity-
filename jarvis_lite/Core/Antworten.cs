using System.Globalization;

namespace JarvisLite;

/// <summary>Was Jarvis sagt, wenn er nichts am PC tun muss.</summary>
public static class Antworten
{
    static readonly CultureInfo De = CultureInfo.GetCultureInfo("de-DE");

    public static string Zeit(DateTime jetzt) =>
        jetzt.Minute == 0 ? $"Es ist {jetzt.Hour} Uhr." : $"Es ist {jetzt.Hour} Uhr {jetzt.Minute}.";

    public static string Datum(DateTime jetzt) =>
        $"Heute ist {jetzt.ToString("dddd", De)}, der {jetzt.Day}. {jetzt.ToString("MMMM", De)} {jetzt.Year}.";

    /// <summary>"5 Minuten", "1 Stunde und 30 Minuten", "45 Sekunden".</summary>
    public static string Dauer(int sekunden)
    {
        var teile = new List<string>();
        var h = sekunden / 3600;
        var m = sekunden % 3600 / 60;
        var s = sekunden % 60;
        if (h > 0) teile.Add(h == 1 ? "1 Stunde" : $"{h} Stunden");
        if (m > 0) teile.Add(m == 1 ? "1 Minute" : $"{m} Minuten");
        if (s > 0 && h == 0) teile.Add(s == 1 ? "1 Sekunde" : $"{s} Sekunden");
        return teile.Count == 0 ? "0 Sekunden" : string.Join(" und ", teile);
    }

    public const string Hilfe =
        "Ich öffne und schließe Programme, Ordner und Webseiten, stelle die Lautstärke, sage Uhrzeit und Datum, " +
        "stelle Timer, rechne, suche im Internet, mache Screenshots und sperre oder fahre den PC herunter. " +
        "Sag zum Beispiel: Jarvis, öffne Spotify.";

    public static readonly string[] Witze =
    {
        "Warum können Geister so schlecht lügen? Weil man durch sie hindurchsieht.",
        "Treffen sich zwei Magneten. Sagt der eine: Was soll ich heute bloß anziehen?",
        "Was macht ein Pirat am Computer? Er drückt die Enter-Taste.",
        "Warum ging der Computer zum Arzt? Er hatte einen Virus.",
        "Wie nennt man einen Bumerang, der nicht zurückkommt? Stock.",
    };
}
