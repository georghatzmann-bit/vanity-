// Was die Bühne von allein macht: Die Kamera schwebt ein wenig, ab und zu zieht Licht über den Chrom, und nach einer Weile geht das Licht aus und beim nächsten Moped wieder an.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace ZweitaktSetup
{
    public sealed class Kulisse
    {
        const double Dauer = 19; readonly Buehne b; readonly List<string> folge = new List<string> { "s51", "beta", "eride", "schwalbe" }; int nr; double ab; Task<Szene> naechste; double ruck, ruckSeit = -9, start = -99; bool wechselt = true;
        public Kulisse(Buehne buehne) { b = buehne; }
        /// <summary>Welches Moped zuerst steht, zum Beispiel das eigene.</summary>
        public void Zuerst(string id) { int i = folge.IndexOf(id); if (i > 0) { var r = folge.Skip(i).Concat(folge.Take(i)).ToList(); folge.Clear(); folge.AddRange(r); } }
        public string Erste { get { return folge[0]; } }
        public string Name { get { return folge[nr]; } }
        /// <summary>false = beim jetzigen Moped bleiben, etwa solange geladen wird.</summary>
        public bool Wechselt { get { return wechselt; } set { wechselt = value; } }

        /// <summary>Übernimmt die Bühne. eingeblendet = das Licht ist schon an (nach dem Startfilm).</summary>
        public void Uebernehmen(bool eingeblendet) { ab = b.Zeit - (eingeblendet ? 3.4 : 0); b.Regie = Beweg.Ruhig ? (Func<double, Stimmung>)(t => Stimmung.Ruhe) : Regie; }
        /// <summary>Rütteln wie bei einem Tritt oder einem Gasstoß.</summary>
        public void Ruck(double staerke) { ruck = staerke; ruckSeit = b.Zeit; }
        /// <summary>Losfahren: Licht hoch, die Kamera geht heran.</summary>
        public void Losfahren(bool an) { start = an ? b.Zeit : -99; }

        static double Flacker(double t) { return t < 0 ? 0 : t < .06 ? 1.1 : t < .13 ? .15 : t < .19 ? .9 : t < .27 ? .25 : 1; }
        Stimmung Regie(double t)
        {
            double l = t - ab;
            if (wechselt && l > Dauer - 6 && naechste == null && start < 0) { int n = (nr + 1) % folge.Count; naechste = Task.Run(() => Szene.Laden(folge[n])); }
            if (l > Dauer && !(naechste != null && naechste.IsCompleted)) { ab += l - Dauer; l = Dauer; }
            if (l >= Dauer && naechste != null && naechste.IsCompleted) { if (naechste.Status == TaskStatus.RanToCompletion) { nr = (nr + 1) % folge.Count; b.Setzen(naechste.Result); } naechste = null; ab = t; l = 0; }
            bool geht = naechste != null && naechste.Status == TaskStatus.RanToCompletion; double weg = geht ? Dauer - l : 9; var k = Stimmung.Ruhe;
            k.Strich *= Flacker(l - .10) * (weg > .75 ? 1 : weg > .68 ? .3 : weg > .60 ? .8 : 0); k.Grund *= Beweg.Stufe(l, .1, 1.5) * Beweg.Stufe(weg, 0, .5); k.Streif *= Beweg.Stufe(l, .35, 1.6) * Beweg.Stufe(weg, .1, .7); double lampe = Flacker(l - 1.15) * (weg > 1.15 ? 1 : 0); k.Lampe *= lampe; k.Schein *= lampe * (.94 + .06 * Math.Sin(t * 9.1) * Math.Sin(t * 3.7)); k.Rauch *= Beweg.Stufe(l, 1.4, 4) * Beweg.Stufe(weg, 0, 1.5);
            foreach (var start in new[] { 1.5, 10.5 }) if (l > start && l < start + 2.3) { double f = (l - start) / 2.3; k.Band = -.2 + 1.75 * f; k.BandStaerke = 1.5 * Math.Sin(Math.PI * f); }
            k.X = Math.Sin(t * .21) * .8; k.Y = Math.Sin(t * .17 + 1) * .4; k.Naehe = 1.062 + .018 * Math.Sin(l * .16 - .4) + .05 * Math.Exp(-l * 1.6);
            Rueckeln(ref k, t); if (this.start > 0) { double f = t - this.start; k.Naehe += .16 * Beweg.Stufe(f, 0, 4.6); k.Lampe += .5 * Beweg.Stufe(f, 1.1, 1.5); k.Schein += .5 * Beweg.Stufe(f, 1.1, 1.5); k.Rauch += .7 * Beweg.Stufe(f, .8, 2.4); }
            return k;
        }
        void Rueckeln(ref Stimmung k, double t) { double r = t - ruckSeit; if (r >= 0 && r < .9) { double a = ruck * Math.Exp(-r * 6.5); k.Y += a * Math.Sin(r * 62); k.X += a * .6 * Math.Sin(r * 47 + 1); } }
    }
}
