// The tray symbol (taskleisten-symbol / Infobereich) of VELOX.exe: WinForms NotifyIcon + a dark context menu with quick
// actions. Only visible while settings.json "minimizeToTray" is true (off by default; read live, the app writes it).
// The actions talk to the running local backend through LocalApi (the token never leaves this process).
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Threading;
using System.Windows.Forms;
using Velox.Native;

namespace Velox.Host
{
    /// <summary>Dark colours for the context menu, from the brand tokens.</summary>
    internal sealed class TrayColors : ProfessionalColorTable
    {
        public override Color ToolStripDropDownBackground { get { return Brand.S1; } }
        public override Color MenuBorder { get { return Brand.Line; } }
        public override Color MenuItemBorder { get { return Brand.Line2; } }
        public override Color MenuItemSelected { get { return Brand.S3; } }
        public override Color MenuItemSelectedGradientBegin { get { return Brand.S3; } }
        public override Color MenuItemSelectedGradientEnd { get { return Brand.S3; } }
        public override Color ImageMarginGradientBegin { get { return Brand.S1; } }
        public override Color ImageMarginGradientMiddle { get { return Brand.S1; } }
        public override Color ImageMarginGradientEnd { get { return Brand.S1; } }
        public override Color SeparatorDark { get { return Brand.Line; } }
        public override Color SeparatorLight { get { return Brand.Line; } }
    }

    internal sealed class TrayController : IDisposable
    {
        private readonly Log _log;
        private readonly bool _test;
        private readonly Func<Backend> _backend;
        private readonly Action _open;
        private readonly Action _quit;
        private readonly Action _onDisabled;   // the setting went off while the window sat in the tray: bring it back
        private readonly Control _ui;          // marshals to the UI thread
        private readonly NotifyIcon _icon;
        private readonly ContextMenuStrip _menu;
        private readonly ToolStripMenuItem _gameMode;
        private readonly System.Windows.Forms.Timer _poll = new System.Windows.Forms.Timer { Interval = 4000 };
        private bool _busy;
        private bool _hintShown;
        private bool _disposed;

        public TrayController(Control ui, Func<Backend> backend, bool test, Action open, Action quit, Action onDisabled)
        {
            _ui = ui; _backend = backend; _test = test; _open = open; _quit = quit; _onDisabled = onDisabled; _log = Program.Log;
            _menu = new ContextMenuStrip { Renderer = new ToolStripProfessionalRenderer(new TrayColors()), ShowImageMargin = false, BackColor = Brand.S1, ForeColor = Brand.Text, Font = SystemFonts.MenuFont };
            var openItem = Item("VELOX öffnen", delegate { _open(); });
            openItem.Font = new Font(openItem.Font, FontStyle.Bold);
            _gameMode = Item("Spielmodus: …", delegate { ShowGameMode(); });
            _menu.Items.Add(openItem);
            _menu.Items.Add(new ToolStripSeparator());
            _menu.Items.Add(_gameMode);
            _menu.Items.Add(Item("PC-Score prüfen", delegate { QuickAction("score"); }));
            _menu.Items.Add(Item("Reinigung (schnell)", delegate { QuickAction("clean"); }));
            _menu.Items.Add(new ToolStripSeparator());
            _menu.Items.Add(Item("Beenden", delegate { _quit(); }));
            _menu.Opening += delegate { RefreshGameMode(); };

            _icon = new NotifyIcon { Text = _test ? "VELOX – Testmodus" : "VELOX", ContextMenuStrip = _menu, Visible = false };
            try { _icon.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch (Exception) { }
            _icon.MouseClick += delegate (object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) _open(); };
            _icon.BalloonTipClicked += delegate { _open(); };
            _poll.Tick += delegate { Sync(); };
            _poll.Start();
        }

        private ToolStripMenuItem Item(string text, EventHandler click)
        {
            var it = new ToolStripMenuItem(text) { ForeColor = Brand.Text, BackColor = Brand.S1 };
            it.Click += click;
            return it;
        }

        /// <summary>The setting right now (settings.json is the app's, read only here).</summary>
        public bool Enabled { get { return UserSettings.MinimizeToTray(Program.DataDir, null); } }

        /// <summary>Shows or hides the symbol to match the setting (also called every few seconds: the app can change it).</summary>
        public void Sync()
        {
            if (_disposed) return;
            bool want = Enabled;
            try { if (_icon.Visible != want) _icon.Visible = want; } catch (Exception) { }
            if (!want && _onDisabled != null) _onDisabled();
        }

        public bool Visible { get { return _icon.Visible; } }

        /// <summary>First time the window goes to the tray in this run: say where VELOX went.</summary>
        public void HintOnce()
        {
            if (_hintShown) return;
            _hintShown = true;
            Balloon("VELOX läuft weiter", "Du findest es unten rechts neben der Uhr. Rechtsklick auf das Symbol: Schnellzugriff und „Beenden“.", ToolTipIcon.Info);
        }

        public void Balloon(string title, string text, ToolTipIcon kind)
        {
            if (_disposed) return;
            UI(delegate
            {
                try
                {
                    if (!_icon.Visible) _icon.Visible = true;
                    _icon.ShowBalloonTip(9000, Cut(title, 60), Cut(text, 250), kind);
                }
                catch (Exception ex) { _log.Warn("Hinweis: " + ex.Message); }
            });
        }

        internal static string Cut(string s, int max) { s = s ?? ""; return s.Length <= max ? s : s.Substring(0, max - 1) + "…"; }

        private void UI(Action a)
        {
            try { if (_ui.IsDisposed) return; if (_ui.InvokeRequired) _ui.BeginInvoke(a); else a(); } catch (Exception) { }
        }

        private LocalApi Api() { return new LocalApi(_backend(), _log); }

        private void RefreshGameMode()
        {
            var api = Api();
            if (!api.Ready) { _gameMode.Text = "Spielmodus: VELOX startet noch …"; return; }
            _gameMode.Text = "Spielmodus: …";
            ThreadPool.QueueUserWorkItem(delegate { string t = api.GameModeText(); UI(delegate { _gameMode.Text = t; }); });
        }

        private void ShowGameMode()
        {
            var api = Api();
            ThreadPool.QueueUserWorkItem(delegate
            {
                string t = api.Ready ? api.GameModeText() : "VELOX startet noch – gleich noch einmal versuchen.";
                Balloon("Spielmodus", t.Replace("Spielmodus: ", ""), ToolTipIcon.Info);
            });
        }

        /// <summary>score = PC-Score prüfen, clean = Reinigung (schnell). One at a time; the result comes back as a balloon.</summary>
        private void QuickAction(string what)
        {
            var api = Api();
            if (!api.Ready) { Balloon("VELOX", "VELOX startet noch – gleich noch einmal versuchen.", ToolTipIcon.Warning); return; }
            if (_busy) { Balloon("VELOX", "Eine Schnellaktion läuft noch.", ToolTipIcon.Info); return; }
            _busy = true;
            Balloon("VELOX", what == "score" ? "Der PC-Score wird berechnet …" : "Die Reinigung läuft – das dauert einen Moment.", ToolTipIcon.Info);
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    bool busy;
                    Dictionary<string, object> job = what == "score"
                        ? api.RunJob("score-check", "{}", 300, out busy)
                        : api.RunJob("maintenance-run", "{\"items\":[\"clean\"],\"source\":\"tray\"}", 1800, out busy);
                    if (busy) { Balloon("VELOX arbeitet gerade", "Versuch es gleich noch einmal, wenn die laufende Aufgabe fertig ist.", ToolTipIcon.Warning); return; }
                    if (job == null) { Balloon("VELOX", "Das hat nicht geklappt – öffne VELOX für Details.", ToolTipIcon.Warning); return; }
                    if (LocalApi.Str(job, "status") != "done") { Balloon("VELOX", Cut(LocalApi.Str(job, "error"), 200).Length > 0 ? Cut(LocalApi.Str(job, "error"), 200) : "Abgebrochen.", ToolTipIcon.Warning); return; }
                    object result = LocalApi.Get(job, "result");
                    if (what == "score")
                    {
                        object p = LocalApi.Get(result, "point");
                        string sc = LocalApi.Str(p, "score");
                        string delta = LocalApi.Str(p, "delta");
                        string t = sc.Length == 0 ? "Noch zu wenig gemessen für einen Score." : "PC-Score: " + sc + " von 100";
                        int d;
                        if (sc.Length > 0 && int.TryParse(delta, out d) && d != 0) t += " (" + (d > 0 ? "+" : "−") + Math.Abs(d) + ")";
                        Balloon("PC-Score", t, ToolTipIcon.Info);
                    }
                    else Balloon(LocalApi.Str(result, "title"), LocalApi.Str(result, "text").Replace("\n", " · "), LocalApi.Str(result, "ok") == "False" ? ToolTipIcon.Warning : ToolTipIcon.Info);
                }
                catch (Exception ex) { _log.Warn("Schnellaktion: " + ex.Message); }
                finally { _busy = false; }
            });
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            try { _poll.Stop(); _poll.Dispose(); } catch (Exception) { }
            try { _icon.Visible = false; _icon.Dispose(); } catch (Exception) { }
            try { _menu.Dispose(); } catch (Exception) { }
        }
    }
}
