// Was es zu holen gibt: manifest.json (klein, feste Adresse) und das Stück-Verzeichnis einer Version. Geschrieben werden beide von tools/ablage.py.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace ZweitaktSetup
{
    /// <summary>paket.json: die einzige Stelle mit der Adresse. Steckt im Launcher.</summary>
    public sealed class Herkunft
    {
        public string Name = "ZWEITAKT: HEIMSHEIM", Exe = "ZweitaktHeimsheim.exe", Spielstand = "ZWEITAKT- HEIMSHEIM", Basis = "", Fest = "zweitakt", Zweite = "", Seite = "", Launcher = "0.0.0";
        public static Herkunft Lesen(string json)
        {
            var o = Json.Lesen(json) as Dictionary<string, object>; if (o == null) throw new FormatException("paket.json ist kein Objekt"); var v = new Herkunft();
            return new Herkunft { Name = o.Hole("name", v.Name), Exe = o.Hole("exe", v.Exe), Basis = o.Hole("basis", "").TrimEnd('/'), Fest = o.Hole("fest", v.Fest), Zweite = o.Hole("zweite", "").TrimEnd('/'), Seite = o.Hole("seite", ""), Launcher = o.Hole("launcher", v.Launcher) };
        }
    }

    /// <summary>Neuigkeiten einer Version. Bild = Name einer Datei aus Manifest.Zusatz oder leer.</summary>
    public sealed class Neues { public string Version = "", Datum = "", Bild = ""; public List<string> Punkte = new List<string>(); }
    /// <summary>Eine größere Datei für die Oberfläche (Bild, Film), die der Launcher bei Bedarf nachlädt.</summary>
    public sealed class Zusatzdatei { public string Name, Sha; public long Groesse; }

    /// <summary>manifest.json: welche Version es gibt, was neu ist, Prüfsummen von Verzeichnis und Launcher.</summary>
    public sealed class Manifest
    {
        public const int Fassung = 2;
        public string Name, Version, Datum, Exe, Spielstand, Ordner, VzName, VzSha, LauncherName, LauncherVersion, LauncherSha;
        public long VzGroesse, Download, Entpackt, LauncherGroesse;
        public List<Neues> Neu = new List<Neues>(); public List<Zusatzdatei> Zusatz = new List<Zusatzdatei>();

        public static Manifest Lesen(string json)
        {
            var o = Json.Lesen(json) as Dictionary<string, object>; if (o == null) throw new FormatException("manifest.json ist kein Objekt");
            if (o.Zahl("format") > Fassung) throw new NeuereFassung();
            var v = o.Hole("verzeichnis", new Dictionary<string, object>()); var l = o.Hole("launcher", new Dictionary<string, object>());
            var m = new Manifest
            {
                Name = o.Hole("name", ""), Version = o.Hole("version", ""), Datum = o.Hole("datum", ""), Exe = Sicher(o.Hole("exe", "")), Spielstand = o.Hole("spielstand", ""), Ordner = o.Hole("ordner", ""), Download = o.Zahl("download"), Entpackt = o.Zahl("entpackt"),
                VzName = Dateiname(v.Hole("name", "")), VzGroesse = v.Zahl("groesse"), VzSha = Pruefsumme(v.Hole("sha256", "")),
                LauncherName = Dateiname(l.Hole("name", "")), LauncherVersion = l.Hole("version", "0.0.0"), LauncherGroesse = l.Zahl("groesse"), LauncherSha = Pruefsumme(l.Hole("sha256", "")),
            };
            if (!Regex.IsMatch(m.Version, @"^\d+(\.\d+){1,3}$")) throw new FormatException("manifest.json: Version fehlt"); if (!Regex.IsMatch(m.Ordner, @"^zweitakt[A-Za-z0-9._-]*$")) throw new FormatException("manifest.json: Ordner fehlt");
            foreach (var n in o.Hole("neu", new List<object>()).OfType<Dictionary<string, object>>()) m.Neu.Add(new Neues { Version = n.Hole("version", ""), Datum = n.Hole("datum", ""), Bild = n.Hole("bild", ""), Punkte = n.Hole("punkte", new List<object>()).OfType<string>().ToList() });
            foreach (var z in o.Hole("zusatz", new List<object>()).OfType<Dictionary<string, object>>()) try { m.Zusatz.Add(new Zusatzdatei { Name = Dateiname(z.Hole("name", "")), Groesse = z.Zahl("groesse"), Sha = Pruefsumme(z.Hole("sha256", "")) }); } catch (FormatException) { }
            return m;
        }

        /// <summary>Liest nur die Angaben zum Launcher. Das geht auch, wenn die Ablage schon ein neueres Format hat: dann holt sich der alte Launcher erst den neuen.</summary>
        public static Manifest NurLauncher(string json)
        {
            try { var l = (Json.Lesen(json) as Dictionary<string, object>).Hole("launcher", new Dictionary<string, object>()); return new Manifest { LauncherName = Dateiname(l.Hole("name", "")), LauncherVersion = l.Hole("version", "0.0.0"), LauncherGroesse = l.Zahl("groesse"), LauncherSha = Pruefsumme(l.Hole("sha256", "")) }; } catch (Exception) { return null; }
        }

        /// <summary>Pfade aus dem Paket dürfen den Spielordner nie verlassen.</summary>
        public static string Sicher(string pfad)
        {
            var p = (pfad ?? "").Replace('\\', '/');
            if (p.Length == 0 || p.Length > 200 || p.StartsWith("/") || p.IndexOfAny(new[] { ':', '*', '?', '"', '<', '>', '|', '\0' }) >= 0 || p.Split('/').Any(s => s.Length == 0 || s.Trim('.', ' ').Length == 0 || s.EndsWith(".") || s.EndsWith(" ") || s.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase))) throw new FormatException("Unsicherer Pfad im Paket: " + pfad);
            return p;
        }
        public static string Dateiname(string n) { if (!Regex.IsMatch(n ?? "", @"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,120}$")) throw new FormatException("Unsicherer Dateiname im Paket: " + n); return n; }
        public static string Pruefsumme(string s) { s = (s ?? "").ToLowerInvariant(); if (!Regex.IsMatch(s, "^[0-9a-f]{64}$")) throw new FormatException("Prüfsumme fehlt im Paket"); return s; }
    }
    /// <summary>Die Ablage ist neuer als dieser Launcher.</summary>
    public sealed class NeuereFassung : Exception { public NeuereFassung() : base("Die Ablage hat eine neuere Fassung") { } }

    public struct Stueck { public int Roh, Sammel, Gepackt, Art; public long Ab; public string Sha; }
    public sealed class Datei { public string Pfad; public long Groesse; public int[] Stuecke; }
    public sealed class Sammeldatei { public string Name; public long Groesse; }

    /// <summary>Welche Datei aus welchen Stücken besteht und wo jedes Stück in den Sammeldateien liegt.</summary>
    public sealed class Verzeichnis
    {
        public const int StueckHoechstens = 4 << 20;
        public string Version, Exe, Ordner, Kennung; public byte[] Gepackt;
        public List<Sammeldatei> Sammel = new List<Sammeldatei>(); public Stueck[] Stuecke; public List<Datei> Dateien = new List<Datei>();
        public long Groesse { get { return Dateien.Sum(d => d.Groesse); } }

        public static Verzeichnis Lesen(byte[] gz)
        {
            var aus = new MemoryStream(); using (var g = new GZipStream(new MemoryStream(gz), CompressionMode.Decompress)) { var p = new byte[1 << 16]; int n; while ((n = g.Read(p, 0, p.Length)) > 0) { aus.Write(p, 0, n); if (aus.Length > 200 << 20) throw new FormatException("Verzeichnis ist zu groß"); } }
            var o = Json.Lesen(Encoding.UTF8.GetString(aus.GetBuffer(), 0, (int)aus.Length)) as Dictionary<string, object>; if (o == null || o.Zahl("format") != Manifest.Fassung) throw new FormatException("Verzeichnis hat ein unbekanntes Format");
            var v = new Verzeichnis { Version = o.Hole("version", "0.0.0"), Exe = Manifest.Sicher(o.Hole("exe", "")), Ordner = o.Hole("ordner", ""), Kennung = Hash.Von(gz), Gepackt = gz };
            foreach (var s in o.Hole("sammel", new List<object>()).OfType<Dictionary<string, object>>()) v.Sammel.Add(new Sammeldatei { Name = Manifest.Dateiname(s.Hole("name", "")), Groesse = s.Zahl("groesse") });
            var l = o.Hole("stuecke", new List<object>()); v.Stuecke = new Stueck[l.Count];
            for (int i = 0; i < l.Count; i++)
            {
                var x = l[i] as List<object>; if (x == null || x.Count != 6) throw new FormatException("Verzeichnis: Stück " + i);
                var s = new Stueck { Roh = (int)(double)x[0], Sammel = (int)(double)x[1], Ab = (long)(double)x[2], Gepackt = (int)(double)x[3], Art = (int)(double)x[4], Sha = Manifest.Pruefsumme(x[5] as string) };
                if (s.Roh <= 0 || s.Roh > StueckHoechstens || s.Gepackt <= 0 || s.Gepackt > StueckHoechstens || s.Sammel < 0 || s.Sammel >= v.Sammel.Count || s.Ab < 0 || s.Ab + s.Gepackt > v.Sammel[s.Sammel].Groesse) throw new FormatException("Verzeichnis: Stück " + i + " liegt falsch");
                v.Stuecke[i] = s;
            }
            var namen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var d in o.Hole("dateien", new List<object>()).OfType<Dictionary<string, object>>())
            {
                var y = new Datei { Pfad = Manifest.Sicher(d.Hole("pfad", "")), Groesse = d.Zahl("groesse"), Stuecke = d.Hole("stuecke", new List<object>()).OfType<double>().Select(z => (int)z).ToArray() };
                if (!namen.Add(y.Pfad) || y.Stuecke.Any(z => z < 0 || z >= l.Count) || y.Stuecke.Sum(z => (long)v.Stuecke[z].Roh) != y.Groesse) throw new FormatException("Verzeichnis: Größe passt nicht bei " + y.Pfad);
                v.Dateien.Add(y);
            }
            if (!namen.Contains(v.Exe)) throw new FormatException("Verzeichnis: das Spiel fehlt");
            return v;
        }
    }

    public static class Hash
    {
#pragma warning disable SYSLIB0021   // im .NET Framework ist das die schnelle Fassung aus Windows, SHA256.Create() rechnet dort selbst und ist viel langsamer
        public static SHA256 Neu() { return new SHA256CryptoServiceProvider(); }
#pragma warning restore SYSLIB0021
        public static string Hex(byte[] b) { var s = new char[b.Length * 2]; for (int i = 0; i < b.Length; i++) { s[2 * i] = "0123456789abcdef"[b[i] >> 4]; s[2 * i + 1] = "0123456789abcdef"[b[i] & 15]; } return new string(s); }
        public static string Von(byte[] b) { using (var h = Neu()) return Hex(h.ComputeHash(b)); }
    }
}
