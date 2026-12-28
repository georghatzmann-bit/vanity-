// Das künstliche Spiel für die Proben unter Windows (test/windows.ps1). Es schreibt auf, womit es gestartet wurde, und spielt auf Wunsch Ärger nach.
// Dateien neben der EXE:  kaputt.txt = Startwege, auf denen es beim Laden ausgeht ("normal, sicher")    steht.txt = so viele Sekunden steht sein Fenster beim Laden
// Altes C#, damit es auch der Übersetzer kann, der in Windows steckt (csc.exe aus .NET 4).
using System;
using System.IO;
using System.Threading;
using System.Windows.Forms;

static class P
{
    static string hier = AppDomain.CurrentDomain.BaseDirectory;
    static void Ort(string o, bool menue)
    {
        var s = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Godot", "app_userdata", "ZWEITAKT- HEIMSHEIM"); Directory.CreateDirectory(s);
        File.WriteAllText(Path.Combine(s, "startbericht.json"), "{\"ort\":\"" + o + "\",\"menue\":" + (menue ? "true" : "false") + ",\"grafik\":\"probe\"}");
    }
    [STAThread]
    static int Main(string[] a)
    {
        string zeile = string.Join("|", a); File.WriteAllText(Path.Combine(hier, "gestartet.txt"), zeile); int s; if (a.Length > 0 && int.TryParse(a[0], out s)) { Thread.Sleep(1000 * s); return 0; }
        File.AppendAllText(Path.Combine(hier, "starts.txt"), zeile + "|" + Environment.GetEnvironmentVariable("VK_LOADER_LAYERS_DISABLE") + "\r\n"); Ort("laden", false);
        var k = Path.Combine(hier, "kaputt.txt"); if (File.Exists(k)) foreach (var w in File.ReadAllText(k).Split(',')) if (zeile.Contains("--weg=" + w.Trim())) return 5;
        var h = Path.Combine(hier, "steht.txt");
        if (File.Exists(h) && int.TryParse(File.ReadAllText(h).Trim(), out s))
        {
            var f = new Form { Text = "ZWEITAKT Testspiel", Width = 640, Height = 360, StartPosition = FormStartPosition.CenterScreen, BackColor = System.Drawing.Color.Black };
            f.Shown += delegate { Application.DoEvents(); Thread.Sleep(1000 * s); f.Close(); }; Application.Run(f);
        }
        Ort("menue", true); Thread.Sleep(8000); Ort("ende", true); return 0;
    }
}
