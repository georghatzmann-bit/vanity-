using System;
using System.Collections.Generic;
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
        public static Schalter S; public static Herkunft H; public static WindowsSystem Sys; public static LauncherEinstellungen L; public static Quelle Q; public static string Selbst;
        /// <summary>Der Kern: Zustand und alles, was der Launcher tun kann. Die Oberfläche spricht nur damit.</summary>
        public static Zentrale Z;
        static Mutex einmal;
        public static string Version { get { return typeof(App).Assembly.GetName().Version.ToString(3); } }
        /// <summary>Eigene Ablage des Launchers: Einstellungen, letzte manifest.json, Protokoll, gerechnete Hintergrundbilder.</summary>
        public static string LauncherOrdner { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ZWEITAKT-Launcher" + (S.Test ? "-Test" : "")); } }
        /// <summary>Die Datei, die der Spieler angeklickt hat (auch nach dem Neustart aus dem Temp-Ordner).</summary>
        public static string Original { get { return string.IsNullOrEmpty(S.Aus) ? Selbst : S.Aus; } }

        protected override void OnStartup(StartupEventArgs e)
        {
            base.OnStartup(e);
            if (S.Quelle.Length == 0) S.Quelle = Environment.GetEnvironmentVariable("ZWEITAKT_QUELLE") ?? "";
            if (S.Bilder.Length > 0) S.Bilder = Path.GetFullPath(S.Bilder); foreach (var weg in new[] { 0, 1 }) try { if (weg == 0 && S.Ordner.Length > 0) S.Ordner = Path.GetFullPath(S.Ordner); if (weg == 1 && S.Quelle.Length > 0 && !Quelle.IstWeb(S.Quelle)) S.Quelle = Path.GetFullPath(S.Quelle); } catch (Exception) { }
            Sys = new WindowsSystem(S.Test, S.Protokoll.Length > 0 ? S.Protokoll : Path.Combine(LauncherOrdner, "protokoll.txt")); Selbst = Process.GetCurrentProcess().MainModule.FileName;
            AppDomain.CurrentDomain.UnhandledException += (o, x) => Sys.Protokoll("Absturz: " + x.ExceptionObject);
            DispatcherUnhandledException += (o, x) => { Sys.Protokoll("Fehler: " + x.Exception); x.Handled = true; var f = MainWindow as Fenster; if (f != null && f.IsLoaded) f.Fehler(x.Exception); else Ende(1); };
            TaskScheduler.UnobservedTaskException += (o, x) => x.SetObserved();
            try { Environment.CurrentDirectory = Path.GetTempPath(); } catch (Exception) { }                // sonst hält der Launcher seinen eigenen Ordner fest
            H = Herkunft.Lesen(Encoding.UTF8.GetString(Ablage.Bytes("paket.json")).TrimStart('\uFEFF')); L = new LauncherEinstellungen(LauncherOrdner);
            Sys.Protokoll("---- Launcher " + Version + (S.Still ? " still" : "") + (S.Uninstall ? " entfernen" : "") + (S.Test ? " Testmodus" : "") + ", " + Environment.OSVersion.VersionString);

            if (S.Uninstall && AusTempStarten(S.Zeile(Selbst))) { Ende(0); return; }
            if (S.Hilfe) { WindowsSystem.Konsole(); Console.WriteLine("\nZWEITAKT-Launcher\n  /still  /ordner=PFAD  /quelle=ORDNER-oder-ADRESSE  /reparieren  /umziehen=PFAD  /uninstall  /spielstaende\n  /ohnedesktop  /ohnestartmenue  /starten  /weg=NAME  /protokoll=DATEI  /test  /bilder=ORDNER"); Ende(0); return; }
            Q = Quelle.Waehlen(S.Quelle, Path.GetDirectoryName(Original), H); var netz = Q as NetzQuelle; Weg einer; if (netz != null) { netz.Notiz = Sys.Protokoll; if (Enum.TryParse(S.Weg, true, out einer) && netz.Wege.Contains(einer)) netz.Wege = new[] { einer }; }
            if (!S.Still && !S.Uninstall && !S.NachUpdate && S.Bilder.Length == 0 && NeuerenStarten()) { Ende(0); return; }
            if (S.Still) { WindowsSystem.Konsole(); int code = Task.Run(() => Still()).GetAwaiter().GetResult(); Ende(code); return; }
            einmal = new Mutex(false, "ZweitaktHeimsheimLauncher" + (S.Test ? "Test" : "")); bool frei; try { frei = einmal.WaitOne(S.NachUpdate || S.AltWeg.Length > 0 || S.Uninstall ? 4000 : 0); } catch (AbandonedMutexException) { frei = true; }
            if (!frei && S.Bilder.Length == 0 && Uebergeben()) { Ende(0); return; }
            Z = new Zentrale(H, Sys, Q, L, S, Selbst, S.Aus, Version, a => Dispatcher.BeginInvoke(a)) { Freigeben = Freigeben, Beiseite = Beiseite, ResteWeg = LauncherResteWeg, AusTemp = staende => AusTempStarten("/uninstall /still" + (staende ? " /spielstaende" : "") + (S.Test ? " /test" : "")) };
            var fenster = new Fenster(); MainWindow = fenster; Z.LeisteZuSehen = false; fenster.SStart.IsVisibleChanged += (o, x) => Z.LeisteZuSehen = fenster.SStart.IsVisible;          // von selbst geht es nur los, solange man die Leiste mit "Später" sieht
            Task.Run(() => Aufraeumen()); fenster.Show();
        }

        /// <summary>Liegt in der eigenen Ablage schon ein neuerer Launcher, weil der hier sich nicht ersetzen durfte? Dann läuft der.</summary>
        static bool NeuerenStarten()
        {
            var p = new Erneuerung(Selbst, Version, LauncherOrdner, Sys).Bereit(); if (p == null) return false;
            try { Sys.Protokoll("Der neuere Launcher aus der eigenen Ablage übernimmt"); Process.Start(new ProcessStartInfo(p, S.Zeile(Original)) { UseShellExecute = false, WorkingDirectory = Path.GetTempPath() }); return true; } catch (Exception x) { Sys.Protokoll("Der neuere Launcher startet nicht: " + x.Message); return false; }
        }

        /// <summary>Beenden mit Rückgabewert: 0 gut, 1 Fehler, 2 abgebrochen, 3 Spiel läuft noch.</summary>
        public static void Ende(int code) { rueckgabe = code; Current.Shutdown(code); }
        static int rueckgabe;
        /// <summary>Während das Spiel anläuft, darf der Launcher schon wieder geöffnet werden.</summary>
        public static void Freigeben() { try { if (einmal != null) { einmal.ReleaseMutex(); einmal.Dispose(); einmal = null; } } catch (Exception) { } }

        [STAThread]
        public static int Main(string[] args)
        {
            S = Schalter.Lesen(args);
            // Merkt sich, was beim Öffnen übersetzt wurde, und macht es beim nächsten Mal auf mehreren Kernen gleichzeitig: öffnet schneller
            try { if (!S.Still && !S.Uninstall && Directory.Exists(LauncherOrdner)) { System.Runtime.ProfileOptimization.SetProfileRoot(LauncherOrdner); System.Runtime.ProfileOptimization.StartProfile("start.bin"); } } catch (Exception) { }
            var a = new App(); a.InitializeComponent(); a.Run(); return rueckgabe;
        }

        /// <summary>Ein Launcher ist schon offen. Ist er älter, wird er geschlossen und dieser hier macht weiter, sonst kommt sein Fenster nach vorn. true = dieser hier kann gehen.
        /// Der offene heißt oft anders, "ZWEITAKT-Launcher (1).exe" aus dem Browser zum Beispiel. Ist kein Fenster zu finden, geht dieser hier trotzdem auf: ein Doppelklick ohne Wirkung wäre das Schlimmste.</summary>
        static bool Uebergeben()
        {
            var andere = new List<Process>(); int ich = Process.GetCurrentProcess().Id; foreach (var p in Process.GetProcesses()) try { if (p.Id != ich && p.MainWindowHandle != IntPtr.Zero && (p.ProcessName.IndexOf("ZWEITAKT", StringComparison.OrdinalIgnoreCase) >= 0 && !p.ProcessName.StartsWith("ZweitaktHeimsheim", StringComparison.OrdinalIgnoreCase) || p.MainWindowTitle.StartsWith("ZWEITAKT", StringComparison.OrdinalIgnoreCase) && (p.MainModule.FileVersionInfo.FileDescription ?? "").EndsWith("Launcher"))) andere.Add(p); } catch (Exception) { }
            foreach (var p in andere)
            {
                string v = ""; try { v = p.MainModule.FileVersionInfo.FileVersion ?? ""; } catch (Exception) { }
                if (v.Length > 0 && Einrichter.Vergleich(v, Version) < 0)
                {
                    Sys.Protokoll("Ein älterer Launcher " + v + " ist offen, dieser hier übernimmt"); try { p.CloseMainWindow(); } catch (Exception) { }
                    try { if (einmal.WaitOne(6000)) return false; } catch (AbandonedMutexException) { return false; }          // lädt er gerade, fragt er erst nach: dann bleibt er offen und kommt nach vorn
                }
                try { ShowWindow(p.MainWindowHandle, 9); SetForegroundWindow(p.MainWindowHandle); return true; } catch (Exception) { }
            }
            Sys.Protokoll("Ein anderer Launcher läuft, aber ohne Fenster. Dieser hier geht trotzdem auf"); return false;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int wie);

        /// <summary>Reste des vorigen Launchers, alte Hintergrundbilder und ein zu großes Protokoll weg. Ein neuerer Launcher legt sich über den installierten.</summary>
        static void Aufraeumen()
        {
            try { if (S.AltWeg.Length > 0) Arbeiter(null).AufraeumenAlt(S.AltWeg); if (S.Aus.Length > 0 && S.Bilder.Length == 0) new Erneuerung(Selbst, Version, LauncherOrdner, Sys).Nachziehen(S.Aus); } catch (Exception x) { Sys.Protokoll("Aufräumen: " + x.Message); }
            try { foreach (var d in Directory.GetDirectories(LauncherOrdner, "bilder-*")) if (!d.EndsWith("-" + Version)) Directory.Delete(d, true); var p = new FileInfo(Sys.ProtokollDatei); if (p.Exists && p.Length > 1 << 20) p.Delete(); } catch (Exception) { }
        }

        static string LaufOrdner { get { return Path.Combine(Path.GetTempPath(), "ZWEITAKT-Launcher-Lauf"); } }
        /// <summary>Eine laufende EXE kann ihren eigenen Ordner nicht löschen: zum Entfernen startet sich der Launcher aus dem Temp-Ordner neu.</summary>
        public static bool AusTempStarten(string zeile)
        {
            try
            {
                foreach (var alt in Directory.Exists(LaufOrdner) ? Directory.GetDirectories(LaufOrdner) : new string[0]) if (!Selbst.StartsWith(alt, StringComparison.OrdinalIgnoreCase)) try { Directory.Delete(alt, true); } catch (Exception) { }
                var hier = Path.GetDirectoryName(Selbst); if (!File.Exists(Path.Combine(hier, Einrichter.Beleg))) return false;
                var ziel = Path.Combine(LaufOrdner, Guid.NewGuid().ToString("N").Substring(0, 8)); Directory.CreateDirectory(ziel); var neu = Path.Combine(ziel, Einrichter.LauncherName); File.Copy(Selbst, neu, true);
                if (S.Ordner.Length == 0) zeile += " \"/ordner=" + hier + "\""; Freigeben();
                Process.Start(new ProcessStartInfo(neu, zeile) { UseShellExecute = false, WorkingDirectory = ziel }); return true;
            }
            catch (Exception x) { Sys.Protokoll("Neustart aus Temp: " + x.Message); return false; }
        }

        /// <summary>Die laufende EXE (nach einem Update heißt sie .alt) aus dem Ordner räumen, damit er ganz weg kann: auf demselben Laufwerk erlaubt Windows das Verschieben. false = geht hier nicht.</summary>
        public static bool Beiseite(string ordner)
        {
            if (!Selbst.StartsWith(ordner + "\\", StringComparison.OrdinalIgnoreCase)) return true;
            try { var t = Path.Combine(LaufOrdner, Guid.NewGuid().ToString("N").Substring(0, 8)); if (!string.Equals(Path.GetPathRoot(t), Path.GetPathRoot(Selbst), StringComparison.OrdinalIgnoreCase)) return false; Directory.CreateDirectory(t); foreach (var p in new[] { Selbst, Selbst + ".alt" }) if (File.Exists(p)) File.Move(p, Path.Combine(t, Path.GetFileName(p))); return true; }
            catch (Exception x) { Sys.Protokoll("Beiseite: " + x.Message); return false; }
        }

        /// <summary>Setzt den geladenen neuen Launcher an die Stelle des laufenden. Windows erlaubt das Umbenennen einer laufenden EXE, das Löschen nicht.</summary>
        public static void LauncherTauschen(string neu)
        {
            var alt = Selbst + ".alt"; if (File.Exists(alt)) File.Delete(alt); File.Move(Selbst, alt); try { File.Move(neu, Selbst); } catch (Exception) { File.Move(alt, Selbst); throw; }
        }

        /// <summary>Vorhandene Installation: gewünschter Ordner, sonst der Eintrag in Windows, sonst der übliche Ort.</summary>
        public static Installation Vorhanden()
        {
            if (S.Ordner.Length > 0) return Suche.Genau(S.Ordner, Sys) ?? Suche.Genau(Path.Combine(S.Ordner, Einrichter.Unterordner), Sys);
            return Suche.Genau(Path.GetDirectoryName(Original), Sys) ?? Suche.Genau(Sys.EingetragenerOrdner(), Sys) ?? Suche.Genau(L.Ziel, Sys) ?? Suche.Alle(Sys.Fundorte(), Sys).OrderBy(i => i.Lose ? 1 : 0).FirstOrDefault();
        }
        public static string Wunschordner { get { return S.Ordner.Length > 0 ? S.Ordner : L.Ziel.Length > 0 && Einrichter.Angefangen(L.Ziel) ? L.Ziel : WindowsSystem.StandardOrdner; } }

        public static Auftrag NeuerAuftrag(string ziel) { return new Auftrag { Ziel = ziel, Desktop = S.Desktop, Startmenue = S.Startmenue, LauncherDatei = Selbst, LauncherVersion = Version }; }
        public static Einrichter Arbeiter(Action<Fortschritt> f) { return new Einrichter(H, Sys, Q, f); }

        static async Task<int> Still()
        {
            int zuletzt = -1; var schloss = new object();
            var e = Arbeiter(f => { lock (schloss) { int p = (int)(f.Anteil * 10); if (p <= zuletzt) return; zuletzt = p; Console.WriteLine("{0,3} %  {1}", p * 10, f.Text); } });
            try
            {
                var da = Vorhanden(); var a = NeuerAuftrag(S.Ordner.Length > 0 && (da == null || !da.Lose) ? S.Ordner : da != null ? da.Ordner : WindowsSystem.StandardOrdner);
                if (da != null && !S.Uninstall && S.Umziehen.Length == 0 && (da.Lose || !Sys.Beschreibbar(da.Ordner))) { a.Alt = da; if (!Sys.Beschreibbar(da.Ordner)) a.Ziel = WindowsSystem.StandardOrdner; }          // Kopie oder schreibgeschützt: daraus wird eine richtige Installation
                if (S.Uninstall) { if (da == null) throw new SetupFehler(Grund.KeineInstallation, "Hier ist kein ZWEITAKT installiert.", "Es gibt nichts zu entfernen."); e.Deinstallieren(da.Ordner, S.Spielstaende ? H.Spielstand : null); LauncherResteWeg(); Console.WriteLine("Entfernt: " + da.Ordner); return 0; }
                if (S.Umziehen.Length > 0) { if (da == null) throw new SetupFehler(Grund.KeineInstallation, "Hier ist kein ZWEITAKT installiert.", "Es gibt nichts zu verschieben."); var alt = da.Ordner; da = await e.Umziehen(a, da, S.Umziehen, CancellationToken.None); if (Beiseite(alt)) e.AufraeumenAlt(alt); Console.WriteLine("Umgezogen: " + da.Ordner); return 0; }
                if (S.Reparieren && da != null && !da.Uralt && a.Alt == null) { int n = await e.Reparieren(a, da, null, CancellationToken.None); Console.WriteLine(n < 0 ? "Neu geladen: " + da.Ordner : "Geprüft: " + n + " kaputte Stücke ersetzt in " + da.Ordner); }
                else
                {
                    var m = await e.Nachsehen(CancellationToken.None); if (da != null && !da.Uralt && a.Alt == null && Einrichter.Vergleich(da.Version, m.Version) == 0 && string.Equals(da.Ordner, Einrichter.ZielBestimmen(a.Ziel), StringComparison.OrdinalIgnoreCase)) { e.BelegSchreiben(da.Ordner, a); e.LauncherMitnehmen(a, da.Ordner); e.Eintragen(da, a, m.Entpackt); Console.WriteLine("Schon auf dem neuesten Stand: " + da.Version + " in " + da.Ordner); }
                    else { da = await e.Installieren(a, m, CancellationToken.None); Console.WriteLine("Installiert: " + da.Version + " in " + da.Ordner); }
                }
                var pb = Sys.Pc().Beste; if (S.Starten) Process.Start(new ProcessStartInfo(da.ExePfad, Einrichter.SpielZeile(da.Ordner, Selbst, new Startwege(L).Weg, false, pb == null || pb.Notbehelf ? 0 : pb.SpeicherMB)) { WorkingDirectory = da.Spiel, UseShellExecute = false }); return 0;
            }
            catch (SetupFehler x) { Sys.Protokoll(x.Grund + ": " + x.Message + " " + x.InnerException); Console.WriteLine("FEHLER: " + x.Message + "\n" + x.Rat); return x.Grund == Grund.SpielLaeuft ? 3 : 1; }
            catch (Exception x) { Sys.Protokoll(x.ToString()); Console.WriteLine("FEHLER: " + x.Message + "\nProtokoll: " + Sys.ProtokollDatei); return 1; }
        }

        /// <summary>Nach dem Entfernen: auch die eigenen Einstellungen und Bilder des Launchers gehen weg.</summary>
        public static void LauncherResteWeg() { try { Beiseite(LauncherOrdner); if (Directory.Exists(LauncherOrdner)) Directory.Delete(LauncherOrdner, true); } catch (Exception) { } }
    }
}
