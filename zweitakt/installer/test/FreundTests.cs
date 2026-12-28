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
    /// <summary>"Bei meinem Kollegen steht kein Aktualisieren": jeder Weg dorthin als Test, immer durch die Zentrale, also so, wie der Launcher es zeigt.
    /// a = altes Spiel vom alten Installer, b = kopierter Ordner, d = Neues wird übersehen, e = der Launcher selbst ist alt.</summary>
    public class FreundTests
    {
        sealed class Pult : IDisposable
        {
            public readonly Umfeld U; public readonly LauncherEinstellungen L; public Zentrale Z; public readonly Schalter S = new Schalter(); public DateTime Jetzt = new DateTime(2026, 12, 25, 12, 0, 0, DateTimeKind.Utc); public readonly List<Ergebnis> Fertig = new List<Ergebnis>(); public readonly List<string> Gestartet = new List<string>(); public int Geschlossen; public string Version = "9.0.0", Selbst;
            public Pult(Umfeld u) { U = u; L = new LauncherEinstellungen(Path.Combine(u.Wurzel, "Launcherablage")); U.Sys.Standard = Path.Combine(u.Wurzel, "Programme", "ZWEITAKT Heimsheim"); Selbst = u.Launcher; }
            public Zentrale Auf(Quelle q = null, bool leiste = true)
            {
                Z = new Zentrale(U.H, U.Sys, q ?? new NetzQuelle(U.H.Basis, U.H.Fest) { StilleMs = 6000, SuchMs = 6000, Wege = new[] { Weg.Windows } }, L, S, Selbst, S.Aus, Version, a => a()) { Uhr = () => Jetzt, Einstellen = e => { e.Pausen = new[] { 5, 5, 5, 5 }; e.Leitungen = 4; e.BlockGroesse = 3 * Umfeld.Stk; } };
                Z.Erledigt += e => { lock (Fertig) Fertig.Add(e); }; Z.Schliessen += () => Geschlossen++; Z.Starter = (exe, zeile, o) => { lock (Gestartet) Gestartet.Add(exe + "|" + zeile); return null; }; Z.LeisteZuSehen = leiste; Z.Starten(); return Z;
            }
            public Zustand Warte(Func<Zustand, bool> auf, string was, int ms = 9000) { var t = Stopwatch.StartNew(); while (!auf(Z.Jetzt)) { if (t.ElapsedMilliseconds > ms) throw new Exception("Zeit um: " + was + "\nKnopf " + Z.Jetzt.Knopf + ", Suche " + Z.Jetzt.Suche + ", Satz: " + Z.Jetzt.Satz + "\n" + U.Sys.Alles); Thread.Sleep(5); } return Z.Jetzt; }
            /// <summary>Das Ergebnis kommt erst nach dem letzten Zustand, darauf muss man warten.</summary>
            public Ergebnis Ende() { Warte(z => { lock (Fertig) return Fertig.Count > 0; }, "Ergebnis"); lock (Fertig) return Fertig.Single(); }
            public Zustand Ruhe() => Warte(z => !z.Sucht && z.Knopf != Knopf.Moment && z.ZuletztGesucht.HasValue && z.Arbeit == Taetigkeit.Keine, "Suche fertig");
            public void Dispose() { Z?.Dispose(); U.Dispose(); }
        }

        /// <summary>So lag das Spiel nach dem alten Installer 0.1: direkt im Ordner, mit einem Beleg vom Format 1.</summary>
        static void Alt01(Umfeld u, string ordner, bool mitBeleg = true, string version = "0.1.1")
        {
            Directory.CreateDirectory(ordner); foreach (var n in new[] { "ZweitaktHeimsheim.exe", "ZweitaktHeimsheim.pck", "ZWEITAKT-Setup.exe" }) File.WriteAllText(Path.Combine(ordner, n), "alt " + n); u.Sys.Versionen[Path.Combine(ordner, "ZweitaktHeimsheim.exe")] = version + ".0";
            if (mitBeleg) File.WriteAllText(Path.Combine(ordner, ".zweitakt.json"), "{\"version\":\"" + version + "\",\"exe\":\"ZweitaktHeimsheim.exe\",\"dateien\":[\"ZweitaktHeimsheim.exe\",\"ZweitaktHeimsheim.pck\"],\"desktop\":true,\"startmenue\":true}");
        }
        /// <summary>Kopiert wie der Explorer auf einen Stick: die versteckten Dateien (Beleg, Fassung, Verzeichnis) bleiben weg.</summary>
        static void Kopie(string von, string nach) { foreach (var f in Directory.GetFiles(von, "*", SearchOption.AllDirectories).Where(f => !Path.GetFileName(f).StartsWith("."))) { var z = Path.Combine(nach, f.Substring(von.Length + 1)); Directory.CreateDirectory(Path.GetDirectoryName(z)); File.Copy(f, z); } }
        static bool Voll(Umfeld u, string spiel) => u.Vollstaendig(spiel);

        // ------------------------------------------------------------ a) Der Freund hat nur den alten Installer

        [Theory, InlineData(true), InlineData(false)]
        public void A_AltesSpielIrgendwo_WirdGefunden_UndAktualisiert(bool mitBeleg)
        {
            using var p = new Pult(new Umfeld()); var alt = Path.Combine(p.U.Wurzel, "D", "Eigenes", "Zweitakt alt"); Alt01(p.U, alt, mitBeleg); p.U.Sys.Orte.Add(new Fundort(alt, "über das Symbol")); p.L.Automatisch = false;
            p.Auf(); var z = p.Ruhe(); Assert.Equal(Knopf.Aktualisieren, z.Knopf); Assert.Equal("Aktualisieren", z.KnopfText); Assert.Equal("0.1.1", z.Installiert); Assert.Equal("1.0.0", z.Neueste); Assert.True(z.KnopfAn && z.ErstMalSpielen); Assert.Contains("1.0.0", z.Satz); Assert.Contains("über das Symbol", z.Funde.Single().Woher);
            Assert.True(p.Z.Aktualisieren().Result, p.U.Sys.Alles); z = p.Ruhe(); Assert.Equal(Knopf.Spielen, z.Knopf); Assert.Equal("1.0.0", z.Installiert); Assert.Equal(alt, z.Ordner); Assert.True(Voll(p.U, Path.Combine(alt, "spiel"))); Assert.False(File.Exists(Path.Combine(alt, "ZweitaktHeimsheim.pck"))); Assert.Equal(alt, p.U.Sys.Eingetragen.Ordner); Assert.Equal("Aktualisiert", p.Fertig.Single().Titel);
        }

        [Fact]
        public void A_NichtsGefunden_OrdnerWaehlen_DannGehtAktualisieren()
        {
            using var p = new Pult(new Umfeld()); var alt = Path.Combine(p.U.Wurzel, "ganz", "woanders"); Alt01(p.U, alt); p.Auf(); var z = p.Ruhe(); Assert.Equal(Knopf.Installieren, z.Knopf); Assert.Contains("schon da", z.Hilfe);
            var a = p.Z.OrdnerNehmen(Path.Combine(p.U.Wurzel, "ganz")); Assert.True(a.Gut); Assert.Contains("0.1.1", a.Text); Assert.Contains("neuere", a.Text); Assert.Equal(Knopf.Aktualisieren, p.Z.Jetzt.Knopf); p.Ruhe(); Assert.True(p.Z.Aktualisieren().Result); Assert.Equal("1.0.0", p.Z.Jetzt.Installiert); Assert.Equal(alt, p.Z.Jetzt.Ordner);
        }

        [Fact]
        public void A_FalscherOrdnerGewaehlt_KlareAntwort_NichtsPassiert() { using var p = new Pult(new Umfeld()); p.Auf(); p.Ruhe(); var o = Path.Combine(p.U.Wurzel, "Bilder"); Directory.CreateDirectory(o); var a = p.Z.OrdnerNehmen(o); Assert.False(a.Gut); Assert.Contains("ZweitaktHeimsheim.exe", a.Text); Assert.False(p.Z.Jetzt.IstInstalliert); }

        [Fact]
        public void A_AlterOrdnerSchreibgeschuetzt_NeuAmUeblichenPlatz_OhneAdministrator()
        {
            using var p = new Pult(new Umfeld()); var alt = Path.Combine(p.U.Wurzel, "Program Files", "Zweitakt"); Alt01(p.U, alt); p.U.Sys.Gesperrt.Add(alt); p.U.Sys.Orte.Add(new Fundort(alt, "aus der Liste der Apps")); p.Auf(); Assert.Equal(Knopf.Aktualisieren, p.Ruhe().Knopf);
            Assert.True(p.Z.Aktualisieren().Result, p.U.Sys.Alles); Assert.Equal(p.U.Sys.Standard, p.Z.Jetzt.Ordner); Assert.True(Voll(p.U, Path.Combine(p.U.Sys.Standard, "spiel"))); Assert.True(File.Exists(Path.Combine(alt, "ZweitaktHeimsheim.pck"))); Assert.Contains("üblichen Platz", p.Fertig.Single().Text);
        }

        [Fact]
        public void A_LoseInDownloads_KommtInEinenEigenenOrdner_FremdeDateienBleiben()
        {
            using var p = new Pult(new Umfeld()); var d = Path.Combine(p.U.Wurzel, "Downloads"); Alt01(p.U, d, false); File.WriteAllText(Path.Combine(d, "Bewerbung.docx"), "wichtig"); p.U.Sys.Orte.Add(new Fundort(d, "in Downloads", true)); p.Auf(); Assert.Equal(Knopf.Aktualisieren, p.Ruhe().Knopf); Assert.Equal(-1, p.Z.Jetzt.AutomatikIn);
            Assert.True(p.Z.Aktualisieren().Result, p.U.Sys.Alles); var ziel = Path.Combine(d, Einrichter.Unterordner); Assert.Equal(ziel, p.Z.Jetzt.Ordner); Assert.True(Voll(p.U, Path.Combine(ziel, "spiel"))); Assert.Equal("wichtig", File.ReadAllText(Path.Combine(d, "Bewerbung.docx"))); Assert.False(File.Exists(Path.Combine(d, "ZweitaktHeimsheim.exe"))); Assert.True(File.Exists(Path.Combine(d, "ZWEITAKT-Setup.exe")));
        }

        // ------------------------------------------------------------ b) Kopierter Ordner, USB-Stick, ZIP

        [Fact]
        public void B_KopieOhneVersteckteDateien_WirdErkannt_UpdateBleibtKlein()
        {
            using var u0 = new Umfeld(mb: 6); using var p = new Pult(u0); var u = p.U; u.Los(); var kopie = Path.Combine(u.Wurzel, "Stick", "ZWEITAKT Heimsheim"); Kopie(u.Ziel, kopie); Directory.Delete(u.Ziel, true); u.Sys.Eingetragen = null; u.Sys.Versionen[Path.Combine(kopie, "spiel", "ZweitaktHeimsheim.exe")] = "1.0.0.0";
            u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); u.Sys.Orte.Add(new Fundort(Path.Combine(u.Wurzel, "Stick"), "auf Laufwerk E:", true)); p.L.Automatisch = false; p.Auf(); var z = p.Ruhe(); Assert.Equal(Knopf.Aktualisieren, z.Knopf); Assert.Equal("1.0.0", z.Installiert); Assert.InRange(z.UpdateGroesse, 1, 500_000); Assert.False(z.AllesNeu);
            long n = u.Geladen(() => Assert.True(p.Z.Aktualisieren().Result, u.Sys.Alles)); Assert.InRange(n, 1, 700_000); Assert.True(Voll(u, Path.Combine(kopie, "spiel"))); Assert.Equal("1.0.1", p.Z.Jetzt.Installiert); Assert.False(Einrichter.Finden(kopie).Lose); Assert.Equal(kopie, u.Sys.Eingetragen.Ordner);
        }

        [Fact]
        public void B_KopieIstSchonNeu_SpielenGehtSofort_UndReparierenAuch()
        {
            using var p = new Pult(new Umfeld()); var u = p.U; u.Los(); var kopie = Path.Combine(u.Wurzel, "vom Kollegen"); Kopie(u.Ziel, kopie); Directory.Delete(u.Ziel, true); u.Sys.Versionen[Path.Combine(kopie, "spiel", "ZweitaktHeimsheim.exe")] = "1.0.0.0"; p.Auf(); Assert.Equal(Knopf.Installieren, p.Ruhe().Knopf);
            Assert.True(p.Z.OrdnerNehmen(Path.Combine(kopie, "spiel")).Gut); var z = p.Ruhe(); Assert.Equal(Knopf.Spielen, z.Knopf); p.Z.Spielen(); Assert.Contains("ZweitaktHeimsheim.exe|-- \"--launcher=", p.Gestartet.Single()); Assert.Contains("=" + p.Selbst + "\" --weg=normal", p.Gestartet.Single()); p.Z.SpielEnde(new Spielstart { Zu = true, Menue = true });          // das Spiel weiß, dass es vom Launcher kommt und wo der liegt
            using (var f = File.OpenWrite(Path.Combine(kopie, "spiel", "ZweitaktHeimsheim.pck"))) { f.Position = 5000; f.WriteByte(77); f.WriteByte(78); f.WriteByte(79); } p.Ruhe(); Assert.True(p.Z.Reparieren().Result, u.Sys.Alles); var ort = p.Z.Jetzt.Ordner; Assert.True(Voll(u, Path.Combine(ort, "spiel")));
        }

        [Fact]
        public void B_OrdnerImOrdner_WieNachDemEntpacken() { using var p = new Pult(new Umfeld()); var o = Path.Combine(p.U.Wurzel, "ZWEITAKT", "ZWEITAKT", "app"); Alt01(p.U, o, false); p.Auf(); p.Ruhe(); Assert.True(p.Z.OrdnerNehmen(Path.Combine(p.U.Wurzel, "ZWEITAKT")).Gut); Assert.Equal(o, p.Z.Jetzt.Ordner); }

        [Fact]
        public void B_HalbeKopie_WirdNichtGestartet_SondernGeheilt()
        {
            using var p = new Pult(new Umfeld()); var o = Path.Combine(p.U.Wurzel, "halb", "spiel"); Directory.CreateDirectory(o); File.WriteAllText(Path.Combine(o, "ZweitaktHeimsheim.exe"), "x"); p.U.Sys.Versionen[Path.Combine(o, "ZweitaktHeimsheim.exe")] = "1.0.0.0"; p.U.Sys.Orte.Add(new Fundort(Path.Combine(p.U.Wurzel, "halb"), "auf dem Desktop")); p.Auf(); var z = p.Ruhe();
            Assert.Equal(Knopf.Aktualisieren, z.Knopf); Assert.False(z.ErstMalSpielen); Assert.Contains("nicht vollständig", z.Satz); Assert.True(p.Z.Aktualisieren().Result, p.U.Sys.Alles); Assert.True(Voll(p.U, Path.Combine(p.Z.Jetzt.Ordner, "spiel"))); Assert.Equal(Knopf.Spielen, p.Z.Jetzt.Knopf);
        }

        // ------------------------------------------------------------ d) Neues ist da, aber es steht "Spielen"

        static Pult Installiert(int mb = 3) { var p = new Pult(new Umfeld(mb: mb)); p.U.Los(); p.L.Ziel = p.U.Ziel; return p; }

        [Fact]
        public void D_LauncherBleibtOffen_NachFuenfMinutenStehtDaAktualisieren()
        {
            using var p = Installiert(); p.L.Automatisch = false; p.Auf(); var z = p.Ruhe(); Assert.Equal(Knopf.Spielen, z.Knopf); Assert.Equal(SuchStand.Aktuell, z.Suche); Assert.Contains("neueste Version 1.0.0", z.SuchText); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1"));
            p.Jetzt += TimeSpan.FromMinutes(4); p.Z.Takt(); Thread.Sleep(50); Assert.Equal(Knopf.Spielen, p.Z.Jetzt.Knopf); p.Jetzt += TimeSpan.FromMinutes(1.1); z = p.Warte(x => x.Knopf == Knopf.Aktualisieren, "neue Version nach fünf Minuten"); Assert.Equal(SuchStand.NeueVersion, p.Ruhe().Suche); Assert.Equal("1.0.0", z.Installiert); Assert.Equal("1.0.1", z.Neueste);
        }

        [Fact]
        public void D_FensterKommtNachVorn_SiehtNeuNach() { using var p = Installiert(); p.L.Automatisch = false; p.Auf(); p.Ruhe(); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); p.Jetzt += TimeSpan.FromSeconds(70); p.Z.FensterVorn(); p.Warte(x => x.Knopf == Knopf.Aktualisieren, "nach vorn geholt"); }

        [Fact]
        public void D_KnopfNachUpdatesSuchen_GibtImmerEineAntwort()
        {
            using var p = Installiert(); p.L.Automatisch = false; p.Auf(); p.Ruhe(); p.Z.Suchen().Wait(); Assert.Equal("Du hast die neueste Version 1.0.0.", p.Z.Jetzt.SuchText); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); var t = p.Z.Suchen(); Assert.True(p.Z.Jetzt.Sucht); Assert.Equal("Ich sehe nach …", p.Z.Jetzt.SuchText); t.Wait(); Assert.Equal("Neue Version 1.0.1 ist da.", p.Z.Jetzt.SuchText); Assert.Equal(Knopf.Aktualisieren, p.Z.Jetzt.Knopf);
            p.U.S.Dispose(); p.Z.Suchen().Wait(); var z = p.Z.Jetzt; Assert.Equal(SuchStand.KeineVerbindung, z.Suche); Assert.Equal(Ampel.Rot, z.Verbindung); Assert.True(z.SuchText.Length > 20); Assert.Contains("1.0.1", z.Satz); Assert.True(z.Hilfe.Length > 20); Assert.Equal(Knopf.Spielen, z.Knopf);
        }

        [Fact]
        public void D_OhneNetz_AberNeuesIstBekannt_StehtDasDa()
        {
            using var p = Installiert(); var u = p.U; u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); p.L.Merken(File.ReadAllText(Path.Combine(u.Ablage, "fest", "manifest.json"))); u.S.Dispose(); p.Auf(); var z = p.Ruhe();
            Assert.Equal(Knopf.Spielen, z.Knopf); Assert.True(z.KnopfAn); Assert.Contains("Version 1.0.1 gibt es schon", z.Satz); Assert.Contains("nicht", z.Satz); Assert.Equal("1.0.1", z.Neueste); Assert.NotEmpty(z.Neuigkeiten);
            p.Jetzt += TimeSpan.FromSeconds(25); int vor = u.Sys.Alles.Split("Nachsehen:").Length; p.Warte(x => u.Sys.Alles.Split("Nachsehen:").Length > vor, "versucht es von selbst wieder");
        }

        [Fact]
        public void D_AlteAntwortVerdraengtDieNeueNicht()
        {
            using var p = Installiert(); p.L.Automatisch = false; var u = p.U; var alt = File.ReadAllBytes(Path.Combine(u.Ablage, "fest", "manifest.json")); u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); p.Auf(); Assert.Equal(Knopf.Aktualisieren, p.Ruhe().Knopf); Assert.Equal("1.0.1", p.L.Gesehen);
            u.S.Statt = alt; u.S.StattFuer = x => x.EndsWith("manifest.json"); p.Z.Suchen().Wait(); Assert.Equal(Knopf.Aktualisieren, p.Z.Jetzt.Knopf); Assert.Equal("1.0.1", p.Z.Jetzt.Neueste);
        }

        [Fact]
        public void D_VersionZurueckgezogen_FehlerDannWiederSpielen()
        {
            using var p = Installiert(); p.L.Automatisch = false; var u = p.U; var fest = u.S.Ordner["zweitakt"]; u.Veroeffentlichen("1.0.1", Umfeld.Geaendert(u.Inhalt, "1.0.1")); p.Auf(); Assert.Equal(Knopf.Aktualisieren, p.Ruhe().Knopf); lock (u.S.Ordner) { u.S.Ordner["zweitakt"] = fest; u.S.Ordner.Remove("zweitakt-v1.0.1"); }
            Assert.False(p.Z.Aktualisieren().Result); Assert.Equal(Grund.NichtGefunden, p.Fertig.Single().Fehler.Grund); p.Jetzt += TimeSpan.FromSeconds(4); p.Warte(z => z.Knopf == Knopf.Spielen && z.Neueste == "1.0.0", "wieder spielen");
        }

        [Theory, InlineData("0.2", "0.2.0", 0), InlineData("v0.2.1", "0.2.1", 0), InlineData("0.2.1-beta", "0.2.1", 0), InlineData("0.9.0", "0.10.0", -1), InlineData("0.2.0", "0.2.1", -1), InlineData("", "0.1", -1), InlineData("0.2.10", "0.2.9", 1), InlineData(null, "0.0.0", 0), InlineData("99999999999.1", "0.1", 0)]
        public void D_Versionsvergleich(string a, string b, int erwartet) => Assert.Equal(erwartet, Math.Sign(Einrichter.Vergleich(a, b)));

        [Fact]
        public void D_VonSelbst_MitLeisteUndDannOhneKlick()
        {
            using var p = Installiert(); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); Assert.True(p.L.Automatisch); p.Auf(); var z = p.Warte(x => x.AutomatikIn > 0, "Leiste"); Assert.InRange(z.AutomatikIn, 1, 6); Assert.Contains("von selbst", z.Hilfe);
            p.Jetzt += TimeSpan.FromSeconds(7); p.Warte(x => x.Installiert == "1.0.1" && x.Arbeit == Taetigkeit.Keine, "Update ohne Klick"); Assert.True(p.U.Vollstaendig()); Assert.True(p.Ende().VonSelbst); Assert.True(p.Z.Verlauf[0].Gut); Assert.Equal("1.0.0", p.Z.Verlauf[0].Von); Assert.Equal("1.0.1", p.Z.Verlauf[0].Nach);
        }
        /// <summary>Beim Startfilm und auf anderen Seiten sieht niemand die Leiste mit "Später". Dann darf auch nichts losgehen.</summary>
        [Fact]
        public void D_VonSelbst_ErstWennManDieLeisteSieht()
        {
            using var p = Installiert(); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); p.Auf(leiste: false); p.Warte(x => x.Suche == SuchStand.NeueVersion, "gefunden"); Thread.Sleep(700); p.Jetzt += TimeSpan.FromSeconds(30); Thread.Sleep(700); Assert.Equal(-1, p.Z.Jetzt.AutomatikIn); Assert.Equal(Taetigkeit.Keine, p.Z.Jetzt.Arbeit); Assert.Equal("1.0.0", p.Z.Jetzt.Installiert);
            p.Z.LeisteZuSehen = true; Assert.Equal(6, p.Warte(x => x.AutomatikIn > 0, "Leiste nach dem Film").AutomatikIn); p.Jetzt += TimeSpan.FromSeconds(4); p.Z.LeisteZuSehen = false; Assert.Equal(-1, p.Z.Jetzt.AutomatikIn); p.Jetzt += TimeSpan.FromSeconds(9); Thread.Sleep(1100); Assert.Equal("1.0.0", p.Z.Jetzt.Installiert);
            p.Z.LeisteZuSehen = true; Assert.Equal(6, p.Warte(x => x.AutomatikIn > 0, "zurück auf Start").AutomatikIn); p.Jetzt += TimeSpan.FromSeconds(7); Assert.True(p.Ende().VonSelbst); Assert.Equal("1.0.1", p.Z.Jetzt.Installiert);
        }
        [Fact]
        public void D_VonSelbst_KlapptNicht_KeineFehlermeldungImGesicht_AberDerGrundStehtDa()
        {
            using var p = Installiert(); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); p.U.Sys.Frei = 1000; p.Auf(); p.Warte(x => x.AutomatikIn > 0, "Leiste"); p.Jetzt += TimeSpan.FromSeconds(7); p.Warte(x => x.Fehler != null && x.Arbeit == Taetigkeit.Keine, "Fehler"); var e = p.Ende(); Assert.True(e.VonSelbst && e.Abgebrochen && !e.Gut); var z = p.Z.Jetzt; Assert.Contains("nicht geklappt", z.Satz); Assert.True(z.Hilfe.Length > 10); Assert.Equal(Knopf.Aktualisieren, z.Knopf); Assert.True(z.KnopfAn && z.ErstMalSpielen);
        }
        [Fact]
        public void D_Spaeter_HaeltDieAutomatikAn_BisZurNaechstenVersion()
        {
            using var p = Installiert(); p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); p.Auf(); p.Warte(x => x.AutomatikIn > 0, "Leiste"); p.Z.Spaeter(); Assert.Equal(-1, p.Z.Jetzt.AutomatikIn); p.Z.Suchen().Wait(); p.Jetzt += TimeSpan.FromSeconds(30); p.Z.Takt(); Thread.Sleep(60); Assert.Equal("1.0.0", p.Z.Jetzt.Installiert); Assert.Equal(-1, p.Z.Jetzt.AutomatikIn);
            p.U.Veroeffentlichen("1.0.2", Umfeld.Geaendert(p.U.Inhalt, "1.0.2")); p.Z.Suchen().Wait(); Assert.True(p.Z.Jetzt.AutomatikIn > 0);
        }
        [Fact]
        public void D_AutomatikWarBis200NieGewaehlt_DarumJetztAn_AusgeschaltetBleibtAus()
        {
            using var u = new Umfeld(); var o = Path.Combine(u.Wurzel, "l"); Directory.CreateDirectory(o); File.WriteAllText(Path.Combine(o, "launcher.json"), "{\"ton\":false,\"automatisch\":false,\"ziel\":\"x\"}"); var l = new LauncherEinstellungen(o); Assert.True(l.Automatisch); Assert.False(l.Ton); l.Automatisch = false; l.Speichern(); Assert.False(new LauncherEinstellungen(o).Automatisch);
        }
        [Fact]
        public void D_SpielLaeuft_KeinUpdateDazwischen_DanachSchon()
        {
            using var p = Installiert(); p.U.Sys.SpielAn = true; p.U.Veroeffentlichen("1.0.1", Umfeld.Geaendert(p.U.Inhalt, "1.0.1")); p.Auf(); var z = p.Warte(x => x.SpielLaeuft && !x.Sucht && x.ZuletztGesucht.HasValue, "Spiel erkannt"); Assert.False(z.KnopfAn); Assert.Contains("läuft", z.Satz); p.Jetzt += TimeSpan.FromSeconds(10); p.Z.Takt(); Assert.Equal(-1, p.Z.Jetzt.AutomatikIn);
            p.U.Sys.SpielAn = false; p.Jetzt += TimeSpan.FromSeconds(4); p.Warte(x => x.AutomatikIn > 0, "nach dem Spiel");
        }

        // ------------------------------------------------------------ e) Der Launcher selbst ist alt

        [Fact]
        public void E_LauncherErneuertSichUndStartetNeu()
        {
            using var p = Installiert(); p.Version = "2.0.0"; p.Auf(); p.Warte(z => p.Geschlossen == 1, "Neustart"); Assert.Equal("MZ neuer Launcher", File.ReadAllText(p.Selbst)); Assert.Equal(p.Selbst + "|/nachupdate", p.Gestartet.Single()); Assert.True(File.Exists(p.Selbst + ".alt")); Assert.Equal("Launcher erneuert", p.Z.Verlauf[0].Was);
            var e = new Erneuerung(p.Selbst, "2.0.1", p.L.Ordner, p.U.Sys); e.Aufraeumen(); Assert.False(File.Exists(p.Selbst + ".alt")); Assert.Null(e.Bereit());
        }
        [Fact]
        public void E_NachDemNeustart_KeineSchleife() { using var p = Installiert(); p.Version = "2.0.0"; p.S.NachUpdate = true; p.Auf(); p.Ruhe(); var z = p.Warte(x => x.LauncherBereit, "geladen"); Thread.Sleep(1200); Assert.Equal(0, p.Geschlossen); Assert.Empty(p.Gestartet); Assert.Contains("neue Version", z.LauncherMeldung); }

        [Fact]
        public void E_EigenerPlatzGesperrt_NeuerLaeuftAusDerAblage_AuchBeimNaechstenDoppelklick()
        {
            using var p = Installiert(); p.Version = "2.0.0"; p.Selbst = Path.Combine(p.U.Wurzel, "OneDrive", "Desktop", "ZWEITAKT-Launcher.exe");          // den Ordner gibt es nicht: jedes Umbenennen dort scheitert, wie bei einer festgehaltenen Datei
            p.Auf(); p.Warte(z => p.Geschlossen == 1, "Neustart aus der Ablage", 20000); var neu = Path.Combine(p.L.Ordner, "neu", "2.0.1", "ZWEITAKT-Launcher.exe"); Assert.StartsWith(neu + "|", p.Gestartet.Single()); Assert.Contains("/aus=" + p.Selbst, p.Gestartet.Single()); Assert.Contains("/nachupdate", p.Gestartet.Single());
            Assert.Equal(neu, new Erneuerung(p.Selbst, "2.0.0", p.L.Ordner, p.U.Sys).Bereit()); Assert.Null(new Erneuerung(p.Selbst, "2.0.1", p.L.Ordner, p.U.Sys).Bereit()); Assert.Null(new Erneuerung(p.Selbst, "3.0.0", p.L.Ordner, p.U.Sys).Bereit());
            Directory.CreateDirectory(Path.GetDirectoryName(p.Selbst)); File.WriteAllText(p.Selbst, "MZ alt"); p.U.Sys.Versionen[p.Selbst] = "2.0.0.0"; Assert.True(new Erneuerung(neu, "2.0.1", p.L.Ordner, p.U.Sys).Nachziehen(p.Selbst)); Assert.Equal("MZ neuer Launcher", File.ReadAllText(p.Selbst));
            File.WriteAllText(neu, "MZ verändert"); Assert.Null(new Erneuerung(p.Selbst, "2.0.0", p.L.Ordner, p.U.Sys).Bereit());
        }
        [Fact]
        public void E_NeuerLauncherKommtNichtAn_KlareMeldung_SpielGehtTrotzdem()
        {
            using var p = Installiert(); p.Version = "2.0.0"; p.U.S.Antwort = (n, k) => n.EndsWith(".exe") ? 404 : 200; p.Auf(); p.Ruhe(); p.Warte(x => p.U.Sys.Alles.Contains("Launcher bleibt 2.0.0"), "Fehlschlag"); p.Z.Suchen().Wait(); var z = p.Warte(x => x.LauncherMeldung.Contains("neu herunter"), "Meldung"); Assert.Equal(Knopf.Spielen, z.Knopf); Assert.Equal(0, p.Geschlossen);
            p.U.S.Antwort = (n, k) => 200; p.Z.Suchen().Wait(); p.Warte(x => x.LauncherBereit, "später klappt es"); Assert.DoesNotContain("herunter", p.Z.Jetzt.LauncherMeldung);
        }
        [Fact]
        public void E_NeuesFormat_LauncherHoltSichTrotzdem()
        {
            using var p = Installiert(); p.Version = "2.0.0"; var f = Path.Combine(p.U.Ablage, "fest", "manifest.json"); File.WriteAllText(f, File.ReadAllText(f).Replace("\"format\":2", "\"format\":3").Replace("\"format\": 2", "\"format\": 3")); p.Auf(); p.Warte(z => p.Geschlossen == 1, "Neustart"); Assert.Equal("MZ neuer Launcher", File.ReadAllText(p.Selbst));
        }
        [Fact]
        public void E_InstallierterLauncherWirdVonHandGestartetemNeuerenErsetzt() { using var p = Installiert(); p.Version = "2.5.0"; File.WriteAllText(p.Selbst, "MZ sehr neu"); p.Auf(); p.Ruhe(); p.Warte(z => File.ReadAllText(Path.Combine(p.U.Ziel, "ZWEITAKT-Launcher.exe")) == "MZ sehr neu", "mitgenommen"); }

        // ------------------------------------------------------------ Aufträge durch die Zentrale

        [Fact]
        public void Neuinstallation_VomKnopfBisSpielen()
        {
            using var p = new Pult(new Umfeld(mb: 8)); p.U.S.PauseMs = 6; var bilder = new List<Zustand>(); p.Auf();          /* langsam genug, dass man den Download auch sieht */ p.Z.Geaendert += z => { lock (bilder) bilder.Add(z); }; var v = p.Ruhe(); Assert.Equal(Knopf.Installieren, v.Knopf); Assert.True(p.Z.Haupt(p.U.Ziel, true, false)); p.Warte(z => z.Knopf == Knopf.Spielen && z.Arbeit == Taetigkeit.Keine, "installiert"); Assert.True(p.U.Vollstaendig());
            lock (bilder) { var a = bilder.Where(b => b.Arbeit == Taetigkeit.Installieren).ToList(); Assert.Contains(a, b => b.KannPause && b.KannAnhalten); Assert.All(a.Zip(a.Skip(1)), x => Assert.True(x.Second.Stand.Anteil >= x.First.Stand.Anteil || x.First.Stand.Phase == Phase.Pruefen)); Assert.All(a, b => Assert.True(b.Satz.Length > 0)); } Assert.False(p.Z.Haupt()); Assert.False(p.U.Sys.Eingetragen.Startmenue);
        }
        /// <summary>Viele Fäden melden gleichzeitig, und die Oberfläche hängt hinterher: Als letztes darf nie ein alter Stand ankommen, sonst steht dort für immer "lädt".</summary>
        [Fact]
        public void Meldungen_UeberholenSichNie_AmEndeStehtDerLetzteStand()
        {
            using var p = new Pult(new Umfeld(mb: 4)); var schlange = new List<Action>(); var zufall = new Random(5); var gezeigt = new List<Zustand>();
            p.Z = new Zentrale(p.U.H, p.U.Sys, new NetzQuelle(p.U.H.Basis, p.U.H.Fest) { StilleMs = 6000, SuchMs = 6000, Wege = new[] { Weg.Windows } }, p.L, p.S, p.Selbst, p.S.Aus, p.Version, a => { lock (schlange) schlange.Insert(schlange.Count == 0 ? 0 : zufall.Next(schlange.Count + 1), a); }) { Uhr = () => p.Jetzt, Einstellen = e => { e.Pausen = new[] { 5 }; e.Leitungen = 4; e.BlockGroesse = 3 * Umfeld.Stk; } };
            void Leeren() { while (true) { Action a; lock (schlange) { if (schlange.Count == 0) return; a = schlange[0]; schlange.RemoveAt(0); } a(); } }
            p.Z.Geaendert += z => gezeigt.Add(z); p.Z.Starten(); p.Ruhe(); Assert.True(p.Z.Installieren(p.U.Ziel, true, true).Result, p.U.Sys.Alles); p.Ruhe(); Leeren();
            Assert.True(gezeigt.Count > 3); Assert.All(gezeigt, z => Assert.Equal(Taetigkeit.Keine, z.Arbeit)); Assert.Equal(Knopf.Spielen, gezeigt.Last().Knopf); Assert.Equal("1.0.0", gezeigt.Last().Installiert);
        }
        [Fact]
        public void Anhalten_Behalten_StehtWeiterladenDa_UndGehtDortWeiter()
        {
            using var p = new Pult(new Umfeld(mb: 8)); p.U.S.PauseMs = 6; p.Auf(); p.Ruhe(); var t = p.Z.Installieren(p.U.Ziel, true, true); p.Warte(z => z.Stand.Phase == Phase.Laden && z.Stand.Anteil > .3, "lädt"); p.Z.Pausieren(); Assert.True(p.Z.Jetzt.Pause); p.Z.Weiter(); Assert.False(p.Z.Jetzt.Pause); p.Z.Anhalten(true); Assert.False(t.Result); var z = p.Ruhe(); Assert.Equal(Knopf.Weiterladen, z.Knopf); Assert.Equal(p.U.Ziel, z.VorschlagOrdner); Assert.True(p.Fertig.Single().Abgebrochen);
            p.U.S.PauseMs = 0; Assert.True(p.Z.Nochmal().Result); Assert.True(p.U.Vollstaendig());
        }
        [Fact]
        public void Anhalten_Verwerfen_LaesstNichtsLiegen() { using var p = new Pult(new Umfeld(mb: 8)); p.U.S.PauseMs = 6; p.Auf(); p.Ruhe(); var t = p.Z.Installieren(p.U.Ziel, true, true); p.Warte(z => z.Stand.Phase == Phase.Laden && z.Stand.Anteil > .2, "lädt"); p.Z.Anhalten(false); Assert.False(t.Result); Assert.False(Directory.Exists(p.U.Ziel)); Assert.Equal(Knopf.Installieren, p.Ruhe().Knopf); }

        [Fact]
        public void Entfernen_SpielstaendeBleiben_DanachInstallieren()
        {
            using var p = Installiert(); var st = Path.Combine(p.U.Sys.AppDaten, "Godot", "app_userdata", p.U.H.Spielstand); Directory.CreateDirectory(st); File.WriteAllText(Path.Combine(st, "stand.json"), "{}"); p.Auf(); p.Ruhe(); Assert.True(p.Z.Entfernen(false).Result, p.U.Sys.Alles); Assert.True(File.Exists(Path.Combine(st, "stand.json"))); Assert.False(Directory.Exists(p.U.Ziel)); Assert.Equal(Knopf.Installieren, p.Z.Jetzt.Knopf); Assert.Equal("Entfernt", p.Fertig.Single().Titel);
        }
        [Fact]
        public void Umziehen_UndReparieren()
        {
            using var p = Installiert(); p.Auf(); p.Ruhe(); var neu = Path.Combine(p.U.Wurzel, "D2", "Spiele"); Assert.True(p.Z.Umziehen(neu).Result, p.U.Sys.Alles); Assert.Equal(neu, p.Z.Jetzt.Ordner); Assert.False(Directory.Exists(p.U.Ziel)); Assert.True(p.Z.Reparieren().Result); Assert.Contains("nichts kaputt", p.Fertig.Last().Text);
        }
        [Fact]
        public void Fehler_StehtImZustand_UndNochmalHilft() { using var p = new Pult(new Umfeld()); p.Auf(); p.Ruhe(); p.U.Sys.Frei = 1000; Assert.False(p.Z.Installieren(p.U.Ziel, true, true).Result); Assert.Equal(Grund.KeinPlatz, p.Z.Jetzt.Fehler.Grund); Assert.Equal(p.Z.Jetzt.Fehler.Message, p.Fertig.Single().Titel); Assert.False(p.Z.Verlauf[0].Gut); p.U.Sys.Frei = -1; Assert.True(p.Z.Nochmal().Result); Assert.Null(p.Z.Jetzt.Fehler); }

        [Fact]
        public void Zusatzbild_KommtNachUndWirdGeprueft()
        {
            using var p = Installiert(); var f = Path.Combine(p.U.Ablage, "fest"); var b = Encoding.UTF8.GetBytes("ein Bild"); File.WriteAllBytes(Path.Combine(f, "start.jpg"), b); var m = Path.Combine(f, "manifest.json"); File.WriteAllText(m, File.ReadAllText(m).TrimEnd().TrimEnd('}') + ",\"zusatz\":[{\"name\":\"start.jpg\",\"groesse\":" + b.Length + ",\"sha256\":\"" + Hash.Von(b) + "\"}]}"); p.Auf(); p.Ruhe();
            var pfad = p.Z.Zusatz("start.jpg").Result; Assert.Equal(b, File.ReadAllBytes(pfad)); Assert.Null(p.Z.Zusatz("gibt es nicht.jpg").Result); p.U.S.Dispose(); Assert.Equal(pfad, p.Z.Zusatz("start.jpg").Result); File.WriteAllText(pfad, "kaputt!!"); Assert.Null(p.Z.Zusatz("start.jpg").Result);
        }

        // ------------------------------------------------------------ Bericht ohne persönliche Daten

        [Theory]
        [InlineData(@"Installiert: Version 0.2.0 in C:\Users\Max Muster\AppData\Local\Programs\ZWEITAKT Heimsheim", "Max|Muster|Programs|AppData", "0.2.0|C:")]
        [InlineData(@"System.IO.IOException: Der Zugriff auf den Pfad ""D:\Geheime Firma GmbH\Spiele\spiel\ZweitaktHeimsheim.pck"" wurde verweigert.", "Firma|GmbH", @"D:|ZweitaktHeimsheim.pck|verweigert")]
        [InlineData(@"\\NAS-MUELLER\Daten\zeug konnte nicht gelesen werden", "MUELLER|Daten", "")]
        [InlineData("Netz: Weg Windows geht nicht: proxy.schule-musterstadt.de:8080 / 10.20.30.40:443", "schule|musterstadt|10.20.30.40", "Weg Windows")]
        [InlineData("Der Remotename konnte nicht aufgelöst werden: 'github.com' von max@example.org", "example", "github.com")]
        [InlineData("file:///home/max/x.txt und /home/max/spiele/a b", "max|spiele", "")]
        [InlineData("Launcher erneuert: 2.0.0 -> 2.1.0, Datei zweitakt-0.2.0-teil1.bin, System.Net.WebException", "", "2.0.0 -> 2.1.0|teil1.bin|System.Net.WebException")]
        [InlineData("PC-VON-MAX meldet sich", "PC-VON-MAX", "meldet sich")]
        public void Bericht_IstSauber(string roh, string weg, string bleibt)
        {
            var t = Bericht.Saeubern(roh, new[] { "Max Muster", "Max", "Muster", "PC-VON-MAX" }); Assert.All(weg.Split('|').Where(x => x.Length > 0), x => Assert.DoesNotContain(x, t, StringComparison.OrdinalIgnoreCase)); Assert.All(bleibt.Split('|').Where(x => x.Length > 0), x => Assert.Contains(x, t));
        }
        [Fact]
        public void Bericht_AusDerZentrale()
        {
            using var p = Installiert(); var log = Path.Combine(p.U.Wurzel, "protokoll.txt"); p.U.Sys.Protokollpfad = log; p.Auf(); p.Ruhe(); File.WriteAllText(log, "12:00 Installiert: Version 1.0.0 in " + p.U.Ziel + "\nNetz: manifest.json über Weg Windows in 20 ms\n"); var b = p.Z.Bericht(); Assert.Contains("ZWEITAKT-Launcher 9.0.0", b); Assert.Contains("Installiert: 1.0.0", b); Assert.Contains("über Weg Windows", b); Assert.DoesNotContain("Meine Spiele", b); Assert.DoesNotContain(p.U.Wurzel, b);
            Assert.All(Bericht.Namen(), n => Assert.DoesNotMatch(@"(?i)(?<![\w])" + System.Text.RegularExpressions.Regex.Escape(n) + @"(?![\w])", b));
        }
    }
}
