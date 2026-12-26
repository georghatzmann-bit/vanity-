using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Xunit;

namespace ZweitaktSetup.Test
{
    public class EngineTests
    {
        static void Heil(Umfeld u) { Assert.True(u.Vollstaendig(), u.Sys.Alles); Assert.Empty(u.Reste()); }

        // ------------------------------------------------------------ Installieren
        [Theory, InlineData(1), InlineData(2), InlineData(5)]
        public void Neu_AusDemNetz(int sammel)
        {
            using var u = new Umfeld(); u.Veroeffentlichen("1.0.0", u.Inhalt, sammel); var i = u.Los(); Heil(u);
            Assert.Equal("1.0.0", i.Version); Assert.True(File.Exists(i.ExePfad)); Assert.True(File.Exists(Path.Combine(u.Ziel, "ZWEITAKT-Launcher.exe"))); Assert.Equal(Path.Combine(u.Ziel, "ZWEITAKT-Launcher.exe"), u.Sys.Eingetragen.Launcher); Assert.Equal("1.0.0", Einrichter.Finden(u.Ziel).Version);
        }

        [Theory, InlineData(false), InlineData(true)]
        public void MehrereLeitungen_GleichzeitigUndNurTeilstuecke(bool auflegen)
        {
            // 4 Leitungen sind eingestellt. Gezählt wird zweimal: im Launcher (offene Leitungen) und am Server (was wirklich zugleich fließt). StilleMs normal lang, damit ein träger Baurechner kein Neuverbinden auslöst
            using var u = new Umfeld(mb: 6); u.S.PauseMs = 5; u.S.Auflegen = auflegen; var z = new ZaehlQuelle(new NetzQuelle(u.H.Basis, u.H.Fest)); u.Los(e: u.E(z)); Heil(u);
            Assert.True(z.Hoechstens >= 3 && z.Hoechstens <= 4, "im Launcher offen: " + z.Hoechstens); Assert.Equal(0, z.Jetzt); Assert.True(u.S.Hoechstens >= 3 && u.S.Hoechstens <= 4, "am Server gezählt: " + u.S.Hoechstens + ", im Launcher offen: " + z.Hoechstens);
            Assert.All(u.S.Anfragen.Where(a => a.Contains("teil")), a => Assert.Matches(@"bytes=\d+-\d+$", a)); Assert.InRange(u.S.Marken.Count, 3, 10);          // gemerkte Adresse: nicht jede Anfrage läuft über die Weiterleitung
        }

        [Fact]
        public void Fortschritt_SteigtUndEndetBeiEins()
        {
            using var u = new Umfeld(mb: 6); u.S.PauseMs = 25; u.Los(); double v = 0; foreach (var f in u.Melder) { Assert.True(f.Anteil >= v - 1e-9, $"{v} -> {f.Anteil}"); v = f.Anteil; }
            Assert.Equal(1, v); Assert.Contains(u.Melder, f => f.Phase == Phase.Laden && f.Anteil > .2 && f.Anteil < .9 && f.Tempo > 0); Assert.All(u.Melder, f => Assert.False(string.IsNullOrEmpty(f.Text)));
        }

        [Fact]
        public void AusEinemOrdner_OhneInternet() { using var u = new Umfeld(); u.S.Dispose(); u.Los(e: u.E(new OrdnerQuelle(u.Ablage))); Heil(u); Assert.All(u.Melder, f => Assert.True(f.AusOrdner)); }

        [Fact]
        public void QuelleWaehlen()
        {
            using var u = new Umfeld(); var h = u.H; Assert.IsType<OrdnerQuelle>(Quelle.Waehlen(u.Ablage, null, h)); Assert.IsType<OrdnerQuelle>(Quelle.Waehlen("", u.Ablage, h));
            var n = Assert.IsType<NetzQuelle>(Quelle.Waehlen("", u.Wurzel, h)); Assert.Equal(u.S.Adresse + "/rd/zweitakt/manifest.json", n.Adresse(null, "manifest.json")); Assert.Equal(u.S.Adresse + "/rd/zweitakt-v1.0.0/x.bin", n.Adresse("zweitakt-v1.0.0", "x.bin"));
            Assert.Equal("http://127.0.0.1:9/fest/manifest.json", ((NetzQuelle)Quelle.Waehlen("http://127.0.0.1:9/", null, h)).Adresse(null, "manifest.json"));
        }

        [Fact]
        public void Paketjson_ZeigtAufDasFesteReleaseNieAufLatest()
        {
            var h = Herkunft.Lesen(File.ReadAllText(Path.Combine(Wurzel, "installer", "paket.json"))); var n = new NetzQuelle(h.Basis, h.Fest).Adresse(null, "manifest.json");
            Assert.EndsWith("/releases/download/zweitakt/manifest.json", n); Assert.StartsWith("https://", n); Assert.DoesNotContain("latest", n); NetzQuelle.Erlaubt(n);
        }

        // ------------------------------------------------------------ Netz macht Ärger
        [Fact]
        public void Verbindungsabbruch_SetztFort() { using var u = new Umfeld(); u.S.AbbruchNach = (n, k) => n.EndsWith(".bin") && k % 2 == 1 ? 150_000 : -1; Assert.InRange(u.Geladen(() => u.Los()), 3_000_000, 4_600_000); Heil(u); }

        [Fact]
        public void LeitungSchweigt_VerbindetNeu() { using var u = new Umfeld(); u.S.Haengt = (n, k) => n.EndsWith(".bin") && k == 2; var t = Stopwatch.StartNew(); u.Los(); Heil(u); Assert.InRange(t.ElapsedMilliseconds, 500, 9000); }

        [Fact]
        public void ServerFehler503_WirdWiederholt() { using var u = new Umfeld(); u.S.Antwort = (n, k) => n.EndsWith(".bin") && k < 6 ? 503 : 200; u.Los(); Heil(u); }

        [Fact]
        public void AdresseLaeuftAb_HoltNeueWeiterleitung() { using var u = new Umfeld(mb: 6); u.S.PauseMs = 4; u.S.Abgelaufen = m => m < 7 && u.S.Gesendet > 1_500_000; u.Los(); Heil(u); }

        [Fact]
        public void KeinNetz_VerstaendlicheMeldung_UndFortsetzen()
        {
            using var u = new Umfeld(); u.S.Antwort = (n, k) => n.EndsWith(".bin") && k > 4 ? 500 : 200; var e = u.Fehler(); Assert.Equal(Grund.KeinNetz, e.Grund); Assert.Contains("Internet", e.Rat); Assert.True(Einrichter.Angefangen(u.Ziel));
            u.S.Antwort = (n, k) => 200; Assert.InRange(u.Geladen(() => u.Los()), 1, 2_900_000); Heil(u);
        }

        [Fact]
        public void Ausdauer_WartetAufsNetz()
        {
            // Der Ausfall endet nach 24 Absagen, nicht nach einer Uhrzeit: Auf einem langsamen Rechner war die alte Frist (1,2 s ab Testbeginn) vorbei, bevor das Laden ueberhaupt anfing.
            // 24 Absagen auf 4 Leitungen heisst: mindestens eine Leitung wurde 6-mal abgewiesen, also oefter, als es ohne Ausdauer Versuche gibt (4 Pausen)
            using var u = new Umfeld(); int nein = 0; u.S.Antwort = (n, k) => n.EndsWith(".bin") && Interlocked.Increment(ref nein) <= 24 ? 500 : 200; var e = u.E(); e.Ausdauer = true; u.Los(e: e); Heil(u); Assert.True(nein > 24, "Absagen: " + nein); Assert.Contains(u.Melder, f => f.Wartet && f.Text.Contains("Keine Verbindung"));
        }

        [Fact]
        public void Manifest_FehltKurz_BeimHochladen() { using var u = new Umfeld(); u.S.Antwort = (n, k) => n == "manifest.json" && k < 3 ? 404 : 200; Assert.Equal("1.0.0", u.E().Nachsehen(default).Result.Version); }

        [Fact]
        public void Manifest_FehltDauerhaft()
        {
            using var u = new Umfeld(); u.S.Antwort = (n, k) => 404; var e = Assert.IsType<SetupFehler>(Assert.Throws<AggregateException>(() => u.E().Nachsehen(default).Wait()).InnerException); Assert.Equal(Grund.NichtGefunden, e.Grund); Assert.Contains("hochgeladen", e.Message); Assert.Contains("von selbst", e.Rat);
        }

        [Fact]
        public void Manifest_NeueresFormat() { using var u = new Umfeld(); var p = Path.Combine(u.Ablage, "fest", "manifest.json"); File.WriteAllText(p, File.ReadAllText(p).Replace("\"format\": 2", "\"format\": 3")); Assert.Equal(Grund.LauncherZuAlt, Assert.IsType<SetupFehler>(Assert.Throws<AggregateException>(() => u.E().Nachsehen(default).Wait()).InnerException).Grund); }

        [Fact]
        public void FalschePruefsumme_EinmalNeu() { using var u = new Umfeld(); u.S.Verfaelscht = (n, k) => n.EndsWith(".bin") && k <= 2; u.Los(); Heil(u); Assert.Contains("Prüfsumme falsch", u.Sys.Alles); }

        [Fact]
        public void FalschePruefsumme_Dauerhaft() { using var u = new Umfeld(); u.S.Verfaelscht = (n, k) => n.EndsWith("teil1.bin"); Assert.Equal(Grund.Beschaedigt, u.Fehler().Grund); Assert.False(Directory.Exists(u.Spielordner)); }

        [Fact]
        public void Verzeichnis_Verfaelscht() { using var u = new Umfeld(); u.S.Verfaelscht = (n, k) => n.EndsWith(".gz"); Assert.Equal(Grund.Beschaedigt, u.Fehler().Grund); }

        [Fact]
        public void ServerOhneTeilstuecke_KlareMeldung() { using var u = new Umfeld(); u.S.KannTeile = false; Assert.Equal(Grund.KeinNetz, u.Fehler().Grund); }

        [Theory, InlineData("http://beispiel.invalid/x"), InlineData("ftp://beispiel.invalid/x"), InlineData("http://192.168.1.4/x")]
        public void NurVerschluesselt(string a) { Assert.Throws<IOException>(() => NetzQuelle.Erlaubt(a)); NetzQuelle.Erlaubt("https://github.com/x"); NetzQuelle.Erlaubt("http://127.0.0.1:80/x"); }

        // ------------------------------------------------------------ Pause, Abbruch, Neustart
        [Fact]
        public void Pause_UndWeiter()
        {
            using var u = new Umfeld(mb: 6); u.S.PauseMs = 6; var e = u.E(); int n = 0; long beiPause = 0, nachPause = 0;
            u.Extra = f => { if (f.Phase == Phase.Laden && f.Anteil > .3 && Interlocked.Exchange(ref n, 1) == 0) { e.Pause.Anhalten(); Task.Run(async () => { await Task.Delay(400); beiPause = u.S.Gesendet; await Task.Delay(500); nachPause = u.S.Gesendet; e.Pause.Weiter(); }); } };
            Assert.InRange(u.Geladen(() => u.Los(e: e)), 6_000_000, 8_000_000); Heil(u); Assert.Equal(1, n); Assert.Equal(beiPause, nachPause); Assert.InRange(beiPause, 1_000_000, 4_500_000);
        }

        static void Abbrechen(Umfeld u, double bei) { u.S.PauseMs = 6; using var c = new CancellationTokenSource(); u.Extra = f => { if (f.Phase == Phase.Laden && f.Anteil > bei) c.Cancel(); }; Assert.ThrowsAny<OperationCanceledException>(() => u.Los(ct: c.Token)); u.Extra = _ => { }; u.S.PauseMs = 0; }

        [Fact]
        public void Abbruch_DannFortsetzen()
        {
            using var u = new Umfeld(mb: 6); Abbrechen(u, .5); Assert.True(Einrichter.Angefangen(u.Ziel)); Assert.Null(Einrichter.Finden(u.Ziel)); Assert.False(Directory.Exists(u.Spielordner));
            Assert.InRange(u.Geladen(() => u.Los()), 1_000_000, 4_200_000); Heil(u); Assert.Contains("Fortsetzen:", u.Sys.Alles);
        }

        [Fact]
        public void Fortsetzen_MerktLoecherNachStromausfall()
        {
            using var u = new Umfeld(mb: 6); Abbrechen(u, .6); var p = Path.Combine(u.Ziel, "spiel.neu", "ZweitaktHeimsheim.pck"); using (var f = File.OpenWrite(p)) f.Write(new byte[900_000]); u.Los(); Heil(u); Assert.DoesNotContain(" 0 sind unbrauchbar", u.Sys.Alles);
        }

        [Fact]
        public void AngefangenerDownload_HilftDerNaechstenVersion()
        {
            using var u = new Umfeld(mb: 6); Abbrechen(u, .6); u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); long n = u.Geladen(() => u.Los()); Heil(u); Assert.InRange(n, 1, 4_200_000); Assert.Equal("1.0.1", Einrichter.Finden(u.Ziel).Version);
        }

        [Fact]
        public void Abbruch_Verwerfen() { using var u = new Umfeld(mb: 6); Abbrechen(u, .3); u.E().Verwerfen(u.Ziel); Assert.False(Directory.Exists(u.Ziel)); }

        // ------------------------------------------------------------ Ordner und Platz
        [Fact]
        public void KeinPlatz_VorDemLaden() { using var u = new Umfeld(); u.Sys.Frei = 5_000_000; var e = u.Fehler(); Assert.Equal(Grund.KeinPlatz, e.Grund); Assert.Contains("fehlen noch", e.Rat); Assert.DoesNotContain(u.S.Anfragen, a => a.Contains(".bin")); }

        [Fact]
        public void SpielLaeuft() { using var u = new Umfeld(); u.Los(); u.Sys.Laeuft = "ZweitaktHeimsheim.exe"; Assert.Equal(Grund.SpielLaeuft, u.Fehler().Grund); Assert.Equal(Grund.SpielLaeuft, Assert.Throws<SetupFehler>(() => u.E().Deinstallieren(u.Ziel, null)).Grund); u.Sys.Laeuft = null; Heil(u); }

        [Fact]
        public void FremderVollerOrdner_BekommtUnterordner() { using var u = new Umfeld(); var o = Path.Combine(u.Wurzel, "voll"); Directory.CreateDirectory(o); File.WriteAllText(Path.Combine(o, "wichtig.txt"), "x"); var a = u.A(); a.Ziel = o; var i = u.Los(a); Assert.Equal(Path.Combine(o, "ZweitaktHeimsheim"), i.Ordner); Assert.True(u.Vollstaendig(i.Spiel)); Assert.True(File.Exists(Path.Combine(o, "wichtig.txt"))); }

        [Fact]
        public void LaufwerksWurzel_BekommtUnterordner() => Assert.EndsWith("ZweitaktHeimsheim", Einrichter.ZielBestimmen(OperatingSystem.IsWindows() ? "C:\\" : "/"));

        [Theory, InlineData(""), InlineData("   "), InlineData(null)]
        public void LeererOrdner(string o) => Assert.Equal(Grund.Ordner, Assert.Throws<SetupFehler>(() => Einrichter.ZielBestimmen(o)).Grund);

        [Theory, InlineData("../x"), InlineData("a/../../x"), InlineData("/etc/x"), InlineData("C:\\x"), InlineData("a\\..\\..\\x"), InlineData("x:y"), InlineData(""), InlineData("a//b"), InlineData("a/ ./b"), InlineData("spiel. /x"), InlineData("Autostart.lnk")]
        public void PaketDarfZielNichtVerlassen(string p) => Assert.Throws<FormatException>(() => Manifest.Sicher(p));

        [Fact]
        public void VerzeichnisMitFalschenStellen_WirdAbgelehnt()
        {
            byte[] Gz(string t) { var ms = new MemoryStream(); using (var g = new System.IO.Compression.GZipStream(ms, System.IO.Compression.CompressionLevel.Fastest, true)) g.Write(Encoding.UTF8.GetBytes(t)); return ms.ToArray(); }
            var sha = new string('a', 64); string V(string stueck, string datei) => "{\"format\":2,\"version\":\"1\",\"exe\":\"a.exe\",\"ordner\":\"zweitakt-v1\",\"sammel\":[{\"name\":\"t.bin\",\"groesse\":100}],\"stuecke\":[[" + stueck + "]],\"dateien\":[" + datei + "]}"; var gut = "{\"pfad\":\"a.exe\",\"groesse\":10,\"stuecke\":[0]}";
            Assert.Equal(10, Verzeichnis.Lesen(Gz(V("10,0,0,10,0,\"" + sha + "\"", gut))).Groesse);
            foreach (var s in new[] { "10,0,95,10,0,\"" + sha + "\"", "10,1,0,10,0,\"" + sha + "\"", "99999999,0,0,10,0,\"" + sha + "\"", "10,0,-5,10,0,\"" + sha + "\"", "10,0,0,10,0,\"kurz\"", "10,0,0" }) Assert.Throws<FormatException>(() => Verzeichnis.Lesen(Gz(V(s, gut))));
            foreach (var d in new[] { gut.Replace("a.exe", "../a.exe"), gut.Replace("[0]", "[1]"), gut.Replace(":10", ":11"), gut + "," + gut.Replace("a.exe", "A.EXE"), gut.Replace("a.exe", "b.exe") }) Assert.Throws<FormatException>(() => Verzeichnis.Lesen(Gz(V("10,0,0,10,0,\"" + sha + "\"", d))));
        }

        // ------------------------------------------------------------ Update
        [Fact]
        public void Update_LaedtNurDieGeaendertenStuecke()
        {
            using var u = new Umfeld(mb: 6); var da = u.Los(); File.WriteAllText(Path.Combine(u.Spielordner, "mein bild.png"), "x"); u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1"));
            Assert.InRange(u.E().UpdateGroesse(da, u.M, default).Result, Umfeld.Stk, Umfeld.Stk + 100); long n = u.Geladen(() => u.Los()); Heil(u); Assert.InRange(n, Umfeld.Stk, Umfeld.Stk + 8000); Assert.True(File.Exists(Path.Combine(u.Spielordner, "mein bild.png"))); Assert.Equal("1.0.1", Einrichter.Finden(u.Ziel).Version); Assert.Contains("Vom alten Spiel übernommen", u.Sys.Alles);
        }

        [Fact]
        public void Update_AltesSpielHatKaputteStelle_LaedtSieMit() { using var u = new Umfeld(mb: 6); u.Los(); using (var f = File.OpenWrite(Path.Combine(u.Spielordner, "ZweitaktHeimsheim.pck"))) { f.Position = 2_000_000; f.Write(new byte[10]); } u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); Assert.InRange(u.Geladen(() => u.Los()), 2 * Umfeld.Stk, 2 * Umfeld.Stk + 8000); Heil(u); }

        [Fact]
        public void UpdateScheitert_AltesSpielBleibtHeil() { using var u = new Umfeld(); u.Los(); var alt = u.Inhalt; u.Veroeffentlichen("1.0.1", Umfeld.Spiel(9, 3, "1.0.1")); u.S.Antwort = (n, k) => n.EndsWith(".bin") && k > 2 ? 500 : 200; u.Fehler(); u.Inhalt = alt; Assert.True(u.Vollstaendig()); Assert.Equal("1.0.0", Einrichter.Finden(u.Ziel).Version); }

        [Fact]
        public void AbsturzMittenImTausch_WirdGeheilt() { using var u = new Umfeld(); u.Los(); Directory.Move(u.Spielordner, Path.Combine(u.Ziel, "spiel.alt")); Assert.Null(Einrichter.Finden(u.Ziel)); u.E().Heilen(u.Ziel); Heil(u); Assert.Equal("1.0.0", Einrichter.Finden(u.Ziel).Version); }

        [Fact]
        public void AlteInstallation01_WirdAbgeloest()
        {
            using var u = new Umfeld(); Directory.CreateDirectory(Path.Combine(u.Ziel, "lizenzen", "Übersicht")); foreach (var d in new[] { "ZweitaktHeimsheim.exe", "ZweitaktHeimsheim.pck", "ZWEITAKT-Setup.exe", "meins.txt", "lizenzen/Übersicht/a.txt" }) File.WriteAllText(Path.Combine(u.Ziel, d), "alt");
            File.WriteAllText(Path.Combine(u.Ziel, ".zweitakt.json"), "{\"name\":\"ZWEITAKT: HEIMSHEIM\",\"version\":\"0.1.0\",\"exe\":\"ZweitaktHeimsheim.exe\",\"desktop\":true,\"startmenue\":true,\"dateien\":[\"ZweitaktHeimsheim.exe\",\"ZweitaktHeimsheim.pck\",\"lizenzen/Übersicht/a.txt\"]}");
            var i = Einrichter.Finden(u.Ziel); Assert.True(i.Uralt); Assert.Equal("0.1.0", i.Version); Assert.Equal(u.Ziel, i.Spiel); Assert.Equal(u.Ziel, Einrichter.ZielBestimmen(u.Ziel)); i = u.Los(); Assert.False(i.Uralt); Assert.True(u.Vollstaendig()); Assert.Equal(new[] { "meins.txt" }, u.Reste());
        }

        [Fact]
        public void Launcher_NeuerBleibtLiegen_UndNeuerKommtAusDerAblage() { using var u = new Umfeld(); var p = Path.Combine(u.Wurzel, "x.neu"); u.E().LauncherHolen(u.M, p, default).Wait(); Assert.StartsWith("MZ", File.ReadAllText(p)); u.S.Verfaelscht = (n, k) => true; Assert.ThrowsAny<Exception>(() => u.E().LauncherHolen(u.M, p + "2", default).Wait()); Assert.False(File.Exists(p + "2")); }

        // ------------------------------------------------------------ Prüfen und Reparieren
        [Fact]
        public void Reparatur_LaedtNurKaputteStuecke()
        {
            using var u = new Umfeld(mb: 6); var da = u.Los(); using (var f = File.OpenWrite(Path.Combine(u.Spielordner, "ZweitaktHeimsheim.pck"))) { f.Position = 1_050_000; f.Write(new byte[10]); f.Position = 3_050_000; f.Write(new byte[10]); } File.Delete(Path.Combine(u.Spielordner, "lizenzen", "Übersicht", "Schriften und Quellen.txt"));
            int k = 0; long n = u.Geladen(() => k = u.E().Reparieren(u.A(), da, null, default).Result); Assert.Equal(3, k); Heil(u); Assert.InRange(n, 2 * Umfeld.Stk, 2 * Umfeld.Stk + 100);
        }

        [Fact]
        public void Reparatur_GekuerzteDatei() { using var u = new Umfeld(); var da = u.Los(); using (var f = File.OpenWrite(Path.Combine(u.Spielordner, "ZweitaktHeimsheim.pck"))) f.SetLength(1_000_000); u.E().Reparieren(u.A(), da, null, default).Wait(); Heil(u); }

        [Fact]
        public void Reparatur_AllesHeil_LaedtNichts() { using var u = new Umfeld(); var da = u.Los(); Assert.Equal(0, u.Geladen(() => Assert.Equal(0, u.E().Reparieren(u.A(), da, null, default).Result))); }

        [Fact]
        public void Reparatur_ListeFehlt() { using var u = new Umfeld(); var da = u.Los(); File.Delete(Path.Combine(u.Spielordner, ".verzeichnis.gz")); File.WriteAllText(Path.Combine(u.Spielordner, "doppelt.dat"), "x"); u.E().Reparieren(u.A(), da, null, default).Wait(); Heil(u); Assert.Equal(0, u.E().Reparieren(u.A(), Einrichter.Finden(u.Ziel), null, default).Result); }

        // ------------------------------------------------------------ Umziehen und Entfernen
        [Fact]
        public void Umziehen()
        {
            using var u = new Umfeld(); var da = u.Los(); File.WriteAllText(Path.Combine(u.Spielordner, "meins.txt"), "x"); var nach = Path.Combine(u.Wurzel, "Neuer Ort"); var i = u.E().Umziehen(u.A(), da, nach, default).Result;
            Assert.Equal(nach, i.Ordner); Assert.True(u.Vollstaendig(i.Spiel)); Assert.True(File.Exists(Path.Combine(i.Spiel, "meins.txt"))); Assert.Equal(nach, u.Sys.Eingetragen.Ordner); Assert.True(File.Exists(Path.Combine(nach, "ZWEITAKT-Launcher.exe"))); Assert.Null(Einrichter.Finden(u.Ziel)); u.E().AufraeumenAlt(u.Ziel); Assert.False(Directory.Exists(u.Ziel));
            Assert.ThrowsAny<Exception>(() => u.E().Umziehen(u.A(), i, Path.Combine(nach, "drin"), default).Wait());
        }

        [Fact]
        public void Deinstallieren_LaesstSpielstaendeUndEigeneDateien()
        {
            using var u = new Umfeld(); u.Los(); var s = Path.Combine(u.Sys.AppDaten, "Godot", "app_userdata", "ZWEITAKT- HEIMSHEIM"); Directory.CreateDirectory(s); File.WriteAllText(Path.Combine(s, "spielstand.json"), "{}"); File.WriteAllText(Path.Combine(u.Spielordner, "meins.txt"), "x");
            u.E().Deinstallieren(u.Ziel, null); Assert.True(File.Exists(Path.Combine(s, "spielstand.json"))); Assert.Equal(new[] { Path.Combine(u.Spielordner, "meins.txt") }, Directory.GetFiles(u.Ziel, "*", SearchOption.AllDirectories)); Assert.Equal(1, u.Sys.Ausgetragen);
        }

        [Fact]
        public void Deinstallieren_MitSpielstaenden_NurDieserOrdner()
        {
            using var u = new Umfeld(); u.Los(); var g = Path.Combine(u.Sys.AppDaten, "Godot", "app_userdata"); foreach (var n in new[] { "ZWEITAKT- HEIMSHEIM", "Anderes Spiel" }) { Directory.CreateDirectory(Path.Combine(g, n)); File.WriteAllText(Path.Combine(g, n, "a.json"), "{}"); }
            u.E().Deinstallieren(u.Ziel, "ZWEITAKT- HEIMSHEIM"); Assert.False(Directory.Exists(u.Ziel)); Assert.Equal(new[] { Path.Combine(g, "Anderes Spiel") }, Directory.GetDirectories(g)); Assert.Throws<FormatException>(() => u.E().SpielstandOrdner("../.."));
        }

        [Fact]
        public void Deinstallieren_OhneInstallation() { using var u = new Umfeld(); Directory.CreateDirectory(u.Ziel); Assert.Equal(Grund.KeineInstallation, Assert.Throws<SetupFehler>(() => u.E().Deinstallieren(u.Ziel, null)).Grund); }

        // ------------------------------------------------------------ Einstellungen
        [Fact]
        public void Einstellungen_FremdesBleibtZeichenFuerZeichen()
        {
            using var u = new Umfeld(); var p = Path.Combine(u.Wurzel, "e", "einstellungen.json"); Directory.CreateDirectory(Path.GetDirectoryName(p));
            var vor = "{\"fassung\":2.0,\"preset\":\"hoch\",\"unbekannt\":{\"preset\":\"x\",\"l\":[1.0,\"a,}\\\"b\"]},\"stufe_auto\":true, \"auto_02\":true,\"auto_stand\":{\"karte\":\"RTX\",\"welt\":0},\"vol_music\":0.45,\"tasten\":{\"gas\":87},\"render_scale\":1.0,\"zahl\":1.2300}"; File.WriteAllText(p, vor); var e = new SpielEinstellungen(p); Assert.Equal("auto", e.Grafik);
            e.MusikSetzen(.3); Assert.Equal(vor.Replace("0.45", "0.3"), File.ReadAllText(p)); e.GrafikSetzen("mittel"); Assert.Equal("mittel", e.Grafik); Assert.Equal(.77, e.Schaerfe); var t = File.ReadAllText(p); Assert.Contains("\"unbekannt\":{\"preset\":\"x\",\"l\":[1.0,\"a,}\\\"b\"]}", t); Assert.Contains("\"zahl\":1.2300}", t); Assert.Contains("\"auto_stand\"", t);
            e.GrafikSetzen("auto"); Assert.Equal("auto", e.Grafik); Assert.DoesNotContain("auto_stand", File.ReadAllText(p)); e.VollbildSetzen(false); e.GesamtSetzen(1); Assert.False(e.Vollbild); Assert.Equal(1, e.Gesamt); Assert.NotNull(Json.Lesen(File.ReadAllText(p))); e.Zuruecksetzen(); Assert.Equal("auto", e.Grafik); Assert.Contains("\"tasten\":{\"gas\":87}", File.ReadAllText(p));
        }

        [Fact]
        public void Einstellungen_OhneDatei_UndKaputteDatei()
        {
            using var u = new Umfeld(); var p = Path.Combine(u.Wurzel, "neu", "einstellungen.json"); var e = new SpielEinstellungen(p); Assert.Equal("auto", e.Grafik); Assert.Equal(.45, e.Musik); Assert.False(File.Exists(p)); e.GrafikSetzen("ultra"); Assert.Equal("ultra", new SpielEinstellungen(p).Grafik);
            File.WriteAllText(p, "{\"preset\":"); e = new SpielEinstellungen(p); Assert.False(e.Lesbar); e.VollbildSetzen(false); Assert.False(new SpielEinstellungen(p).Vollbild);
        }

        [Theory, InlineData("{}", "{\"a\":1}"), InlineData("", "{\"a\":1}"), InlineData("{\"a\":[1,2]}", "{\"a\":1}"), InlineData("{\n  \"b\": 2\n}", "{\n  \"b\": 2,\"a\":1\n}")]
        public void JsonText_Setzen(string vor, string nach) => Assert.Equal(nach, JsonText.Setzen(vor, "a", 1.0));
        [Theory, InlineData("{\"a\":1,\"b\":2}", "{\"b\":2}"), InlineData("{\"b\":2,\"a\":{\"x\":[1]}}", "{\"b\":2}"), InlineData("{\"a\":1}", "{}"), InlineData("{\"b\":1}", "{\"b\":1}")]
        public void JsonText_Entfernen(string vor, string nach) => Assert.Equal(nach, JsonText.Entfernen(vor, "a"));

        // ------------------------------------------------------------ Kleinteile
        [Fact]
        public void Json_HinUndZurueck()
        {
            var t = "{\"a\":[1,2.5,-3e2],\"b\":{\"c\":\"Ä\\n\\\"x\\\"\",\"d\":null,\"e\":true}}"; var o = (Dictionary<string, object>)Json.Lesen(t); Assert.Equal("Ä\n\"x\"", ((Dictionary<string, object>)o["b"])["c"]); Assert.Equal(Json.Schreiben(o), Json.Schreiben(Json.Lesen(Json.Schreiben(o))));
            foreach (var k in new[] { "", "{", "{\"a\"}", "[1,]x", "{\"a\":1}}" }) Assert.ThrowsAny<Exception>(() => Json.Lesen(k));
        }

        [Fact]
        public void Schalter_LesenUndWeitergeben()
        {
            var s = Schalter.Lesen(new[] { "/still", "--ordner=C:\\Meine Spiele\\Z", "/quelle=\"D:\\x\"", "/test", "/ohnedesktop", "/altweg=C:\\alt", "/quatsch" }); Assert.True(s.Still && s.Test && !s.Desktop && s.Startmenue); Assert.Equal("C:\\Meine Spiele\\Z", s.Ordner); Assert.Equal("D:\\x", s.Quelle); Assert.Equal("C:\\alt", s.AltWeg); Assert.Single(s.Unbekannt);
            var z = s.Zeile("C:\\orig\\ZWEITAKT-Launcher.exe"); Assert.Contains("\"/ordner=C:\\Meine Spiele\\Z\"", z); Assert.Contains("\"/aus=C:\\orig\\ZWEITAKT-Launcher.exe\"", z); Assert.DoesNotContain("umziehen", z);
        }

        [Fact]
        public void Versionen() { Assert.True(Einrichter.Vergleich("1.0.9", "1.0.10") < 0); Assert.Equal(0, Einrichter.Vergleich("1.0", "1.0.0")); Assert.True(Einrichter.Vergleich("0.2.0", "0.1.0") > 0); Assert.True(Einrichter.Vergleich("0.0.0", "0.1.0") < 0); }

        // ------------------------------------------------------------ zusammen mit tools/ablage.py (echtes LZMA, echtes Schneiden)
        static string Wurzel { get { var p = AppContext.BaseDirectory; while (!File.Exists(Path.Combine(p, "installer", "paket.json"))) p = Path.GetDirectoryName(p); return p; } }
        static void Py(params string[] a)
        {
            var i = new ProcessStartInfo(OperatingSystem.IsWindows() ? "python" : "python3") { RedirectStandardOutput = true, RedirectStandardError = true }; foreach (var x in a) i.ArgumentList.Add(x); using var p = Process.Start(i); var e = p.StandardError.ReadToEndAsync(); var o = p.StandardOutput.ReadToEnd(); p.WaitForExit(); Assert.True(p.ExitCode == 0, o + e.Result);
        }

        [Fact]
        public void EchteAblage_InstallierenUndAktualisieren()
        {
            using var u = new Umfeld(); string spiel = Path.Combine(u.Wurzel, "app"), a1 = Path.Combine(u.Wurzel, "a1"), a2 = Path.Combine(u.Wurzel, "a2"), la = Path.Combine(u.Wurzel, "l.exe"); File.WriteAllBytes(la, Encoding.ASCII.GetBytes("MZ" + new string('x', 5000)));
            Py(Path.Combine(Wurzel, "installer", "werkzeug", "testspiel.py"), spiel, "-", "9"); Py(Path.Combine(Wurzel, "tools", "ablage.py"), spiel, "--version=0.9.0", "--launcher=" + la, "--aus=" + a1, "--kerne=2");
            void Setze(string a, string v) { u.M = Manifest.Lesen(File.ReadAllText(Path.Combine(a, "fest", "manifest.json"))); u.S.Ordner["zweitakt-v" + v] = Path.Combine(a, "version"); u.Inhalt = Directory.GetFiles(spiel, "*", SearchOption.AllDirectories).ToDictionary(f => f.Substring(spiel.Length + 1).Replace('\\', '/'), File.ReadAllBytes); }
            Setze(a1, "0.9.0"); u.Los(); Heil(u); var vz = Verzeichnis.Lesen(File.ReadAllBytes(Path.Combine(u.Spielordner, ".verzeichnis.gz"))); Assert.Contains(vz.Stuecke, s => s.Art % 1000 > 0);
            var pck = Path.Combine(spiel, "ZweitaktHeimsheim.pck"); using (var f = File.OpenWrite(pck)) { f.Position = 4_000_000; f.Write(Encoding.UTF8.GetBytes(string.Concat(Enumerable.Repeat("func _process(d): pass\n", 400)))); }
            Py(Path.Combine(Wurzel, "tools", "ablage.py"), spiel, "--version=0.9.1", "--launcher=" + la, "--aus=" + a2, "--alt=" + a1, "--kerne=2"); Setze(a2, "0.9.1"); long n = u.Geladen(() => u.Los()); Heil(u); Assert.InRange(n, 1, 3_500_000); Assert.Equal("0.9.1", Einrichter.Finden(u.Ziel).Version);
        }
    }
}
