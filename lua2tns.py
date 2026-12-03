#!/usr/bin/env python3
"""lua2tns.py - converts a Lua script to a TI-Nspire .tns document.
A Python port of lua2tns.ps1 (itself a port of the Lua path of Luna 2.1,
github.com/ndless-nspire/Luna, MPL 1.1). Needs: pip install pycryptodome
Usage: python3 lua2tns.py input.lua output.tns
       python3 lua2tns.py --build file.lua ...     writes file_vX.Y.Z.tns (the version in VERSION)
                                                   next to it and deletes its older versions
       python3 lua2tns.py --check [file.lua ...]   (default: every shipped .lua with a .tns)
A shipped app is a .lua with a .tns next to it named after it and the version, like
nova_llm.lua and nova_llm_v1.1.0.tns, so the downloaded file says which version it is.
"""
import glob, json, os, re, struct, sys, zlib
from Crypto.Cipher import DES3

HERE = os.path.dirname(os.path.abspath(__file__))
B = {k: bytes.fromhex(v) for k, v in json.load(open(os.path.join(HERE, 'luna-blobs.json'))).items()}
KEY = bytes.fromhex('16A7A73268A7BA73D9A886A4344594103D808CB5DFB3806B')

def keystream(n):
    ivs = bytearray()
    for b in range((n + 7) // 8):
        ivs += bytes(4) + struct.pack('<I', 0x6fe21307 + b % 1024)
    return DES3.new(KEY, DES3.MODE_ECB).encrypt(bytes(ivs))

def encrypt_xml(xml):
    c = zlib.compressobj(6, zlib.DEFLATED, -15)
    d = c.compress(xml) + c.flush()
    return B['tien_crypted_header'] + bytes(a ^ b for a, b in zip(d, keystream(len(d))))

def build_problem(lua):
    if lua[:3] == b'\xef\xbb\xbf':
        lua = lua[3:]
    return B['lua_header'] + lua.replace(b']]>', b']]]]><![CDATA[>') + B['lua_footer']

def tizip(entries):
    f, cd = bytearray(), bytearray()
    for i, (name, d) in enumerate(entries):
        name = name.encode(); crc = zlib.crc32(d); pos = len(f)
        f += b'*TIMLP0500' if i == 0 else struct.pack('<I', 0x04034b50)
        f += struct.pack('<HHHIIIIHH', 20, 0, 0xD, 0, crc, len(d), len(d), len(name), 0) + name + d
        cd += struct.pack('<IHHHHIIIIHHHHHII', 0x02014b50, 0, 20, 0, 0xD, 0, crc, len(d), len(d),
                          len(name), 0, 0, 0, 0, 0, pos) + name
    return bytes(f + cd + struct.pack('<IHHHHIIH', 0x44504954, 0, 0, len(entries), len(entries),
                                      len(cd), len(f), 0))

def convert(lua):
    return tizip([('Document.xml', B['default_processed_document_xml']),
                  ('Problem1.xml', encrypt_xml(build_problem(lua)))])

def version():
    with open(os.path.join(HERE, 'VERSION')) as f:
        return f.read().strip()

def tns_for(lua, ver=None):
    """The .tns name for a script: nova_llm.lua -> nova_llm_v1.1.0.tns."""
    return lua[:-4] + '_v' + (ver or version()) + '.tns'

def built(lua):
    """The .tns files already next to a script (any version, or none)."""
    d, base = os.path.split(lua[:-4])
    pat = re.compile(re.escape(base) + r'(_v\d+\.\d+\.\d+)?\.tns$')
    return sorted(os.path.join(d, n) for n in os.listdir(d or '.') if pat.match(n))

def shipped():
    """Every shipped app: a .lua with a .tns next to it."""
    return sorted(p for p in glob.glob(os.path.join(HERE, '**', '*.lua'), recursive=True) if built(p))

def build(lua, ver=None):
    out = tns_for(lua, ver)
    tns = convert(open(lua, 'rb').read())
    for old in built(lua):
        if old != out:
            os.remove(old)
    open(out, 'wb').write(tns)
    return out, len(tns)

def main(a):
    if a[:1] == ['--build'] and len(a) > 1:
        for p in a[1:]:
            out, n = build(p)
            print(f'wrote {os.path.relpath(out)} ({n} bytes)')
        return 0
    if a[:1] == ['--check']:
        files = a[1:] or shipped()
        bad = 0
        for p in files:
            have = built(p)
            ok = len(have) == 1 and have[0] == tns_for(p) and convert(open(p, 'rb').read()) == open(have[0], 'rb').read()
            bad += not ok
            print(('ok    ' if ok else 'DIFF  ') + os.path.relpath(p, HERE))
        print(f'{len(files) - bad}/{len(files)} identical')
        return 1 if bad or not files else 0
    if len(a) != 2:
        print(__doc__.strip()); return 2
    tns = convert(open(a[0], 'rb').read())
    open(a[1], 'wb').write(tns)
    print(f'wrote {os.path.abspath(a[1])} ({len(tns)} bytes)')

if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
