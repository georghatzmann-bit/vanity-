using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace JarvisLite.App;

/// <summary>Steuert die Fenster anderer Programme (andocken, maximieren, wechseln) und tippt Text wie die Tastatur.
/// Ziel ist immer das Fenster, das zuletzt vorne war und nicht Jarvis selbst gehört.</summary>
public static class Fenster
{
    delegate bool Rueckruf(IntPtr hwnd, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int cmd);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint von, uint zu, bool an);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(Rueckruf r, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hwnd, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr hwnd, int index);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint anzahl, EINGABE[] eingaben, int groesse);

    const int SW_MAXIMIZE = 3, SW_MINIMIZE = 6, SW_RESTORE = 9;
    const uint WM_CLOSE = 0x0010;

    static IntPtr _letztes;

    /// <summary>Merkt sich jede Sekunde, welches fremde Fenster vorne ist (aufgerufen vom Hauptfenster).</summary>
    public static void Merken()
    {
        var vorne = GetForegroundWindow();
        if (vorne == IntPtr.Zero) return;
        GetWindowThreadProcessId(vorne, out var pid);
        if (pid != Environment.ProcessId && GetWindowTextLength(vorne) > 0) _letztes = vorne;
    }

    /// <summary>Das Fenster, das gemeint ist: das vorderste fremde, sonst das zuletzt gemerkte.</summary>
    public static IntPtr Ziel()
    {
        var vorne = GetForegroundWindow();
        GetWindowThreadProcessId(vorne, out var pid);
        if (vorne != IntPtr.Zero && pid != Environment.ProcessId) return vorne;
        return _letztes != IntPtr.Zero && IsWindow(_letztes) ? _letztes : IntPtr.Zero;
    }

    public static string Titel(IntPtr hwnd)
    {
        var laenge = GetWindowTextLength(hwnd);
        if (laenge == 0) return "";
        var sb = new StringBuilder(laenge + 1);
        GetWindowText(hwnd, sb, sb.Capacity);
        return sb.ToString();
    }

    /// <summary>Holt ein Fenster nach vorne, auch wenn Windows das sonst blockiert (Jarvis läuft im Hintergrund).</summary>
    public static bool NachVorne(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return false;
        if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
        var vorne = GetForegroundWindow();
        var ich = GetCurrentThreadId();
        var ihr = GetWindowThreadProcessId(vorne, out _);
        var verbunden = ihr != ich && AttachThreadInput(ich, ihr, true);
        keybd_event(0x12, 0, 0, UIntPtr.Zero); // Alt kurz drücken: erlaubt SetForegroundWindow
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        var ok = SetForegroundWindow(hwnd);
        if (verbunden) AttachThreadInput(ich, ihr, false);
        return ok;
    }

    public static bool Maximieren() => Mit(h => ShowWindow(h, SW_MAXIMIZE));
    public static bool Minimieren() => Mit(h => ShowWindow(h, SW_MINIMIZE));
    public static bool Schliessen() => Mit(h => PostMessage(h, WM_CLOSE, IntPtr.Zero, IntPtr.Zero));

    /// <summary>Andocken links/rechts wie mit Windows + Pfeil.</summary>
    public static bool Andocken(bool links) => Mit(h =>
    {
        NachVorne(h);
        Thread.Sleep(120);
        Tasten(0x5B, links ? (byte)0x25 : (byte)0x27);
        return true;
    });

    static bool Mit(Func<IntPtr, bool> tun)
    {
        var h = Ziel();
        return h != IntPtr.Zero && tun(h);
    }

    /// <summary>Sichtbare Hauptfenster aller Programme: (Fenster, Prozess-ID, Titel).</summary>
    public static List<(IntPtr Hwnd, int Pid, string Titel)> Alle()
    {
        var liste = new List<(IntPtr, int, string)>();
        EnumWindows((h, _) =>
        {
            if (!IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true; // GW_OWNER: keine Dialoge
            if ((GetWindowLong(h, -20) & 0x80) != 0) return true; // WS_EX_TOOLWINDOW
            var titel = Titel(h);
            if (titel.Length == 0 || titel is "Program Manager" or "Windows Input Experience") return true;
            GetWindowThreadProcessId(h, out var pid);
            if (pid != Environment.ProcessId) liste.Add((h, (int)pid, titel));
            return true;
        }, IntPtr.Zero);
        return liste;
    }

    /// <summary>Namen der offenen Programme ("Chrome, Discord, Spotify").</summary>
    public static List<string> OffeneProgramme()
    {
        var namen = new List<string>();
        foreach (var (_, pid, titel) in Alle())
        {
            try
            {
                using var p = Process.GetProcessById(pid);
                string name;
                try { name = p.MainModule?.FileVersionInfo.FileDescription ?? ""; } catch (Exception) { name = ""; }
                if (name.Length == 0 || name.Length > 40) name = p.ProcessName;
                if (name is "ApplicationFrameHost" or "Application Frame Host") name = titel;
                if (!namen.Contains(name, StringComparer.OrdinalIgnoreCase)) namen.Add(name);
            }
            catch (Exception) { }
        }
        return namen;
    }

    /// <summary>Holt das Fenster eines Programms nach vorne ("Wechsle zu Chrome"). Gibt den Namen zurück, oder null.</summary>
    public static string? Wechseln(string gesagt)
    {
        var name = AppSuche.Gesucht(gesagt);
        var bekannte = AppSuche.Prozesse.TryGetValue(name, out var p) ? p : Array.Empty<string>();
        (IntPtr Hwnd, int Punkte, string Name) bestes = (IntPtr.Zero, 0, "");
        foreach (var (h, pid, titel) in Alle())
        {
            try
            {
                using var proc = Process.GetProcessById(pid);
                string beschreibung;
                try { beschreibung = proc.MainModule?.FileVersionInfo.FileDescription ?? ""; } catch (Exception) { beschreibung = ""; }
                var punkte = bekannte.Contains(proc.ProcessName, StringComparer.OrdinalIgnoreCase) ? 100
                    : Math.Max(AppSuche.Punkte(name, proc.ProcessName), Math.Max(AppSuche.Punkte(name, beschreibung), AppSuche.Punkte(name, titel) - 6));
                if (punkte > bestes.Punkte) bestes = (h, punkte, beschreibung.Length > 0 ? beschreibung : proc.ProcessName);
            }
            catch (Exception) { }
        }
        if (bestes.Punkte < 70) return null;
        NachVorne(bestes.Hwnd);
        return bestes.Name;
    }

    // ---------------------------------------------------------------- Tippen

    [StructLayout(LayoutKind.Sequential)]
    struct TASTE { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    struct MAUS { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Explicit)]
    struct VEREINT { [FieldOffset(0)] public TASTE k; [FieldOffset(0)] public MAUS m; }

    [StructLayout(LayoutKind.Sequential)]
    struct EINGABE { public uint type; public VEREINT u; }

    const uint INPUT_KEYBOARD = 1, KEYEVENTF_KEYUP = 0x0002, KEYEVENTF_UNICODE = 0x0004;

    /// <summary>Tippt Text in das Fenster, das gerade vorne ist (Umlaute und Sonderzeichen als Unicode, "\n" als Enter).</summary>
    public static void Tippen(string text)
    {
        var eingaben = new List<EINGABE>();
        foreach (var c in text)
        {
            if (c == '\r') continue;
            if (c == '\n')
            {
                eingaben.Add(new EINGABE { type = INPUT_KEYBOARD, u = new VEREINT { k = new TASTE { wVk = 0x0D } } });
                eingaben.Add(new EINGABE { type = INPUT_KEYBOARD, u = new VEREINT { k = new TASTE { wVk = 0x0D, dwFlags = KEYEVENTF_KEYUP } } });
                continue;
            }
            eingaben.Add(new EINGABE { type = INPUT_KEYBOARD, u = new VEREINT { k = new TASTE { wScan = c, dwFlags = KEYEVENTF_UNICODE } } });
            eingaben.Add(new EINGABE { type = INPUT_KEYBOARD, u = new VEREINT { k = new TASTE { wScan = c, dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP } } });
        }
        // in kleinen Stücken, damit langsame Programme nichts verschlucken
        for (var i = 0; i < eingaben.Count; i += 40)
        {
            var stueck = eingaben.Skip(i).Take(40).ToArray();
            SendInput((uint)stueck.Length, stueck, Marshal.SizeOf<EINGABE>());
            Thread.Sleep(8);
        }
    }

    /// <summary>Tippt in das zuletzt benutzte fremde Fenster (holt es vorher nach vorne).</summary>
    public static bool TippenInZiel(string text)
    {
        var h = Ziel();
        if (h == IntPtr.Zero) return false;
        if (GetForegroundWindow() != h)
        {
            NachVorne(h);
            Thread.Sleep(150);
        }
        Tippen(text);
        return true;
    }

    public static void Tasten(byte halten, byte taste)
    {
        keybd_event(halten, 0, 0, UIntPtr.Zero);
        keybd_event(taste, 0, 0, UIntPtr.Zero);
        keybd_event(taste, 0, 2, UIntPtr.Zero);
        keybd_event(halten, 0, 2, UIntPtr.Zero);
    }
}
