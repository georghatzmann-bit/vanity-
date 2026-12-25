// Woher die Dateien kommen: aus dem Netz (nur https, Teilstücke mit Range, Weiterleitungen werden gemerkt) oder aus einem Ordner (USB-Stick, Prüfung).
// Im Netz gibt es mehrere Wege nacheinander, weil bei manchen Leuten einer davon nicht geht: wie Windows eingestellt ist (auch Firmen- und Schul-Proxy mit Anmeldung),
// ganz direkt, über die zweite Adresse derselben Dateien, und zuletzt mit curl.exe, das in Windows 10 und 11 steckt. Welcher klappt, wird gemerkt.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    /// <summary>Ein geöffneter Abschnitt einer Datei. Lesen gibt 0 zurück, wenn nichts mehr kommt.</summary>
    public abstract class Abschnitt : IDisposable { public abstract Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct); public abstract void Dispose(); }

    /// <summary>Die Datei liegt nicht (mehr) an der Adresse.</summary>
    public sealed class Fehlt : IOException { public Fehlt(string was) : base("Nicht gefunden: " + was) { } }

    /// <summary>Warum es nicht geht. Danach richtet sich, was der Launcher dem Spieler sagt.</summary>
    public enum Netzgrund { Unbekannt, KeinInternet, Name, Zeit, Proxy, Uhr, Zertifikat, Gesperrt, Anmeldeseite, Stoerung, Fehlt, Veraltet }

    /// <summary>Ein Fehler auf einem Weg, mit dem erkannten Grund.</summary>
    public sealed class NetzFehler : IOException
    {
        public Netzgrund Grund { get; private set; } public int Code { get; private set; }
        public NetzFehler(Netzgrund g, string text, Exception innen = null, int code = 0) : base(text, innen) { Grund = g; Code = code; }

        public static Netzgrund Erkennen(Exception e)
        {
            for (var x = e; x != null; x = x.InnerException)
            {
                var n = x as NetzFehler; if (n != null && n.Grund != Netzgrund.Unbekannt) return n.Grund; if (x is Fehlt) return Netzgrund.Fehlt; if (x is FormatException) return Netzgrund.Gesperrt; if (x is AuthenticationException) return Netzgrund.Zertifikat;
                var s = x as SocketException; if (s != null) return s.SocketErrorCode == SocketError.HostNotFound || s.SocketErrorCode == SocketError.NoData || s.SocketErrorCode == SocketError.TryAgain ? Netzgrund.Name : s.SocketErrorCode == SocketError.NetworkUnreachable || s.SocketErrorCode == SocketError.NetworkDown || s.SocketErrorCode == SocketError.HostUnreachable ? Netzgrund.KeinInternet : Netzgrund.Zeit;
                var w = x as WebException; if (w != null) switch (w.Status) { case WebExceptionStatus.NameResolutionFailure: return Netzgrund.Name; case WebExceptionStatus.ProxyNameResolutionFailure: return Netzgrund.Proxy; case WebExceptionStatus.TrustFailure: case WebExceptionStatus.SecureChannelFailure: return Netzgrund.Zertifikat; case WebExceptionStatus.Timeout: return Netzgrund.Zeit; }
            }
            return Netzgrund.Unbekannt;
        }
    }

    public abstract class Quelle : IDisposable
    {
        public bool AusOrdner { get; protected set; }
        /// <summary>fest = immer dieselbe Adresse (manifest.json, Launcher), sonst Ordner einer Version (Sammeldateien, Verzeichnis). laenge -1 = ganze Datei.</summary>
        public abstract Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct);
        public virtual void Dispose() { }

        public async Task<byte[]> Klein(string ordner, string name, int hoechstens, CancellationToken ct, Action<int> geladen = null) { using (var a = await Oeffnen(ordner, name, 0, -1, ct).ConfigureAwait(false)) return await Ganz(a, name, hoechstens, ct, geladen).ConfigureAwait(false); }
        protected static async Task<byte[]> Ganz(Abschnitt a, string name, int hoechstens, CancellationToken ct, Action<int> geladen = null)
        {
            var aus = new MemoryStream(); var p = new byte[1 << 16]; int n;
            while ((n = await a.Lesen(p, 0, p.Length, ct).ConfigureAwait(false)) > 0) { aus.Write(p, 0, n); if (aus.Length > hoechstens) throw new IOException(name + " ist zu groß"); if (geladen != null) geladen(n); }
            return aus.ToArray();
        }

        /// <summary>Holt eine kleine Datei von der festen Adresse, garantiert frisch. taugt sagt null (gut) oder den Fehler; dann kommt der nächste Weg dran.</summary>
        public virtual async Task<byte[]> Frisch(string name, int hoechstens, Func<byte[], Exception> taugt, CancellationToken ct) { var b = await Klein(null, name, hoechstens, ct).ConfigureAwait(false); var e = taugt(b); if (e != null) throw e; return b; }

        public static bool IstWeb(string q) { return q != null && (q.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || q.StartsWith("https://", StringComparison.OrdinalIgnoreCase)); }
        /// <summary>wunsch = /quelle= (Ordner oder Adresse), sonst Dateien neben dem Launcher (USB-Stick), sonst das Netz.</summary>
        public static Quelle Waehlen(string wunsch, string nebenLauncher, Herkunft h)
        {
            if (IstWeb(wunsch)) return new NetzQuelle(wunsch, null); if (!string.IsNullOrWhiteSpace(wunsch)) return new OrdnerQuelle(wunsch);
            if (!string.IsNullOrEmpty(nebenLauncher) && OrdnerQuelle.Liegt(nebenLauncher)) return new OrdnerQuelle(nebenLauncher); return new NetzQuelle(h.Basis, h.Fest, h.Zweite);
        }
    }

    public sealed class OrdnerQuelle : Quelle
    {
        readonly string wurzel; public OrdnerQuelle(string ordner) { wurzel = Path.GetFullPath(ordner); AusOrdner = true; }
        static string Finden(string wurzel, string name) { foreach (var p in new[] { Path.Combine(wurzel, "version", name), Path.Combine(wurzel, "fest", name), Path.Combine(wurzel, name) }) if (File.Exists(p)) return p; return null; }
        public static bool Liegt(string ordner) { try { return Finden(ordner, "manifest.json") != null; } catch (Exception) { return false; } }
        public override Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct)
        {
            var p = Finden(wurzel, Manifest.Dateiname(name)); if (p == null) throw new Fehlt(name);
            var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16) { Position = ab }; return Task.FromResult<Abschnitt>(new Stueckchen { F = f, Rest = laenge < 0 ? long.MaxValue : laenge });
        }
        sealed class Stueckchen : Abschnitt
        {
            public FileStream F; public long Rest;
            public override Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct) { ct.ThrowIfCancellationRequested(); int k = F.Read(p, ab, (int)Math.Min(n, Rest)); Rest -= k; return Task.FromResult(k); }
            public override void Dispose() { F.Dispose(); }
        }
    }

    public enum Weg { Windows, Direkt, ZweiteAdresse, Curl }

    public sealed class NetzQuelle : Quelle
    {
        readonly string basis, fest, zweite; readonly Dictionary<string, string> ziel = new Dictionary<string, string>(); readonly Dictionary<Weg, HttpClient> netze = new Dictionary<Weg, HttpClient>(); readonly object s = new object();
        /// <summary>So lange darf die Leitung schweigen, bevor neu verbunden wird.</summary>
        public int StilleMs = 20000;
        /// <summary>Höchstens so lange dauert beim Nachsehen ein Weg, dann kommt der nächste dran. Klappt keiner, gibt es beim nächsten Mal mehr Zeit: vielleicht ist die Leitung nur langsam.</summary>
        public int SuchMs = 8000; int geduld = 1;
        /// <summary>Beim Nachsehen ist jetzt der soundsovielte Weg dran.</summary>
        public Action<int, int> Probiert = (nr, von) => { };
        /// <summary>Meldungen fürs Protokoll.</summary>
        public Action<string> Notiz = _ => { };
        /// <summary>Welche Wege es gibt, in dieser Reihenfolge.</summary>
        public Weg[] Wege; int aktiv, pannen;
        public Weg Aktiv { get { lock (s) return Wege[aktiv]; } }
        /// <summary>Nur für Prüfungen: Ein Weg, der hier einen Fehler liefert, ist gesperrt.</summary>
        public Func<Weg, string, Exception> Sperre = (w, u) => null;

        /// <summary>festeMarke = null: Testserver mit den Ordnern fest/ und version/, wie tools/ablage.py sie anlegt.</summary>
        public NetzQuelle(string basisAdresse, string festeMarke, string zweiteAdresse = null)
        {
            basis = basisAdresse.TrimEnd('/'); fest = festeMarke; zweite = (zweiteAdresse ?? "").TrimEnd('/'); ServicePointManager.DefaultConnectionLimit = 32; ServicePointManager.Expect100Continue = false;
            Wege = new[] { Weg.Windows, Weg.Direkt, Weg.ZweiteAdresse, Weg.Curl }.Where(w => (w != Weg.ZweiteAdresse || zweite.Length > 0 && fest != null) && (w != Weg.Curl || Curl.Da)).ToArray(); Umschalten(Weg.Windows);
        }
        public override void Dispose() { lock (s) { foreach (var n in netze.Values) n.Dispose(); netze.Clear(); } }

        /// <summary>Ein eigener Zugang je Weg. Zertifikate werden immer geprüft, auf jedem Weg.</summary>
        HttpClient Netz(Weg w)
        {
            lock (s)
            {
                HttpClient n; if (netze.TryGetValue(w, out n)) return n; var h = new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false, UseProxy = w != Weg.Direkt };
                // Verlangt der Proxy eine Anmeldung, meldet sich der Launcher mit dem Windows-Konto an, so wie es auch der Browser macht
                if (w != Weg.Direkt) try {
#if NETFRAMEWORK
                    if (WebRequest.DefaultWebProxy != null) WebRequest.DefaultWebProxy.Credentials = CredentialCache.DefaultCredentials;
#else
                    h.DefaultProxyCredentials = CredentialCache.DefaultCredentials;
#endif
                } catch (Exception) { }
                n = new HttpClient(h) { Timeout = Timeout.InfiniteTimeSpan }; n.DefaultRequestHeaders.UserAgent.ParseAdd("ZWEITAKT-Launcher/2"); n.DefaultRequestHeaders.CacheControl = new CacheControlHeaderValue { NoCache = true, NoStore = true }; n.DefaultRequestHeaders.Pragma.ParseAdd("no-cache"); return netze[w] = n;
            }
        }
        /// <summary>Verschlüsselung: normal entscheidet Windows. Auf dem direkten Weg fest TLS 1.2, das kann jedes Windows 10, auch wenn die Vorgabe verstellt ist.</summary>
        static void Umschalten(Weg w) { try { ServicePointManager.SecurityProtocol = w == Weg.Direkt ? SecurityProtocolType.Tls12 : (SecurityProtocolType)0; } catch (Exception) { try { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; } catch (Exception) { } } }
        /// <summary>Auf dem direkten Weg nur IPv4: ein kaputtes IPv6 im Heimnetz lässt Verbindungen sonst minutenlang hängen.</summary>
        static void NurIPv4(Uri u)
        {
#if NETFRAMEWORK
            try { ServicePointManager.FindServicePoint(u).BindIPEndPointDelegate = (p, fern, mal) => { if (fern.AddressFamily == AddressFamily.InterNetworkV6 && !IPAddress.IsLoopback(fern.Address)) throw new InvalidOperationException("nur IPv4"); return mal > 3 ? null : new IPEndPoint(fern.AddressFamily == AddressFamily.InterNetworkV6 ? IPAddress.IPv6Any : IPAddress.Any, 0); }; } catch (Exception) { }
#endif
        }

        public string Adresse(string ordner, string name) { return basis + "/" + (fest == null ? (ordner == null ? "fest" : "version") : ordner ?? fest) + "/" + Manifest.Dateiname(name); }

        /// <summary>Nur verschlüsselt. Ausnahme: ein Testserver auf demselben PC.</summary>
        public static void Erlaubt(string adresse) { var u = new Uri(adresse); if (u.Scheme != Uri.UriSchemeHttps && !(u.Scheme == Uri.UriSchemeHttp && u.IsLoopback)) throw new IOException("Unverschlüsselte Adresse abgelehnt"); }

        public override async Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct)
        {
            int jetzt; lock (s) jetzt = aktiv; var w = Wege[jetzt];
            try { var a = await Auf(w, ordner, name, ab, laenge, false, StilleMs, ct).ConfigureAwait(false); lock (s) pannen = 0; return a; }
            catch (Fehlt) { throw; } catch (OperationCanceledException) { throw; }
            catch (IOException e)
            {
                // Geht ein Weg mehrmals nicht, kommt der nächste dran. Das gilt auch mitten im Laden
                lock (s) if (jetzt == aktiv && ++pannen >= 3 && Wege.Length > 1) { pannen = 0; aktiv = (aktiv + 1) % Wege.Length; Umschalten(Wege[aktiv]); Notiz("Netz: Weg " + w + " geht nicht (" + e.Message + "), weiter mit " + Wege[aktiv]); }
                throw;
            }
        }

        /// <summary>Alle Wege nacheinander, der zuletzt gute zuerst. Jede Anfrage ist einmalig, damit kein Zwischenspeicher eine alte Antwort gibt.</summary>
        public override async Task<byte[]> Frisch(string name, int hoechstens, Func<byte[], Exception> taugt, CancellationToken ct)
        {
            int erster; lock (s) erster = aktiv; var gruende = new List<KeyValuePair<Weg, Exception>>();
            for (int i = 0; i < Wege.Length; i++)
            {
                int nr = (erster + i) % Wege.Length, ms = SuchMs * geduld; var w = Wege[nr]; var uhr = Stopwatch.StartNew(); Umschalten(w); Probiert(i + 1, Wege.Length);
                try
                {
                    byte[] b; using (var zeit = CancellationTokenSource.CreateLinkedTokenSource(ct))
                    {
                        zeit.CancelAfter(ms);
                        try { using (var a = await Auf(w, null, name, 0, -1, true, ms, zeit.Token).ConfigureAwait(false)) b = await Ganz(a, name, hoechstens, zeit.Token).ConfigureAwait(false); }
                        catch (OperationCanceledException) { ct.ThrowIfCancellationRequested(); throw new NetzFehler(Netzgrund.Zeit, "Zeit abgelaufen"); }
                    }
                    var e = taugt(b); if (e is NeuereFassung) throw e; if (e != null) { gruende.Add(new KeyValuePair<Weg, Exception>(w, e)); Notiz("Netz: Weg " + w + " bringt nichts Brauchbares: " + e.Message); continue; }
                    lock (s) { if (aktiv != nr) { aktiv = nr; pannen = 0; } } geduld = 1; Notiz("Netz: " + name + " über Weg " + w + " in " + uhr.ElapsedMilliseconds + " ms"); return b;
                }
                catch (OperationCanceledException) { throw; } catch (NeuereFassung) { throw; }
                catch (Exception e) { gruende.Add(new KeyValuePair<Weg, Exception>(w, e)); Notiz("Netz: Weg " + w + " geht nicht nach " + uhr.ElapsedMilliseconds + " ms: " + Kette(e)); }
            }
            geduld = Math.Min(3, geduld + 1); Umschalten(Aktiv); throw Wichtigster(gruende);
        }
        public static string Kette(Exception e) { var t = new List<string>(); for (var x = e; x != null && t.Count < 4; x = x.InnerException) if (!t.Contains(x.Message)) t.Add(x.Message); return string.Join(" / ", t); }
        /// <summary>Von mehreren Fehlern der, der am meisten sagt.</summary>
        static Exception Wichtigster(List<KeyValuePair<Weg, Exception>> l)
        {
            var folge = new[] { Netzgrund.Veraltet, Netzgrund.Fehlt, Netzgrund.Stoerung, Netzgrund.Gesperrt, Netzgrund.Proxy, Netzgrund.Zertifikat, Netzgrund.Name, Netzgrund.KeinInternet, Netzgrund.Zeit, Netzgrund.Unbekannt };
            var b = l.OrderBy(x => Array.IndexOf(folge, NetzFehler.Erkennen(x.Value))).First().Value; if (b is Fehlt || b is FormatException || b is NetzFehler) return b; return new NetzFehler(NetzFehler.Erkennen(b), Kette(b), b);
        }

        async Task<Abschnitt> Auf(Weg w, string ordner, string name, long ab, long laenge, bool frisch, int stilleMs, CancellationToken ct)
        {
            var start = Adresse(ordner, name); var e = Sperre(w, start); if (e != null) throw e; if (w == Weg.ZweiteAdresse) start = await ZweiteAdresse(ordner ?? fest, name, stilleMs, ct).ConfigureAwait(false);
            if (frisch) start += (start.Contains("?") ? "&" : "?") + "t=" + DateTime.UtcNow.Ticks.ToString("x") + Guid.NewGuid().ToString("N").Substring(0, 6);
            if (w == Weg.Curl) return await Curl.Oeffnen(start, name, ab, laenge, stilleMs, ct).ConfigureAwait(false);
            string u = null; if (!frisch) lock (ziel) ziel.TryGetValue(w + start, out u); bool gemerkt = u != null; u = u ?? start; var netz = Netz(w);
            using (var stille = CancellationTokenSource.CreateLinkedTokenSource(ct))
            {
                stille.CancelAfter(stilleMs);
                try
                {
                    for (int sprung = 0; sprung < 8; sprung++)
                    {
                        Erlaubt(u); if (w == Weg.Direkt) NurIPv4(new Uri(u)); var frage = new HttpRequestMessage(HttpMethod.Get, u); if (laenge >= 0) frage.Headers.Range = new RangeHeaderValue(ab, ab + laenge - 1); if (w == Weg.ZweiteAdresse) frage.Headers.Accept.ParseAdd("application/octet-stream");
                        var r = await netz.SendAsync(frage, HttpCompletionOption.ResponseHeadersRead, stille.Token).ConfigureAwait(false); int c = (int)r.StatusCode;
                        if (c >= 301 && c <= 308 && c != 304)
                        {
                            var nach = r.Headers.Location; r.Dispose(); if (nach == null) throw new IOException("Weiterleitung ohne Ziel");
                            var v = new Uri(new Uri(u), nach); if (u.StartsWith("https:", StringComparison.OrdinalIgnoreCase) && v.Scheme != Uri.UriSchemeHttps) throw new NetzFehler(Netzgrund.Gesperrt, "Unverschlüsselte Weiterleitung abgelehnt"); u = v.AbsoluteUri; continue;
                        }
                        if (gemerkt && c >= 400 && c < 500) { r.Dispose(); lock (ziel) ziel.Remove(w + start); gemerkt = false; u = start; continue; }          // gemerkte Adressen gelten bei GitHub nur knapp eine Stunde
                        if (c != 200 && c != 206) { r.Dispose(); throw Antwortfehler(c, name); }
                        if (laenge >= 0)
                        {
                            var b = r.Content.Headers.ContentRange; if (c == 206 ? b == null || b.From != ab : ab != 0) { r.Dispose(); throw new IOException("Server schickt keine Teilstücke"); }
                            if (u != start && !gemerkt) lock (ziel) ziel[w + start] = u;
                        }
                        return new Leitung { Antwort = r, Strom = await r.Content.ReadAsStreamAsync().ConfigureAwait(false), StilleMs = stilleMs, Rest = laenge < 0 ? long.MaxValue : laenge };
                    }
                    throw new IOException("Zu viele Weiterleitungen");
                }
                catch (OperationCanceledException) { ct.ThrowIfCancellationRequested(); throw new NetzFehler(Netzgrund.Zeit, "Server antwortet nicht"); }
                catch (HttpRequestException x) { ct.ThrowIfCancellationRequested(); throw new NetzFehler(NetzFehler.Erkennen(x), x.InnerException != null ? x.InnerException.Message : x.Message, x); }
            }
        }
        internal static IOException Antwortfehler(int c, string name) { return c == 404 || c == 410 ? new Fehlt(name) : (IOException)new NetzFehler(c == 407 ? Netzgrund.Proxy : c == 403 || c == 401 || c == 451 || c == 511 ? Netzgrund.Gesperrt : c >= 500 || c == 429 ? Netzgrund.Stoerung : Netzgrund.Unbekannt, "Server antwortet mit " + c, null, c); }

        /// <summary>Die zweite Adresse: GitHub nennt über seine Schnittstelle zu jeder Datei noch eine andere. Sie wird je Ordner einmal gelesen und gilt ein paar Minuten.</summary>
        async Task<string> ZweiteAdresse(string ordner, string name, int stilleMs, CancellationToken ct)
        {
            Dictionary<string, string> d; lock (ziel) { KeyValuePair<DateTime, Dictionary<string, string>> k; d = listen.TryGetValue(ordner, out k) && (DateTime.UtcNow - k.Key).TotalMinutes < (ordner == fest ? .2 : 30) ? k.Value : null; }
            if (d == null)
            {
                using (var stille = CancellationTokenSource.CreateLinkedTokenSource(ct))
                    try
                    {
                        stille.CancelAfter(stilleMs); var u = zweite + "/" + Manifest.Dateiname(ordner); Erlaubt(u); var frage = new HttpRequestMessage(HttpMethod.Get, u); frage.Headers.Accept.ParseAdd("application/vnd.github+json");
                        using (var r = await Netz(Weg.ZweiteAdresse).SendAsync(frage, stille.Token).ConfigureAwait(false))
                        {
                            if ((int)r.StatusCode != 200) throw Antwortfehler((int)r.StatusCode, ordner); var o = Json.Lesen(await r.Content.ReadAsStringAsync().ConfigureAwait(false)) as Dictionary<string, object>; d = new Dictionary<string, string>();
                            foreach (var a in o.Hole("assets", new List<object>()).OfType<Dictionary<string, object>>()) d[a.Hole("name", "")] = a.Hole("url", "");
                        }
                        lock (ziel) listen[ordner] = new KeyValuePair<DateTime, Dictionary<string, string>>(DateTime.UtcNow, d);
                    }
                    catch (OperationCanceledException) { ct.ThrowIfCancellationRequested(); throw new NetzFehler(Netzgrund.Zeit, "Zweite Adresse antwortet nicht"); }
                    catch (HttpRequestException x) { throw new NetzFehler(NetzFehler.Erkennen(x), Kette(x), x); }
            }
            string z; if (!d.TryGetValue(name, out z) || z.Length == 0) throw new Fehlt(name); Erlaubt(z); return z;
        }
        readonly Dictionary<string, KeyValuePair<DateTime, Dictionary<string, string>>> listen = new Dictionary<string, KeyValuePair<DateTime, Dictionary<string, string>>>();

        sealed class Leitung : Abschnitt
        {
            public HttpResponseMessage Antwort; public Stream Strom; public int StilleMs; public long Rest;
            public override async Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct)
            {
                if (Rest <= 0) return 0;
                using (var c = CancellationTokenSource.CreateLinkedTokenSource(ct))
                {
                    c.CancelAfter(StilleMs);
                    // Schließen der Antwort weckt auch einen hängenden Lesevorgang (unter .NET Framework beachtet ReadAsync das Zeichen nicht)
                    using (c.Token.Register(() => { try { Antwort.Dispose(); } catch (Exception) { } }))
                        try { int k = await Strom.ReadAsync(p, ab, (int)Math.Min(n, Rest), c.Token).ConfigureAwait(false); Rest -= k; return k; }
                        catch (Exception e) { ct.ThrowIfCancellationRequested(); throw new IOException(c.IsCancellationRequested ? "Leitung schweigt" : e.Message, e); }
                }
            }
            public override void Dispose() { try { Antwort.Dispose(); } catch (Exception) { } }
        }
    }

    /// <summary>Der letzte Weg: curl.exe aus Windows 10 und 11. Das nimmt eine andere Technik als .NET und kommt manchmal durch, wo der Launcher selbst nicht durchkommt.</summary>
    public static class Curl
    {
        public static string Pfad = Suchen();
        public static bool Da { get { return Pfad != null; } }
        static string Suchen() { foreach (var p in new[] { Path.Combine(Environment.SystemDirectory, "curl.exe"), "/usr/bin/curl" }) try { if (File.Exists(p)) return p; } catch (Exception) { } return null; }

        /// <summary>Der Proxy, den Windows für diese Adresse vorsieht, oder null.</summary>
        static string Proxy(Uri u) { try { var p = WebRequest.GetSystemWebProxy(); if (p == null || p.IsBypassed(u)) return null; var z = p.GetProxy(u); return z == null || z == u ? null : z.GetLeftPart(UriPartial.Authority); } catch (Exception) { return null; } }

        public static async Task<Abschnitt> Oeffnen(string adresse, string name, long ab, long laenge, int stilleMs, CancellationToken ct)
        {
            NetzQuelle.Erlaubt(adresse); var u = new Uri(adresse); int s = Math.Max(2, stilleMs / 1000); var schema = u.Scheme == "https" ? "=https" : "=http,https"; var proxy = Proxy(u);
            // -i: die Antwort kommt mit Kopfzeilen, daraus liest der Launcher den Stand. --ssl-no-revoke: gleich streng wie .NET, das Zertifikat selbst wird immer geprüft
            var a = "-sS -i -L --max-redirs 8 --suppress-connect-headers --proto " + schema + " --proto-redir " + schema + " --connect-timeout " + s + " --speed-limit 1 --speed-time " + s + (Path.DirectorySeparatorChar == '\\' ? " --ssl-no-revoke" : "") + " -A ZWEITAKT-Launcher/2 -H \"Cache-Control: no-cache, no-store\" -H \"Pragma: no-cache\"" + (laenge >= 0 ? " -r " + ab + "-" + (ab + laenge - 1) : "") + (proxy != null ? " --proxy " + proxy + " --proxy-anyauth --proxy-user :" : "") + " \"" + u.AbsoluteUri.Replace("\"", "%22") + "\"";
            Process p; try { p = Process.Start(new ProcessStartInfo(Pfad, a) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true }); } catch (Exception e) { throw new IOException("curl startet nicht: " + e.Message, e); }
            var klage = p.StandardError.ReadToEndAsync(); var l = new Rohr { P = p, Strom = p.StandardOutput.BaseStream, StilleMs = stilleMs + 3000, Klage = klage, Rest = laenge < 0 ? long.MaxValue : laenge };
            try
            {
                while (true)
                {
                    var kopf = await l.Kopf(ct).ConfigureAwait(false); var z = kopf.Split('\n'); var w = z[0].Split(' '); int c; if (w.Length < 2 || !int.TryParse(w[1].Trim(), out c)) throw new IOException("curl: unklare Antwort");
                    if (c < 200 || c >= 301 && c <= 308 && c != 304 || c == 407 && proxy != null && l.Neuversuche++ < 3) continue;
                    if (c != 200 && c != 206) throw NetzQuelle.Antwortfehler(c, name); if (laenge >= 0 && (c == 206 ? !z.Any(x => x.StartsWith("Content-Range: bytes " + ab + "-", StringComparison.OrdinalIgnoreCase)) : ab != 0)) throw new IOException("Server schickt keine Teilstücke"); return l;
                }
            }
            catch (Exception) { l.Dispose(); throw; }
        }

        sealed class Rohr : Abschnitt
        {
            public Process P; public Stream Strom; public int StilleMs, Neuversuche; public Task<string> Klage; public long Rest; byte[] puffer = new byte[1 << 16]; int von, bis; bool zu;
            async Task<int> Roh(byte[] p, int ab, int n, CancellationToken ct)
            {
                using (var c = CancellationTokenSource.CreateLinkedTokenSource(ct))
                {
                    c.CancelAfter(StilleMs);
                    using (c.Token.Register(Toeten))
                    {
                        int k; try { k = await Strom.ReadAsync(p, ab, n, c.Token).ConfigureAwait(false); } catch (Exception e) { ct.ThrowIfCancellationRequested(); throw new NetzFehler(Netzgrund.Zeit, "curl schweigt", e); }
                        if (k > 0) return k; ct.ThrowIfCancellationRequested(); if (c.IsCancellationRequested) throw new NetzFehler(Netzgrund.Zeit, "curl schweigt");
                        int code = -1; try { if (P.WaitForExit(3000)) code = P.ExitCode; } catch (Exception) { } if (code == 0) return 0; string t = ""; try { t = (await Klage.ConfigureAwait(false)).Trim(); } catch (Exception) { }
                        throw new NetzFehler(code == 6 ? Netzgrund.Name : code == 5 || code == 97 ? Netzgrund.Proxy : code == 7 || code == 28 ? Netzgrund.Zeit : code == 35 || code == 60 || code == 51 || code == 58 ? Netzgrund.Zertifikat : Netzgrund.Unbekannt, "curl " + code + ": " + t);
                    }
                }
            }
            /// <summary>Kopfzeilen einer Antwort, bis zur Leerzeile.</summary>
            public async Task<string> Kopf(CancellationToken ct)
            {
                var b = new List<byte>();
                while (true)
                {
                    if (von == bis) { von = 0; bis = await Roh(puffer, 0, puffer.Length, ct).ConfigureAwait(false); if (bis == 0) throw new IOException("curl: keine Antwort"); }
                    byte x = puffer[von++]; if (x == 13) continue; if (x == 10 && b.Count > 0 && b[b.Count - 1] == 10) return Encoding.ASCII.GetString(b.ToArray()); if (x == 10 && b.Count == 0) continue; b.Add(x); if (b.Count > 1 << 17) throw new IOException("curl: Kopf ist zu lang");
                }
            }
            public override async Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct)
            {
                if (Rest <= 0) return 0; n = (int)Math.Min(n, Rest); int k; if (von < bis) { k = Math.Min(n, bis - von); Buffer.BlockCopy(puffer, von, p, ab, k); von += k; } else k = await Roh(p, ab, n, ct).ConfigureAwait(false); Rest -= k; return k;
            }
            void Toeten() { try { if (!P.HasExited) P.Kill(); } catch (Exception) { } }
            public override void Dispose() { if (zu) return; zu = true; Toeten(); try { P.Dispose(); } catch (Exception) { } }
        }
    }

    /// <summary>Was im Netz los ist, wenn kein Weg geklappt hat: ein Satz, was los ist, und einer, was hilft.</summary>
    public sealed class Diagnose
    {
        public Netzgrund Grund; public string Satz = "", Hilfe = "", Kurz = ""; public TimeSpan? UhrFalsch;
        /// <summary>Dieselbe Adresse, mit der Windows selbst nachsieht, ob es Internet gibt. Daraus wird nur die Uhrzeit gelesen, und ob eine Anmeldeseite dazwischen hängt. Leer = nicht nachsehen.</summary>
        public static string Probe = "http://www.msftconnecttest.com/connecttest.txt";
        /// <summary>Vergleicht die Uhr des PCs. Nur für Prüfungen änderbar.</summary>
        public static Func<DateTime> Uhr = () => DateTime.UtcNow;

        public static async Task<Diagnose> Stellen(Exception e, CancellationToken ct)
        {
            var g = NetzFehler.Erkennen(e); TimeSpan? uhr = null; bool antwort = g == Netzgrund.Proxy || g == Netzgrund.Gesperrt || g == Netzgrund.Zertifikat;          // irgendwer hat geantwortet: dann ist es nicht "kein Internet"
            if (g != Netzgrund.Fehlt && g != Netzgrund.Stoerung && g != Netzgrund.Veraltet && Probe.Length > 0)
            {
                bool netz = true; try { netz = System.Net.NetworkInformation.NetworkInterface.GetIsNetworkAvailable(); } catch (Exception) { }
                if (!netz && !antwort) g = Netzgrund.KeinInternet;
                else try
                {
                    using (var h = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false }) { Timeout = TimeSpan.FromSeconds(6) })
                    using (var r = await h.GetAsync(Probe, ct).ConfigureAwait(false))
                    {
                        var t = await r.Content.ReadAsStringAsync().ConfigureAwait(false); int c = (int)r.StatusCode; bool echt = c == 200 && t.Trim() == "Microsoft Connect Test";
                        if (echt && r.Headers.Date.HasValue) { var d = Uhr() - r.Headers.Date.Value.UtcDateTime; if (Math.Abs(d.TotalHours) > 12) { uhr = d; if (g == Netzgrund.Zertifikat || g == Netzgrund.Unbekannt || g == Netzgrund.Zeit) g = Netzgrund.Uhr; } }
                        if (c == 407) g = Netzgrund.Proxy; else if (!echt && (c >= 300 && c < 400 || c == 200 || c == 511)) g = Netzgrund.Anmeldeseite;
                    }
                }
                catch (OperationCanceledException) { ct.ThrowIfCancellationRequested(); }
                catch (Exception x) { var p = NetzFehler.Erkennen(x); if (!antwort && (p == Netzgrund.Name || p == Netzgrund.KeinInternet)) g = Netzgrund.KeinInternet; }
            }
            return Fuer(g, uhr);
        }

        public static Diagnose Fuer(Netzgrund g, TimeSpan? uhr = null)
        {
            switch (g)
            {
                case Netzgrund.KeinInternet: return D(g, "Dein PC hat gerade kein Internet.", "Prüfe WLAN oder Kabel. Sobald es wieder geht, sucht der Launcher von selbst.", "Kein Internet");
                case Netzgrund.Name: return D(g, "Dein PC findet die Seite nicht, auf der das Spiel liegt (github.com).", "Starte den Router neu oder nimm kurz den Hotspot von deinem Handy.", "GitHub nicht gefunden");
                case Netzgrund.Proxy: return D(g, "Dein Netz verlangt erst eine Anmeldung, wie oft in Firma oder Schule.", "Nimm kurz den Hotspot von deinem Handy oder schalte den Proxy in den Windows-Einstellungen aus.", "Proxy sperrt");
                case Netzgrund.Uhr: return D(g, uhr.HasValue && Math.Abs(uhr.Value.TotalDays) >= 1 ? "Die Uhr von deinem PC geht um " + (int)Math.Round(Math.Abs(uhr.Value.TotalDays)) + (Math.Abs(uhr.Value.TotalDays) < 1.5 ? " Tag" : " Tage") + " falsch. So klappt keine sichere Verbindung." : "Die Uhr von deinem PC geht falsch. So klappt keine sichere Verbindung.", "Windows-Einstellungen, \u201eZeit und Sprache\u201c: \u201eUhrzeit automatisch festlegen\u201c einschalten.", "Uhr geht falsch", uhr);
                case Netzgrund.Zertifikat: return D(g, "Etwas mischt sich in die sichere Verbindung ein, meist ein Virenschutz.", "Schalte im Virenschutz das Prüfen von HTTPS aus oder nimm kurz den Hotspot von deinem Handy.", "Verbindung gestört");
                case Netzgrund.Gesperrt: return D(g, "Dein Netz sperrt die Seite, auf der das Spiel liegt (github.com).", "Nimm kurz den Hotspot von deinem Handy. Danach geht es wieder im normalen Netz.", "GitHub gesperrt");
                case Netzgrund.Anmeldeseite: return D(g, "Du bist im WLAN noch nicht angemeldet.", "Öffne den Browser, melde dich im WLAN an und klicke auf \u201eNach Updates suchen\u201c.", "WLAN-Anmeldung fehlt");
                case Netzgrund.Stoerung: return D(g, "GitHub hat gerade eine Störung.", "Das liegt nicht an dir. Der Launcher versucht es alle paar Minuten von selbst.", "Server gestört");
                case Netzgrund.Fehlt: return D(g, "Gerade wird eine neue Version hochgeladen.", "Warte ein paar Minuten. Der Launcher sieht von selbst wieder nach.", "Upload läuft");
                case Netzgrund.Zeit: return D(g, "Der Server antwortet gerade nicht.", "Der Launcher versucht es von selbst weiter. Dauert es länger, starte den Router neu.", "Keine Antwort");
                default: return D(g, "Die Verbindung zum Server klappt gerade nicht.", "Der Launcher versucht es von selbst weiter. Dauert es länger, nimm kurz den Hotspot von deinem Handy.", "Keine Verbindung");
            }
        }
        static Diagnose D(Netzgrund g, string satz, string hilfe, string kurz, TimeSpan? uhr = null) { return new Diagnose { Grund = g, Satz = satz, Hilfe = hilfe, Kurz = kurz, UhrFalsch = uhr }; }
    }
}
