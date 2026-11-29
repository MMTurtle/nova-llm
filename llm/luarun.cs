// Runs Lua files in one Lua state using a Lua 5.1-compatible DLL: LuaJIT, or the one in Garry's Mod (see luaengine.cs).
// Used only to test Nova's script on the PC with stand-ins for the TI-Nspire API.
// Build: csc /r:System.Drawing.dll /out:luarun.exe luarun.cs luaengine.cs
// Usage: luarun <dll folder, or auto> file1.lua file2.lua ...
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

static class LuaRun {
    const string DLL = "lua_shared.dll";
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern IntPtr luaL_newstate();
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void luaL_openlibs(IntPtr L);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern int luaL_loadbuffer(IntPtr L, byte[] buf, UIntPtr sz, string name);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern int lua_pcall(IntPtr L, int nargs, int nresults, int errfunc);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern IntPtr lua_tolstring(IntPtr L, int idx, out UIntPtr len);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void lua_settop(IntPtr L, int idx);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern int lua_gettop(IntPtr L);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushcclosure(IntPtr L, LuaCFn fn, int n);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void lua_setfield(IntPtr L, int idx, string k);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushlstring(IntPtr L, byte[] s, UIntPtr len);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int LuaCFn(IntPtr L);
    const int LUA_GLOBALSINDEX = -10002;

    static string Str(IntPtr L, int idx) {
        UIntPtr len; IntPtr p = lua_tolstring(L, idx, out len);
        if (p == IntPtr.Zero) return "(not a string)";
        var b = new byte[(int)len]; Marshal.Copy(p, b, 0, b.Length);
        return Encoding.UTF8.GetString(b);
    }
    static string Top(IntPtr L) { return Str(L, -1); }

    // the calculator has no io library (see LuaEngine.TRIM), so the test scripts get these two instead
    static int Print(IntPtr L) { Console.WriteLine(Str(L, 1)); Console.Out.Flush(); return 0; }
    static int ReadFile(IntPtr L) { var b = File.ReadAllBytes(Str(L, 1)); lua_pushlstring(L, b, (UIntPtr)b.Length); return 1; }

    // screen preview: text measured with a real font, and a recorded frame drawn to a PNG.
    // The calculator's own font differs a little, so previews are close, not exact.
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushnumber(IntPtr L, double n);
    [DllImport(DLL, CallingConvention = CallingConvention.Cdecl)] static extern double lua_tonumber(IntPtr L, int idx);
    static readonly System.Collections.Generic.Dictionary<string, System.Drawing.Font> fonts = new System.Collections.Generic.Dictionary<string, System.Drawing.Font>();
    static System.Drawing.Graphics measureG = MakeMeasureG();
    static System.Drawing.Graphics MakeMeasureG() {
        var g = System.Drawing.Graphics.FromImage(new System.Drawing.Bitmap(1, 1));
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias;   // same as Render
        return g;
    }
    static System.Drawing.StringFormat fmt = MakeFormat();
    static System.Drawing.StringFormat MakeFormat() {
        var f = (System.Drawing.StringFormat)System.Drawing.StringFormat.GenericTypographic.Clone();
        f.FormatFlags |= System.Drawing.StringFormatFlags.MeasureTrailingSpaces | System.Drawing.StringFormatFlags.NoWrap;
        return f;
    }
    static System.Drawing.Font GetFont(string style, int size) {
        string key = style + size;
        System.Drawing.Font f;
        if (!fonts.TryGetValue(key, out f)) {
            var st = System.Drawing.FontStyle.Regular;
            if (style.Contains("b")) st |= System.Drawing.FontStyle.Bold;
            if (style.Contains("i")) st |= System.Drawing.FontStyle.Italic;
            // TI point sizes to screen pixels on the handheld (approximate)
            float px = size == 7 ? 9f : size == 9 ? 11.5f : size == 10 ? 12.5f : size == 11 ? 13.5f : size == 12 ? 15f : size == 16 ? 19f : size * 1.2f;
            f = new System.Drawing.Font("Arial", px, st, System.Drawing.GraphicsUnit.Pixel);
            fonts[key] = f;
        }
        return f;
    }
    static int Measure(IntPtr L) {
        var f = GetFont(Str(L, 1), (int)lua_tonumber(L, 2));
        lua_pushnumber(L, Math.Ceiling(measureG.MeasureString(Str(L, 3), f, System.Drawing.PointF.Empty, fmt).Width));
        return 1;
    }
    static int FontHeight(IntPtr L) {
        var f = GetFont(Str(L, 1), (int)lua_tonumber(L, 2));
        lua_pushnumber(L, Math.Ceiling(f.GetHeight(measureG)));
        return 1;
    }
    // log lines: C r g b | F style size | R x y w h (fill) | D x y w h | L x1 y1 x2 y2 | P x1 y1 ... | S x y text
    static int Render(IntPtr L) {
        string path = Str(L, 1), log = Str(L, 2);
        int W = (int)lua_tonumber(L, 3), H = (int)lua_tonumber(L, 4), scale = 3;
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        using (var bmp = new System.Drawing.Bitmap(W, H))
        using (var g = System.Drawing.Graphics.FromImage(bmp)) {
            g.Clear(System.Drawing.Color.White);
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias;
            var color = System.Drawing.Color.Black;
            var font = GetFont("r", 9);
            foreach (var raw in log.Split('\n')) {
                if (raw.Length < 1) continue;
                char op = raw[0];
                if (op == 'S') {
                    var parts = raw.Split(new[] { ' ' }, 4);
                    using (var br = new System.Drawing.SolidBrush(color))
                        g.DrawString(parts.Length > 3 ? parts[3] : "", font, br, float.Parse(parts[1], ci), float.Parse(parts[2], ci), fmt);
                    continue;
                }
                var p = raw.Substring(1).Trim().Split(' ');
                if (op == 'F') { font = GetFont(p[0], int.Parse(p[1], ci)); continue; }
                var n = new float[p.Length];
                for (int i = 0; i < p.Length; i++) n[i] = float.Parse(p[i], ci);
                if (op == 'C') color = System.Drawing.Color.FromArgb((int)n[0], (int)n[1], (int)n[2]);
                else if (op == 'R') using (var br = new System.Drawing.SolidBrush(color)) g.FillRectangle(br, n[0], n[1], n[2], n[3]);
                else if (op == 'D') using (var pen = new System.Drawing.Pen(color)) g.DrawRectangle(pen, n[0], n[1], n[2], n[3]);
                else if (op == 'L') using (var pen = new System.Drawing.Pen(color)) g.DrawLine(pen, n[0], n[1], n[2], n[3]);
                else if (op == 'P') {
                    var pts = new System.Drawing.PointF[n.Length / 2];
                    for (int i = 0; i < pts.Length; i++) pts[i] = new System.Drawing.PointF(n[2 * i], n[2 * i + 1]);
                    using (var br = new System.Drawing.SolidBrush(color)) g.FillPolygon(br, pts);
                }
            }
            using (var big = new System.Drawing.Bitmap(W * scale, H * scale))
            using (var g2 = System.Drawing.Graphics.FromImage(big)) {
                g2.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                g2.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half;
                g2.DrawImage(bmp, 0, 0, W * scale, H * scale);
                big.Save(path, System.Drawing.Imaging.ImageFormat.Png);
            }
        }
        return 0;
    }
    static LuaCFn printFn = Print, readFn = ReadFile, measureFn = Measure, heightFn = FontHeight, renderFn = Render;   // kept alive for the native side

    static int Main(string[] a) {
        if (LuaEngine.Load(a[0]) == null) {
            Console.Error.WriteLine("No Lua 5.1 engine found" + (a[0] == "auto" ? "" : " in " + a[0]) + ". " + LuaEngine.HOWTO);
            return 1;
        }
        IntPtr L = luaL_newstate();
        luaL_openlibs(L);
        byte[] trim = Encoding.ASCII.GetBytes(LuaEngine.TRIM);
        if (luaL_loadbuffer(L, trim, (UIntPtr)trim.Length, "=trim") == 0) lua_pcall(L, 0, 0, 0);
        lua_settop(L, 0);
        lua_pushcclosure(L, printFn, 0); lua_setfield(L, LUA_GLOBALSINDEX, "__print");
        lua_pushcclosure(L, readFn, 0); lua_setfield(L, LUA_GLOBALSINDEX, "__readfile");
        lua_pushcclosure(L, measureFn, 0); lua_setfield(L, LUA_GLOBALSINDEX, "__measure");
        lua_pushcclosure(L, heightFn, 0); lua_setfield(L, LUA_GLOBALSINDEX, "__fontheight");
        lua_pushcclosure(L, renderFn, 0); lua_setfield(L, LUA_GLOBALSINDEX, "__render");
        for (int i = 1; i < a.Length; i++) {
            byte[] src = File.ReadAllBytes(a[i]);
            int st = luaL_loadbuffer(L, src, (UIntPtr)src.Length, "@" + Path.GetFileName(a[i]));
            if (st == 0) st = lua_pcall(L, 0, 0, 0);
            if (st != 0) { Console.Out.Flush(); Console.Error.WriteLine("LUA ERROR in " + a[i] + ": " + Top(L)); return 1; }
            lua_settop(L, 0);
        }
        return 0;
    }
}
