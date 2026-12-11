#!/usr/bin/env python3
"""Self-test for a trial-3 chapter file (docs/civ10_ch1_base_additional_v3.json).

Checks that the file agrees with itself, with no model involved:
  - every `sayings` text passes its own `mustSay` anchors,
  - every `negatives` text FAILS them (a near miss must not tick),
  - every misconception `wrongSayings` text fires its trigger and `notWrong` does not,
  - every link saying has a causal connector and every link negative has none,
Note: `relevance` is an answer-level test (a whole answer must contain one of the words), so it
is not checked on single sentences; test it on real answers.
Anchors match at the start of a word (so "act" matches "acts" but not "fact").
Usage: python3 -I Tools/validate_chapter_v3.py docs/civ10_ch1_base_additional_v3.json
"""
import json, re, sys

def has(text, anchor):
    # an anchor ending in a space must match a whole word ("so " but not "some")
    whole = anchor.endswith(' ')
    pat = r'(?<![a-z0-9])' + re.escape(anchor.strip()) + (r'(?![a-z0-9])' if whole else '')
    return re.search(pat, text.lower()) is not None

def groups_ok(text, groups):
    return all(any(has(text, a) for a in g) for g in groups)

def clauses(text):
    return [c for c in re.split(r'[.;,:]| while | whereas | but | and ', text.lower()) if c.strip()]

def misc_fires(m, text):
    if any(has(text, u) for u in m.get('unless', [])):
        return False
    return any(any(groups_ok(c, t) for c in clauses(text)) for t in m['triggers'])

def main(path):
    d = json.load(open(path))
    conn = d['connectors']
    bad = []; n = dict(sayings=0, negatives=0, wrong=0, notwrong=0, links=0)
    for c in d['concepts']:
        items = list(c['base']['checks']) + [i for i in c['additional']['items'] if 'mustSay' in i]
        for ch in items:
            for s in ch.get('sayings', []):
                n['sayings'] += 1
                if not groups_ok(s, ch['mustSay']): bad.append(('saying fails anchors', ch['id'], s))
            for s in ch.get('negatives', []):
                n['negatives'] += 1
                if groups_ok(s, ch['mustSay']): bad.append(('negative passes anchors', ch['id'], s))
        for m in c['base']['misconceptions']:
            for s in m['wrongSayings']:
                n['wrong'] += 1
                if not misc_fires(m, s): bad.append(('wrongSaying does not fire', m['id'], s))
            n['notwrong'] += 1
            if misc_fires(m, m['notWrong']): bad.append(('notWrong fires', m['id'], m['notWrong']))
        for l in c['base']['links'] + c['additional']['links']:
            if 'saying' not in l: continue
            n['links'] += 1
            if not any(has(l['saying'], k) for k in conn): bad.append(('link saying has no connector', l['id'], l['saying']))
            if any(has(l['negative'], k) for k in conn): bad.append(('link negative has a connector', l['id'], l['negative']))
    print(n)
    for b in bad: print('PROBLEM:', *b)
    print('problems:', len(bad))
    return 1 if bad else 0

if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
