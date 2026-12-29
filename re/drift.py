#!/usr/bin/env python3
"""Compare the methods Sovereign hooks between two TikTok builds.

  drift.py <old MusicallyCore> <new MusicallyCore> <source dir>

verify.py answers "does this selector still exist". This answers the question
that crashes phones: "does it still take and return the same things".
"""
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tkdis import Image


def hooks(src):
    """{(class, selector with +/-): file} for every method inside a %hook block."""
    out = {}
    for path in sorted(glob.glob(os.path.join(src, '*.x'))):
        cls = None
        for line in open(path, encoding='utf-8'):
            m = re.match(r'\s*%hook\s+(\S+)', line)
            if m:
                cls = m.group(1)
            elif re.match(r'\s*%end', line):
                cls = None
            m = re.match(r'\s*([-+])\s*\([^)]*\)\s*(.+?)\s*(\{.*|;.*)?$', line)
            if cls and m and '%new' not in line:
                body = m.group(2)
                parts = re.findall(r'([A-Za-z_][A-Za-z0-9_]*)?:\s*\(', body)
                sel = ''.join(p + ':' for p in parts) if parts else re.match(r'\w+', body).group(0)
                out[(cls, m.group(1) + sel)] = os.path.basename(path)
    return out


def types(path, want):
    classes, got = {c for c, _ in want}, {}
    for c, p, n, t, _ in Image(path).all_methods():
        if c in classes and n and (c, p + n) in want:
            got[(c, p + n)] = t
    return got


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    want = hooks(sys.argv[3])
    old, new = types(sys.argv[1], want), types(sys.argv[2], want)
    same = [k for k in want if k in old and old[k] == new.get(k)]
    print('%d hooks, %d unchanged' % (len(want), len(same)))
    for k in sorted(want):
        if k not in same:
            print('%-22s %s %s\n    old %s\n    new %s' % (want[k], k[0], k[1], old.get(k), new.get(k)))
