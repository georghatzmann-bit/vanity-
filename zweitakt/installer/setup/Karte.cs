// Welche Grafikkarte steckt im PC, wie viel Speicher hat sie, wie alt ist der Treiber. Windows.cs liest die Werte, hier wird nur gerechnet.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace ZweitaktSetup
{
    public sealed class Karte
    {
        public string Name = "", Treiber = "", Datum = "", Anbieter = ""; public long Speicher;
        public int SpeicherMB { get { return (int)Math.Min(262144, Math.Max(0, Speicher >> 20)); } }
        /// <summary>Windows hat keinen richtigen Treiber und nimmt seinen Notbehelf. Damit geht kein 3D-Spiel.</summary>
        public bool Notbehelf { get { return Regex.IsMatch(Name, "Basic (Display|Render)|Standard.?VGA|Remote Display", RegexOptions.IgnoreCase); } }
        /// <summary>NVIDIA nennt seine Treiber anders als Windows: 27.21.14.5671 heißt dort 456.71.</summary>
        public string TreiberName
        {
            get
            {
                var z = Treiber.Replace(".", ""); if (Name.IndexOf("NVIDIA", StringComparison.OrdinalIgnoreCase) < 0 && Name.IndexOf("GeForce", StringComparison.OrdinalIgnoreCase) < 0 || z.Length < 7 || !z.All(char.IsDigit)) return Treiber;
                var e = z.Substring(z.Length - 5); return e.Substring(0, 3) + "." + e.Substring(3);
            }
        }
        /// <summary>Tag des Treibers. Windows schreibt ihn amerikanisch: Monat-Tag-Jahr.</summary>
        public DateTime? Tag { get { DateTime d; return DateTime.TryParseExact(Datum.Trim(), new[] { "M-d-yyyy", "M/d/yyyy", "yyyy-MM-dd" }, CultureInfo.InvariantCulture, DateTimeStyles.None, out d) && d.Year > 2005 ? d : (DateTime?)null; } }
        public override string ToString() { var t = Tag; return Name + (Treiber.Length > 0 ? ", Treiber " + TreiberName : ", kein Treiber") + (t.HasValue ? " vom " + t.Value.ToString("dd'.'MM'.'yyyy") : "") + (Speicher > 0 ? ", " + SpeicherMB + " MB Grafikspeicher" : ", Grafikspeicher unbekannt"); }

        /// <summary>HardwareInformation.qwMemorySize ist eine Zahl, das ältere MemorySize je nach Treiber eine Zahl oder vier Bytes.</summary>
        public static long Zahl(object w)
        {
            if (w is long) return Math.Max(0, (long)w); if (w is int) return (uint)(int)w; var b = w as byte[]; if (b == null) return 0;
            if (b.Length >= 8) return Math.Max(0, BitConverter.ToInt64(b, 0)); return b.Length >= 4 ? BitConverter.ToUInt32(b, 0) : 0;
        }
        /// <summary>Die Karte mit dem meisten Speicher, Notbehelfe zuletzt. Im Laptop ist das die eigene Karte, nicht die im Prozessor.</summary>
        public static Karte Staerkste(IEnumerable<Karte> karten) { return karten.OrderBy(k => k.Notbehelf ? 1 : 0).ThenByDescending(k => k.Speicher).FirstOrDefault(); }
    }

    /// <summary>Was der PC hat. Alles darf unbekannt sein.</summary>
    public sealed class PcDaten
    {
        public List<Karte> Karten = new List<Karte>(); public long Speicher, SpeicherFrei;
        public Karte Beste { get { return Karte.Staerkste(Karten); } }
        /// <summary>Ändert sich das, ist es ein anderer PC, eine andere Karte oder ein neuer Treiber.</summary>
        public string Kennung { get { return string.Join("|", Karten.OrderBy(k => k.Name, StringComparer.Ordinal).Select(k => k.Name + " " + k.Treiber)); } }
        /// <summary>Ein Satz, wenn schon der Treiber das Problem sein dürfte, sonst "".</summary>
        public string TreiberRat(DateTime heute)
        {
            var b = Beste; if (b == null) return ""; if (b.Notbehelf) return "Windows hat für deine Grafikkarte gerade keinen richtigen Treiber. Hol dir den passenden bei NVIDIA, AMD oder Intel, vorher kann kein 3D-Spiel starten.";
            var t = b.Tag; return t.HasValue && (heute - t.Value).TotalDays > 900 ? "Dein Grafiktreiber ist von " + t.Value.Year + ". Ein neuer hilft oft: " + (Regex.IsMatch(b.Name, "NVIDIA|GeForce", RegexOptions.IgnoreCase) ? "nvidia.de" : Regex.IsMatch(b.Name, "AMD|Radeon", RegexOptions.IgnoreCase) ? "amd.com" : "intel.de") + ", Bereich Treiber." : "";
        }
    }
}
