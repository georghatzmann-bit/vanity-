using System.Windows;
using Forms = System.Windows.Forms;

namespace JarvisLite.App;

/// <summary>Das Symbol unten rechts im Infobereich: Jarvis läuft weiter, wenn das Fenster zu ist.</summary>
public sealed class Tray : IDisposable
{
    readonly Forms.NotifyIcon _symbol;
    readonly Forms.ToolStripMenuItem _zuhoeren;

    public Tray(Action oeffnen, Action jetztZuhoeren, Action<bool> immerZuhoeren, Func<bool> hoertZu, Action beenden)
    {
        _symbol = new Forms.NotifyIcon
        {
            Text = "Jarvis Lite",
            Icon = Symbol(),
            Visible = true,
        };
        var menue = new Forms.ContextMenuStrip();
        menue.Items.Add("Jarvis öffnen", null, (_, _) => oeffnen());
        menue.Items.Add("Jetzt zuhören (Strg + Alt + J)", null, (_, _) => jetztZuhoeren());
        _zuhoeren = new Forms.ToolStripMenuItem("Immer zuhören („Jarvis“)") { CheckOnClick = true };
        _zuhoeren.Click += (_, _) => immerZuhoeren(_zuhoeren.Checked);
        menue.Items.Add(_zuhoeren);
        menue.Items.Add(new Forms.ToolStripSeparator());
        menue.Items.Add("Beenden", null, (_, _) => beenden());
        menue.Opening += (_, _) => _zuhoeren.Checked = hoertZu();
        _symbol.ContextMenuStrip = menue;
        _symbol.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) oeffnen(); };
    }

    static System.Drawing.Icon Symbol()
    {
        try
        {
            var strom = Application.GetResourceStream(new Uri("pack://application:,,,/Symbol.ico"))?.Stream;
            if (strom is not null) return new System.Drawing.Icon(strom);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Tray-Symbol", ex);
        }
        return System.Drawing.SystemIcons.Application;
    }

    public void Hinweis(string titel, string text)
    {
        try { _symbol.ShowBalloonTip(4000, titel, text, Forms.ToolTipIcon.None); }
        catch (Exception) { }
    }

    public void Dispose()
    {
        _symbol.Visible = false;
        _symbol.Dispose();
    }
}
