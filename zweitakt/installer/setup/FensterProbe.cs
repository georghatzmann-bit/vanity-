// Bildprobe (/bilder=ORDNER): alle Seiten der Reihe nach als PNG, in mehreren Fenstergrößen, dazu der Startfilm in zwölf Bildern. Lädt und ändert nichts.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace ZweitaktSetup
{
    public partial class Fenster
    {
        static Zustand Lage(Knopf k, string satz, string hilfe = "") { return new Zustand { Knopf = k, KnopfText = k.ToString(), KnopfAn = true, Satz = satz, Hilfe = hilfe, LauncherVersion = "2.2.0", Neueste = "0.2.1", Verbindung = Ampel.Gruen, VerbindungText = "Verbunden", Suche = SuchStand.Aktuell, ZuletztGesucht = new DateTime(2026, 12, 25, 13, 5, 0, DateTimeKind.Utc), Download = 1380000000, VorschlagOrdner = @"C:\Spiele\ZweitaktHeimsheim", Neuigkeiten = neues }; }
        static readonly Neues[] neues = {
            new Neues { Version = "0.2.1", Datum = "2026-12-26", Punkte = { "Lenken, Bremsen und Kamera sind neu. Das Moped liegt ruhiger und macht, was du willst.", "Wheelies musst du jetzt wirklich halten: mit Gas und Hinterradbremse.", "Der Ton stürzt nicht mehr ab und das Ruckeln ist weg.", "Neuer Launcher mit Garage, Neuigkeiten und eigenem Startfilm.", "Updates findet er jetzt immer, egal wo das Spiel liegt." } },
            new Neues { Version = "0.2.0", Datum = "2026-12-25", Punkte = { "Zwei neue Bikes: die E Ride Pro SR fährt mit Akku, die Beta RR 50 hat einen Zweitakter.", "Am Anfang suchst du dir aus neun Bikes dein eigenes Startmoped aus.", "Shift ist die Kupplung: mit Vollgas halten und loslassen, dann kommt das Vorderrad hoch.", "Musik, Motor und alles andere lassen sich einzeln leiser machen." } },
            new Neues { Version = "0.1.1", Datum = "2026-12-24", Punkte = { "Beim Zweirad-Händler sind jetzt alle Mopeds vollständig zu sehen." } }, new Neues { Version = "0.1.0", Datum = "2026-12-24", Punkte = { "Die erste Testversion von Heimsheim zum Ausprobieren." } } };

        async Task Bilderprobe(string ordner)
        {
            Directory.CreateDirectory(ordner); probe = true; Beweg.Ruhig = true; int fehler = 0; double b = 1280, h = 760, m = 1; string gr = "a"; var nur = (Environment.GetEnvironmentVariable("ZWEITAKT_PROBE") ?? "").Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries);
            Func<string, bool> soll = n => nur.Length == 0 || nur.Any(x => n.StartsWith(x) || (gr + "_" + n).StartsWith(x));
            Func<string, Func<Task>, Task> knips = async (name, tun) => { if (!soll(name)) return; try { if (tun != null) await tun(); await Dispatcher.InvokeAsync(() => { }, DispatcherPriority.ApplicationIdle); await Task.Delay(60); await Dispatcher.InvokeAsync(() => { }, DispatcherPriority.ApplicationIdle); Knipse(Path.Combine(ordner, gr + "_" + name + ".png"), b, h, m); } catch (Exception x) { fehler++; App.Sys.Protokoll("Bild " + name + ": " + x); } };
            Action<Zustand> z = x => { App.Z.Zeigen(x); Malen(x); }; Func<string, double, Task> szene = async (n, t) => { if (Bild.Szene == null || Bild.Szene.Name != n) Bild.Setzen(await Task.Run(() => Szene.Laden(n))); Bild.Zeit = t; Bild.Malen(0); }; Func<string, Func<Task>> mit = n => () => szene(n, 3);
            try
            {
                Fahrer.Probe("schwalbe", "schwalbe"); SStart.TippFest(0); var groessen = new[] { new { G = "a", B = 1280.0, H = 760.0, M = 1.0 }, new { G = "b", B = 1600.0, H = 900.0, M = 1.0 }, new { G = "c", B = 1920.0, H = 1080.0, M = 1.0 }, new { G = "d", B = 1280.0, H = 696.0, M = 1.5 }, new { G = "e", B = 960.0, H = 600.0, M = 1.0 } };
                // der Startfilm
                Wurzel.HorizontalAlignment = HorizontalAlignment.Left; Wurzel.VerticalAlignment = VerticalAlignment.Top; Wurzel.Margin = new Thickness(0); gr = "film"; Wurzel.Width = b; Wurzel.Height = h; Masstab(); int nr = 0; foreach (var t in new[] { .4, .62, 1.0, 1.40, 1.9, 2.32, 2.55, 3.1, 3.82, 4.05, 4.6, 5.5 }) { double u = t; await knips((++nr).ToString("00"), async () => { Film.Visibility = Visibility.Visible; Film.Stellen(u); Bild.Regie = q => Auftakt.Film(u); await szene(Auftakt.Szenenname(u, "s51"), u); }); }
                Film.Visibility = Visibility.Collapsed; Bild.Regie = q => Stimmung.Ruhe; Leiste.Opacity = Kopf.Opacity = Verlaeufe.Opacity = 1; foreach (var k in wege.Keys) k.Opacity = 1; aktuell = null; z(Lage(Knopf.Moment, "")); Zeige(SStart);
                foreach (var g in groessen)
                {
                    gr = g.G; b = g.B; h = g.H; m = g.M; if (nur.Length > 0 && !nur.Any(x => x.StartsWith(gr + "_") || x.Length > 0 && char.IsDigit(x[0]))) continue; Width = b + 40; Height = h + 60; await Task.Delay(120); Wurzel.Width = b; Wurzel.Height = h; UpdateLayout(); Masstab(); bool alles = gr == "a"; Gehe(SStart);
                    var neu = Lage(Knopf.Installieren, "Noch nicht installiert. Einmal 1,38 GB laden, dann geht es los.", "Spiel ist schon da? Dann wähle seinen Ordner."); await knips("01_installieren", async () => { z(neu); await szene("s51", 3); });
                    var spielen = Lage(Knopf.Spielen, "Du hast die neueste Version 0.2.1."); spielen.IstInstalliert = true; spielen.Installiert = "0.2.1"; spielen.Ordner = spielen.VorschlagOrdner; spielen.ZuletztGespielt = DateTime.UtcNow.Date.AddHours(-3); await knips("02_spielen", async () => { z(spielen); await szene("schwalbe", 5); });
                    var update = Lage(Knopf.Aktualisieren, "Version 0.2.1 ist da. Dafür werden 46 MB geladen. Deine Spielstände bleiben.", "Es geht gleich von selbst los."); update.IstInstalliert = update.ErstMalSpielen = true; update.Installiert = "0.2.0"; update.Ordner = update.VorschlagOrdner; update.AutomatikIn = 4; update.UpdateGroesse = 46000000; await knips("03_update", async () => { z(update); await szene("beta", 6); });
                    if (alles)
                    {
                        var ohne = Lage(Knopf.Spielen, "Die Verbindung zum Server klappt gerade nicht. Spielen geht trotzdem.", "Prüfe dein WLAN oder Kabel. Der Launcher versucht es von allein wieder."); ohne.IstInstalliert = true; ohne.Installiert = "0.2.0"; ohne.Verbindung = Ampel.Rot; ohne.VerbindungText = "Kein Internet"; ohne.Suche = SuchStand.KeineVerbindung; ohne.SuchText = "Die Verbindung zum Server klappt gerade nicht."; await knips("04_ohne_netz", async () => { z(ohne); await szene("eride", 7); });
                        update.AutomatikIn = -1; update.Hilfe = ""; update.LauncherBereit = true; update.LauncherMeldung = "Der Launcher hat eine neue Version. Starte ihn einmal neu."; await knips("05_launcher", () => { z(update); return Task.FromResult(0); });
                        await knips("06_leiste", () => { Breit(true); return Task.FromResult(0); }); Breit(false);
                    }
                    z(spielen); await knips("10_garage", async () => { Gehe(SGarage); SGarage.Aufschlagen("schwalbe"); await Task.Delay(900); }); if (alles) foreach (var id in new[] { "eride", "beta" }) await knips("11_garage_" + id, async () => { Gehe(SGarage); SGarage.Aufschlagen(id); await Task.Delay(700); });
                    await knips("20_neu", () => { Gehe(SNeu); return Task.FromResult(0); });
                    var laedt = Lage(Knopf.Moment, "Version 0.2.1 wird geladen"); laedt.IstInstalliert = true; laedt.Installiert = "0.2.0"; laedt.Arbeit = Taetigkeit.Aktualisieren; laedt.KannPause = laedt.KannAnhalten = true; laedt.Stand = new Fortschritt { Phase = Phase.Laden, Text = laedt.Satz, Anteil = .42, Geladen = 580000000, Gesamt = 1380000000, Tempo = 23.4e6, Rest = TimeSpan.FromSeconds(34) }; var r = new Random(4); double w = 14e6; laedt.TempoKurve = Enumerable.Range(0, 96).Select(i => w += (23e6 - w) * .06 + (r.NextDouble() - .5) * 4.2e6).ToArray();
                    await knips("30_laden", async () => { z(laedt); Gehe(SLaden); SLaden.Zeigen(laedt); for (int i = 0; i < 40; i++) SLaden.Zeigen(laedt); await Task.Delay(100); }); if (alles) await knips("31_start_laden", () => { Gehe(SStart); return szene("s51", 3); });
                    laedt.Stand.Wartet = true; laedt.Stand.Rest = null; laedt.Satz = laedt.Stand.Text = "Keine Verbindung"; await knips("33_kein_netz", () => { z(laedt); Gehe(SLaden); return Task.FromResult(0); }); if (alles) { await knips("34_kein_netz_leiste", () => { Breit(true); return Task.FromResult(0); }); Breit(false); await knips("35_start_kein_netz", () => { Gehe(SStart); return szene("s51", 3); }); laedt.Stand.Wartet = false; laedt.Pause = true; await knips("36_pause", () => { z(laedt); Gehe(SLaden); return Task.FromResult(0); }); await knips("37_start_pause", () => { Gehe(SStart); return Task.FromResult(0); }); laedt.Pause = false; laedt.Verbindung = Ampel.Rot; laedt.VerbindungText = "Kein Internet"; laedt.Satz = "Version 0.2.1 wird geladen"; await knips("38_wieder_da", () => { z(laedt); Gehe(SLaden); return Task.FromResult(0); }); }
                    await knips("32_downloads", () => { z(spielen); Gehe(SLaden); SLaden.Probe(new[] { new VerlaufEintrag { Zeit = DateTime.UtcNow.AddHours(-2), Was = "Aktualisiert", Von = "0.2.0", Nach = "0.2.1", Bytes = 46000000, Sekunden = 9, Gut = true }, new VerlaufEintrag { Zeit = DateTime.UtcNow.AddHours(-3), Was = "Angehalten", Von = "0.2.0", Text = "Was schon da ist, bleibt da.", Bytes = 12000000 }, new VerlaufEintrag { Zeit = DateTime.UtcNow.AddDays(-1), Was = "Startklar", Nach = "0.2.0", Bytes = 1380000000, Sekunden = 80, Gut = true } }); return Task.FromResult(0); });
                    await knips("40_einstellungen", () => { Gehe(SEinst); return Task.FromResult(0); });
                    Dialog.ProbePlatz = new PlatzAuskunft { Gut = true, Frei = 212000000000, Gesamt = 480000000000, Braucht = 2360000000, Laufwerk = "C:", Text = "Braucht 2,36 GB. Auf C: sind 212 GB frei." }; await knips("50_ordner", async () => { z(neu); Gehe(SStart); await szene("s51", 3); var egal = Dialog.OrtFragen("WOHIN DAMIT?", "Das Spiel bekommt dort einen eigenen Ordner.", neu.VorschlagOrdner, "Installieren", true); }); Dialog.Fertig(-1);
                    if (!alles) continue;
                    await knips("51_fehler", () => { var egal = Dialog.Fragen("ABGEWÜRGT.", "Die Verbindung zum Server klappt gerade nicht.", "Prüfe dein Internet und klicke auf \u201eNochmal\u201c. Es geht dann dort weiter, wo es aufgehört hat.", new[] { "!Nochmal", "Bericht kopieren", "Im Browser laden", "-Schließen" }, null, null, true); return Task.FromResult(0); }); Dialog.Fertig(-1);
                    await knips("52_entfernen", () => { var egal = Dialog.Fragen("MOTOR AUS?", "Das Spiel wird von deinem PC gelöscht.", "", new[] { "xEntfernen", "-Abbrechen" }, "Spielstände auch löschen", "Mopeds, Geld und Einstellungen sind dann weg."); return Task.FromResult(0); }); Dialog.Fertig(-1);
                    // Das Spiel ging gleich wieder aus: dieselben Sätze wie im echten Ablauf (Zustand.cs, Sagen)
                    var pw = new Startwege(new LauncherEinstellungen(Path.Combine(ordner, "ablage"))); pw.Pruefen("probe"); int pn = 0; foreach (var f in new[] { new Spielstart { Zu = true, Code = 1, Ort = "laden", Sekunden = 62, Weg = "normal" }, new Spielstart { Zu = true, Code = unchecked((int)0xC000001D), Ort = "laden", Sekunden = 40, Weg = "normal" }, new Spielstart { Zu = true, Code = 1, Sekunden = 2, Weg = "sicher" }, new Spielstart { Zu = true, Code = 1, Sekunden = 2, Weg = "d3d12" }, new Spielstart { Zu = true, Code = 1, Sekunden = 2, Weg = "einfach" } })
                    { var u = pw.Fertig(f); var sa = Zentrale.Sagen(pw, u, f, pn == 1 ? "Dein Grafiktreiber ist von 2020. Hol dir den neuesten von nvidia.de." : ""); await knips("53_spiel_aus_" + ++pn, () => { z(spielen); Gehe(SStart); var egal = Dialog.Fragen(sa.Titel, sa.Text, sa.Rat, new[] { "!" + sa.Knopf, "Bericht kopieren", "-Schließen" }, null, null, true); return Task.FromResult(0); }); Dialog.Fertig(-1); }
                    foreach (var lang in new[] { false, true }) if (soll("54_begleiter")) { var bg = new Begleiter { Left = 0, Top = 0 }; bg.Setzen(lang ? 96 : 7, lang ? 171 : 34, lang); bg.Show(); await Task.Delay(300); bg.Bildchen(Path.Combine(ordner, "a_54_begleiter" + (lang ? "_lang" : "") + ".png")); bg.Close(); }
                    await knips("60_weg", () => { SWeg.Setzen("Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."); Zeige(SWeg); return Task.FromResult(0); });
                }
            }
            catch (Exception x) { fehler++; App.Sys.Protokoll("Bildprobe: " + x); }
            File.WriteAllText(Path.Combine(ordner, "fertig.txt"), fehler == 0 ? "gut" : fehler + " Fehler, siehe Protokoll"); schliesst = true; Close(); App.Ende(fehler == 0 ? 0 : 1);
        }

        void Knipse(string datei, double b, double h, double m)
        {
            UpdateLayout(); Bild.Malen(0); var r = new RenderTargetBitmap((int)(b * m), (int)(h * m), 96 * m, 96 * m, PixelFormats.Pbgra32); r.Render(Wurzel); var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(r)); using (var f = File.Create(datei)) p.Save(f);
        }
    }
}
