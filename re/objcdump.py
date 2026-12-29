#!/usr/bin/env python3
"""Fast-ish ObjC class dumper for arm64 Mach-O with chained fixups.
Emits one line per class:  ClassName : SuperName | -sel -sel +sel ...
"""
import sys, struct, mmap, bisect

path = sys.argv[1]
f = open(path, 'rb')
mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

magic = struct.unpack_from('<I', mm, 0)[0]
assert magic == 0xfeedfacf, hex(magic)
ncmds, sizeofcmds = struct.unpack_from('<II', mm, 16)
off = 32
chained_off = chained_size = 0
segs = []      # (vmaddr, vmsize, fileoff, filesize, name)
sects = {}     # (seg,sect) -> (addr,size,offset)
for _ in range(ncmds):
    cmd, cmdsize = struct.unpack_from('<II', mm, off)
    if cmd == 0x80000034:  # LC_DYLD_CHAINED_FIXUPS
        chained_off, chained_size = struct.unpack_from('<II', mm, off+8)
    if cmd == 0x19:  # LC_SEGMENT_64
        segname = mm[off+8:off+24].rstrip(b'\0').decode()
        vmaddr, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', mm, off+24)
        nsects = struct.unpack_from('<I', mm, off+64)[0]
        segs.append((vmaddr, vmsize, fileoff, filesize, segname))
        so = off + 72
        for _i in range(nsects):
            sn = mm[so:so+16].rstrip(b'\0').decode()
            sg = mm[so+16:so+32].rstrip(b'\0').decode()
            addr, size = struct.unpack_from('<QQ', mm, so+32)
            offs = struct.unpack_from('<I', mm, so+48)[0]
            sects[(sg, sn)] = (addr, size, offs)
            so += 80
    off += cmdsize

segs.sort()
seg_starts = [s[0] for s in segs]

def v2f(v):
    i = bisect.bisect_right(seg_starts, v) - 1
    if i < 0: return None
    vmaddr, vmsize, fileoff, filesize, name = segs[i]
    if v >= vmaddr + vmsize: return None
    d = v - vmaddr
    if d >= filesize: return None
    return fileoff + d

imports = []
if chained_off:
    (fx_ver, starts_off, imports_off, symbols_off,
     imports_count, imports_format, symbols_format) = struct.unpack_from('<7I', mm, chained_off)
    sym_base = chained_off + symbols_off
    ib = chained_off + imports_off
    for i in range(imports_count):
        if imports_format == 1:
            v, = struct.unpack_from('<I', mm, ib + i*4); noff = v >> 9
        elif imports_format == 2:
            v, = struct.unpack_from('<I', mm, ib + i*8); noff = v >> 9
        else:
            v, = struct.unpack_from('<Q', mm, ib + i*16); noff = v >> 32
        e = mm.find(b'\0', sym_base + noff, sym_base + noff + 512)
        imports.append(mm[sym_base+noff:e].decode('utf-8', 'replace') if e > 0 else '')

def bind_name(raw):
    """Symbol behind a bound chained pointer, or None."""
    if not (raw >> 63): return None
    ordinal = raw & 0xFFFFFF
    return imports[ordinal] if ordinal < len(imports) else None

MASK = (1 << 36) - 1
def deref(v):
    """read a chained pointer at vmaddr v -> target vmaddr or None"""
    fo = v2f(v)
    if fo is None: return None
    raw = struct.unpack_from('<Q', mm, fo)[0]
    if raw == 0: return None
    if raw >> 63:  # bind
        return None
    t = raw & MASK
    return t if t else None

def cstr(v):
    fo = v2f(v)
    if fo is None: return None
    e = mm.find(b'\0', fo, fo + 512)
    if e < 0: return None
    return mm[fo:e].decode('utf-8', 'replace')

def methods(mlist_v, prefix, out):
    if not mlist_v: return
    fo = v2f(mlist_v)
    if fo is None: return
    entsize, count = struct.unpack_from('<II', mm, fo)
    small = bool(entsize & 0x80000000)
    esz = entsize & 0xFFFF
    if count > 100000 or esz not in (12, 24): return
    base = mlist_v + 8
    for i in range(count):
        ev = base + i * esz
        efo = v2f(ev)
        if efo is None: return
        if small:
            rel = struct.unpack_from('<i', mm, efo)[0]
            selref_v = ev + rel
            namev = deref(selref_v)
            if namev is None:
                # some binaries point straight at the string
                namev = selref_v
        else:
            namev = deref(ev)
        s = cstr(namev) if namev else None
        if s: out.append(prefix + s)

classlist = sects.get(('__DATA_CONST', '__objc_classlist')) or sects.get(('__DATA', '__objc_classlist'))
addr, size, offs = classlist
n = size // 8
sys.stderr.write("classes: %d\n" % n)

wr = sys.stdout.write
for i in range(n):
    cls_v = deref(addr + i*8)
    if not cls_v: continue
    cfo = v2f(cls_v)
    if cfo is None: continue
    # class_t: isa, superclass, cache, vtable, data
    isa_v = deref(cls_v)
    sup_v = deref(cls_v + 8)
    data_raw_fo = v2f(cls_v + 32)
    if data_raw_fo is None: continue
    raw = struct.unpack_from('<Q', mm, data_raw_fo)[0]
    if raw >> 63: continue
    ro_v = (raw & MASK) & ~7
    rfo = v2f(ro_v)
    if rfo is None: continue
    name_v = deref(ro_v + 24)
    name = cstr(name_v) if name_v else None
    if not name: continue
    supname = ''
    sup_raw_fo = v2f(cls_v + 8)
    if sup_raw_fo is not None:
        sup_raw, = struct.unpack_from('<Q', mm, sup_raw_fo)
        nm = bind_name(sup_raw)
        if nm and nm.startswith('_OBJC_CLASS_$_'):
            supname = nm[len('_OBJC_CLASS_$_'):]
    if not supname and sup_v:
        sro = deref(sup_v + 32)
        if sro:
            snv = deref((sro & ~7) + 24)
            if snv: supname = cstr(snv) or ''
    out = []
    methods(deref(ro_v + 32), '-', out)
    if isa_v:
        mraw_fo = v2f(isa_v + 32)
        if mraw_fo is not None:
            mraw = struct.unpack_from('<Q', mm, mraw_fo)[0]
            if not (mraw >> 63):
                mro = (mraw & MASK) & ~7
                methods(deref(mro + 32), '+', out)
    # properties
    props = []
    plist_v = deref(ro_v + 64)
    if plist_v:
        pfo = v2f(plist_v)
        if pfo is not None:
            pes, pc = struct.unpack_from('<II', mm, pfo)
            if pes == 16 and pc < 5000:
                for j in range(pc):
                    pnv = deref(plist_v + 8 + j*16)
                    ps = cstr(pnv) if pnv else None
                    if ps: props.append('@'+ps)
    wr("%s : %s | %s\n" % (name, supname, ' '.join(out + props)))


# --- categories -------------------------------------------------------------
# Methods added to a class by a category live in __objc_catlist, not in the
# class's own method list. Without this, hooks on e.g. UIDevice +btd_isJailBroken
# look like they target a selector nothing implements.
catlist = sects.get(('__DATA_CONST', '__objc_catlist')) or sects.get(('__DATA', '__objc_catlist'))
if catlist:
    caddr, csize, _coff = catlist
    extra = {}
    for i in range(csize // 8):
        cat_v = deref(caddr + i*8)
        if not cat_v: continue
        # category_t: name, cls, instanceMethods, classMethods, protocols, properties
        cls_raw_fo = v2f(cat_v + 8)
        if cls_raw_fo is None: continue
        cls_raw, = struct.unpack_from('<Q', mm, cls_raw_fo)
        target = None
        nm = bind_name(cls_raw)
        if nm and nm.startswith('_OBJC_CLASS_$_'):
            target = nm[len('_OBJC_CLASS_$_'):]
        else:
            cv = deref(cat_v + 8)
            if cv:
                r_fo = v2f(cv + 32)
                if r_fo is not None:
                    r, = struct.unpack_from('<Q', mm, r_fo)
                    if not (r >> 63):
                        tnv = deref(((r & MASK) & ~7) + 24)
                        if tnv: target = cstr(tnv)
        if not target: continue
        out = []
        methods(deref(cat_v + 16), '-', out)
        methods(deref(cat_v + 24), '+', out)
        if out: extra.setdefault(target, []).extend(out)
    for cls, sels in extra.items():
        wr("%s :  | %s\n" % (cls, ' '.join(sorted(set(sels)))))
