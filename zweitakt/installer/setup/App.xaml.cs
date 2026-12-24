using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;

namespace ZweitaktSetup
{
    public partial class App : Application
    {
        public static Schalter S; public static Manifest M; public static WindowsSystem Sys; public static string Selbst;
        static Mutex einmal;
        /// <summary>Ordner, in dem der Spieler die Setup-Datei liegen hat (auch nach dem Neustart aus dem Temp-Ordner).</summary>
        public static string NebenSetup { get { return Path.GetDirectoryName(string.IsNullOrEmpty(S.Aus) ? Selbst : S.Aus); } }

        protected override void OnStartup(StartupEventArgs e)
        {
            base.OnStartup(e);
            S = Schalter.Lesen(e.Args); if (S.Quelle.Length == 0) S.Quelle = Environment.GetEnvironmentVariable("ZWEITAKT_QUELLE") ?? "";
            if (S.Bilder.Length > 0) S.Bilder = Path.GetFullPath(S.Bilder); if (S.Ordner.Length > 0) try { S.Ordner = Path.GetFullPath(S.Ordner); } catch (Exception) { }
            Sys = new WindowsSystem(S.Test, S.Protokoll); Selbst = Process.GetCurrentProcess().MainModule.FileName;
            AppDomain.CurrentDomain.UnhandledException += (o, x) => Sys.Protokoll("Absturz: " + x.ExceptionObject);
            DispatcherUnhandledException += (o, x) => { Sys.Protokoll("Fehler: " + x.Exception); x.Handled = true; var f = MainWindow as Fenster; if (f != null && f.IsLoaded) f.Fehler(x.Exception); else Ende(1); };
            TaskScheduler.UnobservedTaskException += (o, x) => x.SetObserved();
            try { Environment.CurrentDirectory = Path.GetTempPath(); } catch (Exception) { }                // sonst hält das Setup seinen eigenen Ordner fest
            try { using (var s = typeof(App).Assembly.GetManifestResourceStream("manifest.json")) using (var r = new StreamReader(s, Encoding.UTF8)) M = Manifest.Lesen(r.ReadToEnd()); }
            catch (Exception x) { Sys.Protokoll("Manifest: " + x.Message); M = new Manifest { Name = "ZWEITAKT: HEIMSHEIM", Version = "0.0.0", Exe = "ZweitaktHeimsheim.exe", Basis = "", Seite = "", Spielstand = "" }; }
            Sys.Protokoll("---- Setup " + M.Version + (S.Still ? " still" : "") + (S.Uninstall ? " entfernen" : "") + (S.Test ? " Testmodus" : "") + ", " + Environment.OSVersion.VersionString);

            if (AusTempStarten()) { Ende(0); return; }
            if (S.Hilfe) { WindowsSystem.Konsole(); Console.WriteLine("\nZWEITAKT-Setup\n  /still  /ordner=PFAD  /uninstall  /spielstaende  /reparieren  /quelle=ORDNER-oder-ADRESSE\n  /ohnedesktop  /ohnestartmenue  /starten  /protokoll=DATEI  /test  /bilder=ORDNER"); Ende(0); return; }
            if (S.Still) { WindowsSystem.Konsole(); int code = Task.Run(() => Still()).GetAwaiter().GetResult(); Ende(code); return; }
            bool neu; einmal = new Mutex(true, "ZweitaktHeimsheimSetup", out neu);
            if (!neu && S.Bilder.Length == 0) { Nachvorn(); Ende(0); return; }
            MainWindow = new Fenster(); MainWindow.Show();
        }

        /// <summary>Beenden mit Rückgabewert: 0 gut, 1 Fehler, 2 abgebrochen, 3 Spiel läuft noch.</summary>
        public static void Ende(int code) { rueckgabe = code; Current.Shutdown(code); }
        static int rueckgabe;

        [STAThread]
        public static int Main() { var a = new App(); a.InitializeComponent(); a.Run(); return rueckgabe; }

        static void Nachvorn()
        {
            try { foreach (var p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(Selbst))) if (p.Id != Process.GetCurrentProcess().Id && p.MainWindowHandle != IntPtr.Zero) { ShowWindow(p.MainWindowHandle, 9); SetForegroundWindow(p.MainWindowHandle); } } catch (Exception) { }
        }
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int wie);

        /// <summary>Eine laufende EXE kann ihren eigenen Ordner nicht ersetzen: das Setup im Spielordner startet sich aus dem Temp-Ordner neu.</summary>
        static bool AusTempStarten()
        {
            try
            {
                var temp = Path.Combine(Path.GetTempPath(), "ZWEITAKT-Setup-Lauf");
                foreach (var alt in Directory.Exists(temp) ? Directory.GetDirectories(temp) : new string[0]) if (!Selbst.StartsWith(alt, StringComparison.OrdinalIgnoreCase)) try { Directory.Delete(alt, true); } catch (Exception) { }
                var hier = Path.GetDirectoryName(Selbst); if (!File.Exists(Path.Combine(hier, Einrichter.Beleg))) return false;
                var ziel = Path.Combine(temp, Guid.NewGuid().ToString("N").Substring(0, 8)); Directory.CreateDirectory(ziel); var neu = Path.Combine(ziel, Einrichter.SetupName); File.Copy(Selbst, neu, true);
                if (S.Ordner.Length == 0) S.Ordner = hier;
                Process.Start(new ProcessStartInfo(neu, S.Zeile(Selbst)) { UseShellExecute = false, WorkingDirectory = ziel }); return true;
            }
            catch (Exception x) { Sys.Protokoll("Neustart aus Temp: " + x.Message); return false; }
        }

        /// <summary>Vorhandene Installation: gewünschter Ordner, sonst der Eintrag in Windows, sonst der übliche Ort.</summary>
        public static Installation Vorhanden() { return Einrichter.Finden(S.Ordner) ?? (S.Ordner.Length > 0 ? Einrichter.Finden(Path.Combine(S.Ordner, Einrichter.Unterordner)) : Einrichter.Finden(Sys.EingetragenerOrdner()) ?? Einrichter.Finden(WindowsSystem.StandardOrdner)); }

        public static Auftrag NeuerAuftrag(string ziel) { return new Auftrag { Ziel = ziel, Desktop = S.Desktop, Startmenue = S.Startmenue, Reparieren = S.Reparieren, Quelle = S.Quelle, NebenSetup = NebenSetup, SetupDatei = Selbst }; }

        static async Task<int> Still()
        {
            int zuletzt = -1; var schloss = new object();
            var e = new Einrichter(M, Sys, f => { lock (schloss) { int p = (int)(f.Anteil * 10); if (p <= zuletzt) return; zuletzt = p; Console.WriteLine("{0,3} %  {1}", p * 10, f.Text); } });
            try
            {
                var da = Vorhanden();
                if (S.Uninstall) { if (da == null) throw new SetupFehler(Grund.KeineInstallation, "Hier ist kein ZWEITAKT installiert.", "Es gibt nichts zu entfernen."); e.Deinstallieren(da.Ordner, S.Spielstaende); Console.WriteLine("Entfernt: " + da.Ordner); return 0; }
                var i = await e.Installieren(NeuerAuftrag(S.Ordner.Length > 0 ? S.Ordner : da != null ? da.Ordner : WindowsSystem.StandardOrdner), CancellationToken.None);
                Console.WriteLine("Installiert: " + i.Version + " in " + i.Ordner); if (S.Starten) Process.Start(new ProcessStartInfo(Path.Combine(i.Ordner, i.Exe)) { WorkingDirectory = i.Ordner, UseShellExecute = false }); return 0;
            }
            catch (SetupFehler x) { Sys.Protokoll(x.Grund + ": " + x.Message + " " + x.InnerException); Console.WriteLine("FEHLER: " + x.Message + "\n" + x.Rat); return x.Grund == Grund.SpielLaeuft ? 3 : 1; }
            catch (Exception x) { Sys.Protokoll(x.ToString()); Console.WriteLine("FEHLER: " + x.Message + "\nProtokoll: " + Sys.ProtokollDatei); return 1; }
        }
    }
}
