"""Scrape 'Class : Super | -sel +sel' out of an SDK's ObjC headers so the
verifier knows UIKit/Foundation/CoreMotion/... classes too. Declarations that
span several lines are handled by working on whole @interface blocks."""
import os, re, sys, collections
root = sys.argv[1]
blk  = re.compile(r'@interface\s+([A-Za-z_]\w*)\s*(\([^)]*\))?\s*(?::\s*([A-Za-z_]\w*))?(.*?)@end', re.S)
meth = re.compile(r'^\s*([-+])\s*\(([^)]*)\)\s*(.+?);', re.M | re.S)
prop = re.compile(r'@property\s*(\([^)]*\))?\s*(.*?);', re.S)
cmt1 = re.compile(r'/\*.*?\*/', re.S); cmt2 = re.compile(r'//[^\n]*')
sel = collections.defaultdict(set); sup = {}
for dirpath, _dn, fns in os.walk(root):
    for fn in fns:
        if not fn.endswith('.h'): continue
        try: txt = open(os.path.join(dirpath, fn), errors='ignore').read()
        except OSError: continue
        txt = cmt2.sub('', cmt1.sub('', txt))
        for name, _cat, superc, body in blk.findall(txt):
            sel[name]
            if superc: sup.setdefault(name, superc)
            sup.setdefault(name, '')
            for kind, _rt, decl in meth.findall(body):
                decl = ' '.join(decl.split())
                parts = re.findall(r'(\w+)\s*:', decl)
                s = ''.join(p + ':' for p in parts) if parts else decl.split()[0] if decl.split() else ''
                if re.match(r'^[A-Za-z_][\w:]*$', s): sel[name].add(kind + s)
            for attrs, decl in prop.findall(body):
                attrs = attrs or ''
                decl = ' '.join(decl.split())
                m = re.search(r'([A-Za-z_]\w*)\s*(?:API_|NS_|__|$)', decl[::-1])
                names = re.findall(r'([A-Za-z_]\w*)', decl)
                if not names: continue
                pname = None
                for cand in names:
                    if cand.isupper() or cand.startswith('API') or cand.startswith('NS_'): continue
                    pname = cand
                # last plain identifier before any attribute macro
                toks = re.split(r'\bAPI_|\bNS_|\b__attribute', decl)[0]
                ids = re.findall(r'([A-Za-z_]\w*)', toks)
                if ids: pname = ids[-1]
                if not pname: continue
                g = re.search(r'getter\s*=\s*(\w+)', attrs)
                sel[name].add('-' + (g.group(1) if g else pname))
                if 'readonly' not in attrs:
                    st = re.search(r'setter\s*=\s*(\w+:)', attrs)
                    sel[name].add('-' + (st.group(1) if st else 'set' + pname[0].upper() + pname[1:] + ':'))
for c in sorted(sel):
    print("%s : %s | %s" % (c, sup.get(c, ''), ' '.join(sorted(sel[c]))))
