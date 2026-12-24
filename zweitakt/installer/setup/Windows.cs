// Alles, was nur Windows kann: Registry, Verknüpfungen, laufende Programme, freier Platz, Ordnerauswahl, Konsole.
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;
using Microsoft.Win32;

namespace ZweitaktSetup
{
    public sealed class WindowsSystem : ISystem
    {
        readonly bool test; readonly string protokoll;
        public WindowsSystem(bool testmodus, string protokollDatei) { test = testmodus; protokoll = string.IsNullOrEmpty(protokollDatei) ? Path.Combine(Path.GetTempPath(), "ZWEITAKT-Setup.log") : Path.GetFullPath(protokollDatei); }

        public string ProtokollDatei { get { return protokoll; } }
        string Schluessel { get { return @"Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim" + (test ? "-Test" : ""); } }
        string LinkName { get { return "ZWEITAKT HEIMSHEIM" + (test ? " (Test)" : "") + ".lnk"; } }
        string DesktopLink { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), LinkName); } }
        string StartLink { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), LinkName); } }
        public string AppDaten { get { return Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData); } }
        public static string StandardOrdner { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "ZweitaktHeimsheim"); } }

        public void Protokoll(string text) { try { File.AppendAllText(protokoll, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + text + Environment.NewLine, Encoding.UTF8); } catch (Exception) { } }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool GetDiskFreeSpaceEx(string ordner, out ulong frei, out ulong gesamt, out ulong alles);

        public long FreierPlatz(string pfad) { long g; return Platz(pfad, out g); }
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

        public void Eintragen(Eintrag e)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(Schluessel))
                {
                    var zusatz = test ? " /test" : "";
                    k.SetValue("DisplayName", e.Name + (test ? " (Test)" : "")); k.SetValue("DisplayVersion", e.Version); k.SetValue("Publisher", "ZWEITAKT"); k.SetValue("InstallLocation", e.Ordner); k.SetValue("DisplayIcon", e.Setup + ",0");
                    k.SetValue("UninstallString", "\"" + e.Setup + "\" /uninstall" + zusatz); k.SetValue("QuietUninstallString", "\"" + e.Setup + "\" /uninstall /still" + zusatz); k.SetValue("ModifyPath", "\"" + e.Setup + "\"" + zusatz);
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
                var l = (IShellLinkW)new ShellLink(); l.SetPath(e.Exe); l.SetWorkingDirectory(e.Ordner); l.SetIconLocation(e.Setup, 0); /* das Setup trägt immer unser Symbol, die Spiel-EXE vielleicht das von Godot */ l.SetDescription(e.Name); ((IPersistFile)l).Save(pfad, true); Marshal.FinalReleaseComObject(l);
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

        public static string OrdnerWaehlen(IntPtr fenster, string start)
        {
            var d = (IFileDialog)new FileOpenDialog();
            try
            {
                uint o; d.GetOptions(out o); d.SetOptions(o | 0x20u | 0x40u | 0x800u); d.SetTitle("Wohin soll ZWEITAKT?"); d.SetOkButtonLabel("Diesen Ordner nehmen");
                var p = start; while (!string.IsNullOrEmpty(p) && !Directory.Exists(p)) p = Path.GetDirectoryName(p);
                IShellItem i; var g = typeof(IShellItem).GUID; if (!string.IsNullOrEmpty(p) && SHCreateItemFromParsingName(p, IntPtr.Zero, ref g, out i) == 0) d.SetFolder(i);
                if (d.Show(fenster) != 0) return null;
                string s; d.GetResult(out i); i.GetDisplayName(0x80058000u, out s); return s;
            }
            finally { Marshal.FinalReleaseComObject(d); }
        }
    }
}
