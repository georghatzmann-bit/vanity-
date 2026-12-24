using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup.Test
{
    /// <summary>Ersatz für Windows: merkt sich, was eingetragen wurde.</summary>
    public sealed class TestSystem : ISystem
    {
        public long Frei = -1; public string Laeuft; public Eintrag Eingetragen; public int Ausgetragen; public string AppDaten { get; set; }
        public readonly List<string> Zeilen = new List<string>();
        public long FreierPlatz(string p) => Frei;
        public string LaufendesProgramm(string o) => Laeuft;
        public void Eintragen(Eintrag e) => Eingetragen = e;
        public void Austragen() { Ausgetragen++; Eingetragen = null; }
        public string EingetragenerOrdner() => Eingetragen?.Ordner;
        public void Protokoll(string t) { lock (Zeilen) Zeilen.Add(t); }
        public string Alles { get { lock (Zeilen) return string.Join("\n", Zeilen); } }
    }

    /// <summary>Kleiner Webserver mit einstellbaren Macken.</summary>
    public sealed class Server : IDisposable
    {
        readonly HttpListener h = new HttpListener(); public readonly string Adresse; public readonly string Ordner;
        public Func<string, int, long> AbbruchNach = (n, k) => -1;      // Dateiname, wievielte Anfrage -> nach so vielen Byte Leitung kappen
        public Func<string, int, bool> Haengt = (n, k) => false;        // schickt etwas und schweigt dann
        public Func<string, int, bool> Verfaelscht = (n, k) => false;
        public Func<string, int, int> Antwort = (n, k) => 200;
        public Func<string, int, Task> Bremse = (n, k) => Task.CompletedTask;
        public bool KannFortsetzen = true; public int KbJeSchritt = 64, PauseMs = 0;
        public readonly List<string> Anfragen = new List<string>(); readonly Dictionary<string, int> zahl = new Dictionary<string, int>();
        public Server(string ordner)
        {
            Ordner = ordner; var l = new TcpListener(IPAddress.Loopback, 0); l.Start(); int port = ((IPEndPoint)l.LocalEndpoint).Port; l.Stop();
            Adresse = "http://127.0.0.1:" + port; h.Prefixes.Add(Adresse + "/"); h.Start(); Task.Run(Schleife);
        }
        async Task Schleife() { while (h.IsListening) { HttpListenerContext c; try { c = await h.GetContextAsync(); } catch { return; } _ = Task.Run(() => Eins(c)); } }
        async Task Eins(HttpListenerContext c)
        {
            try
            {
                var name = Uri.UnescapeDataString(c.Request.Url.AbsolutePath.TrimStart('/')); int k; lock (zahl) { zahl.TryGetValue(name, out k); zahl[name] = ++k; Anfragen.Add(name + " " + c.Request.Headers["Range"]); }
                await Bremse(name, k);
                int code = Antwort(name, k); var p = Path.Combine(Ordner, name);
                if (code != 200 || !File.Exists(p)) { c.Response.StatusCode = code != 200 ? code : 404; c.Response.Close(); return; }
                var b = File.ReadAllBytes(p); long ab = 0; var r = c.Request.Headers["Range"];
                if (r != null && KannFortsetzen) { ab = long.Parse(r.Replace("bytes=", "").TrimEnd('-')); c.Response.StatusCode = 206; c.Response.AddHeader("Content-Range", $"bytes {ab}-{b.Length - 1}/{b.Length}"); }
                if (Verfaelscht(name, k)) b[b.Length / 2] ^= 0x55;
                c.Response.ContentLength64 = b.Length - ab; long kappen = AbbruchNach(name, k), weg = 0;
                while (ab < b.Length)
                {
                    int n = (int)Math.Min(KbJeSchritt * 1024, b.Length - ab); if (kappen >= 0 && weg + n > kappen) n = (int)(kappen - weg);
                    await c.Response.OutputStream.WriteAsync(b, (int)ab, n); ab += n; weg += n; await c.Response.OutputStream.FlushAsync();
                    if (kappen >= 0 && weg >= kappen) { c.Response.Abort(); return; }
                    if (Haengt(name, k)) { await Task.Delay(20000); c.Response.Abort(); return; }
                    if (PauseMs > 0) await Task.Delay(PauseMs);
                }
                c.Response.Close();
            }
            catch { try { c.Response.Abort(); } catch { } }
        }
        public void Dispose() { try { h.Stop(); h.Close(); } catch { } }
    }

    /// <summary>Arbeitsordner mit Leerzeichen und Umlaut, dazu ein künstliches Paket.</summary>
    public sealed class Umfeld : IDisposable
    {
        public readonly string Wurzel, Paket, Ziel; public readonly TestSystem Sys = new TestSystem(); public Manifest M; public Server S; public readonly Dictionary<string, byte[]> Inhalt = new Dictionary<string, byte[]>();
        public Umfeld(int teile = 3, string version = "1.0.0", int keim = 1, int mb = 3)
        {
            Wurzel = Path.Combine(Path.GetTempPath(), "zt test Größe " + Guid.NewGuid().ToString("N").Substring(0, 8)); Paket = Path.Combine(Wurzel, "paket " + version); Ziel = Path.Combine(Wurzel, "Meine Spiele Übung", "Zweitakt Heimsheim");
            Sys.AppDaten = Path.Combine(Wurzel, "AppData"); M = Bauen(Paket, teile, version, keim, mb); S = new Server(Paket); M.Basis = S.Adresse;
        }
        public Manifest Bauen(string ordner, int teile, string version, int keim, int mb)
        {
            Directory.CreateDirectory(ordner); var r = new Random(keim); Inhalt.Clear();
            byte[] Zufall(int n) { var b = new byte[n]; r.NextBytes(b); return b; }
            Inhalt["ZweitaktHeimsheim.exe"] = Zufall(200_000); Inhalt["ZweitaktHeimsheim.pck"] = Zufall(mb * 1_000_000 + 77); Inhalt["lizenzen/Übersicht/Schriften und Quellen.txt"] = Encoding.UTF8.GetBytes("OFL " + version); Inhalt["leer.cfg"] = new byte[0];
            if (keim > 1) Inhalt["neu dazu.txt"] = Zufall(50);
            var t = Enumerable.Range(0, teile).Select(_ => new List<(string, byte[])>()).ToArray(); var dateien = new List<object>(); string Sha(byte[] b) => Manifest.Hex(SHA256.HashData(b));
            foreach (var kv in Inhalt)
            {
                var st = new List<object>();
                if (kv.Key.EndsWith(".pck") && teile > 1)
                    for (int i = 0, ab = 0; i < teile; i++) { int n = i == teile - 1 ? kv.Value.Length - ab : kv.Value.Length / teile; var x = kv.Value.AsSpan(ab, n).ToArray(); ab += n; var nn = kv.Key + ".stueck" + (i + 1); t[i].Add((nn, x)); st.Add(new Dictionary<string, object> { { "name", nn }, { "teil", i }, { "groesse", n }, { "sha256", Sha(x) } }); }
                else { t[0].Add((kv.Key, kv.Value)); st.Add(new Dictionary<string, object> { { "name", kv.Key }, { "teil", 0 }, { "groesse", kv.Value.Length }, { "sha256", Sha(kv.Value) } }); }
                dateien.Add(new Dictionary<string, object> { { "pfad", kv.Key }, { "groesse", kv.Value.Length }, { "stuecke", st } });
            }
            var teileJ = new List<object>();
            for (int i = 0; i < teile; i++)
            {
                var name = $"ZWEITAKT-Heimsheim-App-{version}-win-x64.teil{i + 1}.zip"; var p = Path.Combine(ordner, name); if (File.Exists(p)) File.Delete(p);
                using (var z = ZipFile.Open(p, ZipArchiveMode.Create)) foreach (var (n, b) in t[i]) using (var w = z.CreateEntry(n).Open()) w.Write(b);
                var d = File.ReadAllBytes(p); teileJ.Add(new Dictionary<string, object> { { "name", name }, { "groesse", d.Length }, { "sha256", Sha(d) }, { "url", "" } });
            }
            return Manifest.Lesen(Json.Schreiben(new Dictionary<string, object> { { "name", "ZWEITAKT: HEIMSHEIM" }, { "version", version }, { "exe", "ZweitaktHeimsheim.exe" }, { "basis", "http://127.0.0.1:1" }, { "seite", "https://beispiel.invalid/seite" }, { "spielstand", "ZWEITAKT- HEIMSHEIM" }, { "teile", teileJ }, { "dateien", dateien } }));
        }
        public readonly List<Fortschritt> Melder = new List<Fortschritt>(); public Action<Fortschritt> Extra = _ => { };
        public Einrichter E(Manifest m = null) => new Einrichter(m ?? M, Sys, f => { lock (Melder) Melder.Add(f); Extra(f); }) { Pausen = new[] { 10, 20, 30, 40 }, StilleMs = 700 };
        public Auftrag A(string quelle = "", string neben = "") => new Auftrag { Ziel = Ziel, Quelle = quelle, NebenSetup = neben };
        public Installation Los(Auftrag a = null, Manifest m = null, CancellationToken ct = default) => E(m).Installieren(a ?? A(), ct).GetAwaiter().GetResult();
        public SetupFehler Fehler(Auftrag a = null, Manifest m = null) { try { Los(a, m); } catch (SetupFehler e) { return e; } throw new Exception("Fehler erwartet"); }
        public bool Vollstaendig(string ort = null) => Inhalt.All(kv => { var p = Path.Combine(ort ?? Ziel, kv.Key.Replace('/', Path.DirectorySeparatorChar)); return File.Exists(p) && File.ReadAllBytes(p).AsSpan().SequenceEqual(kv.Value); });
        public string[] Reste() => Directory.Exists(Path.GetDirectoryName(Ziel)) ? Directory.GetFileSystemEntries(Path.GetDirectoryName(Ziel)).Select(Path.GetFileName).Where(n => n.Contains(".zt-")).ToArray() : new string[0];
        public void Dispose() { S.Dispose(); try { Directory.Delete(Wurzel, true); } catch { } }
    }
}
