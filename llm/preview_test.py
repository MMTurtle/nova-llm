#!/usr/bin/env python3
"""Tests preview.py: renders nova_llm's screens to a temp folder and checks they are real,
non-blank 318x212 images. Usage (from the main folder): python3 llm/preview_test.py"""
import os, sys, tempfile
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview

with tempfile.TemporaryDirectory() as out:
    pngs = preview.main(["--pack", "nova_llm", "--out", out])
    assert pngs, "no screens drawn"
    for p in pngs:
        with Image.open(p) as im:
            im.verify()
        with Image.open(p) as im:
            assert im.size == (318, 212), (p, im.size)
            lo, hi = im.convert("L").getextrema()
            assert hi - lo > 100, p + " looks blank"
            assert len(im.convert("L").getcolors(65536)) > 20, p + " has too few colours"
print("PREVIEW TEST PASSED")
