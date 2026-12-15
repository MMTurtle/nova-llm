"""build_nova_llm.py - builds a Nova LLM pack (.lua + .tns) from trained brains.

A Python port of build_nova_llm.ps1 that runs on any computer with Python, plus
model generations ("Nova 1", "Nova 2", ...).

Usage (from the main folder):
  python3 llm/build_nova_llm.py -b tiny_s_v2,small_s_v2,medium_v2,large_v2 -n nova_llm -d medium_v2
  python3 llm/build_nova_llm.py -b tiny_s_v2,small_s_v2 -n nova_llm_lite -d tiny_s_v2
  python3 llm/build_nova_llm.py -b tiny_s,small_s,medium,large,xl,xxl,tiny_s_v2,small_s_v2,medium_v2,large_v2 -n nova_llm_max -d medium_v2
  python3 llm/build_nova_llm.py -b pirate -n nova_pirate -p pirate -o jokes

A brain id ending in _v2 (brain_medium_v2.bin) is a Nova 2 brain, trained on
data3.tsv; other ids are Nova 1, trained on data2.tsv. Topics that only Nova 2
learned (llm/nova2_topics.tsv) are in a pack's topic index only if the pack has a
Nova 2 brain, and Nova 1 brains never pick them.
Needs: gru.exe (from build_tools.ps1, or: mcs -optimize+ -unsafe -out:llm/gru.exe
llm/gru.cs; run with mono off Windows) and pip install pycryptodome.
"""
import argparse, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DISPLAY = {'tiny': 'Tiny', 'small': 'Small', 'tiny_s': 'Tiny', 'small_s': 'Small', 'medium': 'Medium',
           'large': 'Large', 'xl': 'XL', 'xxl': 'XXL'}


def read(path):
    with open(path, encoding='utf-8-sig', newline='') as f:
        return f.read().replace('\r', '')


def gen_of(bid):
    m = re.match(r'^(.*)_v(\d+)$', bid)
    return (m.group(1), int(m.group(2))) if m else (bid, 1)


def first(pattern, src, flags=0):
    m = re.search(pattern, src, flags)
    if not m:
        sys.exit('missing ' + pattern)
    return m.group(1)


def export8(bid, gru):
    out = os.path.join(HERE, 'net8_%s.lua' % bid)
    cmd = [gru, 'export8', os.path.join(HERE, 'brain_%s.bin' % bid), out]
    if os.name != 'nt':
        cmd.insert(0, 'mono')
    subprocess.run(cmd, check=True, stdout=sys.stderr)
    return read(out)


def brain_entry(bid, gru, persona_names, many_gens):
    base, gen = gen_of(bid)
    persona = base in persona_names
    if not persona and base not in DISPLAY:
        sys.exit('unknown brain ' + bid)
    if not os.path.exists(os.path.join(HERE, 'brain_%s.bin' % bid)):
        sys.exit('missing brain_%s.bin' % bid)
    src = export8(bid, gru)
    h = first(r'NET_H = (\d+)', src)
    voc = first(r'NET_VOCAB = \{([^}]*)\}', src)
    sizes = first(r'NET_SIZES = \{([^}]*)\}', src)
    bscales = first(r'NET_BSCALES = \{([^}]*)\}', src)
    ss = first(r'NET_SS = \{([^}]*)\}', src)
    w = re.sub(r'\s', '', first(r'NET_W8 = \[==\[(.*?)\]==\]', src, re.S))
    bw = re.sub(r'\s', '', first(r'NET_B = \[==\[(.*?)\]==\]', src, re.S))
    bench = os.path.join(HERE, 'bench8_%s.json' % bid)
    if not os.path.exists(bench):
        sys.exit('missing %s; run gru.exe bench8' % bench)
    j = json.loads(read(bench))
    if not j.get('bc'):
        sys.exit(bench + ' has no self-check result')
    acc = ','.join('%.1f' % float(x) for x in (j['b1'][0], j['b1'][1], j['b2'][0], j['b2'][1],
                                               j['b4'][0], j['b4'][1], j['bc'][0], j['bc'][1]))
    log = os.path.join(HERE, 'train_%s.log' % bid)
    epochs = 0
    if os.path.exists(log):
        epochs = sum(1 for line in read(log).split('\n') if line.startswith('epoch '))
    short = 'true' if base.endswith('_s') or persona else 'false'
    ss_lines = ''.join(v + (',\n     ' if k % 6 == 0 else ',') for k, v in enumerate(ss.split(','), 1))
    name = 'Small' if persona else DISPLAY[base]
    if many_gens:
        name = 'Nova %d %s' % (gen, name)
    gen_field = ' gen = %d,' % gen if gen != 1 else ''
    return ('  { name = "%s",%s h = %s, epochs = %d, short = %s, sizes = {%s}, acc = {%s},\n'
            '    vocab = {%s},\n    bs = {%s},\n    ss = {%s},\n    w = [==[%s]==],\n    b = [==[%s]==] },'
            % (name, gen_field, h, epochs, short, sizes, acc, voc, bscales, ss_lines, w, bw)), name, gen


def tsv_keys(path):
    return [line.split('\t')[0] for line in read(path).split('\n') if line.strip()]


def section_start(src, title):
    i = src.find('-- ' + title)
    if i < 0:
        sys.exit('missing section ' + title)
    return src.rfind('\n----', 0, i) + 1


CAS_OLD = '''local function cas(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end
'''
CAS_NEW = '''local function tiEval(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end
-- CAS models answer solve(); the CX II and CX without CAS (and the PC window) don't, so Nova
-- uses its own math engine first there, and the calculator's number evaluator after it
local HAS_CAS = nil
local function cas(expr)
  if HAS_CAS == nil then
    local r = tiEval("solve(x^2=4,x)")
    HAS_CAS = r ~= nil and r:find("x=") ~= nil
  end
  if HAS_CAS then return tiEval(expr) or LCAS(expr) end
  return LCAS(expr) or tiEval(expr)
end
'''
GENERIC = set(('act addition algebra bang bill central cold define division dream educated education exponents '
               'fighting formally graphs great may mnemonic mother multiplication nachos one-variable president '
               'revolution served sound species spreadsheet stat statistics subtraction tip tower treaty union very '
               'window zoom kinematics reign terror declaration amendment proclamation pyramid deal theses rule '
               'rules law laws principle pressure substitution parts series').split())


def kb_without(kb, drop):
    """nova_kb.lua's text without the you:/bot: pairs of the topics in drop."""
    out, skip = [], False
    for line in kb.split('\n'):
        if line.startswith('you: '):
            skip = line[5:].split('|')[0].strip().lower() in drop
        if not skip:
            out.append(line)
        if line.startswith('bot: '):
            skip = False
    return '\n'.join(out)


def caps_table(kb, main):
    texts = re.findall(r'(?m)^bot: ([^\n]*)', kb)
    for list_name in ('jokes', 'funFacts'):
        blk = re.search(r'local %s = \{(.*?)\n\}' % list_name, main, re.S).group(1)
        texts += re.findall(r'"((?:[^"\\]|\\.)*)"', blk)
    upper, lower_seen = {}, set()
    for t in texts:
        for m in re.finditer(r"[A-Za-z][A-Za-z0-9'\-]*", t):
            w = m.group(0).rstrip("'-")
            key = w.lower()
            if len(key) < 2:
                continue
            sentence_start = re.search(r'(^|[.?!:]\s+|"|\(|\n)\s*$', t[:m.start()]) is not None
            if w == key:
                lower_seen.add(key)
            elif not sentence_start or re.match(r'^[A-Z][A-Z0-9]+$', w):
                upper.setdefault(key, w)
    caps = [k for k in upper if k not in lower_seen and k not in GENERIC]
    caps.sort(key=lambda k: (k.replace("'", '').replace('-', ''), k))   # PowerShell's culture-aware order
    return 'local CAPS = {\n' + '\n'.join('  ["%s"] = "%s",' % (k, upper[k]) for k in caps) + '\n}\n'


def main():
    ap = argparse.ArgumentParser(description='Builds a Nova LLM pack.')
    ap.add_argument('-b', '--brains', required=True, help='comma-separated brain ids, like tiny_s,medium,medium_v2')
    ap.add_argument('-n', '--name', required=True)
    ap.add_argument('-d', '--default')
    ap.add_argument('-p', '--persona')
    ap.add_argument('-o', '--outdir')
    ap.add_argument('--gru', default=os.path.join(HERE, 'gru.exe'))
    a = ap.parse_args()
    brains = a.brains.split(',')
    persona_names = {os.path.basename(p)[:-4] for p in os.listdir(os.path.join(HERE, 'personas')) if p != '_lib.lua'}
    gens = sorted({gen_of(b)[1] for b in brains})
    many_gens = not a.persona and (len(gens) > 1 or gens != [1])
    version = read(os.path.join(ROOT, 'VERSION')).strip()

    entries, names = [], []
    for b in brains:
        e, n, _ = brain_entry(b, a.gru, persona_names, many_gens)
        entries.append(e)
        names.append(n)
    default = a.default or brains[min(2, len(brains) - 1)]
    if default not in brains:
        sys.exit('default brain %s not in pack' % default)
    brains_lua = 'local DEFAULT_BRAIN = %d\nlocal BRAINS = {\n%s\n}\n' % (brains.index(default) + 1, '\n'.join(entries))

    # topics by generation: Nova 2 learned data3.tsv, which is data2.tsv plus its new topics
    data = [os.path.join(HERE, 'data2.tsv')]
    new_topics = []
    if max(gens) >= 2:
        data.append(os.path.join(HERE, 'data3.tsv'))
        old = set(tsv_keys(data[0]))
        new_topics = [k for k in dict.fromkeys(tsv_keys(data[1])) if k not in old and not k.endswith(' +')]
    more = []
    for d in data:
        more += [k[:-2] for k in tsv_keys(d) if k.endswith(' +') and k[:-2] not in more]
    has_more = 'local HASMORE = {\n' + '\n'.join('  ["%s"] = true,' % k for k in more) + '\n}\n'
    topic_gen = 'local TOPIC_GEN = {\n' + ''.join('  ["%s"] = 2,\n' % k for k in new_topics) + '}\n'

    # questions-only topic index (the answers are NOT shipped; the networks write them)
    kb = read(os.path.join(ROOT, 'nova_kb.lua'))
    nova2 = set()
    for line in read(os.path.join(HERE, 'nova2_topics.tsv')).split('\n'):
        if line and not line.startswith('#'):
            nova2.add(line.split('\t')[1].split('|')[0].strip().lower())
    kb_only = {l.strip().lower() for l in read(os.path.join(HERE, 'kb_only_topics.txt')).split('\n') if l.strip() and not l.startswith('#')}
    kb = kb_without(kb, kb_only | (nova2 if max(gens) < 2 else set()))
    kbq = 'local kbText = [==[\n' + '\n'.join(q.lower() for q in re.findall(r'(?m)^you: [^\n]*', kb)) + '\n]==]\n'

    main_src = read(os.path.join(ROOT, 'nova_main.lua'))
    caps_lua = caps_table(kb, main_src)
    a_end = section_start(main_src, 'knowledge base index (TF-IDF)')
    b_start = section_start(main_src, 'math tools (calculator CAS engine)')
    b_end = section_start(main_src, 'chat state')
    part_a = main_src[:a_end]
    part_a = re.sub(r'local jokes = \{.*?\n\}\n', '', part_a, flags=re.S)
    part_a = re.sub(r'local funFacts = \{.*?\n\}\n', '', part_a, flags=re.S)
    part_b = main_src[b_start:b_end]
    if CAS_OLD not in part_b:
        sys.exit('cas() in nova_main.lua has changed; update build_nova_llm.py')
    part_b = part_b.replace(CAS_OLD, CAS_NEW)
    part = read(os.path.join(HERE, 'nova_llm_part.lua'))
    lcas = read(os.path.join(HERE, 'lcas.lua'))

    persona_lua = ''
    if a.persona:
        pf = os.path.join(HERE, 'personas', a.persona + '.lua')
        if not os.path.exists(pf):
            sys.exit('missing ' + pf)
        persona_lua = 'do\n' + read(os.path.join(HERE, 'personas', '_lib.lua')) + 'end\ndo\n' + read(pf) + 'end\n'

    header = ('-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.\n'
              '-- Brains in this pack: %s. Each is a character-level GRU network trained on a PC and stored\n'
              '-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.\n'
              '-- The answers themselves are not stored in this file. Effort 2/3 use beam search.\n'
              '-- Tools: the calculator\'s CAS for math (or Nova\'s own math engine without one), lookup tables, templates for poems/stories.\n'
              'platform.apiLevel = "2.0"\nlocal NOVA_VERSION = "%s"\n' % (', '.join(names), version))
    if a.persona:
        header = header.replace('platform.apiLevel', '-- Joke version: the %s persona (llm/personas/%s.lua).\nplatform.apiLevel' % (a.persona, a.persona), 1)
    out_all = (header + persona_lua + brains_lua + has_more + topic_gen + kbq + caps_lua + part_a + lcas + part_b + part).replace('\r\n', '\n')
    if ']]>' in out_all:
        sys.exit('script contains ]]>')
    out_dir = os.path.join(ROOT, a.outdir) if a.outdir else ROOT
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, a.name + '.lua')
    with open(out, 'w', encoding='utf-8', newline='') as f:
        f.write(out_all)
    print('lua: %s (%d KB), brains: %s, default: %s' % (os.path.relpath(out, ROOT), round(len(out_all) / 1024), ', '.join(names), names[brains.index(default)]))
    subprocess.run([sys.executable, os.path.join(ROOT, 'lua2tns.py'), '--build', out], check=True, stdout=subprocess.DEVNULL)


if __name__ == '__main__':
    main()
