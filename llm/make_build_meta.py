"""make_build_meta.py - writes llm/build_meta.json, the few facts the pack builds need from the
private training data (not published): which topics have a 'tell me more' answer (HASMORE), the
topics only Nova 2 learned (TOPIC_GEN) and each brain's epoch count from its training log.
Only works with the training data present. Usage (from the main folder): python3 llm/make_build_meta.py
"""
import glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))


def keys(name):
    path = os.path.join(HERE, name)
    if not os.path.exists(path):
        sys.exit('missing %s (training data is not published)' % path)
    with open(path, encoding='utf-8-sig', newline='') as f:
        return [l.split('\t')[0] for l in f.read().replace('\r', '').split('\n') if l.strip()]


k2, k3 = keys('data2.tsv'), keys('data3.tsv')
old = set(k2)
more1, more2 = [], []
for k in k2:
    if k.endswith(' +') and k[:-2] not in more1:
        more1.append(k[:-2])
more2 = list(more1)
for k in k3:
    if k.endswith(' +') and k[:-2] not in more2:
        more2.append(k[:-2])
epochs = {}
for log in sorted(glob.glob(os.path.join(HERE, 'train_*.log'))):
    with open(log, encoding='utf-8-sig', newline='') as f:
        epochs[re.match(r'train_(.*)\.log$', os.path.basename(log)).group(1)] = \
            sum(1 for l in f.read().replace('\r', '').split('\n') if l.startswith('epoch '))
meta = {'hasmore_gen1': more1, 'hasmore_gen2': more2,
        'topic_gen2': [k for k in dict.fromkeys(k3) if k not in old and not k.endswith(' +')],
        'epochs': epochs}
with open(os.path.join(HERE, 'build_meta.json'), 'w', encoding='utf-8', newline='\n') as f:
    json.dump(meta, f, indent=1, ensure_ascii=False)
    f.write('\n')
print('wrote llm/build_meta.json')
