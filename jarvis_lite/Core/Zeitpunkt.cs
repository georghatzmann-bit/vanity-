using System.Globalization;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Uhrzeiten und Tage, wie man sie sagt: "um 15 Uhr", "um halb 8", "um viertel nach 3", "morgen um 9",
/// "um 7 Uhr 30", "am 24.12.", "Weihnachten".</summary>
public static class Zeitpunkt
{
    const RegexOptions O = RegexOptions.CultureInvariant;
    static readonly CultureInfo De = CultureInfo.GetCultureInfo("de-DE");

    /// <summary>Der nächste passende Zeitpunkt nach jetzt, oder null. Ohne Tag: heute, oder morgen, wenn es schon vorbei ist.
    /// Ein Wecker ("weck mich um 7") meint morgens, eine Erinnerung am Nachmittag ("um 7") eher abends.
    /// Der Text muss schon Ziffern statt Zahlwörtern haben (Zahlen.Ziffern).</summary>
    public static DateTime? Wann(string text, DateTime jetzt, bool wecker = false)
    {
        var t = " " + text + " ";
        int stunde, minute = 0;
        Match m;
        if ((m = Regex.Match(t, @" um halb (\d{1,2})(?: uhr)? ", O)).Success)
        {
            stunde = int.Parse(m.Groups[1].Value) - 1;
            minute = 30;
        }
        else if ((m = Regex.Match(t, @" um viertel nach (\d{1,2})(?: uhr)? ", O)).Success)
        {
            stunde = int.Parse(m.Groups[1].Value);
            minute = 15;
        }
        else if ((m = Regex.Match(t, @" um (?:dreiviertel|viertel vor) (\d{1,2})(?: uhr)? ", O)).Success)
        {
            stunde = int.Parse(m.Groups[1].Value) - 1;
            minute = 45;
        }
        else if ((m = Regex.Match(t, @" um (\d{1,2})[:.](\d{2})(?: uhr)? ", O)).Success)
        {
            stunde = int.Parse(m.Groups[1].Value);
            minute = int.Parse(m.Groups[2].Value);
        }
        else if ((m = Regex.Match(t, @" (?:um|auf|für) (\d{1,2}) uhr(?: (\d{1,2}))? ", O)).Success
                 || (m = Regex.Match(t, @" um (\d{1,2})(?: (\d{1,2}))? ", O)).Success)
        {
            stunde = int.Parse(m.Groups[1].Value);
            if (m.Groups[2].Success && m.Groups[2].Value.Length > 0) minute = int.Parse(m.Groups[2].Value);
        }
        else return null;

        if (stunde < 0) stunde += 24;
        if (stunde > 23 || minute > 59) return null;
        var abends = Regex.IsMatch(t, @" (?:abends|am abend|nachmittags|am nachmittag|heute abend|morgen abend|nachts) ", O);
        if (abends && stunde < 12) stunde += 12;

        var tag = jetzt.Date;
        var festerTag = false;
        if (Regex.IsMatch(t, @" übermorgen ", O)) { tag = tag.AddDays(2); festerTag = true; }
        else if (Regex.IsMatch(t, @" morgen ", O)) { tag = tag.AddDays(1); festerTag = true; } // auch "morgen früh"
        else if (Regex.IsMatch(t, @" heute ", O)) festerTag = true;

        var ziel = tag.AddHours(stunde).AddMinutes(minute);
        if (!festerTag && ziel <= jetzt)
        {
            // "um 7" am Nachmittag: eher 19 Uhr als morgen früh, wenn das noch kommt
            if (!wecker && stunde < 12 && !Regex.IsMatch(t, @" (?:früh|morgens|am morgen|vormittags) ", O) && ziel.AddHours(12) > jetzt) ziel = ziel.AddHours(12);
            else ziel = ziel.AddDays(1);
        }
        return ziel;
    }

    /// <summary>"morgen um 9:00", "heute um 15:30", "am Freitag um 8:00".</summary>
    public static string Beschreiben(DateTime wann, DateTime jetzt)
    {
        var uhr = wann.Minute == 0 ? $"{wann.Hour} Uhr" : $"{wann.Hour}:{wann.Minute:00} Uhr";
        var tage = (wann.Date - jetzt.Date).Days;
        return tage switch
        {
            0 => $"heute um {uhr}",
            1 => $"morgen um {uhr}",
            2 => $"übermorgen um {uhr}",
            < 7 => $"am {wann.ToString("dddd", De)} um {uhr}",
            _ => $"am {wann:dd.MM.} um {uhr}",
        };
    }

    /// <summary>Ein Tag aus dem Satz: "Weihnachten", "Silvester", "Ostern", "24.12.", "3. Mai", "den 3.5.2027". Der nächste nach heute.</summary>
    public static DateTime? Tag(string text, DateTime jetzt)
    {
        var t = " " + text + " ";
        var heute = jetzt.Date;
        DateTime Naechster(int monat, int tag)
        {
            var d = new DateTime(heute.Year, monat, Math.Min(tag, DateTime.DaysInMonth(heute.Year, monat)));
            return d < heute ? new DateTime(heute.Year + 1, monat, Math.Min(tag, DateTime.DaysInMonth(heute.Year + 1, monat))) : d;
        }
        if (Regex.IsMatch(t, @" (?:heilig ?abend|weihnachten) ", O)) return Naechster(12, 24);
        if (Regex.IsMatch(t, @" silvester ", O)) return Naechster(12, 31);
        if (Regex.IsMatch(t, @" neujahr ", O)) return Naechster(1, 1);
        if (Regex.IsMatch(t, @" valentinstag ", O)) return Naechster(2, 14);
        if (Regex.IsMatch(t, @" halloween ", O)) return Naechster(10, 31);
        if (Regex.IsMatch(t, @" ostern ", O))
        {
            var o = Ostern(heute.Year);
            return o < heute ? Ostern(heute.Year + 1) : o;
        }
        var m = Regex.Match(t, @" (\d{1,2})\.(\d{1,2})\.?(\d{4})? ", O);
        if (m.Success)
        {
            var tag = int.Parse(m.Groups[1].Value);
            var monat = int.Parse(m.Groups[2].Value);
            if (monat is < 1 or > 12 || tag < 1 || tag > 31) return null;
            if (m.Groups[3].Success)
            {
                var jahr = int.Parse(m.Groups[3].Value);
                return tag <= DateTime.DaysInMonth(jahr, monat) ? new DateTime(jahr, monat, tag) : null;
            }
            return Naechster(monat, tag);
        }
        m = Regex.Match(t, @" (\d{1,2})\.? (januar|februar|märz|maerz|april|mai|juni|juli|august|september|oktober|november|dezember)(?: (\d{4}))? ", O);
        if (m.Success)
        {
            var monat = Array.IndexOf(Monate, m.Groups[2].Value.Replace("maerz", "märz")) + 1;
            var tag = int.Parse(m.Groups[1].Value);
            if (m.Groups[3].Success) return new DateTime(int.Parse(m.Groups[3].Value), monat, Math.Min(tag, DateTime.DaysInMonth(int.Parse(m.Groups[3].Value), monat)));
            return Naechster(monat, tag);
        }
        return null;
    }

    static readonly string[] Monate = { "januar", "februar", "märz", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "dezember" };

    /// <summary>Ostersonntag (Gauß).</summary>
    public static DateTime Ostern(int jahr)
    {
        var a = jahr % 19;
        var b = jahr / 100;
        var c = jahr % 100;
        var d = b / 4;
        var e = b % 4;
        var f = (b + 8) / 25;
        var g = (b - f + 1) / 3;
        var h = (19 * a + b - d - g + 15) % 30;
        var i = c / 4;
        var k = c % 4;
        var l = (32 + 2 * e + 2 * i - h - k) % 7;
        var m = (a + 11 * h + 22 * l) / 451;
        var monat = (h + l - 7 * m + 114) / 31;
        var tag = (h + l - 7 * m + 114) % 31 + 1;
        return new DateTime(jahr, monat, tag);
    }
}
