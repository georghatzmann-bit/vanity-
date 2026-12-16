using System.Globalization;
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
        ["google maps"] = "https://maps.google.com", ["maps"] = "https://maps.google.com", ["wetter"] = "https://www.wetter.com",
        ["prime video"] = "https://www.primevideo.com", ["disney plus"] = "https://www.disneyplus.com", ["outlook web"] = "https://outlook.live.com",
        ["claude"] = "https://claude.ai", ["whatsapp web"] = "https://web.whatsapp.com", ["kleinanzeigen"] = "https://www.kleinanzeigen.de",
    };

    /// <summary>Ordner, die "Öffne Downloads" im Explorer zeigt (Wert = Windows-Kurzname).</summary>
    public static readonly Dictionary<string, string> Ordner = new()
    {
        ["downloads"] = "Downloads", ["download"] = "Downloads", ["dokumente"] = "Documents", ["dokument"] = "Documents",
        ["bilder"] = "Pictures", ["fotos"] = "Pictures", ["musik"] = "Music", ["videos"] = "Videos", ["desktop"] = "Desktop",
        ["schreibtisch"] = "Desktop", ["screenshots"] = "Screenshots", ["papierkorb"] = "RecycleBin", ["dieser pc"] = "ThisPC",
        ["arbeitsplatz"] = "ThisPC", ["autostart"] = "Startup",
    };

    /// <summary>Windows-Einstellungen nach Stichwort.</summary>
    public static readonly (string Muster, string Ziel)[] Einstellungen =
    {
        ("bluetooth", "ms-settings:bluetooth"), ("wlan|wifi|wi fi|netzwerk|internet", "ms-settings:network-wifi"),
        ("sound|ton|audio|lautsprecher", "ms-settings:sound"), ("bildschirm|anzeige|display|helligkeit", "ms-settings:display"),
        ("update|updates|windows update", "ms-settings:windowsupdate"), ("apps|programme", "ms-settings:appsfeatures"),
        ("hintergrund|design|personalisierung", "ms-settings:personalization-background"), ("maus", "ms-settings:mousetouchpad"),
        ("datenschutz|mikrofon", "ms-settings:privacy-microphone"), ("energie|akku|strom", "ms-settings:powersleep"),
        ("drucker", "ms-settings:printers"), ("speicher", "ms-settings:storagesense"), ("benachrichtigungen", "ms-settings:notifications"),
        ("autostart", "ms-settings:startupapps"), ("sprache", "ms-settings:regionlanguage"), ("konten|konto", "ms-settings:yourinfo"),
    };

    /// <summary>Sprachen für "Übersetze … auf Englisch" (Google-Übersetzer-Kürzel).</summary>
    public static readonly Dictionary<string, string> Sprachen = new()
    {
        ["englisch"] = "en", ["deutsch"] = "de", ["spanisch"] = "es", ["französisch"] = "fr", ["italienisch"] = "it",
        ["türkisch"] = "tr", ["polnisch"] = "pl", ["russisch"] = "ru", ["portugiesisch"] = "pt", ["niederländisch"] = "nl",
        ["kroatisch"] = "hr", ["serbisch"] = "sr", ["arabisch"] = "ar", ["japanisch"] = "ja", ["chinesisch"] = "zh-CN",
    };

    // Typische Verhörer der Spracherkennung am Satzanfang → richtiges Verb
    static readonly (string Muster, string Ersatz)[] Verhoerer =
    {
        (@"^(?:öffner|öffnest|offene|öffne mal|öffnen sie|öffnet mal|öffnen mal|offen|öffn) ", "öffne "),
        (@"^(?:schließt|schließen sie|schließ mal|schließe mal|schliesst) ", "schließe "),
        (@"^(?:starter|startest|starten sie|starte mal) ", "starte "),
        (@"^(?:beender|beenden sie) ", "beende "),
    };

    /// <summary>Der Satz ohne Anrede und Füllwörter, klein geschrieben, ohne Satzzeichen.</summary>
    public static string Sauber(string text)
    {
        var t = (text ?? "").ToLowerInvariant();
        t = Regex.Replace(t, @"[,!?;„“""'»«()\[\]]|(?<![\p{L}\d])\.|\.(?![\p{L}\d])|(?<!\d):|:(?!\d)", " ", O); // "youtube.com" und "15:30" bleiben
        t = Regex.Replace(t, @"(\p{L}) punkt (de|com|org|net|at|ch|tv|io|eu)\b", "$1.$2", O); // gesprochen: "golem punkt de"
        t = Regex.Replace(t, @"\s+", " ", O).Trim();
        t = Regex.Replace(t, @"^(?:(?:hey|hallo|okay|ok|hi) )?jarvis\b ?", "", O);
        for (var i = 0; i < 3; i++)
            t = Regex.Replace(t, @"^(?:bitte|mal|jetzt|und|also|kannst du(?: mir)?|könntest du(?: mir)?|würdest du|kannst du bitte|ich möchte(?: dass du)?|ich will|ich hätte gern|ich hätte gerne) ", "", O);
        t = Regex.Replace(t, @" (?:bitte|mal|für mich|danke)$", "", O);
        foreach (var (muster, ersatz) in Verhoerer) t = Regex.Replace(t, muster, ersatz, O);
        return t.Trim();
    }

    /// <summary>Kommt das Wachwort vor? Gibt den Rest danach zurück (leer, wenn nur "Jarvis" gesagt wurde), sonst null.</summary>
    public static string? NachWachwort(string erkannt)
    {
        var t = " " + (erkannt ?? "").ToLowerInvariant().Trim() + " ";
        var m = Regex.Match(t, @" (?:jarvis|jarvi|jarwis|tschavis|dschawis) ", O);
        return m.Success ? t[(m.Index + m.Length)..].Trim() : null;
    }

    public static Befehl Lies(string text, DateTime? jetzt = null)
    {
        var nun = jetzt ?? DateTime.Now;
        var t = Sauber(text);
        if (t.Length == 0) return Befehl.Nichts;
        var z = Zahlen.Ziffern(t);
        Match m;

        // Antworten auf Rückfragen
        if (Regex.IsMatch(t, @"^(?:ja|jawohl|ja bitte|ja mach|ja mach das|mach|mach das|mach es|okay|ok|genau|sicher|klar|bestätigen|bestätigt|ja genau)$", O)) return new Befehl(Art.Ja);
        if (Regex.IsMatch(t, @"^(?:nein|nee|nö|lieber nicht|nein danke|doch nicht|auf keinen fall|nicht)$", O)) return new Befehl(Art.Nein);

        // Gespräch
        if (Regex.IsMatch(t, @"^(?:was kannst du(?: alles)?(?: machen)?|hilfe|welche befehle(?: gibt es| kennst du)?|was geht alles|was kann ich sagen)$", O))
            return new Befehl(Art.Hilfe);
        if (Regex.IsMatch(t, @"^(?:hallo|hi|hey|servus|moin|grüß dich|guten (?:morgen|tag|abend)|na|wie geht es dir|wie gehts|wie geht's)$", O)) return new Befehl(Art.Hallo);
        if (Regex.IsMatch(t, @"^(?:danke(?: dir| schön| sehr)?|dankeschön|vielen dank|merci|super danke|perfekt danke)$", O)) return new Befehl(Art.Danke);
        if (Regex.IsMatch(t, @"^(?:wer bist du|wie heißt du|was bist du)$", O)) return new Befehl(Art.WerBistDu);
        if (Regex.IsMatch(t, @"(?:^| )witz(?:e)?(?: |$)", O)) return new Befehl(Art.Witz);
        if (Regex.IsMatch(t, @"^(?:nochmal|noch mal|noch einmal|nochmals|wiederhole das|wiederhol das|mach das nochmal|mach das noch mal|das gleiche nochmal)$", O))
            return new Befehl(Art.Wiederholen);
        if (Regex.IsMatch(t, @"^(?:was hast du gesagt|wie bitte|was hast du gemeint|sag das nochmal|sag das noch mal|wiederhole die antwort)$", O))
            return new Befehl(Art.WasGesagt);

        // Stoppuhr (vor "Stopp")
        if (Regex.IsMatch(t, @"^(?:(?:starte|start|starten) (?:die |eine )?stoppuhr|stoppuhr (?:starten|start|an|los))$", O)) return new Befehl(Art.StoppuhrStart);
        if (Regex.IsMatch(t, @"^(?:(?:stopp|stoppe|stop|halte|halt|beende) (?:die )?stoppuhr(?: an)?|stoppuhr (?:stopp|stoppen|stop|anhalten|aus|beenden)|wie lange läuft die stoppuhr|wie viel zeit ist vergangen)$", O))
            return new Befehl(Art.StoppuhrStopp);

        // Abbrechen (Herunterfahren, Timer)
        if (Regex.IsMatch(t, @"^(?:abbrechen|abbruch|stopp|stop|halt|vergiss es|nicht herunterfahren|(?:den |alle )?timer (?:aus|stopp|stoppen|abbrechen|löschen)|brich (?:das |es )?ab|lösche (?:den|alle) timer)$", O))
            return new Befehl(Art.Abbrechen);

        // Diktieren und Tippen
        if (Regex.IsMatch(t, @"^(?:diktiere|diktieren|diktat|diktat starten|starte (?:das )?diktat|ich möchte diktieren|ich will diktieren|schreib mit|schreib mit was ich sage|schreib was ich sage)$", O))
            return new Befehl(Art.Diktat);
        m = Regex.Match(t, @"^(?:tippe|tipp|schreibe|schreib)(?: mir)? (?!auf )(?!mir auf )(?!was ich sage)(.+)$", O);
        if (m.Success && !Regex.IsMatch(m.Groups[1].Value, @"(?:einkaufsliste|auf die liste)$", O)) return new Befehl(Art.Tippen, Text: m.Groups[1].Value);

        // Notizen und Einkaufsliste (erst Lesen und Löschen, dann Hinzufügen)
        if (Regex.IsMatch(t, @"^(?:(?:lies|zeig|sag)(?: mir)? (?:meine |die )?einkaufsliste(?: vor)?|was (?:steht|ist) auf (?:der|meiner) einkaufsliste|einkaufsliste(?: vorlesen| zeigen)?|was muss ich einkaufen)$", O))
            return new Befehl(Art.NotizenLesen, "einkauf");
        if (Regex.IsMatch(t, @"^(?:(?:lies|zeig|sag)(?: mir)? (?:meine |die )?notizen(?: vor)?|was (?:habe ich|hab ich) (?:notiert|aufgeschrieben)|meine notizen|notizen(?: vorlesen| zeigen)?)$", O))
            return new Befehl(Art.NotizenLesen, "notizen");
        if (Regex.IsMatch(t, @"^(?:(?:lösche|lösch|leere|leer) (?:alle |meine |die )?einkaufsliste|einkaufsliste (?:leeren|löschen))$", O)) return new Befehl(Art.NotizenLoeschen, "einkauf");
        if (Regex.IsMatch(t, @"^(?:(?:lösche|lösch) (?:alle |meine |die )?notizen|notizen (?:löschen|leeren))$", O)) return new Befehl(Art.NotizenLoeschen, "notizen");

        m = Regex.Match(t, @"^(?:setz|setze|schreib|schreibe|pack|packe|füg|füge|tu|trag|trage) (.+?) (?:auf|zur|zu der|in die) (?:die |meine )?einkaufsliste(?: hinzu| dazu)?$", O);
        if (!m.Success) m = Regex.Match(t, @"^(.+?) auf (?:die |meine )?einkaufsliste$", O);
        if (!m.Success) m = Regex.Match(t, @"^(?:einkaufsliste|einkaufen) (.+)$", O);
        if (m.Success && !Regex.IsMatch(m.Groups[1].Value, @"^(?:lies|zeig|was|lösche|leere)", O)) return new Befehl(Art.Notiz, "einkauf", Text: m.Groups[1].Value.Trim());
        m = Regex.Match(t, @"^(?:notiere|notier|notiz|notier dir|notiere dir|merk dir|merke dir|schreib auf|schreib mir auf|schreibe auf|schreibe mir auf|neue notiz)(?: dass| das)? (.+)$", O);
        if (m.Success) return new Befehl(Art.Notiz, "notizen", Text: m.Groups[1].Value.Trim());
        // Zwischenablage
        if (Regex.IsMatch(t, @"(?:^(?:lies|sag) (?:mir )?(?:die |was in der )?zwischenablage|^was (?:ist|steht) in (?:der|meiner) zwischenablage|^zwischenablage(?: vorlesen)?$)", O))
            return new Befehl(Art.Zwischenablage);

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

        // Bildschirm: Helligkeit und Dunkelmodus
        m = Regex.Match(z, @"^(?:(?:stell|stelle|setz|setze|mach|mache) )?(?:die )?(?:bildschirm ?)?helligkeit (?:auf |zu )?(\d{1,3})(?: prozent)?$", O);
        if (m.Success) return new Befehl(Art.Helligkeit, Zahl: Math.Clamp(int.Parse(m.Groups[1].Value), 0, 100));
        if (Regex.IsMatch(t, @"^(?:(?:mach |mache )?(?:den bildschirm |es )?heller|bildschirm heller|helligkeit (?:hoch|rauf|mehr))$", O)) return new Befehl(Art.Helligkeit, "heller");
        if (Regex.IsMatch(t, @"^(?:(?:mach |mache )?(?:den bildschirm |es )?dunkler|bildschirm dunkler|helligkeit (?:runter|weniger))$", O)) return new Befehl(Art.Helligkeit, "dunkler");
        if (Regex.IsMatch(t, @"^(?:(?:mach |schalte? |aktivier(?:e)? )?(?:den )?(?:dunkelmodus|dark mode|darkmode|dunklen modus|dunkles design)(?: an| ein| einschalten| aktivieren)?|hellmodus aus)$", O))
            return new Befehl(Art.Dunkelmodus);
        if (Regex.IsMatch(t, @"^(?:(?:mach |schalte? |aktivier(?:e)? )?(?:den )?(?:hellmodus|light mode|lightmode|hellen modus|helles design)(?: an| ein| einschalten| aktivieren)?|dunkelmodus aus|(?:schalte? )?(?:den )?dunkelmodus aus)$", O))
            return new Befehl(Art.Hellmodus);

        // Zeit, Tage
        if (Regex.IsMatch(t, @"(?:wie spät|wie viel uhr|wieviel uhr|uhrzeit|was ist die zeit)", O)) return new Befehl(Art.Zeit);
        m = Regex.Match(z, @"^(?:wie viele tage (?:sind es )?(?:noch )?(?:bis|zum|bis zum|bis zu|bis an)|wann ist|wie lange (?:ist es )?noch bis|wie lange dauert es noch bis) (.+)$", O);
        if (m.Success && Zeitpunkt.Tag(m.Groups[1].Value, nun) is DateTime bis)
            return new Befehl(Art.TageBis, bis.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), Text: m.Groups[1].Value);
        m = Regex.Match(z, @"^(?:welcher wochentag ist|was für ein (?:wochen)?tag ist|auf welchen tag fällt|welcher tag ist) (?:der |am |an )?(.+)$", O);
        if (m.Success && Zeitpunkt.Tag(m.Groups[1].Value, nun) is DateTime tag)
            return new Befehl(Art.Wochentag, tag.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), Text: m.Groups[1].Value);
        if (Regex.IsMatch(t, @"(?:welcher tag|welches datum|der wievielte|den wievielten|welcher wochentag|^datum$|was ist heute für ein tag|welchen tag haben wir)", O))
            return new Befehl(Art.Datum);

        // Pomodoro, Wecker, Erinnerungen, Timer
        if (Regex.IsMatch(t, @"^(?:(?:starte |start )?(?:einen |den )?(?:pomodoro|fokus ?timer|fokuszeit|konzentrationsmodus|lernzeit)(?: starten| an)?)$", O)) return new Befehl(Art.Pomodoro, Zahl: 25 * 60);
        if (Regex.IsMatch(z, @"(?:weck mich|wecker|erinnere mich|erinner mich|erinnerung)", O) && Regex.IsMatch(z, @"(?:^| )(?:um|auf|für) (?:\d|halb|viertel|dreiviertel)", O)
            && Zeitpunkt.Wann(z, nun, Regex.IsMatch(z, @"(?:weck mich|wecker)", O)) is DateTime wann)
        {
            var wecker = Regex.IsMatch(z, @"(?:weck mich|wecker)", O);
            var was = Regex.Match(z, @" (?:an|daran dass|dass|wegen|für) (?!\d)(.+)$", O);
            var text2 = was.Success ? Regex.Replace(was.Groups[1].Value, @" (?:um|morgen|heute|übermorgen) .*$", "", O) : "";
            if (Regex.IsMatch(text2, @"^(?:halb|viertel|\d)", O)) text2 = "";
            return new Befehl(wecker ? Art.Wecker : Art.Erinnerung, wann.ToString("yyyy-MM-ddTHH:mm", CultureInfo.InvariantCulture), Text: text2.Trim());
        }
        var timer = TimerAus(z);
        if (timer is not null) return timer;

        // Umrechnen und Rechnen
        var umrechnung = Umrechnen.Antwort(Regex.Replace(z, @"^(?:wie viel sind|wieviel sind|was sind|rechne|rechne mal|umrechnen|wie viel ist|wieviel ist) ", "", O));
        if (umrechnung is not null) return new Befehl(Art.Umrechnen, umrechnung);
        var rechnung = Regex.Match(z, @"^(?:was ist|was sind|wie viel ist|wieviel ist|wie viel sind|was ergibt|was gibt|rechne|berechne|was macht) (.+)$", O);
        if (rechnung.Success)
        {
            var ausdruck = Rechnen.Ausdruck(rechnung.Groups[1].Value);
            if (ausdruck is not null) return new Befehl(Art.Rechnen, ausdruck);
        }
        var nackt = Rechnen.Ausdruck(z);
        if (nackt is not null && Regex.IsMatch(z, @"^\d", O)) return new Befehl(Art.Rechnen, nackt); // "5 mal 7"

        // Zufall
        if (Regex.IsMatch(t, @"^(?:wirf|wirft|werf|werfe) (?:eine |mal eine )?münze|kopf oder zahl|münzwurf$", O)) return new Befehl(Art.Muenze);
        m = Regex.Match(z, @"^(?:würfel|würfle|würfeln|wirf (?:einen |einen )?würfel|würfel mal)(?: mit (\d) würfeln)?$", O);
        if (m.Success) return new Befehl(Art.Wuerfel, Zahl: m.Groups[1].Success ? Math.Clamp(int.Parse(m.Groups[1].Value), 1, 6) : 1);
        m = Regex.Match(z, @"^(?:gib mir |nenn mir |sag mir )?(?:eine )?zufallszahl(?: (?:zwischen|von) (\d+) (?:und|bis) (\d+))?$", O);
        if (m.Success) return new Befehl(Art.Zufallszahl, m.Groups[1].Success ? $"{m.Groups[1].Value}-{m.Groups[2].Value}" : "1-100");

        // Systeminfos
        if (Regex.IsMatch(t, @"^(?:(?:wie viel |wieviel )?(?:akku|akkustand|batterie|ladestand)(?: habe ich| hab ich| ist noch| noch)?(?: noch)?|wie (?:voll|viel) ist (?:der|mein) akku|wie lange hält (?:der|mein) akku(?: noch)?)$", O))
            return new Befehl(Art.Akku);
        if (Regex.IsMatch(t, @"^(?:(?:wie viel|wieviel) (?:speicher|speicherplatz|platz) (?:ist |habe ich |hab ich )?(?:noch )?(?:frei|übrig)(?: auf (?:der festplatte|dem pc|c))?|wie voll ist (?:die |meine )?festplatte|(?:freier )?speicherplatz|festplatte)$", O))
            return new Befehl(Art.Speicherplatz);
        if (Regex.IsMatch(t, @"^(?:wie (?:hoch ist|hoch|ist) (?:die |der )?(?:cpu|prozessor|ram|arbeitsspeicher)(?:[- ]?auslastung)?|(?:cpu|prozessor|ram|arbeitsspeicher)(?:[- ]?auslastung)?|auslastung|systemauslastung|wie ausgelastet ist (?:der|mein) (?:pc|computer|rechner)|wie viel (?:ram|arbeitsspeicher) (?:ist )?(?:frei|belegt))$", O))
            return new Befehl(Art.Auslastung);
        if (Regex.IsMatch(t, @"^(?:wie lange läuft (?:der pc|der computer|der rechner|windows|mein pc)(?: schon)?|laufzeit|uptime|seit wann läuft (?:der pc|der computer|windows|mein pc))$", O))
            return new Befehl(Art.Laufzeit);
        if (Regex.IsMatch(t, @"^(?:(?:was ist|wie lautet|wie ist) meine ip(?: adresse)?|meine ip(?: adresse)?|ip adresse|ip)$", O)) return new Befehl(Art.IpAdresse);

        // Fenster
        if (Regex.IsMatch(t, @"^(?:zeig (?:mir )?den desktop|desktop anzeigen|alle fenster minimieren|minimier(?:e)? alles|alles minimieren|alle fenster weg)$", O))
            return new Befehl(Art.Desktop);
        if (Regex.IsMatch(t, @"^(?:(?:das |dieses )?fenster (?:nach )?links|schieb(?:e)? (?:das fenster |es )?nach links|nach links)$", O)) return new Befehl(Art.FensterLinks);
        if (Regex.IsMatch(t, @"^(?:(?:das |dieses )?fenster (?:nach )?rechts|schieb(?:e)? (?:das fenster |es )?nach rechts|nach rechts)$", O)) return new Befehl(Art.FensterRechts);
        if (Regex.IsMatch(t, @"^(?:maximier(?:e)?(?: das fenster| es)?|vollbild|fenster (?:maximieren|groß machen|groß)|mach (?:das fenster |es )?groß)$", O)) return new Befehl(Art.Maximieren);
        if (Regex.IsMatch(t, @"^(?:minimier(?:e)?(?: das fenster| es)|fenster (?:minimieren|klein|weg)|mach (?:das fenster |es )?klein)$", O)) return new Befehl(Art.Minimieren);
        if (Regex.IsMatch(t, @"^(?:schließ(?:e)? (?:das |dieses |das aktuelle )?fenster|(?:das )?fenster schließen|mach (?:das )?fenster zu)$", O)) return new Befehl(Art.FensterSchliessen);
        m = Regex.Match(t, @"^(?:wechsel|wechsle|wechsele|spring|springe) (?:zu|zum|zur|in|nach) (.+)$|^(?:hol|hole|bring|bringe) (.+) nach vorne$", O);
        if (m.Success)
        {
            var ziel = Ziel(m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value);
            if (ziel.Length > 0) return new Befehl(Art.Wechseln, ziel);
        }
        if (Regex.IsMatch(t, @"^(?:welche (?:programme|apps|fenster) (?:sind (?:offen|auf)|laufen(?: gerade)?)|was läuft gerade|was ist (?:alles )?offen|offene programme)$", O))
            return new Befehl(Art.OffeneProgramme);

        // PC
        if (Regex.IsMatch(t, @"(?:bildschirmausschnitt|ausschnitt|snipping|ausschneiden|teil des bildschirms)", O)) return new Befehl(Art.Ausschnitt);
        if (Regex.IsMatch(t, @"(?:screenshot|bildschirmfoto|bildschirm ?foto|foto vom bildschirm|bildschirmaufnahme)", O)) return new Befehl(Art.Screenshot);
        if (Regex.IsMatch(t, @"^(?:sperr(?:e)? (?:den |meinen )?(?:pc|computer|rechner|bildschirm)|(?:pc|computer|bildschirm) sperren|sperren|sperre alles|sperr alles)$", O))
            return new Befehl(Art.Sperren);
        if (Regex.IsMatch(t, @"^(?:(?:schalte? |mach )?(?:den )?(?:bildschirm|monitor|display) aus|bildschirm ausschalten)$", O)) return new Befehl(Art.BildschirmAus);
        if (Regex.IsMatch(t, @"^(?:fahr(?:e)? (?:den |meinen )?(?:pc|computer|rechner) ?(?:herunter|runter)|fahr (?:herunter|runter)|herunterfahren|runterfahren|(?:pc|computer|rechner) (?:herunterfahren|runterfahren|ausschalten|aus)|schalte? (?:den |meinen )?(?:pc|computer|rechner) aus|shutdown)$", O))
            return new Befehl(Art.Herunterfahren);
        if (Regex.IsMatch(t, @"^(?:neu ?starten|neustart|reboot|starte? (?:den |meinen )?(?:pc|computer|rechner) neu|(?:pc|computer|rechner) neu ?starten)$", O))
            return new Befehl(Art.Neustart);
        if (Regex.IsMatch(t, @"^(?:energiesparmodus|energie sparen|ruhezustand|schlafmodus|standby|geh schlafen|(?:pc|computer) schlafen legen)$", O))
            return new Befehl(Art.Energiesparen);
        if (Regex.IsMatch(t, @"^(?:abmelden|melde mich ab|ausloggen|log mich aus|abmelden von windows)$", O)) return new Befehl(Art.Abmelden);
        if (Regex.IsMatch(t, @"^(?:(?:leere|leer|lösche|lösch|räum) (?:den |meinen )?papierkorb(?: aus| leer)?|papierkorb (?:leeren|löschen|ausleeren))$", O)) return new Befehl(Art.Papierkorb);

        // Dateien
        if (Regex.IsMatch(t, @"(?:(?:letzten|letzte|neuesten|neueste|zuletzt heruntergeladene) (?:download|datei aus downloads|heruntergeladene datei)|was habe ich zuletzt heruntergeladen|öffne (?:den |die )?(?:letzten|neuesten) downloads?)", O))
            return new Befehl(Art.LetzterDownload);
        m = Regex.Match(t, @"^(?:suche|such|finde|find|öffne|zeig|zeige|wo ist|wo liegt)(?: mir)? (?:die |meine |mein |das |den |dem |nach der |nach dem |nach )?(?:datei|dokument|pdf|bild|foto)(?: namens| mit dem namen)? (.+)$", O);
        if (m.Success) return new Befehl(Art.DateiSuchen, Ziel(m.Groups[1].Value));

        // Wetter und Übersetzen (öffnen den Browser)
        m = Regex.Match(t, @"^(?:wie (?:wird|ist) das wetter|wetter|wie warm (?:ist es|wird es)|wird es regnen|regnet es)(?: heute| morgen| am wochenende)?(?: in (.+?))?(?: heute| morgen)?$", O);
        if (m.Success) return new Befehl(Art.Wetter, m.Groups[1].Success ? m.Groups[1].Value : "", Text: t.Contains("morgen") ? "morgen" : "");
        m = Regex.Match(t, @"^(?:übersetze|übersetz)(?: mir)? (.+?) (?:auf|ins|in|nach) (\p{L}+)$|^was heißt (.+?) auf (\p{L}+)$|^was bedeutet (.+?) auf (\p{L}+)$", O);
        if (m.Success)
        {
            var text3 = m.Groups[1].Success ? m.Groups[1].Value : m.Groups[3].Success ? m.Groups[3].Value : m.Groups[5].Value;
            var sprache = m.Groups[2].Success ? m.Groups[2].Value : m.Groups[4].Success ? m.Groups[4].Value : m.Groups[6].Value;
            if (Sprachen.TryGetValue(sprache, out var code)) return new Befehl(Art.Uebersetzen, code, Text: text3);
        }

        // YouTube und Suche
        var yt = Regex.Match(t, @"^(?:spiel|spiele|zeig|zeige|such|suche|öffne)(?: mir)? (.+?) auf youtube$", O);
        if (yt.Success) return new Befehl(Art.YouTube, yt.Groups[1].Value);
        yt = Regex.Match(t, @"^(?:auf youtube|youtube)(?: suche| nach)? (.+)$", O);
        if (yt.Success && yt.Groups[1].Value != "öffnen") return new Befehl(Art.YouTube, yt.Groups[1].Value);
        m = Regex.Match(t, @"^(?:such|suche|schau)(?: mal)? (?:auf|bei|in) (amazon|wikipedia|ebay|google maps|maps|kleinanzeigen) nach (.+)$|^(amazon|wikipedia|ebay) (.+)$", O);
        if (m.Success)
        {
            var seite = m.Groups[1].Success ? m.Groups[1].Value : m.Groups[3].Value;
            var was = m.Groups[2].Success ? m.Groups[2].Value : m.Groups[4].Value;
            if (!(m.Groups[3].Success && was is "öffnen" or "starten")) return new Befehl(Art.Suche, was, Text: seite.Replace("google maps", "maps"));
        }
        var such = Regex.Match(t, @"^(?:such|suche|google|googel|schau)(?: mal)?(?: im internet| online| bei google| im netz)?(?: nach)? (.+?)(?: im internet| bei google| nach)?$", O);
        if (such.Success && such.Groups[1].Value is not ("youtube" or "google")) return new Befehl(Art.Suche, such.Groups[1].Value);
        var frage = Regex.Match(t, @"^(?:was ist|was sind|wer ist|wer war|was bedeutet|wo ist|wie funktioniert|wie hoch ist|wie alt ist|wie groß ist|wann war|wann ist|warum) (.+)$", O);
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
            var seite = Regex.Match(ziel, @"^([a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:de|com|org|net|at|ch|tv|io|eu|ai|app|dev))$", O);
            if (seite.Success) return new Befehl(Art.Webseite, "https://" + seite.Groups[1].Value);
            if (ziel == "desktop") return new Befehl(Art.Desktop);
            return new Befehl(Art.Oeffnen, ziel);
        }

        // Nur ein Name ("Jarvis, Spotify"): die App sieht nach, ob es ein Programm oder ein eigener Befehl ist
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
        var m = Regex.Match(z, @"(?:timer|wecker|erinnere mich|erinner mich|weck mich|countdown)(?: \w+){0,3}? (?:in |auf |für |von |nach )?(\d+|halbe|eine halbe|1 halbe|anderthalb|eineinhalb|1 viertel) ?(sekunden|sekunde|minuten|minute|stunden|stunde|viertelstunde|min|sek)(?: (?:an|für|wegen|daran)? ?(.+))?$", O);
        if (!m.Success)
        {
            m = Regex.Match(z, @"^(\d+) (sekunden|minuten|stunden|minute|stunde) (?:timer|wecker)(?: (?:für )?(.+))?$", O);
            if (!m.Success) return null;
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
