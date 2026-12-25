// Die Einstellungen des Spiels (%APPDATA%\Godot\app_userdata\<Name>\einstellungen.json) und die paar eigenen des Launchers.
// Geändert wird immer nur der eine Wert im Text. Alles andere in der Datei bleibt Zeichen für Zeichen, wie es ist.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace ZweitaktSetup
{
    /// <summary>Setzt oder entfernt einzelne Werte der obersten Ebene in einem JSON-Text.</summary>
    public static class JsonText
    {
        public static string Setzen(string text, string schluessel, object wert)
        {
            var neu = Json.Schreiben(wert); if (string.IsNullOrWhiteSpace(text)) return "{" + Json.Schreiben(schluessel) + ":" + neu + "}";
            int a, b, k, ende; bool leer; if (Suchen(text, schluessel, out k, out a, out b, out ende, out leer)) return text.Substring(0, a) + neu + text.Substring(b);
            return text.Substring(0, ende) + (leer ? "" : ",") + Json.Schreiben(schluessel) + ":" + neu + text.Substring(ende);
        }
        public static string Entfernen(string text, string schluessel)
        {
            int a, b, k, ende; bool leer; if (string.IsNullOrWhiteSpace(text) || !Suchen(text, schluessel, out k, out a, out b, out ende, out leer)) return text;
            int n = Leer(text, b); if (n < text.Length && text[n] == ',') return text.Substring(0, k) + text.Substring(Leer(text, n + 1));
            int v = k - 1; while (v >= 0 && char.IsWhiteSpace(text[v])) v--; return text.Substring(0, v >= 0 && text[v] == ',' ? v : k) + text.Substring(b);
        }
        static int Leer(string t, int i) { while (i < t.Length && (char.IsWhiteSpace(t[i]) || t[i] == '\uFEFF')) i++; return i; }
        static int NachText(string t, int i) { for (i++; i < t.Length; i++) { if (t[i] == '\\') i++; else if (t[i] == '"') return i + 1; } throw new FormatException("JSON endet im Text"); }
        /// <summary>k = Anfang des Schlüssels, a..b = Wert, ende = Stelle vor der letzten Klammer.</summary>
        static bool Suchen(string t, string schluessel, out int k, out int a, out int b, out int ende, out bool leer)
        {
            k = a = b = 0; leer = true; int i = Leer(t, 0); if (i >= t.Length || t[i] != '{') throw new FormatException("JSON ist kein Objekt"); i++;
            while (true)
            {
                i = Leer(t, i); if (i >= t.Length) throw new FormatException("JSON endet zu früh"); if (t[i] == '}') { ende = i; while (ende > 0 && char.IsWhiteSpace(t[ende - 1])) ende--; return false; }
                if (t[i] == ',') { i++; continue; } if (t[i] != '"') throw new FormatException("JSON: Schlüssel erwartet"); leer = false; int k0 = i; i = NachText(t, i); var name = Json.Lesen(t.Substring(k0, i - k0)) as string;
                i = Leer(t, i); if (i >= t.Length || t[i] != ':') throw new FormatException("JSON: Doppelpunkt erwartet"); i = Leer(t, i + 1); int w0 = i, tiefe = 0;
                for (; i < t.Length; ) { char c = t[i]; if (c == '"') { i = NachText(t, i); continue; } if (c == '{' || c == '[') tiefe++; else if (c == '}' || c == ']') { if (tiefe == 0) break; tiefe--; } else if (c == ',' && tiefe == 0) break; i++; }
                int w1 = i; while (w1 > w0 && char.IsWhiteSpace(t[w1 - 1])) w1--; if (name == schluessel) { k = k0; a = w0; b = w1; ende = 0; return true; }
            }
        }
    }

    /// <summary>Was der Launcher am Spiel einstellen kann. Schlüssel und Werte wie in game/scripts/core/game.gd.</summary>
    public sealed class SpielEinstellungen
    {
        public static readonly string[] Stufen = { "niedrig", "mittel", "hoch", "ultra" };
        static readonly double[] Skala = { .67, .77, .8, 1.0 };          // wie STUFEN.skala in game/scripts/world/sky.gd
        readonly string datei; Dictionary<string, object> o = new Dictionary<string, object>(); string text = "";
        public bool Lesbar { get; private set; }

        public SpielEinstellungen(string pfad) { datei = pfad; Laden(); }
        public void Laden()
        {
            text = ""; o = new Dictionary<string, object>(); Lesbar = true;
            try { if (File.Exists(datei)) { text = File.ReadAllText(datei, Encoding.UTF8); o = Json.Lesen(text) as Dictionary<string, object>; } } catch (Exception) { o = null; }
            if (o == null) { o = new Dictionary<string, object>(); text = ""; Lesbar = false; }          // das Spiel legt eine kaputte Datei selbst neu an, hier genauso
        }

        /// <summary>"auto" oder eine der Stufen. Ohne auto_02 stellt das Spiel beim nächsten Start auf Automatik um.</summary>
        public string Grafik { get { return o.Hole("stufe_auto", false) || !o.Hole("auto_02", false) ? "auto" : o.Hole("preset", "hoch"); } }
        public double Schaerfe { get { return Math.Max(.4, Math.Min(1.5, o.Hole("render_scale", 1.0))); } }
        public bool Vollbild { get { return o.Hole("fullscreen", true); } }
        public double Gesamt { get { return o.Hole("vol_master", .9); } }
        public double Musik { get { return o.Hole("vol_music", .45); } }

        public void GrafikSetzen(string wahl)
        {
            int i = Array.IndexOf(Stufen, wahl); if (i < 0) { Aendern(new[] { P("auto_02", true), P("stufe_auto", true), P("render_scale", 1.0) }, "auto_stand"); return; }
            Aendern(new[] { P("auto_02", true), P("stufe_auto", false), P("preset", wahl), P("render_scale", Skala[i]) });
        }
        public void SchaerfeSetzen(double x) { Aendern(Grafik == "auto" ? new[] { P("auto_02", true), P("stufe_auto", false), P("render_scale", Rund(x)) } : new[] { P("render_scale", Rund(x)) }); }
        public void VollbildSetzen(bool an) { Aendern(new[] { P("fullscreen", an) }); }
        public void GesamtSetzen(double x) { Aendern(new[] { P("vol_master", Rund(x)) }); }
        public void MusikSetzen(double x) { Aendern(new[] { P("vol_music", Rund(x)) }); }
        /// <summary>Wenn das Spiel nicht startet: neu messen lassen, Fenster statt Vollbild.</summary>
        public void Zuruecksetzen() { Aendern(new[] { P("auto_02", true), P("stufe_auto", true), P("preset", "niedrig"), P("render_scale", 1.0), P("fullscreen", false) }, "auto_stand", "karte"); }

        static KeyValuePair<string, object> P(string k, object w) { return new KeyValuePair<string, object>(k, w); }
        static double Rund(double x) { return Math.Round(x, 2); }
        void Aendern(KeyValuePair<string, object>[] werte, params string[] weg)
        {
            Laden(); var t = text; if (t.Length == 0) t = JsonText.Setzen(t, "fassung", 2.0); foreach (var w in weg) t = JsonText.Entfernen(t, w); foreach (var w in werte) t = JsonText.Setzen(t, w.Key, w.Value);
            Directory.CreateDirectory(Path.GetDirectoryName(datei)); var neu = datei + ".launcher"; File.WriteAllText(neu, t, new UTF8Encoding(false));
            if (File.Exists(datei)) File.Replace(neu, datei, null); else File.Move(neu, datei); Laden();
        }
    }

    /// <summary>Ein Eintrag im Verlauf: was der Launcher gemacht hat.</summary>
    public sealed class VerlaufEintrag { public DateTime Zeit; public string Was = "", Von = "", Nach = "", Text = ""; public long Bytes; public int Sekunden; public bool Gut; }

    /// <summary>Eigene Einstellungen des Launchers: Töne, automatisch aktualisieren, Verlauf. Liegt in %LOCALAPPDATA%\ZWEITAKT-Launcher.</summary>
    public sealed class LauncherEinstellungen
    {
        readonly string datei; public readonly string Ordner; public bool Ton = true, Automatisch = true, WenigerBewegung; public string Ziel = "";
        /// <summary>Die neueste Version, die es schon einmal gab, und wann sie zuletzt zu sehen war.</summary>
        public string Gesehen = ""; public DateTime GesehenAm;
        Dictionary<string, object> fremd = new Dictionary<string, object>();
        public LauncherEinstellungen(string ordner)
        {
            Ordner = ordner; datei = Path.Combine(ordner, "launcher.json");
            try
            {
                var o = Json.Lesen(File.ReadAllText(datei, Encoding.UTF8)) as Dictionary<string, object>; if (o == null) return; fremd = o; Ton = o.Hole("ton", true); Ziel = o.Hole("ziel", ""); WenigerBewegung = o.Hole("weniger_bewegung", false);
                // Bis 2.0.0 stand "automatisch" immer als false in der Datei, auch wenn es nie jemand ausgeschaltet hat. Darum zählt nur der neue Eintrag
                Automatisch = o.Hole("automatik", true); Gesehen = o.Hole("gesehen", ""); DateTime d; if (DateTime.TryParse(o.Hole("gesehen_am", ""), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out d)) GesehenAm = d;
            }
            catch (Exception) { }
        }
        public void Speichern()
        {
            try
            {
                Directory.CreateDirectory(Ordner); fremd["ton"] = Ton; fremd["automatik"] = Automatisch; fremd["automatisch"] = Automatisch; fremd["ziel"] = Ziel; fremd["weniger_bewegung"] = WenigerBewegung; fremd["gesehen"] = Gesehen; fremd["gesehen_am"] = GesehenAm.ToString("o", CultureInfo.InvariantCulture);
                File.WriteAllText(datei, Json.Schreiben(fremd), new UTF8Encoding(false));
            }
            catch (Exception) { }
        }
        /// <summary>Eigene kleine Werte der Oberfläche, zum Beispiel Fenstergröße.</summary>
        public T Wert<T>(string name, T sonst) { return fremd.Hole("o_" + name, sonst); }
        public void WertSetzen(string name, object wert) { fremd["o_" + name] = wert; Speichern(); }

        /// <summary>Die zuletzt gesehene manifest.json: damit steht auch ohne Internet da, was neu ist.</summary>
        public Manifest Gemerkt() { try { return Manifest.Lesen(File.ReadAllText(Path.Combine(Ordner, "manifest.json"), Encoding.UTF8)); } catch (Exception) { return null; } }
        public void Merken(string text) { try { Directory.CreateDirectory(Ordner); File.WriteAllText(Path.Combine(Ordner, "manifest.json"), text, new UTF8Encoding(false)); } catch (Exception) { } }

        // ------------------------------------------------------------ Verlauf
        string VerlaufDatei { get { return Path.Combine(Ordner, "verlauf.json"); } }
        public List<VerlaufEintrag> Verlauf()
        {
            var l = new List<VerlaufEintrag>();
            try { foreach (var o in (Json.Lesen(File.ReadAllText(VerlaufDatei, Encoding.UTF8)) as List<object>).OfType<Dictionary<string, object>>()) { DateTime d; DateTime.TryParse(o.Hole("zeit", ""), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out d); l.Add(new VerlaufEintrag { Zeit = d, Was = o.Hole("was", ""), Von = o.Hole("von", ""), Nach = o.Hole("nach", ""), Text = o.Hole("text", ""), Bytes = o.Zahl("bytes"), Sekunden = (int)o.Zahl("sekunden"), Gut = o.Hole("gut", false) }); } } catch (Exception) { }
            return l;
        }
        public void VerlaufDazu(VerlaufEintrag e)
        {
            try
            {
                var l = Verlauf(); l.Insert(0, e); if (l.Count > 50) l.RemoveRange(50, l.Count - 50); Directory.CreateDirectory(Ordner);
                File.WriteAllText(VerlaufDatei, Json.Schreiben(l.Select(v => (object)new Dictionary<string, object> { { "zeit", v.Zeit.ToString("o", CultureInfo.InvariantCulture) }, { "was", v.Was }, { "von", v.Von }, { "nach", v.Nach }, { "text", v.Text }, { "bytes", v.Bytes }, { "sekunden", v.Sekunden }, { "gut", v.Gut } }).ToList()), new UTF8Encoding(false));
            }
            catch (Exception) { }
        }
    }
}
