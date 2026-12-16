using System.Globalization;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Deutsche Zahlwörter, wie die Spracherkennung sie schreibt ("fünfundzwanzig", "hundertzwanzig").</summary>
public static class Zahlen
{
    static readonly Dictionary<string, int> Einer = new()
    {
        ["null"] = 0, ["ein"] = 1, ["eins"] = 1, ["eine"] = 1, ["einen"] = 1, ["einer"] = 1, ["zwei"] = 2, ["zwo"] = 2,
        ["drei"] = 3, ["vier"] = 4, ["fünf"] = 5, ["sechs"] = 6, ["sieben"] = 7, ["acht"] = 8, ["neun"] = 9,
        ["zehn"] = 10, ["elf"] = 11, ["zwölf"] = 12, ["dreizehn"] = 13, ["vierzehn"] = 14, ["fünfzehn"] = 15,
        ["sechzehn"] = 16, ["siebzehn"] = 17, ["achtzehn"] = 18, ["neunzehn"] = 19,
    };

    static readonly Dictionary<string, int> Zehner = new()
    {
        ["zwanzig"] = 20, ["dreißig"] = 30, ["dreissig"] = 30, ["vierzig"] = 40, ["fünfzig"] = 50,
        ["sechzig"] = 60, ["siebzig"] = 70, ["achtzig"] = 80, ["neunzig"] = 90,
    };

    /// <summary>Ein Wort oder eine Ziffernfolge als Zahl, sonst null. "fünfundzwanzig" = 25, "zweihundertdrei" = 203.</summary>
    public static int? Wort(string wort)
    {
        var w = wort.Trim().ToLowerInvariant();
        if (w.Length == 0) return null;
        if (int.TryParse(w, NumberStyles.Integer, CultureInfo.InvariantCulture, out var ziffern)) return ziffern;
        if (w == "hundert" || w == "einhundert") return 100;
        if (w == "tausend" || w == "eintausend") return 1000;
        var tausend = w.IndexOf("tausend", StringComparison.Ordinal);
        if (tausend >= 0)
        {
            var vorne = tausend == 0 ? 1 : Unter1000(w[..tausend]);
            var hinten = w[(tausend + 7)..];
            var rest = hinten.Length == 0 ? 0 : Unter1000(hinten);
            return vorne is null || rest is null ? null : vorne * 1000 + rest;
        }
        return Unter1000(w);
    }

    static int? Unter1000(string w)
    {
        if (w.Length == 0) return 0;
        var hundert = w.IndexOf("hundert", StringComparison.Ordinal);
        if (hundert >= 0)
        {
            var vorne = hundert == 0 ? 1 : Unter100(w[..hundert]);
            var rest = Unter100(w[(hundert + 7)..]);
            return vorne is null || rest is null ? null : vorne * 100 + rest;
        }
        return Unter100(w);
    }

    static int? Unter100(string w)
    {
        if (w.Length == 0) return 0;
        if (w.StartsWith("und", StringComparison.Ordinal)) w = w[3..]; // "hundertundfünf"
        if (Einer.TryGetValue(w, out var e)) return e;
        if (Zehner.TryGetValue(w, out var z)) return z;
        var und = w.IndexOf("und", StringComparison.Ordinal);
        if (und > 0 && Einer.TryGetValue(w[..und], out var vorne) && vorne < 10 && Zehner.TryGetValue(w[(und + 3)..], out var hinten))
            return hinten + vorne; // "fünfundzwanzig"
        return null;
    }

    /// <summary>"erster" = 1, "dritten" = 3, "vierundzwanzigster" = 24, sonst null.</summary>
    public static int? Ordnung(string wort)
    {
        var w = wort.Trim().ToLowerInvariant();
        var m = Regex.Match(w, "^(.+?)(?:sten|ster|stes|ste|ten|ter|tes|te)$");
        if (!m.Success) return null;
        var stamm = m.Groups[1].Value;
        var fest = stamm switch { "er" or "ers" => 1, "drit" => 3, "sieb" => 7, "ach" => 8, _ => (int?)null };
        return fest ?? Wort(stamm);
    }

    /// <summary>Ersetzt Zahlwörter im Satz durch Ziffern: "timer fünf minuten" → "timer 5 minuten".
    /// "ein"/"eine"/"einen" bleiben, außer vor einer Zeiteinheit ("eine minute" → "1 minute").</summary>
    public static string Ziffern(string satz)
    {
        var woerter = satz.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        for (var i = 0; i < woerter.Length; i++)
        {
            var w = woerter[i];
            if (w is "ein" or "eine" or "einen" or "einer")
            {
                var naechstes = i + 1 < woerter.Length ? woerter[i + 1] : "";
                if (!Regex.IsMatch(naechstes, "^(sekunde|minute|stunde|viertelstunde)")) continue;
            }
            var zahl = Wort(w);
            // Ordnungszahl vor einem Monat: "vierundzwanzigster dezember" → "24 dezember"
            if (zahl is null && i + 1 < woerter.Length && Regex.IsMatch(woerter[i + 1], "^(?:januar|februar|märz|april|mai|juni|juli|august|september|oktober|november|dezember)$"))
                zahl = Ordnung(w);
            if (zahl is not null) woerter[i] = zahl.Value.ToString(CultureInfo.InvariantCulture);
        }
        return string.Join(' ', woerter);
    }
}
