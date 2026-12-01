"""make_wordbank.py - regenerates WORDBANK.md, the readable list of everything Nova learned.

Usage (from the main folder): python3 llm/make_wordbank.py
Reads llm/data3.tsv (Nova 2: Nova 1's topics plus new ones, marked "Nova 2") and the
synonym and stop-word lists in nova_main.lua.
"""
import os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(name):
    with open(os.path.join(ROOT, name), encoding='utf-8') as f:
        return f.read()


def rows(name):
    return [l.split('\t') for l in read(name).split('\n') if l.strip()]


nova1 = {r[0] for r in rows('llm/data2.tsv')}
data = rows('llm/data3.tsv')
topics, order = {}, []
for k, w, a in data:
    base = k[:-2] if k.endswith(' +') else k
    if base not in topics:
        topics[base] = {'w': [], 'a': [], 'more': []}
        order.append(base)
    t = topics[base]
    if k.endswith(' +'):
        t['more'].append(a)
    else:
        t['w'] += [x for x in w.split('|') if x not in t['w']]
        t['a'].append(a)

src = read('nova_main.lua')
stop = ' '.join(re.findall(r'"([^"]*)"', re.search(r'for w in \((.*?)\):gmatch', src, re.S).group(1))).split()
groups = {}
for a, b in re.findall(r'(\w+) = "(\w+)"', re.search(r'local syn = \{(.*?)\n\}', src, re.S).group(1)):
    if a != b:
        groups.setdefault(b, []).append(a)

real = [t for t in order if t != 'none']
new = [t for t in real if t not in nova1]
md = ['# Nova word bank\n',
      'This is everything Nova LLM was trained on, written out so you can read it. '
      'It is generated from `llm/data3.tsv`, the file the Nova 2 brains are trained on, by `llm/make_wordbank.py`. '
      'Nova 1 learned the same topics except the ones marked **(Nova 2)**, from `llm/data2.tsv`. '
      'The Tiny and Small brains learn just the first sentence of each answer (`data_short.tsv` and `data3_short.tsv`). '
      'The synonym and stop-word lists come from `nova_main.lua`, which Nova uses to match your question to a topic.\n',
      '- **Topics:** %d (%d of them new in Nova 2)\n- **Question wordings:** %d\n- **Training rows:** %d\n'
      % (len(real), len(new), sum(len(topics[t]['w']) for t in real), len(data)),
      '## Synonyms\n\nWhen you type a word on the left, Nova reads it as the word on the right.\n\n| You type | Nova reads |\n|---|---|']
md += ['| %s | %s |' % (', '.join(al), b) for b, al in groups.items()]
md.append('\n## Stop words\n\nNova ignores these words when it matches your question to a topic.\n\n' + ', '.join(stop) + '\n')
md.append('## Topics\n')
for i, t in enumerate(real, 1):
    d = topics[t]
    md.append('### %d. %s%s\n' % (i, t, ' (Nova 2)' if t in new else ''))
    md.append('**Ways to ask:** ' + '; '.join(d['w']) + '\n')
    md += ['**Answer:** ' + a + '\n' for a in d['a']]
    md += ['**More (`more`):** ' + a + '\n' for a in d['more']]
if 'none' in topics:
    d = topics['none']
    md.append("## Questions Nova can't answer\n\nNova was trained to say it doesn't know for questions like these.\n")
    md += ['- **%s** → %s' % (w, a) for w, a in zip(d['w'], d['a'])]
with open(os.path.join(ROOT, 'WORDBANK.md'), 'w', encoding='utf-8') as f:
    f.write('\n'.join(md) + '\n')
print('WORDBANK.md: %d topics, %d new in Nova 2' % (len(real), len(new)))
