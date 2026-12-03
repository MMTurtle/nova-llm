"""build_nova.py - builds rule-based Nova (nova.lua + nova.tns) from nova_kb.lua and nova_main.lua.

Usage (from the main folder): python3 llm/build_nova.py      Needs: pip install pycryptodome
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(name):
    with open(os.path.join(ROOT, name), encoding='utf-8', newline='') as f:
        return f.read().replace('\r', '')


version = read('VERSION').strip()
header = ('-- Nova: a small offline assistant for the TI-Nspire CX II (CAS). Lua script app, no Ndless needed.\n'
          '-- Matches questions to a knowledge base (TF-IDF, synonyms, typo correction, follow-ups),\n'
          '-- does exact math through the calculator\'s CAS engine (math.evalStr), converts units,\n'
          '-- looks up capitals and elements, writes template poems and stories, tells jokes and runs quizzes.\n'
          '-- Keys: type, [enter] send (or skip typing), [del] erase, up/down scroll, [esc] clear.\n'
          'platform.apiLevel = "2.0"\nlocal NOVA_VERSION = "%s"\n' % version)
out = os.path.join(ROOT, 'nova.lua')
with open(out, 'w', encoding='utf-8', newline='') as f:
    f.write(header + read('nova_kb.lua') + read('nova_main.lua'))
subprocess.run([sys.executable, os.path.join(ROOT, 'lua2tns.py'), '--build', out], check=True, stdout=subprocess.DEVNULL)
print('built nova.lua and nova_v%s.tns' % version)
