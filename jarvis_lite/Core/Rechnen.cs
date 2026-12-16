using System.Globalization;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Kleine Rechnungen, wie man sie sagt: "fünf mal sieben", "100 geteilt durch 8", "20 prozent von 80",
/// "wurzel aus 144", "2 hoch 10".</summary>
public static class Rechnen
{
    /// <summary>Macht aus gesprochenen Wörtern eine Rechnung mit Zeichen ("5 mal 7" → "5*7"), oder null, wenn es keine ist.</summary>
    public static string? Ausdruck(string text)
    {
        var t = " " + Zahlen.Ziffern(text.ToLowerInvariant()) + " ";
        t = Regex.Replace(t, @"(\d),(\d)", "$1.$2"); // 2,5
        t = Regex.Replace(t, @" komma (\d+)", ".$1");
        t = Regex.Replace(t, @"(\d+(?:\.\d+)?) prozent von ", "$1/100*");
        t = Regex.Replace(t, @" (?:die )?(?:quadrat)?wurzel (?:aus|von) ", " √");
        t = Regex.Replace(t, @" (?:geteilt|dividiert) durch | durch | geteilt ", "/");
        t = Regex.Replace(t, @" (?:multipliziert mit|mal|x) ", "*");
        t = Regex.Replace(t, @" plus | und ", "+");
        t = Regex.Replace(t, @" minus | weniger ", "-");
        t = Regex.Replace(t, @" hoch ", "^");
        t = Regex.Replace(t, @" (?:zum quadrat|quadrat)", "^2");
        t = t.Replace("×", "*").Replace("÷", "/").Replace(":", "/");
        t = Regex.Replace(t, @"\s+", "");
        if (t.Length == 0 || !Regex.IsMatch(t, @"^[\d.+\-*/^√()]+$") || !Regex.IsMatch(t, @"\d")) return null;
        if (!Regex.IsMatch(t, @"[+\-*/^√]")) return null; // nur eine Zahl ist keine Rechnung
        return t;
    }

    /// <summary>Rechnet den Ausdruck aus ("5*7" → 35). null bei Unsinn oder Teilen durch null.</summary>
    public static double? Werte(string ausdruck)
    {
        try
        {
            var p = new Leser(ausdruck);
            var wert = p.Summe();
            if (p.Pos != ausdruck.Length || double.IsNaN(wert) || double.IsInfinity(wert)) return null;
            return wert;
        }
        catch (FormatException)
        {
            return null;
        }
    }

    /// <summary>Eine Zahl zum Vorlesen: 35, 12,5, 0,333.</summary>
    public static string Sprechbar(double wert)
    {
        var gerundet = Math.Round(wert, 3);
        return gerundet.ToString("0.###", CultureInfo.GetCultureInfo("de-DE"));
    }

    sealed class Leser(string text)
    {
        public int Pos;

        char Jetzt => Pos < text.Length ? text[Pos] : '\0';

        public double Summe()
        {
            var wert = Produkt();
            while (Jetzt is '+' or '-')
            {
                var op = text[Pos++];
                var rechts = Produkt();
                wert = op == '+' ? wert + rechts : wert - rechts;
            }
            return wert;
        }

        double Produkt()
        {
            var wert = Potenz();
            while (Jetzt is '*' or '/')
            {
                var op = text[Pos++];
                var rechts = Potenz();
                if (op == '/' && rechts == 0) throw new FormatException("durch null");
                wert = op == '*' ? wert * rechts : wert / rechts;
            }
            return wert;
        }

        double Potenz()
        {
            var basis = Einzeln();
            if (Jetzt == '^')
            {
                Pos++;
                return Math.Pow(basis, Potenz());
            }
            return basis;
        }

        double Einzeln()
        {
            if (Jetzt == '-') { Pos++; return -Einzeln(); }
            if (Jetzt == '+') { Pos++; return Einzeln(); }
            if (Jetzt == '√')
            {
                Pos++;
                var w = Einzeln();
                if (w < 0) throw new FormatException("Wurzel aus negativ");
                return Math.Sqrt(w);
            }
            if (Jetzt == '(')
            {
                Pos++;
                var w = Summe();
                if (Jetzt != ')') throw new FormatException("Klammer fehlt");
                Pos++;
                return w;
            }
            var start = Pos;
            while (char.IsDigit(Jetzt) || Jetzt == '.') Pos++;
            if (start == Pos) throw new FormatException("Zahl fehlt");
            return double.Parse(text[start..Pos], NumberStyles.Float, CultureInfo.InvariantCulture);
        }
    }
}
