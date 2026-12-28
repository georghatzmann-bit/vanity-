using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup.Test
{
    /// <summary>Die Prüfungen fragen nie im Internet nach, ob es Internet gibt.</summary>
    static class Vorweg { [System.Runtime.CompilerServices.ModuleInitializer] internal static void Setzen() => Diagnose.Probe = ""; }

    /// <summary>Ersatz für Windows: merkt sich, was eingetragen wurde.</summary>
    public sealed class TestSystem : ISystem
    {
        public long Frei = -1; public string Laeuft; public Eintrag Eingetragen; public int Ausgetragen; public string AppDaten { get; set; }
        public readonly List<string> Zeilen = new List<string>();
        public readonly List<Fundort> Orte = new List<Fundort>(); public string Standard = Path.Combine(Path.GetTempPath(), "zt-gibt-es-nicht"), Protokollpfad = ""; public Dictionary<string, string> Versionen = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); public bool SpielAn;
        public IEnumerable<Fundort> Fundorte() => Orte;
        public string DateiVersion(string datei) => Versionen.TryGetValue(datei, out var v) ? v : "";
        bool ISystem.Laeuft(string exe) => SpielAn;
        public string StandardOrdner => Standard;
        public readonly HashSet<string> Gesperrt = new HashSet<string>();          // schreibgeschützte Ordner
        public bool Beschreibbar(string o) => !Gesperrt.Contains(o) && Einrichter.SchreibProbe(o);
        public long GesamtPlatz(string p) => 1L << 40;
        public string ProtokollDatei => Protokollpfad;
        public long FreierPlatz(string p) => Frei;
        public string LaufendesProgramm(string o) => Laeuft;
        public void Eintragen(Eintrag e) => Eingetragen = e;
        public void Austragen() { Ausgetragen++; Eingetragen = null; }
        public string EingetragenerOrdner() => Eingetragen?.Ordner;
        public PcDaten Daten = new PcDaten(); public PcDaten Pc() => Daten;
        public void Protokoll(string t) { lock (Zeilen) Zeilen.Add(t); }
        public string Alles { get { lock (Zeilen) return string.Join("\n", Zeilen); } }
    }

    /// <summary>Webserver, der sich wie die Release-Seite von GitHub benimmt: /rd/zweitakt/ und /rd/zweitakt-v1.0.0/ leiten auf kurzlebige Adressen weiter. Dazu einstellbare Macken.
    /// k zählt die Anfragen an diese Datei.</summary>
    public sealed class Server : IDisposable
    {
        readonly HttpListener h = new HttpListener(); public readonly string Adresse; public readonly Dictionary<string, string> Ordner = new Dictionary<string, string>();
        public Func<string, int, long> AbbruchNach = (n, k) => -1;      // nach so vielen Byte Leitung kappen
        public Func<string, int, bool> Haengt = (n, k) => false;        // schickt etwas und schweigt dann
        public Func<string, int, bool> Verfaelscht = (n, k) => false;
        public Func<string, int, int> Antwort = (n, k) => 200;
        public Func<int, bool> Abgelaufen = marke => false;             // weitergeleitete Adresse gilt nicht mehr
        public bool Auflegen = false;                                   // Leitung nach jeder Antwort zu. So kommt die nächste Anfrage gleich nach dem letzten Byte, wie beim Webserver von Windows (http.sys). Der von Linux wartet auf Close()
        public Func<string, bool> Tot = pfad => false;                 // antwortet auf diesen Pfad gar nicht
        public byte[] Statt; public Func<string, bool> StattFuer = pfad => false;          // schickt etwas anderes als die Datei (Sperrseite, alte Liste)
        public readonly List<string> Fragen = new List<string>();       // jede Anfrage mit Pfad und Zusatz hinter dem Fragezeichen
        public bool Leitet = true, KannTeile = true; public int PauseMs = 0, Gleichzeitig, Hoechstens; public long Gesendet;
        public readonly List<string> Anfragen = new List<string>(); public readonly HashSet<int> Marken = new HashSet<int>(); readonly Dictionary<string, int> zahl = new Dictionary<string, int>(); int marke;
        public Server()
        {
            var l = new TcpListener(IPAddress.Loopback, 0); l.Start(); int port = ((IPEndPoint)l.LocalEndpoint).Port; l.Stop();
            Adresse = "http://127.0.0.1:" + port; h.Prefixes.Add(Adresse + "/"); h.Start(); Task.Run(Schleife);
        }
        async Task Schleife() { while (h.IsListening) { HttpListenerContext c; try { c = await h.GetContextAsync(); } catch { return; } _ = Task.Run(() => Eins(c)); } }
        async Task Eins(HttpListenerContext c)
        {
            try
            {
                lock (Fragen) Fragen.Add(c.Request.RawUrl); var pfad = c.Request.Url.AbsolutePath; if (Tot(pfad)) { await Task.Delay(30000); c.Response.Abort(); return; }
                if (Statt != null && StattFuer(pfad)) { c.Response.ContentLength64 = Statt.Length; await c.Response.OutputStream.WriteAsync(Statt); c.Response.Close(); return; }
                var w = pfad.Trim('/').Split('/');
                if (w[0] == "tags")          // die zweite Adresse: Liste der Dateien einer Marke, wie api.github.com sie nennt
                {
                    string d; lock (Ordner) Ordner.TryGetValue(w[1], out d); if (d == null) { c.Response.StatusCode = 404; c.Response.Close(); return; }
                    var l = Encoding.UTF8.GetBytes(Json.Schreiben(new Dictionary<string, object> { { "assets", Directory.GetFiles(d).Select(f => (object)new Dictionary<string, object> { { "name", Path.GetFileName(f) }, { "url", Adresse + "/dat/" + w[1] + "/" + Path.GetFileName(f) } }).ToList() } })); c.Response.ContentLength64 = l.Length; await c.Response.OutputStream.WriteAsync(l); c.Response.Close(); return;
                }
                if (w[0] == "dat") { if (c.Request.Headers["Accept"] != "application/octet-stream") { c.Response.StatusCode = 415; c.Response.Close(); return; } }
                if (w[0] == "rd" && Leitet) { int m; lock (Marken) Marken.Add(m = ++marke); c.Response.StatusCode = 302; c.Response.RedirectLocation = Adresse + "/a/" + m + "/" + w[1] + "/" + w[2]; c.Response.Close(); return; }
                if (w[0] == "a") { if (Abgelaufen(int.Parse(w[1]))) { c.Response.StatusCode = 403; c.Response.Close(); return; } w = w.Skip(1).ToArray(); }
                var name = w[2]; int k; lock (zahl) { zahl.TryGetValue(name, out k); zahl[name] = ++k; Anfragen.Add(name + " " + c.Request.Headers["Range"]); }
                lock (zahl) Hoechstens = Math.Max(Hoechstens, ++Gleichzeitig); bool belegt = true; void Frei() { if (belegt) { belegt = false; lock (zahl) Gleichzeitig--; } }
                try
                {
                    int code = Antwort(name, k); string o; lock (Ordner) Ordner.TryGetValue(w[1], out o); var p = o == null ? "" : Path.Combine(o, name);
                    if (code != 200 || !File.Exists(p)) { c.Response.StatusCode = code != 200 ? code : 404; c.Response.Close(); return; }
                    var b = File.ReadAllBytes(p); long ab = 0, bis = b.Length - 1; var r = c.Request.Headers["Range"];
                    if (r != null && KannTeile) { var x = r.Replace("bytes=", "").Split('-'); ab = long.Parse(x[0]); if (x[1] != "") bis = Math.Min(bis, long.Parse(x[1])); c.Response.StatusCode = 206; c.Response.AddHeader("Content-Range", $"bytes {ab}-{bis}/{b.Length}"); }
                    if (Verfaelscht(name, k)) b[(ab + bis) / 2] ^= 0x55;
                    c.Response.KeepAlive = !Auflegen; c.Response.ContentLength64 = bis - ab + 1; long kappen = AbbruchNach(name, k), weg = 0;
                    while (ab <= bis)
                    {
                        int n = (int)Math.Min(32 * 1024, bis - ab + 1); if (kappen >= 0 && weg + n > kappen) n = (int)(kappen - weg);
                        if (ab + n > bis) Frei();          // vor dem letzten Byte: sobald der Launcher alles hat, darf er die nächste Anfrage schicken. Wer erst danach zählt, zählt sie unter Windows doppelt
                        await c.Response.OutputStream.WriteAsync(b, (int)ab, n); ab += n; weg += n; Interlocked.Add(ref Gesendet, n); await c.Response.OutputStream.FlushAsync();
                        if (kappen >= 0 && weg >= kappen) { c.Response.Abort(); return; }
                        if (Haengt(name, k)) { await Task.Delay(20000); c.Response.Abort(); return; }
                        if (PauseMs > 0 && ab <= bis) await Task.Delay(PauseMs);
                    }
                    c.Response.Close();
                }
                finally { Frei(); }
            }
            catch { try { c.Response.Abort(); } catch { } }
        }
        public void Dispose() { try { h.Stop(); h.Close(); } catch { } }
    }

    /// <summary>Zählt im Launcher selbst, wie viele Leitungen er zugleich offen hat: von der Anfrage bis zum Schließen. Das hängt an keinem Server und an keiner Uhr.</summary>
    public sealed class ZaehlQuelle : Quelle
    {
        readonly Quelle q; int jetzt; public int Hoechstens; public int Jetzt { get { lock (this) return jetzt; } } public ZaehlQuelle(Quelle q) { this.q = q; }
        void Zu() { lock (this) jetzt--; }
        sealed class Offen : Abschnitt
        {
            readonly Abschnitt a; readonly ZaehlQuelle z; int zu; public Offen(Abschnitt a, ZaehlQuelle z) { this.a = a; this.z = z; }
            public override Task<int> Lesen(byte[] p, int ab, int n, CancellationToken ct) => a.Lesen(p, ab, n, ct);
            public override void Dispose() { a.Dispose(); if (Interlocked.Exchange(ref zu, 1) == 0) z.Zu(); }
        }
        public override async Task<Abschnitt> Oeffnen(string ordner, string name, long ab, long laenge, CancellationToken ct)
        {
            lock (this) Hoechstens = Math.Max(Hoechstens, ++jetzt); try { return new Offen(await q.Oeffnen(ordner, name, ab, laenge, ct), this); } catch { Zu(); throw; }
        }
        public override void Dispose() => q.Dispose();
    }

    /// <summary>Arbeitsordner mit Leerzeichen und Umlaut, dazu eine künstliche Ablage wie von tools/ablage.py.</summary>
    public sealed class Umfeld : IDisposable
    {
        public const int Stk = 100_000; public readonly string Wurzel, Ziel, Launcher; public string Ablage; public readonly TestSystem Sys = new TestSystem(); public Manifest M; public readonly Server S = new Server(); public Dictionary<string, byte[]> Inhalt;
        public readonly Herkunft H = new Herkunft { Seite = "https://beispiel.invalid/zweitakt" };
        public Umfeld(string version = "1.0.0", int keim = 1, int mb = 3)
        {
            Wurzel = Path.Combine(Path.GetTempPath(), "zt test Größe " + Guid.NewGuid().ToString("N").Substring(0, 8)); Ziel = Path.Combine(Wurzel, "Meine Spiele Übung", "Zweitakt Heimsheim"); Sys.AppDaten = Path.Combine(Wurzel, "AppData");
            Directory.CreateDirectory(Wurzel); Launcher = Path.Combine(Wurzel, "ZWEITAKT-Launcher (1).exe"); File.WriteAllText(Launcher, "MZ Launcher"); H.Basis = S.Adresse + "/rd"; Veroeffentlichen(version, Spiel(keim, mb, version));
        }
        /// <summary>Neue Version in die Ablage legen, wie sie auf der Release-Seite stünde.</summary>
        public Manifest Veroeffentlichen(string version, Dictionary<string, byte[]> inhalt, int sammel = 2) { Inhalt = inhalt; Ablage = Path.Combine(Wurzel, "ablage " + version); M = Bauen(Ablage, version, inhalt, sammel); lock (S.Ordner) { S.Ordner["zweitakt"] = Path.Combine(Ablage, "fest"); S.Ordner["zweitakt-v" + version] = Path.Combine(Ablage, "version"); } return M; }
        public static Dictionary<string, byte[]> Spiel(int keim, int mb, string version)
        {
            var r = new Random(keim); byte[] Zufall(int n) { var b = new byte[n]; r.NextBytes(b); return b; }
            return new Dictionary<string, byte[]> { ["ZweitaktHeimsheim.exe"] = Zufall(200_000), ["ZweitaktHeimsheim.pck"] = Zufall(mb * 1_000_000 + 77), ["lizenzen/Übersicht/Schriften und Quellen.txt"] = Encoding.UTF8.GetBytes("OFL " + version), ["leer.cfg"] = new byte[0], ["doppelt.dat"] = new byte[Stk * 3] };
        }
        /// <summary>Dasselbe Spiel, aber ein Bereich der .pck ist anders und eine Datei ist neu.</summary>
        public static Dictionary<string, byte[]> Geaendert(Dictionary<string, byte[]> alt, string version, int stueckNr = 4)
        {
            var n = alt.ToDictionary(k => k.Key, k => (byte[])k.Value.Clone()); n["ZweitaktHeimsheim.pck"][stueckNr * Stk + 5] ^= 1; n["lizenzen/Übersicht/Schriften und Quellen.txt"] = Encoding.UTF8.GetBytes("OFL " + version); n["neu dazu.txt"] = Encoding.UTF8.GetBytes("neu " + version); return n;
        }
        static Manifest Bauen(string ordner, string version, Dictionary<string, byte[]> inhalt, int sammel)
        {
            if (Directory.Exists(ordner)) Directory.Delete(ordner, true); Directory.CreateDirectory(ordner + "/fest"); Directory.CreateDirectory(ordner + "/version"); var nr = new Dictionary<string, int>(); var stuecke = new List<object>(); var dateien = new List<object>(); var teile = Enumerable.Range(0, sammel).Select(_ => new MemoryStream()).ToArray();
            foreach (var kv in inhalt)
            {
                var l = new List<object>();
                for (int ab = 0; ab < kv.Value.Length; ab += Stk)
                {
                    var b = kv.Value.AsSpan(ab, Math.Min(Stk, kv.Value.Length - ab)).ToArray(); var sha = Hash.Von(b); int i;
                    if (!nr.TryGetValue(sha, out i)) { nr[sha] = i = stuecke.Count; int s = i * sammel / 40 % sammel; stuecke.Add(new List<object> { (double)b.Length, (double)s, (double)teile[s].Length, (double)b.Length, 0.0, sha }); teile[s].Write(b); }
                    l.Add((double)i);
                }
                dateien.Add(new Dictionary<string, object> { { "pfad", kv.Key }, { "groesse", (double)kv.Value.Length }, { "stuecke", l } });
            }
            var marke = "zweitakt-v" + version; var sj = new List<object>(); for (int i = 0; i < sammel; i++) { var n = $"zweitakt-{version}-teil{i + 1}.bin"; File.WriteAllBytes($"{ordner}/version/{n}", teile[i].ToArray()); sj.Add(new Dictionary<string, object> { { "name", n }, { "groesse", (double)teile[i].Length } }); }
            var vz = Encoding.UTF8.GetBytes(Json.Schreiben(new Dictionary<string, object> { { "format", 2.0 }, { "version", version }, { "exe", "ZweitaktHeimsheim.exe" }, { "ordner", marke }, { "sammel", sj }, { "stuecke", stuecke }, { "dateien", dateien } }));
            var ms = new MemoryStream(); using (var g = new GZipStream(ms, CompressionLevel.Fastest, true)) g.Write(vz); var gz = ms.ToArray(); var vn = $"zweitakt-{version}-verzeichnis.json.gz"; File.WriteAllBytes($"{ordner}/version/{vn}", gz);
            var la = Encoding.UTF8.GetBytes("MZ neuer Launcher"); File.WriteAllBytes(ordner + "/fest/ZWEITAKT-Launcher.exe", la);
            var m = Json.Schreiben(new Dictionary<string, object> { { "format", 2.0 }, { "name", "ZWEITAKT: HEIMSHEIM" }, { "version", version }, { "exe", "ZweitaktHeimsheim.exe" }, { "spielstand", "ZWEITAKT- HEIMSHEIM" }, { "ordner", marke }, { "verzeichnis", new Dictionary<string, object> { { "name", vn }, { "groesse", (double)gz.Length }, { "sha256", Hash.Von(gz) } } },
                { "download", (double)teile.Sum(t => t.Length) }, { "entpackt", (double)inhalt.Sum(k => (long)k.Value.Length) }, { "launcher", new Dictionary<string, object> { { "name", "ZWEITAKT-Launcher.exe" }, { "version", "2.0.1" }, { "groesse", (double)la.Length }, { "sha256", Hash.Von(la) } } },
                { "neu", new List<object> { new Dictionary<string, object> { { "version", version }, { "punkte", new List<object> { "Etwas Neues" } } } } } });
            File.WriteAllText(ordner + "/fest/manifest.json", m); return Manifest.Lesen(m);
        }

        public readonly List<Fortschritt> Melder = new List<Fortschritt>(); public Action<Fortschritt> Extra = _ => { };
        public Einrichter E(Quelle q = null) => new Einrichter(H, Sys, q ?? new NetzQuelle(H.Basis, H.Fest) { StilleMs = 700 }, f => { lock (Melder) Melder.Add(f); Extra(f); }) { Pausen = new[] { 10, 20, 30, 40 }, Leitungen = 4, BlockGroesse = 3 * Stk };
        public Auftrag A() => new Auftrag { Ziel = Ziel, LauncherDatei = Launcher, LauncherVersion = "2.0.0" };
        public Installation Los(Auftrag a = null, Einrichter e = null, CancellationToken ct = default) => (e ?? E()).Installieren(a ?? A(), M, ct).GetAwaiter().GetResult();
        public SetupFehler Fehler(Auftrag a = null, Einrichter e = null) { try { Los(a, e); } catch (SetupFehler x) { return x; } throw new Exception("Fehler erwartet"); }
        public string Spielordner => Path.Combine(Ziel, "spiel");
        public bool Vollstaendig(string ort = null) => Inhalt.All(kv => { var p = Path.Combine(ort ?? Spielordner, kv.Key.Replace('/', Path.DirectorySeparatorChar)); return File.Exists(p) && File.ReadAllBytes(p).AsSpan().SequenceEqual(kv.Value); });
        /// <summary>Was außer Spiel, Launcher und Beleg noch im Zielordner liegt.</summary>
        public string[] Reste() => Directory.Exists(Ziel) ? Directory.GetFileSystemEntries(Ziel).Select(Path.GetFileName).Except(new[] { "spiel", ".zweitakt.json", "ZWEITAKT-Launcher.exe" }).ToArray() : new string[0];
        public long Geladen(Action tun) { S.Gesendet = 0; lock (S.Anfragen) S.Anfragen.Clear(); tun(); return S.Gesendet; }
        public void Dispose() { S.Dispose(); try { Directory.Delete(Wurzel, true); } catch { } }
    }
}
