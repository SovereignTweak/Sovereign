#!/usr/bin/env python3
"""Write the list the Health screen checks: every hook, and the switches it serves.

  hooklist.py <source dir>            print it
  hooklist.py <source dir> --write    save it as Settings/SovHomeHooks.h
  hooklist.py <source dir> --check    fail if the saved list is out of date

make does --write before every build. tests/home_test.m fails while the list is
out of date. One hook per line: file|class|selector|switch keys it reads.
"""
import glob
import os
import re
import sys

OUT = 'Settings/SovHomeHooks.h'


def getters(src):
    """{'hideAds': 'sov_ads'} for every switch SovereignManager has a method for."""
    text = open(os.path.join(src, 'SovereignManager.m'), encoding='utf-8').read()
    return dict(re.findall(r'^\+ \(BOOL\)(\w+)\s*\{\s*return \[[^\n;]*boolForKey:@"(\w+)"\]', text, re.M))


def helpers(text, keys):
    """Switches read by the plain C functions of a file, so a hook that calls one gets them too."""
    out = {}
    for m in re.finditer(r'^static [^\n;=]*?(\w+)\([^;{]*\)\s*\{(.*?)^\}', text, re.M | re.S):
        out[m.group(1)] = found(m.group(2), keys)
    return out


def found(body, keys, funcs=None):
    out = set(re.findall(r'(?:on:|boolForKey:|sovHideElementView\(self, )@"(\w+)"', body))
    out |= {keys[g] for g in re.findall(r'\[SovereignManager (\w+)\]', body) if g in keys}
    for f, k in (funcs or {}).items():
        if re.search(r'\b%s\(' % f, body):
            out |= k
    return out


def hooks(src):
    keys = getters(src)
    for path in sorted(glob.glob(os.path.join(src, '*.x'))):
        text = open(path, encoding='utf-8').read()
        funcs = helpers(text, keys)
        for block in re.finditer(r'^%hook[ \t]+(\S+)(.*?)^%end', text, re.M | re.S):
            cls, body = block.group(1), block.group(2)
            heads = list(re.finditer(r'^\s*(%new\s*(?:\([^\n]*?\))?\s*)?([-+])\s*\(([^\n]*)$', body, re.M))
            new = [h for h in heads]
            for i, h in enumerate(new):
                before = body[:h.start()].rstrip()
                if h.group(1) or before.endswith('%new'):
                    continue
                sig = re.sub(r'\{.*', '', body[h.start(2):h.end()]).split('//')[0].strip()
                sig = re.sub(r'^([-+])\s*\((?:[^()]|\([^()]*\))*\)\s*', r'\1', sig)
                parts = re.findall(r'(\w+)\s*:', re.sub(r'\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)', '()', sig))
                sel = sig[0] + (''.join(p + ':' for p in parts) if parts else re.match(r'\w+', sig[1:].strip()).group(0))
                end = new[i + 1].start() if i + 1 < len(new) else len(body)
                yield os.path.basename(path), cls, sel, sorted(found(body[h.end(2):end], keys, funcs))


def render(src):
    rows = ['"%s|%s|%s|%s",' % (f, c, s, ','.join(k)) for f, c, s, k in hooks(src)]
    return '// Written by re/hooklist.py. Do not edit.\n' + '\n'.join(rows) + '\n'


if __name__ == '__main__':
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    root, text = sys.argv[1], render(sys.argv[1])
    path = os.path.join(root, OUT)
    if '--write' in sys.argv:
        # Untouched when nothing changed, so a build has nothing to redo.
        if not os.path.exists(path) or open(path, encoding='utf-8').read() != text:
            open(path, 'w', encoding='utf-8').write(text)
            print('%d hooks written to %s' % (text.count('\n') - 1, path))
    elif '--check' in sys.argv:
        if not os.path.exists(path) or open(path, encoding='utf-8').read() != text:
            sys.exit('%s is out of date: python3 re/hooklist.py . --write' % OUT)
    else:
        sys.stdout.write(text)
