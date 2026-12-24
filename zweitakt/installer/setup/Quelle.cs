// Woher die Dateien kommen: aus dem Netz (nur https, Teilstücke mit Range, Weiterleitungen werden gemerkt) oder aus einem Ordner (USB-Stick, Prüfung).
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    /// <summary>Ein geöffneter Abschnitt einer Datei. Lesen gibt 0 zurück, wenn nichts mehr kommt.</summary>
    public abstract class Abschnitt : IDisposable { public abstract Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct); public abstract void Dispose(); }

    /// <summary>Die Datei liegt nicht (mehr) an der Adresse.</summary>
    public sealed class Fehlt : IOException { public Fehlt(string was) : base("Nicht gefunden: " + was) { } }

    public abstract class Quelle : IDisposable
    {
        public bool AusOrdner { get; protected set; }
        /// <summary>fest = immer dieselbe Adresse (manifest.json, Launcher), sonst Ordner einer Version (Sammeldateien, Verzeichnis). laenge -1 = ganze Datei.</summary>
        public abstract Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct);
        public virtual void Dispose() { }

        public async Task<byte[]> Klein(string ordner, string name, int hoechstens, CancellationToken ct, Action<int> geladen = null)
        {
            using (var a = await Oeffnen(ordner, name, 0, -1, ct).ConfigureAwait(false))
            {
                var aus = new MemoryStream(); var p = new byte[1 << 16]; int n;
                while ((n = await a.Lesen(p, 0, p.Length, ct).ConfigureAwait(false)) > 0) { aus.Write(p, 0, n); if (aus.Length > hoechstens) throw new IOException(name + " ist zu groß"); if (geladen != null) geladen(n); }
                return aus.ToArray();
            }
        }

        public static bool IstWeb(string q) { return q != null && (q.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || q.StartsWith("https://", StringComparison.OrdinalIgnoreCase)); }
        /// <summary>wunsch = /quelle= (Ordner oder Adresse), sonst Dateien neben dem Launcher (USB-Stick), sonst das Netz.</summary>
        public static Quelle Waehlen(string wunsch, string nebenLauncher, Herkunft h)
        {
            if (IstWeb(wunsch)) return new NetzQuelle(wunsch, null); if (!string.IsNullOrWhiteSpace(wunsch)) return new OrdnerQuelle(wunsch);
            if (!string.IsNullOrEmpty(nebenLauncher) && OrdnerQuelle.Liegt(nebenLauncher)) return new OrdnerQuelle(nebenLauncher); return new NetzQuelle(h.Basis, h.Fest);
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

    public sealed class NetzQuelle : Quelle
    {
        readonly string basis, fest; readonly HttpClient netz; readonly Dictionary<string, string> ziel = new Dictionary<string, string>();
        /// <summary>So lange darf die Leitung schweigen, bevor neu verbunden wird.</summary>
        public int StilleMs = 20000;

        /// <summary>fest = null: Testserver mit den Ordnern fest/ und version/, wie tools/ablage.py sie anlegt.</summary>
        public NetzQuelle(string basisAdresse, string festeMarke)
        {
            basis = basisAdresse.TrimEnd('/'); fest = festeMarke; ServicePointManager.DefaultConnectionLimit = 32; ServicePointManager.Expect100Continue = false;
            try { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288; } catch (NotSupportedException) { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; }
            netz = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false }) { Timeout = Timeout.InfiniteTimeSpan }; netz.DefaultRequestHeaders.UserAgent.ParseAdd("ZWEITAKT-Launcher/2"); netz.DefaultRequestHeaders.CacheControl = new CacheControlHeaderValue { NoCache = true };
        }
        public override void Dispose() { netz.Dispose(); }

        public string Adresse(string ordner, string name) { return basis + "/" + (fest == null ? (ordner == null ? "fest" : "version") : ordner ?? fest) + "/" + Manifest.Dateiname(name); }

        /// <summary>Nur verschlüsselt. Ausnahme: ein Testserver auf demselben PC.</summary>
        public static void Erlaubt(string adresse) { var u = new Uri(adresse); if (u.Scheme != Uri.UriSchemeHttps && !(u.Scheme == Uri.UriSchemeHttp && u.IsLoopback)) throw new IOException("Unverschlüsselte Adresse abgelehnt"); }

        public override async Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct)
        {
            var start = Adresse(ordner, name); string u; lock (ziel) ziel.TryGetValue(start, out u); bool gemerkt = u != null; u = u ?? start;
            using (var stille = CancellationTokenSource.CreateLinkedTokenSource(ct))
            {
                stille.CancelAfter(StilleMs);
                try
                {
                    for (int sprung = 0; sprung < 8; sprung++)
                    {
                        Erlaubt(u); var frage = new HttpRequestMessage(HttpMethod.Get, u); if (laenge >= 0) frage.Headers.Range = new RangeHeaderValue(ab, ab + laenge - 1);
                        var r = await netz.SendAsync(frage, HttpCompletionOption.ResponseHeadersRead, stille.Token).ConfigureAwait(false); int c = (int)r.StatusCode;
                        if (c >= 301 && c <= 308 && c != 304)
                        {
                            var nach = r.Headers.Location; r.Dispose(); if (nach == null) throw new IOException("Weiterleitung ohne Ziel");
                            var v = new Uri(new Uri(u), nach); if (u.StartsWith("https:", StringComparison.OrdinalIgnoreCase) && v.Scheme != Uri.UriSchemeHttps) throw new IOException("Unverschlüsselte Weiterleitung abgelehnt"); u = v.AbsoluteUri; continue;
                        }
                        if (gemerkt && c >= 400 && c < 500) { r.Dispose(); lock (ziel) ziel.Remove(start); gemerkt = false; u = start; continue; }          // gemerkte Adressen gelten bei GitHub nur knapp eine Stunde
                        if (c == 404 || c == 410) { r.Dispose(); throw new Fehlt(name); }
                        if (c != 200 && c != 206) { r.Dispose(); throw new IOException("Server antwortet mit " + c); }
                        if (laenge >= 0)
                        {
                            var b = r.Content.Headers.ContentRange; if (c == 206 ? b == null || b.From != ab : ab != 0) { r.Dispose(); throw new IOException("Server schickt keine Teilstücke"); }
                            if (u != start && !gemerkt) lock (ziel) ziel[start] = u;
                        }
                        return new Leitung { Antwort = r, Strom = await r.Content.ReadAsStreamAsync().ConfigureAwait(false), StilleMs = StilleMs, Rest = laenge < 0 ? long.MaxValue : laenge };
                    }
                    throw new IOException("Zu viele Weiterleitungen");
                }
                catch (OperationCanceledException) { ct.ThrowIfCancellationRequested(); throw new IOException("Server antwortet nicht"); }
                catch (HttpRequestException e) { ct.ThrowIfCancellationRequested(); throw new IOException(e.InnerException != null ? e.InnerException.Message : e.Message, e); }
            }
        }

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
}
