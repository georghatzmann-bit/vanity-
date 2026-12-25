using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Xunit;

namespace ZweitaktSetup.Test
{
    /// <summary>Fall c: Das Nachsehen scheitert im Netz. Jeder Weg einzeln, der Wechsel dazwischen und was der Spieler dann liest. Fall d: alte Antworten aus Zwischenspeichern.</summary>
    [Collection("Netz")]
    public class NetzTests : IDisposable
    {
        readonly string probe = Diagnose.Probe; readonly Func<DateTime> uhr = Diagnose.Uhr; public NetzTests() { Diagnose.Probe = ""; }
        public void Dispose() { Diagnose.Probe = probe; Diagnose.Uhr = uhr; }

        static NetzQuelle Q(Umfeld u, params Weg[] zu) => new NetzQuelle(u.H.Basis, u.H.Fest, u.S.Adresse + "/tags") { StilleMs = 900, SuchMs = 900, Notiz = u.Sys.Protokoll, Sperre = (w, a) => zu.Contains(w) ? new IOException("gesperrt") : null };
        static SetupFehler Kein(Umfeld u, NetzQuelle q) => Assert.IsType<SetupFehler>(Assert.Throws<AggregateException>(() => u.E(q).Nachsehen(default).Wait()).InnerException);

        [Fact]
        public void VierWege_InDieserReihenfolge() { using var u = new Umfeld(); Assert.Equal(new[] { Weg.Windows, Weg.Direkt, Weg.ZweiteAdresse, Weg.Curl }, Q(u).Wege); }

        [Theory, InlineData(0, Weg.Windows), InlineData(1, Weg.Direkt), InlineData(2, Weg.ZweiteAdresse), InlineData(3, Weg.Curl)]
        public void JederWegAllein_FindetDieListe_UndLaedtDasGanzeSpiel(int zu, Weg erwartet)
        {
            using var u = new Umfeld(); var alle = new[] { Weg.Windows, Weg.Direkt, Weg.ZweiteAdresse, Weg.Curl }; var q = Q(u, alle.Take(zu).ToArray()); q.SuchMs = q.StilleMs = 20000; var e = u.E(q);          /* auf einem vollen Rechner wäre sonst die Zeit um und der nächste Weg dran */ Assert.Equal("1.0.0", e.Nachsehen(default).Result.Version); Assert.Equal(erwartet, q.Aktiv);
            u.Los(e: e); Assert.True(u.Vollstaendig(), u.Sys.Alles); Assert.Equal(erwartet, q.Aktiv);
        }

        [Fact]
        public void WegBrichtMittenImLadenWeg_DerNaechsteMachtWeiter()
        {
            using var u = new Umfeld(mb: 6); var q = Q(u); bool aus = false; q.Sperre = (w, a) => aus && w == Weg.Windows ? new IOException("Firewall") : null; u.Extra = f => { if (f.Phase == Phase.Laden && f.Anteil > .3) aus = true; }; u.S.PauseMs = 2; var e = u.E(q); e.Ausdauer = true;
            u.Los(e: e); Assert.True(u.Vollstaendig()); Assert.Equal(Weg.Direkt, q.Aktiv); Assert.Contains("weiter mit Direkt", u.Sys.Alles);
        }

        [Fact]
        public void ServerSchweigt_NaechsterWegNachWenigenSekunden()
        {
            using var u = new Umfeld(); u.S.Tot = p => p.StartsWith("/rd/"); var t = Stopwatch.StartNew(); var q = Q(u); Assert.Equal("1.0.0", u.E(q).Nachsehen(default).Result.Version); Assert.Equal(Weg.ZweiteAdresse, q.Aktiv); Assert.InRange(t.ElapsedMilliseconds, 1500, 9000);
        }

        [Fact]
        public void CurlSchweigt_WirdBeendet()
        {
            using var u = new Umfeld(); u.S.Tot = p => true; var q = Q(u, Weg.Windows, Weg.Direkt, Weg.ZweiteAdresse); var t = Stopwatch.StartNew(); Assert.Equal(Netzgrund.Zeit, Kein(u, q).Diagnose.Grund); Assert.True(t.ElapsedMilliseconds < 9000);
        }

        [Fact]
        public void JedeAnfrageIstEinmalig_KeinZwischenspeicherKannEineAlteAntwortGeben()
        {
            using var u = new Umfeld(); var q = Q(u); for (int i = 0; i < 3; i++) u.E(q).Nachsehen(default).Wait(); var f = u.S.Fragen.Where(x => x.StartsWith("/rd/zweitakt/manifest.json")).ToList(); Assert.Equal(3, f.Count); Assert.All(f, x => Assert.Contains("?t=", x)); Assert.Equal(3, f.Distinct().Count());
        }

        [Fact]
        public void AlteListeAusZwischenspeicher_WirdErkannt_DerNaechsteWegBringtDieNeue()
        {
            using var u = new Umfeld(); var alt = File.ReadAllBytes(Path.Combine(u.Ablage, "fest", "manifest.json")); u.Veroeffentlichen("1.0.1", Umfeld.Spiel(2, 3, "1.0.1")); u.S.Statt = alt; u.S.StattFuer = p => p == "/rd/zweitakt/manifest.json";
            var q = Q(u); var e = u.E(q); e.MindestVersion = "1.0.1"; Assert.Equal("1.0.1", e.Nachsehen(default).Result.Version); Assert.Equal(Weg.ZweiteAdresse, q.Aktiv);
        }

        [Fact]
        public void AlleWegeBringenNurDieAlteListe_BesserAlsNichts()
        {
            using var u = new Umfeld(); var e = u.E(Q(u)); e.MindestVersion = "9.0.0"; Assert.Equal("1.0.0", e.Nachsehen(default).Result.Version);          // zum Beispiel, weil eine Version zurückgezogen wurde
        }

        [Fact]
        public void SperrseiteStattListe_NaechsterWeg_SonstKlareMeldung()
        {
            using var u = new Umfeld(); u.S.Statt = Encoding.UTF8.GetBytes("<!DOCTYPE html><html>gesperrt</html>"); u.S.StattFuer = p => p.StartsWith("/rd/"); var q = Q(u); Assert.Equal("1.0.0", u.E(q).Nachsehen(default).Result.Version); Assert.Equal(Weg.ZweiteAdresse, q.Aktiv);
            u.S.StattFuer = p => true; var x = Kein(u, Q(u)); Assert.Equal(Netzgrund.Gesperrt, x.Diagnose.Grund); Assert.Contains("sperrt", x.Message); Assert.Contains("Hotspot", x.Rat);
        }

        [Theory, InlineData(407, Netzgrund.Proxy, "Anmeldung"), InlineData(403, Netzgrund.Gesperrt, "sperrt"), InlineData(503, Netzgrund.Stoerung, "Störung"), InlineData(404, Netzgrund.Fehlt, "hochgeladen")]
        public void FehlerVomServer_EinSatzWasLosIst_UndWasHilft(int code, Netzgrund grund, string satz)
        {
            using var u = new Umfeld(); u.S.Leitet = false; u.S.Antwort = (n, k) => code; var x = Kein(u, new NetzQuelle(u.H.Basis, u.H.Fest) { StilleMs = 900, SuchMs = 900 }); Assert.Equal(grund, x.Diagnose.Grund); Assert.Contains(satz, x.Message); Assert.True(x.Rat.Length > 10);
        }

        [Fact]
        public void NameNichtZuFinden() { using var u = new Umfeld(); var x = Kein(u, new NetzQuelle("https://gibt-es-nicht.invalid/rd", "zweitakt") { StilleMs = 4000, SuchMs = 4000, Wege = new[] { Weg.Direkt } }); Assert.Equal(Netzgrund.Name, x.Diagnose.Grund); Assert.Contains("github.com", x.Message); }

        [Fact]
        public void KeineVerbindungZumServer_WirdNichtMitKeinInternetVerwechselt() { using var u = new Umfeld(); u.S.Dispose(); var x = Kein(u, Q(u)); Assert.Equal(Netzgrund.Zeit, x.Diagnose.Grund); }

        /// <summary>Kleiner Ersatz für die Adresse, mit der Windows selbst prüft, ob es Internet gibt.</summary>
        static HttpListener Probe(Action<HttpListenerResponse> antwort)
        {
            var h = new HttpListener(); var l = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0); l.Start(); int port = ((IPEndPoint)l.LocalEndpoint).Port; l.Stop(); h.Prefixes.Add("http://127.0.0.1:" + port + "/"); h.Start(); Diagnose.Probe = "http://127.0.0.1:" + port + "/connecttest.txt";
            Task.Run(async () => { while (h.IsListening) try { var c = await h.GetContextAsync(); antwort(c.Response); c.Response.Close(); } catch { } }); return h;
        }
        static void Text(HttpListenerResponse r, string t) { var b = Encoding.UTF8.GetBytes(t); r.ContentLength64 = b.Length; r.OutputStream.Write(b); }

        [Theory, InlineData(-400, "400 Tage"), InlineData(1, "1 Tag "), InlineData(5000, "5000 Tage")]
        public void UhrGehtFalsch_WirdGenauSoGesagt(int tage, string text)
        {
            using var p = Probe(r => Text(r, "Microsoft Connect Test")); Diagnose.Uhr = () => DateTime.UtcNow.AddDays(tage); var d = Diagnose.Stellen(new NetzFehler(Netzgrund.Zertifikat, "x"), default).Result; Assert.Equal(Netzgrund.Uhr, d.Grund); Assert.Contains(text, d.Satz); Assert.Contains("Uhrzeit automatisch", d.Hilfe);
        }
        [Fact]
        public void UhrRichtig_ZertifikatFalsch_DannMischtSichEtwasEin() { using var p = Probe(r => Text(r, "Microsoft Connect Test")); Assert.Equal(Netzgrund.Zertifikat, Diagnose.Stellen(new NetzFehler(Netzgrund.Zertifikat, "x"), default).Result.Grund); }
        [Fact]
        public void AnmeldeseiteImWlan() { using var p = Probe(r => { r.StatusCode = 302; r.RedirectLocation = "http://login.hotel.invalid/"; }); var d = Diagnose.Stellen(new NetzFehler(Netzgrund.Zeit, "x"), default).Result; Assert.Equal(Netzgrund.Anmeldeseite, d.Grund); Assert.Contains("Browser", d.Hilfe); }

        [Fact]
        public void JederGrund_HatSatzUndHilfe_OhneGedankenstrichUndFachwoerter() => Assert.All(Enum.GetValues<Netzgrund>(), g => { var d = Diagnose.Fuer(g); Assert.EndsWith(".", d.Satz); Assert.EndsWith(".", d.Hilfe); Assert.InRange(d.Satz.Length, 20, 110); Assert.InRange(d.Kurz.Length, 5, 26); Assert.DoesNotContain("–", d.Satz + d.Hilfe); Assert.DoesNotContain("TLS", d.Satz + d.Hilfe); Assert.DoesNotContain("DNS", d.Satz + d.Hilfe); });

        [Fact]
        public void ZweiteAdresse_AuchNurVerschluesselt() { using var u = new Umfeld(); var q = new NetzQuelle("https://gibt-es-nicht.invalid/rd", "zweitakt", "http://gibt-es-nicht.invalid/tags") { StilleMs = 900, SuchMs = 900, Wege = new[] { Weg.ZweiteAdresse } }; Kein(u, q); Assert.Contains("Unverschlüsselte Adresse abgelehnt", u.Sys.Alles); }
    }
}
