"""make_data3.py - makes Nova 2's training data from Nova 1's and llm/nova2_topics.tsv.

Usage (from the main folder): python3 llm/make_data3.py
  - data3.tsv        = data2.tsv plus the new topics (full answers, and "more" rows)
  - data3_short.tsv  = data_short.tsv plus the new topics' first sentences
  - nova_kb.lua      gets the new topics too (school ones before the chat marker,
                     chat ones at the end), so the topic index and rule-based Nova know them.
Running it again changes nothing.
"""
import os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MORE = 'tell me more|more|more details|go on|explain more|elaborate'


def read(p):
    with open(p, encoding='utf-8', newline='') as f:
        return f.read()


def write(p, s):
    with open(p, 'w', encoding='utf-8', newline='') as f:
        f.write(s)


def first_sentence(s):
    m = re.search(r'[.!?](?=\s)', s)
    return s[:m.end()] if m else s


def main():
    topics = []
    for line in read(os.path.join(HERE, 'nova2_topics.tsv')).split('\n'):
        if not line or line.startswith('#'):
            continue
        section, words, answer = line.split('\t')
        qs = [q.strip().lower() for q in words.split('|')]
        main_a, _, more = (p.strip() for p in answer.partition(' ## '))
        topics.append((section, qs, answer, main_a, more))

    full, short = [], []
    for _, qs, _, main_a, more in topics:
        full.append('%s\t%s\t%s' % (qs[0], '|'.join(qs), main_a.lower()))
        if more:
            full.append('%s +\t%s\t%s' % (qs[0], MORE, more.lower()))
        short.append('%s\t%s\t%s' % (qs[0], '|'.join(qs), first_sentence(main_a).lower()))
    for src, dst, rows in (('data2.tsv', 'data3.tsv', full), ('data_short.tsv', 'data3_short.tsv', short)):
        base = read(os.path.join(HERE, src)).rstrip('\n').split('\n')
        write(os.path.join(HERE, dst), '\n'.join(base + rows) + '\n')

    # the topic index: add each new topic to nova_kb.lua once
    kb_path = os.path.join(ROOT, 'nova_kb.lua')
    kb = read(kb_path)
    have = {q.split('|')[0].strip().lower() for q in re.findall(r'(?m)^you: (.*)$', kb)}
    school = ''.join('you: %s\nbot: %s\n' % (' | '.join(qs), a) for s, qs, a, _, _ in topics if s == 'school' and qs[0] not in have)
    chat = ''.join('you: %s\nbot: %s\n' % (' | '.join(qs), a) for s, qs, a, _, _ in topics if s == 'chat' and qs[0] not in have)
    if school:
        kb = kb.replace('you: __chat__\n', school + 'you: __chat__\n', 1)
    if chat:
        i = kb.rindex(']==]')
        kb = kb[:i] + chat + kb[i:]
    write(kb_path, kb)
    print('%d new topics: data3.tsv %d rows, data3_short.tsv %d rows' % (len(topics), len(full), len(short)))


if __name__ == '__main__':
    main()
