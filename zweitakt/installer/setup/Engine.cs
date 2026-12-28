// ZWEITAKT-Launcher: die eigentliche Arbeit, ganz ohne Oberfläche und ohne Windows-Aufrufe (die stecken hinter ISystem).
//
// So liegt alles auf der Platte:
//   <Ziel>/ZWEITAKT-Launcher.exe    der Launcher selbst
//   <Ziel>/.zweitakt.json           Beleg: dieser Ordner gehört uns
//   <Ziel>/spiel/                   das Spiel, dazu .fassung.json (Version) und .verzeichnis.gz (Liste der Stücke)
//   <Ziel>/spiel.neu/, .laden.*     ein angefangener Download. Erst wenn alles da und geprüft ist, wird umbenannt. Bis dahin bleibt das alte Spiel spielbar
//
// Ein Update nimmt jedes Stück, das es im alten Spiel schon gibt, von der Platte und lädt nur den Rest. Jedes Stück wird gegen seine Prüfsumme geprüft, bevor es geschrieben wird.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    // ---------------------------------------------------------------- Meldungen

    public enum Phase { Pruefen, Laden, Einrichten, Fertig }

    /// <summary>Stand für die Anzeige.</summary>
    public sealed class Fortschritt
    {
        public Phase Phase;
        public double Anteil, Tempo;            // Tempo in Byte je Sekunde
        public long Geladen, Gesamt;
        public TimeSpan? Rest;
        public bool AusOrdner, Wartet;          // Wartet = keine Verbindung, es geht von allein weiter
        public string Text = "";
    }

    public enum Grund { Allgemein, KeinPaket, KeinNetz, NichtGefunden, Beschaedigt, KeinPlatz, KeinZugriff, SpielLaeuft, KeineInstallation, Ordner, LauncherZuAlt }

    /// <summary>Fehler mit klarer Meldung und dem, was jetzt zu tun ist.</summary>
    public sealed class SetupFehler : Exception
    {
        public Grund Grund { get; private set; }
        public string Rat { get; private set; }
        /// <summary>Bei Netzfehlern: was genau los ist.</summary>
        public Diagnose Diagnose;
        public SetupFehler(Grund grund, string meldung, string rat, Exception innen = null) : base(meldung, innen) { Grund = grund; Rat = rat; }
    }

    // ---------------------------------------------------------------- alles, was Windows braucht

    public sealed class Eintrag
    {
        public string Ordner, Version, Name, Launcher;
        public long Groesse;
        public bool Desktop, Startmenue;
    }

    /// <summary>Ein Ort, an dem ein Spiel liegen könnte. Tief = auch in den Ordnern darin nachsehen.</summary>
    public sealed class Fundort { public string Ordner, Woher; public bool Tief; public Fundort(string ordner, string woher, bool tief = false) { Ordner = ordner; Woher = woher; Tief = tief; } }

    public interface ISystem
    {
        /// <summary>Alle Orte, an denen Windows etwas über ein ZWEITAKT weiß oder an denen es üblicherweise liegt. Die sichersten zuerst.</summary>
        IEnumerable<Fundort> Fundorte();
        /// <summary>Version, die in einer EXE steht ("0.1.1.0"), oder "".</summary>
        string DateiVersion(string datei);
        /// <summary>Läuft gerade ein Programm mit diesem Dateinamen? Billig, darf oft gefragt werden.</summary>
        bool Laeuft(string exe);
        /// <summary>Darf der Launcher in diesem Ordner schreiben?</summary>
        bool Beschreibbar(string ordner);
        /// <summary>Dorthin darf der Launcher immer schreiben.</summary>
        string StandardOrdner { get; }
        long FreierPlatz(string pfad);
        long GesamtPlatz(string pfad);
        string ProtokollDatei { get; }
        /// <summary>Läuft ein Programm aus diesem Ordner? Name oder null.</summary>
        string LaufendesProgramm(string ordner);
        void Eintragen(Eintrag e);
        void Austragen();
        /// <summary>Ordner der eingetragenen Installation oder null.</summary>
        string EingetragenerOrdner();
        /// <summary>%APPDATA%</summary>
        string AppDaten { get; }
        void Protokoll(string text);
        /// <summary>Grafikkarten mit Treiber und Speicher, Arbeitsspeicher. Unbekanntes bleibt leer.</summary>
        PcDaten Pc();
    }

    public sealed class Auftrag
    {
        public string Ziel;
        public bool Desktop = true, Startmenue = true;
        /// <summary>Die Launcher-EXE, die gerade läuft, und ihre Version; sie kommt mit in den Zielordner.</summary>
        public string LauncherDatei = "", LauncherVersion = "0.0.0";
        /// <summary>Das Spiel, das es schon gibt, wenn es woanders liegt oder nur an seinen Dateien erkannt wurde (Kopie, USB-Stick). Gleiche Stücke werden von dort genommen.</summary>
        public Installation Alt;
    }

    public sealed class Installation
    {
        public string Ordner, Spiel, Version, Exe, Kennung;       // Spiel = Ordner mit der Spiel-EXE
        public bool Desktop, Startmenue, Uralt;                   // Uralt = 0.1, dort lag alles direkt im Zielordner
        public bool Lose;                                         // nur an den Dateien erkannt: der Beleg fehlt (Kopie, USB-Stick, ZIP)
        public string Woher = "";                                 // wo es gefunden wurde, in einfachen Worten
        public string ExePfad { get { return Path.Combine(Spiel, Exe.Replace('/', Path.DirectorySeparatorChar)); } }
        public List<string> AlteDateien = new List<string>();
    }

    /// <summary>Pause und Weiter, ohne den Download abzubrechen.</summary>
    public sealed class Pause
    {
        readonly object s = new object(); TaskCompletionSource<bool> tor; CancellationTokenSource lauf = new CancellationTokenSource();
        public bool An { get { lock (s) return tor != null; } }
        public CancellationToken Zeichen { get { lock (s) return lauf.Token; } }
        public void Anhalten() { CancellationTokenSource c; lock (s) { if (tor != null) return; tor = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously); c = lauf; } c.Cancel(); }
        public void Weiter() { TaskCompletionSource<bool> t; lock (s) { if (tor == null) return; t = tor; tor = null; lauf = new CancellationTokenSource(); } t.TrySetResult(true); }
        public async Task Warten(CancellationToken ct) { while (true) { Task t; lock (s) { if (tor == null) return; t = tor.Task; } await Task.WhenAny(t, Task.Delay(-1, ct)).ConfigureAwait(false); ct.ThrowIfCancellationRequested(); } }
    }

    // ---------------------------------------------------------------- Einrichter

    public sealed class Einrichter
    {
        public const string Beleg = ".zweitakt.json", LauncherName = "ZWEITAKT-Launcher.exe", Unterordner = "ZweitaktHeimsheim", SpielOrdner = "spiel";
        const string AlterName = "ZWEITAKT-Setup.exe", NeuOrdner = "spiel.neu", AltOrdner = "spiel.alt", RestOrdner = "spiel.rest", FassungDatei = ".fassung.json", VzDatei = ".verzeichnis.gz", StandDatei = ".laden.json", StandVz = ".laden.gz", RestStand = ".rest.json", RestVz = ".rest.gz";
        /// <summary>Was das Spiel beim Start mitbekommt: Es kommt vom Launcher (dann sagt es nicht noch einmal „Neue Version da“), und wo der liegt. Damit kann es ihn später selbst öffnen, wenn jemand die EXE direkt startet.</summary>
        public static string SpielZeile(string ordner, string selbst) { var p = Path.Combine(ordner ?? "", LauncherName); if (!File.Exists(p)) p = selbst; return string.IsNullOrEmpty(p) ? "-- --launcher" : "-- \"--launcher=" + p + "\""; }
        /// <summary>Der ganze Aufruf: Schalter für Godot, dann "--", dann die fürs Spiel. grafikspeicher in MB, 0 = unbekannt.</summary>
        public static string SpielZeile(string ordner, string selbst, string weg, bool frisch, int grafikspeicher) { return Startwege.Vorne(weg) + SpielZeile(ordner, selbst) + " --weg=" + weg + (frisch ? " --frisch" : "") + (grafikspeicher > 0 ? " --grafikspeicher=" + grafikspeicher : ""); }
        const long Reserve = 200L << 20;
        static readonly string[] Eigenes = { Beleg, LauncherName, AlterName, StandDatei, StandVz, RestStand, RestVz, StandDatei + ".neu", LauncherName + ".neu", LauncherName + ".alt" };

        readonly Herkunft h; readonly ISystem sys; readonly Quelle quelle; readonly Action<Fortschritt> melden;
        public readonly Pause Pause = new Pause();
        /// <summary>Pausen zwischen den Versuchen, danach ist Schluss (oder mit Ausdauer: immer wieder die letzte).</summary>
        public int[] Pausen = { 1000, 2000, 4000, 8000, 15000 };
        /// <summary>true = bei fehlendem Netz endlos weiterversuchen, bis der Spieler anhält.</summary>
        public bool Ausdauer;
        public int Leitungen = 6; public int BlockGroesse = 8 << 20;

        public Einrichter(Herkunft herkunft, ISystem system, Quelle woher, Action<Fortschritt> fortschritt = null) { h = herkunft; sys = system; quelle = woher; melden = fortschritt ?? (_ => { }); }

        // ------------------------------------------------------------ Ordner

        public static string Voll(string p) { return Path.GetFullPath(Environment.ExpandEnvironmentVariables((p ?? "").Trim().Trim('"'))).TrimEnd('\\', '/'); }

        /// <summary>Fremde, volle Ordner fasst der Launcher nie an: dann kommt das Spiel in einen eigenen Unterordner.</summary>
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

        /// <summary>Was liegt in diesem Ordner? null = nichts von uns. Version "0.0.0" = angefangen oder kaputt.</summary>
        public static Installation Finden(string ordner)
        {
            try
            {
                if (string.IsNullOrEmpty(ordner)) return null; var p = Path.Combine(ordner, Beleg); if (!File.Exists(p)) return null;
                var o = Json.Lesen(File.ReadAllText(p, Encoding.UTF8)) as Dictionary<string, object>; if (o == null) return null;
                var i = new Installation { Ordner = ordner, Desktop = o.Hole("desktop", false), Startmenue = o.Hole("startmenue", false), Version = "0.0.0", Exe = "ZweitaktHeimsheim.exe", Kennung = "" };
                if (o.Zahl("format") < 2)
                {
                    i.Uralt = true; i.Spiel = ordner; i.Version = o.Hole("version", "0.0.0"); i.Exe = Manifest.Sicher(o.Hole("exe", i.Exe)); foreach (var d in o.Hole("dateien", new List<object>()).OfType<string>()) i.AlteDateien.Add(Manifest.Sicher(d));
                    return File.Exists(i.ExePfad) ? i : null;
                }
                i.Spiel = Path.Combine(ordner, SpielOrdner);
                var f = Path.Combine(i.Spiel, FassungDatei); if (!File.Exists(f)) return null;
                o = Json.Lesen(File.ReadAllText(f, Encoding.UTF8)) as Dictionary<string, object>; i.Version = o.Hole("version", "0.0.0"); i.Exe = Manifest.Sicher(o.Hole("exe", i.Exe)); i.Kennung = o.Hole("kennung", ""); return i;
            }
            catch (Exception) { return null; }
        }

        /// <summary>Kleiner 0: a ist älter als b. Verglichen werden Zahlen, nicht Buchstaben: 0.10 ist neuer als 0.9, 0.2 ist gleich 0.2.0, "v0.2.1-beta" zählt als 0.2.1.</summary>
        public static int Vergleich(string a, string b) { return Zahlen(a).CompareTo(Zahlen(b)); }
        public static Version Zahlen(string v)
        {
            var m = System.Text.RegularExpressions.Regex.Match(v ?? "", @"\d+(\.\d+)*"); var z = new int[4]; var t = m.Value.Split('.'); for (int i = 0; i < 4 && i < t.Length; i++) int.TryParse(t[i], out z[i]); return new Version(z[0], z[1], z[2], z[3]);
        }

        /// <summary>Darf der Launcher hier schreiben? Ein noch nicht vorhandener Ordner zählt, wenn er sich anlegen lässt.</summary>
        public static bool SchreibProbe(string ordner)
        {
            try { bool neu = !Directory.Exists(ordner); if (neu) Directory.CreateDirectory(ordner); var p = Path.Combine(ordner, ".zt" + Guid.NewGuid().ToString("N").Substring(0, 8)); using (File.Create(p)) { } File.Delete(p); if (neu) Directory.Delete(ordner); return true; } catch (Exception) { return false; }
        }

        /// <summary>Liegt in diesem Ordner nur das Spiel? Sonst (Desktop, Downloads) fasst der Launcher darin nichts an und nimmt einen eigenen Unterordner.</summary>
        static bool NurUnseres(string ordner)
        {
            try { return Path.GetDirectoryName(ordner) != null && Directory.EnumerateFileSystemEntries(ordner).Select(Path.GetFileName).All(n => n.StartsWith("Zweitakt", StringComparison.OrdinalIgnoreCase) || n.StartsWith("spiel", StringComparison.OrdinalIgnoreCase) || n.StartsWith(".") || new[] { "lizenzen", "anleitung.txt", "desktop.ini", "thumbs.db" }.Contains(n.ToLowerInvariant()) || n.EndsWith(".dll", StringComparison.OrdinalIgnoreCase)); } catch (Exception) { return false; }
        }

        /// <summary>Macht aus einem Spiel, das nur an seinen Dateien erkannt wurde, wieder eine richtige Installation: der fehlende Beleg wird geschrieben. Geht das hier nicht, bleibt es, wie es ist.</summary>
        public Installation Annehmen(Installation i)
        {
            if (i == null || !i.Lose || !sys.Beschreibbar(i.Ordner) || i.Uralt && !NurUnseres(i.Ordner)) return i;
            try
            {
                var o = new Dictionary<string, object> { { "format", i.Uralt ? 1 : 2 }, { "name", h.Name }, { "desktop", i.Desktop }, { "startmenue", i.Startmenue } }; var p = Path.Combine(i.Ordner, Beleg);
                if (i.Uralt) { o["version"] = i.Version; o["exe"] = i.Exe; o["dateien"] = i.AlteDateien.Cast<object>().ToList(); }
                else
                {
                    var kennung = ""; try { var b = File.ReadAllBytes(Path.Combine(i.Spiel, VzDatei)); Verzeichnis.Lesen(b); kennung = Hash.Von(b); } catch (Exception) { }
                    var f = Path.Combine(i.Spiel, FassungDatei); File.WriteAllText(FreiMachen(f), Json.Schreiben(new Dictionary<string, object> { { "version", i.Version }, { "exe", i.Exe }, { "kennung", kennung } }), new UTF8Encoding(false)); Verstecken(f);
                }
                File.WriteAllText(FreiMachen(p), Json.Schreiben(o), new UTF8Encoding(false)); Verstecken(p); var n = Finden(i.Ordner); if (n == null) return i; n.Woher = i.Woher; sys.Protokoll("Kopie angenommen: Version " + n.Version); return n;
            }
            catch (Exception e) { sys.Protokoll("Kopie nicht angenommen: " + e.Message); return i; }
        }

        /// <summary>Stellt nach einem Absturz mitten im Tausch das alte Spiel wieder her und räumt auf.</summary>
        public void Heilen(string ziel)
        {
            string alt = Path.Combine(ziel, AltOrdner), spiel = Path.Combine(ziel, SpielOrdner);
            if (Directory.Exists(alt)) { if (!Directory.Exists(spiel)) { Verschieben(alt, spiel); sys.Protokoll("Altes Spiel nach Abbruch wiederhergestellt"); } else Loeschen(alt); }
        }

        /// <summary>Liegt hier ein angefangener Download?</summary>
        public static bool Angefangen(string ziel) { try { return !string.IsNullOrEmpty(ziel) && File.Exists(Path.Combine(ziel, StandDatei)) && Directory.Exists(Path.Combine(ziel, NeuOrdner)); } catch (Exception) { return false; } }
        /// <summary>Verwirft einen angefangenen Download.</summary>
        public void Verwerfen(string wunsch)
        {
            string z; try { z = Voll(wunsch); } catch (Exception) { return; }
            Loeschen(Path.Combine(z, NeuOrdner)); Loeschen(Path.Combine(z, RestOrdner)); foreach (var d in new[] { StandDatei, StandVz, RestStand, RestVz }) Weg(Path.Combine(z, d));
            if (!Directory.Exists(Path.Combine(z, SpielOrdner)) && Finden(z) == null) { Weg(Path.Combine(z, Beleg)); try { if (Directory.Exists(z) && !Directory.EnumerateFileSystemEntries(z).Any()) Directory.Delete(z); } catch (Exception) { } }
        }

        // ------------------------------------------------------------ Nachsehen, was es gibt

        public string ManifestText { get; private set; }

        /// <summary>Die neueste Version, die dieser PC schon gesehen hat. Kommt eine ältere Liste an, stammt sie aus einem Zwischenspeicher, und der nächste Weg ist dran.</summary>
        public string MindestVersion = "0.0.0";

        /// <summary>Holt manifest.json, auf mehreren Wegen und immer frisch. Beim Hochladen einer neuen Version fehlt sie für Sekunden, darum mehrere Runden.</summary>
        public async Task<Manifest> Nachsehen(CancellationToken ct)
        {
            Exception letzter = null; Manifest beste = null; string text = null;
            Func<byte[], Exception> taugt = b =>
            {
                try
                {
                    var t = Encoding.UTF8.GetString(b); if (t.TrimStart('\uFEFF', ' ', '\r', '\n', '\t').StartsWith("<")) return new NetzFehler(Netzgrund.Gesperrt, "Statt der Liste kam eine Webseite"); ManifestText = t; var m = Manifest.Lesen(t);
                    if (beste == null || Vergleich(beste.Version, m.Version) < 0) { beste = m; text = t; } return Vergleich(m.Version, MindestVersion) < 0 ? new NetzFehler(Netzgrund.Veraltet, "alte Antwort aus einem Zwischenspeicher, " + m.Version + " statt " + MindestVersion) : null;
                }
                catch (Exception e) { return e; }
            };
            for (int v = 0; v <= 3; v++)
            {
                if (v > 0) await Task.Delay(Pausen[Math.Min(v - 1, Pausen.Length - 1)], ct).ConfigureAwait(false);
                try { await quelle.Frisch("manifest.json", 1 << 20, taugt, ct).ConfigureAwait(false); ManifestText = text; return beste; }
                catch (NeuereFassung e) { throw new SetupFehler(Grund.LauncherZuAlt, "Dein Launcher ist zu alt für die neue Version.", "Lade den Launcher neu herunter und starte ihn. Dein Spiel und deine Spielstände bleiben. Adresse: " + h.Seite, e); }
                catch (OperationCanceledException) { throw; }
                catch (Exception e) { letzter = e; sys.Protokoll("manifest.json: " + NetzQuelle.Kette(e)); if (beste != null) { ManifestText = text; return beste; } if ((v >= 1 || NetzFehler.Erkennen(e) == Netzgrund.Zeit) && !(e is Fehlt) && !(e is FormatException)) break; }          // hat kein Weg geantwortet, soll das bald dastehen; nach ein paar Sekunden geht es von selbst wieder los
            }
            if (letzter is FormatException) throw new SetupFehler(Grund.Beschaedigt, "Die Liste mit den Spieldateien ist beschädigt angekommen.", "Versuch es in ein paar Minuten noch einmal.", letzter);
            var d = quelle.AusOrdner ? Diagnose.Fuer(NetzFehler.Erkennen(letzter)) : await Diagnose.Stellen(letzter, ct).ConfigureAwait(false); sys.Protokoll("Diagnose: " + d.Grund + (d.UhrFalsch.HasValue ? ", Uhr geht " + d.UhrFalsch.Value.TotalHours.ToString("0") + " Stunden falsch" : ""));
            throw new SetupFehler(letzter is Fehlt ? Grund.NichtGefunden : Grund.KeinNetz, d.Satz, d.Hilfe, letzter) { Diagnose = d };
        }

        SetupFehler KeinNetz(Exception e) { return new SetupFehler(Grund.KeinNetz, "Die Verbindung zum Server klappt gerade nicht.", "Prüfe dein Internet und klicke auf \u201eNochmal\u201c. Es geht dann dort weiter, wo es aufgehört hat.", e); }

        async Task<byte[]> Geprueft(string ordner, string name, long groesse, string sha, int hoechstens, CancellationToken ct)
        {
            Exception letzter = null;
            for (int v = 0; ; v++)
            {
                await Pause.Warten(ct).ConfigureAwait(false);
                try { var b = await quelle.Klein(ordner, name, hoechstens, ct).ConfigureAwait(false); if (b.Length == groesse && Hash.Von(b) == sha) return b; letzter = new InvalidDataException(name + ": Prüfsumme falsch"); }
                catch (OperationCanceledException) { throw; }
                catch (IOException e) { letzter = e; }
                sys.Protokoll(name + ": " + letzter.Message); bool netz = letzter is IOException && !(letzter is Fehlt);
                if (v >= (netz ? Pausen.Length : 2) && !(netz && Ausdauer)) throw netz ? KeinNetz(letzter) : letzter is Fehlt ? new SetupFehler(Grund.NichtGefunden, "Diese Version liegt nicht mehr auf dem Server.", "Wahrscheinlich gibt es schon eine neuere. Starte den Launcher neu.", letzter) : new SetupFehler(Grund.Beschaedigt, "Der Download ist mehrmals beschädigt angekommen.", "Das liegt meist am Netz oder am Virenschutz. Warte kurz und klicke auf \u201eNochmal\u201c.", letzter);
                if (netz) MeldeWarten(); await Task.Delay(Pausen[Math.Min(v, Pausen.Length - 1)], ct).ConfigureAwait(false);
            }
        }

        /// <summary>Holt den neuen Launcher und legt ihn geprüft nach "nach".</summary>
        public async Task LauncherHolen(Manifest m, string nach, CancellationToken ct) { var b = await Geprueft(null, m.LauncherName, m.LauncherGroesse, m.LauncherSha, 40 << 20, ct).ConfigureAwait(false); if (b.Length < 2 || b[0] != 'M' || b[1] != 'Z') throw new InvalidDataException("Der neue Launcher ist kein Programm"); File.WriteAllBytes(nach, b); }

        // ------------------------------------------------------------ Installieren und Aktualisieren

        /// <summary>Wo Stücke schon auf der Platte liegen: altes Spiel oder ein angefangener Download einer anderen Version.</summary>
        sealed class Vorrat { public string Ordner; public Verzeichnis V; public bool[] Da; }

        /// <summary>Wie viel ein Update wirklich lädt (Byte). Braucht nur das kleine Verzeichnis. -1 = nicht zu ermitteln.</summary>
        public async Task<long> UpdateGroesse(Installation da, Manifest m, CancellationToken ct)
        {
            try { var alt = LiesVz(da) ?? await AltesVz(da, ct).ConfigureAwait(false); if (alt == null) return m.Download; var neu = await VerzeichnisHolen(m, ct).ConfigureAwait(false); var hat = new HashSet<string>(alt.Stuecke.Select(s => s.Sha)); return neu.Stuecke.Where(s => !hat.Contains(s.Sha)).Sum(s => (long)s.Gepackt); }
            catch (OperationCanceledException) { throw; } catch (Exception e) { sys.Protokoll("Update-Größe: " + e.Message); return -1; }
        }
        async Task<Verzeichnis> VerzeichnisHolen(Manifest m, CancellationToken ct)
        {
            var v = Verzeichnis.Lesen(await Geprueft(m.Ordner, m.VzName, m.VzGroesse, m.VzSha, 32 << 20, ct).ConfigureAwait(false)); if (v.Ordner != m.Ordner || v.Version != m.Version) throw new SetupFehler(Grund.Beschaedigt, "Die Liste der Spieldateien passt nicht zusammen.", "Versuch es in ein paar Minuten noch einmal."); return v;
        }
        /// <summary>Fehlt die Liste der Stücke (sie ist versteckt und geht beim Kopieren gern verloren), kommt sie noch einmal vom Server. Jedes Stück wird trotzdem nachgerechnet, bevor es übernommen wird.</summary>
        async Task<Verzeichnis> AltesVz(Installation i, CancellationToken ct)
        {
            if (i == null || Vergleich(i.Version, "0.2.0") < 0) return null; Verzeichnis v; lock (alteVz) if (alteVz.TryGetValue(i.Version, out v)) return v;
            try { v = Verzeichnis.Lesen(await quelle.Klein(h.Fest + "-v" + i.Version, h.Fest + "-" + i.Version + "-verzeichnis.json.gz", 32 << 20, ct).ConfigureAwait(false)); if (v.Version != i.Version) return null; lock (alteVz) alteVz[i.Version] = v; return v; }
            catch (OperationCanceledException) { throw; } catch (Exception e) { sys.Protokoll("Liste der alten Version: " + e.Message); return null; }
        }
        readonly Dictionary<string, Verzeichnis> alteVz = new Dictionary<string, Verzeichnis>();
        static Verzeichnis LiesVz(Installation i) { try { if (i == null || i.Uralt) return null; var b = File.ReadAllBytes(Path.Combine(i.Spiel, VzDatei)); return Hash.Von(b) == i.Kennung ? Verzeichnis.Lesen(b) : null; } catch (Exception) { return null; } }

        public async Task<Installation> Installieren(Auftrag a, Manifest m, CancellationToken ct)
        {
            Melde(Phase.Pruefen, 0, "Alles wird geprüft"); var alt = a.Alt; if (alt != null) { NichtLaufend(alt); alt = Annehmen(alt); } var ziel = ZielBestimmen(a.Ziel); string spiel = Path.Combine(ziel, SpielOrdner), neu = Path.Combine(ziel, NeuOrdner);
            try
            {
                var bisher = Finden(ziel); NichtLaufend(bisher); Directory.CreateDirectory(ziel); Heilen(ziel); bisher = Finden(ziel); BelegSchreiben(ziel, a);
                var v = await VerzeichnisHolen(m, ct).ConfigureAwait(false);
                var vorraete = new List<Vorrat>(); var altVz = LiesVz(bisher) ?? await AltesVz(bisher, ct).ConfigureAwait(false); if (altVz != null) vorraete.Add(new Vorrat { Ordner = bisher.Spiel, V = altVz });
                bool woanders = alt != null && !string.Equals(Voll(alt.Ordner), ziel, StringComparison.OrdinalIgnoreCase); if (woanders) { var w = LiesVz(alt) ?? await AltesVz(alt, ct).ConfigureAwait(false); if (w != null) vorraete.Add(new Vorrat { Ordner = alt.Spiel, V = w }); }
                var fertig = StandLesen(ziel, v, vorraete); Directory.CreateDirectory(neu); Verstecken(neu);

                // Jedes Stück einmal, aber mit allen Stellen, an die es gehört
                var orte = new List<KeyValuePair<int, long>>[v.Stuecke.Length];
                for (int d = 0; d < v.Dateien.Count; d++) { long ab = 0; foreach (var s in v.Dateien[d].Stuecke) { (orte[s] = orte[s] ?? new List<KeyValuePair<int, long>>(1)).Add(new KeyValuePair<int, long>(d, ab)); ab += v.Stuecke[s].Roh; } }
                long liegt = v.Dateien.Sum(d => Math.Min(d.Groesse, Liegt(Path.Combine(neu, Lokal(d.Pfad))))), brauche = v.Groesse - liegt + Reserve, frei = sys.FreierPlatz(ziel); if (frei >= 0 && frei < brauche) throw KeinPlatz(ziel, brauche, frei);

                using (var platte = new Platte(neu, v.Dateien))
                {
                    if (fertig.Any(x => x)) await Task.Run(() => Nachpruefen(platte, v, orte, fertig, ct), ct).ConfigureAwait(false);
                    var stand = new Merker(ziel, v, fertig);
                    try
                    {
                        // 1. Was es auf der Platte schon gibt
                        var wo = new Dictionary<string, Fund>(StringComparer.Ordinal);
                        foreach (var q in vorraete) foreach (var d in q.V.Dateien) { long ab = 0; foreach (var s in d.Stuecke) { if ((q.Da == null || q.Da[s]) && !wo.ContainsKey(q.V.Stuecke[s].Sha)) wo[q.V.Stuecke[s].Sha] = new Fund { Datei = Path.Combine(q.Ordner, Lokal(d.Pfad)), Ab = ab }; ab += q.V.Stuecke[s].Roh; } }
                        var offen = Enumerable.Range(0, v.Stuecke.Length).Where(i => orte[i] != null && !fertig[i]).ToList(); var kopieren = offen.Where(i => wo.ContainsKey(v.Stuecke[i].Sha)).ToList();
                        Rechnung(v, fertig, kopieren, orte); if (kopieren.Count > 0) await Kopieren(kopieren, v, wo, orte, platte, stand, ct).ConfigureAwait(false);
                        // 2. Der Rest kommt aus dem Netz
                        var holen = offen.Where(i => !fertig[i]).ToList(); Rechnung(v, fertig, new List<int>(), orte); phase = quelle.AusOrdner ? Phase.Einrichten : Phase.Laden;
                        if (holen.Count > 0) await Holen(v, holen, (i, roh) => { foreach (var o in orte[i]) platte.Schreib(o.Key, o.Value, roh, v.Stuecke[i].Roh); stand.Fertig(i); }, ct).ConfigureAwait(false);
                        ct.ThrowIfCancellationRequested();
                    }
                    finally { stand.Schreiben(); }
                }

                // Ab hier wird nicht mehr abgebrochen: umbenennen dauert nur einen Augenblick.
                Melde(Phase.Einrichten, .99, "Das Spiel wird eingerichtet");
                foreach (var d in v.Dateien) if (Liegt(Path.Combine(neu, Lokal(d.Pfad))) != d.Groesse) { Weg(Path.Combine(ziel, StandDatei)); throw new SetupFehler(Grund.Beschaedigt, "Eine Spieldatei fehlt: " + d.Pfad, "Klicke auf \u201eNochmal\u201c. Hilft das nicht, schau in deinem Virenschutz nach, ob er die Datei gesperrt hat."); }
                NichtLaufend(bisher); File.WriteAllBytes(Path.Combine(neu, VzDatei), v.Gepackt); Verstecken(Path.Combine(neu, VzDatei)); FassungSchreiben(neu, v);
                Tauschen(ziel, altVz); if (bisher != null && bisher.Uralt) AltesRaeumen(ziel, bisher);
                foreach (var d in new[] { StandDatei, StandVz, RestStand, RestVz }) Weg(Path.Combine(ziel, d)); Loeschen(Path.Combine(ziel, RestOrdner)); LauncherMitnehmen(a, ziel);
                if (woanders && alt.Lose && sys.Beschreibbar(alt.Ordner)) AltesRaeumen(alt.Ordner, alt);          // die alte lose Kopie neben dem neuen Ordner, sonst startet jemand aus Versehen wieder die
            }
            catch (IOException e) when (PlatzWeg(e)) { throw KeinPlatz(ziel, 0, 0, e); }
            catch (UnauthorizedAccessException e) { throw new SetupFehler(Grund.KeinZugriff, "In diesen Ordner darf der Launcher nicht schreiben.", "Wähle einen anderen Ordner. Der vorgeschlagene Ordner klappt immer und braucht kein Administrator-Passwort.", e); }
            catch (IOException e) { throw new SetupFehler(Grund.KeinZugriff, "Eine Datei ließ sich nicht schreiben.", "Schließe andere Programme, die den Ordner benutzen, und klicke auf \u201eNochmal\u201c. Meldung: " + e.Message, e); }
            var da = Finden(ziel); Eintragen(da, a, m.Entpackt); sys.Protokoll("Fertig: Version " + da.Version + " in " + da.Ordner); Melde(Phase.Fertig, 1, "Fertig"); return da;
        }

        public void Eintragen(Installation da, Auftrag a, long groesse) { sys.Eintragen(new Eintrag { Ordner = da.Ordner, Version = da.Version, Name = h.Name, Launcher = Path.Combine(da.Ordner, LauncherName), Groesse = groesse, Desktop = a.Desktop, Startmenue = a.Startmenue }); }

        struct Fund { public string Datei; public long Ab; }

        /// <summary>Offene Dateien des neuen Spiels. Jede bekommt gleich ihre volle Größe.</summary>
        sealed class Platte : IDisposable
        {
            readonly FileStream[] f;
            public Platte(string ordner, List<Datei> dateien, bool nurVorhandene = false)
            {
                f = new FileStream[dateien.Count];
                try { for (int i = 0; i < f.Length; i++) { var p = Path.Combine(ordner, Lokal(dateien[i].Pfad)); Directory.CreateDirectory(Path.GetDirectoryName(p)); if (File.Exists(p)) File.SetAttributes(p, FileAttributes.Normal); f[i] = new FileStream(p, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.Read, 4096); if (f[i].Length != dateien[i].Groesse) f[i].SetLength(dateien[i].Groesse); } }
                catch (Exception) { Dispose(); throw; }
            }
            public void Schreib(int datei, long ab, byte[] b, int n) { var s = f[datei]; lock (s) { s.Position = ab; s.Write(b, 0, n); } }
            public bool Lies(int datei, long ab, byte[] b, int n) { var s = f[datei]; lock (s) { s.Position = ab; return Ganz(s, b, n); } }
            public void Dispose() { foreach (var s in f) if (s != null) s.Dispose(); }
        }
        static bool Ganz(Stream s, byte[] b, int n) { int k = 0, x; while (k < n && (x = s.Read(b, k, n - k)) > 0) k += x; return k == n; }
        static bool Stimmt(System.Security.Cryptography.SHA256 p, byte[] b, int n, string sha) { return Hash.Hex(p.ComputeHash(b, 0, n)) == sha; }

        /// <summary>Rechnet mit mehreren Kernen über eine Liste von Stücken.</summary>
        static void Parallel_(List<int> liste, CancellationToken ct, Action<int, byte[], System.Security.Cryptography.SHA256> tun)
        {
            var o = new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, Math.Min(4, Environment.ProcessorCount - 1)), CancellationToken = ct };
            try { Parallel.ForEach(System.Collections.Concurrent.Partitioner.Create(liste, true), o, () => new KeyValuePair<byte[], System.Security.Cryptography.SHA256>(new byte[Verzeichnis.StueckHoechstens], Hash.Neu()), (i, z, l) => { ct.ThrowIfCancellationRequested(); tun(i, l.Key, l.Value); return l; }, l => l.Value.Dispose()); }
            catch (AggregateException e) { ct.ThrowIfCancellationRequested(); System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(e.Flatten().InnerExceptions[0]).Throw(); }
        }

        /// <summary>Angefangener Download: nichts glauben, jedes Stück auf der Platte nachrechnen (ein Stromausfall kann Löcher lassen).</summary>
        void Nachpruefen(Platte platte, Verzeichnis v, List<KeyValuePair<int, long>>[] orte, bool[] fertig, CancellationToken ct)
        {
            var l = Enumerable.Range(0, fertig.Length).Where(i => fertig[i] && orte[i] != null).ToList(); long gesamt = Math.Max(1, l.Sum(i => (long)v.Stuecke[i].Roh)), n = 0; int schlecht = 0;
            Parallel_(l, ct, (i, b, p) => { var s = v.Stuecke[i]; if (!orte[i].All(o => platte.Lies(o.Key, o.Value, b, s.Roh) && Stimmt(p, b, s.Roh, s.Sha))) { fertig[i] = false; Interlocked.Increment(ref schlecht); } Melde(Phase.Pruefen, .02 * Interlocked.Add(ref n, s.Roh) / gesamt, "Angefangener Download wird geprüft", true); });
            sys.Protokoll("Fortsetzen: " + (l.Count - schlecht) + " Stücke liegen schon da, " + schlecht + " sind unbrauchbar");
        }

        Task Kopieren(List<int> liste, Verzeichnis v, Dictionary<string, Fund> wo, List<KeyValuePair<int, long>>[] orte, Platte platte, Merker stand, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                long n = 0; int gut = 0; phase = Phase.Pruefen;
                Parallel_(liste, ct, (i, b, p) =>
                {
                    var s = v.Stuecke[i]; var q = wo[s.Sha]; bool ok = false;
                    try { using (var f = new FileStream(q.Datei, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 4096)) { f.Position = q.Ab; ok = Ganz(f, b, s.Roh) && Stimmt(p, b, s.Roh, s.Sha); } } catch (IOException) { } catch (UnauthorizedAccessException) { }
                    if (!ok) return; foreach (var o in orte[i]) platte.Schreib(o.Key, o.Value, b, s.Roh); stand.Fertig(i); Interlocked.Increment(ref gut); Interlocked.Add(ref n, s.Roh); Uebernommen(s.Roh);
                });
                sys.Protokoll("Vom alten Spiel übernommen: " + gut + " von " + v.Stuecke.Length + " Stücken, " + Groesse(n));
            }, ct);
        }

        // ------------------------------------------------------------ Laden mit mehreren Leitungen

        sealed class Block { public int[] Stuecke; public int Pos; }

        async Task Holen(Verzeichnis v, List<int> stuecke, Action<int, byte[]> fertig, CancellationToken ct)
        {
            // Nachbarn kommen mit einer Anfrage. Reihenfolge wie in der Datei, damit die Platte vorn anfängt
            var offen = new LinkedList<Block>(); var l = stuecke.OrderBy(i => v.Stuecke[i].Sammel).ThenBy(i => v.Stuecke[i].Ab).ToList(); var jetzt = new List<int>(); long g = 0;
            foreach (var i in l)
            {
                var s = v.Stuecke[i]; if (jetzt.Count > 0) { var z = v.Stuecke[jetzt[jetzt.Count - 1]]; if (z.Sammel != s.Sammel || z.Ab + z.Gepackt != s.Ab || g >= BlockGroesse) { offen.AddLast(new Block { Stuecke = jetzt.ToArray() }); jetzt.Clear(); g = 0; } }
                jetzt.Add(i); g += s.Gepackt;
            }
            if (jetzt.Count > 0) offen.AddLast(new Block { Stuecke = jetzt.ToArray() });
            int unterwegs = 0; var falsch = new Dictionary<int, int>(); Exception erster = null;
            using (var alle = CancellationTokenSource.CreateLinkedTokenSource(ct))
            {
                Func<Task> leitung = async () =>
                {
                    var gepackt = new byte[1 << 20]; var roh = new byte[1 << 21]; var lz = new Lzma(); int fehlversuche = 0;
                    using (var pruefer = Hash.Neu())
                        while (true)
                        {
                            alle.Token.ThrowIfCancellationRequested(); if (Pause.An) { Melde(phase, -1, null); await Pause.Warten(alle.Token).ConfigureAwait(false); Neustart(); }
                            Block b = null; lock (offen) { if (offen.Count > 0) { b = offen.First.Value; offen.RemoveFirst(); unterwegs++; } else if (unterwegs == 0) return; }
                            if (b == null) { await Task.Delay(40, alle.Token).ConfigureAwait(false); continue; }           // vielleicht gibt eine andere Leitung noch etwas zurück
                            int teil = 0; bool schreibt = false; Exception fehler = null;
                            try
                            {
                                using (var c = CancellationTokenSource.CreateLinkedTokenSource(alle.Token, Pause.Zeichen))
                                {
                                    var s0 = v.Stuecke[b.Stuecke[b.Pos]]; long laenge = 0; for (int i = b.Pos; i < b.Stuecke.Length; i++) laenge += v.Stuecke[b.Stuecke[i]].Gepackt;
                                    using (var a = await quelle.Oeffnen(v.Ordner, v.Sammel[s0.Sammel].Name, s0.Ab, laenge, c.Token).ConfigureAwait(false))
                                        while (b.Pos < b.Stuecke.Length)
                                        {
                                            int nr = b.Stuecke[b.Pos]; var s = v.Stuecke[nr]; if (gepackt.Length < s.Gepackt) gepackt = new byte[s.Gepackt]; if (roh.Length < s.Roh) roh = new byte[s.Roh];
                                            while (teil < s.Gepackt) { int n = await a.Lesen(gepackt, teil, s.Gepackt - teil, c.Token).ConfigureAwait(false); if (n <= 0) throw new IOException("Verbindung endete zu früh"); teil += n; Geladen(n); }
                                            bool gut = false; try { lz.Auspacken(s.Art, gepackt, s.Gepackt, roh, s.Roh); gut = Stimmt(pruefer, roh, s.Roh, s.Sha); } catch (InvalidDataException) { }
                                            if (!gut)
                                            {
                                                int mal; lock (falsch) { falsch.TryGetValue(nr, out mal); falsch[nr] = ++mal; }
                                                sys.Protokoll("Stück " + nr + ": Prüfsumme falsch, Versuch " + mal); if (mal >= 3) throw new SetupFehler(Grund.Beschaedigt, "Der Download ist mehrmals beschädigt angekommen.", quelle.AusOrdner ? "Die Dateien im Ordner sind kaputt. Kopiere sie noch einmal." : "Das liegt meist am Netz oder am Virenschutz. Warte kurz und klicke auf \u201eNochmal\u201c.");
                                                throw new IOException("Prüfsumme falsch");
                                            }
                                            schreibt = true; fertig(nr, roh); schreibt = false; teil = 0; b.Pos++; fehlversuche = 0; wartet = false;
                                        }
                                }
                            }
                            catch (Exception e) { fehler = e; }
                            Geladen(-teil); lock (offen) { unterwegs--; if (b.Pos < b.Stuecke.Length) offen.AddFirst(b); }
                            if (fehler == null) continue;
                            alle.Token.ThrowIfCancellationRequested(); if (fehler is OperationCanceledException) continue;              // Pause
                            if (schreibt || fehler is SetupFehler || fehler is UnauthorizedAccessException) System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(fehler).Throw();
                            sys.Protokoll("Leitung: " + fehler.Message);
                            if (fehler is Fehlt && fehlversuche >= 2) throw new SetupFehler(Grund.NichtGefunden, "Diese Version liegt nicht mehr auf dem Server.", "Wahrscheinlich gibt es schon eine neuere. Starte den Launcher neu.", fehler);
                            if (fehlversuche >= Pausen.Length && !Ausdauer) throw KeinNetz(fehler); if (fehlversuche >= 1) MeldeWarten();
                            await Task.WhenAny(Task.Delay(Pausen[Math.Min(fehlversuche++, Pausen.Length - 1)], alle.Token)).ConfigureAwait(false);
                        }
                };
                Func<Task> sicher = async () => { try { await Task.Run(leitung).ConfigureAwait(false); } catch (Exception e) { if (!(e is OperationCanceledException)) Interlocked.CompareExchange(ref erster, e, null); alle.Cancel(); } };
                Neustart(); await Task.WhenAll(Enumerable.Range(0, Math.Max(1, Math.Min(quelle.AusOrdner ? 3 : Leitungen, offen.Count))).Select(_ => sicher())).ConfigureAwait(false);
            }
            ct.ThrowIfCancellationRequested(); if (erster != null) System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(erster).Throw();
        }

        // ------------------------------------------------------------ Prüfen und Reparieren

        /// <summary>Liest das ganze Spiel und holt nur die Stücke neu, die nicht stimmen. Gibt die Anzahl kaputter Stücke zurück.</summary>
        public async Task<int> Reparieren(Auftrag a, Installation da, Manifest neueste, CancellationToken ct)
        {
            Melde(Phase.Pruefen, 0, "Deine Dateien werden geprüft"); NichtLaufend(da); if (da.Lose && (da = Annehmen(da)).Lose) { await Installieren(a, neueste ?? await Nachsehen(ct).ConfigureAwait(false), ct).ConfigureAwait(false); return -1; }
            try
            {
                var v = LiesVz(da);
                if (v == null)
                {
                    // Die Liste selbst fehlt: Dann hilft nur die neueste Fassung. Installieren nimmt, was es brauchen kann
                    if (neueste == null) neueste = await Nachsehen(ct).ConfigureAwait(false); v = Vergleich(da.Version, neueste.Version) == 0 ? await VerzeichnisHolen(neueste, ct).ConfigureAwait(false) : null;
                    if (v == null) { await Installieren(a, neueste, ct).ConfigureAwait(false); return -1; }
                    File.WriteAllBytes(FreiMachen(Path.Combine(da.Spiel, VzDatei)), v.Gepackt); FassungSchreiben(da.Spiel, v);
                }
                var orte = new List<KeyValuePair<int, long>>(); var liste = new List<int>(); for (int d = 0; d < v.Dateien.Count; d++) { long ab = 0; foreach (var s in v.Dateien[d].Stuecke) { liste.Add(orte.Count); orte.Add(new KeyValuePair<int, long>(d, ab)); ab += v.Stuecke[s].Roh; } }
                var welche = v.Dateien.SelectMany(d => d.Stuecke).ToArray(); var kaputt = new Dictionary<int, List<KeyValuePair<int, long>>>(); long gesamt = Math.Max(1, v.Groesse), n = 0;
                using (var platte = new Platte(da.Spiel, v.Dateien))
                {
                    await Task.Run(() => Parallel_(liste, ct, (i, b, p) => { var s = v.Stuecke[welche[i]]; if (!platte.Lies(orte[i].Key, orte[i].Value, b, s.Roh) || !Stimmt(p, b, s.Roh, s.Sha)) lock (kaputt) { List<KeyValuePair<int, long>> o; if (!kaputt.TryGetValue(welche[i], out o)) kaputt[welche[i]] = o = new List<KeyValuePair<int, long>>(); o.Add(orte[i]); } Melde(Phase.Pruefen, .5 * Interlocked.Add(ref n, s.Roh) / gesamt, "Deine Dateien werden geprüft", true); }), ct).ConfigureAwait(false);
                    sys.Protokoll("Prüfung: " + kaputt.Count + " von " + v.Stuecke.Length + " Stücken sind kaputt");
                    if (kaputt.Count > 0) { lock (schloss) { geladen = 0; ladeGesamt = kaputt.Keys.Sum(i => (long)v.Stuecke[i].Gepackt); arbeitGesamt = arbeit = 0; sockel = .5; } phase = Phase.Laden; await Holen(v, kaputt.Keys.ToList(), (i, roh) => { foreach (var o in kaputt[i]) platte.Schreib(o.Key, o.Value, roh, v.Stuecke[i].Roh); }, ct).ConfigureAwait(false); }
                }
                LauncherMitnehmen(a, da.Ordner); Eintragen(da, a, v.Groesse); Melde(Phase.Fertig, 1, "Fertig"); return kaputt.Count;
            }
            catch (IOException e) when (PlatzWeg(e)) { throw KeinPlatz(da.Ordner, 0, 0, e); }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { throw new SetupFehler(Grund.KeinZugriff, "Eine Spieldatei ließ sich nicht öffnen.", "Schließe das Spiel und schau nach, ob dein Virenschutz den Ordner sperrt. Klicke dann auf \u201eNochmal\u201c. Meldung: " + e.Message, e); }
        }

        // ------------------------------------------------------------ Ordner wechseln

        /// <summary>Zieht das Spiel in einen anderen Ordner um. Der alte Launcher bleibt liegen, bis der neue ihn wegräumt (AufraeumenAlt).</summary>
        public async Task<Installation> Umziehen(Auftrag a, Installation da, string wunsch, CancellationToken ct)
        {
            var ziel = ZielBestimmen(wunsch); var von = da.Ordner; Melde(Phase.Pruefen, 0, "Alles wird geprüft"); NichtLaufend(da); da = Annehmen(da);
            if (string.Equals(ziel, Voll(von), StringComparison.OrdinalIgnoreCase)) return da; if ((ziel + Path.DirectorySeparatorChar).StartsWith(Voll(von) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) throw new SetupFehler(Grund.Ordner, "Der neue Ordner liegt im alten.", "Wähle einen Ordner außerhalb vom jetzigen Spielordner.");
            if (da.Uralt || da.Lose) throw new SetupFehler(Grund.Ordner, "Diese alte Version kann noch nicht umziehen.", "Aktualisiere das Spiel zuerst. Danach geht es.");
            if (Finden(ziel) != null) throw new SetupFehler(Grund.Ordner, "In diesem Ordner liegt schon ein ZWEITAKT.", "Wähle einen anderen Ordner."); var nach = Path.Combine(ziel, SpielOrdner);
            try
            {
                Directory.CreateDirectory(ziel); BelegSchreiben(ziel, a); bool leicht = string.Equals(Path.GetPathRoot(ziel), Path.GetPathRoot(Voll(von)), StringComparison.OrdinalIgnoreCase); if (leicht) try { Verschieben(da.Spiel, nach); } catch (IOException) { leicht = false; }
                if (!leicht)
                {
                    var alle = Directory.EnumerateFiles(da.Spiel, "*", SearchOption.AllDirectories).ToList(); long gesamt = Math.Max(1, alle.Sum(f => Liegt(f))), n = 0, frei = sys.FreierPlatz(ziel); if (frei >= 0 && frei < gesamt + Reserve) throw KeinPlatz(ziel, gesamt + Reserve, frei);
                    var zwischen = Path.Combine(ziel, NeuOrdner); Loeschen(zwischen);
                    try
                    {
                        await Task.Run(() =>
                        {
                            var p = new byte[1 << 20];
                            foreach (var f in alle) { var z = Path.Combine(zwischen, f.Substring(da.Spiel.Length + 1)); Directory.CreateDirectory(Path.GetDirectoryName(z)); using (var e = File.OpenRead(f)) using (var s = File.Create(z)) { int k; while ((k = e.Read(p, 0, p.Length)) > 0) { ct.ThrowIfCancellationRequested(); s.Write(p, 0, k); n += k; Melde(Phase.Einrichten, .98 * n / gesamt, "Das Spiel zieht um", true); } } if (Liegt(z) != Liegt(f)) throw new IOException("Kopie unvollständig"); File.SetAttributes(z, File.GetAttributes(f)); }
                        }, ct).ConfigureAwait(false);
                        Verschieben(zwischen, nach);
                    }
                    catch (Exception) { Loeschen(zwischen); Weg(Path.Combine(ziel, Beleg)); try { Directory.Delete(ziel); } catch (Exception) { } throw; }
                }
                LauncherMitnehmen(a, ziel); var neu = Finden(ziel); if (neu == null) throw new IOException("Das Spiel fehlt im neuen Ordner"); Eintragen(neu, a, new DirectoryInfo(nach).EnumerateFiles("*", SearchOption.AllDirectories).Sum(f => f.Length)); if (!leicht) Loeschen(da.Spiel); Weg(Path.Combine(von, Beleg)); Melde(Phase.Fertig, 1, "Fertig"); return neu;
            }
            catch (IOException e) when (PlatzWeg(e)) { throw KeinPlatz(ziel, 0, 0, e); }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { throw new SetupFehler(Grund.KeinZugriff, "In diesen Ordner darf der Launcher nicht schreiben.", "Wähle einen anderen Ordner. Dein Spiel liegt noch am alten Platz.", e); }
        }

        /// <summary>Nach dem Umzug oder einem Update: Reste des vorigen Launchers löschen.</summary>
        public void AufraeumenAlt(string ordner)
        {
            if (string.IsNullOrEmpty(ordner) || !Directory.Exists(ordner) || Finden(ordner) != null) return; foreach (var d in Eigenes) Weg(Path.Combine(ordner, d), 20);
            try { if (!Directory.EnumerateFileSystemEntries(ordner).Any()) Directory.Delete(ordner); } catch (Exception e) { sys.Protokoll("Alter Ordner bleibt: " + e.Message); }
        }

        // ------------------------------------------------------------ Kleinteile

        static string Lokal(string pfad) { return pfad.Replace('/', Path.DirectorySeparatorChar); }
        static long Liegt(string p) { var f = new FileInfo(p); return f.Exists ? f.Length : 0; }
        static string FreiMachen(string p) { if (File.Exists(p)) File.SetAttributes(p, FileAttributes.Normal); return p; }
        static void Verstecken(string p) { try { File.SetAttributes(p, File.GetAttributes(p) | FileAttributes.Hidden); } catch (Exception) { } }

        void NichtLaufend(Installation i)
        {
            var p = i == null ? null : sys.LaufendesProgramm(i.Spiel);
            if (p != null) throw new SetupFehler(Grund.SpielLaeuft, "Das Spiel läuft noch.", "Speichere, beende das Spiel und klicke dann auf \u201eNochmal\u201c. (" + p + ")");
        }

        SetupFehler KeinPlatz(string ziel, long brauche, long frei, Exception e = null)
        {
            var text = brauche > 0 ? "Es fehlen noch " + Groesse(brauche - frei) + "." : "Beim Schreiben war die Festplatte voll.";
            return new SetupFehler(Grund.KeinPlatz, "Auf dem Laufwerk " + Path.GetPathRoot(ziel) + " ist zu wenig Platz.", text + " Räume etwas auf oder wähle ein anderes Laufwerk.", e);
        }
        static bool PlatzWeg(IOException e) { int c = e.HResult & 0xFFFF; return c == 112 || c == 39 || (Path.DirectorySeparatorChar == '/' && c == 28); }

        public static string Groesse(long b)
        {
            var de = System.Globalization.CultureInfo.GetCultureInfo("de-DE");
            if (b >= 1000L * 1000 * 1000) return (b / 1e9).ToString("0.0", de) + " GB"; if (b >= 10 * 1000 * 1000) return (b / 1e6).ToString("0", de) + " MB"; if (b >= 1000 * 1000) return (b / 1e6).ToString("0.0", de) + " MB";
            return Math.Max(1, b / 1000).ToString("0", de) + " KB";
        }

        void Tauschen(string ziel, Verzeichnis altVz)
        {
            string spiel = Path.Combine(ziel, SpielOrdner), alt = Path.Combine(ziel, AltOrdner), neu = Path.Combine(ziel, NeuOrdner); bool gabEs = Directory.Exists(spiel); if (gabEs) Verschieben(spiel, alt);
            try { Verschieben(neu, spiel); } catch (Exception) { if (gabEs && !Directory.Exists(spiel)) Verschieben(alt, spiel); throw; }
            try { File.SetAttributes(spiel, FileAttributes.Directory); } catch (Exception) { }
            if (!gabEs) return;
            // Eigene Dateien des Spielers im Spielordner (zum Beispiel Bildschirmfotos) ziehen mit um
            if (altVz != null)
            {
                var bekannt = new HashSet<string>(altVz.Dateien.Select(d => d.Pfad).Concat(new[] { VzDatei, FassungDatei }), StringComparer.OrdinalIgnoreCase);
                foreach (var f in Directory.EnumerateFiles(alt, "*", SearchOption.AllDirectories).ToList())
                {
                    var rel = f.Substring(alt.Length + 1).Replace('\\', '/'); var z = Path.Combine(spiel, Lokal(rel)); if (bekannt.Contains(rel) || File.Exists(z)) continue;
                    try { Directory.CreateDirectory(Path.GetDirectoryName(z)); File.Move(f, z); } catch (Exception e) { sys.Protokoll("Eigene Datei blieb zurück: " + rel + " " + e.Message); return; }
                }
            }
            Loeschen(alt);
        }

        /// <summary>In 0.1 lag das Spiel direkt im Zielordner: diese Dateien gehen weg, alles andere bleibt.</summary>
        void AltesRaeumen(string ziel, Installation i)
        {
            foreach (var d in i.Lose ? i.AlteDateien : i.AlteDateien.Concat(new[] { AlterName })) Weg(Path.Combine(ziel, Lokal(d)));
            foreach (var o in i.AlteDateien.Select(d => Path.GetDirectoryName(Lokal(d))).Where(o => !string.IsNullOrEmpty(o)).Distinct().OrderByDescending(o => o.Length)) for (var p = o; !string.IsNullOrEmpty(p); p = Path.GetDirectoryName(p)) try { var q = Path.Combine(ziel, p); if (Directory.Exists(q) && !Directory.EnumerateFileSystemEntries(q).Any()) Directory.Delete(q); } catch (Exception) { }
        }

        public void BelegSchreiben(string ordner, Auftrag a)
        {
            var alt = Finden(ordner); var p = Path.Combine(ordner, Beleg); if (alt != null && alt.Uralt) return;          // der alte Beleg gilt, bis das neue Spiel steht
            File.WriteAllText(FreiMachen(p), Json.Schreiben(new Dictionary<string, object> { { "format", 2 }, { "name", h.Name }, { "desktop", a.Desktop }, { "startmenue", a.Startmenue } }), new UTF8Encoding(false)); Verstecken(p);
        }
        static void FassungSchreiben(string spiel, Verzeichnis v) { var p = Path.Combine(spiel, FassungDatei); File.WriteAllText(FreiMachen(p), Json.Schreiben(new Dictionary<string, object> { { "version", v.Version }, { "exe", v.Exe }, { "kennung", v.Kennung } }), new UTF8Encoding(false)); Verstecken(p); }

        /// <summary>Legt den laufenden Launcher in den Zielordner, außer dort liegt schon ein neuerer.</summary>
        public void LauncherMitnehmen(Auftrag a, string ordner)
        {
            try
            {
                var p = Path.Combine(ordner, Beleg); if (File.Exists(p) && Json.Lesen(File.ReadAllText(p, Encoding.UTF8)) is Dictionary<string, object> o && o.Zahl("format") < 2) { File.Delete(FreiMachen(p)); BelegSchreiben(ordner, a); }
                if (string.IsNullOrEmpty(a.LauncherDatei) || !File.Exists(a.LauncherDatei)) return; var z = Path.Combine(ordner, LauncherName); if (string.Equals(Path.GetFullPath(a.LauncherDatei), Path.GetFullPath(z), StringComparison.OrdinalIgnoreCase)) return;
                if (File.Exists(z)) { string da = null; try { da = FileVersionInfo.GetVersionInfo(z).FileVersion; } catch (Exception) { } if (da != null && Vergleich(da, a.LauncherVersion) > 0) return; }
                try { Mehrmals(() => File.Copy(a.LauncherDatei, z, true), 4); }
                catch (Exception e) when (e is IOException || e is UnauthorizedAccessException)
                {
                    // Dort läuft gerade ein alter Launcher: umbenennen erlaubt Windows, überschreiben nicht
                    var weg = z + ".alt"; for (int i = 2; File.Exists(weg) && i < 9; i++) { try { File.Delete(weg); } catch (Exception) { weg = z + ".alt" + i; } } File.Move(z, weg); try { File.Copy(a.LauncherDatei, z); } catch (Exception) { File.Move(weg, z); throw; }
                }
                try { File.Delete(z + ":Zone.Identifier"); } catch (Exception) { }
            }
            catch (Exception e) { sys.Protokoll("Launcher nicht kopiert: " + e.Message); }
        }

        /// <summary>Virenscanner halten frische Dateien gern kurz fest: mehrmals versuchen.</summary>
        static void Mehrmals(Action tun, int mal = 12) { for (int i = 0; ; i++) try { tun(); return; } catch (Exception e) when (i < mal && (e is IOException || e is UnauthorizedAccessException)) { Thread.Sleep(80 + 60 * i); } }
        static void Verschieben(string von, string nach) { Mehrmals(() => Directory.Move(von, nach)); }
        void Weg(string datei, int mal = 4) { try { if (File.Exists(datei)) Mehrmals(() => { File.SetAttributes(datei, FileAttributes.Normal); File.Delete(datei); }, mal); } catch (Exception e) { sys.Protokoll("Nicht gelöscht: " + datei + " " + e.Message); } }
        void Loeschen(string ordner)
        {
            if (!Directory.Exists(ordner)) return;
            try { Mehrmals(() => { if (Directory.Exists(ordner)) { foreach (var f in Directory.EnumerateFiles(ordner, "*", SearchOption.AllDirectories)) File.SetAttributes(f, FileAttributes.Normal); Directory.Delete(ordner, true); } }); }
            catch (Exception e) { sys.Protokoll("Nicht gelöscht: " + ordner + " " + e.Message); }
        }

        // ------------------------------------------------------------ Merkzettel für das Fortsetzen

        /// <summary>Schreibt höchstens alle zwei Sekunden auf, welche Stücke schon liegen.</summary>
        sealed class Merker
        {
            readonly string p; readonly Verzeichnis v; readonly bool[] f; readonly object s = new object(); readonly Stopwatch t = Stopwatch.StartNew();
            public Merker(string ziel, Verzeichnis vz, bool[] fertig) { p = Path.Combine(ziel, StandDatei); v = vz; f = fertig; var g = Path.Combine(ziel, StandVz); File.WriteAllBytes(FreiMachen(g), v.Gepackt); Verstecken(g); Schreiben(); }
            public void Fertig(int i) { lock (s) { f[i] = true; if (t.ElapsedMilliseconds < 2000) return; } Schreiben(); }
            public void Schreiben()
            {
                lock (s)
                    try
                    {
                        t.Restart(); var b = new byte[(f.Length + 7) / 8]; for (int i = 0; i < f.Length; i++) if (f[i]) b[i >> 3] |= (byte)(1 << (i & 7));
                        File.WriteAllText(FreiMachen(p + ".neu"), Json.Schreiben(new Dictionary<string, object> { { "kennung", v.Kennung }, { "fertig", Convert.ToBase64String(b) } })); File.Copy(p + ".neu", FreiMachen(p), true); File.Delete(p + ".neu"); Verstecken(p);
                    }
                    catch (IOException) { } catch (UnauthorizedAccessException) { }              // nur ein Merkzettel, der nächste Versuch kommt gleich
            }
        }
        static bool[] LiesStand(string datei, string kennung, int anzahl)
        {
            var o = Json.Lesen(File.ReadAllText(datei, Encoding.UTF8)) as Dictionary<string, object>; if (o == null || o.Hole("kennung", "") != kennung) return null;
            var b = Convert.FromBase64String(o.Hole("fertig", "")); var f = new bool[anzahl]; for (int i = 0; i < anzahl && i >> 3 < b.Length; i++) f[i] = (b[i >> 3] >> (i & 7) & 1) != 0; return f;
        }
        /// <summary>Welche Stücke dieser Version liegen schon? Ein angefangener Download einer anderen Version wird zum Vorrat.</summary>
        bool[] StandLesen(string ziel, Verzeichnis v, List<Vorrat> vorraete)
        {
            string neu = Path.Combine(ziel, NeuOrdner), rest = Path.Combine(ziel, RestOrdner), stand = Path.Combine(ziel, StandDatei), vz = Path.Combine(ziel, StandVz), rs = Path.Combine(ziel, RestStand), rv = Path.Combine(ziel, RestVz);
            bool[] f = null;
            if (Directory.Exists(neu))
            {
                try { if (File.Exists(stand)) f = LiesStand(stand, v.Kennung, v.Stuecke.Length); } catch (Exception e) { sys.Protokoll("Merkzettel unlesbar: " + e.Message); }
                if (f == null && File.Exists(stand) && File.Exists(vz)) { Loeschen(rest); Weg(rs); Weg(rv); try { Verschieben(neu, rest); File.Move(stand, rs); File.Move(vz, rv); } catch (IOException e) { sys.Protokoll("Rest: " + e.Message); } }
                if (f == null) Loeschen(neu);
            }
            try { if (Directory.Exists(rest)) { var b = File.ReadAllBytes(rv); var r = Verzeichnis.Lesen(b); var d = LiesStand(rs, r.Kennung, r.Stuecke.Length); if (d != null) vorraete.Add(new Vorrat { Ordner = rest, V = r, Da = d }); } } catch (Exception e) { sys.Protokoll("Rest unbrauchbar: " + e.Message); Loeschen(rest); }
            return f ?? new bool[v.Stuecke.Length];
        }

        // ------------------------------------------------------------ Entfernen

        public string SpielstandOrdner(string name) { return string.IsNullOrWhiteSpace(name) ? null : Path.Combine(sys.AppDaten, "Godot", "app_userdata", Manifest.Sicher(name)); }

        /// <summary>Entfernt nur, was der Launcher selbst angelegt hat. Spielstände (Ordnername) nur, wenn es ausdrücklich gewünscht ist.</summary>
        public void Deinstallieren(string ordner, string spielstand)
        {
            var i = Finden(ordner) ?? Annehmen(Suche.Genau(ordner, sys)); if (i == null && !Angefangen(ordner)) throw new SetupFehler(Grund.KeineInstallation, "Hier ist kein ZWEITAKT installiert.", "Es gibt nichts zu entfernen.");
            NichtLaufend(i); Melde(Phase.Pruefen, .05, "Das Spiel wird entfernt"); var spiel = Path.Combine(ordner, SpielOrdner); var weg = Path.Combine(ordner, AltOrdner); Loeschen(weg);
            try
            {
                if (i != null && i.Uralt) { AltesRaeumen(ordner, i); }
                else if (Directory.Exists(spiel))
                {
                    var v = LiesVz(i); var bekannt = v == null ? null : new HashSet<string>(v.Dateien.Select(d => d.Pfad).Concat(new[] { VzDatei, FassungDatei }), StringComparer.OrdinalIgnoreCase);
                    var fremd = bekannt == null ? new List<string>() : Directory.EnumerateFiles(spiel, "*", SearchOption.AllDirectories).Where(f => !bekannt.Contains(f.Substring(spiel.Length + 1).Replace('\\', '/'))).ToList();
                    Verschieben(spiel, weg); foreach (var f in fremd) { var z = Path.Combine(spiel, f.Substring(spiel.Length + 1)); Directory.CreateDirectory(Path.GetDirectoryName(z)); File.Move(Path.Combine(weg, f.Substring(spiel.Length + 1)), z); }
                    if (fremd.Count > 0) sys.Protokoll("Eigene Dateien im Spielordner bleiben liegen: " + spiel);
                }
                sys.Austragen(); if (i != null && i.Lose) { Melde(Phase.Fertig, 1, "Entfernt"); return; }          // lag lose zwischen fremden Dateien: nur das Spiel selbst geht weg
                Melde(Phase.Einrichten, .5, "Dateien werden gelöscht"); Loeschen(weg); Loeschen(Path.Combine(ordner, NeuOrdner)); Loeschen(Path.Combine(ordner, RestOrdner)); foreach (var d in Eigenes) Weg(Path.Combine(ordner, d), 20);
                try { if (!Directory.EnumerateFileSystemEntries(ordner).Any()) Directory.Delete(ordner); } catch (IOException) { }
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { throw new SetupFehler(Grund.KeinZugriff, "Der Spielordner ist gerade in Benutzung.", "Schließe das Spiel und alle Fenster, die den Ordner zeigen. Klicke dann auf \u201eNochmal\u201c.", e); }
            var s = SpielstandOrdner(spielstand); if (s != null) { Loeschen(s); sys.Protokoll("Spielstände gelöscht"); }
            Melde(Phase.Fertig, 1, "Entfernt");
        }

        // ------------------------------------------------------------ Fortschritt

        readonly object schloss = new object(); long geladen, ladeGesamt, arbeit, arbeitGesamt; double sockel; volatile bool wartet; Phase phase;
        readonly Queue<KeyValuePair<double, long>> messung = new Queue<KeyValuePair<double, long>>(); readonly Stopwatch uhr = Stopwatch.StartNew(); double zuletzt = -1, tempo;

        /// <summary>Was ist zu tun? Kopieren zählt ein Zwölftel von Laden, so läuft der Balken gleichmäßig.</summary>
        void Rechnung(Verzeichnis v, bool[] fertig, List<int> kopieren, List<KeyValuePair<int, long>>[] orte)
        {
            var k = new HashSet<int>(kopieren);
            lock (schloss)
            {
                long da = 0, gesamt = 0; for (int i = 0; i < fertig.Length; i++) { if (orte[i] == null || k.Contains(i)) continue; if (fertig[i]) { if (!uebernommen.Contains(i)) { da += v.Stuecke[i].Gepackt; gesamt += v.Stuecke[i].Gepackt; } } else gesamt += v.Stuecke[i].Gepackt; }
                if (kopieren.Count > 0) { foreach (var i in kopieren) uebernommen.Add(i); arbeitGesamt = kopieren.Sum(i => (long)v.Stuecke[i].Roh); arbeit = 0; }
                geladen = da; ladeGesamt = gesamt; sockel = 0; messung.Clear(); tempo = 0;
            }
        }
        readonly HashSet<int> uebernommen = new HashSet<int>();
        void Neustart() { lock (schloss) { messung.Clear(); tempo = 0; } wartet = false; }
        void Geladen(long n) { if (n == 0) return; lock (schloss) geladen += n; Melde(phase, -1, null, true); }
        void Uebernommen(long n) { lock (schloss) arbeit += n; Melde(phase, -1, "Vorhandene Dateien werden übernommen", true); }
        void MeldeWarten() { wartet = true; Melde(phase, -1, "Keine Verbindung. Es geht von allein weiter, sobald das Internet wieder da ist"); }

        void Melde(Phase p, double anteil, string text, bool sparsam = false)
        {
            Fortschritt f;
            lock (schloss)
            {
                double t = uhr.Elapsed.TotalSeconds; if (sparsam && t - zuletzt < .08) return; zuletzt = t; phase = p;
                if (messung.Count == 0 || geladen < messung.Last().Value - (4 << 20)) messung.Clear(); messung.Enqueue(new KeyValuePair<double, long>(t, geladen)); while (messung.Count > 2 && t - messung.Peek().Key > 6) messung.Dequeue();
                double dt = t - messung.Peek().Key, x = anteil; if (dt > .4) tempo = Math.Max(0, (geladen - messung.Peek().Value) / dt);
                if (x < 0) { double k = arbeitGesamt / 12.0, g = k + ladeGesamt; x = g <= 0 ? sockel : sockel + (.985 - sockel) * (arbeit / 12.0 + geladen) / g; }
                f = new Fortschritt { Phase = p, Anteil = Math.Max(0, Math.Min(1, x)), Geladen = Math.Max(0, geladen), Gesamt = ladeGesamt, Tempo = quelle != null && quelle.AusOrdner ? 0 : tempo, AusOrdner = quelle != null && quelle.AusOrdner, Wartet = wartet && p == Phase.Laden };
                if (!f.AusOrdner && !wartet && tempo > 1000 && p == Phase.Laden && dt > 1.5) f.Rest = TimeSpan.FromSeconds((ladeGesamt - geladen) / tempo);
                f.Text = text ?? (wartet && p == Phase.Laden ? "Keine Verbindung. Es geht von allein weiter, sobald das Internet wieder da ist" : p == Phase.Laden ? "Das Spiel wird geladen" : p == Phase.Pruefen ? "Alles wird geprüft" : "Das Spiel wird eingerichtet");
            }
            melden(f);
        }
    }
}
