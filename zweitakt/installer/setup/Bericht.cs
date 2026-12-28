// "Bericht kopieren": Protokoll und Lage in einem Text, den man einem Freund schicken kann. Ohne Benutzername, ohne Ordnernamen, ohne fremde Adressen.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace ZweitaktSetup
{
    public static class Bericht
    {
        static readonly string[] Unsere = { "github.com", "githubusercontent.com", "msftconnecttest.com" };
        static readonly HashSet<string> Endungen = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "json", "bin", "exe", "pck", "gz", "txt", "log", "dll", "neu", "alt", "teil", "cs", "png", "jpg", "lnk", "zip", "net", "xaml" };

        /// <summary>Von einem Pfad bleiben nur das Laufwerk und Namen, die der Launcher selbst vergibt.</summary>
        static string Pfad(string p)
        {
            var lw = Regex.Match(p, @"^[A-Za-z]:"); var bekannt = p.Split('\\', '/').Where(t => Regex.IsMatch(t, @"^(ZWEITAKT-Launcher( \(\d+\))?\.exe(\.(alt\d?|neu))?|ZWEITAKT-Setup\.exe|ZweitaktHeimsheim(\.exe|\.pck)?|spiel(\.neu|\.alt|\.rest)?|\.zweitakt\.json|\.laden\.(json|gz)|Program Files( \(x86\))?|manifest\.json|launcher\.json)$", RegexOptions.IgnoreCase));
            return "<" + (lw.Success ? lw.Value : "Ordner") + @"\…" + string.Concat(bekannt.Select(b => "\\" + b)) + ">";
        }

        /// <summary>Entfernt alles Persönliche. namen = Benutzer, PC-Name und was sonst nie drinstehen darf.</summary>
        public static string Saeubern(string text, IEnumerable<string> namen)
        {
            var aus = new StringBuilder();
            foreach (var roh in (text ?? "").Replace("\r", "").Split('\n'))
            {
                var z = Regex.Replace(roh, "([\"'\u201e\u201a])((?:[A-Za-z]:[\\\\/]|\\\\\\\\|/(?:home|Users|root|tmp)/)[^\"\u201c]*?)([\"'\u201c\u2018](?=[\\s.,;:)]|$))", m => m.Groups[1].Value + Pfad(m.Groups[2].Value) + m.Groups[3].Value);          // in Anführungszeichen: bis zum Ende der Anführung
                z = Regex.Replace(z, @"file:/+\S+", "<Ordner>"); z = Regex.Replace(z, @"(?<![<\w])(?:[A-Za-z]:[\\/]|\\\\[^\s\\]|/(?:home|Users|root|tmp)/)[^""<>|]*", m => Pfad(m.Value));          // sonst bis zum Zeilenende, denn Ordnernamen dürfen Leerzeichen haben
                z = Regex.Replace(z, @"[\w.+-]+@[\w-]+\.[\w.-]+", "<Adresse>"); z = Regex.Replace(z, @"\b(?!127\.)(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b(?=:\d|[\s,)\]]|$)", m => m.Groups.Cast<Group>().Skip(1).All(g => int.Parse(g.Value) < 256) && int.Parse(m.Groups[1].Value) > 9 ? "<Adresse>" : m.Value); z = Regex.Replace(z, @"\[?\b(?:[0-9a-f]{1,4}:){3,7}[0-9a-f]{0,4}\b\]?", m => "<Adresse>", RegexOptions.IgnoreCase);
                z = Regex.Replace(z, @"\b(?:[a-z0-9_-]+\.)+([a-z]{2,24})\b", m => Endungen.Contains(m.Groups[1].Value) || Unsere.Any(u => m.Value.Equals(u, StringComparison.OrdinalIgnoreCase) || m.Value.EndsWith("." + u, StringComparison.OrdinalIgnoreCase)) || Regex.IsMatch(m.Value, @"^(System|Microsoft|MS|ZweitaktSetup|Windows)\.") ? m.Value : "<Adresse>", RegexOptions.IgnoreCase);
                z = Regex.Replace(z, @"\?[^\s""]{12,}", "?…");
                foreach (var n in (namen ?? new string[0]).Where(n => n != null && n.Trim().Length >= 2).OrderByDescending(n => n.Length)) z = Regex.Replace(z, (char.IsLetterOrDigit(n.Trim()[0]) ? @"(?<![\p{L}\d])" : "") + Regex.Escape(n.Trim()) + (n.Trim().Length > 3 ? "" : @"(?![\p{L}\d])"), "<Name>", RegexOptions.IgnoreCase);
                aus.Append(z).Append('\n');
            }
            return aus.ToString().TrimEnd('\n');
        }
        /// <summary>Namen, die auf diesem PC niemand sonst sehen soll. Aus dem Benutzerordner auch die einzelnen Teile, "Max Muster" also auch als "Max" und "Muster".</summary>
        public static List<string> Namen()
        {
            var l = new List<string>(); foreach (var f in new Func<string>[] { () => Environment.UserName, () => Environment.MachineName, () => Environment.UserDomainName, () => Path.GetFileName(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)) }) try { var n = f(); if (!string.IsNullOrWhiteSpace(n)) { l.Add(n); l.AddRange(n.Split(' ', '.', '_', '-').Where(t => t.Length >= 3)); } } catch (Exception) { }
            return l.Where(n => !new[] { "desktop", "user", "admin", "windows", "launcher", "spiel" }.Contains(n.ToLowerInvariant())).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }

        /// <summary>Aus dem Protokoll des Spiels nur Zeilen, die etwas über den Rechner und das Laden sagen. Alles andere bleibt weg, so kann nichts Persönliches und kein Freundescode mitkommen.</summary>
        static readonly Regex Spielzeile = new Regex(@"^(\[(Bild|Welt|Grafik|Start|Leistung|Automatik|Ende|Version)\] |(USER |SCRIPT )?(ERROR|WARNING): |\s+at: |Godot Engine v|Vulkan |D3D12 |OpenGL |ZWEITAKT: HEIMSHEIM, Version|System: |Prozessor: |Grafikkarte: |Grafikart: |Bildschirm: |Einstellung: |Letztes Mal nicht sauber|Start angehalten|Startweg: )", RegexOptions.CultureInvariant);
        static readonly Regex Verbindung = new Regex(@"(?i)code|freund|runde|lobby|adresse|chat|name", RegexOptions.CultureInvariant);
        public static string Spiel(string datei, int zeilen)
        {
            var l = Ende(datei, 2000).Replace("\r", "").Split('\n').Where(z => Spielzeile.IsMatch(z) && !(z.StartsWith("[Version]") && Verbindung.IsMatch(z))).Select(z => z.Length > 300 ? z.Substring(0, 300) + " …" : z).ToList(); return string.Join("\n", l.Skip(Math.Max(0, l.Count - zeilen)));
        }

        /// <summary>Die letzten Zeilen einer Datei, ohne sie ganz zu laden.</summary>
        public static string Ende(string datei, int zeilen)
        {
            try { using (var f = new FileStream(datei, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) { f.Position = Math.Max(0, f.Length - 60000); var t = new StreamReader(f, Encoding.UTF8).ReadToEnd().Split('\n'); return string.Join("\n", t.Skip(Math.Max(f.Length > 60000 ? 1 : 0, t.Length - zeilen))); } } catch (Exception) { return ""; }
        }
    }
}
