// Passt auf das Spiel auf, bis es im Menü ist: läuft es noch, antwortet sein Fenster, wie weit ist es, wie viel Speicher nimmt es. Ohne WPF, damit es sich prüfen lässt.
using System;
using System.Diagnostics;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    public sealed class Aufpasser
    {
        /// <summary>Ein Blick auf das laufende Spiel. Antwortet: null = es hat noch kein Fenster.</summary>
        public struct Blick { public bool Aus; public int Code; public bool? Antwortet; public double Rechenzeit; public long Speicher; }
        public readonly Spielstart Start; readonly Func<Blick> sehen; readonly Func<SpielMeldung> lesen; readonly Func<DateTime> uhr;
        /// <summary>Seit so vielen Sekunden antwortet das Fenster nicht. 0 = alles gut.</summary>
        public double StehtSeit { get; private set; }
        /// <summary>Seit so vielen Sekunden rechnet das Spiel auch nichts mehr. Übersetzt die Karte noch, ist das immer nahe 0.</summary>
        public double StillSeit { get; private set; }
        public bool Fertig { get; private set; }
        /// <summary>So lange passt der Launcher noch auf, wenn das Menü schon da ist.</summary>
        public double Danach = 60;
        DateTime ab, letzter, letzteRegung; DateTime? menue; double rechenzeit = -1;

        public Aufpasser(Spielstart start, Func<Blick> sehen, Func<SpielMeldung> lesen, Func<DateTime> uhr) { Start = start; this.sehen = sehen; this.lesen = lesen; this.uhr = uhr; ab = letzter = letzteRegung = uhr(); }

        /// <summary>Einmal nachsehen. false = fertig, entweder ist das Spiel aus (Start.Zu) oder lange genug im Menü.</summary>
        public bool Takt()
        {
            if (Fertig) return false; var t = uhr(); var b = sehen(); double seit = Math.Max(0, (t - letzter).TotalSeconds); letzter = t; Start.Sekunden = (t - ab).TotalSeconds; Start.Nimm(lesen()); if (b.Speicher > Start.Speicher) Start.Speicher = b.Speicher;
            if (Start.Menue && !menue.HasValue) { menue = t; Start.MenueNach = Start.Sekunden; }
            if (b.Aus) { Start.Zu = true; Start.Code = b.Code; Start.StandZuletzt = StehtSeit; StehtSeit = 0; Fertig = true; return false; }
            if (rechenzeit < 0 || b.Rechenzeit - rechenzeit > .05 * seit) letzteRegung = t; rechenzeit = b.Rechenzeit; StillSeit = (t - letzteRegung).TotalSeconds;
            if (b.Antwortet == false) { StehtSeit += seit; if (!Start.Menue) Start.Stand = Math.Max(Start.Stand, StehtSeit); } else StehtSeit = 0;
            if (menue.HasValue && (t - menue.Value).TotalSeconds >= Danach) { Fertig = true; return false; } return true;
        }
        /// <summary>Soll der kleine Hinweis neben dem Spiel zu sehen sein? Nur beim Laden, und nur wenn das Fenster wirklich steht.</summary>
        public bool Hinweis { get { return !Fertig && !Start.Menue && StehtSeit >= 3; } }
        /// <summary>Jetzt darf "Beenden und anders starten" angeboten werden: Es steht lange, und entweder rechnet nichts mehr oder es dauert schon sehr lange.</summary>
        public bool Aufgeben { get { return Hinweis && (StehtSeit >= 60 && StillSeit >= 45 || StehtSeit >= 300); } }

        public async Task Laufen(Action<Aufpasser> zeigen, int ms = 700) { while (await Task.Run(() => { try { return Takt(); } catch (Exception) { return !Fertig; } })) { zeigen(this); await Task.Delay(ms); } zeigen(this); }

        /// <summary>Der Blick auf ein echtes Programm. antwortet fragt das Fenster (Windows.cs).</summary>
        public static Func<Blick> Auf(Process p, Func<Process, bool?> antwortet)
        {
            return () =>
            {
                if (p.HasExited) { int c = 0; try { c = p.ExitCode; } catch (Exception) { } return new Blick { Aus = true, Code = c }; }
                var b = new Blick { Antwortet = antwortet(p) }; try { b.Rechenzeit = p.TotalProcessorTime.TotalSeconds; b.Speicher = p.PeakWorkingSet64; } catch (Exception) { } return b;
            };
        }
    }
}
