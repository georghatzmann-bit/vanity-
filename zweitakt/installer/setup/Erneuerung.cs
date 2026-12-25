// Der Launcher erneuert sich selbst. Normal legt er die neue Datei an seinen eigenen Platz. Geht das nicht (schreibgeschützt, OneDrive oder Virenschutz hält sie fest),
// bleibt sie in der eigenen Ablage unter %LOCALAPPDATA% liegen, und der alte Launcher startet ab dann immer gleich die neue.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    public sealed class Erneuerung
    {
        readonly string selbst, version, ablage; readonly ISystem sys;
        /// <summary>So oft wird bei einer festgehaltenen Datei neu versucht.</summary>
        public int Versuche = 8;
        /// <summary>Hat der letzte Tausch am eigenen Platz geklappt?</summary>
        public bool AmPlatz { get; private set; }
        public Erneuerung(string selbstDatei, string eigeneVersion, string launcherOrdner, ISystem system) { selbst = selbstDatei; version = eigeneVersion; ablage = Path.Combine(launcherOrdner, "neu"); sys = system; }

        string Merkzettel { get { return Path.Combine(ablage, "bereit.json"); } }

        /// <summary>Liegt in der eigenen Ablage schon ein neuerer, geprüfter Launcher? Dann soll der laufen.</summary>
        public string Bereit()
        {
            try
            {
                if (!File.Exists(Merkzettel)) return null; var o = Json.Lesen(File.ReadAllText(Merkzettel, Encoding.UTF8)) as Dictionary<string, object>; var v = o.Hole("version", ""); var p = Path.Combine(ablage, v, Einrichter.LauncherName);
                if (Einrichter.Zahlen(v).ToString(3) != v || Einrichter.Vergleich(v, version) <= 0 || string.Equals(p, selbst, StringComparison.OrdinalIgnoreCase) || !File.Exists(p)) return null; return Hash.Von(File.ReadAllBytes(p)) == o.Hole("sha256", "") ? p : null;
            }
            catch (Exception e) { sys.Protokoll("Launcher-Ablage: " + e.Message); return null; }
        }

        /// <summary>Holt den neuen Launcher und stellt ihn bereit. Gibt die Datei zurück, die ab jetzt gestartet werden soll.</summary>
        public async Task<string> Holen(Einrichter e, Manifest m, CancellationToken ct)
        {
            AmPlatz = false; var v = Einrichter.Zahlen(m.LauncherVersion).ToString(3); var o = Path.Combine(ablage, v); var p = Path.Combine(o, Einrichter.LauncherName);
            try { Directory.CreateDirectory(o); }
            catch (Exception x) { sys.Protokoll("Launcher-Ablage: " + x.Message); o = Path.Combine(Path.GetTempPath(), "ZWEITAKT-Launcher-neu-" + v); Directory.CreateDirectory(o); p = Path.Combine(o, Einrichter.LauncherName); }
            bool da = false; try { da = File.Exists(p) && Hash.Von(File.ReadAllBytes(p)) == m.LauncherSha; } catch (IOException) { }
            if (!da)
            {
                await e.LauncherHolen(m, p + ".teil", ct).ConfigureAwait(false); await Mehrmals(() => { if (File.Exists(p)) File.Delete(p); File.Move(p + ".teil", p); }, ct).ConfigureAwait(false);
                if (Hash.Von(File.ReadAllBytes(p)) != m.LauncherSha) throw new IOException("Der neue Launcher wurde auf der Platte verändert");
            }
            try { if (p.StartsWith(ablage, StringComparison.OrdinalIgnoreCase)) File.WriteAllText(Merkzettel, Json.Schreiben(new Dictionary<string, object> { { "version", v }, { "sha256", m.LauncherSha } }), new UTF8Encoding(false)); } catch (Exception x) { sys.Protokoll("Launcher-Merkzettel: " + x.Message); }
            // Und an den eigenen Platz: Windows erlaubt das Umbenennen einer laufenden EXE, das Überschreiben und Löschen nicht
            try { await Mehrmals(() => Tauschen(p), ct).ConfigureAwait(false); AmPlatz = true; return selbst; }
            catch (OperationCanceledException) { throw; } catch (Exception x) { sys.Protokoll("Launcher am eigenen Platz geht nicht (" + x.Message + "), er startet ab jetzt aus der Ablage"); return p; }
        }

        void Tauschen(string neu)
        {
            var frisch = selbst + ".neu"; if (File.Exists(frisch)) File.Delete(frisch); File.Copy(neu, frisch); string alt = null;
            try
            {
                for (int i = 1; i < 9; i++) { alt = selbst + ".alt" + (i == 1 ? "" : i.ToString()); if (!File.Exists(alt)) break; try { File.Delete(alt); break; } catch (Exception) { } }          // ein noch laufender früherer Launcher hält seine Datei fest: nächster Name
                File.Move(selbst, alt); try { File.Move(frisch, selbst); } catch (Exception) { File.Move(alt, selbst); throw; }
            }
            catch (Exception) { try { File.Delete(frisch); } catch (Exception) { } throw; }
            try { File.Delete(selbst + ":Zone.Identifier"); } catch (Exception) { }
        }

        /// <summary>Dieser Launcher läuft aus der eigenen Ablage. Lässt sich die alte Datei, die der Spieler anklickt, inzwischen doch ersetzen, wird das nachgeholt.</summary>
        public bool Nachziehen(string original)
        {
            try
            {
                if (string.IsNullOrEmpty(original) || !File.Exists(original) || string.Equals(original, selbst, StringComparison.OrdinalIgnoreCase) || !selbst.StartsWith(ablage, StringComparison.OrdinalIgnoreCase) || Einrichter.Vergleich(sys.DateiVersion(original), version) >= 0) return false;
                for (int i = 0; ; i++) try { new Erneuerung(original, version, Path.GetDirectoryName(ablage), sys).Tauschen(selbst); sys.Protokoll("Der angeklickte Launcher ist jetzt auch neu"); return true; } catch (Exception) when (i < 3) { Thread.Sleep(700); }
            }
            catch (Exception e) { sys.Protokoll("Der angeklickte Launcher bleibt alt: " + e.Message); return false; }
        }

        async Task Mehrmals(Action tun, CancellationToken ct) { for (int i = 0; ; i++) { try { tun(); return; } catch (Exception x) when (i < Versuche && (x is IOException || x is UnauthorizedAccessException)) { } await Task.Delay(60 + 90 * i, ct).ConfigureAwait(false); } }

        /// <summary>Beim Öffnen: umbenannte alte Fassungen neben dem Launcher und überholte in der Ablage löschen.</summary>
        public void Aufraeumen()
        {
            try
            {
                var o = Path.GetDirectoryName(selbst); foreach (var f in Directory.GetFiles(o, Path.GetFileName(selbst) + ".alt*").Concat(Directory.GetFiles(o, Path.GetFileName(selbst) + ".neu"))) for (int i = 0; i < 12; i++) try { File.Delete(f); break; } catch (Exception) { Thread.Sleep(250); }
                if (Directory.Exists(ablage)) foreach (var d in Directory.GetDirectories(ablage)) if (Einrichter.Vergleich(Path.GetFileName(d), version) < 0) try { Directory.Delete(d, true); } catch (Exception) { }
            }
            catch (Exception e) { sys.Protokoll("Aufräumen: " + e.Message); }
        }
    }
}
