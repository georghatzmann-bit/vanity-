using JarvisLite;

// Prüft, was Jarvis Lite versteht. Läuft ohne Windows: dotnet run --project jarvis_lite/Tests
var fehler = 0;
var geprueft = 0;

void Gleich<T>(T erwartet, T ist, string was)
{
    geprueft++;
    if (!EqualityComparer<T>.Default.Equals(erwartet, ist))
    {
        fehler++;
        Console.WriteLine($"FEHLER {was}: erwartet <{erwartet}>, ist <{ist}>");
    }
}

void Befehl(string satz, Art art, string ziel = "", int zahl = 0)
{
    var b = Verstehen.Lies(satz);
    Gleich(art, b.Art, $"\"{satz}\" Art");
    if (ziel.Length > 0) Gleich(ziel, b.Ziel, $"\"{satz}\" Ziel");
    if (zahl != 0) Gleich(zahl, b.Zahl, $"\"{satz}\" Zahl");
}

// Öffnen und Schließen
Befehl("Jarvis, öffne Spotify", Art.Oeffnen, "spotify");
Befehl("öffne den rechner", Art.Oeffnen, "rechner");
Befehl("starte discord", Art.Oeffnen, "discord");
Befehl("mach steam auf", Art.Oeffnen, "steam");
Befehl("kannst du bitte chrome öffnen", Art.Oeffnen, "chrome");
Befehl("öffne das programm visual studio code", Art.Oeffnen, "visual studio code");
Befehl("spiel minecraft", Art.Oeffnen, "minecraft");
Befehl("schließe spotify", Art.Schliessen, "spotify");
Befehl("mach discord zu", Art.Schliessen, "discord");
Befehl("spotify beenden", Art.Schliessen, "spotify");
Befehl("beende den editor", Art.Schliessen, "editor");
Befehl("öffne youtube", Art.Webseite, "https://www.youtube.com");
Befehl("geh auf netflix", Art.Webseite, "https://www.netflix.com");
Befehl("öffne wikipedia.org", Art.Webseite, "https://wikipedia.org");
Befehl("öffne golem punkt de", Art.Webseite, "https://golem.de");
Befehl("Öffne Spotify.", Art.Oeffnen, "spotify");
Befehl("öffne downloads", Art.Ordner, "Downloads");
Befehl("öffne den ordner dokumente", Art.Ordner, "Documents");
Befehl("öffne meine bilder", Art.Ordner, "Pictures");
Befehl("öffne den desktop ordner", Art.Ordner, "Desktop");
Befehl("zeig mir den desktop", Art.Desktop);
Befehl("öffne die einstellungen", Art.Einstellungen, "ms-settings:");
Befehl("bluetooth einstellungen", Art.Einstellungen, "ms-settings:bluetooth");
Befehl("öffne die wlan einstellungen", Art.Einstellungen, "ms-settings:network-wifi");

// Lautstärke und Musik
Befehl("mach lauter", Art.Lauter);
Befehl("viel lauter", Art.Lauter, zahl: 4);
Befehl("leiser bitte", Art.Leiser);
Befehl("ton aus", Art.Stumm);
Befehl("stumm", Art.Stumm);
Befehl("ton wieder an", Art.TonAn);
Befehl("lautstärke auf fünfzig", Art.Lautstaerke, zahl: 50);
Befehl("stell die lautstärke auf 30 prozent", Art.Lautstaerke, zahl: 30);
Befehl("lautstärke fünfundzwanzig", Art.Lautstaerke, zahl: 25);
Befehl("pause", Art.Medien, "pause");
Befehl("nächstes lied", Art.Medien, "naechstes");
Befehl("vorheriges lied", Art.Medien, "vorheriges");

// Zeit, Timer, Rechnen
Befehl("wie spät ist es", Art.Zeit);
Befehl("wie viel uhr ist es", Art.Zeit);
Befehl("welcher tag ist heute", Art.Datum);
Befehl("timer fünf minuten", Art.Timer, zahl: 300);
Befehl("stell einen timer auf 10 minuten", Art.Timer, zahl: 600);
Befehl("timer eine halbe stunde", Art.Timer, zahl: 1800);
Befehl("timer für 30 sekunden", Art.Timer, zahl: 30);
Befehl("erinnere mich in zwanzig minuten an die wäsche", Art.Timer, zahl: 1200);
Gleich("die wäsche", Verstehen.Lies("erinnere mich in zwanzig minuten an die wäsche").Text, "Timer-Text");
Befehl("timer eine viertelstunde", Art.Timer, zahl: 900);
Befehl("was ist fünf mal sieben", Art.Rechnen, "5*7");
Befehl("wie viel ist 100 geteilt durch 8", Art.Rechnen, "100/8");
Befehl("rechne zwanzig prozent von achtzig", Art.Rechnen);
Befehl("was ist die wurzel aus 144", Art.Rechnen);
Befehl("zwei plus zwei", Art.Rechnen, "2+2");
Gleich(35.0, Rechnen.Werte("5*7"), "5*7");
Gleich(12.5, Rechnen.Werte("100/8"), "100/8");
Gleich(16.0, Rechnen.Werte(Rechnen.Ausdruck("20 prozent von 80")!), "20 % von 80");
Gleich(12.0, Rechnen.Werte(Rechnen.Ausdruck("wurzel aus 144")!), "Wurzel");
Gleich(1024.0, Rechnen.Werte(Rechnen.Ausdruck("2 hoch 10")!), "2 hoch 10");
Gleich(14.0, Rechnen.Werte("2+3*4"), "Punkt vor Strich");
Gleich((double?)null, Rechnen.Werte("5/0"), "durch null");
Gleich((double?)null, Rechnen.Werte("5+"), "kaputt");
Gleich("12,5", Rechnen.Sprechbar(12.5), "Komma");

// Suche
Befehl("such nach pizza rezept", Art.Suche, "pizza rezept");
Befehl("google wetter morgen", Art.Suche, "wetter morgen");
Befehl("was ist ein schwarzes loch", Art.Suche);
Befehl("spiel never gonna give you up auf youtube", Art.YouTube, "never gonna give you up");
Befehl("youtube katzenvideos", Art.YouTube, "katzenvideos");

// System
Befehl("mach einen screenshot", Art.Screenshot);
Befehl("sperr den pc", Art.Sperren);
Befehl("fahr den pc herunter", Art.Herunterfahren);
Befehl("herunterfahren", Art.Herunterfahren);
Befehl("starte den computer neu", Art.Neustart);
Befehl("abbrechen", Art.Abbrechen);
Befehl("timer stoppen", Art.Abbrechen);
Befehl("energiesparmodus", Art.Energiesparen);

// Gespräch
Befehl("was kannst du", Art.Hilfe);
Befehl("hallo", Art.Hallo);
Befehl("danke", Art.Danke);
Befehl("erzähl mir einen witz", Art.Witz);
Befehl("wer bist du", Art.WerBistDu);
Befehl("spotify", Art.Unbekannt, "spotify");
Befehl("", Art.Unbekannt);

// Wachwort
Gleich("öffne spotify", Verstehen.NachWachwort("jarvis öffne spotify"), "Wachwort vorne");
Gleich("mach lauter", Verstehen.NachWachwort("hey jarvis mach lauter"), "Wachwort mit hey");
Gleich("", Verstehen.NachWachwort("jarvis"), "nur das Wachwort");
Gleich((string?)null, Verstehen.NachWachwort("öffne spotify"), "ohne Wachwort");
Gleich((string?)null, Verstehen.NachWachwort("ich habe jarvisse gesehen"), "nur ganze Wörter");

// Zahlen
Gleich((int?)25, Zahlen.Wort("fünfundzwanzig"), "25");
Gleich((int?)203, Zahlen.Wort("zweihundertdrei"), "203");
Gleich((int?)120, Zahlen.Wort("hundertzwanzig"), "120");
Gleich((int?)1500, Zahlen.Wort("tausendfünfhundert"), "1500");
Gleich((int?)null, Zahlen.Wort("spotify"), "kein Zahlwort");
Gleich("timer 5 minuten", Zahlen.Ziffern("timer fünf minuten"), "Ziffern");
Gleich("öffne ein fenster", Zahlen.Ziffern("öffne ein fenster"), "ein bleibt");

// App-Suche
var apps = new[] { "Spotify", "Spotify Widget", "Discord", "Microsoft Word", "Visual Studio Code", "Steam", "Uninstall Steam",
    "Google Chrome", "Epic Games Launcher", "OBS Studio", "Minecraft Launcher" };
string? Finde(string gesagt) => AppSuche.Bester(gesagt, apps, a => a);
Gleich("Spotify", Finde("spotify"), "exakt");
Gleich("Discord", Finde("diskord"), "Verhörer per Alias");
Gleich("Discord", Finde("discorde"), "ähnlich");
Gleich("Microsoft Word", Finde("word"), "Teil des Namens");
Gleich("Visual Studio Code", Finde("vs code"), "Alias");
Gleich("Steam", Finde("steam"), "nicht der Deinstaller");
Gleich("Google Chrome", Finde("chrome"), "Chrome");
Gleich("Epic Games Launcher", Finde("epic"), "Epic");
Gleich("OBS Studio", Finde("obs"), "OBS");
Gleich("Minecraft Launcher", Finde("minecraft"), "Minecraft");
Gleich((string?)null, Finde("photoshop"), "nicht da");
Gleich((string?)null, Finde("pizza"), "kein Programm");

// ---------------------------------------------------------------- v2
var nun = new DateTime(2026, 12, 16, 14, 0, 0); // Mittwoch, 14 Uhr
Befehl V2(string satz, Art art, string ziel = "", int zahl = 0, string text = "")
{
    var b = Verstehen.Lies(satz, nun);
    Gleich(art, b.Art, $"\"{satz}\" Art");
    if (ziel.Length > 0) Gleich(ziel, b.Ziel, $"\"{satz}\" Ziel");
    if (zahl != 0) Gleich(zahl, b.Zahl, $"\"{satz}\" Zahl");
    if (text.Length > 0) Gleich(text, b.Text, $"\"{satz}\" Text");
    return b;
}
// Rückfragen und Gespräch
V2("ja", Art.Ja); V2("ja bitte", Art.Ja); V2("nein", Art.Nein); V2("lieber nicht", Art.Nein);
V2("nochmal", Art.Wiederholen); V2("was hast du gesagt", Art.WasGesagt); V2("wie geht es dir", Art.Hallo);
// Fenster
V2("fenster nach links", Art.FensterLinks); V2("schieb das fenster nach rechts", Art.FensterRechts);
V2("maximiere das fenster", Art.Maximieren); V2("minimiere das fenster", Art.Minimieren); V2("minimiere alles", Art.Desktop);
V2("schließe das fenster", Art.FensterSchliessen); V2("wechsle zu chrome", Art.Wechseln, "chrome"); V2("hol discord nach vorne", Art.Wechseln, "discord");
V2("welche programme sind offen", Art.OffeneProgramme);
// Notizen und Einkaufsliste
V2("notiere milch kaufen", Art.Notiz, "notizen", text: "milch kaufen");
V2("merk dir dass der schlüssel im auto liegt", Art.Notiz, "notizen", text: "der schlüssel im auto liegt");
V2("schreib auf: anruf bei mama", Art.Notiz, "notizen", text: "anruf bei mama");
V2("setz eier auf die einkaufsliste", Art.Notiz, "einkauf", text: "eier");
V2("butter auf die einkaufsliste", Art.Notiz, "einkauf", text: "butter");
V2("lies meine notizen vor", Art.NotizenLesen, "notizen"); V2("was steht auf der einkaufsliste", Art.NotizenLesen, "einkauf");
V2("einkaufsliste vorlesen", Art.NotizenLesen, "einkauf");
var loeschen = V2("lösche alle notizen", Art.NotizenLoeschen, "notizen"); Gleich(true, loeschen.BrauchtJa, "Notizen löschen fragt nach");
V2("einkaufsliste leeren", Art.NotizenLoeschen, "einkauf");
V2("was ist in der zwischenablage", Art.Zwischenablage);
// Diktat und Tippen
V2("diktiere", Art.Diktat); V2("schreib mit was ich sage", Art.Diktat);
V2("tippe hallo welt", Art.Tippen, text: "hallo welt"); V2("schreib mir auf eier", Art.Notiz, "notizen", text: "eier");
Gleich(true, Diktat.IstEnde("Diktat beenden"), "Diktat Ende"); Gleich(true, Diktat.IstEnde("jarvis stopp"), "Diktat Stopp");
Gleich(false, Diktat.IstEnde("hallo"), "kein Ende");
Gleich(("Hallo, wie geht es dir?", true), Diktat.Formatieren("hallo komma wie geht es dir fragezeichen", true, true), "Diktat Satzzeichen");
Gleich((" Mir geht es gut.", true), Diktat.Formatieren("mir geht es gut punkt", true, false), "Diktat zweiter Satz");
Gleich((" und dann", false), Diktat.Formatieren("und dann", false, false), "Diktat mitten im Satz");
Gleich(("Zeile eins\nZeile zwei", false), Diktat.Formatieren("zeile eins neue zeile zeile zwei", true, true), "Diktat neue Zeile");
// Zeitpunkte, Wecker, Erinnerungen
V2("erinnere mich um 15 uhr an den zahnarzt", Art.Erinnerung, "2026-12-16T15:00", text: "den zahnarzt");
V2("erinnere mich morgen um 9 an die besprechung", Art.Erinnerung, "2026-12-17T09:00", text: "die besprechung");
V2("weck mich um 7", Art.Wecker, "2026-12-17T07:00");
V2("weck mich morgen um halb acht", Art.Wecker, "2026-12-17T07:30");
V2("stell einen wecker auf 6 uhr 45", Art.Wecker, "2026-12-17T06:45");
V2("erinnere mich um viertel nach drei an den anruf", Art.Erinnerung, "2026-12-16T15:15", text: "den anruf");
V2("erinnere mich um 18:30 an das training", Art.Erinnerung, "2026-12-16T18:30", text: "das training");
V2("erinnere mich in 10 minuten an den tee", Art.Timer, zahl: 600, text: "den tee");
Gleich(new DateTime(2026, 12, 16, 19, 0, 0), Zeitpunkt.Wann("um 7", nun), "um 7 am Nachmittag heißt 19 Uhr");
Gleich(new DateTime(2026, 12, 17, 7, 0, 0), Zeitpunkt.Wann("um 7 uhr früh", nun), "um 7 früh");
Gleich(new DateTime(2026, 12, 16, 20, 0, 0), Zeitpunkt.Wann("um 8 abends", nun), "abends");
Gleich("morgen um 9 Uhr", Zeitpunkt.Beschreiben(new DateTime(2026, 12, 17, 9, 0, 0), nun), "Beschreiben");
Gleich(new DateTime(2027, 3, 28), Zeitpunkt.Ostern(2027), "Ostern 2027");
V2("starte die stoppuhr", Art.StoppuhrStart); V2("stoppe die stoppuhr", Art.StoppuhrStopp); V2("pomodoro", Art.Pomodoro, zahl: 1500);
V2("wie viele tage bis weihnachten", Art.TageBis, "2026-12-24");
V2("wann ist silvester", Art.TageBis, "2026-12-31");
V2("wie viele tage noch bis zum 1.3.", Art.TageBis, "2027-03-01");
V2("welcher wochentag ist der 24.12.", Art.Wochentag, "2026-12-24");
V2("welcher wochentag ist der vierundzwanzigste dezember", Art.Wochentag, "2026-12-24");
Gleich("Bis Weihnachten sind es noch 8 Tage, am Donnerstag, 24. Dezember.", Antworten.TageBis(new DateTime(2026, 12, 24), nun, "weihnachten"), "TageBis-Antwort");
Gleich("Der 24. Dezember 2026 ist ein Donnerstag.", Antworten.Wochentag(new DateTime(2026, 12, 24)), "Wochentag-Antwort");
// Umrechnen und Zufall
V2("wie viel sind 5 meilen in kilometer", Art.Umrechnen, "5 Meilen sind 8,05 Kilometer.");
V2("100 fahrenheit in celsius", Art.Umrechnen, "100 Grad Fahrenheit sind 37,78 Grad Celsius.");
V2("rechne zwei kilo in pfund um", Art.Umrechnen, "2 Kilogramm sind 4,41 Pfund (US).");
V2("was sind 30 grad celsius in fahrenheit", Art.Umrechnen, "30 Grad Celsius sind 86 Grad Fahrenheit.");
V2("wie viele zentimeter sind 3 zoll", Art.Umrechnen, "3 Zoll sind 7,62 Zentimeter.");
Gleich((string?)null, Umrechnen.Antwort("5 meilen in liter"), "passt nicht zusammen");
V2("wirf eine münze", Art.Muenze); V2("würfel", Art.Wuerfel, zahl: 1); V2("zufallszahl zwischen 1 und 6", Art.Zufallszahl, "1-6");
// Systeminfos und PC
V2("wie viel akku habe ich noch", Art.Akku); V2("wie viel speicher ist noch frei", Art.Speicherplatz);
V2("wie hoch ist die cpu auslastung", Art.Auslastung); V2("wie lange läuft der pc schon", Art.Laufzeit); V2("was ist meine ip", Art.IpAdresse);
V2("was ist ein prozessor", Art.Suche); V2("was ist eine festplatte", Art.Suche);
V2("helligkeit auf 70", Art.Helligkeit, zahl: 70); V2("mach den bildschirm heller", Art.Helligkeit, "heller");
V2("dunkelmodus an", Art.Dunkelmodus); V2("dunkelmodus aus", Art.Hellmodus); V2("hellmodus", Art.Hellmodus);
var papier = V2("leere den papierkorb", Art.Papierkorb); Gleich(true, papier.BrauchtJa, "Papierkorb fragt nach");
V2("abmelden", Art.Abmelden); V2("bildschirm aus", Art.BildschirmAus); V2("bildschirmausschnitt", Art.Ausschnitt);
V2("öffne den papierkorb", Art.Ordner, "RecycleBin");
// Dateien und Web
V2("suche die datei rechnung", Art.DateiSuchen, "rechnung"); V2("öffne das dokument lebenslauf", Art.DateiSuchen, "lebenslauf");
V2("öffne den letzten download", Art.LetzterDownload);
V2("wie wird das wetter morgen in berlin", Art.Wetter, "berlin", text: "morgen"); V2("wetter", Art.Wetter);
V2("übersetze guten morgen auf englisch", Art.Uebersetzen, "en", text: "guten morgen");
V2("was heißt danke auf spanisch", Art.Uebersetzen, "es", text: "danke");
V2("suche auf amazon nach kopfhörer", Art.Suche, "kopfhörer", text: "amazon");
V2("öffne claude.ai", Art.Webseite, "https://claude.ai");
// Verhörer
V2("öffner spotify", Art.Oeffnen, "spotify"); V2("schließt discord", Art.Schliessen, "discord");
// Phonetik und App-Suche nach Gehör
Gleich(Phonetik.Code("spotify"), Phonetik.Code("spotifei"), "Spotify klingt gleich");
Gleich(Phonetik.Code("Müller"), Phonetik.Code("Mueller"), "Umlaute");
Gleich("Spotify", Finde("spotifei"), "nach Gehör");
Gleich("Discord", Finde("diskort"), "nach Gehör 2");
// Speicher: eigene Befehle
var ordner = Path.Combine(Path.GetTempPath(), "jarvislite-test-" + Guid.NewGuid().ToString("N"));
var sp = new Speicher(ordner);
Gleich(2, sp.Makros.Count, "Beispielbefehle beim ersten Start");
Gleich("Zockmodus", sp.MakroFuer("Jarvis, Zockmodus")?.Name, "Makro per Name");
Gleich("Zockmodus", sp.MakroFuer("starte den gaming modus".Replace("den ", ""))?.Name, "Makro per Auslöser");
Gleich((string?)null, sp.MakroFuer("öffne spotify")?.Name, "kein Makro");
sp.Notizen.Add(new Notiz("Notizen", "test", nun));
sp.NotizenSpeichern();
sp.Erinnerungen.Add(new Erinnerung(nun.AddHours(1), "zahnarzt"));
sp.ErinnerungenSpeichern();
var sp2 = new Speicher(ordner);
Gleich(1, sp2.Notizen.Count, "Notizen gespeichert");
Gleich("zahnarzt", sp2.Erinnerungen.FirstOrDefault()?.Text, "Erinnerungen gespeichert");
File.WriteAllText(Path.Combine(ordner, "notizen.json"), "{kaputt");
var sp3 = new Speicher(ordner);
Gleich(0, sp3.Notizen.Count, "kaputte Datei: leer statt Absturz");
Gleich(true, File.Exists(Path.Combine(ordner, "notizen.json.kaputt")), "kaputte Datei beiseitegelegt");
Directory.Delete(ordner, true);

// Antworten
Gleich("Es ist 9 Uhr.", Antworten.Zeit(new DateTime(2026, 12, 16, 9, 0, 0)), "volle Stunde");
Gleich("Es ist 14 Uhr 5.", Antworten.Zeit(new DateTime(2026, 12, 16, 14, 5, 0)), "Uhrzeit");
Gleich("Heute ist Mittwoch, der 16. Dezember 2026.", Antworten.Datum(new DateTime(2026, 12, 16)), "Datum");
Gleich("1 Stunde und 30 Minuten", Antworten.Dauer(5400), "Dauer");
Gleich("45 Sekunden", Antworten.Dauer(45), "Sekunden");

Console.WriteLine(fehler == 0 ? $"OK: {geprueft} Prüfungen" : $"{fehler} von {geprueft} Prüfungen fehlgeschlagen");
return fehler == 0 ? 0 : 1;
