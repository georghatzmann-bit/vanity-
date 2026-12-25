// Die Mopeds für die Garage (assets/garage, gerechnet mit kunst/buehne.py --garage) und was im Spielstand über den Fahrer steht.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ZweitaktSetup
{
    public sealed class Moped { public string Id, Name, Kurz, Text, Motor, Bauzeit; public double Ps, Nm, Vmax, Gewicht; public int Gaenge; }

    public static class Garage
    {
        static List<Moped> liste; static readonly Dictionary<string, BitmapSource> vorrat = new Dictionary<string, BitmapSource>();
        public static List<Moped> Alle
        {
            get
            {
                if (liste != null) return liste;
                return liste = (Json.Lesen(Beilage.Text("garage/garage.json")) as List<object>).OfType<Dictionary<string, object>>().Select(o => new Moped { Id = o.Hole("id", ""), Name = o.Hole("name", ""), Kurz = o.Hole("kurz", ""), Text = o.Hole("text", ""), Motor = o.Hole("motor", ""), Bauzeit = o.Hole("bauzeit", ""), Ps = o.Hole("ps", 0.0), Nm = o.Hole("nm", 0.0), Vmax = o.Hole("vmax", 0.0), Gewicht = o.Hole("gewicht", 0.0), Gaenge = (int)o.Hole("gaenge", 0.0) }).Where(m => Beilage.Da("garage/" + m.Id + ".jpg")).ToList();
            }
        }
        public static Moped Finde(string id) { return Alle.FirstOrDefault(m => m.Id == id); }

        /// <summary>Lädt das freigestellte Bild im Hintergrund und gibt es auf dem Faden der Oberfläche zurück.</summary>
        public static async void BildHolen(string id, int breite, Action<BitmapSource> da)
        {
            var k = id + "/" + breite; BitmapSource b; lock (vorrat) vorrat.TryGetValue(k, out b); if (b != null) { da(b); return; }
            try { b = await Task.Run(() => Laden(id, breite)); } catch (Exception x) { App.Sys.Protokoll("Garage " + id + ": " + x.Message); return; } lock (vorrat) vorrat[k] = b; da(b);
        }
        /// <summary>Farbbild und Maske zu einem durchsichtigen Bild zusammensetzen: viel kleiner als ein PNG.</summary>
        static unsafe BitmapSource Laden(string id, int breite)
        {
            var f = Beilage.Als(Beilage.Bild("garage/" + id + ".jpg", breite), PixelFormats.Bgr32); var m = Beilage.Als(Beilage.Bild("garage/" + id + "_maske.jpg", breite), PixelFormats.Bgr32); int b = Math.Min(f.PixelWidth, m.PixelWidth), h = Math.Min(f.PixelHeight, m.PixelHeight), z = b * 4; var p = new byte[z * h]; var a = new byte[z * h]; f.CopyPixels(new Int32Rect(0, 0, b, h), p, z, 0); m.CopyPixels(new Int32Rect(0, 0, b, h), a, z, 0);
            fixed (byte* P = p, A = a) for (int i = 0; i < z * h; i += 4) { int w = A[i + 1]; w = w < 10 ? 0 : w > 246 ? 255 : w; P[i] = (byte)(P[i] * w / 255); P[i + 1] = (byte)(P[i + 1] * w / 255); P[i + 2] = (byte)(P[i + 2] * w / 255); P[i + 3] = (byte)w; }
            var r = BitmapSource.Create(b, h, 96, 96, PixelFormats.Pbgra32, null, p, z); r.Freeze(); return r;
        }
    }

    /// <summary>Aus dem Spielstand: welches Moped gerade dran ist und mit welchem es losging. Gelesen wird nur, geschrieben nie.</summary>
    public sealed class Fahrer
    {
        public bool Da; public string Moped = "", Start = ""; static Fahrer letzter = new Fahrer(); static DateTime stand;
        public static Fahrer Lesen()
        {
            try
            {
                var p = Path.Combine(Path.GetDirectoryName(Fenster.WerteDatei), "spielstand.json"); if (App.S.Bilder.Length > 0) return letzter; if (!File.Exists(p)) return new Fahrer(); var t = File.GetLastWriteTimeUtc(p); if (t == stand) return letzter;
                var o = Json.Lesen(File.ReadAllText(p, Encoding.UTF8)) as Dictionary<string, object>; if (o == null) return new Fahrer(); var f = new Fahrer { Da = true, Moped = o.Hole("current", "") }; object s; if (o.TryGetValue("start", out s) && s is Dictionary<string, object>) f.Start = ((Dictionary<string, object>)s).Hole("moped", ""); stand = t; return letzter = f;
            }
            catch (Exception) { return letzter; }
        }
        internal static void Probe(string moped, string start) { letzter = new Fahrer { Da = moped.Length > 0, Moped = moped, Start = start }; }
    }
}
