namespace JarvisLite;

/// <summary>Was Jarvis tun soll. Ziel ist je nach Art ein Programm, ein Ordner, ein Suchtext oder eine Rechnung.</summary>
public enum Art
{
    Unbekannt,
    Oeffnen,
    Schliessen,
    Webseite,
    Ordner,
    Einstellungen,
    Suche,
    YouTube,
    Lauter,
    Leiser,
    Stumm,
    TonAn,
    Lautstaerke,
    Medien,
    Zeit,
    Datum,
    Timer,
    Rechnen,
    Screenshot,
    Sperren,
    Herunterfahren,
    Neustart,
    Energiesparen,
    Abbrechen,
    Desktop,
    Hilfe,
    Hallo,
    Danke,
    WerBistDu,
    Witz,
}

/// <param name="Art">Was zu tun ist.</param>
/// <param name="Ziel">Programm, Ordner, Adresse, Suchtext, Rechnung oder Medien-Taste ("pause", "weiter", "naechstes", "vorheriges").</param>
/// <param name="Zahl">Lautstärke in Prozent oder Timer in Sekunden.</param>
/// <param name="Text">Wozu der Timer ist ("Pizza"), sonst leer.</param>
public sealed record Befehl(Art Art, string Ziel = "", int Zahl = 0, string Text = "")
{
    public static readonly Befehl Nichts = new(Art.Unbekannt);
}
