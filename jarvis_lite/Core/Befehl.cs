namespace JarvisLite;

/// <summary>Was Jarvis tun soll. Ziel ist je nach Art ein Programm, ein Ordner, ein Suchtext, eine Rechnung,
/// ein Zeitpunkt (ISO) oder eine Liste.</summary>
public enum Art
{
    Unbekannt,
    // Programme, Ordner, Web
    Oeffnen,
    Schliessen,
    Wechseln,
    OffeneProgramme,
    Webseite,
    Ordner,
    Einstellungen,
    Suche,
    YouTube,
    Wetter,
    Uebersetzen,
    DateiSuchen,
    LetzterDownload,
    // Ton und Medien
    Lauter,
    Leiser,
    Stumm,
    TonAn,
    Lautstaerke,
    Medien,
    // Zeit
    Zeit,
    Datum,
    Timer,
    Erinnerung,
    Wecker,
    StoppuhrStart,
    StoppuhrStopp,
    Pomodoro,
    TageBis,
    Wochentag,
    // Rechnen und Wissen
    Rechnen,
    Umrechnen,
    Muenze,
    Wuerfel,
    Zufallszahl,
    // Fenster
    FensterLinks,
    FensterRechts,
    Maximieren,
    Minimieren,
    FensterSchliessen,
    Desktop,
    // PC
    Screenshot,
    Ausschnitt,
    Sperren,
    Herunterfahren,
    Neustart,
    Energiesparen,
    Abmelden,
    BildschirmAus,
    Helligkeit,
    Dunkelmodus,
    Hellmodus,
    Papierkorb,
    Akku,
    Speicherplatz,
    Auslastung,
    Laufzeit,
    IpAdresse,
    // Text
    Notiz,
    NotizenLesen,
    NotizenLoeschen,
    Zwischenablage,
    Diktat,
    Tippen,
    // Gespräch
    Abbrechen,
    Ja,
    Nein,
    Wiederholen,
    WasGesagt,
    Hilfe,
    Hallo,
    Danke,
    WerBistDu,
    Witz,
}

/// <param name="Art">Was zu tun ist.</param>
/// <param name="Ziel">Programm, Ordner, Adresse, Suchtext, Rechnung, Zeitpunkt (ISO), Liste oder Medien-Taste.</param>
/// <param name="Zahl">Lautstärke, Helligkeit oder Sekunden.</param>
/// <param name="Text">Zusatz: wozu der Timer ist, was notiert wird, was getippt wird.</param>
public sealed record Befehl(Art Art, string Ziel = "", int Zahl = 0, string Text = "")
{
    public static readonly Befehl Nichts = new(Art.Unbekannt);

    /// <summary>Befehle, die erst nach einem "Ja" ausgeführt werden.</summary>
    public bool BrauchtJa => Art is Art.Papierkorb or Art.Abmelden or Art.NotizenLoeschen;
}
