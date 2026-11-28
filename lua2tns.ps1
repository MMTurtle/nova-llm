# lua2tns.ps1 - converts a Lua script to a TI-Nspire .tns document.
# A PowerShell port of the Lua path of Luna 2.1 (github.com/ndless-nspire/Luna, MPL 1.1).
# Usage: .\lua2tns.ps1 input.lua output.tns
param([Parameter(Mandatory)][string]$In, [Parameter(Mandatory)][string]$Out)

$src = @'
using System;
using System.IO;
using System.Text;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Collections.Generic;

public static class Luna {
    static byte[] H(string hex) {
        hex = hex.Replace(" ", "");
        byte[] b = new byte[hex.Length / 2];
        for (int i = 0; i < b.Length; i++) b[i] = Convert.ToByte(hex.Substring(i * 2, 2), 16);
        return b;
    }
    static byte[] Cat(params byte[][] parts) {
        var ms = new MemoryStream();
        foreach (var p in parts) ms.Write(p, 0, p.Length);
        return ms.ToArray();
    }
    static byte[] A(string s) { return Encoding.ASCII.GetBytes(s); }

    // Fixed blobs copied from luna.c
    public static byte[] LuaHeader, LuaFooter, TienHeader, DefaultDocument;

    static byte[] Keystream(int len) {
        byte[] key = H("16A7A73268A7BA73" + "D9A886A434459410" + "3D808CB5DFB3806B");
        var tdes = new TripleDESCryptoServiceProvider();
        tdes.Mode = CipherMode.ECB; tdes.Padding = PaddingMode.None;
        // CreateEncryptor(key, iv) skips the weak-key check done by the Key setter
        var enc = tdes.CreateEncryptor(key, new byte[8]);
        int blocks = (len + 7) / 8;
        byte[] ivs = new byte[blocks * 8];
        uint incr = 0;
        for (int b = 0; b < blocks; b++) {
            uint cur = 0x6fe21307u + incr++;
            if (incr == 1024) incr = 0;
            ivs[b * 8 + 4] = (byte)cur; ivs[b * 8 + 5] = (byte)(cur >> 8);
            ivs[b * 8 + 6] = (byte)(cur >> 16); ivs[b * 8 + 7] = (byte)(cur >> 24);
        }
        byte[] ks = new byte[ivs.Length];
        enc.TransformBlock(ivs, 0, ivs.Length, ks, 0);
        return ks;
    }
    public static void Crypt(byte[] data, int off, int len) {
        byte[] ks = Keystream(len);
        for (int i = 0; i < len; i++) data[off + i] ^= ks[i];
    }
    public static byte[] Deflate(byte[] data) {
        var ms = new MemoryStream();
        using (var ds = new DeflateStream(ms, CompressionMode.Compress, true)) ds.Write(data, 0, data.Length);
        return ms.ToArray();
    }
    public static byte[] Inflate(byte[] data, int off) {
        var o = new MemoryStream();
        using (var ds = new DeflateStream(new MemoryStream(data, off, data.Length - off), CompressionMode.Decompress)) ds.CopyTo(o);
        return o.ToArray();
    }

    static uint[] crcTable;
    static uint Crc32(byte[] d) {
        if (crcTable == null) {
            crcTable = new uint[256];
            for (uint n = 0; n < 256; n++) { uint c = n; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1; crcTable[n] = c; }
        }
        uint crc = 0xFFFFFFFFu;
        foreach (byte x in d) crc = crcTable[(crc ^ x) & 0xFF] ^ (crc >> 8);
        return crc ^ 0xFFFFFFFFu;
    }

    public static byte[] EncryptXml(byte[] xmlc) {
        byte[] def = Deflate(xmlc);
        Crypt(def, 0, def.Length);
        return Cat(TienHeader, def);
    }

    public static byte[] BuildProblem(byte[] lua) {
        int start = (lua.Length >= 3 && lua[0] == 0xEF && lua[1] == 0xBB && lua[2] == 0xBF) ? 3 : 0;
        string s = Encoding.GetEncoding("ISO-8859-1").GetString(lua, start, lua.Length - start);
        s = s.Replace("]]>", "]]]]><![CDATA[>");  // same CDATA split as luna's fix_cdata_end_seq
        byte[] body = Encoding.GetEncoding("ISO-8859-1").GetBytes(s);
        return Cat(LuaHeader, body, LuaFooter);
    }

    // TI-flavoured zip: first local header magic is "*TIMLP" + version, end record magic is "TIPD"
    public static byte[] Zip(string[] names, byte[][] datas) {
        var f = new MemoryStream(); var bw = new BinaryWriter(f);
        var central = new MemoryStream(); var cw = new BinaryWriter(central);
        for (int i = 0; i < names.Length; i++) {
            byte[] name = A(names[i]); byte[] d = datas[i];
            ushort method = 0xD;  // all our entries are TI-encrypted XML, stored as is
            uint crc = Crc32(d);
            uint pos = (uint)f.Position;
            if (i == 0) { bw.Write(A("*TIMLP")); bw.Write(A("0500")); }
            else bw.Write(0x04034b50u);
            bw.Write((ushort)20); bw.Write((ushort)0); bw.Write(method); bw.Write(0u);
            bw.Write(crc); bw.Write((uint)d.Length); bw.Write((uint)d.Length);
            bw.Write((ushort)name.Length); bw.Write((ushort)0); bw.Write(name); bw.Write(d);

            cw.Write(0x02014b50u); cw.Write((ushort)0); cw.Write((ushort)20); cw.Write((ushort)0);
            cw.Write(method); cw.Write(0u); cw.Write(crc); cw.Write((uint)d.Length); cw.Write((uint)d.Length);
            cw.Write((ushort)name.Length); cw.Write((ushort)0); cw.Write((ushort)0); cw.Write((ushort)0);
            cw.Write((ushort)0); cw.Write(0u); cw.Write(pos); cw.Write(name);
        }
        uint cdPos = (uint)f.Position; byte[] cd = central.ToArray();
        bw.Write(cd);
        bw.Write(0x44504954u); bw.Write((ushort)0); bw.Write((ushort)0);
        bw.Write((ushort)names.Length); bw.Write((ushort)names.Length);
        bw.Write((uint)cd.Length); bw.Write(cdPos); bw.Write((ushort)0);
        bw.Flush();
        return f.ToArray();
    }
}
'@
Add-Type -TypeDefinition $src

# Byte blobs, transcribed by parsing luna.c string literals (hex), see build notes
function Get-Hex([string]$s) { [byte[]]($s -split ' ' | Where-Object { $_ } | ForEach-Object { [Convert]::ToByte($_, 16) }) }
$blobs = Get-Content -Raw (Join-Path $PSScriptRoot 'luna-blobs.json') | ConvertFrom-Json
[Luna]::LuaHeader       = Get-Hex $blobs.lua_header
[Luna]::LuaFooter       = Get-Hex $blobs.lua_footer
[Luna]::TienHeader      = Get-Hex $blobs.tien_crypted_header
[Luna]::DefaultDocument = Get-Hex $blobs.default_processed_document_xml

$lua = [IO.File]::ReadAllBytes((Resolve-Path $In))
$problem = [Luna]::EncryptXml([Luna]::BuildProblem($lua))
$tns = [Luna]::Zip(@('Document.xml', 'Problem1.xml'), @([Luna]::DefaultDocument, $problem))
$outPath = [IO.Path]::GetFullPath((Join-Path (Get-Location) $Out))
[IO.File]::WriteAllBytes($outPath, $tns)
"wrote $outPath ($($tns.Length) bytes)"
