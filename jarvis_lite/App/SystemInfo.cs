using System.IO;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;

namespace JarvisLite.App;

/// <summary>Werte vom PC, ohne Zusatzprogramme: Prozessor, Arbeitsspeicher, Festplatten, Akku, Laufzeit, IP.</summary>
public static class SystemInfo
{
    [StructLayout(LayoutKind.Sequential)]
    struct FILETIME { public uint Low, High; public ulong Wert => ((ulong)High << 32) | Low; }

    [StructLayout(LayoutKind.Sequential)]
    struct MEMORYSTATUSEX
    {
        public uint dwLength, dwMemoryLoad;
        public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct SYSTEM_POWER_STATUS
    {
        public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag;
        public int BatteryLifeTime, BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out FILETIME idle, out FILETIME kernel, out FILETIME user);
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX status);
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS status);

    static ulong _idle, _gesamt;
    static readonly object Sperre = new();

    /// <summary>Prozessor-Auslastung in Prozent seit dem letzten Aufruf (beim ersten Mal kurz gemessen).</summary>
    public static int Prozessor()
    {
        lock (Sperre)
        {
            if (_gesamt == 0)
            {
                Messen(out _idle, out _gesamt);
                Thread.Sleep(250);
            }
            Messen(out var idle, out var gesamt);
            var dIdle = idle - _idle;
            var dGesamt = gesamt - _gesamt;
            _idle = idle;
            _gesamt = gesamt;
            return dGesamt == 0 ? 0 : (int)Math.Round(100.0 * (dGesamt - dIdle) / dGesamt);
        }
    }

    static void Messen(out ulong idle, out ulong gesamt)
    {
        GetSystemTimes(out var i, out var k, out var u);
        idle = i.Wert;
        gesamt = k.Wert + u.Wert; // Kernel enthält Idle
    }

    /// <summary>(belegt in Prozent, gesamt in Bytes, frei in Bytes)</summary>
    public static (int Prozent, ulong Gesamt, ulong Frei) Arbeitsspeicher()
    {
        var s = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
        return GlobalMemoryStatusEx(ref s) ? ((int)s.dwMemoryLoad, s.ullTotalPhys, s.ullAvailPhys) : (0, 0, 0);
    }

    /// <summary>(da?, Prozent, lädt?, Minuten Rest oder -1)</summary>
    public static (bool Da, int Prozent, bool Laedt, int Minuten) Akku()
    {
        if (!GetSystemPowerStatus(out var s) || s.BatteryFlag == 128 || s.BatteryFlag == 255 || s.BatteryLifePercent == 255)
            return (false, 0, false, -1);
        return (true, s.BatteryLifePercent, s.ACLineStatus == 1, s.BatteryLifeTime > 0 ? s.BatteryLifeTime / 60 : -1);
    }

    public static List<DriveInfo> Laufwerke()
    {
        try
        {
            return DriveInfo.GetDrives().Where(d => d.DriveType == DriveType.Fixed && d.IsReady && d.TotalSize > 0).ToList();
        }
        catch (Exception)
        {
            return new();
        }
    }

    public static TimeSpan Laufzeit => TimeSpan.FromMilliseconds(Environment.TickCount64);

    /// <summary>Die IPv4-Adresse im Heimnetz, oder leer.</summary>
    public static string Ip()
    {
        try
        {
            foreach (var n in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (n.OperationalStatus != OperationalStatus.Up || n.NetworkInterfaceType is NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel) continue;
                if (n.Description.Contains("virtual", StringComparison.OrdinalIgnoreCase) || n.Description.Contains("vpn", StringComparison.OrdinalIgnoreCase)) continue;
                var props = n.GetIPProperties();
                if (props.GatewayAddresses.Count == 0) continue;
                var ip = props.UnicastAddresses.FirstOrDefault(a => a.Address.AddressFamily == AddressFamily.InterNetwork);
                if (ip is not null) return ip.Address.ToString();
            }
        }
        catch (Exception) { }
        return "";
    }

    public static bool Online()
    {
        try { return NetworkInterface.GetIsNetworkAvailable(); }
        catch (Exception) { return false; }
    }
}
