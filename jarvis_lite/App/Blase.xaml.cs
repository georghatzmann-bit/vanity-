using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace JarvisLite.App;

/// <summary>Die Einblendung oben: erscheint beim Zuhören und mit der Antwort, verschwindet von selbst, lässt Klicks durch.</summary>
public partial class Blase : Window
{
    readonly DispatcherTimer _weg = new();

    public Blase()
    {
        InitializeComponent();
        _weg.Tick += (_, _) => { _weg.Stop(); Ausblenden(); };
        SourceInitialized += (_, _) =>
        {
            // nicht anklickbar, nicht in Alt+Tab, nimmt nie den Fokus
            var h = new WindowInteropHelper(this).Handle;
            SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x20 | 0x80 | 0x08000000);
        };
        SizeChanged += (_, _) => Platzieren();
    }

    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int wert);

    void Platzieren()
    {
        var bereich = SystemParameters.WorkArea;
        Left = bereich.Left + (bereich.Width - ActualWidth) / 2;
        Top = bereich.Top + 6;
    }

    /// <param name="zeichen">Symbol (Segoe Fluent Icons), etwa Mikrofon oder Häkchen.</param>
    /// <param name="sekunden">Wie lange sie bleibt, 0 = bis zur nächsten Meldung.</param>
    public void Zeigen(string oben, string unten, string zeichen = "\uE720", double sekunden = 4)
    {
        Oben.Text = oben;
        Unten.Text = unten;
        Unten.Visibility = unten.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        Zeichen.Text = zeichen;
        if (!IsVisible)
        {
            Opacity = 0;
            Show();
        }
        Platzieren();
        BeginAnimation(OpacityProperty, new DoubleAnimation(1, TimeSpan.FromMilliseconds(140)));
        _weg.Stop();
        if (sekunden > 0)
        {
            _weg.Interval = TimeSpan.FromSeconds(sekunden);
            _weg.Start();
        }
    }

    public void Pegel(double wert) => Ring.Opacity = 0.35 + Math.Min(0.65, wert * 1.2);

    public void Ausblenden()
    {
        if (!IsVisible) return;
        var aus = new DoubleAnimation(0, TimeSpan.FromMilliseconds(180));
        aus.Completed += (_, _) => { if (Opacity < 0.05) Hide(); };
        BeginAnimation(OpacityProperty, aus);
    }
}
