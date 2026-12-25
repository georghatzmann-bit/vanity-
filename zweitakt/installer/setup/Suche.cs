// Findet jedes ZWEITAKT auf diesem PC, auch wenn es ein alter Installer angelegt hat, wenn der Ordner kopiert wurde oder vom USB-Stick kommt.
// Woran es erkannt wird: am Beleg (.zweitakt.json) oder, wenn der fehlt, an den Spieldateien selbst.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;

namespace ZweitaktSetup
{
    public static class Suche
    {
        public const string Exe = "ZweitaktHeimsheim.exe"; const string Pck = "ZweitaktHeimsheim.pck";

        /// <summary>Liegt genau in diesem Ordner ein Spiel? Mit Beleg, als Ordner mit spiel/ darin oder das Spiel direkt (so lag 0.1).</summary>
        public static Installation Genau(string ordner, ISystem sys)
        {
            try
            {
                if (string.IsNullOrWhiteSpace(ordner)) return null; ordner = Einrichter.Voll(ordner); if (!Directory.Exists(ordner)) return null; var i = Einrichter.Finden(ordner); if (i != null) return i;
                var innen = Path.Combine(ordner, Einrichter.SpielOrdner); if (File.Exists(Path.Combine(innen, Exe))) return new Installation { Ordner = ordner, Spiel = innen, Exe = Exe, Kennung = "", Lose = true, Desktop = true, Startmenue = true, Version = Version(innen, sys) };
                if (!File.Exists(Path.Combine(ordner, Exe))) return null;
                // Jemand hat den Ordner spiel/ selbst gewählt: gemeint ist der darüber, wenn der uns gehört
                if (string.Equals(Path.GetFileName(ordner), Einrichter.SpielOrdner, StringComparison.OrdinalIgnoreCase)) { i = Einrichter.Finden(Path.GetDirectoryName(ordner)); if (i != null) return i; }
                i = new Installation { Ordner = ordner, Spiel = ordner, Exe = Exe, Kennung = "", Lose = true, Desktop = true, Startmenue = true, Uralt = true, Version = Version(ordner, sys) }; foreach (var d in new[] { Exe, Pck, "ZweitaktHeimsheim.console.exe" }) if (File.Exists(Path.Combine(ordner, d))) i.AlteDateien.Add(d); return i;
            }
            catch (Exception) { return null; }
        }

        /// <summary>Die Version steht in .fassung.json, sonst in der Spiel-EXE. "0.0.0" = unbekannt oder unvollständig, dann hilft Aktualisieren.</summary>
        static string Version(string spiel, ISystem sys)
        {
            if (!File.Exists(Path.Combine(spiel, Pck))) return "0.0.0";
            try { var v = (Json.Lesen(File.ReadAllText(Path.Combine(spiel, ".fassung.json"))) as Dictionary<string, object>).Hole("version", ""); if (Einrichter.Zahlen(v) > new Version(0, 0, 0, 0)) return v; } catch (Exception) { }
            var z = Einrichter.Zahlen(sys.DateiVersion(Path.Combine(spiel, Exe))); return z.ToString(3);
        }

        /// <summary>Wie Genau, dazu bis zu zwei Ebenen darunter: beim Entpacken entsteht gern ein Ordner im Ordner.</summary>
        public static Installation Erkennen(string ordner, ISystem sys, int tiefe = 2)
        {
            var i = Genau(ordner, sys); if (i != null || tiefe <= 0 || string.IsNullOrWhiteSpace(ordner)) return i;
            foreach (var d in Unter(ordner).Take(300)) { i = Erkennen(d, sys, tiefe - 1); if (i != null) return i; } return null;
        }
        static List<string> Unter(string ordner) { try { return Directory.EnumerateDirectories(Einrichter.Voll(ordner)).Where(d => { try { return (File.GetAttributes(d) & (FileAttributes.ReparsePoint | FileAttributes.System)) == 0; } catch (Exception) { return false; } }).OrderBy(d => d.IndexOf("zweitakt", StringComparison.OrdinalIgnoreCase) >= 0 ? 0 : 1).ToList(); } catch (Exception) { return new List<string>(); } }

        /// <summary>Alle Spiele auf diesem PC, das wahrscheinlichste zuerst. An großen Orten (Downloads, Laufwerk) wird nur in Ordner geschaut, die nach dem Spiel klingen. Nach zeitMs ist Schluss.</summary>
        public static List<Installation> Alle(IEnumerable<Fundort> orte, ISystem sys, int zeitMs = 4000)
        {
            var aus = new List<Installation>(); var uhr = Stopwatch.StartNew(); var gesehen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var o in orte)
            {
                if (uhr.ElapsedMilliseconds > zeitMs) { sys.Protokoll("Suche: Zeit ist um bei " + o.Woher); break; } if (string.IsNullOrWhiteSpace(o.Ordner)) continue;
                try
                {
                    var i = Genau(o.Ordner, sys); if (i != null) Dazu(aus, gesehen, i, o.Woher);
                    if (o.Tief) foreach (var d in Unter(o.Ordner).Where(d => Path.GetFileName(d).IndexOf("zweitakt", StringComparison.OrdinalIgnoreCase) >= 0).Take(12)) { i = Erkennen(d, sys, 1); if (i != null) Dazu(aus, gesehen, i, o.Woher); }
                }
                catch (Exception e) { sys.Protokoll("Suche: " + o.Woher + ": " + e.Message); }
            }
            if (aus.Count > 0) sys.Protokoll("Gefunden: " + string.Join(", ", aus.Select(i => i.Version + (i.Lose ? " (Kopie)" : i.Uralt ? " (alter Installer)" : "") + " " + i.Woher))); return aus;
        }
        static void Dazu(List<Installation> l, HashSet<string> gesehen, Installation i, string woher) { if (gesehen.Add(Einrichter.Voll(i.Ordner))) { i.Woher = woher; l.Add(i); } }
    }
}
