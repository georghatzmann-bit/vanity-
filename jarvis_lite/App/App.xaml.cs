using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Threading;

namespace JarvisLite.App;

public partial class App : Application
{
    Mutex? _einmal;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        DispatcherUnhandledException += (_, ev) =>
        {
            Protokoll.Fehler("Unerwarteter Fehler", ev.Exception);
            ev.Handled = true; // weiterlaufen statt abstürzen
        };
        AppDomain.CurrentDomain.UnhandledException += (_, ev) => Protokoll.Fehler("Absturz", ev.ExceptionObject as Exception);

        var args = e.Args;
        var test = Array.IndexOf(args, "--selbsttest");
        if (test >= 0)
        {
            var ordner = test + 1 < args.Length ? args[test + 1] : Path.Combine(Path.GetTempPath(), "JarvisLiteTest");
            Selbsttest.Starten(this, ordner);
            return;
        }

        // Nur einmal: ein zweiter Start holt das laufende Fenster nach vorne
        _einmal = new Mutex(true, @"Local\JarvisLiteEinmal", out var neu);
        if (!neu)
        {
            Einmal.AnderesFensterZeigen();
            Shutdown();
            return;
        }
        var fenster = new Hauptfenster(hintergrund: Array.IndexOf(args, "--hintergrund") >= 0);
        SessionEnding += (_, _) => fenster.SchliessenErlauben(); // Abmelden oder Herunterfahren: nicht im Infobereich festhalten
        MainWindow = fenster;
        fenster.Starten();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        try { _einmal?.ReleaseMutex(); } catch (ApplicationException) { }
        base.OnExit(e);
    }
}
