// Klang des Setups: kleiner eigener Mischer über waveOut. Er kann, was die Bordmittel nicht können:
// mehrere Klänge gleichzeitig und einen Motor, dessen Drehzahl stufenlos der Nadel folgt.
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace ZweitaktSetup
{
    public static class Klang
    {
        const int Rate = 44100, Laenge = 1024, Anzahl = 5;

        sealed class Stimme { public short[] D; public int Kanaele, Pos; public float Laut; }
        sealed class Schleife { public double Rpm; public int JeUmdrehung, Umdrehungen, Ab; }
        // Lage der Schleifen in leerlauf.wav, siehe kunst/klang.py
        static readonly Schleife[] motor = { new Schleife { Rpm = 1500, JeUmdrehung = 640, Umdrehungen = 52, Ab = 0 }, new Schleife { Rpm = 3300, JeUmdrehung = 640, Umdrehungen = 78, Ab = 33280 }, new Schleife { Rpm = 5800, JeUmdrehung = 320, Umdrehungen = 130, Ab = 83200 } };

        static readonly object schloss = new object();
        static readonly Dictionary<string, Stimme> vorrat = new Dictionary<string, Stimme>();
        static readonly List<Stimme> stimmen = new List<Stimme>();
        static short[] leerlauf; static double umdrehung, rpm = 1300, rpmZiel = 1300; static float laut, lautZiel, gesamt = 1, gesamtZiel = 1;
        static IntPtr geraet; static Thread faden; static volatile bool ende; static bool stumm;

        public static bool Stumm { get { return stumm; } set { stumm = value; gesamtZiel = value ? 0 : 1; } }

        public static void Start()
        {
            try
            {
                foreach (var n in new[] { "auftakt", "anspringen", "klick", "hover", "schritt", "zurueck", "fehler", "leerlauf" }) vorrat[n] = Lesen(n);
                leerlauf = vorrat["leerlauf"].D;
                var f = new Format { Tag = 1, Kanaele = 2, Rate = Rate, Bytes = Rate * 4, Block = 4, Bits = 16 };
                var ereignis = new AutoResetEvent(false);
                if (waveOutOpen(out geraet, -1, ref f, ereignis.SafeWaitHandle.DangerousGetHandle(), IntPtr.Zero, 0x50000) != 0) { geraet = IntPtr.Zero; return; }
                faden = new Thread(() => Lauf(ereignis)) { IsBackground = true, Priority = ThreadPriority.AboveNormal, Name = "Klang" }; faden.Start();
            }
            catch (Exception) { geraet = IntPtr.Zero; }
        }

        public static void Schluss() { ende = true; if (faden != null) faden.Join(400); }

        static Stimme Lesen(string name)
        {
            using (var s = typeof(Klang).Assembly.GetManifestResourceStream("klang/" + name + ".wav"))
            using (var r = new BinaryReader(s))
            {
                r.ReadBytes(12); int kan = 1;
                while (true)
                {
                    var k = new string(r.ReadChars(4)); int n = r.ReadInt32();
                    if (k == "fmt ") { r.ReadInt16(); kan = r.ReadInt16(); r.ReadBytes(n - 4); }
                    else if (k == "data") { var b = r.ReadBytes(n); var d = new short[b.Length / 2]; Buffer.BlockCopy(b, 0, d, 0, d.Length * 2); return new Stimme { D = d, Kanaele = kan }; }
                    else r.ReadBytes(n);
                }
            }
        }

        public static void Spiele(string name, float lautstaerke = 1)
        {
            Stimme v; if (geraet == IntPtr.Zero || !vorrat.TryGetValue(name, out v)) return;
            lock (schloss) { if (stimmen.Count > 12) stimmen.RemoveAt(0); stimmen.Add(new Stimme { D = v.D, Kanaele = v.Kanaele, Laut = lautstaerke }); }
        }

        /// <summary>Motor im Hintergrund: Drehzahl und Lautstärke (0 = aus) gleiten zum neuen Wert.</summary>
        public static void Motor(double drehzahl, double lautstaerke) { rpmZiel = Math.Max(900, Math.Min(7000, drehzahl)); lautZiel = (float)lautstaerke; }

        static void Lauf(AutoResetEvent ereignis)
        {
            var kopf = new Kopf[Anzahl]; var griffe = new GCHandle[Anzahl]; var zeiger = new IntPtr[Anzahl]; var daten = new short[Anzahl][]; int groesse = Marshal.SizeOf(typeof(Kopf));
            for (int i = 0; i < Anzahl; i++)
            {
                daten[i] = new short[Laenge * 2]; griffe[i] = GCHandle.Alloc(daten[i], GCHandleType.Pinned); zeiger[i] = Marshal.AllocHGlobal(groesse);
                Marshal.StructureToPtr(new Kopf { Daten = griffe[i].AddrOfPinnedObject(), Laenge = Laenge * 4 }, zeiger[i], false); waveOutPrepareHeader(geraet, zeiger[i], groesse); Fuelle(daten[i]); waveOutWrite(geraet, zeiger[i], groesse);
            }
            while (!ende)
            {
                ereignis.WaitOne(200);
                for (int i = 0; i < Anzahl && !ende; i++) { kopf[i] = (Kopf)Marshal.PtrToStructure(zeiger[i], typeof(Kopf)); if ((kopf[i].Zustand & 1) != 0) { Fuelle(daten[i]); waveOutWrite(geraet, zeiger[i], groesse); } }
            }
            waveOutReset(geraet); for (int i = 0; i < Anzahl; i++) { waveOutUnprepareHeader(geraet, zeiger[i], groesse); griffe[i].Free(); Marshal.FreeHGlobal(zeiger[i]); }
            waveOutClose(geraet); geraet = IntPtr.Zero;
        }

        static void Fuelle(short[] aus)
        {
            var m = new float[aus.Length];
            lock (schloss)
                for (int s = stimmen.Count - 1; s >= 0; s--)
                {
                    var v = stimmen[s]; int n = Math.Min(Laenge, v.D.Length / v.Kanaele - v.Pos);
                    for (int i = 0; i < n; i++) { int q = (v.Pos + i) * v.Kanaele; m[2 * i] += v.D[q] * v.Laut; m[2 * i + 1] += v.D[q + v.Kanaele - 1] * v.Laut; }
                    v.Pos += Laenge; if (v.Pos >= v.D.Length / v.Kanaele) stimmen.RemoveAt(s);
                }
            for (int i = 0; i < Laenge; i++)
            {
                gesamt += (gesamtZiel - gesamt) * .0012f; laut += (lautZiel - laut) * .00005f;
                if (laut > .0005f)
                {
                    rpm += (rpmZiel - rpm) * .00006; umdrehung += rpm / 60 / Rate; if (umdrehung > 780000) umdrehung -= 780000;     // 780 = kgV aus 52, 78, 130
                    float x = 0; double l = Math.Log(Math.Max(motor[0].Rpm, Math.Min(motor[2].Rpm, rpm)));
                    int a = rpm < motor[1].Rpm ? 0 : 1; double f = (l - Math.Log(motor[a].Rpm)) / (Math.Log(motor[a + 1].Rpm) - Math.Log(motor[a].Rpm));
                    x += Wert(motor[a]) * (float)Math.Sqrt(1 - f) + Wert(motor[a + 1]) * (float)Math.Sqrt(Math.Max(0, f));
                    x *= laut; m[2 * i] += x; m[2 * i + 1] += x;
                }
                for (int k = 0; k < 2; k++) { float y = m[2 * i + k] * gesamt / 32768f; if (y > .8f) y = .8f + (y - .8f) / (1 + (y - .8f) * 5); else if (y < -.8f) y = -.8f + (y + .8f) / (1 - (y + .8f) * 5); aus[2 * i + k] = (short)(Math.Max(-1, Math.Min(1, y)) * 32767); }
            }
        }
        static float Wert(Schleife s) { double t = umdrehung % s.Umdrehungen * s.JeUmdrehung; int i = (int)t, n = s.Umdrehungen * s.JeUmdrehung; float f = (float)(t - i); return leerlauf[s.Ab + i % n] * (1 - f) + leerlauf[s.Ab + (i + 1) % n] * f; }

        [StructLayout(LayoutKind.Sequential, Pack = 2)] struct Format { public short Tag, Kanaele; public int Rate, Bytes; public short Block, Bits, Extra; }
        [StructLayout(LayoutKind.Sequential)] struct Kopf { public IntPtr Daten; public int Laenge, Aufgenommen; public IntPtr Nutzer; public int Zustand, Runden; public IntPtr Naechster, Frei; }
        [DllImport("winmm.dll")] static extern int waveOutOpen(out IntPtr g, int nr, ref Format f, IntPtr ruf, IntPtr inst, int wie);
        [DllImport("winmm.dll")] static extern int waveOutPrepareHeader(IntPtr g, IntPtr k, int n);
        [DllImport("winmm.dll")] static extern int waveOutUnprepareHeader(IntPtr g, IntPtr k, int n);
        [DllImport("winmm.dll")] static extern int waveOutWrite(IntPtr g, IntPtr k, int n);
        [DllImport("winmm.dll")] static extern int waveOutReset(IntPtr g);
        [DllImport("winmm.dll")] static extern int waveOutClose(IntPtr g);
    }
}
