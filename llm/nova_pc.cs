// Nova LLM on the PC: runs the real calculator script in a window, with stand-ins for the
// TI-Nspire's screen, keyboard, touchpad, menu key and timer (ti_stub.lua and nova_sim.lua).
// The screen is drawn at the calculator's 318x212 pixels, then enlarged. Text uses Arial, which is
// close to the calculator's font but not the same. Speed is the PC's, far faster than the calculator.
// Uses the Lua 5.1-compatible LuaJIT DLL that comes with Garry's Mod.
// Build: csc /nologo /target:winexe /r:System.Drawing.dll /r:System.Windows.Forms.dll /out:nova_pc.exe nova_pc.cs
// Usage: nova_pc.exe [pack.lua]                      (default: nova_llm.lua in the folder above)
//        nova_pc.exe --selftest <pack.lua> <out folder>   (scripted run that saves screenshots)
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

static class Lua {
    const string DLL = "lua_shared.dll";
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern IntPtr luaL_newstate();
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void luaL_openlibs(IntPtr L);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_close(IntPtr L);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern int luaL_loadbuffer(IntPtr L, byte[] buf, UIntPtr sz, string name);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern int lua_pcall(IntPtr L, int nargs, int nresults, int errfunc);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern IntPtr lua_tolstring(IntPtr L, int idx, out UIntPtr len);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_settop(IntPtr L, int idx);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern int lua_type(IntPtr L, int idx);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_pushcclosure(IntPtr L, CFn fn, int n);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_setfield(IntPtr L, int idx, string k);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_getfield(IntPtr L, int idx, string k);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_pushlstring(IntPtr L, byte[] s, UIntPtr len);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern void lua_pushnumber(IntPtr L, double n);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] public static extern double lua_tonumber(IntPtr L, int idx);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int CFn(IntPtr L);
    public const int GLOBALS = -10002, TSTRING = 4;

    public static string Str(IntPtr L, int idx) {
        UIntPtr len; IntPtr p = lua_tolstring(L, idx, out len);
        if (p == IntPtr.Zero) return null;
        var b = new byte[(int)len]; Marshal.Copy(p, b, 0, b.Length);
        return Encoding.UTF8.GetString(b);
    }
    public static void Push(IntPtr L, string s) { var b = Encoding.UTF8.GetBytes(s); lua_pushlstring(L, b, (UIntPtr)b.Length); }
}

// the calculator screen, enlarged without smoothing so pixels stay sharp
class CalcScreen : Control {
    public readonly Bitmap Bmp = new Bitmap(318, 212);
    public readonly int Zoom;
    public CalcScreen(int zoom) {
        Zoom = zoom;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
        using (var g = Graphics.FromImage(Bmp)) g.Clear(Color.White);
    }
    protected override void OnPaint(PaintEventArgs e) {
        e.Graphics.InterpolationMode = InterpolationMode.NearestNeighbor;
        e.Graphics.PixelOffsetMode = PixelOffsetMode.Half;
        e.Graphics.DrawImage(Bmp, 0, 0, 318 * Zoom, 212 * Zoom);
    }
}

class NovaWindow : Form {
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool SetDllDirectory(string path);
    const string GMOD = @"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64";
    static readonly string Here = AppDomain.CurrentDomain.BaseDirectory;
    static readonly string Root = Path.GetFullPath(Path.Combine(Here, ".."));

    [STAThread]
    static int Main(string[] args) {
        try { SetProcessDPIAware(); } catch { }
        Application.EnableVisualStyles();
        string dll = Environment.GetEnvironmentVariable("NOVA_LUA_DLL_DIR") ?? GMOD;
        if (!File.Exists(Path.Combine(dll, "lua_shared.dll"))) {
            MessageBox.Show("Nova's PC window needs a Lua 5.1 engine. It looks for the one that comes with Garry's Mod in:\n\n" + dll +
                "\n\nIt isn't there. If Garry's Mod is installed somewhere else, set NOVA_LUA_DLL_DIR to the folder with lua_shared.dll.",
                "Nova LLM on PC", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        // lua_shared.dll may depend on DLLs in the game's main bin folder
        Environment.SetEnvironmentVariable("PATH", dll + ";" + Path.GetFullPath(Path.Combine(dll, @"..\..\..\bin\win64")) + ";" + Environment.GetEnvironmentVariable("PATH"));
        SetDllDirectory(dll);
        // --selftest <pack> <outdir> [--gray]: drives the window through a fixed script and saves screenshots
        if (args.Length >= 4 && args[3] == "--gray") Grayscale = true;
        if (args.Length >= 3 && args[0] == "--selftest") return SelfTest(args[1], args[2]);
        string pack = args.Length > 0 ? Path.GetFullPath(args[0]) : Path.Combine(Root, "nova_llm.lua");
        Application.Run(new NovaWindow(pack, ChooseZoom()));
        return 0;
    }

    static int ChooseZoom() {
        var wa = Screen.PrimaryScreen.WorkingArea;
        int z = Math.Min((wa.Width - 60) / 318, (wa.Height - 160) / 212);
        return Math.Max(2, Math.Min(4, z));
    }

    // ---- fonts: TI point sizes to screen pixels on the handheld (approximate) ----
    static readonly Dictionary<string, Font> fonts = new Dictionary<string, Font>();
    static readonly Graphics measureG = MakeMeasureG();
    static Graphics MakeMeasureG() {
        var g = Graphics.FromImage(new Bitmap(1, 1));
        g.TextRenderingHint = TextRenderingHint.AntiAlias;
        return g;
    }
    static readonly StringFormat fmt = MakeFormat();
    static StringFormat MakeFormat() {
        var f = (StringFormat)StringFormat.GenericTypographic.Clone();
        f.FormatFlags |= StringFormatFlags.MeasureTrailingSpaces | StringFormatFlags.NoWrap;
        return f;
    }
    static Font GetFont(string style, int size) {
        string key = style + size;
        Font f;
        if (!fonts.TryGetValue(key, out f)) {
            var st = FontStyle.Regular;
            if (style.Contains("b")) st |= FontStyle.Bold;
            if (style.Contains("i")) st |= FontStyle.Italic;
            float px = size == 7 ? 9f : size == 9 ? 11.5f : size == 10 ? 12.5f : size == 11 ? 13.5f : size == 12 ? 15f : size == 16 ? 19f : size * 1.2f;
            f = new Font("Arial", px, st, GraphicsUnit.Pixel);
            fonts[key] = f;
        }
        return f;
    }

    // ---- functions the Lua side calls ----
    static readonly List<string> printed = new List<string>();
    static int LPrint(IntPtr L) { printed.Add(Lua.Str(L, 1) ?? ""); return 0; }
    static int LRead(IntPtr L) { var b = File.ReadAllBytes(Lua.Str(L, 1)); Lua.lua_pushlstring(L, b, (UIntPtr)b.Length); return 1; }
    static int LMeasure(IntPtr L) {
        var f = GetFont(Lua.Str(L, 1), (int)Lua.lua_tonumber(L, 2));
        Lua.lua_pushnumber(L, Math.Ceiling(measureG.MeasureString(Lua.Str(L, 3) ?? "", f, PointF.Empty, fmt).Width));
        return 1;
    }
    static int LHeight(IntPtr L) {
        var f = GetFont(Lua.Str(L, 1), (int)Lua.lua_tonumber(L, 2));
        Lua.lua_pushnumber(L, Math.Ceiling(f.GetHeight(measureG)));
        return 1;
    }
    static readonly Lua.CFn printFn = LPrint, readFn = LRead, measureFn = LMeasure, heightFn = LHeight;   // kept alive for the native side

    // ---- one running copy of Nova ----
    IntPtr L = IntPtr.Zero;
    string pack, error;
    readonly CalcScreen screen;
    readonly MenuStrip menu = new MenuStrip();
    readonly StatusStrip statusBar = new StatusStrip();
    readonly ToolStripStatusLabel status = new ToolStripStatusLabel();
    readonly Timer timer = new Timer();

    NovaWindow(string packPath, int zoom) {
        screen = new CalcScreen(zoom);
        Text = "Nova LLM on PC";
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        KeyPreview = true;
        BackColor = Color.White;
        screen.Dock = DockStyle.Fill;
        Controls.Add(screen);
        menu.Dock = DockStyle.Top;
        Controls.Add(menu);
        MainMenuStrip = menu;
        status.Spring = true;
        status.TextAlign = ContentAlignment.MiddleLeft;
        status.Text = "Enter sends · Esc stops or clears · Up/Down scroll · Tab suggestions · click = touchpad · Ctrl+C copies the answer · no CAS on the PC, so math needs the calculator";
        statusBar.Items.Add(status);
        statusBar.SizingGrip = false;
        Controls.Add(statusBar);
        screen.BringToFront();
        screen.MouseDown += (s, e) => { if (e.Button == MouseButtons.Left) Send("click", e.X / screen.Zoom, e.Y / screen.Zoom); screen.Focus(); };
        KeyPress += OnKeyPress;
        timer.Interval = 10;
        timer.Tick += (s, e) => Send("tick");
        FormClosed += (s, e) => { timer.Stop(); CloseLua(L); };
        Start(packPath);
        ClientSize = new Size(318 * zoom, 212 * zoom + menu.Height + statusBar.Height);
    }

    static void CloseLua(IntPtr L) { if (L != IntPtr.Zero) Lua.lua_close(L); }

    // load ti_stub.lua, the pack and nova_sim.lua into a fresh Lua state
    // the Window menu's "Grayscale screen" option: the pack sees a grayscale calculator (like the
    // TI-Nspire Touchpad and Clickpad models) and switches to its black-and-white theme
    public static bool Grayscale = false;

    static IntPtr LoadNova(string packPath, out string err) {
        err = null;
        IntPtr L = Lua.luaL_newstate();
        Lua.luaL_openlibs(L);
        Lua.lua_pushcclosure(L, printFn, 0); Lua.lua_setfield(L, Lua.GLOBALS, "__print");
        Lua.lua_pushcclosure(L, readFn, 0); Lua.lua_setfield(L, Lua.GLOBALS, "__readfile");
        Lua.lua_pushcclosure(L, measureFn, 0); Lua.lua_setfield(L, Lua.GLOBALS, "__measure");
        Lua.lua_pushcclosure(L, heightFn, 0); Lua.lua_setfield(L, Lua.GLOBALS, "__fontheight");
        var files = new[] { Path.Combine(Here, "ti_stub.lua"), packPath, Path.Combine(Here, "nova_sim.lua") };
        foreach (var file in files) {
            byte[] src;
            try { src = File.ReadAllBytes(file); } catch (Exception e) { err = "Couldn't read " + file + ": " + e.Message; CloseLua(L); return IntPtr.Zero; }
            if (file == packPath) src = Encoding.UTF8.GetBytes(Encoding.UTF8.GetString(src) + "\n__SIM_HISTORY = function() return history end\n");
            else if (Grayscale && file.EndsWith("ti_stub.lua")) src = Encoding.UTF8.GetBytes(Encoding.UTF8.GetString(src) + "\nplatform.isColorDisplay = function() return false end\n");
            int st = Lua.luaL_loadbuffer(L, src, (UIntPtr)src.Length, "@" + Path.GetFileName(file));
            if (st == 0) st = Lua.lua_pcall(L, 0, 0, 0);
            if (st != 0) { err = "Lua error in " + Path.GetFileName(file) + ": " + Lua.Str(L, -1); CloseLua(L); return IntPtr.Zero; }
            Lua.lua_settop(L, 0);
        }
        return L;
    }

    // call a global Lua function with string/number arguments; returns its string result (or null)
    static string Call(IntPtr L, string fn, object[] args, out string err) {
        err = null;
        Lua.lua_settop(L, 0);
        Lua.lua_getfield(L, Lua.GLOBALS, fn);
        foreach (var a in args) {
            if (a is string) Lua.Push(L, (string)a); else Lua.lua_pushnumber(L, Convert.ToDouble(a));
        }
        int st = Lua.lua_pcall(L, args.Length, 1, 0);
        string r = Lua.lua_type(L, -1) == Lua.TSTRING ? Lua.Str(L, -1) : null;
        Lua.lua_settop(L, 0);
        if (st != 0) { err = r ?? "unknown Lua error"; return null; }
        return r;
    }

    void Start(string packPath) {
        timer.Stop();
        CloseLua(L);
        L = IntPtr.Zero;
        error = null;
        pack = packPath;
        string err;
        L = LoadNova(packPath, out err);
        if (L == IntPtr.Zero) { Fail(err); return; }
        BuildMenu();
        Text = "Nova LLM on PC: " + PackTitle(packPath) + (Grayscale ? " (grayscale screen)" : "");
        Send("start");
        timer.Start();
    }

    void Fail(string msg) {
        timer.Stop();
        if (error != null) return;
        error = msg;
        MessageBox.Show(this, msg, "Nova LLM on PC", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    void Send(string ev, params object[] more) {
        if (L == IntPtr.Zero || error != null) return;
        var args = new object[more.Length + 1];
        args[0] = ev;
        more.CopyTo(args, 1);
        string err, frame = Call(L, "SIM", args, out err);
        if (err != null) { Fail("Lua error: " + err); return; }
        if (frame != null) { Draw(screen.Bmp, frame); screen.Invalidate(); }
    }

    // Nova's own menus (the calculator's menu key), plus a Window menu for this PC program
    void BuildMenu() {
        menu.Items.Clear();
        string err, spec = Call(L, "SIM_MENU", new object[0], out err) ?? "";
        int mi = 0;
        foreach (var line in spec.Split('\n')) {
            if (line.Length == 0) continue;
            mi++;
            var parts = line.Split('\t');
            var top = new ToolStripMenuItem(parts[0]);
            for (int ii = 1; ii < parts.Length; ii++) {
                int a = mi, b = ii;
                top.DropDownItems.Add(parts[ii], null, (s, e) => Send("menu", a, b));
            }
            menu.Items.Add(top);
        }
        var win = new ToolStripMenuItem("Window");
        win.DropDownItems.Add("Standard pack (Tiny to Large)", null, (s, e) => Start(Path.Combine(Root, "nova_llm.lua")));
        win.DropDownItems.Add("Max pack (Tiny to XXL)", null, (s, e) => Start(Path.Combine(Root, "nova_llm_max.lua")));
        if (File.Exists(Path.Combine(Root, "nova_llm_lite.lua")))
            win.DropDownItems.Add("Lite pack (Tiny and Small)", null, (s, e) => Start(Path.Combine(Root, "nova_llm_lite.lua")));
        string jokeDir = Path.Combine(Root, "jokes");
        if (Directory.Exists(jokeDir)) {
            var jokes = new ToolStripMenuItem("Joke versions");
            foreach (var file in Directory.GetFiles(jokeDir, "nova_*.lua")) {
                string p = file;
                jokes.DropDownItems.Add(PackTitle(p), null, (s, e) => Start(p));
            }
            if (jokes.DropDownItems.Count > 0) win.DropDownItems.Add(jokes);
        }
        var gray = new ToolStripMenuItem("Grayscale screen (older models)") { Checked = Grayscale };
        gray.Click += (s, e) => { Grayscale = !Grayscale; Start(pack); };
        win.DropDownItems.Add(gray);
        win.DropDownItems.Add("Restart", null, (s, e) => Start(pack));
        win.DropDownItems.Add("Copy Nova's last answer  (Ctrl+C)", null, (s, e) => CopyLast());
        menu.Items.Add(win);
    }

    // "Standard pack (4 brains)", or a joke version's name from its persona block
    static string PackTitle(string packPath) {
        string name = Path.GetFileNameWithoutExtension(packPath);
        try {
            using (var r = new StreamReader(packPath)) {
                for (int i = 0; i < 400; i++) {
                    string line = r.ReadLine();
                    if (line == null) break;
                    var m = System.Text.RegularExpressions.Regex.Match(line, "^\\s*id = \"\\w+\", name = \"([^\"]+)\"");
                    if (m.Success) return m.Groups[1].Value;
                }
            }
        } catch (IOException) { }
        if (name.EndsWith("_max")) return "Max pack (6 brains)";
        if (name.EndsWith("_lite")) return "Lite pack (2 brains)";
        return "Standard pack (4 brains)";
    }

    void CopyLast() {
        string err, s = Call(L, "SIM_LAST", new object[0], out err);
        if (!string.IsNullOrEmpty(s)) Clipboard.SetText(s);
    }

    static string KeyName(Keys k) {
        switch (k) {
            case Keys.Enter: return "enterKey";
            case Keys.Back: case Keys.Delete: return "backspaceKey";
            case Keys.Escape: return "escapeKey";
            case Keys.Tab: return "tabKey";
            case Keys.Shift | Keys.Tab: return "backtabKey";
            case Keys.Up: return "arrowUp";
            case Keys.Down: return "arrowDown";
            case Keys.Left: return "arrowLeft";
            case Keys.Right: return "arrowRight";
        }
        return null;
    }

    protected override bool ProcessCmdKey(ref Message msg, Keys keyData) {
        string k = KeyName(keyData);
        if (k != null) { Send("key", k); return true; }
        if (keyData == (Keys.Control | Keys.V)) {
            string t = Clipboard.ContainsText() ? Clipboard.GetText() : "";
            foreach (char c in t.Replace("\r", "").Replace('\n', ' ').Replace('\t', ' ')) if (c >= ' ') Send("char", c.ToString());
            return true;
        }
        if (keyData == (Keys.Control | Keys.C)) { CopyLast(); return true; }
        return base.ProcessCmdKey(ref msg, keyData);
    }

    void OnKeyPress(object sender, KeyPressEventArgs e) {
        if (e.KeyChar >= ' ' && !char.IsSurrogate(e.KeyChar)) Send("char", e.KeyChar.ToString());
        e.Handled = true;
    }

    // draw one recorded frame
    static void Draw(Bitmap bmp, string log) {
        var ci = CultureInfo.InvariantCulture;
        using (var g = Graphics.FromImage(bmp)) {
            g.Clear(Color.White);
            g.TextRenderingHint = TextRenderingHint.AntiAlias;
            var color = Color.Black;
            var font = GetFont("r", 9);
            foreach (var raw in log.Split('\n')) {
                if (raw.Length < 1) continue;
                char op = raw[0];
                if (op == 'S') {
                    var parts = raw.Split(new[] { ' ' }, 4);
                    using (var br = new SolidBrush(color))
                        g.DrawString(parts.Length > 3 ? parts[3] : "", font, br, float.Parse(parts[1], ci), float.Parse(parts[2], ci), fmt);
                    continue;
                }
                var p = raw.Substring(1).Trim().Split(' ');
                if (op == 'F') { font = GetFont(p[0], int.Parse(p[1], ci)); continue; }
                var n = new float[p.Length];
                for (int i = 0; i < p.Length; i++) n[i] = float.Parse(p[i], ci);
                if (op == 'C') color = Color.FromArgb((int)n[0], (int)n[1], (int)n[2]);
                else if (op == 'R') using (var br = new SolidBrush(color)) g.FillRectangle(br, n[0], n[1], n[2], n[3]);
                else if (op == 'D') using (var pen = new Pen(color)) g.DrawRectangle(pen, n[0], n[1], n[2], n[3]);
                else if (op == 'L') using (var pen = new Pen(color)) g.DrawLine(pen, n[0], n[1], n[2], n[3]);
                else if (op == 'P') {
                    var pts = new PointF[n.Length / 2];
                    for (int i = 0; i < pts.Length; i++) pts[i] = new PointF(n[2 * i], n[2 * i + 1]);
                    using (var br = new SolidBrush(color)) g.FillPolygon(br, pts);
                }
            }
        }
    }

    // ---- scripted check: drives a real window through the same key, click and menu paths ----
    static int SelfTest(string packPath, string outDir) {
        Directory.CreateDirectory(outDir);
        var report = new List<string>();
        var w = new NovaWindow(Path.GetFullPath(packPath), 3);
        w.timer.Stop();
        w.Show();
        Action idle = () => {
            string err;
            for (int i = 0; i < 2000000; i++) {
                w.Send("tick");
                Application.DoEvents();
                if (w.error != null || Call(w.L, "SIM_IDLE", new object[0], out err) == "yes") break;
            }
        };
        Action<string> snap = name => { w.screen.Bmp.Save(Path.Combine(outDir, name + ".png"), System.Drawing.Imaging.ImageFormat.Png); report.Add("saved " + name + ".png"); };
        Action<string> type = text => { foreach (char c in text) w.OnKeyPress(w, new KeyPressEventArgs(c)); };
        Action<Keys> key = k => { var m = new Message(); w.ProcessCmdKey(ref m, k); };
        Func<string> last = () => { string err; return Call(w.L, "SIM_LAST", new object[0], out err) ?? "(none)"; };
        idle();
        snap("1_welcome");
        report.Add("menus: " + string.Join(" | ", Array.ConvertAll(new List<ToolStripItem>(Cast(w.menu.Items)).ToArray(), it => it.Text + " (" + ((ToolStripMenuItem)it).DropDownItems.Count + ")")));
        w.Send("click", 60, 129);   // the "tell me a joke" suggestion
        idle();
        report.Add("clicked the joke suggestion -> " + last());
        key(Keys.Tab); key(Keys.Tab);
        snap("2_tab_tab");
        key(Keys.Enter);
        idle();
        report.Add("tab, tab, enter -> " + last());
        type("what is photosynthesis");
        key(Keys.Enter);
        idle();
        report.Add("typed question -> " + last());
        snap("3_answer");
        type("solve x^2-5x+6=0");
        key(Keys.Enter);
        idle();
        report.Add("math (Nova's own engine on PC) -> " + last());
        // menu: Effort > 3, then Brain > Small, through the real menu items
        ((ToolStripMenuItem)w.menu.Items[1]).DropDownItems[2].PerformClick();
        idle();
        report.Add("menu Effort item 3 -> " + last());
        // (joke versions have just one brain)
        var brainItems = ((ToolStripMenuItem)w.menu.Items[0]).DropDownItems;
        if (brainItems.Count > 1) {
            brainItems[1].PerformClick();
            idle();
            report.Add("menu Brain item 2 -> " + last());
        }
        type("write an essay about ww2");
        key(Keys.Enter);
        idle();
        report.Add("essay starts -> " + last().Split('\n')[0]);
        snap("4_essay_small_effort3");
        key(Keys.Up); key(Keys.Up);
        snap("5_scrolled");
        report.Add(w.error == null ? "no errors" : "ERROR: " + w.error);
        if (printed.Count > 0) report.Add("printed: " + string.Join(" / ", printed));
        File.WriteAllLines(Path.Combine(outDir, "report.txt"), report);
        w.Close();
        return w.error == null ? 0 : 1;
    }
    static IEnumerable<ToolStripItem> Cast(ToolStripItemCollection c) { foreach (ToolStripItem i in c) yield return i; }
}
