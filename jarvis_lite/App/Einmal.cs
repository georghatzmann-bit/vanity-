using System.Threading;
using System.Windows;

namespace JarvisLite.App;

/// <summary>Startet Georg Jarvis Lite ein zweites Mal, kommt einfach das laufende Fenster nach vorne.</summary>
public static class Einmal
{
    const string Name = @"Local\JarvisLiteZeigen";

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int processId);

    public static void AnderesFensterZeigen()
    {
        try
        {
            using var signal = EventWaitHandle.OpenExisting(Name);
            AllowSetForegroundWindow(-1); // das laufende Jarvis darf sein Fenster nach vorne holen
            signal.Set();
        }
        catch (WaitHandleCannotBeOpenedException) { }
    }

    public static void Lauschen(Window fenster, Action zeigen)
    {
        var signal = new EventWaitHandle(false, EventResetMode.AutoReset, Name);
        var faden = new Thread(() =>
        {
            while (signal.WaitOne()) fenster.Dispatcher.BeginInvoke(zeigen);
        }) { IsBackground = true, Name = "jarvis-lite-einmal" };
        faden.Start();
    }
}
