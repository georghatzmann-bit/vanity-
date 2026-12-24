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
        static string N(int i, string v = "1.0.0") => $"ZWEITAKT-Heimsheim-App-{v}-win-x64.teil{i}.zip";

        // ---------------------------------------------------------------- Neu installieren
        [Theory, InlineData(1), InlineData(2), InlineData(5)]
        public void Neu_AusDemNetz(int teile)
        {
            using var u = new Umfeld(teile); var i = u.Los();
            Assert.True(u.Vollstaendig()); Assert.Equal("1.0.0", i.Version); Assert.Empty(u.Reste()); Assert.Equal(teile, u.S.Anfragen.Count);
            Assert.Equal(u.Ziel, u.Sys.Eingetragen.Ordner); Assert.True(File.Exists(u.Sys.Eingetragen.Exe)); Assert.Equal(u.Inhalt.Sum(x => (long)x.Value.Length), u.Sys.Eingetragen.Groesse);
        }

        [Fact]
        public void Fortschritt_SteigtUndEndetBeiEins()
        {
            using var u = new Umfeld(3); u.S.PauseMs = 12; u.Los(); var w = u.Melder.Where(f => f.Phase == Phase.Laden).Select(f => f.Anteil).ToList();
            Assert.True(w.Count > 5); for (int k = 1; k < w.Count; k++) Assert.True(w[k] >= w[k - 1] - 1e-9, $"{w[k - 1]} -> {w[k]}");
            Assert.Equal(1, u.Melder.Last().Anteil); Assert.Contains(u.Melder, f => f.Teil == 3 && f.Teile == 3); Assert.Contains(u.Melder, f => f.Tempo > 0);
        }

        [Fact]
        public void Teil1_WirdEntpacktWaehrendTeil2Laedt()
        {
            using var u = new Umfeld(2); var pck = Path.Combine(u.Ziel + ".zt-neu", "ZweitaktHeimsheim.pck"); bool schonDa = false;
            u.S.Bremse = async (n, k) => { if (n == N(2)) for (int i = 0; i < 100 && !schonDa; i++) { schonDa = File.Exists(pck) && new FileInfo(pck).Length > 0; await Task.Delay(20); } };
            u.Los(); Assert.True(schonDa); Assert.True(u.Vollstaendig());
        }

        [Fact]
        public void Offline_TeileNebenDemSetup()
        {
            using var u = new Umfeld(3); u.M.Basis = "http://127.0.0.1:1"; u.Los(u.A(neben: u.Paket)); Assert.True(u.Vollstaendig()); Assert.Empty(u.S.Anfragen); Assert.True(u.Melder.Any(f => f.AusOrdner)); Assert.Equal(3, Directory.GetFiles(u.Paket, "*.zip").Length);
        }

        [Fact]
        public void EigeneQuelle_Ordner() { using var u = new Umfeld(2); u.M.Basis = "http://127.0.0.1:1"; u.Los(u.A(quelle: u.Paket)); Assert.True(u.Vollstaendig()); }

        [Fact]
        public void EigeneQuelle_Webadresse() { using var u = new Umfeld(2); u.M.Basis = "http://127.0.0.1:1"; u.Los(u.A(quelle: u.S.Adresse + "/")); Assert.True(u.Vollstaendig()); Assert.Equal(2, u.S.Anfragen.Count); }

        [Fact]
        public void Gemischt_EinTeilLiegtDaRestAusDemNetz()
        {
            using var u = new Umfeld(3); var n = Path.Combine(u.Wurzel, "neben"); Directory.CreateDirectory(n); File.Copy(Path.Combine(u.Paket, N(2)), Path.Combine(n, N(2)));
            u.Los(u.A(neben: n)); Assert.True(u.Vollstaendig()); Assert.Equal(2, u.S.Anfragen.Count); Assert.DoesNotContain(u.S.Anfragen, a => a.StartsWith(N(2)));
        }

        [Fact]
        public void BeschaedigterTeilNebenDemSetup_WirdNeuGeladen()
        {
            using var u = new Umfeld(2); var n = Path.Combine(u.Wurzel, "neben"); Directory.CreateDirectory(n); var b = File.ReadAllBytes(Path.Combine(u.Paket, N(1))); b[500] ^= 1; File.WriteAllBytes(Path.Combine(n, N(1)), b);
            u.Los(u.A(neben: n)); Assert.True(u.Vollstaendig()); Assert.Contains(u.S.Anfragen, a => a.StartsWith(N(1)));
        }

        // ---------------------------------------------------------------- Netz mit Macken
        [Fact]
        public void Verbindungsabbruch_SetztFort()
        {
            using var u = new Umfeld(2); u.S.AbbruchNach = (n, k) => k <= 3 ? 200_000 : -1; u.Los(); Assert.True(u.Vollstaendig());
            Assert.Contains(u.S.Anfragen, a => a.Contains("bytes=200000-")); Assert.Contains(u.S.Anfragen, a => a.Contains("bytes=600000-"));
        }

        [Fact]
        public void ServerOhneFortsetzen_FaengtVonVornAn() { using var u = new Umfeld(2); u.S.KannFortsetzen = false; u.S.AbbruchNach = (n, k) => k == 1 ? 300_000 : -1; u.Los(); Assert.True(u.Vollstaendig()); }

        [Fact]
        public void LeitungSchweigt_VerbindetNeu() { using var u = new Umfeld(2); u.S.Haengt = (n, k) => k == 1; var t = Stopwatch.StartNew(); u.Los(); Assert.True(u.Vollstaendig()); Assert.True(t.Elapsed.TotalSeconds < 12); }

        [Fact]
        public void ServerFehler500_WirdWiederholt() { using var u = new Umfeld(1); u.S.Antwort = (n, k) => k < 4 ? 503 : 200; u.Los(); Assert.Equal(4, u.S.Anfragen.Count); Assert.True(u.Vollstaendig()); }

        [Fact]
        public void KeinNetz_VerstaendlicheMeldungMitAdresse()
        {
            using var u = new Umfeld(2); u.M.Basis = "http://127.0.0.1:1"; var e = u.Fehler(); Assert.Equal(Grund.KeinNetz, e.Grund); Assert.Contains("Internet", e.Rat); Assert.Contains("https://beispiel.invalid/seite", e.Rat); Assert.False(Directory.Exists(u.Ziel)); Assert.Null(u.Sys.Eingetragen);
        }

        [Fact]
        public void NichtGefunden_SofortKlar() { using var u = new Umfeld(2); u.S.Antwort = (n, k) => 404; var e = u.Fehler(); Assert.Equal(Grund.NichtGefunden, e.Grund); Assert.Single(u.S.Anfragen); }

        [Fact]
        public void FalschePruefsumme_EinmalNeu() { using var u = new Umfeld(2); u.S.Verfaelscht = (n, k) => n == N(1) && k == 1; u.Los(); Assert.True(u.Vollstaendig()); Assert.Equal(3, u.S.Anfragen.Count); }

        [Fact]
        public void FalschePruefsumme_Dauerhaft() { using var u = new Umfeld(2); u.S.Verfaelscht = (n, k) => n == N(2); var e = u.Fehler(); Assert.Equal(Grund.Beschaedigt, e.Grund); Assert.False(Directory.Exists(u.Ziel)); }

        // ---------------------------------------------------------------- Abbrechen und später weitermachen
        [Fact]
        public void Abbruch_DannFortsetzen()
        {
            using var u = new Umfeld(3); u.S.PauseMs = 15; using var c = new CancellationTokenSource(); u.Extra = f => { if (f.Anteil > .55) c.Cancel(); };
            Assert.ThrowsAny<OperationCanceledException>(() => u.Los(ct: c.Token)); Assert.False(Directory.Exists(u.Ziel)); Assert.Null(u.Sys.Eingetragen); Assert.NotEmpty(u.Reste());
            int vorher = u.S.Anfragen.Count; u.Extra = _ => { }; u.S.PauseMs = 0; u.Los(); Assert.True(u.Vollstaendig()); Assert.Empty(u.Reste());
            Assert.DoesNotContain(u.S.Anfragen.Skip(vorher), a => a.StartsWith(N(1)));           // Teil 1 war schon fertig entpackt
        }

        [Fact]
        public void Abbruch_Verwerfen() { using var u = new Umfeld(3); u.S.PauseMs = 15; using var c = new CancellationTokenSource(); u.Extra = f => { if (f.Anteil > .3) c.Cancel(); }; Assert.ThrowsAny<OperationCanceledException>(() => u.Los(ct: c.Token)); u.E().Verwerfen(u.Ziel); Assert.Empty(u.Reste()); }

        [Fact]
        public void ResteEinerAnderenVersion_WerdenNichtVermischt()
        {
            using var u = new Umfeld(3); var arbeit = u.Ziel + ".zt-neu"; Directory.CreateDirectory(arbeit); File.WriteAllText(Path.Combine(arbeit, "alt.txt"), "alt"); File.WriteAllText(Path.Combine(arbeit, ".stand.json"), "{\"kennung\": \"anders\", \"fertig\": [0,1,2]}");
            u.Los(); Assert.True(u.Vollstaendig()); Assert.False(File.Exists(Path.Combine(u.Ziel, "alt.txt")));
        }

        // ---------------------------------------------------------------- Platz, Ordner, laufendes Spiel
        [Fact]
        public void KeinPlatz_VorDemLaden() { using var u = new Umfeld(2); u.Sys.Frei = 5_000_000; var e = u.Fehler(); Assert.Equal(Grund.KeinPlatz, e.Grund); Assert.Contains("fehlen", e.Rat); Assert.Empty(u.S.Anfragen); Assert.False(Directory.Exists(u.Ziel)); }

        [Fact]
        public void SpielLaeuft() { using var u = new Umfeld(1); u.Sys.Laeuft = "ZweitaktHeimsheim"; Assert.Equal(Grund.SpielLaeuft, u.Fehler().Grund); }

        [Fact]
        public void FremderVollerOrdner_BekommtUnterordner()
        {
            using var u = new Umfeld(1); Directory.CreateDirectory(u.Ziel); File.WriteAllText(Path.Combine(u.Ziel, "Steuererklärung.txt"), "wichtig"); var i = u.Los();
            Assert.Equal(Path.Combine(u.Ziel, "ZweitaktHeimsheim"), i.Ordner); Assert.True(u.Vollstaendig(i.Ordner)); Assert.Equal("wichtig", File.ReadAllText(Path.Combine(u.Ziel, "Steuererklärung.txt")));
        }

        [Fact]
        public void LaufwerksWurzel_BekommtUnterordner() => Assert.EndsWith("ZweitaktHeimsheim", Einrichter.ZielBestimmen(OperatingSystem.IsWindows() ? @"C:\" : "/"));

        [Theory, InlineData(""), InlineData("   ")]
        public void LeererOrdner(string o) => Assert.Equal(Grund.Ordner, Assert.Throws<SetupFehler>(() => Einrichter.ZielBestimmen(o)).Grund);

        [Theory, InlineData("../weg.dll"), InlineData("/etc/x"), InlineData("a/../../x"), InlineData("C:/x"), InlineData("a//b"), InlineData("")]
        public void PaketDarfZielNichtVerlassen(string p) => Assert.Throws<FormatException>(() => Manifest.Sicher(p));

        [Fact]
        public void LeeresManifest() { using var u = new Umfeld(1); Assert.Equal(Grund.KeinPaket, u.Fehler(m: Manifest.Lesen("{\"version\":\"1.0.0\",\"seite\":\"https://beispiel.invalid/seite\"}")).Grund); }

        // ---------------------------------------------------------------- Update, Reparatur
        [Fact]
        public void Update_TauschtAllesUndLaesstSpielstaendeUndEigeneDateien()
        {
            using var u = new Umfeld(2); u.Los(); var spiel = u.E().SpielstandOrdner; Directory.CreateDirectory(spiel); File.WriteAllText(Path.Combine(spiel, "stand1.save"), "Level 9");
            File.WriteAllText(Path.Combine(u.Ziel, "mein Foto.png"), "foto"); var alt = u.Inhalt.Keys.ToList();
            var p2 = Path.Combine(u.Wurzel, "paket 1.1.0"); var m2 = u.Bauen(p2, 3, "1.1.0", 2, 2); m2.Dateien.RemoveAll(d => d.Pfad == "leer.cfg"); u.Inhalt.Remove("leer.cfg");
            var i = u.Los(u.A(quelle: p2), m2); Assert.Equal("1.1.0", i.Version); Assert.True(u.Vollstaendig()); Assert.False(File.Exists(Path.Combine(u.Ziel, "leer.cfg")));
            Assert.Equal("foto", File.ReadAllText(Path.Combine(u.Ziel, "mein Foto.png"))); Assert.Equal("Level 9", File.ReadAllText(Path.Combine(spiel, "stand1.save"))); Assert.Empty(u.Reste()); Assert.Equal("1.1.0", u.Sys.Eingetragen.Version);
        }

        [Fact]
        public void UpdateScheitert_AltesSpielBleibtHeil()
        {
            using var u = new Umfeld(2); u.Los(); var vorher = File.ReadAllBytes(Path.Combine(u.Ziel, "ZweitaktHeimsheim.pck")); var p2 = Path.Combine(u.Wurzel, "kaputt"); var m2 = u.Bauen(p2, 2, "1.1.0", 2, 2); File.Delete(Path.Combine(p2, N(2, "1.1.0"))); m2.Basis = "http://127.0.0.1:1";
            Assert.Equal(Grund.KeinNetz, u.Fehler(u.A(quelle: p2), m2).Grund); Assert.Equal("1.0.0", Einrichter.Finden(u.Ziel).Version); Assert.Equal(vorher, File.ReadAllBytes(Path.Combine(u.Ziel, "ZweitaktHeimsheim.pck")));
        }

        [Fact]
        public void AbsturzMittenImTausch_WirdGeheilt()
        {
            using var u = new Umfeld(1); u.Los(); Directory.Move(u.Ziel, u.Ziel + ".zt-alt"); u.E().Heilen(u.Ziel); Assert.True(u.Vollstaendig()); Assert.Empty(u.Reste());
        }

        [Fact]
        public void Reparatur_LaedtNurDenKaputtenTeil()
        {
            using var u = new Umfeld(3); u.Los(); var spieler = Path.Combine(u.Ziel, "eigenes.txt"); File.WriteAllText(spieler, "x"); File.Delete(Path.Combine(u.Ziel, "ZweitaktHeimsheim.exe")); u.S.Anfragen.Clear();
            var a = u.A(); a.Reparieren = true; u.Los(a); Assert.True(u.Vollstaendig()); Assert.Single(u.S.Anfragen); Assert.StartsWith(N(1), u.S.Anfragen[0]); Assert.True(File.Exists(spieler)); Assert.Empty(u.Reste());
        }

        [Fact]
        public void Reparatur_ZerstoertePck() { using var u = new Umfeld(3); u.Los(); var p = Path.Combine(u.Ziel, "ZweitaktHeimsheim.pck"); var b = File.ReadAllBytes(p); b[2_500_000] ^= 9; File.WriteAllBytes(p, b); var a = u.A(); a.Reparieren = true; u.Los(a); Assert.True(u.Vollstaendig()); }

        [Fact]
        public void Reparatur_AllesHeil_LaedtNichts() { using var u = new Umfeld(3); u.Los(); u.S.Anfragen.Clear(); var a = u.A(); a.Reparieren = true; u.Los(a); Assert.Empty(u.S.Anfragen); Assert.True(u.Vollstaendig()); Assert.Empty(u.Reste()); Assert.Equal(1, u.Melder.Last().Anteil); }

        // ---------------------------------------------------------------- Deinstallieren
        [Fact]
        public void Deinstallieren_LaesstSpielstaende()
        {
            using var u = new Umfeld(2); var setup = Path.Combine(u.Wurzel, "Setup.exe"); File.WriteAllText(setup, "MZ"); var a = u.A(); a.SetupDatei = setup; u.Los(a); Assert.True(File.Exists(Path.Combine(u.Ziel, Einrichter.SetupName)));
            var s = u.E().SpielstandOrdner; Directory.CreateDirectory(s); File.WriteAllText(Path.Combine(s, "a.save"), "1"); u.E().Deinstallieren(u.Ziel, false); Assert.False(Directory.Exists(u.Ziel)); Assert.Equal(1, u.Sys.Ausgetragen); Assert.True(File.Exists(Path.Combine(s, "a.save"))); Assert.Empty(u.Reste());
        }

        [Fact]
        public void Deinstallieren_MitSpielstaenden_NurDieserOrdner()
        {
            using var u = new Umfeld(1); u.Los(); var s = u.E().SpielstandOrdner; Assert.EndsWith(Path.Combine("Godot", "app_userdata", "ZWEITAKT- HEIMSHEIM"), s); Directory.CreateDirectory(s); var anderes = Path.Combine(Path.GetDirectoryName(s), "Anderes Spiel"); Directory.CreateDirectory(anderes);
            u.E().Deinstallieren(u.Ziel, true); Assert.False(Directory.Exists(s)); Assert.True(Directory.Exists(anderes));
        }

        [Fact]
        public void Deinstallieren_LaesstFremdeDateien() { using var u = new Umfeld(1); u.Los(); var f = Path.Combine(u.Ziel, "mods", "meins.txt"); Directory.CreateDirectory(Path.GetDirectoryName(f)); File.WriteAllText(f, "x"); u.E().Deinstallieren(u.Ziel, false); Assert.True(File.Exists(f)); Assert.Single(Directory.GetFiles(u.Ziel, "*", SearchOption.AllDirectories)); }

        [Fact]
        public void Deinstallieren_OhneInstallation() { using var u = new Umfeld(1); Directory.CreateDirectory(u.Ziel); Assert.Equal(Grund.KeineInstallation, Assert.Throws<SetupFehler>(() => u.E().Deinstallieren(u.Ziel, true)).Grund); Assert.True(Directory.Exists(u.Ziel)); }

        // ---------------------------------------------------------------- Kleinteile
        [Fact]
        public void Json_HinUndZurueck()
        {
            var o = (Dictionary<string, object>)Json.Lesen("\uFEFF{\"a\": [1, 2.5, true, null, \"\\u00fc\\n\\\"\"], \"b\": {\"c\": -3e2}}"); var l = (List<object>)o["a"]; Assert.Equal("ü\n\"", l[4]); Assert.Equal(-300d, ((Dictionary<string, object>)o["b"])["c"]);
            Assert.Equal(Json.Schreiben(o), Json.Schreiben(Json.Lesen(Json.Schreiben(o)))); Assert.Throws<FormatException>(() => Json.Lesen("{\"a\": 1} x")); Assert.Throws<FormatException>(() => Json.Lesen("{\"a\"")); Assert.Equal(4123456789L, ((Dictionary<string, object>)Json.Lesen("{\"g\": 4123456789}")).Zahl("g"));
        }

        [Fact]
        public void Schalter_LesenUndWeitergeben()
        {
            var s = Schalter.Lesen(new[] { "/still", "--uninstall", "/ordner=D:\\Meine Spiele\\Zweitakt", "/quelle=https://x.invalid/a", "/ohnedesktop", "/unfug" }); Assert.True(s.Still && s.Uninstall && !s.Desktop && s.Startmenue); Assert.Equal("D:\\Meine Spiele\\Zweitakt", s.Ordner); Assert.Single(s.Unbekannt);
            Assert.Contains("\"/ordner=D:\\Meine Spiele\\Zweitakt\"", s.Zeile("")); Assert.Contains("/ohnedesktop", s.Zeile(""));
        }

        [Fact]
        public void Versionen() { Assert.True(Einrichter.Vergleich("1.0.9", "1.0.10") < 0); Assert.Equal(0, Einrichter.Vergleich("1.0.0", "1.0.0")); Assert.True(Einrichter.Vergleich("2.0", "1.9.9") > 0); }

        /// <summary>Das echte Packwerkzeug (paket.py) und das Setup verstehen sich.</summary>
        [Fact]
        public void EchtesPackwerkzeug()
        {
            var w = AppContext.BaseDirectory; while (w != null && !File.Exists(Path.Combine(w, "werkzeug", "paket.py"))) w = Path.GetDirectoryName(w); Assert.NotNull(w);
            using var u = new Umfeld(1); var spiel = Path.Combine(u.Wurzel, "spiel"); var aus = Path.Combine(u.Wurzel, "aus"); Python(w, "testspiel.py", spiel, "-", "9", "3"); Python(w, "paket.py", spiel, "--aus=" + aus, "--teil-mb=4", "--version=3.2.1");
            var m = Manifest.Lesen(File.ReadAllText(Path.Combine(aus, "manifest.json"), Encoding.UTF8)); Assert.Equal("3.2.1", m.Version); Assert.True(m.Teile.Count >= 3); Assert.Contains("v3.2.1", m.Basis); Assert.Equal(0, m.Dateien.First(d => d.Pfad == m.Exe).Stuecke.Single().Teil); Assert.True(m.Dateien.First(d => d.Pfad.EndsWith(".pck")).Stuecke.Count > 1);
            u.Los(u.A(neben: aus), m);
            foreach (var f in Directory.GetFiles(spiel, "*", SearchOption.AllDirectories)) Assert.Equal(File.ReadAllBytes(f), File.ReadAllBytes(Path.Combine(u.Ziel, f.Substring(spiel.Length + 1))));
        }
        static void Python(string wurzel, string skript, params string[] args)
        {
            var p = new ProcessStartInfo(OperatingSystem.IsWindows() ? "python" : "python3") { RedirectStandardError = true, RedirectStandardOutput = true, UseShellExecute = false }; p.Environment["PYTHONIOENCODING"] = "utf-8"; p.ArgumentList.Add(Path.Combine(wurzel, "werkzeug", skript)); foreach (var a in args) p.ArgumentList.Add(a);
            using var x = Process.Start(p); var aus = x.StandardOutput.ReadToEndAsync(); var err = x.StandardError.ReadToEnd(); x.WaitForExit(); Assert.True(x.ExitCode == 0, err + aus.Result);
        }
    }
}
