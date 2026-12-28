// Die Schnittstelle zwischen Kern und Oberfläche. Die Oberfläche malt nur ab, was in Zustand steht, und ruft die Methoden der Zentrale. Ohne WPF, darum in installer/test prüfbar.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    /// <summary>Was der große Knopf gerade tut.</summary>
    public enum Knopf { Moment, Installieren, Weiterladen, Aktualisieren, Spielen }
    public enum SuchStand { NochNicht, Sucht, Aktuell, NeueVersion, KeineVerbindung }
    public enum Ampel { Grau, Gruen, Gelb, Rot }
    public enum Taetigkeit { Keine, Installieren, Aktualisieren, Reparieren, Umziehen, Entfernen }

    /// <summary>Abbild von allem, was die Oberfläche zeigt. Wird bei jeder Änderung neu gebaut und danach nicht mehr verändert.</summary>
    public sealed class Zustand
    {
        // der große Knopf
        public Knopf Knopf = Knopf.Moment; public string KnopfText = "Moment …"; public bool KnopfAn, ErstMalSpielen;
        /// <summary>Was los ist (immer gefüllt) und was hilft (oder leer).</summary>
        public string Satz = "", Hilfe = "";
        // Versionen. Leer = unbekannt
        public bool IstInstalliert; public string Installiert = "", Neueste = "", Ordner = "";
        // Suche nach Updates
        public SuchStand Suche; public bool Sucht; public string SuchText = ""; public DateTime? ZuletztGesucht; public Ampel Verbindung; public string VerbindungText = "";
        // Update
        public long UpdateGroesse = -1, Download, Platz; public bool AllesNeu, Automatik = true; public int AutomatikIn = -1, AutomatikVon = Zentrale.AutomatikSekunden;
        // Arbeit
        public Taetigkeit Arbeit; public Fortschritt Stand = new Fortschritt(); public bool Pause, KannPause, KannAnhalten; public double[] TempoKurve = new double[0]; public SetupFehler Fehler;
        // Spiele, die schon auf dem PC liegen
        public IReadOnlyList<Installation> Funde = new Installation[0]; public string VorschlagOrdner = "";
        // der Launcher selbst
        public string LauncherVersion = "", LauncherNeueste = "", LauncherMeldung = ""; public bool LauncherBereit;
        public IReadOnlyList<Neues> Neuigkeiten = new Neues[0]; public bool SpielLaeuft; public DateTime? ZuletztGespielt;
    }

    /// <summary>Ein Auftrag ist zu Ende: gut, mit Fehler oder angehalten.</summary>
    public sealed class Ergebnis
    {
        public Taetigkeit Arbeit; public bool Gut, Abgebrochen;
        /// <summary>Ging ohne Klick los. Klappt das nicht, ist Abgebrochen gesetzt und der Grund steht in Zustand.Satz: niemand hat etwas angeklickt, also springt auch keine Fehlermeldung auf.</summary>
        public bool VonSelbst;
        public string Titel = "", Text = ""; public SetupFehler Fehler;
    }
    public sealed class Antwort { public bool Gut; public string Text = ""; }
    public sealed class PlatzAuskunft { public bool Gut; public long Frei, Gesamt, Braucht; public string Laufwerk = "", Text = ""; }

    /// <summary>Das Spiel ging nicht ordentlich aus: was der Launcher dazu sagt.</summary>
    public sealed class SpielAus { public string Titel = "GLEICH WIEDER\nAUSGEGANGEN.", Text = "", Rat = "", Knopf = "Nochmal von vorn"; public bool Alle; }

    public sealed class Zentrale : IDisposable
    {
        public const int AutomatikSekunden = 6;
        /// <summary>So groß darf ein Update höchstens sein, damit es ohne Klick losgeht.</summary>
        public long AutoHoechstens = 600L * 1000 * 1000;
        /// <summary>So oft sieht der Launcher von selbst nach, und so bald nach einem Fehlschlag wieder.</summary>
        public TimeSpan Abstand = TimeSpan.FromMinutes(5); public TimeSpan[] NachFehler = { TimeSpan.FromSeconds(20), TimeSpan.FromSeconds(45), TimeSpan.FromMinutes(2) }; public TimeSpan AbstandVorn = TimeSpan.FromSeconds(60);
        public Func<DateTime> Uhr = () => DateTime.UtcNow;

        readonly Herkunft h; readonly ISystem sys; readonly Quelle q; readonly LauncherEinstellungen l; readonly Schalter s; readonly string selbst, original, version; readonly Action<Action> faden; readonly Erneuerung neuLauncher; readonly object schloss = new object();
        /// <summary>Alles auf dem Faden der Oberfläche.</summary>
        public event Action<Zustand> Geaendert = z => { }; public event Action<Ergebnis> Erledigt = e => { }; public event Action Schliessen = () => { };
        /// <summary>Vom Programm gesetzt: Programm starten, einzige Instanz freigeben, laufende EXE aus dem Weg räumen, Rest aus dem Temp-Ordner erledigen, eigene Ablage löschen.</summary>
        public Func<string, string, string, Process> Starter = (exe, zeile, ordner) => Process.Start(new ProcessStartInfo(exe, zeile) { WorkingDirectory = ordner, UseShellExecute = false });
        /// <summary>Welcher Startweg dran ist und wie die letzten Starts ausgingen (Startweg.cs).</summary>
        public Startwege Wege;
        public Action Freigeben = () => { }, ResteWeg = () => { }; public Func<string, bool> Beiseite = o => true; public Func<bool, bool> AusTemp = staende => false;
        /// <summary>Feineinstellung des Arbeiters, nur für Prüfungen.</summary>
        public Action<Einrichter> Einstellen = e => { };

        Installation da; Manifest m; bool gestartet, lokalFertig, sucht, online, angefasst, spielLaeuft, angefangen, festgelegt; SetupFehler netzfehler; DateTime? gesucht; DateTime naechste = DateTime.MaxValue, begonnen, spielGeprueft; int fehlschlaege; long groesse = -1; string groesseFuer = "";
        List<Installation> funde = new List<Installation>(); DateTime? automatikBis; string spaeterFuer = "", versuchtFuer = ""; string launcherPfad, launcherMeldung = "", launcherNeueste = ""; bool launcherLaeuft, neustart, fehlerVonSelbst; int launcherPannen; string suchWeg = ""; Task laufendeSuche; Timer takt; int imTakt;
        Taetigkeit arbeit; Fortschritt stand = new Fortschritt(); bool nichtMehr, verwerfen; Einrichter einrichter; CancellationTokenSource halt; SetupFehler fehler; Func<Task<bool>> nochmal; readonly List<double> kurve = new List<double>(); Zustand jetzt = new Zustand(), gezeigt;

        public Zentrale(Herkunft herkunft, ISystem system, Quelle quelle, LauncherEinstellungen einstellungen, Schalter schalter, string selbstDatei, string originalDatei, string launcherVersion, Action<Action> oberflaeche)
        {
            h = herkunft; sys = system; q = quelle; l = einstellungen; s = schalter; selbst = selbstDatei; original = string.IsNullOrEmpty(originalDatei) ? selbstDatei : originalDatei; version = launcherVersion; faden = oberflaeche; neuLauncher = new Erneuerung(selbst, version, l.Ordner, sys); Wege = new Startwege(l);
            var n = q as NetzQuelle; if (n != null) { n.Notiz = sys.Protokoll; n.Probiert = (nr, von) => { lock (schloss) { if (!sucht) return; suchWeg = nr < 2 ? "" : "Das dauert länger, ich probiere Weg " + nr + " von " + von + " …"; } if (nr > 1) Melden(); }; } m = l.Gemerkt(); jetzt = Bild();
        }
        public Zustand Jetzt { get { lock (schloss) return gezeigt ?? jetzt; } }
        /// <summary>Für die Bildprobe: zeigt einen beliebigen Zustand, ohne etwas zu tun.</summary>
        public void Zeigen(Zustand z) { lock (schloss) gezeigt = z; faden(() => Geaendert(z)); }
        public IReadOnlyList<VerlaufEintrag> Verlauf { get { return l.Verlauf(); } }
        public Installation Installation { get { lock (schloss) return da; } }
        public void Dispose() { if (takt != null) takt.Dispose(); var c = halt; if (c != null) try { c.Cancel(); } catch (ObjectDisposedException) { } }

        // ------------------------------------------------------------ Bild des Zustands

        bool NeuesDa { get { return da != null && m != null && Einrichter.Vergleich(da.Version, m.Version) < 0; } }
        bool Kaputt { get { return da != null && Einrichter.Zahlen(da.Version) == new Version(0, 0, 0, 0); } }
        /// <summary>Meldungen kommen von mehreren Fäden und können sich überholen. Darum zählt beim Ankommen immer der neueste Stand, sonst bliebe nach dem Ende ein altes "lädt" stehen.</summary>
        void Melden() { lock (schloss) { jetzt = Bild(); if (gezeigt != null) return; } faden(() => { lock (reihe) Geaendert(Jetzt); }); }
        readonly object reihe = new object();

        Zustand Bild()
        {
            var z = new Zustand { IstInstalliert = da != null, Installiert = da == null || Kaputt ? "" : da.Version, Ordner = da == null ? "" : da.Ordner, Neueste = m == null ? "" : m.Version, Sucht = sucht, ZuletztGesucht = gesucht, Automatik = l.Automatisch, Arbeit = arbeit, Stand = stand, Fehler = fehler, SpielLaeuft = spielLaeuft, Funde = funde.ToArray(), VorschlagOrdner = Vorschlag, LauncherVersion = version, LauncherNeueste = launcherNeueste, LauncherBereit = launcherPfad != null, LauncherMeldung = launcherMeldung };
            if (m != null) { z.Neuigkeiten = m.Neu; z.Download = m.Download; z.Platz = m.Entpackt; } var w = l.Wert("gespielt", ""); DateTime g; if (w.Length > 0 && DateTime.TryParse(w, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.RoundtripKind, out g)) z.ZuletztGespielt = g;
            bool neu = NeuesDa, weg = netzfehler != null && !online; z.UpdateGroesse = neu && groesseFuer == da.Version + ">" + m.Version ? groesse : -1; z.AllesNeu = neu && z.UpdateGroesse >= 0 && z.UpdateGroesse > .9 * m.Download; if (automatikBis.HasValue) z.AutomatikIn = Math.Max(0, (int)Math.Ceiling((automatikBis.Value - Uhr()).TotalSeconds));
            var d = netzfehler == null ? null : netzfehler.Diagnose; string grund = netzfehler == null ? "" : netzfehler.Message, rat = netzfehler == null ? "" : netzfehler.Rat, lade = m == null ? "" : Einrichter.Groesse(m.Download);

            z.Suche = sucht ? SuchStand.Sucht : weg ? SuchStand.KeineVerbindung : !online ? SuchStand.NochNicht : neu ? SuchStand.NeueVersion : SuchStand.Aktuell;
            z.SuchText = z.Suche == SuchStand.Sucht ? suchWeg.Length > 0 ? suchWeg : "Ich sehe nach …" : z.Suche == SuchStand.KeineVerbindung ? grund : z.Suche == SuchStand.NochNicht ? "" : neu ? "Neue Version " + m.Version + " ist da." : da != null ? "Du hast die neueste Version " + da.Version + "." : "Die neueste Version ist " + m.Version + ".";
            z.Verbindung = weg ? d != null && (d.Grund == Netzgrund.Fehlt || d.Grund == Netzgrund.Stoerung) ? Ampel.Gelb : Ampel.Rot : online ? Ampel.Gruen : Ampel.Grau; z.VerbindungText = weg ? d != null ? d.Kurz : "Keine Verbindung" : online ? q.AusOrdner ? "Aus Ordner" : "Verbunden" : "Verbinde …";

            z.Knopf = !lokalFertig && da == null ? Knopf.Moment : da == null ? angefangen ? Knopf.Weiterladen : Knopf.Installieren : (neu || Kaputt) && (!weg || Kaputt) ? angefangen ? Knopf.Weiterladen : Knopf.Aktualisieren : Knopf.Spielen;
            z.KnopfText = z.Knopf == Knopf.Moment ? "Moment …" : z.Knopf.ToString(); z.KnopfAn = z.Knopf != Knopf.Moment && arbeit == Taetigkeit.Keine; z.ErstMalSpielen = da != null && !Kaputt && (z.Knopf == Knopf.Aktualisieren || z.Knopf == Knopf.Weiterladen) && arbeit == Taetigkeit.Keine && !spielLaeuft;
            if (spielLaeuft && arbeit == Taetigkeit.Keine) { z.KnopfAn = false; z.KnopfText = "Läuft gerade"; }

            if (arbeit != Taetigkeit.Keine) z.Satz = stand.Text;
            else if (spielLaeuft) { z.Satz = "Das Spiel läuft gerade."; if (neu) z.Hilfe = "Version " + m.Version + " ist da. Beende das Spiel, dann kommt sie drauf."; }
            else if (z.Knopf == Knopf.Moment) z.Satz = "Ich schaue nach, ob das Spiel schon da ist.";
            else if (da == null) { z.Satz = weg ? grund : angefangen ? "Ein Teil liegt schon da. Der Rest kommt jetzt." : lade.Length > 0 ? "Noch nicht installiert. Einmal " + lade + " laden, dann geht es los." : "Noch nicht installiert. Einmal laden, dann geht es los."; z.Hilfe = weg ? rat : "Spiel ist schon da? Dann wähle seinen Ordner."; }
            else if (Kaputt) { z.Satz = "Dein Spiel ist nicht vollständig. Einmal aktualisieren, dann läuft es wieder."; if (weg) z.Hilfe = grund + " " + rat; }
            else if (neu && weg) { z.Satz = "Version " + m.Version + " gibt es schon, aber: " + grund; z.Hilfe = rat; }
            else if (neu && fehler != null && fehlerVonSelbst) { z.Satz = "Version " + m.Version + " ist da, aber das Laden hat nicht geklappt: " + fehler.Message; z.Hilfe = fehler.Rat; }
            else if (neu) { z.Satz = "Version " + m.Version + " ist da. " + (z.UpdateGroesse < 0 ? "Deine Spielstände bleiben." : z.AllesNeu ? "Dieses eine Mal kommt alles neu: " + Einrichter.Groesse(z.UpdateGroesse) + ". Deine Spielstände bleiben." : "Dafür werden " + Einrichter.Groesse(Math.Max(1, z.UpdateGroesse)) + " geladen. Deine Spielstände bleiben."); if (z.AutomatikIn >= 0) z.Hilfe = "Es geht gleich von selbst los."; }
            else if (weg) { z.Satz = grund + " Spielen geht trotzdem."; z.Hilfe = rat; }
            else z.Satz = online ? "Du hast die neueste Version " + da.Version + "." : "Alles bereit. Ich schaue noch nach, ob es etwas Neues gibt.";
            if (z.Knopf == Knopf.Spielen && !spielLaeuft && arbeit == Taetigkeit.Keine && Wege.Frisch && z.Hilfe.Length == 0) z.Hilfe = "Letztes Mal ging das Spiel gleich wieder aus. " + Wege.Satz;
            if (arbeit != Taetigkeit.Keine) { var e = einrichter; z.Pause = e != null && e.Pause.An; z.KannAnhalten = !nichtMehr && arbeit != Taetigkeit.Entfernen; z.KannPause = z.KannAnhalten && (stand.Phase == Phase.Laden || z.Pause); lock (kurve) z.TempoKurve = kurve.ToArray(); }
            return z;
        }

        /// <summary>Wohin ein neues Spiel kommt: der gewünschte Ordner, ein angefangener Download, sonst der übliche Platz.</summary>
        string Vorschlag { get { return s.Ordner.Length > 0 ? s.Ordner : l.Ziel.Length > 0 && Einrichter.Angefangen(l.Ziel) ? l.Ziel : sys.StandardOrdner; } }

        // ------------------------------------------------------------ Start und Takt

        /// <summary>Einmal, sobald das Fenster da ist. Sucht vorhandene Spiele und die neueste Version, danach alle paar Minuten von selbst.</summary>
        public void Starten()
        {
            lock (schloss) { if (gestartet) return; gestartet = true; begonnen = Uhr(); }
            Task.Run(() => { neuLauncher.Aufraeumen(); }); var lokal = Task.Run(() => Umsehen());
            takt = new Timer(x => Takt(), null, 500, 500); var egal = Suche_(false, lokal);
        }

        /// <summary>Alle vorhandenen Spiele finden. Erst der eigene Ordner, das geht sofort, dann der ganze Rest.</summary>
        void Umsehen()
        {
            try
            {
                var neben = Path.GetDirectoryName(original); var schnell = s.Ordner.Length > 0 ? Suche.Genau(s.Ordner, sys) ?? Suche.Genau(Path.Combine(s.Ordner, Einrichter.Unterordner), sys) : Suche.Genau(neben, sys) ?? Suche.Genau(l.Ziel, sys);
                if (schnell != null) { schnell.Woher = s.Ordner.Length > 0 ? "" : "neben dem Launcher"; Nehmen(schnell, null); }
                if (s.Ordner.Length == 0)
                {
                    var orte = new List<Fundort> { new Fundort(neben, "neben dem Launcher", true), new Fundort(l.Ziel, "wo es zuletzt war") }; orte.AddRange(sys.Fundorte()); var alle = Suche.Alle(orte, sys);
                    // Ein richtig installiertes Spiel geht vor einer losen Kopie, eine vollständige vor einer kaputten
                    var beste = schnell ?? alle.OrderBy(i => Einrichter.Zahlen(i.Version) == new Version(0, 0, 0, 0) ? 2 : i.Lose ? 1 : 0).FirstOrDefault(); Nehmen(beste, alle);
                }
                Installation d; lock (schloss) { lokalFertig = true; d = da; angefangen = Einrichter.Angefangen(d != null ? d.Ordner : Vorschlag); }
                if (d != null && s.Bilder.Length == 0 && !sys.Laeuft(h.Exe)) Nachtragen();
                if (d != null && !d.Lose) { sys.Protokoll("Installiert: Version " + d.Version + (d.Uralt ? " (alter Installer)" : "") + " in " + d.Ordner); if (!d.Uralt && s.Bilder.Length == 0 && sys.Beschreibbar(d.Ordner)) Arbeiter(null).LauncherMitnehmen(Auftrag_(d.Ordner, d.Desktop, d.Startmenue), d.Ordner); }
            }
            catch (Exception e) { sys.Protokoll("Suche: " + e); lock (schloss) lokalFertig = true; }
            Melden();
        }
        void Nehmen(Installation i, List<Installation> alle) { lock (schloss) { if (alle != null) funde = alle; if (!festgelegt && arbeit == Taetigkeit.Keine && i != null) da = i; } Melden(); }

        /// <summary>Zweimal je Sekunde. Öffentlich für die Prüfungen.</summary>
        public void Takt()
        {
            if (Interlocked.Exchange(ref imTakt, 1) == 1) return;
            try
            {
                var t = Uhr(); bool malen = false, los = false, suchen = false, fragen = false;
                lock (schloss)
                {
                    if (arbeit != Taetigkeit.Keine) { lock (kurve) { kurve.Add(einrichter != null && einrichter.Pause.An || stand.Phase != Phase.Laden ? 0 : stand.Tempo); if (kurve.Count > 120) kurve.RemoveAt(0); } }
                    if (leisteNeu) { leisteNeu = false; AutomatikPruefen(); malen |= automatikBis.HasValue; }
                    if (automatikBis.HasValue) { malen = true; if (spielLaeuft || arbeit != Taetigkeit.Keine || !NeuesDa) automatikBis = null; else if (t >= automatikBis.Value) { automatikBis = null; versuchtFuer = m.Version; los = true; sys.Protokoll("Das Update auf " + m.Version + " geht von selbst los"); } }
                    suchen = !sucht && arbeit == Taetigkeit.Keine && t >= naechste && !neustart; fragen = (t - spielGeprueft).TotalSeconds >= 3 && arbeit == Taetigkeit.Keine; if (fragen) spielGeprueft = t;
                }
                if (fragen) { bool an = sys.Laeuft(h.Exe); lock (schloss) if (an != spielLaeuft) { spielLaeuft = an; malen = true; if (!an) AutomatikPruefen(); } }
                if (malen) Melden(); if (los) faden(() => { var egal = Aktualisieren_(true); }); else if (suchen) { var egal = Suche_(false, null); }
            }
            catch (Exception e) { sys.Protokoll("Takt: " + e.Message); }
            finally { Interlocked.Exchange(ref imTakt, 0); }
        }

        // ------------------------------------------------------------ Nach Updates suchen

        /// <summary>Der Knopf "Nach Updates suchen".</summary>
        public Task Suchen() { return Suche_(true, null); }
        /// <summary>Das Fenster kam nach vorn: neu nachsehen, wenn das letzte Mal länger her ist.</summary>
        public void FensterVorn() { bool ja; lock (schloss) ja = gestartet && !sucht && arbeit == Taetigkeit.Keine && !neustart && (!gesucht.HasValue || Uhr() - gesucht.Value >= AbstandVorn); if (ja) { var egal = Suche_(false, null); } }

        Task Suche_(bool vonHand, Task lokal) { lock (schloss) { if (sucht && laufendeSuche != null) return laufendeSuche; if (neustart || arbeit != Taetigkeit.Keine && !vonHand) return Task.FromResult(0); sucht = true; suchWeg = ""; Task t = Task.Run(() => SucheJetzt(vonHand, lokal)); laufendeSuche = t; } Melden(); return laufendeSuche; }

        async Task SucheJetzt(bool vonHand, Task lokal)
        {
            var e = Arbeiter(null); var uhr = Stopwatch.StartNew(); Manifest nurLauncher = null; lock (schloss) if (l.Gesehen.Length > 0 && (Uhr() - l.GesehenAm).TotalHours < 48) e.MindestVersion = l.Gesehen;
            try
            {
                var neu = await e.Nachsehen(CancellationToken.None).ConfigureAwait(false); if (lokal != null) await lokal.ConfigureAwait(false); bool erst; lock (schloss) erst = da == null && lokal == null; if (erst) Umsehen();
                Installation d; lock (schloss) { d = da; angefangen = arbeit == Taetigkeit.Keine && Einrichter.Angefangen(d != null ? d.Ordner : Vorschlag); }
                long g = -1; if (d != null && Einrichter.Vergleich(d.Version, neu.Version) < 0) { bool schon; lock (schloss) { schon = groesseFuer == d.Version + ">" + neu.Version && groesse >= 0; g = groesse; } if (!schon) g = await e.UpdateGroesse(d, neu, CancellationToken.None).ConfigureAwait(false); }
                if (vonHand && uhr.ElapsedMilliseconds < 500) await Task.Delay(500 - (int)uhr.ElapsedMilliseconds).ConfigureAwait(false);          // sonst sieht niemand, dass wirklich nachgesehen wurde
                lock (schloss)
                {
                    // Eine alte Antwort aus einem Zwischenspeicher verdrängt nie die neuere, die schon bekannt ist
                    if (m == null || Einrichter.Vergleich(neu.Version, m.Version) >= 0 || (Uhr() - l.GesehenAm).TotalHours >= 48) { m = neu; if (!q.AusOrdner) l.Merken(e.ManifestText); } else sys.Protokoll("Antwort nennt " + neu.Version + ", bekannt ist schon " + m.Version);
                    if (Einrichter.Vergleich(neu.Version, l.Gesehen) >= 0 || (Uhr() - l.GesehenAm).TotalHours >= 48) { l.Gesehen = neu.Version; l.GesehenAm = Uhr(); l.Speichern(); }
                    online = true; netzfehler = null; fehlschlaege = 0; gesucht = Uhr(); naechste = Uhr() + Abstand; if (d != null && ReferenceEquals(d, da)) { groesse = g; groesseFuer = d.Version + ">" + neu.Version; } sucht = false;
                }
                sys.Protokoll("Nachgesehen: neueste Version " + neu.Version + ", installiert " + (d == null ? "nichts" : d.Version) + (d != null && Einrichter.Vergleich(d.Version, neu.Version) < 0 ? ", Update lädt " + Einrichter.Groesse(Math.Max(1, g)) : "")); nurLauncher = neu;
            }
            catch (SetupFehler x)
            {
                sys.Protokoll("Nachsehen: " + x.Message); if (lokal != null) await lokal.ConfigureAwait(false);
                lock (schloss) { netzfehler = x; online = false; gesucht = Uhr(); naechste = Uhr() + (fehlschlaege < NachFehler.Length ? NachFehler[fehlschlaege] : Abstand); fehlschlaege++; sucht = false; }
                if (x.Grund == Grund.LauncherZuAlt) nurLauncher = Manifest.NurLauncher(e.ManifestText); if (nurLauncher != null) { Melden(); await LauncherErneuern(e, nurLauncher, true).ConfigureAwait(false); return; }
            }
            catch (Exception x) { sys.Protokoll("Nachsehen: " + x); lock (schloss) { sucht = false; netzfehler = new SetupFehler(Grund.Allgemein, "Beim Nachsehen ging etwas schief.", "Starte den Launcher neu. Hilft das nicht, schick uns den Bericht (Mehr, Bericht kopieren).", x); online = false; gesucht = Uhr(); naechste = Uhr() + Abstand; } }
            Melden(); if (nurLauncher != null) await LauncherErneuern(e, nurLauncher, false).ConfigureAwait(false); lock (schloss) AutomatikPruefen(); Melden();
        }

        // ------------------------------------------------------------ Der Launcher selbst

        async Task LauncherErneuern(Einrichter e, Manifest neu, bool muss)
        {
            lock (schloss)
            {
                launcherNeueste = neu.LauncherVersion; if (Einrichter.Vergleich(version, neu.LauncherVersion) >= 0) { launcherMeldung = ""; return; } if (launcherLaeuft || launcherPfad != null || s.Bilder.Length > 0) return;
                launcherLaeuft = true; launcherMeldung = "Der Launcher holt sich gerade seine neue Version " + neu.LauncherVersion + ".";
            }
            Melden();
            try
            {
                var p = await neuLauncher.Holen(e, neu, CancellationToken.None).ConfigureAwait(false); sys.Protokoll("Launcher erneuert: " + version + " -> " + neu.LauncherVersion + (neuLauncher.AmPlatz ? "" : " (startet aus der eigenen Ablage)")); l.VerlaufDazu(new VerlaufEintrag { Zeit = Uhr(), Was = "Launcher erneuert", Von = version, Nach = neu.LauncherVersion, Bytes = neu.LauncherGroesse, Gut = true });
                bool gleich; lock (schloss) { launcherPfad = p; launcherMeldung = "Der Launcher hat eine neue Version. Starte ihn einmal neu."; gleich = !s.NachUpdate && arbeit == Taetigkeit.Keine && !spielLaeuft && (muss || l.Automatisch && !angefasst && (Uhr() - begonnen).TotalSeconds < 60); if (gleich) launcherMeldung = "Der Launcher ist neu und startet kurz neu."; }
                Melden(); if (gleich) { await Task.Delay(900).ConfigureAwait(false); bool noch; lock (schloss) noch = arbeit == Taetigkeit.Keine && (muss || !angefasst); if (noch) LauncherNeustart(); }
            }
            catch (Exception x) { sys.Protokoll("Launcher bleibt " + version + ": " + x.Message); lock (schloss) launcherMeldung = ++launcherPannen < 2 ? "" : "Der Launcher kann sich hier nicht selbst erneuern. Lade ihn einmal neu herunter, dein Spiel bleibt."; Melden(); }          // einmal ist keinmal: beim nächsten Nachsehen klappt es meist
            finally { lock (schloss) launcherLaeuft = false; }
        }

        /// <summary>Startet den neuen Launcher und schließt diesen.</summary>
        public void LauncherNeustart()
        {
            string p; lock (schloss) { p = launcherPfad; if (p == null || neustart || arbeit != Taetigkeit.Keine) return; neustart = true; automatikBis = null; }
            try { bool amPlatz = string.Equals(p, selbst, StringComparison.OrdinalIgnoreCase); var zeile = s.Zeile(amPlatz ? s.Aus : original); if (!s.NachUpdate) zeile = (zeile + " /nachupdate").Trim(); sys.Protokoll("Neustart mit dem neuen Launcher"); Freigeben(); Starter(p, zeile, Path.GetTempPath()); faden(() => Schliessen()); }
            catch (Exception x) { sys.Protokoll("Neustart: " + x.Message); lock (schloss) { neustart = false; launcherMeldung = "Der neue Launcher ließ sich nicht starten. Schließe ihn und öffne ihn neu."; } Melden(); }
        }

        // ------------------------------------------------------------ Von selbst aktualisieren

        /// <summary>Nur mit gehaltenem Schloss aufrufen.</summary>
        void AutomatikPruefen()
        {
            if (!leiste || !l.Automatisch || automatikBis.HasValue || !online || !NeuesDa || da.Lose || arbeit != Taetigkeit.Keine || spielLaeuft || neustart || s.Uninstall || s.Bilder.Length > 0 || spaeterFuer == m.Version || versuchtFuer == m.Version || launcherPfad != null && !s.NachUpdate && !angefasst && (Uhr() - begonnen).TotalSeconds < 60) return;
            long g = groesse >= 0 ? groesse : m.Download; if (g > AutoHoechstens) return; automatikBis = Uhr().AddSeconds(AutomatikSekunden);
        }
        /// <summary>Sieht man die Leiste mit "Später" gerade? Beim Startfilm und auf anderen Seiten nicht: dann läuft auch nichts ab, sonst finge das Update an, ohne dass jemand es hätte anhalten können. Zurück auf der Startseite zählt es von vorn.</summary>
        public bool LeisteZuSehen
        {
            get { lock (schloss) return leiste; }
            set { bool weg; lock (schloss) { if (leiste == value) return; leiste = value; leisteNeu = value; weg = !value && automatikBis.HasValue; if (weg) automatikBis = null; } if (weg) Melden(); }
        }
        bool leiste = true, leisteNeu;
        /// <summary>Der Knopf "Später" in der Leiste: diese Version kommt heute nicht mehr von selbst.</summary>
        public void Spaeter() { lock (schloss) { angefasst = true; automatikBis = null; if (m != null) spaeterFuer = m.Version; } sys.Protokoll("Später gewählt"); Melden(); }
        public void AutomatikSetzen(bool an) { lock (schloss) { angefasst = true; l.Automatisch = an; l.Speichern(); if (!an) automatikBis = null; else { spaeterFuer = ""; AutomatikPruefen(); } } Melden(); }

        // ------------------------------------------------------------ Vorhandenes Spiel wählen

        /// <summary>"Spiel ist schon da? Ordner wählen": Der gewählte Ordner darf auch der darüber oder darunter sein.</summary>
        public Antwort OrdnerNehmen(string ordner)
        {
            var i = Suche.Erkennen(ordner, sys); if (i == null) return new Antwort { Text = "In diesem Ordner liegt kein ZWEITAKT. Wähle den Ordner, in dem ZweitaktHeimsheim.exe liegt." }; i.Woher = "von dir gewählt"; FundNehmen(i);
            bool neu; lock (schloss) neu = NeuesDa; return new Antwort { Gut = true, Text = Einrichter.Zahlen(i.Version) == new Version(0, 0, 0, 0) ? "Gefunden, aber nicht vollständig. Aktualisieren macht es wieder heil." : "Gefunden: Version " + i.Version + (neu ? ". Es gibt eine neuere." : ".") };
        }
        public void FundNehmen(Installation i)
        {
            lock (schloss) { if (arbeit != Taetigkeit.Keine || i == null) return; angefasst = festgelegt = true; da = i; groesse = -1; groesseFuer = ""; automatikBis = null; lokalFertig = true; angefangen = Einrichter.Angefangen(i.Ordner); if (!funde.Any(x => x.Ordner == i.Ordner)) funde = funde.Concat(new[] { i }).ToList(); l.Ziel = i.Ordner; l.Speichern(); sys.Protokoll("Gewählt: Version " + i.Version + " " + i.Woher + " in " + i.Ordner); }
            Melden(); var egal = Suche_(false, null);
        }

        // ------------------------------------------------------------ Aufträge

        Einrichter Arbeiter(Action<Fortschritt> f) { var e = new Einrichter(h, sys, q, f); Einstellen(e); return e; }
        Auftrag Auftrag_(string ziel, bool desktop, bool startmenue) { return new Auftrag { Ziel = ziel, Desktop = desktop && s.Desktop, Startmenue = startmenue && s.Startmenue, LauncherDatei = selbst, LauncherVersion = version }; }

        /// <summary>Der große Knopf. false = jetzt ist Spielen dran, das startet die Oberfläche selbst mit Spielen().</summary>
        public bool Haupt(string ordner = null, bool desktop = true, bool startmenue = true)
        {
            var z = Jetzt; if (!z.KnopfAn) return true; if (z.Knopf == Knopf.Spielen) return false; Task egal = z.IstInstalliert ? Aktualisieren() : Installieren(string.IsNullOrWhiteSpace(ordner) ? z.VorschlagOrdner : ordner, desktop, startmenue); return true;
        }

        public Task<bool> Installieren(string ordner, bool desktop, bool startmenue)
        {
            var a = Auftrag_(ordner, desktop, startmenue); string ort; try { ort = Einrichter.ZielBestimmen(ordner); } catch (SetupFehler) { ort = ordner; } l.Ziel = ort; l.Speichern();
            return Arbeiten(Taetigkeit.Installieren, ort, async (e, ct) => await e.Installieren(a, await Neuestes(e, ct).ConfigureAwait(false), ct).ConfigureAwait(false), i => "ZWEITAKT: HEIMSHEIM ist startklar. Helm auf und los.");
        }
        public Task<bool> Aktualisieren() { return Aktualisieren_(false); }
        Task<bool> Aktualisieren_(bool vonSelbst)
        {
            Installation alt; lock (schloss) { alt = da; if (!vonSelbst) angefasst = true; } if (alt == null) return Installieren(Vorschlag, true, true);
            var a = Auftrag_(alt.Ordner, alt.Desktop, alt.Startmenue); var zusatz = ""; if (alt.Lose) a.Alt = alt; if (!sys.Beschreibbar(alt.Ordner)) { a.Alt = alt; a.Ziel = sys.StandardOrdner; a.Desktop = s.Desktop; a.Startmenue = s.Startmenue; zusatz = " Im alten Ordner darf der Launcher nichts ändern, darum liegt das Spiel jetzt am üblichen Platz. Starte es ab jetzt über den Launcher."; sys.Protokoll("Alter Ordner ist schreibgeschützt, neu nach " + a.Ziel); }
            return Arbeiten(Taetigkeit.Aktualisieren, a.Ziel, async (e, ct) => await e.Installieren(a, await Neuestes(e, ct).ConfigureAwait(false), ct).ConfigureAwait(false), i => "Version " + i.Version + " ist drauf. Deine Spielstände sind noch da." + zusatz, vonSelbst);
        }
        async Task<Manifest> Neuestes(Einrichter e, CancellationToken ct) { lock (schloss) if (online && m != null) return m; var neu = await e.Nachsehen(ct).ConfigureAwait(false); lock (schloss) { m = neu; online = true; netzfehler = null; } return neu; }
        public Task<bool> Reparieren()
        {
            Installation alt; Manifest neu; lock (schloss) { alt = da; neu = online ? m : null; angefasst = true; } if (alt == null) return Task.FromResult(false); if (alt.Uralt || alt.Lose) return Aktualisieren(); var a = Auftrag_(alt.Ordner, alt.Desktop, alt.Startmenue); int n = 0;
            return Arbeiten(Taetigkeit.Reparieren, alt.Ordner, async (e, ct) => { n = await e.Reparieren(a, alt, neu, ct).ConfigureAwait(false); return Einrichter.Finden(alt.Ordner); }, i => n == 0 ? "Alles heil, es war nichts kaputt." : "Alles ist wieder heil. Deine Spielstände sind noch da.");
        }
        public Task<bool> Umziehen(string ordner)
        {
            Installation alt; lock (schloss) { alt = da; angefasst = true; } if (alt == null) return Task.FromResult(false); var a = Auftrag_(ordner, alt.Desktop, alt.Startmenue);
            return Arbeiten(Taetigkeit.Umziehen, "", async (e, ct) =>
            {
                var neu = await e.Umziehen(a, alt, ordner, ct).ConfigureAwait(false); if (string.Equals(neu.Ordner, alt.Ordner, StringComparison.OrdinalIgnoreCase)) return neu;
                if (selbst.StartsWith(alt.Ordner + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) { lock (schloss) { launcherPfad = Path.Combine(neu.Ordner, Einrichter.LauncherName); } s.AltWeg = alt.Ordner; umgezogen = true; } else e.AufraeumenAlt(alt.Ordner); return neu;
            }, i => "Das Spiel liegt jetzt hier: " + i.Ordner);
        }
        bool umgezogen;

        async Task<bool> Arbeiten(Taetigkeit was, string ort, Func<Einrichter, CancellationToken, Task<Installation>> tun, Func<Installation, string> text, bool vonSelbst = false)
        {
            Einrichter e; CancellationToken ct; string von; var t0 = Uhr(); long bytes = 0;
            lock (schloss)
            {
                if (arbeit != Taetigkeit.Keine || neustart) return false; angefasst |= was != Taetigkeit.Aktualisieren; arbeit = was; automatikBis = null; fehler = null; fehlerVonSelbst = false; nichtMehr = verwerfen = false; lock (kurve) kurve.Clear(); halt = new CancellationTokenSource(); ct = halt.Token; von = da == null ? "" : da.Version; stand = new Fortschritt { Phase = Phase.Pruefen, Text = "Alles wird geprüft" };
                nochmal = () => Arbeiten(was, ort, tun, text); e = einrichter = Arbeiter(f => { lock (schloss) { if (arbeit == Taetigkeit.Keine) return; if (f.Anteil < stand.Anteil && f.Phase != Phase.Pruefen) f.Anteil = stand.Anteil; stand = f; bytes = Math.Max(bytes, f.Geladen); if (f.Phase == Phase.Fertig || f.Phase == Phase.Einrichten && f.Anteil >= .985) nichtMehr = true; } Melden(); }); e.Ausdauer = !q.AusOrdner;
            }
            Melden(); var r = new Ergebnis { Arbeit = was, VonSelbst = vonSelbst };
            try
            {
                var neu = await Task.Run(() => tun(e, ct)).ConfigureAwait(false); lock (schloss) { da = neu; if (neu != null) { l.Ziel = neu.Ordner; l.Speichern(); funde = funde.Where(x => Directory.Exists(x.Ordner) && !string.Equals(x.Ordner, neu.Ordner, StringComparison.OrdinalIgnoreCase) && Suche.Genau(x.Ordner, sys) != null).Concat(new[] { neu }).ToList(); } groesse = -1; groesseFuer = ""; angefangen = false; }
                r.Gut = true; r.Titel = was == Taetigkeit.Installieren ? "Startklar" : was == Taetigkeit.Aktualisieren ? "Aktualisiert" : was == Taetigkeit.Reparieren ? "Repariert" : "Umgezogen"; r.Text = text(neu);
            }
            catch (OperationCanceledException) { bool weg; lock (schloss) weg = verwerfen; if (weg && ort.Length > 0) await Task.Run(() => e.Verwerfen(ort)).ConfigureAwait(false); r.Abgebrochen = true; r.Titel = "Angehalten"; r.Text = weg ? "Der angefangene Download ist gelöscht." : "Was schon da ist, bleibt da."; }
            catch (Exception x) { r.Fehler = x as SetupFehler ?? new SetupFehler(Grund.Allgemein, "Da ist etwas schiefgegangen.", "Klicke auf \u201eNochmal\u201c. Hilft das nicht, starte den PC neu und versuche es wieder. Meldung: " + x.Message, x); r.Titel = r.Fehler.Message; r.Text = r.Fehler.Rat; sys.Protokoll("Fehler bei " + was + ": " + r.Fehler.Grund + ": " + r.Fehler.Message + " | " + NetzQuelle.Kette(x)); }
            l.VerlaufDazu(new VerlaufEintrag { Zeit = Uhr(), Was = r.Titel.Length < 20 ? r.Titel : was.ToString(), Von = von, Nach = r.Gut && da != null ? da.Version : "", Bytes = bytes, Sekunden = (int)(Uhr() - t0).TotalSeconds, Gut = r.Gut, Text = r.Gut ? "" : r.Fehler != null ? r.Fehler.Message : r.Text });
            lock (schloss) { arbeit = Taetigkeit.Keine; einrichter = null; fehler = r.Fehler; if (!r.Gut) angefangen = Einrichter.Angefangen(da != null ? da.Ordner : Vorschlag); naechste = Uhr() + TimeSpan.FromSeconds(30);
                if (r.Fehler != null && r.Fehler.Grund == Grund.NichtGefunden) { l.Gesehen = ""; l.GesehenAm = default(DateTime); l.Speichern(); online = false; naechste = Uhr() + TimeSpan.FromSeconds(3); } }          // zurückgezogen oder ersetzt: noch einmal fragen und glauben, was dann kommt
            if (vonSelbst && !r.Gut) { r.Abgebrochen = true; lock (schloss) fehlerVonSelbst = true; } Melden(); faden(() => Erledigt(r)); if (r.Gut && umgezogen) LauncherNeustart(); return r.Gut;
        }

        public void Pausieren() { var e = einrichter; if (e == null || !Jetzt.KannPause) return; e.Pause.Anhalten(); Melden(); }
        public void Weiter() { var e = einrichter; if (e == null) return; e.Pause.Weiter(); Melden(); }
        /// <summary>behalten = angefangener Download bleibt liegen und geht später dort weiter.</summary>
        public void Anhalten(bool behalten) { CancellationTokenSource c; lock (schloss) { if (arbeit == Taetigkeit.Keine || nichtMehr) return; verwerfen = !behalten; c = halt; if (m != null) spaeterFuer = m.Version; } c.Cancel(); }
        public Task<bool> Nochmal() { var t = nochmal; return t == null ? Task.FromResult(false) : t(); }

        /// <summary>Entfernt das Spiel. Spielstände nur, wenn es ausdrücklich gewünscht ist.</summary>
        public async Task<bool> Entfernen(bool spielstaende)
        {
            Installation i; string stand_ = spielstaende ? m != null && m.Spielstand.Length > 0 ? m.Spielstand : h.Spielstand : null; lock (schloss) { if (arbeit != Taetigkeit.Keine || da == null) return false; i = da; arbeit = Taetigkeit.Entfernen; nichtMehr = angefasst = true; automatikBis = null; fehler = null; stand = new Fortschritt { Phase = Phase.Einrichten, Text = "Das Spiel wird entfernt" }; nochmal = () => Entfernen(spielstaende); }
            Melden(); var r = new Ergebnis { Arbeit = Taetigkeit.Entfernen };
            try
            {
                // Liegt der Launcher auf einem anderen Laufwerk als der Temp-Ordner, erledigt eine Kopie von dort den Rest
                bool später = await Task.Run(() => sys.LaufendesProgramm(i.Spiel) == null && !i.Lose && !Beiseite(i.Ordner) && AusTemp(spielstaende)).ConfigureAwait(false);
                if (später) r.Text = "Das Spiel wird gerade gelöscht. In ein paar Sekunden ist alles weg."; else { await Task.Run(() => Arbeiter(null).Deinstallieren(i.Ordner, stand_)).ConfigureAwait(false); ResteWeg(); r.Text = spielstaende ? "Das Spiel und alle Spielstände sind gelöscht. Danke fürs Fahren." : "Das Spiel ist gelöscht, deine Spielstände liegen noch da. Installierst du es wieder, geht es dort weiter."; }
                r.Gut = true; r.Titel = "Entfernt"; lock (schloss) { da = null; funde = funde.Where(x => x.Ordner != i.Ordner).ToList(); festgelegt = true; angefangen = false; }
            }
            catch (Exception x) { r.Fehler = x as SetupFehler ?? new SetupFehler(Grund.Allgemein, "Beim Entfernen ging etwas schief.", "Starte den PC neu und versuche es wieder. Meldung: " + x.Message, x); r.Titel = r.Fehler.Message; r.Text = r.Fehler.Rat; sys.Protokoll("Entfernen: " + NetzQuelle.Kette(x)); }
            lock (schloss) { arbeit = Taetigkeit.Keine; fehler = r.Fehler; } Melden(); faden(() => Erledigt(r)); return r.Gut;
        }

        // ------------------------------------------------------------ Spielen

        /// <summary>Der Ordner der Spielstände, dort liegen auch Protokoll, Startbericht und die übersetzten Shader.</summary>
        public string Spielstand { get { Manifest k; lock (schloss) k = m; return Arbeiter(null).SpielstandOrdner(k != null && k.Spielstand.Length > 0 ? k.Spielstand : h.Spielstand) ?? Path.GetTempPath(); } }
        /// <summary>Beim letzten Mal war der Launcher schon zu, als das Spiel ausging: jetzt nachsehen, wie es ausging.</summary>
        void Nachtragen() { try { var u = Wege.Nachtragen(SpielMeldung.Lesen(Spielstand, Wege.Liste().Select(x => x.Merker).FirstOrDefault())); if (u == Urteil.Schlecht || u == Urteil.Abgewuergt) sys.Protokoll("Der letzte Spielstart hörte nicht ordentlich auf. Startweg jetzt: " + Wege.Weg); } catch (Exception x) { sys.Protokoll("Nachtragen: " + x.Message); } }

        /// <summary>Startet das Spiel auf dem Weg, der gerade dran ist. Wirft SetupFehler, wenn es nicht geht.</summary>
        public Process Spielen()
        {
            Installation i; lock (schloss) { i = da; angefasst = true; automatikBis = null; if (m != null && NeuesDa) spaeterFuer = m.Version; } Melden(); if (i == null) throw new SetupFehler(Grund.KeineInstallation, "Das Spiel ist noch nicht installiert.", "Klicke auf \u201eInstallieren\u201c.");
            var pc = PcDaten_(); Wege.Pruefen(i.Version + "|" + pc.Kennung); string weg = Wege.Weg, stand = Spielstand; bool frisch = Wege.Frisch; var beste = pc.Beste;
            var start = new Spielstart { Zeit = Uhr(), Version = i.Version, Weg = weg, Merker = SpielMeldung.Merker(stand) }; if (frisch) Startwege.ShaderWeg(stand); foreach (var n in SpielMeldung.Dateien.Take(1)) try { File.Delete(Path.Combine(stand, n)); } catch (Exception) { }
            var um = Startwege.Umgebung(weg); var vorher = um.Keys.ToDictionary(k => k, k => Environment.GetEnvironmentVariable(k));
            try { foreach (var k in um) Environment.SetEnvironmentVariable(k.Key, k.Value); if (weg != "normal") sys.Protokoll("Startweg " + weg + (frisch ? ", zum ersten Mal" : "")); var p = Starter(i.ExePfad, Einrichter.SpielZeile(i.Ordner, selbst, weg, frisch, beste == null || beste.Notbehelf ? 0 : beste.SpeicherMB), i.Spiel); Wege.Schreiben(start); LetzterStart = start; l.WertSetzen("gespielt", Uhr().ToString("o", System.Globalization.CultureInfo.InvariantCulture)); lock (schloss) { spielLaeuft = true; spielGeprueft = Uhr(); } Melden(); return p; }
            catch (Exception x) { sys.Protokoll("Spielstart: " + x.Message); throw new SetupFehler(Grund.Allgemein, "Das Spiel ließ sich nicht starten.", "Klicke unter \u201eDownloads\u201c auf \u201ePrüfen und reparieren\u201c. Hilft das nicht, schau im Virenschutz nach, ob er das Spiel gesperrt hat. Meldung: " + x.Message, x); }
            finally { foreach (var k in vorher) Environment.SetEnvironmentVariable(k.Key, k.Value); }
        }
        public Spielstart LetzterStart { get; private set; }
        PcDaten PcDaten_() { try { return sys.Pc() ?? new PcDaten(); } catch (Exception x) { sys.Protokoll("PC lesen: " + x.Message); return new PcDaten(); } }
        /// <summary>Das Spiel ist im Menü und der Launcher geht zu. Der Weg ist gut.</summary>
        public void SpielImMenue(Spielstart st) { Wege.Schreiben(st); if (st.Weg == Wege.Weg) Wege.Gut(); }
        /// <summary>Das Spiel ist zu. Sagt, was los war und was der nächste Klick anders macht, oder null, wenn alles in Ordnung ist.</summary>
        public SpielAus SpielEnde(Spielstart st)
        {
            var u = Wege.Fertig(st); if (u != Urteil.Gut) sys.Protokoll("Das Spiel ging aus: " + st); lock (schloss) spielLaeuft = false; Melden(); FensterVorn(); return u == Urteil.Gut || u == Urteil.Offen ? null : Sagen(Wege, u, st, PcDaten_().TreiberRat(Uhr()));
        }
        /// <summary>Die Sätze im Fenster „Gleich wieder ausgegangen“: was war, was der nächste Klick anders macht.</summary>
        internal static SpielAus Sagen(Startwege Wege, Urteil u, Spielstart st, string rat)
        {
            var a = new SpielAus { Alle = Wege.AlleDurch && Wege.Weg == "normal" && !Wege.Bewaehrt };
            if (a.Alle) { a.Text = "Auf diesem PC ging jetzt jeder Startweg schief. Meistens liegt das am Grafiktreiber."; a.Rat = (rat.Length > 0 ? rat : "Hol dir den neuesten Treiber für deine Grafikkarte und starte den PC neu.") + " Hilft das nicht, kopiere den Bericht und schick ihn uns."; }
            else if (u == Urteil.Abgewuergt && Wege.Weg == st.Weg) { a.Titel = "ZU FRÜH\nAUSGEMACHT."; a.Text = "Beim ersten Mal richtet deine Grafikkarte alles ein. Das kann ein paar Minuten dauern, und das Bild bleibt dabei auch mal stehen."; a.Rat = "Lass es diesmal einfach laufen. Es geht da weiter, wo es aufgehört hat."; a.Knopf = "Weiter laden"; }
            else { a.Text = st.Haengt ? "Das Spiel kam nicht weiter." : st.Grund.Length > 0 ? "Das Spiel hat keine passende Grafik gefunden." : st.Menue ? "Das Spiel ist abgestürzt." : "Das Spiel ist beim Laden ausgegangen. Meistens liegt es an der Grafik."; a.Rat = (Wege.Weg != st.Weg ? Wege.Satz : "Starte es einfach noch einmal.") + (rat.Length > 0 ? " " + rat : ""); a.Knopf = Wege.Weg != st.Weg ? "Anders starten" : "Nochmal starten"; }
            return a;
        }

        // ------------------------------------------------------------ Kleines

        public PlatzAuskunft PlatzFuer(string ordner)
        {
            var a = new PlatzAuskunft { Frei = -1 }; lock (schloss) a.Braucht = (m == null ? 2500000000 : m.Entpackt) + 200000000;
            try { var z = Einrichter.Voll(ordner); a.Laufwerk = (Path.GetPathRoot(z) ?? "").TrimEnd('\\'); if (a.Laufwerk.Length > 0) { a.Frei = sys.FreierPlatz(z); a.Gesamt = sys.GesamtPlatz(z); } } catch (Exception) { }
            if (a.Frei < 0) { a.Text = "Diesen Ordner gibt es nicht. Prüfe den Laufwerksbuchstaben."; return a; }
            a.Gut = a.Frei > a.Braucht; a.Text = a.Gut ? "Braucht " + Einrichter.Groesse(a.Braucht) + ". Auf " + a.Laufwerk + " sind " + Einrichter.Groesse(a.Frei) + " frei." : "Auf " + a.Laufwerk + " sind nur " + Einrichter.Groesse(a.Frei) + " frei. Du brauchst " + Einrichter.Groesse(a.Braucht) + ". Wähle ein anderes Laufwerk."; return a;
        }

        readonly SemaphoreSlim zusatzTor = new SemaphoreSlim(1, 1);
        /// <summary>Größeres Bild oder Film aus der Ablage: Pfad auf der Platte oder null, wenn es (noch) nicht geht.</summary>
        public async Task<string> Zusatz(string name)
        {
            Zusatzdatei z; lock (schloss) z = m == null ? null : m.Zusatz.FirstOrDefault(x => x.Name == name); if (z == null) return null; var p = Path.Combine(l.Ordner, "zusatz", z.Name); await zusatzTor.WaitAsync().ConfigureAwait(false);
            try
            {
                if (File.Exists(p) && new FileInfo(p).Length == z.Groesse && Hash.Von(File.ReadAllBytes(p)) == z.Sha) return p; var b = await q.Klein(null, z.Name, 64 << 20, CancellationToken.None).ConfigureAwait(false); if (b.Length != z.Groesse || Hash.Von(b) != z.Sha) throw new IOException("Prüfsumme falsch");
                Directory.CreateDirectory(Path.GetDirectoryName(p)); File.WriteAllBytes(p + ".neu", b); if (File.Exists(p)) File.Delete(p); File.Move(p + ".neu", p); return p;
            }
            catch (Exception e) { sys.Protokoll("Zusatz " + name + ": " + e.Message); return null; } finally { zusatzTor.Release(); }
        }

        /// <summary>Text für "Bericht kopieren": die Lage und das Protokoll, ohne Benutzername, Ordnernamen und fremde Adressen.</summary>
        public string Bericht(string protokollDatei = null)
        {
            var z = Jetzt; var b = new StringBuilder(); var n = q as NetzQuelle; Installation d; lock (schloss) d = da; b.AppendLine("ZWEITAKT-Launcher " + version + ", " + Uhr().ToString("yyyy-MM-dd HH:mm") + " UTC");
            try { b.AppendLine("Windows " + Environment.OSVersion.Version + (Environment.Is64BitOperatingSystem ? ", 64 Bit" : ", 32 Bit") + ", .NET " + Environment.Version + ", " + Environment.ProcessorCount + " Kerne"); } catch (Exception) { }
            b.AppendLine("Installiert: " + (d == null ? "nichts" : d.Version + (d.Uralt ? " (Aufbau von 0.1)" : "") + (d.Lose ? " (Kopie ohne Beleg)" : "") + (d.Woher.Length > 0 ? ", " + d.Woher : "") + ", schreiben " + (sys.Beschreibbar(d.Ordner) ? "geht" : "geht nicht"))); b.AppendLine("Neueste: " + (z.Neueste.Length > 0 ? z.Neueste : "unbekannt") + ", Launcher " + (z.LauncherNeueste.Length > 0 ? z.LauncherNeueste : "unbekannt")); b.AppendLine("Knopf: " + z.KnopfText + ". " + z.Satz + (z.Hilfe.Length > 0 ? " " + z.Hilfe : ""));
            b.AppendLine("Suche: " + z.Suche + (z.ZuletztGesucht.HasValue ? " um " + z.ZuletztGesucht.Value.ToString("HH:mm:ss") + " UTC" : "") + (n != null ? ", Weg " + n.Aktiv + " von " + string.Join(", ", n.Wege) : ", aus Ordner") + ", automatisch " + (l.Automatisch ? "an" : "aus")); if (z.LauncherMeldung.Length > 0) b.AppendLine("Launcher: " + z.LauncherMeldung);
            foreach (var v in Verlauf.Take(8)) b.AppendLine("Verlauf: " + v.Zeit.ToString("yyyy-MM-dd HH:mm") + " " + v.Was + " " + v.Von + (v.Nach.Length > 0 ? " -> " + v.Nach : "") + (v.Bytes > 0 ? ", " + Einrichter.Groesse(v.Bytes) + " in " + v.Sekunden + " s" : "") + (v.Text.Length > 0 ? ", " + v.Text : ""));
            var pc = PcDaten_(); foreach (var k in pc.Karten.OrderByDescending(k => k.Speicher).Take(4)) b.AppendLine("Grafikkarte: " + k); if (pc.Karten.Count == 0) b.AppendLine("Grafikkarte: unbekannt"); if (pc.Speicher > 0) b.AppendLine("Arbeitsspeicher: " + (pc.Speicher / 1073741824.0).ToString("0.0") + " GB, frei " + (pc.SpeicherFrei / 1073741824.0).ToString("0.0") + " GB");
            b.AppendLine("Startweg: " + Wege.Weg + (Wege.Bewaehrt ? ", ging schon" : "") + (Wege.Frisch ? ", noch nicht probiert" : "") + (Wege.AlleDurch ? ", alle Wege waren schon dran" : "")); foreach (var st in Wege.Liste()) b.AppendLine("Start: " + st);
            var p = protokollDatei ?? sys.ProtokollDatei; if (!string.IsNullOrEmpty(p)) b.AppendLine("---- Protokoll").Append(ZweitaktSetup.Bericht.Ende(p, 120)); string spiel = ZweitaktSetup.Bericht.Spiel(Path.Combine(Spielstand, "logs", "godot.log"), 60); b.AppendLine().AppendLine("---- Spiel").Append(spiel.Length > 0 ? spiel : "kein Protokoll da"); return ZweitaktSetup.Bericht.Saeubern(b.ToString(), ZweitaktSetup.Bericht.Namen());
        }
    }
}
