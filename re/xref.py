#!/usr/bin/env python3
"""Which methods use a selector?

  xref.py <binary> selector [selector ...]

Scans the code for loads of the selector's reference (adrp + ldr) and names the
method each one falls in. The outliner hoists many loads into shared helpers, so
calls into those are followed up to three levels ("via"). Block bodies and
functions with no symbol show up under the nearest method before them, with a
large +offset: treat those as "near here", not as a fact. Needs numpy.
"""
import bisect
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tkdis import Image

CHUNK = 1 << 24


def signed(v, bits):
    return np.where(v & (1 << (bits - 1)), v - (1 << bits), v)


def main(path, wanted):
    im, refs = Image(path), {}
    for a, b in im.section('__objc_selrefs'):
        for p in range(a, b, 8):
            n = im.cstr(im.deref(p))
            if n in wanted:
                refs[p] = n
    for n in sorted(set(wanted) - set(refs.values())):
        print('no such selector: ' + n)
    if not refs:
        return
    imps = sorted((i, '%s[%s %s]' % (p, c, n)) for c, p, n, _, i in im.all_methods() if i)
    keys = [i for i, _ in imps]

    def owner(a):
        k = bisect.bisect_right(keys, a) - 1
        return (imps[k][1], a - keys[k]) if k >= 0 else ('?', 0)

    base, end = max(im.section('__text'), key=lambda s: s[1] - s[0])
    code = np.frombuffer(im.mm, dtype='<u4', count=(end - base) // 4, offset=im.off(base))
    pages = {}
    for r, n in refs.items():
        pages.setdefault(r >> 12, []).append((r & 0xfff, n))
    hits = []
    for st in range(0, len(code), CHUNK):
        w = code[st:st + CHUNK]
        m = np.nonzero((w & 0x9f000000) == 0x90000000)[0]
        ins = w[m].astype(np.int64)
        page = (((st + m) * 4 + base) >> 12) + signed(((ins >> 29) & 3) | (((ins >> 5) & 0x7ffff) << 2), 21)
        ok = np.isin(page, list(pages))
        for idx, pg in zip(m[ok], page[ok]):
            i = st + int(idx)
            reg = int(code[i]) & 31
            for x in map(int, code[i + 1:i + 5]):
                if x & 0xffc00000 == 0xf9400000 and (x >> 5) & 31 == reg:
                    hits += [(n, i * 4 + base) for o, n in pages[int(pg)] if o == ((x >> 10) & 0xfff) * 8]
                    break
    out = set()
    level = {}
    for n, a in hits:
        name, far = owner(a)
        out.add((n, 'load', '%s +0x%x' % (name, far)))
        for d in (0, 4, 8):
            level[a - d] = n
    seen = set()
    for _ in range(3):
        targets, found = np.array(sorted(level), dtype=np.int64), []
        for st in range(0, len(code), CHUNK):
            w = code[st:st + CHUNK]
            m = np.nonzero((w & 0x7c000000) == 0x14000000)[0]
            t = ((st + m) + signed((w[m] & 0x3ffffff).astype(np.int64), 26)) * 4 + base
            ok = np.isin(t, targets)
            found += [(int((st + a) * 4 + base), int(b)) for a, b in zip(m[ok], t[ok])]
        nxt = {}
        for a, t in found:
            if a in seen:
                continue
            seen.add(a)
            name, far = owner(a)
            if far < 0x2000:
                out.add((level[t], 'via', '%s +0x%x' % (name, far)))
            elif not int(code[(a - base) // 4]) >> 31:
                nxt[a] = nxt[a - 4] = level[t]
        level = nxt
        if not level:
            break
    for n, how, where in sorted(out):
        print('%-34s %-5s %s' % (n, how, where))


if __name__ == '__main__':
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], set(sys.argv[2:]))
