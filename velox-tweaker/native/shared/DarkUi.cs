// Native (WinForms/GDI+) pieces in the VELOX design system, for the places where no web view is
// available: dialogs before WebView2 starts, the WebView2-runtime prompt, the fallback installer.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Windows.Forms;

namespace Velox.Native
{
    internal static class Brand
    {
        // brand/themes.css, theme "Zitrus" (Nacht): Tinte + Knochen, one citrus accent, no gradients, no glow, no shadows
        public static readonly Color Bg = Color.FromArgb(0x09, 0x12, 0x0F);       // --vx-ink
        public static readonly Color S1 = Color.FromArgb(0x0E, 0x1A, 0x16);       // --vx-ink-2
        public static readonly Color S2 = Color.FromArgb(0x14, 0x23, 0x1E);       // --vx-ink-3
        public static readonly Color S3 = Color.FromArgb(0x1B, 0x2E, 0x28);       // --vx-ink-4
        public static readonly Color Line = Color.FromArgb(0x22, 0x37, 0x30);     // --vx-line
        public static readonly Color Line2 = Color.FromArgb(0x5C, 0x7A, 0x6B);    // --vx-line-2 (input border, 3:1)
        public static readonly Color Text = Color.FromArgb(0xEA, 0xF2, 0xED);     // --vx-bone
        public static readonly Color Muted = Color.FromArgb(0xA3, 0xB8, 0xAE);    // --vx-ash
        public static readonly Color Faint = Color.FromArgb(0x7C, 0x94, 0x88);    // --vx-ash-2
        public static readonly Color Accent = Color.FromArgb(0xD6, 0xF2, 0x3E);   // --vx-signal (Zitrus)
        public static readonly Color AccentHi = Color.FromArgb(0xE4, 0xFF, 0x65); // --vx-signal-hi
        public static readonly Color OnAccent = Color.FromArgb(0x0A, 0x13, 0x0B); // --vx-on-signal (ink on citrus, 15:1)
        public static readonly Color Ok = Color.FromArgb(0x4D, 0xDB, 0x9A);       // --vx-safe
        public static readonly Color Err = Color.FromArgb(0xFF, 0x74, 0x68);      // --vx-risk
        /// <summary>#09120F as COLORREF (0x00BBGGRR) for DWMWA_CAPTION_COLOR.</summary>
        public const int CaptionBgr = 0x000F1209;
        /// <summary>#223730 as COLORREF for DWMWA_BORDER_COLOR (the borderless setup window's hairline).</summary>
        public const int LineBgr = 0x00303722;

        public static Font UiFont(float px, FontStyle style)
        {
            // px = device pixels (callers already multiply by the DPI factor). GraphicsUnit.Pixel, not Point:
            // in a per-monitor DPI-aware process a point size is converted with the system DPI once more,
            // which made every text 1.5x too big on a 150 % screen and clipped it in the fixed layouts.
            try { return new Font("Segoe UI", px, style, GraphicsUnit.Pixel); }
            catch (Exception) { return new Font(FontFamily.GenericSansSerif, px, style, GraphicsUnit.Pixel); }
        }

        public static GraphicsPath Rounded(RectangleF r, float radius)
        {
            var p = new GraphicsPath();
            float d = Math.Min(radius * 2, Math.Min(r.Width, r.Height));
            if (d <= 0.5f) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        // brand/mark.svg ("Schnitt"; viewBox 4 0 58 62): the V and its cut-off tip, one step ahead
        private static readonly PointF[] MarkV = { new PointF(10, 14), new PointF(30, 56), new PointF(45.55f, 26.1f), new PointF(30.55f, 26.1f), new PointF(30.66f, 25.89f), new PointF(25, 14) };
        private static readonly PointF[] MarkTip = { new PointF(47.73f, 21.9f), new PointF(56, 6), new PointF(41, 6), new PointF(32.73f, 21.9f) };

        /// <summary>
        /// The VELOX mark (brand/mark.svg) centred in a box, in citrus. <paramref name="shift"/> moves the tip
        /// away from its place (lower left, in mark units; 0 = the canonical pose).
        /// </summary>
        public static void DrawLogo(Graphics g, RectangleF box, float shift)
        {
            var state = g.Save();
            try
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                float s = Math.Min(box.Width / 58f, box.Height / 62f);
                g.TranslateTransform(box.X + (box.Width - 58f * s) / 2, box.Y + (box.Height - 62f * s) / 2);
                g.ScaleTransform(s, s);
                g.TranslateTransform(-4f, 0);
                using (var br = new SolidBrush(Accent)) g.FillPolygon(br, MarkV);
                g.TranslateTransform(-shift, shift);
                using (var br = new SolidBrush(Accent)) g.FillPolygon(br, MarkTip);
            }
            finally { g.Restore(state); }
        }

        /// <summary>
        /// The kit's loader (brand/intro.css .vx-hair): a 2 px line, its track at 28 % citrus. pct &lt; 0 = indeterminate
        /// (a segment slides along every 1.5 s, <paramref name="seconds"/> = a running clock); 0..100 = the finished
        /// part in citrus.
        /// </summary>
        public static void DrawLoader(Graphics g, RectangleF r, float k, double seconds, double pct)
        {
            var mode = g.SmoothingMode;
            g.SmoothingMode = SmoothingMode.None;
            float thick = Math.Max(1, (float)Math.Round(2 * k));
            float y = (float)Math.Round(r.Y), x0 = (float)Math.Round(r.X), w = (float)Math.Round(r.Width);
            using (var track = new SolidBrush(Color.FromArgb(71, Accent))) g.FillRectangle(track, x0, y, w, thick);
            if (pct < 0)
            {
                double u = (seconds % 1.5) / 1.5;
                double a = u < 0.5 ? 2 * u * u : 1 - Math.Pow(-2 * u + 2, 2) / 2;     // ease in-out across the track
                float segW = w * 0.34f, sx = x0 + (float)((w + segW) * a) - segW;
                float l = Math.Max(x0, sx), rgt = Math.Min(x0 + w, sx + segW);
                if (rgt - l >= 1) using (var b = new SolidBrush(Accent)) g.FillRectangle(b, l, y, rgt - l, thick);
            }
            else
            {
                float fw = (float)Math.Round(w * Math.Max(0, Math.Min(100, pct)) / 100.0);
                if (fw >= 1) using (var b = new SolidBrush(Accent)) g.FillRectangle(b, x0, y, fw, thick);
            }
            g.SmoothingMode = mode;
        }

        /// <summary>The app icon (brand/app-icon.svg): the citrus mark on a Tinte tile, corner radius 15/64.</summary>
        public static void DrawAppIcon(Graphics g, RectangleF box)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float k = box.Width / 64f;
            using (var p = Rounded(new RectangleF(box.X, box.Y, box.Width, box.Height), 15f * k))
            using (var br = new SolidBrush(Bg)) g.FillPath(br, p);
            var state = g.Save();
            try
            {
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.TranslateTransform(box.X + 1.64f * k, box.Y + 3.48f * k);
                g.ScaleTransform(0.92f * k, 0.92f * k);
                using (var br = new SolidBrush(Accent)) { g.FillPolygon(br, MarkV); g.FillPolygon(br, MarkTip); }
            }
            finally { g.Restore(state); }
        }
    }

    /// <summary>Flat button: "primary" = citrus with ink text, otherwise a hairline button (brand/tokens.css).</summary>
    internal sealed class FlatButton : Control
    {
        private bool _hover, _down;
        public bool Primary { get; set; }
        public bool Danger { get; set; }
        public float UiScale { get; set; }

        public FlatButton()
        {
            UiScale = 1f;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            Cursor = Cursors.Hand;
            BackColor = Brand.S1;
            ForeColor = Brand.Text;
            TabStop = true;
        }

        protected override void OnMouseEnter(EventArgs e) { _hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; _down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { _down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { _down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }

        protected override bool IsInputKey(Keys keyData) { return keyData == Keys.Enter || keyData == Keys.Space || base.IsInputKey(keyData); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space) { OnClick(EventArgs.Empty); e.Handled = true; }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            using (var bg = new SolidBrush(Parent != null ? Parent.BackColor : Brand.Bg)) g.FillRectangle(bg, ClientRectangle);
            var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            if (_down) r.Inflate(-1, -1);
            float radius = 8 * UiScale;
            using (var path = Brand.Rounded(r, radius))
            {
                if (Primary)
                {
                    using (var br = new SolidBrush(_hover && Enabled ? Brand.AccentHi : Brand.Accent)) g.FillPath(br, path);
                }
                else if (Danger)
                {
                    using (var br = new SolidBrush(Color.FromArgb(_hover ? 46 : 26, Brand.Err))) g.FillPath(br, path);
                    using (var pen = new Pen(Color.FromArgb(_hover ? 200 : 140, Brand.Err), 1f)) g.DrawPath(pen, path);
                }
                else
                {
                    if (_hover && Enabled) using (var br = new SolidBrush(Brand.S3)) g.FillPath(br, path);
                    using (var pen = new Pen(Brand.Line2, 1f)) g.DrawPath(pen, path);
                }
                if (Focused && ShowFocusCues)
                {
                    var fr = r; fr.Inflate(1.5f * UiScale, 1.5f * UiScale);
                    using (var fp = Brand.Rounded(fr, radius + 1.5f * UiScale))
                    using (var pen = new Pen(Brand.Accent, 2f * UiScale)) g.DrawPath(pen, fp);
                }
            }
            Color fg = Primary ? Brand.OnAccent : (Danger ? Brand.Err : Brand.Text);
            if (!Enabled) fg = Color.FromArgb(120, fg);
            TextRenderer.DrawText(g, Text, Font, Rectangle.Round(r), fg, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis);
        }
    }

    /// <summary>
    /// A dark, borderless-looking message dialog with the VELOX logo, a title, a message, an optional
    /// monospace detail box and up to three buttons. Returns the index of the clicked button (-1 = closed).
    /// </summary>
    internal sealed class DarkDialog : Form
    {
        private int _result = -1;
        private readonly float _k;

        private DarkDialog(string title, string message, string detail, string[] buttons, int primary, bool danger)
        {
            int dpi = Win.DpiForPoint(Cursor.Position.X, Cursor.Position.Y);
            _k = dpi / 96f;
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowInTaskbar = true;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Brand.Bg;
            ForeColor = Brand.Text;
            Text = "VELOX";
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch (Exception) { }
            Font = Brand.UiFont(14 * _k, FontStyle.Regular);

            int pad = S(24), width = S(460);
            int x = pad + S(56) + S(16);
            int textW = width - x - pad;
            int y = pad;

            var titleLbl = new Label { Text = title, AutoSize = false, ForeColor = Brand.Text, BackColor = Color.Transparent, Font = Brand.UiFont(20 * _k, FontStyle.Bold) };
            Size ts = TextRenderer.MeasureText(title, titleLbl.Font, new Size(textW, int.MaxValue), TextFormatFlags.WordBreak);
            titleLbl.SetBounds(x, y, textW, ts.Height + S(2));
            Controls.Add(titleLbl);
            y += titleLbl.Height + S(8);

            var msgLbl = new Label { Text = message, AutoSize = false, ForeColor = Brand.Muted, BackColor = Color.Transparent, Font = Font };
            Size ms = TextRenderer.MeasureText(message, msgLbl.Font, new Size(textW, int.MaxValue), TextFormatFlags.WordBreak);
            msgLbl.SetBounds(x, y, textW, ms.Height + S(4));
            Controls.Add(msgLbl);
            y += msgLbl.Height + S(12);

            if (!string.IsNullOrEmpty(detail))
            {
                var box = new TextBox
                {
                    Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, WordWrap = true,
                    BorderStyle = BorderStyle.None, BackColor = Brand.S1, ForeColor = Brand.Muted,
                    Text = detail.Replace("\r\n", "\n").Replace("\n", "\r\n")
                };
                try { box.Font = new Font("Consolas", 12f * _k, FontStyle.Regular, GraphicsUnit.Pixel); } catch (Exception) { }   // pixels: points would be scaled twice
                box.SetBounds(pad, y, width - 2 * pad, S(140));
                Controls.Add(box);
                y += box.Height + S(16);
            }
            y = Math.Max(y, pad + S(56) + S(16));

            int bh = S(36), gap = S(8), bx = width - pad;
            var made = new List<FlatButton>();
            for (int i = buttons.Length - 1; i >= 0; i--)
            {
                int idx = i;
                var b = new FlatButton { Text = buttons[i], Primary = i == primary && !danger, Danger = i == primary && danger, UiScale = _k, Font = Brand.UiFont(14 * _k, FontStyle.Bold) };
                int bw = Math.Max(S(96), TextRenderer.MeasureText(buttons[i], b.Font).Width + S(32));
                bx -= bw;
                b.SetBounds(bx, y, bw, bh);
                bx -= gap;
                b.Click += (s, e) => { _result = idx; Close(); };
                Controls.Add(b);
                made.Add(b);
            }
            ClientSize = new Size(width, y + bh + pad);
            if (primary >= 0 && primary < buttons.Length)
            {
                FlatButton def = made[buttons.Length - 1 - primary];
                Shown += (s, e) => { try { def.Focus(); } catch (Exception) { } };
            }
            KeyPreview = true;
            KeyDown += (s, e) => { if (e.KeyCode == Keys.Escape) { _result = -1; Close(); } };
        }

        private int S(int v) { return (int)Math.Round(v * _k); }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Win.ApplyDarkFrame(Handle, true, Brand.CaptionBgr);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            int pad = S(24);
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Brand.DrawAppIcon(g, new RectangleF(pad, pad, S(56), S(56)));
        }

        public static int Show(IWin32Window owner, string title, string message, string detail, string[] buttons, int primary, bool danger)
        {
            try
            {
                using (var d = new DarkDialog(title, message, detail, buttons, primary, danger))
                {
                    if (owner != null) { d.StartPosition = FormStartPosition.CenterParent; d.ShowDialog(owner); }
                    else { d.TopMost = true; d.ShowDialog(); }
                    return d._result;
                }
            }
            catch (Exception)
            {
                // last resort: the plain system dialog
                try
                {
                    var r = MessageBox.Show(message + (string.IsNullOrEmpty(detail) ? "" : "\n\n" + detail), title, buttons.Length > 1 ? MessageBoxButtons.OKCancel : MessageBoxButtons.OK);
                    return r == DialogResult.OK ? Math.Max(0, primary) : -1;
                }
                catch (Exception) { return -1; }
            }
        }
    }
}
