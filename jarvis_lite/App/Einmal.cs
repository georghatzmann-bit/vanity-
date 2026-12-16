using System.Threading;
using System.Windows;

namespace JarvisLite.App;

/// <summary>Startet Georg Jarvis Lite ein zweites Mal, kommt einfach das laufende Fenster nach vorne.</summary>
public static class Einmal
{
    const string Name = @"Local\JarvisLiteZeigen";

    public static void AnderesFensterZeigen()
    {
        try
        {
            using var signal = EventWaitHandle.OpenExisting(Name);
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
