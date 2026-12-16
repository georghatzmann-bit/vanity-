using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Macht aus einem gesprochenen oder getippten Satz einen Befehl. Ganz ohne Internet und ohne KI: feste
/// deutsche Satzmuster, so wie man mit Jarvis redet ("Öffne Spotify", "Mach lauter", "Timer fünf Minuten").</summary>
public static class Verstehen
{
    const RegexOptions O = RegexOptions.CultureInvariant;

    /// <summary>Webseiten, die "Öffne YouTube" direkt im Browser aufmacht.</summary>
    public static readonly Dictionary<string, string> Webseiten = new()
    {
        ["youtube"] = "https://www.youtube.com", ["google"] = "https://www.google.com", ["netflix"] = "https://www.netflix.com",
        ["twitch"] = "https://www.twitch.tv", ["gmail"] = "https://mail.google.com", ["chatgpt"] = "https://chatgpt.com",
        ["amazon"] = "https://www.amazon.de", ["instagram"] = "https://www.instagram.com", ["tiktok"] = "https://www.tiktok.com",
        ["wikipedia"] = "https://de.wikipedia.org", ["reddit"] = "https://www.reddit.com", ["github"] = "https://github.com",
        ["ebay"] = "https://www.ebay.de", ["twitter"] = "https://x.com", ["facebook"] = "https://www.facebook.com",
        ["google maps"] = "https://maps.google.com", ["maps"] = "https://maps.google.com", ["wetter"] = "https://wetter.com",
    };

    /// <summary>Ordner, die "Öffne Downloads" im Explorer zeigt (Wert = Windows-Kurzname).</summary>
    public static readonly Dictionary<string, string> Ordner = new()
    {
        ["downloads"] = "Downloads", ["download"] = "Downloads", ["dokumente"] = "Documents", ["dokument"] = "Documents",
        ["bilder"] = "Pictures", ["fotos"] = "Pictures", ["musik"] = "Music", ["videos"] = "Videos", ["desktop"] = "Desktop",
        ["schreibtisch"] = "Desktop",
    };

    /// <summary>Windows-Einstellungen nach Stichwort.</summary>
    public static readonly (string Muster, string Ziel)[] Einstellungen =
    {
        ("bluetooth", "ms-settings:bluetooth"), ("wlan|wifi|wi fi|netzwerk|internet", "ms-settings:network-wifi"),
        ("sound|ton|audio|lautsprecher", "ms-settings:sound"), ("bildschirm|anzeige|display|helligkeit", "ms-settings:display"),
        ("update|updates|windows update", "ms-settings:windowsupdate"), ("apps|programme", "ms-settings:appsfeatures"),
        ("hintergrund|design|personalisierung", "ms-settings:personalization-background"), ("maus", "ms-settings:mousetouchpad"),
        ("datenschutz|mikrofon", "ms-settings:privacy-microphone"), ("energie|akku|strom", "ms-settings:powersleep"),
    };

    /// <summary>Der Satz ohne Anrede und Füllwörter, klein geschrieben, ohne Satzzeichen.</summary>
    public static string Sauber(string text)
    {
        var t = (text ?? "").ToLowerInvariant();
        t = Regex.Replace(t, @"[,!?;:„“""'»«()\[\]]|(?<![\p{L}\d])\.|\.(?![\p{L}\d])", " ", O); // "youtube.com" bleibt
        t = Regex.Replace(t, @"(\p{L}) punkt (de|com|org|net|at|ch|tv|io|eu)\b", "$1.$2", O); // gesprochen: "golem punkt de"
        t = Regex.Replace(t, @"\s+", " ", O).Trim();
        t = Regex.Replace(t, @"^(?:(?:hey|hallo|okay|ok|hi) )?jarvis\b ?", "", O);
        for (var i = 0; i < 3; i++)
            t = Regex.Replace(t, @"^(?:bitte|mal|jetzt|und|also|kannst du(?: mir)?|könntest du(?: mir)?|würdest du|kannst du bitte|ich möchte(?: dass du)?|ich will) ", "", O);
        t = Regex.Replace(t, @" (?:bitte|mal|für mich|danke)$", "", O);
        return t.Trim();
    }

    /// <summary>Kommt das Wachwort vor? Gibt den Rest danach zurück (leer, wenn nur "Jarvis" gesagt wurde), sonst null.</summary>
    public static string? NachWachwort(string erkannt)
    {
        var t = " " + (erkannt ?? "").ToLowerInvariant().Trim() + " ";
        var m = Regex.Match(t, @" (?:jarvis|jarvi|jarwis|tschavis|dschawis) ", O);
        return m.Success ? t[(m.Index + m.Length)..].Trim() : null;
    }

    public static Befehl Lies(string text)
    {
        var t = Sauber(text);
        if (t.Length == 0) return Befehl.Nichts;
        var z = Zahlen.Ziffern(t);

        // Gespräch
        if (Regex.IsMatch(t, @"^(?:was kannst du(?: alles)?(?: machen)?|hilfe|welche befehle(?: gibt es| kennst du)?|was geht alles|was kann ich sagen)$", O))
            return new Befehl(Art.Hilfe);
        if (Regex.IsMatch(t, @"^(?:hallo|hi|hey|servus|moin|grüß dich|guten (?:morgen|tag|abend)|na)$", O)) return new Befehl(Art.Hallo);
        if (Regex.IsMatch(t, @"^(?:danke(?: dir| schön| sehr)?|dankeschön|vielen dank|merci)$", O)) return new Befehl(Art.Danke);
        if (Regex.IsMatch(t, @"^(?:wer bist du|wie heißt du|was bist du)$", O)) return new Befehl(Art.WerBistDu);
        if (Regex.IsMatch(t, @"(?:^| )witz(?:e)?(?: |$)", O)) return new Befehl(Art.Witz);

        // Abbrechen (Herunterfahren, Timer)
        if (Regex.IsMatch(t, @"^(?:abbrechen|abbruch|stopp|stop|halt|vergiss es|doch nicht|nicht herunterfahren|(?:den )?timer (?:aus|stopp|stoppen|abbrechen|löschen)|brich (?:das |es )?ab)$", O))
            return new Befehl(Art.Abbrechen);

        // Lautstärke
        var laut = Regex.Match(z, @"^(?:(?:stell|stelle|setz|setze|mach|mache) )?(?:die )?(?:lautstärke|volume|ton) (?:auf |zu )?(\d{1,3})(?: prozent)?$", O);
        if (laut.Success) return new Befehl(Art.Lautstaerke, Zahl: Math.Clamp(int.Parse(laut.Groups[1].Value), 0, 100));
        if (Regex.IsMatch(t, @"^(?:mach |mache |dreh |stell )?(?:den ton |die musik |es )?(?:viel |etwas |ein bisschen |noch )?lauter(?: machen| drehen| stellen)?$", O))
            return new Befehl(Art.Lauter, Zahl: t.Contains("viel") ? 4 : 2);
        if (Regex.IsMatch(t, @"^(?:mach |mache |dreh |stell )?(?:den ton |die musik |es )?(?:viel |etwas |ein bisschen |noch )?leiser(?: machen| drehen| stellen)?$", O))
            return new Befehl(Art.Leiser, Zahl: t.Contains("viel") ? 4 : 2);
        if (Regex.IsMatch(t, @"^(?:stumm|stummschalten|stumm schalten|mute|ton aus|(?:mach |schalte? )?(?:den )?ton (?:aus|stumm)|sei (?:mal )?(?:still|leise))$", O))
            return new Befehl(Art.Stumm);
        if (Regex.IsMatch(t, @"^(?:ton an|(?:mach |schalte? )?(?:den )?ton (?:wieder )?an|stumm aus|unmute|laut)$", O)) return new Befehl(Art.TonAn);

        // Musik und Videos (Medientasten)
        if (Regex.IsMatch(t, @"^(?:pause|pausieren|pausiere|(?:die )?musik (?:aus|stopp|stoppen|pause|pausieren)|stopp die musik|halt die musik an)$", O))
            return new Befehl(Art.Medien, "pause");
        if (Regex.IsMatch(t, @"^(?:weiter|play|abspielen|fortsetzen|(?:die )?musik (?:an|weiter|abspielen)|spiel weiter|mach weiter)$", O))
            return new Befehl(Art.Medien, "weiter");
        if (Regex.IsMatch(t, @"^(?:nächstes|nächster|das nächste|der nächste) (?:lied|song|titel|video)$|^(?:überspringen|skip|überspring (?:das|den)(?: lied| song)?)$", O))
            return new Befehl(Art.Medien, "naechstes");
        if (Regex.IsMatch(t, @"^(?:vorheriges|letztes|voriges|das vorherige|das letzte) (?:lied|song|titel|video)$", O))
            return new Befehl(Art.Medien, "vorheriges");

        // Zeit
        if (Regex.IsMatch(t, @"(?:wie spät|wie viel uhr|wieviel uhr|uhrzeit|was ist die zeit)", O)) return new Befehl(Art.Zeit);
        if (Regex.IsMatch(t, @"(?:welcher tag|welches datum|der wievielte|den wievielten|welcher wochentag|^datum$|was ist heute für ein tag|welchen tag haben wir)", O))
            return new Befehl(Art.Datum);

        // Timer
        var timer = TimerAus(z);
        if (timer is not null) return timer;

        // Rechnen
        var rechnung = Regex.Match(z, @"^(?:was ist|was sind|wie viel ist|wieviel ist|wie viel sind|was ergibt|was gibt|rechne|berechne|was macht) (.+)$", O);
        if (rechnung.Success)
        {
            var ausdruck = Rechnen.Ausdruck(rechnung.Groups[1].Value);
            if (ausdruck is not null) return new Befehl(Art.Rechnen, ausdruck);
        }
        var nackt = Rechnen.Ausdruck(z);
        if (nackt is not null && Regex.IsMatch(z, @"^\d", O)) return new Befehl(Art.Rechnen, nackt); // "5 mal 7"

        // System
        if (Regex.IsMatch(t, @"(?:screenshot|bildschirmfoto|bildschirm ?foto|foto vom bildschirm|bildschirmaufnahme)", O)) return new Befehl(Art.Screenshot);
        if (Regex.IsMatch(t, @"^(?:sperr(?:e)? (?:den |meinen )?(?:pc|computer|rechner|bildschirm)|(?:pc|computer|bildschirm) sperren|sperren|sperre alles|sperr alles)$", O))
            return new Befehl(Art.Sperren);
        if (Regex.IsMatch(t, @"^(?:fahr(?:e)? (?:den |meinen )?(?:pc|computer|rechner) ?(?:herunter|runter)|fahr (?:herunter|runter)|herunterfahren|runterfahren|(?:pc|computer|rechner) (?:herunterfahren|runterfahren|ausschalten|aus)|schalte? (?:den |meinen )?(?:pc|computer|rechner) aus|shutdown)$", O))
            return new Befehl(Art.Herunterfahren);
        if (Regex.IsMatch(t, @"^(?:neu ?starten|neustart|reboot|starte? (?:den |meinen )?(?:pc|computer|rechner) neu|(?:pc|computer|rechner) neu ?starten)$", O))
            return new Befehl(Art.Neustart);
        if (Regex.IsMatch(t, @"^(?:energiesparmodus|energie sparen|ruhezustand|schlafmodus|standby|geh schlafen|(?:pc|computer) schlafen legen)$", O))
            return new Befehl(Art.Energiesparen);
        if (Regex.IsMatch(t, @"^(?:zeig (?:mir )?den desktop|desktop anzeigen|alle fenster minimieren|minimier(?:e)? alles|alles minimieren)$", O))
            return new Befehl(Art.Desktop);

        // YouTube und Suche
        var yt = Regex.Match(t, @"^(?:spiel|spiele|zeig|zeige|such|suche|öffne)(?: mir)? (.+?) auf youtube$", O);
        if (yt.Success) return new Befehl(Art.YouTube, yt.Groups[1].Value);
        yt = Regex.Match(t, @"^(?:auf youtube|youtube)(?: suche| nach)? (.+)$", O);
        if (yt.Success && yt.Groups[1].Value.Split(' ').Length >= 1 && yt.Groups[1].Value != "öffnen") return new Befehl(Art.YouTube, yt.Groups[1].Value);
        var such = Regex.Match(t, @"^(?:such|suche|google|googel|schau)(?: mal)?(?: im internet| online| bei google| im netz)?(?: nach)? (.+?)(?: im internet| bei google| nach)?$", O);
        if (such.Success && such.Groups[1].Value is not ("youtube" or "google")) return new Befehl(Art.Suche, such.Groups[1].Value);
        var frage = Regex.Match(t, @"^(?:was ist|was sind|wer ist|wer war|was bedeutet|wo ist|wie funktioniert|wie hoch ist|wie alt ist|wie groß ist) (.+)$", O);
        if (frage.Success) return new Befehl(Art.Suche, t);

        // Einstellungen
        var einst = Regex.Match(t, @"^(?:(?:öffne|öffnen|zeig|zeige|geh in|geh zu) (?:mir )?(?:die )?)?(?:(.+?) ?)?einstellungen(?: öffnen)?$", O);
        if (einst.Success)
        {
            var thema = einst.Groups[1].Value.Trim();
            foreach (var (muster, ziel) in Einstellungen)
                if (thema.Length > 0 && Regex.IsMatch(thema, $"^(?:die |den )?(?:{muster})$", O)) return new Befehl(Art.Einstellungen, ziel);
            if (thema.Length == 0 || thema is "die" or "windows") return new Befehl(Art.Einstellungen, "ms-settings:");
        }

        // Schließen ("Schließe Spotify", "Mach Discord zu", "Spotify beenden")
        var zu = Regex.Match(t, @"^(?:schließe|schließ|schliesse|schliess|schließen|beende|beenden|beend|kill|killen|töte)(?: mal)? (.+)$", O);
        if (!zu.Success) zu = Regex.Match(t, @"^(?:mach|mache) (.+) zu$", O);
        if (!zu.Success) zu = Regex.Match(t, @"^(.+) (?:schließen|beenden|zumachen|killen)$", O);
        if (zu.Success)
        {
            var ziel = Ziel(zu.Groups[1].Value);
            if (ziel.Length > 0) return new Befehl(Art.Schliessen, ziel);
        }

        // Öffnen ("Öffne Spotify", "Starte Discord", "Mach Steam auf", "Geh auf YouTube")
        var auf = Regex.Match(t, @"^(?:öffne|öffnen|öffnet|oeffne|offne|starte|start|starten|startet|lade|zeig|zeige|geh auf|gehe auf|geh zu|spiel|spiele)(?: mal)?(?: mir)? (.+)$", O);
        if (!auf.Success) auf = Regex.Match(t, @"^(?:mach|mache) (.+) auf$", O);
        if (!auf.Success) auf = Regex.Match(t, @"^(.+) (?:öffnen|starten|aufmachen)$", O);
        if (auf.Success)
        {
            var ziel = Ziel(auf.Groups[1].Value);
            if (ziel.Length == 0) return Befehl.Nichts;
            var ordner = Regex.Replace(ziel, @"^(?:ordner|den ordner|meine|meinen|mein) ", "", O);
            ordner = Regex.Replace(ordner, @" ordner$", "", O);
            if (Ordner.TryGetValue(ordner, out var o) && (ziel != "desktop" || t.Contains("ordner"))) return new Befehl(Art.Ordner, o);
            if (Webseiten.TryGetValue(ziel, out var url)) return new Befehl(Art.Webseite, url);
            var seite = Regex.Match(ziel, @"^([a-z0-9-]+\.(?:de|com|org|net|at|ch|tv|io|eu))$", O);
            if (seite.Success) return new Befehl(Art.Webseite, "https://" + seite.Groups[1].Value);
            if (ziel == "desktop") return new Befehl(Art.Desktop);
            return new Befehl(Art.Oeffnen, ziel);
        }

        // Nur ein Name ("Jarvis, Spotify"): die App sieht nach, ob es ein Programm ist
        return new Befehl(Art.Unbekannt, t);
    }

    /// <summary>"den spotify bitte auf" → "spotify": Artikel und Füllwörter weg.</summary>
    public static string Ziel(string roh)
    {
        var s = roh.Trim();
        for (var i = 0; i < 3; i++)
        {
            s = Regex.Replace(s, @"^(?:den|die|das|dem|der|mein|meine|meinen|mir|uns|bitte|mal|wieder|jetzt|schnell|kurz|das programm|die app|programm|app) ", "", O);
            s = Regex.Replace(s, @" (?:bitte|mal|wieder|für mich|jetzt|auf|an|zu|programm|app)$", "", O);
        }
        return s.Trim();
    }

    static Befehl? TimerAus(string z)
    {
        var m = Regex.Match(z, @"(?:timer|wecker|erinnere mich|erinner mich|weck mich|stoppuhr|countdown)(?: \w+){0,3}? (?:in |auf |für |von |nach )?(\d+|halbe|eine halbe|1 halbe|anderthalb|eineinhalb|1 viertel) ?(sekunden|sekunde|minuten|minute|stunden|stunde|viertelstunde|min|sek)(?: (?:an|für|wegen|daran)? ?(.+))?$", O);
        if (!m.Success)
        {
            m = Regex.Match(z, @"^(\d+) (sekunden|minuten|stunden|minute|stunde) (?:timer|wecker)(?: (?:für )?(.+))?$", O);
            if (!m.Success) return null;
            return new Befehl(Art.Timer, Zahl: Sekunden(m.Groups[1].Value, m.Groups[2].Value), Text: m.Groups[3].Value.Trim());
        }
        return new Befehl(Art.Timer, Zahl: Sekunden(m.Groups[1].Value, m.Groups[2].Value), Text: m.Groups[3].Value.Trim());
    }

    static int Sekunden(string zahl, string einheit)
    {
        double menge = zahl switch
        {
            "halbe" or "eine halbe" or "1 halbe" => 0.5,
            "anderthalb" or "eineinhalb" => 1.5,
            "1 viertel" => 0.25,
            _ => int.TryParse(zahl, out var n) ? n : 0,
        };
        var faktor = einheit switch
        {
            "sekunde" or "sekunden" or "sek" => 1,
            "stunde" or "stunden" => 3600,
            "viertelstunde" => 900,
            _ => 60,
        };
        if (einheit == "viertelstunde" && menge == 0) menge = 1;
        return (int)Math.Round(menge * faktor);
    }
}
