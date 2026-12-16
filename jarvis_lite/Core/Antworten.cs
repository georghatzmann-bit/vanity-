using System.Globalization;
using System.Text.RegularExpressions;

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
        "Ich öffne, schließe und wechsle Programme, steuere Fenster, Lautstärke, Musik, Helligkeit und Dunkelmodus, " +
        "stelle Timer, Wecker und Erinnerungen, führe Notizen und deine Einkaufsliste, diktiere in jedes Programm, " +
        "rechne und rechne um, finde Dateien und sage dir Akku, Speicher und Auslastung. " +
        "Und deine eigenen Befehle, zum Beispiel Zockmodus. Sag einfach: Jarvis, öffne Spotify.";

    /// <summary>"Bis Weihnachten sind es noch 8 Tage, am Donnerstag, 24. Dezember."</summary>
    public static string TageBis(DateTime ziel, DateTime jetzt, string was)
    {
        var tage = (ziel.Date - jetzt.Date).Days;
        var name = Regex.IsMatch(was, @"^\d") ? $"zum {ziel.Day}. {ziel.ToString("MMMM", De)}" : Gross(was);
        var tag = $"{ziel.ToString("dddd", De)}, {ziel.Day}. {ziel.ToString("MMMM", De)}";
        if (tage == 0) return $"{(Regex.IsMatch(was, @"^\d") ? "Das" : Gross(was))} ist heute!";
        if (tage == 1) return $"{(Regex.IsMatch(was, @"^\d") ? "Das" : Gross(was))} ist schon morgen, am {tag}.";
        return Regex.IsMatch(was, @"^\d") ? $"Bis {name} sind es noch {tage} Tage." : $"Bis {name} sind es noch {tage} Tage, am {tag}.";
    }

    public static string Wochentag(DateTime tag) => $"Der {tag.Day}. {tag.ToString("MMMM", De)} {tag.Year} ist ein {tag.ToString("dddd", De)}.";

    /// <summary>"3 Stunden und 12 Minuten", "2 Tage und 4 Stunden".</summary>
    public static string Laufzeit(TimeSpan dauer)
    {
        if (dauer.TotalDays >= 1)
        {
            var d = (int)dauer.TotalDays;
            return $"{d} {(d == 1 ? "Tag" : "Tage")} und {dauer.Hours} {(dauer.Hours == 1 ? "Stunde" : "Stunden")}";
        }
        return Dauer((int)dauer.TotalSeconds / 60 * 60 + (dauer.TotalMinutes < 1 ? (int)dauer.TotalSeconds : 0));
    }

    /// <summary>Speichergröße zum Vorlesen: "123 Gigabyte", "1,5 Terabyte".</summary>
    public static string Groesse(long bytes)
    {
        double gb = bytes / 1024d / 1024 / 1024;
        if (gb >= 1000) return $"{Math.Round(gb / 1024, 1).ToString("0.#", De)} Terabyte";
        if (gb >= 10) return $"{Math.Round(gb)} Gigabyte";
        if (gb >= 1) return $"{Math.Round(gb, 1).ToString("0.#", De)} Gigabyte";
        return $"{Math.Round(bytes / 1024d / 1024)} Megabyte";
    }

    static string Gross(string s) => s.Length == 0 ? s : char.ToUpper(s[0]) + s[1..];

    public static readonly string[] Witze =
    {
        "Warum können Geister so schlecht lügen? Weil man durch sie hindurchsieht.",
        "Treffen sich zwei Magneten. Sagt der eine: Was soll ich heute bloß anziehen?",
        "Was macht ein Pirat am Computer? Er drückt die Enter-Taste.",
        "Warum ging der Computer zum Arzt? Er hatte einen Virus.",
        "Wie nennt man einen Bumerang, der nicht zurückkommt? Stock.",
        "Was ist grün und klopft an die Tür? Ein Klopfsalat.",
        "Ich wollte einen Witz über Ladekabel machen, aber der zieht nicht.",
        "Warum hat das Mathebuch schlechte Laune? Es hat zu viele Probleme.",
        "Was macht ein Clown im Büro? Faxen.",
    };
}
