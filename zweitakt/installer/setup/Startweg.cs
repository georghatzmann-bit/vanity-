// STARTWEGE: Geht das Spiel gleich wieder aus oder kommt es nie bis ins Menü, nimmt der nächste Klick auf "Spielen" einen anderen Weg. Der Weg, der ging, bleibt,
// bis es eine neue Spielversion, einen neuen Treiber oder eine andere Karte gibt. Dann fängt es wieder normal an.
//
// Warum ein Godot-Spiel unter Windows in der ersten Minute ausgeht, woran man es erkennt und was dagegen hilft (nachgelesen im Quelltext von Godot 4.7.2):
//   Karte ohne Vulkan oder Treiber zu alt   das Spiel nimmt von selbst Direct3D 12, dann OpenGL. OpenGL reicht nicht: Seite im Spiel, Grund "kein_vulkan"      -> nächster Weg, Hinweis auf den Treiber
//   gar keine Grafik, nur Windows-Notbehelf Rückgabe 1 nach 1 bis 3 s, das Spiel kam nie bis zu seiner ersten Zeile (keine startbericht.json)                 -> nächster Weg, Hinweis auf den Treiber
//   Spiel von Hand beendet                  Rückgabe 1, die Grafik lief schon, das Fenster hat zuletzt nicht geantwortet: "Task beenden", weil es tot aussah  -> gleicher Weg, Übersetztes bleibt, Satz "lass es laufen"
//   Karte verloren (Auftrag über 2 s)       Rückgabe C000001D, im Protokoll "Vulkan device was lost"                                                          -> sicher (niedrig, kleines Bild), dann Direct3D 12
//   Grafik- oder Arbeitsspeicher voll       Rückgabe C0000005 oder C000001D, im Bericht der Speicher                                                          -> sicher
//   kaputte übersetzte Shader               Rückgabe C0000005 immer an derselben Stelle                                                                       -> sicher löscht sie
//   eingeblendete Programme                 dasselbe, oder "Vulkan" geht gar nicht: RTSS, OBS, Overlays hängen sich in jedes Vulkan-Spiel                     -> sicher lässt sie draußen
//   Laptop mit zwei Karten                  das Spiel läuft auf der kleinen: im Bericht stehen beide. Godot nimmt von selbst die eigene Grafikkarte               -> Seite im Spiel erklärt "Hohe Leistung"
//   Vollbild auf dem falschen Bildschirm    Fenster geht auf und gleich wieder zu oder bleibt schwarz                                                         -> sicher startet im Fenster
//   Karte schafft die volle Zeichenart nicht  geht auf allen Wegen beim Laden aus. Unter 48 Bildern je Shader wechselt Godot schon selbst auf "mobile"        -> einfach
//   Virenschutz sperrt die Datei            das Spiel startet gar nicht erst (Fehler beim Starten)                                                            -> eigener Text in Zustand.Spielen
//   Direct3D-Dateien fehlen                 gibt es nicht: Godot nimmt die von Windows, D3D12Core.dll neben der EXE ist nur ein Zusatz
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace ZweitaktSetup
{
    public enum Urteil { Gut, Offen, Schlecht, Abgewuergt }

    /// <summary>Was das Spiel selbst über seinen letzten Start aufschreibt (startbericht.json im Ordner der Spielstände, core/startklar.gd). Bis 0.2.4 gab es nur lauf.json.</summary>
    public sealed class SpielMeldung
    {
        /// <summary>start, laden, menue, fahrt, ende oder "" (nie bis zur ersten Zeile gekommen).</summary>
        public string Ort = "", Grafik = "", Grund = "", Weg = ""; public bool Menue;
        /// <summary>Es lag nur ein Merker von einem früheren Start da: Dieser Start hat selbst noch nichts aufgeschrieben.</summary>
        public bool NurAlt;
        public static readonly string[] Dateien = { "startbericht.json", "lauf.json" };
        /// <summary>Von wann der Merker ist, der vor dem Start schon da lag. 0 = keiner. Er bleibt liegen, das Spiel liest ihn selbst.</summary>
        public static long Merker(string ordner) { try { var p = Path.Combine(ordner, "lauf.json"); return File.Exists(p) ? File.GetLastWriteTimeUtc(p).Ticks : 0; } catch (Exception) { return 0; } }
        /// <param name="merker">Merker(ordner) von vor dem Start: Hat das Spiel lauf.json seitdem nicht neu geschrieben, zählt die Datei nicht.</param>
        public static SpielMeldung Lesen(string ordner, long merker = 0)
        {
            var s = new SpielMeldung();
            foreach (var d in Dateien)
                try
                {
                    var p = Path.Combine(ordner, d); if (!File.Exists(p)) continue; if (d == "lauf.json" && merker != 0 && Merker(ordner) == merker) { s.NurAlt = true; continue; } string t; using (var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) t = new StreamReader(f, Encoding.UTF8).ReadToEnd();
                    var o = Json.Lesen(t) as Dictionary<string, object>; if (o == null) continue; s.Ort = o.Hole("ort", ""); s.Grafik = o.Hole("grafik", ""); s.Grund = o.Hole("grund", ""); s.Weg = o.Hole("weg", ""); s.Menue = o.Hole("menue", s.Ort == "menue" || s.Ort == "fahrt"); return s;
                }
                catch (Exception) { /* wird gerade geschrieben */ }
            return s;
        }
    }

    /// <summary>Ein Spielstart. Zu = das Ende hat der Launcher gesehen, dann stimmt auch Code.</summary>
    public sealed class Spielstart
    {
        public DateTime Zeit; public string Version = "", Weg = "normal", Ort = "", Grafik = "", Grund = ""; public bool Zu, Menue, Haengt; public int Code; public double Sekunden, MenueNach = -1, Stand, StandZuletzt; public long Speicher, Merker;

        public Urteil Urteilen()
        {
            if (Grund.Length > 0 || Haengt) return Urteil.Schlecht;                                                       // keine brauchbare Grafik, oder der Spieler wollte nicht mehr warten
            if (Zu && Code == 0) return Menue ? Urteil.Gut : Urteil.Offen;                                                 // ordentlich zugemacht, auch beim Laden: kein Fehler
            if (Menue) return !Zu ? Ort == "ende" ? Urteil.Gut : Urteil.Schlecht : Code == 1 || Sekunden - Math.Max(0, MenueNach) > 180 ? Urteil.Offen : Urteil.Schlecht;          // 1 = im Task-Manager beendet, da war das Spiel schon da
            if (!Zu) return Ort == "ende" ? Urteil.Offen : Urteil.Abgewuergt;                                              // der PC ging aus oder jemand hat beides beendet
            return Code == 1 && Ort.Length > 0 ? Urteil.Abgewuergt : Urteil.Schlecht;
        }
        public string CodeText { get { return Code >= 0 && Code < 1000 ? Code.ToString(CultureInfo.InvariantCulture) : Code.ToString("X"); } }
        static string Wo(string o) { return o == "" ? "nicht einmal die Grafik" : o == "start" ? "Start" : o == "laden" ? "Laden" : o == "menue" ? "Menü" : o == "fahrt" ? "Fahrt" : o == "ende" ? "ordentlich beendet" : o; }
        public override string ToString()
        {
            var k = CultureInfo.InvariantCulture; return Zeit.ToString("yyyy-MM-dd HH:mm", k) + " " + Version + ", Weg " + Weg + (Grafik.Length > 0 ? " (" + Grafik + ")" : "") + ", " + (Zu ? Dauer(Sekunden) + ", Rückgabe " + CodeText : "Ende nicht gesehen") + ", kam bis: " + Wo(Ort) + (MenueNach >= 0 ? ", Menü nach " + Dauer(MenueNach) : "") + (Stand >= 3 ? ", Fenster stand " + Dauer(Stand) + (StandZuletzt >= 3 ? ", auch am Ende" : "") : "") + (Speicher > 0 ? ", Arbeitsspeicher " + (Speicher >> 20) + " MB" : "") + (Grund.Length > 0 ? ", Grund " + Grund : "") + (Haengt ? ", vom Spieler abgebrochen" : "");
        }
        public static string Dauer(double s) { return s < 100 ? Math.Round(s).ToString(CultureInfo.InvariantCulture) + " s" : (int)(s / 60) + " min " + ((int)s % 60).ToString("00") + " s"; }
        public Dictionary<string, object> Json_() { return new Dictionary<string, object> { { "zeit", Zeit.ToString("o", CultureInfo.InvariantCulture) }, { "version", Version }, { "weg", Weg }, { "ort", Ort }, { "grafik", Grafik }, { "grund", Grund }, { "zu", Zu }, { "menue", Menue }, { "haengt", Haengt }, { "code", (double)Code }, { "sekunden", Math.Round(Sekunden, 1) }, { "menue_nach", Math.Round(MenueNach, 1) }, { "stand", Math.Round(Stand, 1) }, { "stand_zuletzt", Math.Round(StandZuletzt, 1) }, { "speicher", (double)Speicher }, { "merker", Merker.ToString(CultureInfo.InvariantCulture) } }; }
        public static Spielstart Aus(Dictionary<string, object> o)
        {
            DateTime d; DateTime.TryParse(o.Hole("zeit", ""), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out d); long alt; long.TryParse(o.Hole("merker", ""), NumberStyles.Integer, CultureInfo.InvariantCulture, out alt);
            return new Spielstart { Zeit = d, Version = o.Hole("version", ""), Weg = o.Hole("weg", "normal"), Ort = o.Hole("ort", ""), Grafik = o.Hole("grafik", ""), Grund = o.Hole("grund", ""), Zu = o.Hole("zu", false), Menue = o.Hole("menue", false), Haengt = o.Hole("haengt", false), Code = (int)o.Hole("code", 0.0), Sekunden = o.Hole("sekunden", 0.0), MenueNach = o.Hole("menue_nach", -1.0), Stand = o.Hole("stand", 0.0), StandZuletzt = o.Hole("stand_zuletzt", 0.0), Speicher = o.Zahl("speicher"), Merker = alt };
        }
        public void Nimm(SpielMeldung m) { if (m.Ort.Length == 0) return; Ort = m.Ort; if (m.Grafik.Length > 0) Grafik = m.Grafik; Grund = m.Grund; Menue |= m.Menue; }
    }

    /// <summary>Welcher Weg ist dran, was heißt das für den Aufruf, und was sagt der Launcher dazu.</summary>
    public sealed class Startwege
    {
        /// <summary>Der Reihe nach. "einfach" ist Godots Zeichenart "mobile": Am selben Ort verglichen sieht die Stadt damit fast gleich aus, sie verlangt aber viel weniger von Karte und Treiber.
        /// OpenGL gibt es absichtlich nicht: Damit wird der Boden weiß.</summary>
        public static readonly string[] Reihe = { "normal", "sicher", "d3d12", "einfach" };
        readonly LauncherEinstellungen l; readonly object schloss = new object(); readonly string datei;
        public Startwege(LauncherEinstellungen einstellungen) { l = einstellungen; datei = Path.Combine(l.Ordner, "starts.json"); }

        public string Weg { get { var w = l.Wert("weg", "normal"); return Reihe.Contains(w) ? w : "normal"; } }
        /// <summary>Dieser Weg ging schon einmal bis ins Menü.</summary>
        public bool Bewaehrt { get { return l.Wert("weg_gut", false); } }
        /// <summary>Der erste Versuch auf diesem Weg: niedrige Grafik, Fenster, alte übersetzte Shader weg. Danach darf der Spieler wieder einstellen, was er will.</summary>
        public bool Frisch { get { return l.Wert("weg_frisch", false); } }
        /// <summary>Kein Weg ging. Es fängt wieder vorne an.</summary>
        public bool AlleDurch { get { return l.Wert("weg_alle", false); } }
        int Patzer { get { return (int)l.Wert("weg_patzer", 0.0); } }
        void Setzen(string weg, int patzer, bool gut, bool frisch, bool alle) { l.WertSetzen("weg", weg); l.WertSetzen("weg_patzer", (double)patzer); l.WertSetzen("weg_gut", gut); l.WertSetzen("weg_frisch", frisch); l.WertSetzen("weg_alle", alle); }
        public void Gut() { Setzen(Weg, 0, true, false, false); }
        public void VonVorn() { Setzen("normal", 0, false, false, false); }
        /// <summary>Neue Spielversion, neuer Treiber oder andere Karte: wieder normal anfangen.</summary>
        public void Pruefen(string kennung) { if (l.Wert("weg_fuer", "") == kennung) return; bool erstes = l.Wert("weg_fuer", "").Length == 0; l.WertSetzen("weg_fuer", kennung); if (!erstes || Weg != "normal") VonVorn(); }

        /// <summary>Ein Start ist vorbei: aufschreiben und den nächsten Weg bestimmen. true = beim nächsten Mal wird etwas anders gemacht.</summary>
        public Urteil Fertig(Spielstart s)
        {
            Schreiben(s); var u = s.Urteilen(); if (s.Weg != Weg) return u; int p = Patzer + 1;
            if (u == Urteil.Gut) Setzen(Weg, 0, true, false, false);
            else if (u == Urteil.Abgewuergt) { if (p >= 2) Weiter(false); else Setzen(Weg, p, Bewaehrt, false, AlleDurch); }          // was schon übersetzt ist, bleibt: Beim nächsten Mal geht es dort weiter
            else if (u == Urteil.Schlecht) { if (!Bewaehrt && !s.Menue || p >= 2 || s.Haengt) Weiter(true); else Setzen(Weg, p, Bewaehrt, false, AlleDurch); }
            return u;
        }
        void Weiter(bool frisch) { int i = Array.IndexOf(Reihe, Weg) + 1; bool alle = i >= Reihe.Length; Setzen(alle ? Reihe[0] : Reihe[i], 0, false, frisch && !alle, alle || AlleDurch); }

        // ------------------------------------------------------------ Was der Weg bedeutet

        /// <summary>Schalter für Godot selbst, sie stehen vor dem einzelnen "--".</summary>
        public static string Vorne(string weg) { return weg == "d3d12" ? "--rendering-driver d3d12 " : weg == "einfach" ? "--rendering-method mobile " : ""; }
        /// <summary>Umgebung des Spiels. "sicher" lässt alles draußen, was sich in fremde Vulkan-Programme hängt (Overlays, Aufnahme, Bildraten-Anzeigen).</summary>
        public static Dictionary<string, string> Umgebung(string weg)
        {
            var u = new Dictionary<string, string>(); if (weg != "sicher") return u;
            u["VK_LOADER_LAYERS_DISABLE"] = "~implicit~"; foreach (var n in new[] { "DISABLE_RTSS_LAYER", "DISABLE_VULKAN_OBS_CAPTURE", "DISABLE_VK_LAYER_VALVE_steam_overlay_1", "DISABLE_VK_LAYER_VALVE_steam_fossilize_1", "DISABLE_LAYER_AMD_SWITCHABLE_GRAPHICS_1", "EOS_OVERLAY_DISABLE_VULKAN_WIN64", "DISABLE_GAMEPP_LAYER" }) u[n] = "1"; return u;
        }
        /// <summary>Übersetzte Shader löschen. Das Spiel baut sie neu, sonst geht nichts verloren.</summary>
        public static void ShaderWeg(string spielstand) { foreach (var n in new[] { "shader_cache", "vulkan", "d3d12" }) try { var p = Path.Combine(spielstand, n); if (Directory.Exists(p)) Directory.Delete(p, true); } catch (Exception) { } }

        /// <summary>Ein Satz für den Spieler: Was macht der nächste Klick anders? "" = nichts.</summary>
        public string Satz { get { return AlleDurch && Weg == "normal" ? "Es fängt wieder beim normalen Start an." : Weg == "sicher" ? "Diesmal startet es mit einfacher Grafik in einem Fenster und ohne Overlays." : Weg == "d3d12" ? "Diesmal nimmt es Direct3D 12 statt Vulkan. Das liegt manchen Grafikkarten besser." : Weg == "einfach" ? "Diesmal zeichnet es viel einfacher. Das schaffen auch ältere Grafikkarten." : ""; } }

        // ------------------------------------------------------------ Liste der Starts

        public List<Spielstart> Liste() { lock (schloss) try { return ((List<object>)Json.Lesen(File.ReadAllText(datei, Encoding.UTF8))).OfType<Dictionary<string, object>>().Select(Spielstart.Aus).ToList(); } catch (Exception) { return new List<Spielstart>(); } }
        /// <summary>Neu oder, bei gleicher Zeit, ersetzt. Die neuesten zuerst, höchstens zwölf.</summary>
        public void Schreiben(Spielstart s)
        {
            lock (schloss) try { var a = Liste(); a.RemoveAll(x => x.Zeit == s.Zeit); a.Insert(0, s); a = a.OrderByDescending(x => x.Zeit).Take(12).ToList(); Directory.CreateDirectory(l.Ordner); File.WriteAllText(datei, Json.Schreiben(a.Select(x => (object)x.Json_()).ToList()), new UTF8Encoding(false)); } catch (Exception) { }
        }
        /// <summary>Der letzte Start, dessen Ende niemand gesehen hat: Der Launcher war schon zu. Jetzt läuft das Spiel nicht mehr, also nachtragen.</summary>
        public Urteil? Nachtragen(SpielMeldung m) { var s = Liste().FirstOrDefault(); if (s == null || s.Zu || l.Wert("nachgetragen", "") == Marke(s)) return null; if (m.Ort.Length == 0 && !m.NurAlt) m.Ort = "ende"; s.Nimm(m);          // bis 0.2.4: kein Merker mehr da heißt ordentlich beendet. Liegt noch der alte da, kam dieser Start nie bis zu seiner ersten Zeile
            l.WertSetzen("nachgetragen", Marke(s)); if (s.Menue && s.Ort != "ende") s.Grund = ""; return Fertig(s); }
        static string Marke(Spielstart s) { return s.Zeit.ToString("o", CultureInfo.InvariantCulture); }
    }
}
