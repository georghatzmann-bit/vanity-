// VELOX.exe --maintenance <clean|doctor|score|update>[,...]: one scheduled maintenance run (the Windows scheduled task
// "\VELOX\Wartung-<item>" starts this). No window, no UAC prompt, no elevation - it runs with the token the task gave it
// (the desktop user, RunLevel LeastPrivilege). It starts Velox.ps1 -Maintenance hidden, waits for the result line
// "VELOX_MAINT {json}" and shows it as a Windows notification (a NotifyIcon balloon, which Windows 10/11 turn into a toast).
// What needs administrator rights is skipped by the backend and reported as "nur beim Öffnen von VELOX".
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Velox.Native;

namespace Velox.Host
{
    internal static class MaintenanceRun
    {
        private static readonly string[] Items = { "clean", "doctor", "score", "update" };
        private const int MaxMinutes = 30;

        /// <summary>The list after --maintenance, only known items, or null.</summary>
        public static string ParseItems(string raw)
        {
            if (string.IsNullOrEmpty(raw)) return null;
            var ok = new List<string>();
            foreach (string part in raw.Split(','))
            {
                string p = part.Trim().ToLowerInvariant();
                if (Array.IndexOf(Items, p) < 0) return null;
                if (!ok.Contains(p)) ok.Add(p);
            }
            return ok.Count == 0 ? null : string.Join(",", ok.ToArray());
        }

        public static int Run(string rawItems)
        {
            var log = Program.Log;
            string items = ParseItems(rawItems);
            if (items == null) { log.Warn("Wartung: unbekannter Punkt \"" + rawItems + "\" - nichts getan."); return 2; }
            log.Info("Wartung (geplant): " + items + " (Admin: " + Util.IsElevated() + ")");
            string ps = Backend.PowerShellPath();
            string script = Path.Combine(Program.AppDir, "Velox.ps1");
            if (!File.Exists(ps) || !File.Exists(script)) { log.Error("Wartung: PowerShell oder Velox.ps1 fehlt."); return 2; }
            var psi = new ProcessStartInfo(ps, "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File " + Util.QuoteArg(script) + " -Maintenance " + items)
            {
                UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden,
                RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true,
                StandardOutputEncoding = Backend.ConsoleEncoding(), StandardErrorEncoding = Backend.ConsoleEncoding(),
                WorkingDirectory = Program.AppDir
            };
            try { psi.EnvironmentVariables.Remove("PSModulePath"); } catch (Exception) { }
            try { psi.EnvironmentVariables.Remove("VELOX_DATA_DIR"); } catch (Exception) { }
            string result = null;
            var errors = new StringBuilder();
            JobObject job = new JobObject(log);
            try
            {
                using (var p = new Process { StartInfo = psi })
                {
                    p.OutputDataReceived += delegate (object s, DataReceivedEventArgs e)
                    {
                        if (e.Data == null) return;
                        string t = e.Data.Trim();
                        if (t.StartsWith("VELOX_MAINT ", StringComparison.Ordinal)) result = t.Substring(12);
                        else if (t.StartsWith("VELOX_ERROR ", StringComparison.Ordinal)) errors.Append(t.Substring(12)).Append(' ');
                        log.Write("maintenance", t);
                    };
                    p.ErrorDataReceived += delegate (object s, DataReceivedEventArgs e) { if (e.Data != null) log.Write("maintenance-err", e.Data); };
                    if (!p.Start()) { log.Error("Wartung: PowerShell ließ sich nicht starten."); return 2; }
                    job.Assign(p, log);
                    try { p.StandardInput.Close(); } catch (Exception) { }
                    p.BeginOutputReadLine();
                    p.BeginErrorReadLine();
                    if (!p.WaitForExit(MaxMinutes * 60 * 1000))
                    {
                        log.Warn("Wartung: nach " + MaxMinutes + " Minuten beendet.");
                        job.Terminate();
                        try { p.Kill(); } catch (Exception) { }
                        return 3;
                    }
                    p.WaitForExit();   // flushes the async readers
                }
            }
            catch (Exception ex) { log.Error("Wartung: " + ex.Message); return 2; }
            finally { job.Dispose(); }

            if (result == null)
            {
                log.Warn("Wartung ohne Ergebnis. " + errors);
                return 1;
            }
            Dictionary<string, object> d = null;
            try { d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(result); } catch (Exception ex) { log.Warn("Wartung: Ergebnis nicht lesbar: " + ex.Message); }
            if (d == null) return 1;
            bool notify = d.ContainsKey("notify") && d["notify"] is bool && (bool)d["notify"];
            bool okRun = !d.ContainsKey("ok") || !(d["ok"] is bool) || (bool)d["ok"];
            string title = d.ContainsKey("title") ? Convert.ToString(d["title"]) : "VELOX-Wartung";
            string text = d.ContainsKey("text") ? Convert.ToString(d["text"]).Replace("\r", "").Replace("\n", " · ") : "";
            log.Info("Wartung fertig: " + title + " - " + text);
            if (notify) ShowBalloon(title, text, okRun ? ToolTipIcon.Info : ToolTipIcon.Warning);
            return okRun ? 0 : 1;
        }

        /// <summary>A short-lived tray icon that shows the balloon (Windows shows it as a notification), then disappears.</summary>
        private static void ShowBalloon(string title, string text, ToolTipIcon kind)
        {
            try
            {
                Application.EnableVisualStyles();
                using (var icon = new NotifyIcon())
                using (var timer = new System.Windows.Forms.Timer { Interval = 11000 })
                {
                    try { icon.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch (Exception) { }
                    icon.Text = "VELOX";
                    icon.Visible = true;
                    var ctx = new ApplicationContext();
                    icon.BalloonTipClicked += delegate
                    {
                        try { Process.Start(new ProcessStartInfo(Application.ExecutablePath) { UseShellExecute = true, WorkingDirectory = Program.AppDir }); } catch (Exception) { }
                        ctx.ExitThread();
                    };
                    icon.BalloonTipClosed += delegate { timer.Interval = 800; timer.Start(); };
                    timer.Tick += delegate { timer.Stop(); ctx.ExitThread(); };
                    timer.Start();
                    icon.ShowBalloonTip(9000, TrayController.Cut(title, 60), TrayController.Cut(text, 250), kind);
                    Application.Run(ctx);
                    icon.Visible = false;
                }
            }
            catch (Exception ex) { Program.Log.Warn("Wartung: Hinweis nicht angezeigt: " + ex.Message); }
        }
    }
}
