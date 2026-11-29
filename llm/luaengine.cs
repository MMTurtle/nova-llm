// Finds the Lua 5.1 engine for luarun.exe and nova_pc.exe, which both import it as lua_shared.dll.
// Looks in, in order:
//   - the folder given, or else the folder in NOVA_LUA_DLL_DIR (only there, if either is set)
//   - LuaJIT: "winget install DEVCOM.LuaJIT" puts lua51.dll in %LOCALAPPDATA%\Programs\LuaJIT\bin
//     (or in Program Files\LuaJIT\bin when installed for all users)
//   - Garry's Mod, whose 64-bit bin folder has lua_shared.dll
//   - any folder on PATH with a 64-bit lua51.dll or lua_shared.dll
// A lua51.dll is copied as %LOCALAPPDATA%\NovaLLM\lua\lua_shared.dll, the name the tools import.
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

static class LuaEngine {
    const string GMOD = @"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\bin\win64";
    public const string HOWTO = "Install LuaJIT with \"winget install DEVCOM.LuaJIT\", or set NOVA_LUA_DLL_DIR to a folder with a 64-bit lua51.dll or lua_shared.dll.";
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool SetDllDirectory(string path);

    // Run in each new Lua state: LuaJIT has an io library and os functions for files and programs,
    // which Garry's Mod's build and the calculator don't. Removing them keeps the PC as strict as the calculator.
    public const string TRIM = "io, dofile, loadfile = nil, nil, nil " +
        "for _, k in ipairs({ 'execute', 'exit', 'getenv', 'remove', 'rename', 'setlocale', 'tmpname' }) do os[k] = nil end";

    // folder: where to look, or "auto" to search. Returns the DLL that will be loaded, or null if none was found.
    public static string Load(string folder) {
        foreach (string dir in Folders(folder)) {
            foreach (string name in new[] { "lua_shared.dll", "lua51.dll" }) {
                string dll;
                try { dll = Path.GetFullPath(Path.Combine(dir, name)); } catch { continue; }   // PATH may hold odd entries
                if (Fits(dll)) { Use(dll); return dll; }
            }
        }
        return null;
    }

    static IEnumerable<string> Folders(string folder) {
        if (string.IsNullOrEmpty(folder) || folder == "auto") folder = Environment.GetEnvironmentVariable("NOVA_LUA_DLL_DIR");
        if (!string.IsNullOrEmpty(folder)) { yield return folder; yield break; }
        yield return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\LuaJIT\bin");
        yield return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"LuaJIT\bin");
        yield return GMOD;
        foreach (string p in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'))
            if (p.Trim().Trim('"').Length > 0) yield return p.Trim().Trim('"');
    }

    // true if the file is a DLL this process can load: 64-bit in a 64-bit process, 32-bit in a 32-bit one
    static bool Fits(string dll) {
        try {
            if (!File.Exists(dll)) return false;
            using (var r = new BinaryReader(File.OpenRead(dll))) {
                r.BaseStream.Position = 0x3C;
                r.BaseStream.Position = r.ReadInt32() + 4;   // PE header, then its machine type
                return r.ReadUInt16() == (Environment.Is64BitProcess ? 0x8664 : 0x14C);
            }
        } catch { return false; }
    }

    static void Use(string dll) {
        string dir = Path.GetDirectoryName(dll), path = dir + ";";
        // Garry's Mod's lua_shared.dll needs DLLs from the game's main bin folder
        string game = Path.GetFullPath(Path.Combine(dir, @"..\..\..\bin\win64"));
        if (Directory.Exists(game)) path += game + ";";
        Environment.SetEnvironmentVariable("PATH", path + Environment.GetEnvironmentVariable("PATH"));
        SetDllDirectory(Path.GetFileName(dll).ToLowerInvariant() == "lua_shared.dll" ? dir : Alias(dll));
    }

    // Copies lua51.dll as lua_shared.dll, and again whenever lua51.dll changes. Returns the copy's folder.
    static string Alias(string dll) {
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"NovaLLM\lua");
        string copy = Path.Combine(dir, "lua_shared.dll");
        FileInfo src = new FileInfo(dll), cur = new FileInfo(copy);
        if (!cur.Exists || cur.Length != src.Length || cur.LastWriteTimeUtc != src.LastWriteTimeUtc) {
            Directory.CreateDirectory(dir);
            try { File.Copy(dll, copy, true); }   // keeps the write time
            catch (IOException) { if (!File.Exists(copy)) throw; }   // in use by another Nova tool: keep that copy
        }
        return dir;
    }
}
