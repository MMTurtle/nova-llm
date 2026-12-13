#!/usr/bin/env python3
"""Draws Nova's screen in several situations to PNGs (the Linux/macOS version of preview.ps1).
Needs luajit and Pillow (pip install pillow). preview.lua records each frame's gc calls;
this script measures text and draws the frames with a PC font close to the calculator's.
Usage (from the main folder): python3 llm/preview.py [--pack nova_llm] [--out DIR] [--scale 1]"""
import argparse, glob, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PX = {7: 9, 9: 11.5, 10: 12.5, 11: 13.5, 12: 15, 16: 19, 24: 29}   # TI point sizes to screen pixels
STYLES = ("r", "b", "i", "bi")
FONT_FILES = {"r": "DejaVuSans.ttf", "b": "DejaVuSans-Bold.ttf", "i": "DejaVuSans-Oblique.ttf", "bi": "DejaVuSans-BoldOblique.ttf"}
FONT_DIRS = ["/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/dejavu", "/Library/Fonts", os.path.expanduser("~/Library/Fonts")]
_fonts = {}


def font(style, size):
    key = (style, size)
    if key not in _fonts:
        px = PX.get(size, size * 1.2)
        f = None
        for d in FONT_DIRS:
            p = os.path.join(d, FONT_FILES.get(style, FONT_FILES["r"]))
            if os.path.exists(p):
                f = ImageFont.truetype(p, round(px))
                break
        _fonts[key] = f or ImageFont.load_default(size=round(px))
    return _fonts[key]


def lua_metrics():
    """Width of every printable ASCII character, and the line height, for each style and size."""
    out = ["__CW, __FH = {}, {}"]
    for st in STYLES:
        for sz in PX:
            f = font(st, sz)
            ws = ",".join(str(f.getlength(chr(c))) for c in range(32, 127))
            a, d = f.getmetrics()
            out.append('__CW["%s%d"] = {%s} __FH["%s%d"] = %d' % (st, sz, ws, st, sz, a + d))
    out.append("""__measure = function(st, sz, s)
  local t, w = __CW[st .. sz] or __CW["r9"], 0
  for i = 1, #s do local c = s:byte(i) w = w + (t[c - 31] or (c >= 192 and t[34] or 0)) end
  return math.ceil(w)
end
__fontheight = function(st, sz) return __FH[st .. sz] or __FH["r9"] end""")
    return "\n".join(out)


def render(log, w, h, scale=1):
    img = Image.new("RGB", (w, h), "white")
    g = ImageDraw.Draw(img)
    color, f = (0, 0, 0), font("r", 9)
    for raw in log.split("\n"):
        if not raw:
            continue
        op = raw[0]
        if op == "S":
            parts = raw.split(" ", 3)
            g.text((float(parts[1]), float(parts[2])), parts[3] if len(parts) > 3 else "", fill=color, font=f)
            continue
        p = raw[1:].split()
        if op == "F":
            f = font(p[0], int(p[1]))
            continue
        n = [float(v) for v in p]
        if op == "C":
            color = tuple(int(v) for v in n[:3])
        elif op == "R" and n[2] > 0 and n[3] > 0:
            g.rectangle([n[0], n[1], n[0] + n[2] - 1, n[1] + n[3] - 1], fill=color)
        elif op == "D":
            g.rectangle([n[0], n[1], n[0] + n[2], n[1] + n[3]], outline=color)
        elif op == "L":
            g.line(n[:4], fill=color)
        elif op == "P" and len(n) >= 6:
            g.polygon(list(zip(n[0::2], n[1::2])), fill=color)
    if scale > 1:
        img = img.resize((w * scale, h * scale), Image.NEAREST)
    return img


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--pack", default="nova_llm")
    ap.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "nova_preview"))
    ap.add_argument("--width", type=int, default=318)
    ap.add_argument("--height", type=int, default=212)
    ap.add_argument("--scale", type=int, default=1, help="enlarge the PNGs (preview.ps1 uses 3)")
    a = ap.parse_args(argv)
    os.makedirs(a.out, exist_ok=True)
    for old in glob.glob(os.path.join(a.out, "*.png")):
        os.remove(old)
    pack = a.pack[:-4] if a.pack.endswith(".lua") else a.pack
    with tempfile.TemporaryDirectory() as t:
        with open(os.path.join(ROOT, pack + ".lua"), encoding="utf-8") as fh:
            src = fh.read()
        hook = "\n__NOVA = { history = function() return history end, gen = function() return gen end, progress = function() return netProgress end }\n"
        with open(os.path.join(t, "pack_preview.lua"), "w", encoding="utf-8") as fh:
            fh.write(src + hook)
        frames = os.path.join(t, "frames")
        os.makedirs(frames)
        cfg = lua_metrics() + """
__print = function(s) io.write(s, "\\n") io.flush() end
__readfile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
__render = function(path, log, w, h)
  local name = path:match("([^\\\\/]+)%%.png$")
  local f = assert(io.open([[%s]] .. "/" .. name .. ".log", "wb")) f:write(log) f:close()
end
PREVIEW_OUT = [[%s]]
PREVIEW_W, PREVIEW_H = %d, %d
""" % (frames, a.out, a.width, a.height)
        with open(os.path.join(t, "cfg.lua"), "w", encoding="utf-8") as fh:
            fh.write(cfg)
        with open(os.path.join(t, "run.lua"), "w") as fh:
            fh.write("for _, f in ipairs({...}) do dofile(f) end\n")
        r = subprocess.run(["luajit", os.path.join(t, "run.lua"), os.path.join(HERE, "ti_stub.lua"),
                            os.path.join(t, "cfg.lua"), os.path.join(t, "pack_preview.lua"),
                            os.path.join(HERE, "preview.lua")], cwd=ROOT)
        if r.returncode != 0:
            sys.exit("preview failed")
        done = []
        for lg in sorted(glob.glob(os.path.join(frames, "*.log"))):
            with open(lg, encoding="utf-8", errors="replace") as fh:
                img = render(fh.read(), a.width, a.height, a.scale)
            png = os.path.join(a.out, os.path.basename(lg)[:-4] + ".png")
            img.save(png)
            done.append(png)
    print("%d screens in %s" % (len(done), a.out))
    return done


if __name__ == "__main__":
    main()
