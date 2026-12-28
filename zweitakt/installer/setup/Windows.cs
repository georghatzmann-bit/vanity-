// Alles, was nur Windows kann: Registry, Verknüpfungen, laufende Programme, freier Platz, Ordnerauswahl, Konsole.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;
using Microsoft.Win32;

namespace ZweitaktSetup
{
    public sealed class WindowsSystem : ISystem
    {
        readonly bool test; readonly string protokoll;
        public WindowsSystem(bool testmodus, string protokollDatei) { test = testmodus; protokoll = Path.GetFullPath(protokollDatei); }

        public string ProtokollDatei { get { return protokoll; } }
        string Schluessel { get { return @"Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim" + (test ? "-Test" : ""); } }
        string LinkName { get { return "ZWEITAKT HEIMSHEIM" + (test ? " (Test)" : "") + ".lnk"; } }
        string DesktopLink { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), LinkName); } }
        string StartLink { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), LinkName); } }
        public string AppDaten { get { return Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData); } }
        public static string StandardOrdner { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "ZweitaktHeimsheim"); } }

        public void Protokoll(string text) { try { Directory.CreateDirectory(Path.GetDirectoryName(protokoll)); File.AppendAllText(protokoll, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + text + Environment.NewLine, Encoding.UTF8); } catch (Exception) { } }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool GetDiskFreeSpaceEx(string ordner, out ulong frei, out ulong gesamt, out ulong alles);

        public long FreierPlatz(string pfad) { long g; return Platz(pfad, out g); }
        public long GesamtPlatz(string pfad) { long g; Platz(pfad, out g); return g; }
        public static long Platz(string pfad, out long gesamt)
        {
            gesamt = 0;
            try
            {
                var p = Path.GetFullPath(pfad); while (p != null && !Directory.Exists(p)) p = Path.GetDirectoryName(p);
                ulong f, g, a; if (p == null || !GetDiskFreeSpaceEx(p.EndsWith("\\") ? p : p + "\\", out f, out g, out a)) return -1;
                gesamt = (long)Math.Min(g, long.MaxValue); return (long)Math.Min(f, long.MaxValue);
            }
            catch (Exception) { return -1; }
        }

        public string LaufendesProgramm(string ordner)
        {
            if (!Directory.Exists(ordner)) return null;
            var o = Path.GetFullPath(ordner).TrimEnd('\\') + "\\"; int ich = Process.GetCurrentProcess().Id; string fund = null;
            foreach (var p in Process.GetProcesses())
                using (p)
                {
                    if (fund != null || p.Id == ich || p.Id <= 4) continue;
                    try { var d = p.MainModule.FileName; if (d.StartsWith(o, StringComparison.OrdinalIgnoreCase)) fund = Path.GetFileName(d); } catch (Exception) { /* fremder Benutzer oder Systemprozess */ }
                }
            return fund;
        }

        // ------------------------------------------------------------ Was steckt im PC?

        [StructLayout(LayoutKind.Sequential)] struct Speicherlage { public uint Laenge, Last; public ulong Ganz, Frei, AuslGanz, AuslFrei, VirtGanz, VirtFrei, VirtMehr; }
        [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref Speicherlage s);
        [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)] static extern int CM_Locate_DevNodeW(out uint knoten, string geraet, uint wie);
        const string Anzeige = "{4d36e968-e325-11ce-bfc1-08002be10318}";
        PcDaten pc; DateTime pcUm;
        /// <summary>Aus der Registrierung: Dort steht der echte Speicher der Karte (qwMemorySize), auch über 4 GB. Karten, die nicht mehr im PC stecken, stehen dort weiter, darum zählt nur, was Windows gerade findet.</summary>
        public PcDaten Pc()
        {
            if (pc != null && (DateTime.Now - pcUm).TotalMinutes < 2) return pc; var d = new PcDaten();
            try { var s = new Speicherlage { Laenge = (uint)Marshal.SizeOf(typeof(Speicherlage)) }; if (GlobalMemoryStatusEx(ref s)) { d.Speicher = (long)s.Ganz; d.SpeicherFrei = (long)s.Frei; } } catch (Exception) { }
            try
            {
                using (var hklm = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
                {
                    var da = new HashSet<string>(StringComparer.OrdinalIgnoreCase); try { Vorhandene(hklm, da); } catch (Exception e) { Protokoll("Karten suchen: " + e.Message); }
                    var alle = new List<KeyValuePair<string, Karte>>();
                    using (var k = hklm.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Class\" + Anzeige)) if (k != null) foreach (var n in k.GetSubKeyNames().Where(x => x.Length == 4 && x.All(char.IsDigit)))
                        try
                        {
                            using (var u = k.OpenSubKey(n)) { if (u == null) continue; Func<string, string> t = x => (u.GetValue(x) as string ?? "").Trim(); var a = new Karte { Name = t("DriverDesc"), Treiber = t("DriverVersion"), Datum = t("DriverDate"), Anbieter = t("ProviderName"), Speicher = Karte.Zahl(u.GetValue("HardwareInformation.qwMemorySize")) }; if (a.Speicher == 0) a.Speicher = Karte.Zahl(u.GetValue("HardwareInformation.MemorySize")); if (a.Name.Length > 0) alle.Add(new KeyValuePair<string, Karte>(Anzeige + "\\" + n, a)); }
                        }
                        catch (Exception) { /* einzelne Schlüssel sind nur für Administratoren */ }
                    var echt = alle.Where(x => da.Contains(x.Key)).ToList(); d.Karten = (echt.Count > 0 ? echt : alle).Select(x => x.Value).ToList();
                }
            }
            catch (Exception e) { Protokoll("Karten lesen: " + e.Message); }
            pc = d; pcUm = DateTime.Now; return d;
        }
        static void Vorhandene(RegistryKey hklm, HashSet<string> da)
        {
            using (var pci = hklm.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\PCI")) if (pci != null) foreach (var g in pci.GetSubKeyNames()) using (var k = pci.OpenSubKey(g)) if (k != null) foreach (var i in k.GetSubKeyNames())
                try { using (var u = k.OpenSubKey(i)) { var t = u == null ? null : u.GetValue("Driver") as string; uint x; if (t != null && t.StartsWith(Anzeige, StringComparison.OrdinalIgnoreCase) && CM_Locate_DevNodeW(out x, "PCI\\" + g + "\\" + i, 0) == 0) da.Add(t); } } catch (Exception) { }
        }

        [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint was, IntPtr w, IntPtr l, uint wie, uint ms, out IntPtr antwort);
        /// <summary>Antwortet das Fenster des Programms noch? null = es hat keins.</summary>
        public static bool? Antwortet(Process p) { try { p.Refresh(); var h = p.MainWindowHandle; if (h == IntPtr.Zero) return null; IntPtr a; return SendMessageTimeout(h, 0, IntPtr.Zero, IntPtr.Zero, 2, 900, out a) != IntPtr.Zero; } catch (Exception) { return null; } }

        // ------------------------------------------------------------ Wo könnte ein Spiel liegen?

        public bool Beschreibbar(string ordner) { return Einrichter.SchreibProbe(ordner); }
        string ISystem.StandardOrdner { get { return StandardOrdner; } }
        public string DateiVersion(string datei) { try { var v = FileVersionInfo.GetVersionInfo(datei); return v.FileVersion ?? v.ProductVersion ?? ""; } catch (Exception) { return ""; } }
        public bool Laeuft(string exe) { bool ja = false; try { foreach (var p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(exe))) using (p) ja = true; } catch (Exception) { } return ja; }

        /// <summary>Einträge in Windows (auch von alten Installern und für alle Benutzer), laufendes Spiel, Symbole auf Desktop, Startmenü und Taskleiste, dann die üblichen Ordner.</summary>
        public IEnumerable<Fundort> Fundorte()
        {
            var l = new List<Fundort>(); Action<string, Action> versuch = (was, tun) => { try { tun(); } catch (Exception e) { Protokoll("Suche " + was + ": " + e.Message); } };
            foreach (var r in new[] { RegistryHive.CurrentUser, RegistryHive.LocalMachine }) foreach (var a in new[] { RegistryView.Registry64, RegistryView.Registry32 })
                versuch("Einträge", () =>
                {
                    using (var b = RegistryKey.OpenBaseKey(r, a)) using (var k = b.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall")) if (k != null)
                        foreach (var n in k.GetSubKeyNames().Where(x => x.StartsWith("ZweitaktHeimsheim", StringComparison.OrdinalIgnoreCase) && x.EndsWith("-Test") == test))
                            using (var e = k.OpenSubKey(n)) if (e != null) { l.Add(new Fundort(e.GetValue("InstallLocation") as string, "aus der Liste der Apps")); var u = e.GetValue("DisplayIcon") as string; if (!string.IsNullOrEmpty(u)) l.Add(new Fundort(Ordner(u.Split(',')[0]), "aus der Liste der Apps")); }
                });
            versuch("laufendes Spiel", () => { foreach (var p in Process.GetProcessesByName("ZweitaktHeimsheim")) using (p) try { l.Add(new Fundort(Ordner(p.MainModule.FileName), "es läuft gerade")); } catch (Exception) { } });
            var tisch = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            foreach (var o in new[] { tisch, Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory), Environment.GetFolderPath(Environment.SpecialFolder.Programs), Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms), Path.Combine(AppDaten, @"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar") })
                versuch("Symbole", () => { if (o.Length > 0 && Directory.Exists(o)) foreach (var f in Directory.EnumerateFiles(o, "*.lnk").Where(x => Path.GetFileName(x).IndexOf("zweitakt", StringComparison.OrdinalIgnoreCase) >= 0 && Path.GetFileName(x).Contains("(Test)") == test)) l.Add(new Fundort(Ordner(LinkZiel(f)), "über das Symbol")); });
            l.Add(new Fundort(StandardOrdner, "am üblichen Platz")); var heim = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile); var laden = Path.Combine(heim, "Downloads");
            versuch("Downloads", () => { using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders")) { var w = k == null ? null : k.GetValue("{374DE290-123F-4565-9164-39C4925E467B}") as string; if (!string.IsNullOrEmpty(w)) laden = Environment.ExpandEnvironmentVariables(w); } });
            foreach (var o in new[] { new[] { laden, "in Downloads" }, new[] { tisch, "auf dem Desktop" }, new[] { Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "in Dokumente" }, new[] { Path.GetDirectoryName(StandardOrdner), "bei den Programmen" }, new[] { Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "bei den Programmen" }, new[] { Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "bei den Programmen" }, new[] { Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "bei den Programmen" }, new[] { heim, "in deinem Ordner" } }) if (!string.IsNullOrEmpty(o[0])) l.Add(new Fundort(o[0], o[1], true));
            versuch("Laufwerke", () => { foreach (var d in DriveInfo.GetDrives().Where(d => (d.DriveType == DriveType.Fixed || d.DriveType == DriveType.Removable) && d.IsReady)) foreach (var u in new[] { "", "Spiele", "Games", "Programme" }) l.Add(new Fundort(Path.Combine(d.RootDirectory.FullName, u), "auf Laufwerk " + d.Name.TrimEnd('\\'), true)); });
            return l;
        }
        static string Ordner(string datei) { try { return string.IsNullOrWhiteSpace(datei) ? null : Path.GetDirectoryName(datei.Trim().Trim('"')); } catch (Exception) { return null; } }
        /// <summary>Wohin eine Verknüpfung zeigt, oder null.</summary>
        static string LinkZiel(string lnk)
        {
            var l = (IShellLinkW)new ShellLink(); try { ((IPersistFile)l).Load(lnk, 0); var b = new StringBuilder(1024); l.GetPath(b, b.Capacity, IntPtr.Zero, 4); return b.Length > 0 ? b.ToString() : null; } catch (Exception) { return null; } finally { Marshal.FinalReleaseComObject(l); }
        }

        public void Eintragen(Eintrag e)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(Schluessel))
                {
                    var zusatz = test ? " /test" : "";
                    k.SetValue("DisplayName", e.Name + (test ? " (Test)" : "")); k.SetValue("DisplayVersion", e.Version); k.SetValue("Publisher", "ZWEITAKT"); k.SetValue("InstallLocation", e.Ordner); k.SetValue("DisplayIcon", e.Launcher + ",0");
                    k.SetValue("UninstallString", "\"" + e.Launcher + "\" /uninstall" + zusatz); k.SetValue("QuietUninstallString", "\"" + e.Launcher + "\" /uninstall /still" + zusatz); k.SetValue("ModifyPath", "\"" + e.Launcher + "\"" + zusatz);
                    k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd")); k.SetValue("EstimatedSize", (int)Math.Min(int.MaxValue, e.Groesse / 1024), RegistryValueKind.DWord); k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                }
            }
            catch (Exception x) { Protokoll("Eintrag in \u201eApps\u201c fehlgeschlagen: " + x.Message); }
            Link(DesktopLink, e.Desktop, e); Link(StartLink, e.Startmenue, e);
        }

        void Link(string pfad, bool an, Eintrag e)
        {
            try
            {
                if (!an) { if (File.Exists(pfad)) File.Delete(pfad); return; }
                Directory.CreateDirectory(Path.GetDirectoryName(pfad));
                var l = (IShellLinkW)new ShellLink(); l.SetPath(e.Launcher); l.SetWorkingDirectory(e.Ordner); l.SetIconLocation(e.Launcher, 0); l.SetDescription(e.Name); ((IPersistFile)l).Save(pfad, true); Marshal.FinalReleaseComObject(l);
            }
            catch (Exception x) { Protokoll("Verknüpfung " + pfad + ": " + x.Message); }
        }

        public void Austragen()
        {
            foreach (var p in new[] { DesktopLink, StartLink }) try { if (File.Exists(p)) File.Delete(p); } catch (Exception x) { Protokoll("Verknüpfung bleibt: " + p + " " + x.Message); }
            try { Registry.CurrentUser.DeleteSubKeyTree(Schluessel, false); } catch (Exception x) { Protokoll("Eintrag bleibt: " + x.Message); }
        }

        public string EingetragenerOrdner()
        {
            try { using (var k = Registry.CurrentUser.OpenSubKey(Schluessel)) return k == null ? null : k.GetValue("InstallLocation") as string; } catch (Exception) { return null; }
        }

        // ------------------------------------------------------------ Ausgabe im Fenster der Eingabeaufforderung (/still)
        [DllImport("kernel32.dll")] static extern bool AttachConsole(int pid);
        public static void Konsole()
        {
            try { AttachConsole(-1); var o = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true }; Console.SetOut(o); } catch (Exception) { }
        }

        // ------------------------------------------------------------ Verknüpfungen
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class ShellLink { }
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder f, int n, IntPtr d, int fl); void GetIDList(out IntPtr p); void SetIDList(IntPtr p);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetHotkey(out short k); void SetHotkey(short k); void GetShowCmd(out int c); void SetShowCmd(int c);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n, out int i); void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string s, int i);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string s, int r); void Resolve(IntPtr h, int f); void SetPath([MarshalAs(UnmanagedType.LPWStr)] string s);
        }

        // ------------------------------------------------------------ moderne Ordnerauswahl
        [ComImport, Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7")] class FileOpenDialog { }
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("42F85136-DB7E-439C-85F1-E4075D135FC8")]
        interface IFileDialog
        {
            [PreserveSig] int Show(IntPtr h); void SetFileTypes(uint n, IntPtr p); void SetFileTypeIndex(uint i); void GetFileTypeIndex(out uint i); void Advise(IntPtr p, out uint c); void Unadvise(uint c);
            void SetOptions(uint o); void GetOptions(out uint o); void SetDefaultFolder(IShellItem i); void SetFolder(IShellItem i); void GetFolder(out IShellItem i); void GetCurrentSelection(out IShellItem i);
            void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string s); void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string s); void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string s); void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string s);
            void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string s); void GetResult(out IShellItem i);
        }
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE")]
        interface IShellItem { void BindToHandler(IntPtr a, [In] ref Guid b, [In] ref Guid c, out IntPtr d); void GetParent(out IShellItem i); void GetDisplayName(uint art, [MarshalAs(UnmanagedType.LPWStr)] out string s); }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHCreateItemFromParsingName(string p, IntPtr b, [In] ref Guid g, out IShellItem i);

        public static string OrdnerWaehlen(IntPtr fenster, string start, string titel = "Wohin soll ZWEITAKT?")
        {
            var d = (IFileDialog)new FileOpenDialog();
            try
            {
                uint o; d.GetOptions(out o); d.SetOptions(o | 0x20u | 0x40u | 0x800u); d.SetTitle(titel); d.SetOkButtonLabel("Diesen Ordner nehmen");
                var p = start; while (!string.IsNullOrEmpty(p) && !Directory.Exists(p)) p = Path.GetDirectoryName(p);
                IShellItem i; var g = typeof(IShellItem).GUID; if (!string.IsNullOrEmpty(p) && SHCreateItemFromParsingName(p, IntPtr.Zero, ref g, out i) == 0) d.SetFolder(i);
                if (d.Show(fenster) != 0) return null;
                string s; d.GetResult(out i); i.GetDisplayName(0x80058000u, out s); return s;
            }
            finally { Marshal.FinalReleaseComObject(d); }
        }
    }
}
