using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using Xunit;

namespace ZweitaktSetup.Test
{
    /// <summary>"Mein Kollege kommt nicht rein": Was macht der Launcher, wenn das Spiel gleich wieder ausgeht, nie ins Menü kommt oder nur lange lädt?</summary>
    public class StartTests
    {
        static readonly DateTime T0 = new DateTime(2026, 12, 28, 3, 35, 0, DateTimeKind.Utc);
        sealed class Ordner : IDisposable { public readonly string O = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), "zt-start-" + Guid.NewGuid().ToString("N").Substring(0, 8))).FullName; public LauncherEinstellungen L => new LauncherEinstellungen(O); public void Dispose() { try { Directory.Delete(O, true); } catch (Exception) { } } }
        static int nr;
        static Spielstart S(string weg, string ort, int code, double sek = 40, bool zu = true, string grund = "", bool haengt = false, double menue = -1) => new Spielstart { Zeit = T0.AddMinutes(++nr), Version = "0.2.4.1", Weg = weg, Ort = ort, Code = code, Sekunden = sek, Zu = zu, Grund = grund, Haengt = haengt, Menue = ort == "menue" || ort == "fahrt" || menue >= 0, MenueNach = menue };

        [Theory]
        [InlineData("menue", 0, 90.0, 40.0, Urteil.Gut)]                       // ordentlich gespielt
        [InlineData("laden", 0, 30.0, -1.0, Urteil.Offen)]                     // beim Laden zugemacht: kein Fehler
        [InlineData("laden", 1, 62.0, -1.0, Urteil.Abgewuergt)]                // der Fall des Kollegen: Task beenden, weil das Fenster tot aussah
        [InlineData("", 1, 2.0, -1.0, Urteil.Schlecht)]                        // gar keine Grafik
        [InlineData("laden", unchecked((int)0xC000001D), 50.0, -1.0, Urteil.Schlecht)]          // Karte verloren
        [InlineData("laden", unchecked((int)0xC0000005), 9.0, -1.0, Urteil.Schlecht)]
        [InlineData("fahrt", unchecked((int)0xC0000005), 100.0, 60.0, Urteil.Schlecht)]          // kurz nach dem Menü abgestürzt
        [InlineData("fahrt", unchecked((int)0xC0000005), 4000.0, 60.0, Urteil.Offen)]            // nach einer Stunde: liegt nicht am Start
        [InlineData("menue", 1, 90.0, 60.0, Urteil.Offen)]
        public void Urteil_JeEnde(string ort, int code, double sek, double menue, Urteil soll) => Assert.Equal(soll, S("normal", ort, code, sek, menue: menue).Urteilen());

        [Fact]
        public void LangesLaden_IstKeinFehler()
        {
            // 12 Minuten laden, das Fenster steht dabei 4 Minuten am Stück, die Karte rechnet aber: kein Abbruch, kein anderer Weg
            using var o = new Ordner(); var w = new Startwege(o.L); var t = T0; var st = S("normal", "", 0, zu: false); string ort = "start"; var a = new Aufpasser(st, () => new Aufpasser.Blick { Antwortet = (t - T0).TotalSeconds < 100 || (t - T0).TotalSeconds > 340, Rechenzeit = (t - T0).TotalSeconds * 3, Speicher = 2000L << 20 }, () => new SpielMeldung { Ort = ort, Menue = ort == "menue" }, () => t);
            bool hinweis = false, aufgeben = false; for (int i = 0; i < 720; i++) { t = t.AddSeconds(1); ort = i > 5 ? "laden" : "start"; Assert.True(a.Takt()); hinweis |= a.Hinweis; aufgeben |= a.Aufgeben; } Assert.True(hinweis); Assert.False(aufgeben); Assert.InRange(st.Stand, 235, 245);
            ort = "menue"; int n = 0; while (true) { t = t.AddSeconds(1); if (!a.Takt()) break; n++; } Assert.InRange(n, 58, 62); Assert.False(st.Zu); Assert.True(st.Menue); Assert.InRange(st.MenueNach, 719, 723); w.Schreiben(st); w.Gut(); Assert.Equal("normal", w.Weg); Assert.True(w.Bewaehrt); Assert.False(w.Frisch);
        }
        [Fact]
        public void StehtWirklich_DannDarfDerSpielerAbbrechen()
        {
            var t = T0; var st = S("normal", "laden", 0); var a = new Aufpasser(st, () => new Aufpasser.Blick { Antwortet = false, Rechenzeit = 12 }, () => new SpielMeldung { Ort = "laden" }, () => t); int ab = -1; for (int i = 1; i < 200 && ab < 0; i++) { t = t.AddSeconds(1); a.Takt(); if (a.Aufgeben) ab = i; } Assert.InRange(ab, 58, 64);
            st.Haengt = true; Assert.Equal(Urteil.Schlecht, st.Urteilen());
        }

        [Fact]
        public void Wege_NormalSicherDirect3D_UndWiederVonVorn()
        {
            using var o = new Ordner(); var w = new Startwege(o.L); w.Pruefen("a"); Assert.Equal("normal", w.Weg);
            w.Fertig(S("normal", "laden", unchecked((int)0xC000001D))); Assert.Equal("sicher", w.Weg); Assert.True(w.Frisch); Assert.Contains("Fenster", w.Satz);
            w = new Startwege(o.L); w.Fertig(S("sicher", "", 1, 2)); Assert.Equal("d3d12", w.Weg); Assert.Contains("Direct3D 12", w.Satz);          // steht auch nach einem Neustart des Launchers noch da
            w.Fertig(S("d3d12", "laden", unchecked((int)0xC0000005))); Assert.Equal("einfach", w.Weg); Assert.Equal("--rendering-method mobile ", Startwege.Vorne("einfach")); Assert.NotEqual("", w.Satz);
            w.Fertig(S("einfach", "laden", unchecked((int)0xC0000005))); Assert.Equal("normal", w.Weg); Assert.True(w.AlleDurch); Assert.False(w.Frisch); Assert.Equal(4, w.Liste().Count); Assert.Equal("einfach", w.Liste()[0].Weg);
        }
        [Fact]
        public void Abgewuergt_ErstNochmalSelberWeg_ShaderBleiben()
        {
            using var o = new Ordner(); var w = new Startwege(o.L); w.Pruefen("a"); Assert.Equal(Urteil.Abgewuergt, w.Fertig(S("normal", "laden", 1, 62))); Assert.Equal("normal", w.Weg); Assert.False(w.Frisch);
            w.Fertig(S("normal", "laden", 1, 80)); Assert.Equal("sicher", w.Weg); Assert.False(w.Frisch);          // zweimal: anderer Weg, aber das Übersetzte bleibt liegen
        }
        [Fact]
        public void WegDerGing_Bleibt_BisTreiberOderVersionNeu()
        {
            using var o = new Ordner(); var w = new Startwege(o.L); w.Pruefen("0.2.4.1|GTX 960 27.1"); w.Fertig(S("normal", "", 1, 2)); w.Fertig(S("sicher", "menue", 0, 600, menue: 90)); w.Pruefen("0.2.4.1|GTX 960 27.1"); Assert.Equal("sicher", w.Weg); Assert.True(w.Bewaehrt); Assert.False(w.Frisch);
            w.Fertig(S("sicher", "laden", unchecked((int)0xC0000005))); Assert.Equal("sicher", w.Weg);          // ein einzelner Absturz wirft einen guten Weg nicht weg
            w.Fertig(S("sicher", "laden", unchecked((int)0xC0000005))); Assert.Equal("d3d12", w.Weg); w.Pruefen("0.2.4.1|GTX 960 31.0"); Assert.Equal("normal", w.Weg); Assert.False(w.Bewaehrt);
        }
        [Fact]
        public void KeineGrafikImSpiel_ZaehltAuchMitRueckgabeNull() { using var o = new Ordner(); var w = new Startwege(o.L); w.Pruefen("a"); w.Fertig(S("normal", "start", 0, 20, grund: "kein_vulkan")); Assert.Equal("sicher", w.Weg); }

        [Fact]
        public void Nachtragen_WennDerLauncherSchonZuWar()
        {
            using var o = new Ordner(); var w = new Startwege(o.L); w.Pruefen("a"); var s = S("normal", "menue", 0, 120, false, menue: 60); w.Schreiben(s); w.Gut(); Assert.Equal(Urteil.Gut, w.Nachtragen(new SpielMeldung { Ort = "ende", Menue = true })); Assert.Null(w.Nachtragen(new SpielMeldung { Ort = "ende" }));
            s = S("normal", "menue", 0, 120, false, menue: 60); w.Schreiben(s); Assert.Equal(Urteil.Schlecht, w.Nachtragen(new SpielMeldung { Ort = "fahrt", Menue = true })); Assert.Equal("normal", w.Weg);          // einmal ist kein Mal
            s = S("normal", "menue", 0, 120, false, menue: 60); w.Schreiben(s); w.Nachtragen(new SpielMeldung { Ort = "fahrt", Menue = true }); Assert.Equal("sicher", w.Weg);
            using var p = new Ordner(); w = new Startwege(p.L); s = S("normal", "menue", 0, 120, false, menue: 60); w.Schreiben(s); Assert.Equal(Urteil.Gut, w.Nachtragen(new SpielMeldung()));          // Spiel 0.2.4: kein Merker mehr da
        }

        [Fact]
        public void Meldung_LiestNeuUndAlt()
        {
            using var o = new Ordner(); Assert.Equal("", SpielMeldung.Lesen(o.O).Ort); File.WriteAllText(Path.Combine(o.O, "lauf.json"), "{\"ort\":\"fahrt\",\"zeit\":\"x\"}"); var m = SpielMeldung.Lesen(o.O); Assert.Equal("fahrt", m.Ort); Assert.True(m.Menue);
            File.WriteAllText(Path.Combine(o.O, "startbericht.json"), "{\"ort\":\"start\",\"grafik\":\"d3d12\",\"grund\":\"ohne_karte\",\"menue\":false,\"weg\":\"d3d12\"}"); m = SpielMeldung.Lesen(o.O); Assert.Equal("start", m.Ort); Assert.Equal("d3d12", m.Grafik); Assert.Equal("ohne_karte", m.Grund); Assert.False(m.Menue);
        }

        /// <summary>Der Fall vom 28.12.: Beim letzten Mal ging der PC in der Fahrt aus, lauf.json liegt noch da. Stirbt das Spiel jetzt nach 2 s, darf der Launcher das nicht für "war schon im Menü" halten.</summary>
        [Fact]
        public void AlterMerker_ZaehltNicht_BisDasSpielIhnNeuSchreibt()
        {
            using var o = new Ordner(); var p = Path.Combine(o.O, "lauf.json"); File.WriteAllText(p, "{\"ort\":\"fahrt\"}"); File.SetLastWriteTimeUtc(p, T0); long alt = SpielMeldung.Merker(o.O); Assert.Equal(T0.Ticks, alt); Assert.Equal(0, SpielMeldung.Merker(Path.Combine(o.O, "gibtsnicht")));
            var m = SpielMeldung.Lesen(o.O, alt); Assert.Equal("", m.Ort); Assert.False(m.Menue); Assert.True(m.NurAlt); Assert.True(File.Exists(p));
            var t = T0; var s = new Spielstart { Zeit = T0, Merker = alt }; int n = 0; var a = new Aufpasser(s, () => new Aufpasser.Blick { Aus = ++n > 3, Code = 1, Antwortet = true, Rechenzeit = n }, () => SpielMeldung.Lesen(o.O, s.Merker), () => t = t.AddSeconds(.7)); while (a.Takt()) { }
            Assert.True(s.Zu); Assert.False(s.Menue); Assert.Equal(Urteil.Schlecht, s.Urteilen()); Assert.Equal(alt, Spielstart.Aus(s.Json_()).Merker);
            File.WriteAllText(p, "{\"ort\":\"laden\"}"); m = SpielMeldung.Lesen(o.O, alt); Assert.Equal("laden", m.Ort); Assert.False(m.NurAlt);
            using var q = new Ordner(); var w = new Startwege(q.L); w.Pruefen("a"); w.Schreiben(new Spielstart { Zeit = T0, Merker = alt }); Assert.Equal(Urteil.Abgewuergt, w.Nachtragen(new SpielMeldung { NurAlt = true }));
        }

        // ------------------------------------------------------------ Karte

        [Fact]
        public void Karte_AusDerRegistrierung()
        {
            Assert.Equal(6442450944L, Karte.Zahl(6442450944L)); Assert.Equal(4293918720L, Karte.Zahl(unchecked((int)4293918720))); Assert.Equal(1073741824L, Karte.Zahl(new byte[] { 0, 0, 0, 0x40 })); Assert.Equal(0, Karte.Zahl(null)); Assert.Equal(0, Karte.Zahl("x"));
            var nv = new Karte { Name = "NVIDIA GeForce GTX 960", Treiber = "27.21.14.5671", Datum = "9-30-2020", Speicher = 2147483648 }; var amd = new Karte { Name = "AMD Radeon(TM) Graphics", Treiber = "31.0.12027.9001", Datum = "3-30-2023", Speicher = 536870912 }; var not = new Karte { Name = "Microsoft Basic Display Adapter", Speicher = 1L << 40 };
            Assert.Equal("456.71", nv.TreiberName); Assert.Equal("31.0.12027.9001", amd.TreiberName); Assert.Equal(new DateTime(2020, 9, 30), nv.Tag); Assert.Same(nv, Karte.Staerkste(new[] { not, amd, nv })); Assert.Equal(2048, nv.SpeicherMB); Assert.Equal(262144, not.SpeicherMB);
            Assert.Contains("456.71 vom 30.09.2020", nv.ToString()); var pc = new PcDaten(); pc.Karten.AddRange(new[] { amd, nv }); Assert.Contains("2020", pc.TreiberRat(T0)); var neu = new PcDaten(); neu.Karten.Add(not); Assert.Contains("keinen richtigen Treiber", neu.TreiberRat(T0)); Assert.Equal("", new PcDaten().TreiberRat(T0));
            var alt = pc.Kennung; nv.Treiber = "32.0.15.6000"; Assert.NotEqual(alt, pc.Kennung);
        }

        // ------------------------------------------------------------ Durch die Zentrale, also so, wie der Launcher es tut

        sealed class Pult : IDisposable
        {
            public readonly Umfeld U = new Umfeld(); public Zentrale Z; public readonly List<string> Zeilen = new List<string>(); public readonly List<string> Umgebung = new List<string>(); public DateTime Jetzt = T0; public string Stand;
            public Pult()
            {
                U.Los(); U.Sys.AppDaten = Path.Combine(U.Wurzel, "AppDaten"); U.Sys.Daten.Speicher = 16L << 30; U.Sys.Daten.SpeicherFrei = 9L << 30; U.Sys.Daten.Karten.Add(new Karte { Name = "NVIDIA GeForce GTX 1050", Treiber = "27.21.14.5671", Datum = "9-30-2020", Speicher = 2147483648 }); Auf(); Stand = Z.Spielstand; Directory.CreateDirectory(Path.Combine(Stand, "logs"));
            }
            public void Auf()
            {
                Z?.Dispose(); var L = new LauncherEinstellungen(Path.Combine(U.Wurzel, "Launcherablage")) { Ziel = U.Ziel }; Z = new Zentrale(U.H, U.Sys, new NetzQuelle(U.H.Basis, U.H.Fest) { Wege = new[] { Weg.Windows } }, L, new Schalter(), U.Launcher, "", "9.0.0", a => a()) { Uhr = () => Jetzt = Jetzt.AddSeconds(1) };
                Z.Starter = (exe, zeile, o) => { Zeilen.Add(zeile); Umgebung.Add(Environment.GetEnvironmentVariable("VK_LOADER_LAYERS_DISABLE") ?? ""); return null; }; Z.Starten(); var t = Stopwatch.StartNew(); while (Z.Jetzt.Knopf != Knopf.Spielen || Z.Jetzt.Sucht) { if (t.ElapsedMilliseconds > 9000) throw new Exception("Zeit um\n" + U.Sys.Alles); System.Threading.Thread.Sleep(5); }
            }
            public SpielAus Ende(string ort, int code) { var s = Z.LetzterStart; s.Ort = ort; s.Menue = ort == "menue"; s.Zu = true; s.Code = code; s.Sekunden = 40; return Z.SpielEnde(s); }
            public void Dispose() { Z?.Dispose(); U.Dispose(); }
        }

        [Fact]
        public void Zentrale_StartetAnders_UndSagtEs()
        {
            using var p = new Pult(); var shader = Path.Combine(p.Stand, "shader_cache", "x"); Directory.CreateDirectory(shader); var staende = Path.Combine(p.Stand, "spielstand.json"); File.WriteAllText(staende, "{}");
            p.Z.Spielen(); Assert.StartsWith("-- \"--launcher=", p.Zeilen[0]); Assert.Contains("--weg=normal", p.Zeilen[0]); Assert.Contains("--grafikspeicher=2048", p.Zeilen[0]); Assert.DoesNotContain("--frisch", p.Zeilen[0]); Assert.Equal("", p.Umgebung[0]);
            var a = p.Ende("laden", 1); Assert.Contains("ZU FRÜH", a.Titel); Assert.Contains("weiter", a.Rat); Assert.True(Directory.Exists(shader)); p.Z.Spielen(); Assert.Contains("--weg=normal", p.Zeilen[1]); Assert.True(Directory.Exists(shader));
            a = p.Ende("laden", unchecked((int)0xC000001D)); Assert.Equal("Anders starten", a.Knopf); Assert.Contains("einfacher Grafik", a.Rat); Assert.Contains("2020", a.Rat); Assert.Contains("einfacher Grafik", p.Z.Jetzt.Hilfe);
            p.Z.Spielen(); Assert.Contains("--weg=sicher --frisch", p.Zeilen[2]); Assert.Equal("~implicit~", p.Umgebung[2]); Assert.Null(Environment.GetEnvironmentVariable("VK_LOADER_LAYERS_DISABLE")); Assert.False(Directory.Exists(shader)); Assert.True(File.Exists(staende));
            a = p.Ende("", 1); Assert.Contains("Direct3D 12", a.Rat); p.Z.Spielen(); Assert.StartsWith("--rendering-driver d3d12 -- ", p.Zeilen[3]); Assert.Contains("--weg=d3d12 --frisch", p.Zeilen[3]); Assert.Null(p.Ende("menue", 0)); Assert.Equal("", p.Z.Jetzt.Hilfe);
            p.Auf(); p.Z.Spielen(); Assert.Contains("--weg=d3d12", p.Zeilen[4]); Assert.DoesNotContain("--frisch", p.Zeilen[4]); p.U.Sys.Daten.Karten[0].Treiber = "32.0.15.6000"; Assert.Null(p.Ende("menue", 0)); p.Z.Spielen(); Assert.Contains("--weg=normal", p.Zeilen[5]);          // neuer Treiber: wieder normal
        }
        [Fact]
        public void Zentrale_AlleWegeDurch()
        {
            using var p = new Pult(); SpielAus a = null; foreach (var w in Startwege.Reihe) { p.Z.Spielen(); Assert.Contains("--weg=" + w, p.Zeilen.Last()); a = p.Ende("", 1); } Assert.True(a.Alle); Assert.Contains("jeder Startweg", a.Text); Assert.Contains("nvidia.de", a.Rat); Assert.Equal("Nochmal von vorn", a.Knopf); p.Z.Spielen(); Assert.Contains("--weg=normal", p.Zeilen.Last());
        }
        [Fact]
        public void Bericht_NenntKarteStartsUndSpielprotokoll_OhnePersoenliches()
        {
            using var p = new Pult(); p.Z.Spielen(); p.Z.LetzterStart.Grafik = "vulkan"; p.Z.LetzterStart.Stand = 41; p.Z.LetzterStart.StandZuletzt = 41; p.Z.LetzterStart.Speicher = 2900L << 20; p.Ende("laden", 1); p.Z.Spielen(); p.Ende("laden", unchecked((int)0xC000001D));
            var viele = string.Join("\n", Enumerable.Range(0, 90).Select(i => "[Bild] " + i + " ms bei 3.0 s: Himmel"));
            File.WriteAllText(Path.Combine(p.Stand, "logs", "godot.log"), "Godot Engine v4.7.2\n" + viele + "\nGrafikkarte: NVIDIA GeForce GTX 1050 (NVIDIA), Treiber 456.71\nFreund Max Muster ist da, Code ABCD-EFGH\nLobby ABCDEFGH offen auf 84.12.33.9\n[Version] Runde code=ABCDEFGH\nERROR: Kein Speicher in C:\\Users\\Max Muster\\AppData\\Roaming\\Godot\n   at: vulkan (res://scripts/world/sky.gd:12)\n[Grafik] ground 812 ms, Videospeicher 1900 MB\n");
            var b = p.Z.Bericht(); Assert.Contains("Grafikkarte: NVIDIA GeForce GTX 1050, Treiber 456.71 vom 30.09.2020, 2048 MB Grafikspeicher", b); Assert.Contains("Arbeitsspeicher: 16", b); Assert.Contains("Weg normal (vulkan), 40 s, Rückgabe 1, kam bis: Laden, Fenster stand 41 s, auch am Ende, Arbeitsspeicher 2900 MB", b); Assert.Contains("Rückgabe C000001D", b); Assert.Contains("Startweg: sicher, noch nicht probiert", b);
            Assert.Contains("[Grafik] ground 812 ms", b); Assert.Contains("ERROR: Kein Speicher in <C:", b); Assert.DoesNotContain("Muster", b); Assert.DoesNotContain("ABCD", b); Assert.DoesNotContain("84.12", b); var spiel = b.Substring(b.IndexOf("---- Spiel")).Split('\n'); Assert.InRange(spiel.Length, 55, 61);
        }
    }
}
