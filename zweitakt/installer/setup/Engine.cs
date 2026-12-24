// ZWEITAKT-Setup: die eigentliche Arbeit, ganz ohne Oberfläche und ohne Windows-Aufrufe (die stecken hinter ISystem).
//
// Ablauf beim Installieren:
//   1. Prüfen     Zielordner, laufendes Spiel, freier Platz, Reste eines früheren Abbruchs
//   2. Laden      Teil für Teil, mit Fortsetzen, Wiederholen und SHA-256. Quelle: eigene Quelle > neben der Setup-EXE > Internet
//   3. Entpacken  läuft schon, während der nächste Teil noch lädt. Große Dateien liegen in Stücken und werden direkt zusammengesetzt
//   4. Tauschen   alles entsteht in "<Ziel>.zt-neu"; erst wenn alles geprüft ist, wird umbenannt. Vorher bleibt das alte Spiel unberührt
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    // ---------------------------------------------------------------- Beschreibung des Pakets (manifest.json)

    public sealed class Teil
    {
        public string Name, Sha256, Url;
        public long Groesse, Entpackt;
    }

    public sealed class Stueck
    {
        public string Name, Sha256;
        public long Groesse, Ab;
        public int Teil;
    }

    public sealed class Datei
    {
        public string Pfad;
        public long Groesse;
        public List<Stueck> Stuecke = new List<Stueck>();
    }

    public sealed class Manifest
    {
        public string Name, Version, Exe, Basis, Seite, Spielstand, Kennung;
        public List<Teil> Teile = new List<Teil>();
        public List<Datei> Dateien = new List<Datei>();
        public long Download { get { return Teile.Sum(t => t.Groesse); } }
        public long Entpackt { get { return Dateien.Sum(d => d.Groesse); } }
        public bool Leer { get { return Teile.Count == 0; } }

        public static Manifest Lesen(string json)
        {
            var o = Json.Lesen(json) as Dictionary<string, object>;
            if (o == null) throw new FormatException("manifest.json ist kein Objekt");
            var m = new Manifest
            {
                Name = o.Hole("name", "ZWEITAKT: HEIMSHEIM"), Version = o.Hole("version", "0.0.0"), Exe = o.Hole("exe", "ZweitaktHeimsheim.exe"),
                Basis = o.Hole("basis", ""), Seite = o.Hole("seite", ""), Spielstand = o.Hole("spielstand", ""),
            };
            foreach (var t in o.Hole("teile", new List<object>()).OfType<Dictionary<string, object>>())
                m.Teile.Add(new Teil { Name = Sicher(t.Hole("name", "")), Groesse = t.Zahl("groesse"), Entpackt = t.Zahl("entpackt"), Sha256 = t.Hole("sha256", "").ToLowerInvariant(), Url = t.Hole("url", "") });
            foreach (var d in o.Hole("dateien", new List<object>()).OfType<Dictionary<string, object>>())
            {
                var x = new Datei { Pfad = Sicher(d.Hole("pfad", "")), Groesse = d.Zahl("groesse") };
                long ab = 0;
                foreach (var s in d.Hole("stuecke", new List<object>()).OfType<Dictionary<string, object>>())
                {
                    var y = new Stueck { Name = Sicher(s.Hole("name", "")), Groesse = s.Zahl("groesse"), Sha256 = s.Hole("sha256", "").ToLowerInvariant(), Teil = (int)s.Zahl("teil"), Ab = ab };
                    if (y.Teil < 0 || y.Teil >= m.Teile.Count) throw new FormatException("manifest.json: Teil fehlt für " + x.Pfad);
                    ab += y.Groesse; x.Stuecke.Add(y);
                }
                if (ab != x.Groesse) throw new FormatException("manifest.json: Größe passt nicht bei " + x.Pfad);
                m.Dateien.Add(x);
            }
            using (var h = SHA256.Create()) m.Kennung = Hex(h.ComputeHash(Encoding.UTF8.GetBytes(m.Version + "|" + string.Join("|", m.Teile.Select(t => t.Sha256)))));
            return m;
        }

        /// <summary>Pfade aus dem Paket dürfen den Zielordner nie verlassen.</summary>
        public static string Sicher(string pfad)
        {
            var p = (pfad ?? "").Replace('\\', '/');
            if (p.Length == 0 || p.StartsWith("/") || p.Contains(":") || p.Split('/').Any(s => s == ".." || s == "." || s.Length == 0)) throw new FormatException("Unsicherer Pfad im Paket: " + pfad);
            return p;
        }

        public static string Hex(byte[] b) { var s = new StringBuilder(b.Length * 2); foreach (var x in b) s.Append(x.ToString("x2")); return s.ToString(); }
    }

    // ---------------------------------------------------------------- Meldungen

    public enum Phase { Pruefen, Laden, Entpacken, Einrichten, Fertig }

    /// <summary>Stand für die Anzeige. Anteil zählt über alle Teile, Laden und Entpacken zusammen (0..1).</summary>
    public sealed class Fortschritt
    {
        public Phase Phase;
        public double Anteil, Tempo;            // Tempo in Byte je Sekunde
        public long Geladen, Gesamt;
        public int Teil, Teile;
        public TimeSpan? Rest;
        public bool AusOrdner;                  // Teile lagen neben dem Setup, nichts wird geladen
        public string Text = "";
    }

    public enum Grund { Allgemein, KeinPaket, KeinNetz, NichtGefunden, Beschaedigt, KeinPlatz, KeinZugriff, SpielLaeuft, KeineInstallation, Ordner }

    /// <summary>Fehler mit klarer Meldung und dem, was jetzt zu tun ist.</summary>
    public sealed class SetupFehler : Exception
    {
        public Grund Grund { get; private set; }
        public string Rat { get; private set; }
        public SetupFehler(Grund grund, string meldung, string rat, Exception innen = null) : base(meldung, innen) { Grund = grund; Rat = rat; }
    }

    // ---------------------------------------------------------------- alles, was Windows braucht

    public sealed class Eintrag
    {
        public string Ordner, Version, Exe, Name, Setup;
        public long Groesse;
        public bool Desktop, Startmenue;
    }

    public interface ISystem
    {
        long FreierPlatz(string pfad);
        /// <summary>Läuft ein Programm aus diesem Ordner? Name oder null.</summary>
        string LaufendesProgramm(string ordner);
        void Eintragen(Eintrag e);
        void Austragen();
        /// <summary>Ordner der eingetragenen Installation oder null.</summary>
        string EingetragenerOrdner();
        /// <summary>%APPDATA%</summary>
        string AppDaten { get; }
        void Protokoll(string text);
    }

    public sealed class Auftrag
    {
        public string Ziel;
        public bool Desktop = true, Startmenue = true, Reparieren;
        /// <summary>Ordner oder Webadresse mit den Teilen (/quelle=, ZWEITAKT_QUELLE). Leer = nicht gesetzt.</summary>
        public string Quelle = "";
        /// <summary>Ordner der Setup-EXE: liegen die Teile dort, wird nichts geladen.</summary>
        public string NebenSetup = "";
        /// <summary>Die Setup-EXE selbst; sie wird für Reparatur und Deinstallation mitkopiert.</summary>
        public string SetupDatei = "";
    }

    public sealed class Installation
    {
        public string Ordner, Version, Exe;
        public List<string> Dateien = new List<string>();
        public bool Desktop, Startmenue;
    }

    // ---------------------------------------------------------------- Einrichter

    public sealed class Einrichter
    {
        public const string Beleg = ".zweitakt.json", SetupName = "ZWEITAKT-Setup.exe", Unterordner = "ZweitaktHeimsheim";
        const string EndeNeu = ".zt-neu", EndeAlt = ".zt-alt", EndeWeg = ".zt-weg", LadeOrdner = ".laden", StandDatei = ".stand.json";
        const long Reserve = 150L * 1024 * 1024;

        readonly Manifest m; readonly ISystem sys; readonly Action<Fortschritt> melden;
        /// <summary>Pausen zwischen den Versuchen (Anzahl = Wiederholungen). Nur Tests ändern das.</summary>
        public int[] Pausen = { 1000, 3000, 7000, 15000 };
        /// <summary>So lange darf die Leitung schweigen, bevor neu verbunden wird.</summary>
        public int StilleMs = 30000;

        public Einrichter(Manifest manifest, ISystem system, Action<Fortschritt> fortschritt = null) { m = manifest; sys = system; melden = fortschritt ?? (_ => { }); }

        // ------------------------------------------------------------ Ordner

        public static string Voll(string p) { return Path.GetFullPath(Environment.ExpandEnvironmentVariables((p ?? "").Trim().Trim('"'))).TrimEnd('\\', '/'); }

        /// <summary>Fremde, volle Ordner fasst das Setup nie an: dann kommt das Spiel in einen eigenen Unterordner.</summary>
        public static string ZielBestimmen(string wunsch)
        {
            if (string.IsNullOrWhiteSpace(wunsch)) throw new SetupFehler(Grund.Ordner, "Es ist kein Ordner ausgewählt.", "Wähle einen Ordner, in den das Spiel soll.");
            string z;
            try { z = Voll(wunsch); }
            catch (Exception e) { throw new SetupFehler(Grund.Ordner, "Dieser Ordnername geht nicht.", "Wähle einen anderen Ordner, zum Beispiel über \u201eÄndern\u201c.", e); }
            if (string.IsNullOrEmpty(z) || Path.GetPathRoot(z + Path.DirectorySeparatorChar).TrimEnd('\\', '/') == z) z = Path.Combine(z + Path.DirectorySeparatorChar, Unterordner);
            else if (Directory.Exists(z) && !File.Exists(Path.Combine(z, Beleg)) && Directory.EnumerateFileSystemEntries(z).Any()) z = Path.Combine(z, Unterordner);
            return z;
        }

        public static Installation Finden(string ordner)
        {
            try
            {
                if (string.IsNullOrEmpty(ordner)) return null;
                var p = Path.Combine(ordner, Beleg);
                if (!File.Exists(p)) return null;
                var o = Json.Lesen(File.ReadAllText(p, Encoding.UTF8)) as Dictionary<string, object>;
                var i = new Installation { Ordner = ordner, Version = o.Hole("version", "0.0.0"), Exe = Manifest.Sicher(o.Hole("exe", "ZweitaktHeimsheim.exe")), Desktop = o.Hole("desktop", false), Startmenue = o.Hole("startmenue", false) };
                foreach (var d in o.Hole("dateien", new List<object>()).OfType<string>()) i.Dateien.Add(Manifest.Sicher(d));
                return i;
            }
            catch (Exception) { return null; }
        }

        /// <summary>Kleiner 0: installiert ist älter als dieses Setup.</summary>
        public static int Vergleich(string a, string b)
        {
            Version x, y;
            if (!Version.TryParse(a, out x)) x = new Version(0, 0);
            if (!Version.TryParse(b, out y)) y = new Version(0, 0);
            return x.CompareTo(y);
        }

        static string Neben(string ziel, string ende) { return ziel + ende; }

        /// <summary>Räumt Reste eines Abbruchs auf und stellt nach einem Absturz mitten im Tausch das alte Spiel wieder her.</summary>
        public void Heilen(string ziel)
        {
            var alt = Neben(ziel, EndeAlt);
            if (Directory.Exists(alt))
            {
                if (!Directory.Exists(ziel)) { Verschieben(alt, ziel); sys.Protokoll("Altes Spiel nach Abbruch wiederhergestellt"); }
                else Loeschen(alt);
            }
            Loeschen(Neben(ziel, EndeWeg));
        }

        /// <summary>Verwirft angefangene Downloads zu diesem Ziel.</summary>
        public void Verwerfen(string wunsch) { Loeschen(Neben(ZielBestimmen(wunsch), EndeNeu)); }

        // ------------------------------------------------------------ Installieren

        sealed class Stand { public readonly HashSet<int> Fertig = new HashSet<int>(); public string Kennung; }

        readonly object schloss = new object();
        long geladen, ladeGesamt, entpackt, entpackGesamt;
        int teilNr, teileAnzahl;
        bool ausOrdner;
        Phase phase;
        readonly Queue<KeyValuePair<double, long>> messung = new Queue<KeyValuePair<double, long>>();
        readonly Stopwatch uhr = Stopwatch.StartNew();
        double zuletzt = -1, tempo;

        public async Task<Installation> Installieren(Auftrag a, CancellationToken ct)
        {
            Melde(Phase.Pruefen, 0, "Alles wird geprüft");
            if (m.Leer || m.Dateien.Count == 0) throw new SetupFehler(Grund.KeinPaket, "In diesem Setup steckt noch kein Spiel.", "Lade das Setup neu herunter. Adresse: " + m.Seite);
            var ziel = ZielBestimmen(a.Ziel); var arbeit = Neben(ziel, EndeNeu); var laden = Path.Combine(arbeit, LadeOrdner);
            try
            {
                NichtLaufend(ziel);
                Heilen(ziel);
                var bisher = Finden(ziel);
                var noetig = new SortedSet<int>(Enumerable.Range(0, m.Teile.Count)); var kaputt = new HashSet<string>(StringComparer.Ordinal);
                bool nurKaputtes = a.Reparieren && bisher != null && Vergleich(bisher.Version, m.Version) == 0;
                if (nurKaputtes)
                {
                    await Task.Run(() => { foreach (var d in Kaputte(ziel, ct)) { kaputt.Add(d.Pfad); } }, ct).ConfigureAwait(false);
                    noetig = new SortedSet<int>(m.Dateien.Where(d => kaputt.Contains(d.Pfad)).SelectMany(d => d.Stuecke).Select(s => s.Teil));
                    sys.Protokoll("Reparatur: " + kaputt.Count + " Dateien fehlen oder sind beschädigt");
                }
                var stand = StandLesen(arbeit, nurKaputtes);
                if (nurKaputtes && stand.Fertig.Count == 0) { Loeschen(arbeit); }
                Directory.CreateDirectory(laden); StandSchreiben(arbeit, stand);

                var offen = noetig.Where(i => !stand.Fertig.Contains(i)).ToList();
                var orte = offen.ToDictionary(i => i, i => Oertlich(a, m.Teile[i]));
                lock (schloss)
                {
                    teileAnzahl = noetig.Count; teilNr = noetig.Count - offen.Count + 1; ausOrdner = offen.Count > 0 && orte.Values.All(o => o != null);
                    ladeGesamt = noetig.Sum(i => m.Teile[i].Groesse); geladen = noetig.Where(i => stand.Fertig.Contains(i)).Sum(i => m.Teile[i].Groesse);
                    entpackGesamt = noetig.Sum(i => EntpacktIn(i)); entpackt = noetig.Where(i => stand.Fertig.Contains(i)).Sum(i => EntpacktIn(i));
                }
                long nochLaden = offen.Where(i => orte[i] == null).Sum(i => m.Teile[i].Groesse - Liegt(Path.Combine(laden, m.Teile[i].Name + ".teil"))); long nochPacken = offen.Sum(i => EntpacktIn(i));
                long frei = sys.FreierPlatz(ziel); long brauche = nochLaden + nochPacken + (offen.Count > 0 ? Reserve : 0);
                if (frei >= 0 && frei < brauche) throw KeinPlatz(ziel, brauche, frei);

                using (var gemeinsam = CancellationTokenSource.CreateLinkedTokenSource(ct))
                using (var netz = NeuerClient())
                {
                    var bereit = offen.ToDictionary(i => i, i => new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously));
                    foreach (var b in bereit.Values) { var egal = b.Task.ContinueWith(t => t.Exception, TaskContinuationOptions.OnlyOnFaulted); }
                    Exception erster = null;
                    Action<Exception> scheitert = e => { if (Interlocked.CompareExchange(ref erster, e, null) == null) gemeinsam.Cancel(); foreach (var b in bereit.Values) b.TrySetCanceled(); };
                    var lader = Task.Run(async () =>
                    {
                        try
                        {
                            foreach (var i in offen)
                            {
                                lock (schloss) teilNr = noetig.ToList().IndexOf(i) + 1;
                                bereit[i].TrySetResult(await Bereitstellen(a, netz, m.Teile[i], orte[i], laden, gemeinsam.Token).ConfigureAwait(false));
                            }
                        }
                        catch (Exception e) { scheitert(e); }
                    });
                    var packer = Task.Run(async () =>
                    {
                        try
                        {
                            foreach (var i in offen)
                            {
                                var zip = await bereit[i].Task.ConfigureAwait(false);
                                if (lader.IsCompleted) phase = Phase.Entpacken;
                                Entpacken(i, zip, arbeit, nurKaputtes ? kaputt : null, gemeinsam.Token);
                                stand.Fertig.Add(i); StandSchreiben(arbeit, stand);
                                if (zip.StartsWith(laden, StringComparison.OrdinalIgnoreCase)) try { File.Delete(zip); } catch (IOException) { }
                            }
                        }
                        catch (Exception e) { scheitert(e); }
                    });
                    phase = ausOrdner ? Phase.Entpacken : Phase.Laden;
                    await Task.WhenAll(lader, packer).ConfigureAwait(false);
                    if (erster != null)
                    {
                        if (ct.IsCancellationRequested) throw new OperationCanceledException(ct);
                        System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(erster).Throw();
                    }
                }
                ct.ThrowIfCancellationRequested();

                // Ab hier wird nicht mehr abgebrochen: umbenennen dauert nur einen Augenblick.
                Melde(Phase.Einrichten, .985, "Das Spiel wird eingerichtet");
                Pruefe(arbeit, nurKaputtes ? kaputt : null);
                NichtLaufend(ziel);
                Loeschen(laden); File.Delete(Path.Combine(arbeit, StandDatei));
                if (nurKaputtes) Einzeln(arbeit, ziel);
                else
                {
                    BelegSchreiben(arbeit, a); SetupMitnehmen(a, arbeit);
                    Tauschen(ziel, arbeit, bisher);
                }
                BelegSchreiben(ziel, a); if (nurKaputtes) SetupMitnehmen(a, ziel);
            }
            catch (IOException e) when (PlatzWeg(e)) { throw KeinPlatz(ziel, 0, 0, e); }
            catch (UnauthorizedAccessException e) { throw new SetupFehler(Grund.KeinZugriff, "In diesen Ordner darf das Setup nicht schreiben.", "Wähle einen anderen Ordner. Der vorgeschlagene Ordner klappt immer und braucht kein Administrator-Passwort.", e); }
            catch (IOException e) { throw new SetupFehler(Grund.KeinZugriff, "Eine Datei ließ sich nicht schreiben.", "Schließe andere Programme, die den Ordner benutzen, und klicke auf \u201eNochmal\u201c. Meldung: " + e.Message, e); }

            sys.Eintragen(new Eintrag { Ordner = ziel, Version = m.Version, Exe = Path.Combine(ziel, Lokal(m.Exe)), Name = m.Name, Setup = Path.Combine(ziel, SetupName), Groesse = m.Entpackt, Desktop = a.Desktop, Startmenue = a.Startmenue });
            Melde(Phase.Fertig, 1, "Fertig");
            return Finden(ziel);
        }

        static string Lokal(string pfad) { return pfad.Replace('/', Path.DirectorySeparatorChar); }
        static long Liegt(string p) { var f = new FileInfo(p); return f.Exists ? f.Length : 0; }
        long EntpacktIn(int teil) { return m.Dateien.SelectMany(d => d.Stuecke).Where(s => s.Teil == teil).Sum(s => s.Groesse); }

        void NichtLaufend(string ziel)
        {
            var p = sys.LaufendesProgramm(ziel);
            if (p != null) throw new SetupFehler(Grund.SpielLaeuft, "Das Spiel läuft noch.", "Speichere, beende das Spiel und klicke dann auf \u201eNochmal\u201c. (" + p + ")");
        }

        SetupFehler KeinPlatz(string ziel, long brauche, long frei, Exception e = null)
        {
            var lw = Path.GetPathRoot(ziel); var text = brauche > 0 ? "Es fehlen noch " + Groesse(brauche - frei) + "." : "Beim Schreiben war die Festplatte voll.";
            return new SetupFehler(Grund.KeinPlatz, "Auf dem Laufwerk " + lw + " ist zu wenig Platz.", text + " Räume etwas auf oder wähle ein anderes Laufwerk.", e);
        }
        static bool PlatzWeg(IOException e) { int c = e.HResult & 0xFFFF; return c == 112 || c == 39 || (Path.DirectorySeparatorChar == '/' && c == 28); }

        public static string Groesse(long b)
        {
            var de = System.Globalization.CultureInfo.GetCultureInfo("de-DE");
            if (b >= 1000L * 1000 * 1000) return (b / 1e9).ToString("0.0", de) + " GB";
            if (b >= 1000 * 1000) return (b / 1e6).ToString("0", de) + " MB";
            return Math.Max(1, b / 1000).ToString("0", de) + " KB";
        }

        // ------------------------------------------------------------ Quellen

        static bool IstWeb(string q) { return q != null && (q.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || q.StartsWith("https://", StringComparison.OrdinalIgnoreCase)); }

        /// <summary>Liegt der Teil in der eigenen Quelle oder neben dem Setup? Nur die Größe wird hier geprüft, die Prüfsumme folgt vor dem Entpacken.</summary>
        string Oertlich(Auftrag a, Teil t)
        {
            foreach (var o in new[] { IstWeb(a.Quelle) ? "" : a.Quelle, a.NebenSetup })
            {
                if (string.IsNullOrWhiteSpace(o)) continue;
                try { var p = Path.Combine(Voll(o), t.Name); if (Liegt(p) == t.Groesse) return p; } catch (Exception e) { sys.Protokoll("Quelle " + o + ": " + e.Message); }
            }
            return null;
        }

        public string Adresse(Auftrag a, Teil t)
        {
            if (IstWeb(a.Quelle)) return a.Quelle.TrimEnd('/') + "/" + Uri.EscapeDataString(t.Name);
            if (!string.IsNullOrEmpty(t.Url)) return IstWeb(t.Url) ? t.Url : m.Basis.TrimEnd('/') + "/" + t.Url;
            return m.Basis.TrimEnd('/') + "/" + Uri.EscapeDataString(t.Name);
        }

        string Handweg { get { return " Klappt es gar nicht: Lade alle Teile von Hand und lege sie neben dieses Setup, dann installiert es ohne Internet. Adresse: " + (string.IsNullOrEmpty(m.Seite) ? m.Basis : m.Seite); } }

        async Task<string> Bereitstellen(Auftrag a, HttpClient netz, Teil t, string ort, string laden, CancellationToken ct)
        {
            if (ort != null)
            {
                var h = Sha(ort, ct, n => Geladen(n)); if (h == t.Sha256) { sys.Protokoll(t.Name + ": liegt bereit, Prüfsumme stimmt"); return ort; }
                Geladen(-t.Groesse); sys.Protokoll(t.Name + ": örtliche Datei ist beschädigt (" + h + "), lade neu");
                lock (schloss) ausOrdner = false; phase = Phase.Laden;
            }
            var ziel = Path.Combine(laden, t.Name); var teil = ziel + ".teil"; var url = Adresse(a, t);
            for (int runde = 0; ; runde++)
            {
                var h = await Laden(netz, url, teil, t, ct).ConfigureAwait(false);
                if (h == t.Sha256) { if (File.Exists(ziel)) File.Delete(ziel); File.Move(teil, ziel); sys.Protokoll(t.Name + ": geladen, Prüfsumme stimmt"); return ziel; }
                sys.Protokoll(t.Name + ": Prüfsumme falsch (" + h + ")"); File.Delete(teil); Geladen(-t.Groesse);
                if (runde >= 1) throw new SetupFehler(Grund.Beschaedigt, "Der Download ist zweimal beschädigt angekommen.", "Das liegt meist am Netz oder am Virenschutz. Warte kurz und klicke auf \u201eNochmal\u201c." + Handweg);
            }
        }

        static HttpClient NeuerClient()
        {
            try { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288; } catch (NotSupportedException) { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; }
            var c = new HttpClient { Timeout = Timeout.InfiniteTimeSpan };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("ZWEITAKT-Setup/1.0");
            return c;
        }

        /// <summary>Lädt mit Fortsetzen und Wiederholen, liefert die Prüfsumme der ganzen Datei.</summary>
        async Task<string> Laden(HttpClient netz, string url, string datei, Teil t, CancellationToken ct)
        {
            int versuch = 0; Exception letzter = null;
            if (Liegt(datei) > t.Groesse) File.Delete(datei);
            while (true)
            {
                ct.ThrowIfCancellationRequested();
                long start = Liegt(datei), da = start;
                using (var sha = SHA256.Create())
                {
                    var puffer = new byte[256 * 1024];
                    if (start > 0) using (var f = File.OpenRead(datei)) { int n; while ((n = f.Read(puffer, 0, puffer.Length)) > 0) { ct.ThrowIfCancellationRequested(); sha.TransformBlock(puffer, 0, n, null, 0); } }
                    Geladen(start);
                    try
                    {
                        if (start < t.Groesse)
                            using (var stille = CancellationTokenSource.CreateLinkedTokenSource(ct))
                            {
                                stille.CancelAfter(StilleMs);
                                var anfrage = new HttpRequestMessage(HttpMethod.Get, url);
                                if (start > 0) anfrage.Headers.Range = new System.Net.Http.Headers.RangeHeaderValue(start, null);
                                using (var antwort = await netz.SendAsync(anfrage, HttpCompletionOption.ResponseHeadersRead, stille.Token).ConfigureAwait(false))
                                {
                                    if (antwort.StatusCode == HttpStatusCode.NotFound || antwort.StatusCode == HttpStatusCode.Gone)
                                        throw new SetupFehler(Grund.NichtGefunden, "Das Spielpaket liegt nicht mehr an der bekannten Stelle.", "Wahrscheinlich gibt es eine neuere Version. Lade das Setup neu herunter. Adresse: " + m.Seite);
                                    if (antwort.StatusCode == HttpStatusCode.RequestedRangeNotSatisfiable) { File.Delete(datei); throw new IOException("Server kann nicht fortsetzen"); }
                                    antwort.EnsureSuccessStatusCode();
                                    bool neu = start > 0 && antwort.StatusCode != HttpStatusCode.PartialContent;
                                    if (neu) { sys.Protokoll(t.Name + ": Server setzt nicht fort, beginne von vorn"); Geladen(-start); da = 0; }
                                    // Schließen der Antwort weckt auch einen hängenden Lesevorgang (unter .NET Framework beachtet ReadAsync das Zeichen nicht).
                                    using (stille.Token.Register(() => { try { antwort.Dispose(); } catch (Exception) { } }))
                                    using (var strom = await antwort.Content.ReadAsStreamAsync().ConfigureAwait(false))
                                    using (var f = new FileStream(datei, neu ? FileMode.Create : FileMode.Append, FileAccess.Write, FileShare.Read, 1 << 20))
                                    {
                                        var h = neu ? SHA256.Create() : sha;
                                        try
                                        {
                                            int n;
                                            while ((n = await strom.ReadAsync(puffer, 0, puffer.Length, stille.Token).ConfigureAwait(false)) > 0)
                                            {
                                                stille.CancelAfter(StilleMs);
                                                if (da + n > t.Groesse) throw new IOException("Server schickt zu viel");
                                                f.Write(puffer, 0, n); h.TransformBlock(puffer, 0, n, null, 0); da += n; Geladen(n);
                                            }
                                            if (da == t.Groesse) { f.Flush(true); h.TransformFinalBlock(puffer, 0, 0); return Manifest.Hex(h.Hash); }
                                        }
                                        finally { if (neu) h.Dispose(); }
                                    }
                                }
                                throw new IOException("Verbindung endete zu früh");
                            }
                        sha.TransformFinalBlock(puffer, 0, 0); return Manifest.Hex(sha.Hash);
                    }
                    catch (Exception) when (ct.IsCancellationRequested) { throw new OperationCanceledException(ct); }
                    catch (SetupFehler) { throw; }
                    catch (IOException e) when (PlatzWeg(e)) { throw; }
                    catch (UnauthorizedAccessException) { throw; }
                    catch (Exception e) { letzter = e; }
                }
                long jetzt = Liegt(datei); Geladen(-da);
                if (jetzt - start > 4 * 1024 * 1024) versuch = 0;       // es ging voran: der Zähler beginnt neu
                sys.Protokoll(t.Name + ": Versuch " + (versuch + 1) + " bei " + jetzt + " Byte gescheitert: " + letzter.Message);
                if (versuch >= Pausen.Length)
                    throw new SetupFehler(Grund.KeinNetz, "Die Verbindung zum Server klappt gerade nicht.", "Prüfe dein Internet und klicke auf \u201eNochmal\u201c. Es geht dann dort weiter, wo es aufgehört hat." + Handweg, letzter);
                Melde(Phase.Laden, -1, "Verbindung unterbrochen, neuer Versuch " + (versuch + 1) + " von " + Pausen.Length);
                await Task.Delay(Pausen[versuch++], ct).ConfigureAwait(false);
            }
        }

        static string Sha(string datei, CancellationToken ct, Action<int> weiter = null)
        {
            using (var h = SHA256.Create())
            using (var f = new FileStream(datei, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
            {
                var p = new byte[1 << 20]; int n;
                while ((n = f.Read(p, 0, p.Length)) > 0) { ct.ThrowIfCancellationRequested(); h.TransformBlock(p, 0, n, null, 0); if (weiter != null) weiter(n); }
                h.TransformFinalBlock(p, 0, 0); return Manifest.Hex(h.Hash);
            }
        }

        // ------------------------------------------------------------ Entpacken

        void Entpacken(int nr, string zip, string arbeit, HashSet<string> nur, CancellationToken ct)
        {
            var plan = new Dictionary<string, KeyValuePair<Datei, Stueck>>(StringComparer.Ordinal);
            foreach (var d in m.Dateien) foreach (var s in d.Stuecke) if (s.Teil == nr) plan[s.Name] = new KeyValuePair<Datei, Stueck>(d, s);
            var puffer = new byte[1 << 20];
            try
            {
                using (var f = new FileStream(zip, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
                using (var z = new ZipArchive(f, ZipArchiveMode.Read))
                    foreach (var e in z.Entries)
                    {
                        KeyValuePair<Datei, Stueck> p; var name = e.FullName.Replace('\\', '/');
                        if (name.EndsWith("/") || !plan.TryGetValue(name, out p)) continue;
                        plan.Remove(name);
                        if (nur != null && !nur.Contains(p.Key.Pfad)) { Entpackt(p.Value.Groesse); continue; }
                        var ziel = Path.Combine(arbeit, Lokal(p.Key.Pfad)); Directory.CreateDirectory(Path.GetDirectoryName(ziel));
                        using (var sha = SHA256.Create())
                        using (var ein = e.Open())
                        using (var aus = new FileStream(ziel, FileMode.OpenOrCreate, FileAccess.Write, FileShare.None, 1 << 20))
                        {
                            aus.Position = p.Value.Ab; long da = 0; int n;
                            while ((n = ein.Read(puffer, 0, puffer.Length)) > 0)
                            {
                                ct.ThrowIfCancellationRequested(); da += n; if (da > p.Value.Groesse) break;
                                aus.Write(puffer, 0, n); sha.TransformBlock(puffer, 0, n, null, 0); Entpackt(n);
                            }
                            sha.TransformFinalBlock(puffer, 0, 0);
                            if (da != p.Value.Groesse || Manifest.Hex(sha.Hash) != p.Value.Sha256) throw new InvalidDataException(name);
                            if (p.Key.Stuecke.Count == 1 && aus.Length > da) aus.SetLength(da);
                        }
                    }
                if (plan.Count > 0) throw new InvalidDataException("fehlt: " + plan.Keys.First());
            }
            catch (InvalidDataException e) { throw new SetupFehler(Grund.Beschaedigt, "Beim Entpacken stimmt etwas nicht.", "Klicke auf \u201eNochmal\u201c. Kommt der Fehler wieder, prüfe die Festplatte. (" + e.Message + ")", e); }
        }

        void Pruefe(string ordner, HashSet<string> nur)
        {
            foreach (var d in m.Dateien)
                if ((nur == null || nur.Contains(d.Pfad)) && Liegt(Path.Combine(ordner, Lokal(d.Pfad))) != d.Groesse)
                { File.Delete(Path.Combine(ordner, StandDatei)); throw new SetupFehler(Grund.Beschaedigt, "Eine Spieldatei fehlt: " + d.Pfad, "Klicke auf \u201eNochmal\u201c. Hilft das nicht, schau in deinem Virenschutz nach, ob er die Datei gesperrt hat."); }
        }

        /// <summary>Dateien, die fehlen oder nicht zur Prüfsumme passen.</summary>
        public List<Datei> Kaputte(string ordner, CancellationToken ct)
        {
            var aus = new List<Datei>(); long gesamt = Math.Max(1, m.Entpackt), fertig = 0; var puffer = new byte[1 << 20];
            foreach (var d in m.Dateien)
            {
                var p = Path.Combine(ordner, Lokal(d.Pfad)); bool gut = Liegt(p) == d.Groesse;
                if (gut)
                    using (var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
                        foreach (var s in d.Stuecke)
                            using (var h = SHA256.Create())
                            {
                                long rest = s.Groesse;
                                while (rest > 0)
                                {
                                    ct.ThrowIfCancellationRequested(); int n = f.Read(puffer, 0, (int)Math.Min(rest, puffer.Length)); if (n <= 0) break;
                                    h.TransformBlock(puffer, 0, n, null, 0); rest -= n; fertig += n; Melde(Phase.Pruefen, .10 * fertig / gesamt, "Vorhandene Dateien werden geprüft", true);
                                }
                                h.TransformFinalBlock(puffer, 0, 0); if (rest > 0 || Manifest.Hex(h.Hash) != s.Sha256) gut = false;
                            }
                else fertig += d.Groesse;
                if (!gut) aus.Add(d);
            }
            return aus;
        }

        // ------------------------------------------------------------ Tauschen

        void Tauschen(string ziel, string arbeit, Installation bisher)
        {
            var alt = Neben(ziel, EndeAlt); bool gabEs = Directory.Exists(ziel);
            Directory.CreateDirectory(Path.GetDirectoryName(ziel));
            if (gabEs) Verschieben(ziel, alt);
            try { Verschieben(arbeit, ziel); }
            catch (Exception) { if (gabEs && !Directory.Exists(ziel)) Verschieben(alt, ziel); throw; }
            if (!gabEs) return;
            // Eigene Dateien des Spielers im Spielordner (zum Beispiel Bildschirmfotos) ziehen mit um.
            var bekannt = new HashSet<string>((bisher != null ? bisher.Dateien : new List<string>()).Concat(new[] { Beleg, SetupName }), StringComparer.OrdinalIgnoreCase);
            foreach (var f in Directory.EnumerateFiles(alt, "*", SearchOption.AllDirectories).ToList())
            {
                var rel = f.Substring(alt.Length + 1).Replace('\\', '/'); var neu = Path.Combine(ziel, Lokal(rel));
                if (bekannt.Contains(rel) || File.Exists(neu)) continue;
                try { Directory.CreateDirectory(Path.GetDirectoryName(neu)); File.Move(f, neu); } catch (Exception e) { sys.Protokoll("Eigene Datei blieb zurück: " + rel + " " + e.Message); return; }
            }
            Loeschen(alt);
        }

        void Einzeln(string arbeit, string ziel)
        {
            foreach (var f in Directory.EnumerateFiles(arbeit, "*", SearchOption.AllDirectories).ToList())
            {
                var neu = Path.Combine(ziel, f.Substring(arbeit.Length + 1)); Directory.CreateDirectory(Path.GetDirectoryName(neu));
                Mehrmals(() => { if (File.Exists(neu)) { File.SetAttributes(neu, FileAttributes.Normal); File.Delete(neu); } File.Move(f, neu); });
            }
            Loeschen(arbeit);
        }

        void BelegSchreiben(string ordner, Auftrag a)
        {
            var p = Path.Combine(ordner, Beleg); if (File.Exists(p)) File.SetAttributes(p, FileAttributes.Normal);
            File.WriteAllText(p, Json.Schreiben(new Dictionary<string, object> {
                { "name", m.Name }, { "version", m.Version }, { "exe", m.Exe }, { "desktop", a.Desktop }, { "startmenue", a.Startmenue }, { "dateien", m.Dateien.Select(d => d.Pfad).ToList() } }), new UTF8Encoding(false));
            try { File.SetAttributes(p, FileAttributes.Hidden); } catch (Exception) { }
        }

        void SetupMitnehmen(Auftrag a, string ordner)
        {
            if (string.IsNullOrEmpty(a.SetupDatei) || !File.Exists(a.SetupDatei)) return;
            var z = Path.Combine(ordner, SetupName); if (string.Equals(Path.GetFullPath(a.SetupDatei), Path.GetFullPath(z), StringComparison.OrdinalIgnoreCase)) return;
            try { File.Copy(a.SetupDatei, z, true); } catch (Exception e) { sys.Protokoll("Setup nicht kopiert: " + e.Message); }
        }

        /// <summary>Virenscanner halten frische Dateien gern kurz fest: mehrmals versuchen.</summary>
        static void Mehrmals(Action tun)
        {
            for (int i = 0; ; i++)
                try { tun(); return; }
                catch (Exception e) when (i < 12 && (e is IOException || e is UnauthorizedAccessException)) { Thread.Sleep(80 + 60 * i); }
        }
        static void Verschieben(string von, string nach) { Mehrmals(() => Directory.Move(von, nach)); }
        void Loeschen(string ordner)
        {
            if (!Directory.Exists(ordner)) return;
            try { Mehrmals(() => { if (Directory.Exists(ordner)) { foreach (var f in Directory.EnumerateFiles(ordner, "*", SearchOption.AllDirectories)) File.SetAttributes(f, FileAttributes.Normal); Directory.Delete(ordner, true); } }); }
            catch (Exception e) { sys.Protokoll("Nicht gelöscht: " + ordner + " " + e.Message); }
        }

        // ------------------------------------------------------------ Merkzettel für das Fortsetzen

        Stand StandLesen(string arbeit, bool reparatur)
        {
            var s = new Stand { Kennung = m.Kennung + (reparatur ? "-reparatur" : "") };
            try
            {
                var p = Path.Combine(arbeit, StandDatei);
                if (File.Exists(p))
                {
                    var o = Json.Lesen(File.ReadAllText(p, Encoding.UTF8)) as Dictionary<string, object>;
                    if (o.Hole("kennung", "") == s.Kennung) { foreach (var i in o.Hole("fertig", new List<object>()).OfType<double>()) if (i >= 0 && i < m.Teile.Count) s.Fertig.Add((int)i); return s; }
                }
            }
            catch (Exception e) { sys.Protokoll("Merkzettel unlesbar: " + e.Message); s.Fertig.Clear(); }
            Loeschen(arbeit); return s;
        }
        void StandSchreiben(string arbeit, Stand s)
        {
            var p = Path.Combine(arbeit, StandDatei); File.WriteAllText(p + ".neu", Json.Schreiben(new Dictionary<string, object> { { "kennung", s.Kennung }, { "fertig", s.Fertig.Select(i => (object)i).ToList() } }), new UTF8Encoding(false));
            if (File.Exists(p)) File.Delete(p); File.Move(p + ".neu", p);
        }

        // ------------------------------------------------------------ Deinstallieren

        public string SpielstandOrdner { get { return string.IsNullOrWhiteSpace(m.Spielstand) ? null : Path.Combine(sys.AppDaten, "Godot", "app_userdata", Manifest.Sicher(m.Spielstand)); } }

        /// <summary>Entfernt nur, was das Setup selbst angelegt hat. Spielstände nur, wenn es ausdrücklich gewünscht ist.</summary>
        public void Deinstallieren(string ordner, bool spielstaende)
        {
            var i = Finden(ordner); if (i == null) throw new SetupFehler(Grund.KeineInstallation, "Hier ist kein ZWEITAKT installiert.", "Es gibt nichts zu entfernen.");
            NichtLaufend(ordner); Melde(Phase.Pruefen, .05, "Das Spiel wird entfernt");
            var weg = Neben(ordner, EndeWeg); Loeschen(weg);
            var liste = i.Dateien.Concat(new[] { Beleg, SetupName }).ToList(); var bekannt = new HashSet<string>(liste, StringComparer.OrdinalIgnoreCase);
            bool fremdes = Directory.EnumerateFiles(ordner, "*", SearchOption.AllDirectories).Any(f => !bekannt.Contains(f.Substring(ordner.Length + 1).Replace('\\', '/')));
            try
            {
                if (!fremdes) { Verschieben(ordner, weg); sys.Austragen(); Melde(Phase.Entpacken, .5, "Dateien werden gelöscht"); Loeschen(weg); }
                else
                {
                    int k = 0;
                    foreach (var d in liste)
                    {
                        var p = Path.Combine(ordner, Lokal(d));
                        if (File.Exists(p)) Mehrmals(() => { File.SetAttributes(p, FileAttributes.Normal); File.Delete(p); });
                        Melde(Phase.Entpacken, .1 + .8 * ++k / liste.Count, "Dateien werden gelöscht", true);
                    }
                    foreach (var o in Directory.EnumerateDirectories(ordner, "*", SearchOption.AllDirectories).OrderByDescending(x => x.Length).ToList()) if (!Directory.EnumerateFileSystemEntries(o).Any()) Directory.Delete(o);
                    sys.Austragen(); sys.Protokoll("Eigene Dateien im Spielordner bleiben liegen: " + ordner);
                }
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { throw new SetupFehler(Grund.KeinZugriff, "Der Spielordner ist gerade in Benutzung.", "Schließe das Spiel und alle Fenster, die den Ordner zeigen. Klicke dann auf \u201eNochmal\u201c.", e); }
            Loeschen(Neben(ordner, EndeNeu)); Loeschen(Neben(ordner, EndeAlt));
            if (spielstaende && SpielstandOrdner != null) { Loeschen(SpielstandOrdner); sys.Protokoll("Spielstände gelöscht"); }
            Melde(Phase.Fertig, 1, "Entfernt");
        }

        // ------------------------------------------------------------ Fortschritt

        void Geladen(long n) { lock (schloss) { geladen += n; } Melde(phase, -1, null, true); }
        void Entpackt(long n) { lock (schloss) { entpackt += n; } Melde(phase, -1, null, true); }

        void Melde(Phase p, double anteil, string text, bool sparsam = false)
        {
            Fortschritt f;
            lock (schloss)
            {
                double t = uhr.Elapsed.TotalSeconds; if (sparsam && t - zuletzt < .08) return;
                zuletzt = t; phase = p;
                if (messung.Count == 0 || geladen < messung.Last().Value) messung.Clear();
                messung.Enqueue(new KeyValuePair<double, long>(t, geladen)); while (messung.Count > 2 && t - messung.Peek().Key > 6) messung.Dequeue();
                double dt = t - messung.Peek().Key; if (dt > .4) tempo = (geladen - messung.Peek().Value) / dt;
                double gl = ausOrdner ? .25 : .82, x = anteil;
                if (x < 0) x = ladeGesamt == 0 ? 0 : .98 * (gl * geladen / ladeGesamt + (1 - gl) * entpackt / Math.Max(1, entpackGesamt));
                f = new Fortschritt { Phase = p, Anteil = Math.Max(0, Math.Min(1, x)), Geladen = geladen, Gesamt = ladeGesamt, Tempo = ausOrdner ? 0 : tempo, Teil = Math.Min(teilNr, Math.Max(1, teileAnzahl)), Teile = teileAnzahl, AusOrdner = ausOrdner };
                if (!ausOrdner && tempo > 1000 && p == Phase.Laden && dt > 1.5) f.Rest = TimeSpan.FromSeconds((ladeGesamt - geladen) / tempo);
                f.Text = text ?? (p == Phase.Laden ? "Das Spiel wird geladen" : p == Phase.Entpacken ? "Das Spiel wird entpackt" : p == Phase.Pruefen ? "Alles wird geprüft" : "Das Spiel wird eingerichtet");
            }
            melden(f);
        }
    }
}
