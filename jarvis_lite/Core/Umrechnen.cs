using System.Globalization;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Einheiten umrechnen, offline: "5 Meilen in Kilometer", "100 Fahrenheit in Celsius", "2 Pfund in Gramm".</summary>
public static class Umrechnen
{
    const RegexOptions O = RegexOptions.CultureInvariant;

    sealed record Einheit(string Name, string Gruppe, double Faktor, double Versatz = 0);

    // Faktor auf die Grundeinheit der Gruppe (Meter, Gramm, Liter, Sekunde, Byte, m/s); Temperatur über Versatz (auf Kelvin)
    static readonly (string Muster, Einheit E)[] Einheiten =
    {
        ("kilometer|km", new("Kilometer", "länge", 1000)),
        ("meter|m", new("Meter", "länge", 1)),
        ("zentimeter|cm", new("Zentimeter", "länge", 0.01)),
        ("millimeter|mm", new("Millimeter", "länge", 0.001)),
        ("meilen|meile|miles|mile", new("Meilen", "länge", 1609.344)),
        ("fuß|fuss|feet|foot", new("Fuß", "länge", 0.3048)),
        ("zoll|inch|inches", new("Zoll", "länge", 0.0254)),
        ("yard|yards", new("Yard", "länge", 0.9144)),
        ("tonnen|tonne", new("Tonnen", "gewicht", 1_000_000)),
        ("kilogramm|kilo|kg", new("Kilogramm", "gewicht", 1000)),
        ("gramm|g", new("Gramm", "gewicht", 1)),
        ("milligramm|mg", new("Milligramm", "gewicht", 0.001)),
        ("pfund|pounds|pound|lbs|lb", new("Pfund (US)", "gewicht", 453.59237)),
        ("unzen|unze|ounces|ounce|oz", new("Unzen", "gewicht", 28.349523125)),
        ("liter|l", new("Liter", "volumen", 1)),
        ("milliliter|ml", new("Milliliter", "volumen", 0.001)),
        ("gallonen|gallone|gallons|gallon", new("Gallonen", "volumen", 3.785411784)),
        ("tassen|tasse|cups|cup", new("Tassen", "volumen", 0.2365882365)),
        ("grad celsius|celsius", new("Grad Celsius", "temperatur", 1, 273.15)),
        ("grad fahrenheit|fahrenheit", new("Grad Fahrenheit", "temperatur", 5.0 / 9, 459.67 * 5 / 9)),
        ("kelvin", new("Kelvin", "temperatur", 1, 0)),
        ("tagen|tage|tag", new("Tage", "zeit", 86400)),
        ("stunden|stunde|h", new("Stunden", "zeit", 3600)),
        ("minuten|minute|min", new("Minuten", "zeit", 60)),
        ("sekunden|sekunde|sek", new("Sekunden", "zeit", 1)),
        ("wochen|woche", new("Wochen", "zeit", 604800)),
        ("terabyte|tb", new("Terabyte", "daten", 1024d * 1024 * 1024 * 1024)),
        ("gigabyte|gb", new("Gigabyte", "daten", 1024d * 1024 * 1024)),
        ("megabyte|mb", new("Megabyte", "daten", 1024d * 1024)),
        ("kilobyte|kb", new("Kilobyte", "daten", 1024)),
        ("kilometer pro stunde|stundenkilometer|kmh|km/h", new("km/h", "tempo", 1 / 3.6)),
        ("meilen pro stunde|mph", new("Meilen pro Stunde", "tempo", 0.44704)),
        ("meter pro sekunde|m/s", new("Meter pro Sekunde", "tempo", 1)),
        ("knoten", new("Knoten", "tempo", 0.514444)),
    };

    static Einheit? Finde(string wort)
    {
        var w = wort.Trim();
        foreach (var (muster, e) in Einheiten)
            if (Regex.IsMatch(w, $"^(?:{muster})$", O)) return e;
        return null;
    }

    static readonly string AlleMuster = string.Join("|", Einheiten.OrderByDescending(e => e.Muster.Length).Select(e => e.Muster));

    /// <summary>Die Antwort ("5 Meilen sind 8,05 Kilometer.") oder null, wenn es keine Umrechnung ist.
    /// Der Text muss klein geschrieben sein und Ziffern statt Zahlwörtern haben.</summary>
    public static string? Antwort(string text)
    {
        var m = Regex.Match(text, $@"(-?\d+(?:[.,]\d+)?) ({AlleMuster}) (?:in|zu|nach|sind wie viel|sind wieviel|in wie viel|in wieviel) ({AlleMuster})(?: um)?$", O);
        if (!m.Success)
        {
            m = Regex.Match(text, $@"wie viele? ({AlleMuster}) sind (-?\d+(?:[.,]\d+)?) ({AlleMuster})$", O);
            if (!m.Success) return null;
            return Rechne(m.Groups[2].Value, m.Groups[3].Value, m.Groups[1].Value);
        }
        return Rechne(m.Groups[1].Value, m.Groups[2].Value, m.Groups[3].Value);
    }

    static string? Rechne(string zahl, string von, string nach)
    {
        var a = Finde(von);
        var b = Finde(nach);
        if (a is null || b is null || a.Gruppe != b.Gruppe) return null;
        var wert = double.Parse(zahl.Replace(',', '.'), CultureInfo.InvariantCulture);
        var grund = wert * a.Faktor + a.Versatz;
        var ergebnis = (grund - b.Versatz) / b.Faktor;
        return $"{Zahl(wert)} {a.Name} sind {Zahl(ergebnis)} {b.Name}.";
    }

    static string Zahl(double w)
    {
        var de = CultureInfo.GetCultureInfo("de-DE");
        var abs = Math.Abs(w);
        return abs >= 100 ? Math.Round(w, 1).ToString("#,##0.#", de) : abs >= 1 ? Math.Round(w, 2).ToString("0.##", de) : Math.Round(w, 4).ToString("0.####", de);
    }
}
