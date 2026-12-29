import re, sys, os, collections
cd = sys.argv[1]; srcdir = sys.argv[2]
sel = {}; sup = {}
for line in open(cd):
    head, _, rest = line.partition(' | ')
    cls, _, s = head.partition(' : ')
    cls = cls.strip()
    if s.strip(): sup[cls] = s.strip()
    else: sup.setdefault(cls, '')
    sel.setdefault(cls, set()).update(t for t in rest.split() if t[:1] in '-+')
def has(cls, s, depth=0):
    while cls and depth < 30:
        if s in sel.get(cls, ()): return True
        cls = sup.get(cls); depth += 1
    return False
mdecl = re.compile(r'^\s*([-+])\s*\(([^)]*)\)\s*(.+?)\s*\{?\s*$')
res = []
for fn in sorted(os.listdir(srcdir)):
    if not fn.endswith('.x'): continue
    cur = None; new = False
    for i, line in enumerate(open(os.path.join(srcdir, fn)), 1):
        st = line.strip()
        if st.startswith('%hook '): cur = st.split()[1]; continue
        if st.startswith('%end'): cur = None; continue
        if st.startswith('%new'): new = True; continue
        if not cur or not st or st.startswith('//'): continue
        m = mdecl.match(line)
        if not m: continue
        kind, _rt, body = m.groups()
        body = body.split('{')[0].strip()
        parts = re.findall(r'(\w+)\s*:', body)
        s = (''.join(p + ':' for p in parts)) if parts else body.split()[0] if body else ''
        s = kind + s
        if new: new = False; continue
        if not s or not re.match(r'^[-+][A-Za-z_][A-Za-z0-9_:]*$', s): continue
        ok_cls = cur in sel
        ok_sel = has(cur, s) if ok_cls else False
        res.append((fn, i, cur, s, ok_cls, ok_sel))
bad_cls = [r for r in res if not r[4]]
bad_sel = [r for r in res if r[4] and not r[5]]
good  = [r for r in res if r[5]]
print("TOTAL hooked methods: %d   OK: %d   missing-class: %d   missing-selector: %d" % (len(res), len(good), len(bad_cls), len(bad_sel)))
print("\n===== CLASS NOT FOUND =====")
for c, g in collections.Counter(r[2] for r in bad_cls).most_common():
    print("  %-46s %d hooks  (%s)" % (c, g, ', '.join(sorted({r[0] for r in bad_cls if r[2]==c}))))
print("\n===== CLASS OK BUT SELECTOR NOT IMPLEMENTED =====")
for fn, i, c, s, _, _ in bad_sel:
    print("  %-28s:%-5d %-44s %s" % (fn, i, c, s))
