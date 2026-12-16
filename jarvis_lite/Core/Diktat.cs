using System.Text;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Macht aus Gesprochenem schreibbaren Text: "hallo komma wie geht es dir fragezeichen" → "Hallo, wie geht es dir?".
/// Satzzeichen und Zeilen per Wort, Großschreibung am Satzanfang.</summary>
public static class Diktat
{
    const RegexOptions O = RegexOptions.CultureInvariant;

    static readonly (string Wort, string Zeichen)[] Zeichen =
    {
        ("neuer absatz", "\n\n"), ("neue zeile", "\n"), ("nächste zeile", "\n"), ("zeilenumbruch", "\n"),
        ("fragezeichen", "?"), ("ausrufezeichen", "!"), ("doppelpunkt", ":"), ("semikolon", ";"),
        ("bindestrich", "-"), ("komma", ","), ("punkt", "."), ("klammer auf", "("), ("klammer zu", ")"),
        ("anführungszeichen", "\""), ("smiley", ":)"),
    };

    /// <summary>Ist der Satz das Ende des Diktats ("Diktat beenden", "Ende Diktat", "Jarvis Stopp")?</summary>
    public static bool IstEnde(string text) =>
        Regex.IsMatch((text ?? "").ToLowerInvariant().Trim(),
            @"^(?:jarvis )?(?:diktat (?:beenden|ende|stopp|stop|aus)|ende (?:des )?diktat(?:s)?|beende (?:das )?diktat|stopp diktat|stop diktat|diktieren beenden|jarvis stopp|jarvis stop)$", O);

    /// <param name="erkannt">Was die Erkennung geschrieben hat (klein, ohne Satzzeichen).</param>
    /// <param name="satzanfang">Steht der Text am Satzanfang (groß schreiben)?</param>
    /// <returns>Der Text zum Tippen (mit Leerzeichen davor, wenn nötig) und ob danach ein neuer Satz beginnt.</returns>
    public static (string Text, bool Satzanfang) Formatieren(string erkannt, bool satzanfang, bool ersterTeil)
    {
        var t = " " + (erkannt ?? "").Trim().ToLowerInvariant() + " ";
        foreach (var (wort, zeichen) in Zeichen) t = Regex.Replace(t, $" {wort} ", " \u0001" + zeichen + "\u0001 ", O);
        var woerter = t.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var sb = new StringBuilder();
        var anfang = satzanfang;
        var erstes = true;
        foreach (var w in woerter)
        {
            if (w.StartsWith('\u0001'))
            {
                var z = w.Trim('\u0001');
                if (z.StartsWith('\n')) { sb.Append(z); anfang = true; erstes = true; continue; }
                if (z is "(" or "\"") { if (sb.Length > 0 || !ersterTeil) sb.Append(' '); sb.Append(z); erstes = true; continue; }
                sb.Append(z); // Satzzeichen ohne Leerzeichen davor
                if (z is "." or "?" or "!") anfang = true;
                continue;
            }
            var wort = anfang ? char.ToUpper(w[0]) + w[1..] : w;
            var letztes = sb.Length > 0 ? sb[^1] : ' ';
            if (sb.Length > 0 && letztes != '\n' && letztes != '(' && !(letztes == '"' && erstes)) sb.Append(' ');
            else if (sb.Length == 0 && !ersterTeil) sb.Append(' ');
            sb.Append(wort);
            anfang = false;
            erstes = false;
        }
        return (sb.ToString(), anfang);
    }
}
