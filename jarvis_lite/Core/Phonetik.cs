using System.Text;

namespace JarvisLite;

/// <summary>Kölner Phonetik: gleich klingende Wörter bekommen denselben Code ("Spotifei" und "Spotify" → "8123").
/// Hilft, wenn die Spracherkennung einen Programmnamen nach Gehör falsch schreibt.</summary>
public static class Phonetik
{
    public static string Code(string wort)
    {
        var w = (wort ?? "").ToLowerInvariant().Replace("ä", "a").Replace("ö", "o").Replace("ü", "u").Replace("ß", "s");
        var b = new StringBuilder();
        foreach (var c in w) if (c is >= 'a' and <= 'z') b.Append(c);
        var s = b.ToString();
        if (s.Length == 0) return "";
        var roh = new StringBuilder();
        for (var i = 0; i < s.Length; i++)
        {
            var c = s[i];
            var vor = i > 0 ? s[i - 1] : '\0';
            var nach = i + 1 < s.Length ? s[i + 1] : '\0';
            string code = c switch
            {
                'a' or 'e' or 'i' or 'j' or 'o' or 'u' or 'y' => "0",
                'h' => "",
                'b' => "1",
                'p' => nach == 'h' ? "3" : "1",
                'd' or 't' => nach is 'c' or 's' or 'z' ? "8" : "2",
                'f' or 'v' or 'w' => "3",
                'g' or 'k' or 'q' => "4",
                'c' when i == 0 => nach is 'a' or 'h' or 'k' or 'l' or 'o' or 'q' or 'r' or 'u' or 'x' ? "4" : "8",
                'c' => vor is 's' or 'z' ? "8" : nach is 'a' or 'h' or 'k' or 'o' or 'q' or 'u' or 'x' ? "4" : "8",
                'x' => vor is 'c' or 'k' or 'q' ? "8" : "48",
                'l' => "5",
                'm' or 'n' => "6",
                'r' => "7",
                's' or 'z' => "8",
                _ => "",
            };
            roh.Append(code);
        }
        // doppelte Ziffern zusammenfassen, Nullen außer am Anfang weg
        var ergebnis = new StringBuilder();
        for (var i = 0; i < roh.Length; i++)
        {
            if (i > 0 && roh[i] == roh[i - 1]) continue;
            if (roh[i] == '0' && ergebnis.Length > 0) continue;
            ergebnis.Append(roh[i]);
        }
        return ergebnis.ToString();
    }

    /// <summary>Klingen zwei Namen gleich? (Code ohne Leerzeichen verglichen, mindestens 3 Ziffern)</summary>
    public static bool Gleich(string a, string b)
    {
        var ca = Code(a.Replace(" ", ""));
        var cb = Code(b.Replace(" ", ""));
        return ca.Length >= 3 && ca == cb;
    }
}
