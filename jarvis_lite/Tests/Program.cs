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

// Antworten
Gleich("Es ist 9 Uhr.", Antworten.Zeit(new DateTime(2026, 12, 16, 9, 0, 0)), "volle Stunde");
Gleich("Es ist 14 Uhr 5.", Antworten.Zeit(new DateTime(2026, 12, 16, 14, 5, 0)), "Uhrzeit");
Gleich("Heute ist Mittwoch, der 16. Dezember 2026.", Antworten.Datum(new DateTime(2026, 12, 16)), "Datum");
Gleich("1 Stunde und 30 Minuten", Antworten.Dauer(5400), "Dauer");
Gleich("45 Sekunden", Antworten.Dauer(45), "Sekunden");

Console.WriteLine(fehler == 0 ? $"OK: {geprueft} Prüfungen" : $"{fehler} von {geprueft} Prüfungen fehlgeschlagen");
return fehler == 0 ? 0 : 1;
