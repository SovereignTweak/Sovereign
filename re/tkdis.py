#!/usr/bin/env python3
"""Disassemble ObjC methods from TikTok's MusicallyCore with names filled in.

  tkdis.py <binary> Class::sel1,sel2: [Class2::sel ...]     whole methods
  tkdis.py <binary> @0x17dc5838 [@0x...]                    raw addresses (blocks)
  add --brief to keep only selectors, classes, strings, compares and branches

Needs capstone. MusicallyCore is built with the outliner on, so most methods
are a chain of tiny shared helpers. Two shapes matter and both are followed:
  adr x16, next ; b helper     a call that comes back through "br x16"
  bl helper                    helper sets x1 to a selector, then tail-calls
Helper bodies print indented with "|". Imports (objc_msgSend and friends) are
named through the chained-fixup table, so nothing here is tied to one version.
"""
import bisect
import mmap
import struct
import sys

import capstone

M36 = (1 << 36) - 1


class Image:
    def __init__(self, path):
        self.f = open(path, 'rb')
        self.mm = mm = mmap.mmap(self.f.fileno(), 0, access=mmap.ACCESS_READ)
        ncmds, = struct.unpack_from('<I', mm, 16)
        off, self.segs, self.sects, fix = 32, [], [], None
        for _ in range(ncmds):
            cmd, size = struct.unpack_from('<II', mm, off)
            if cmd == 0x19:
                vm, vs, fo, fs = struct.unpack_from('<QQQQ', mm, off + 24)
                self.segs.append((vm, vs, fo, fs))
                for i in range(struct.unpack_from('<I', mm, off + 64)[0]):
                    so = off + 72 + 80 * i
                    a, s = struct.unpack_from('<QQ', mm, so + 32)
                    self.sects.append((a, a + s, mm[so:so + 16].rstrip(b'\0').decode()))
            elif cmd == 0x80000034:
                fix = struct.unpack_from('<I', mm, off + 8)[0]
            off += size
        self.segs.sort()
        self.starts = [s[0] for s in self.segs]
        self.imports = self._imports(fix) if fix else []
        self.md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
        self.stubs, self.names = {}, {}

    def _imports(self, base):
        mm = self.mm
        _, _, io, so, n, fmt, _ = struct.unpack_from('<7I', mm, base)
        out = []
        for i in range(n):
            if fmt == 1:
                noff = struct.unpack_from('<I', mm, base + io + 4 * i)[0] >> 9
            elif fmt == 2:
                noff = struct.unpack_from('<I', mm, base + io + 8 * i)[0] >> 9
            else:
                noff = struct.unpack_from('<Q', mm, base + io + 16 * i)[0] >> 32
            e = mm.find(b'\0', base + so + noff)
            out.append(mm[base + so + noff:e].decode('utf-8', 'replace'))
        return out

    # --- addresses ---------------------------------------------------------
    def off(self, v):
        i = bisect.bisect_right(self.starts, v) - 1
        if i < 0:
            return None
        vm, _, fo, fs = self.segs[i]
        return fo + v - vm if v - vm < fs else None

    def raw(self, v):
        f = self.off(v)
        return None if f is None else struct.unpack_from('<Q', self.mm, f)[0]

    def deref(self, v):
        r = self.raw(v)
        return None if not r or r >> 63 else (r & M36) or None

    def bound(self, v):
        """Name of the import a pointer slot is bound to."""
        r = self.raw(v)
        if r and r >> 63 and (r & 0xffffff) < len(self.imports):
            return self.imports[r & 0xffffff]

    def cstr(self, v):
        f = self.off(v) if v else None
        if f is None:
            return None
        e = self.mm.find(b'\0', f, f + 400)
        return self.mm[f:e].decode('utf-8', 'replace') if e > 0 else None

    def sect(self, v):
        return next((n for a, b, n in self.sects if a <= v < b), None)

    def section(self, name):
        return [(a, b) for a, b, n in self.sects if n == name]

    # --- objc metadata -----------------------------------------------------
    def clsname(self, cv):
        r = self.raw(cv + 32) if cv else None
        return None if not r or r >> 63 else self.cstr(self.deref(((r & M36) & ~7) + 24))

    def _mlist(self, v, pre):
        f = self.off(v) if v else None
        if f is None:
            return
        ent, n = struct.unpack_from('<II', self.mm, f)
        small, size = ent & 0x80000000, ent & 0xffff
        for i in range(n):
            e = v + 8 + i * size
            if small:
                a, b, c = struct.unpack_from('<iii', self.mm, self.off(e))
                yield pre, self.cstr(self.deref(e + a) or e + a), self.cstr(e + 4 + b), e + 8 + c
            else:
                yield pre, self.cstr(self.deref(e)), self.cstr(self.deref(e + 8)), self.deref(e + 16)

    def methods(self, cv):
        for v, pre in ((cv, '-'), (self.deref(cv), '+')):
            r = self.raw(v + 32) if v else None
            if r and not r >> 63:
                yield from self._mlist(self.deref(((r & M36) & ~7) + 32), pre)

    def all_methods(self):
        """(class, +/-, selector, types, imp) for every class and category."""
        for a, b in self.section('__objc_classlist'):
            for p in range(a, b, 8):
                cv = self.deref(p)
                nm = self.clsname(cv) if cv else None
                if nm:
                    for m in self.methods(cv):
                        yield (nm,) + m
        for a, b in self.section('__objc_catlist'):
            for p in range(a, b, 8):
                cat = self.deref(p)
                nm = self.clsname(self.deref(cat + 8)) if cat else None
                if nm:
                    for q, pre in ((16, '-'), (24, '+')):
                        for m in self._mlist(self.deref(cat + q), pre):
                            yield (nm,) + m

    # --- naming ------------------------------------------------------------
    def describe(self, v):
        s = self.sect(v)
        if s == '__objc_selrefs':
            return '@selector(%s)' % self.cstr(self.deref(v))
        if s in ('__objc_classrefs', '__objc_superrefs'):
            return 'class %s' % (self.clsname(self.deref(v)) or self.bound(v))
        if s == '__cfstring':
            return '@"%s"' % self.cstr(self.deref(v + 16))
        if s in ('__cstring', '__objc_methname'):
            return '"%s"' % self.cstr(v)
        if s == '__objc_ivar':
            return 'ivar+%d' % struct.unpack_from('<i', self.mm, self.off(v))[0]
        return self.bound(v) or s or ''

    def stub(self, t):
        """Name for a branch target that is an import stub or objc_msgSend stub."""
        if t not in self.stubs:
            name, regs = None, {}
            if self.sect(t) in ('__stubs', '__objc_stubs', '__auth_stubs'):
                f = self.off(t)
                for i in self.md.disasm(self.mm[f:f + 16], t):
                    o = i.op_str.split(', ')
                    if i.mnemonic == 'adrp':
                        regs[o[0]] = int(o[1][1:], 16)
                    elif i.mnemonic == 'ldr' and o[1].strip('[]') in regs:
                        a = regs[o[1].strip('[]')] + (int(o[2].strip('#]'), 16) if len(o) > 2 else 0)
                        name = self.bound(a) or 'objc_msgSend ' + self.describe(a)
                        break
            self.stubs[t] = name
        return self.stubs[t]

    def ins(self, pc):
        f = self.off(pc)
        return next(self.md.disasm(self.mm[f:f + 4], pc), None)

    def tiny(self, t):
        f = self.off(t)
        return f is not None and any(i.mnemonic in ('ret', 'br', 'b')
                                     for i in self.md.disasm(self.mm[f:f + 40], t))

    def dis(self, v, out, limit=260, depth=0, regs=None):
        regs = {} if regs is None else regs
        pc = far = v
        end = v + limit * 4
        for _ in range(limit):
            i = self.ins(pc)
            if i is None:
                return
            o, m, nxt, note, inline = i.op_str.split(', '), i.mnemonic, pc + 4, '', None
            if m in ('adrp', 'adr'):
                regs[o[0]] = int(o[1][1:], 16)
            elif m == 'add' and len(o) == 3 and o[2][0] == '#' and o[1] in regs:
                regs[o[0]] = regs[o[1]] + int(o[2][1:], 16)
                note = self.describe(regs[o[0]])
            elif m in ('ldr', 'ldrsw') and '[' in i.op_str and i.op_str.endswith(']'):
                b = o[1].strip('[]')
                if b in regs and (len(o) == 2 or o[2][0] == '#'):
                    note = self.describe(regs[b] + (int(o[2].strip('#]'), 16) if len(o) > 2 else 0))
                    if note.startswith('@sel') and o[0] == 'x1':
                        regs['sel'] = note
                regs.pop(o[0], None)
            elif m in ('bl', 'b'):
                t = int(o[0][1:], 16)
                note = self.stub(t) or self.names.get(t) or ''
                if note == '_objc_msgSend':
                    note += ' ' + str(regs.get('sel', ''))
                elif not note and depth < 4 and not v <= t < end:
                    if m == 'b':
                        inline = (t, regs.get('x16'))
                    elif self.tiny(t):
                        inline = (t, nxt)
            out.append((depth, pc, m, i.op_str, note))
            if m == 'br' and depth:
                return
            if inline:
                regs.pop('x16', None)
                self.dis(inline[0], out, 40, depth + 1, regs)
                regs.pop('x16', None)
                if inline[1] is not None:
                    pc = inline[1]
                    continue
            if m[:2] in ('b.', 'cb', 'tb') or m == 'b':
                t = int(o[-1][1:], 16)
                if v <= t < end:
                    far = max(far, t)
            if m in ('ret', 'b', 'brk') and pc >= far:
                return
            pc = nxt


def show(rows, brief):
    for depth, pc, m, ops, note in rows:
        if brief:
            branch = m[:2] in ('b.', 'cb', 'tb') or m in ('cmp', 'csel', 'cset', 'ret')
            if not (branch or note.startswith(('@', '"', 'class', 'ivar')) or 'selector' in note):
                continue
        print('  %s%x  %-6s %-30s %s' % ('  | ' * depth, pc, m, ops, '; ' + note if note else ''))


def main(argv):
    brief = '--brief' in argv
    argv = [a for a in argv if a != '--brief']
    if len(argv) < 2:
        sys.exit(__doc__)
    im, want = Image(argv[0]), {}
    for a in argv[1:]:
        if not a.startswith('@'):
            c, _, s = a.partition('::')
            want.setdefault(c, set()).update(s.split(','))
    jobs = [(a, int(a[1:], 16)) for a in argv[1:] if a.startswith('@')]
    if want:
        for c, p, n, t, imp in im.all_methods():
            if c in want:
                im.names[imp] = '%s[%s %s]' % (p, c, n)
                if n in want[c]:
                    want[c].discard(n)
                    jobs.append(('%s[%s %s]  %s' % (p, c, n, t), imp))
        for c, left in want.items():
            for n in left:
                print('NOT FOUND: %s %s' % (c, n))
    for title, imp in jobs:
        print('\n' + title)
        rows = []
        im.dis(imp, rows)
        show(rows, brief)


if __name__ == '__main__':
    main(sys.argv[1:])
